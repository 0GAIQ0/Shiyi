import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/providers/auth_provider.dart';
import '../data/cards_offline_store.dart';
import '../data/cards_repository.dart';
import '../domain/fsrs_scheduler.dart';
import '../models/card_models.dart';

final cardsRepositoryProvider = Provider<CardsRepository>((ref) {
  return CardsRepository(ref.watch(apiClientProvider));
});

final cardsOfflineStoreProvider = Provider<CardsOfflineStore>((ref) {
  return CardsOfflineStore();
});

String generateClientUuid() {
  final rng = Random.secure();
  final bytes = List<int>.generate(16, (_) => rng.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  String hex(int b) => b.toRadixString(16).padLeft(2, '0');
  final h = bytes.map(hex).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-'
      '${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
}

@immutable
class CardsState {
  const CardsState({
    this.decks = const [],
    this.allCards = const [],
    this.selectedDeckId,
    this.searchQuery = '',
    this.stats = const FlashcardStatsModel(),
    this.pendingLogs = const [],
    this.lastSeq = 0,
    this.loading = false,
    this.syncing = false,
    this.offlineMode = false,
    this.errorMessage,
    this.statusBanner,
  });

  final List<DeckSummaryModel> decks;
  final List<StudyCardModel> allCards;
  final String? selectedDeckId;
  final String searchQuery;
  final FlashcardStatsModel stats;
  final List<PendingReviewLogModel> pendingLogs;
  final int lastSeq;
  final bool loading;
  final bool syncing;
  final bool offlineMode;
  final String? errorMessage;
  final String? statusBanner;

  DeckSummaryModel? get selectedDeck {
    if (selectedDeckId == null) return null;
    for (final d in decks) {
      if (d.id == selectedDeckId) return d;
    }
    return null;
  }

  int get totalDueCount {
    final now = DateTime.now().toUtc();
    return allCards.where((c) => c.isDueAt(now)).length;
  }

  List<StudyCardModel> cardsForDeck(String? deckId, {String? query}) {
    final q = (query ?? searchQuery).trim().toLowerCase();
    DeckSummaryModel? target;
    if (deckId != null) {
      for (final d in decks) {
        if (d.id == deckId) {
          target = d;
          break;
        }
      }
    }
    final prefix = target != null ? '${target.name}::' : null;
    return allCards.where((c) {
      if (target != null &&
          c.deckId != target.id &&
          !c.deckName.startsWith(prefix!)) {
        return false;
      }
      if (q.isNotEmpty) {
        final hay =
            '${c.fields.values.join(' ')} ${c.tags.join(' ')} ${c.deckName}'
                .toLowerCase();
        if (!hay.contains(q)) return false;
      }
      return true;
    }).toList();
  }

  List<StudyCardModel> dueQueueForDeck(String? deckId) {
    final now = DateTime.now().toUtc();
    final subset = cardsForDeck(deckId, query: '')
        .where((c) => c.isDueAt(now))
        .toList();
    final learning = subset
        .where((c) => c.state == 'learning' || c.state == 'relearning')
        .toList()
      ..sort((a, b) =>
          (a.dueAt ?? now).compareTo(b.dueAt ?? now));
    final review = subset.where((c) => c.state == 'review').toList()
      ..sort((a, b) =>
          (a.dueAt ?? now).compareTo(b.dueAt ?? now));
    final fresh = subset.where((c) => c.state == 'new').toList();
    return [...learning, ...review, ...fresh];
  }

  /// All non-suspended cards in the deck regardless of FSRS due time (for instant/cram review).
  List<StudyCardModel> practiceQueueForDeck(
    String? deckId, {
    String? startCardId,
  }) {
    final subset = cardsForDeck(deckId, query: '')
        .where((c) => !c.suspended)
        .toList();
    if (startCardId != null && subset.isNotEmpty) {
      final idx = subset.indexWhere((c) => c.cardId == startCardId);
      if (idx > 0) {
        return [...subset.sublist(idx), ...subset.sublist(0, idx)];
      }
    }
    return subset;
  }

  CardsState copyWith({
    List<DeckSummaryModel>? decks,
    List<StudyCardModel>? allCards,
    String? selectedDeckId,
    bool clearSelectedDeck = false,
    String? searchQuery,
    FlashcardStatsModel? stats,
    List<PendingReviewLogModel>? pendingLogs,
    int? lastSeq,
    bool? loading,
    bool? syncing,
    bool? offlineMode,
    String? errorMessage,
    bool clearError = false,
    String? statusBanner,
    bool clearBanner = false,
  }) {
    return CardsState(
      decks: decks ?? this.decks,
      allCards: allCards ?? this.allCards,
      selectedDeckId: clearSelectedDeck
          ? null
          : (selectedDeckId ?? this.selectedDeckId),
      searchQuery: searchQuery ?? this.searchQuery,
      stats: stats ?? this.stats,
      pendingLogs: pendingLogs ?? this.pendingLogs,
      lastSeq: lastSeq ?? this.lastSeq,
      loading: loading ?? this.loading,
      syncing: syncing ?? this.syncing,
      offlineMode: offlineMode ?? this.offlineMode,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      statusBanner: clearBanner ? null : (statusBanner ?? this.statusBanner),
    );
  }
}

final cardsProvider = NotifierProvider<CardsNotifier, CardsState>(
  CardsNotifier.new,
);

class CardsNotifier extends Notifier<CardsState> {
  @override
  CardsState build() {
    final (authStatus, isPreview) =
        ref.watch(authProvider.select((a) => (a.status, a.isPreviewMode)));
    if (isPreview) {
      return _buildPreviewSampleState();
    }
    if (authStatus == AuthStatus.authenticated) {
      Future.microtask(loadInitial);
    }
    return const CardsState();
  }

  CardsRepository get _repo => ref.read(cardsRepositoryProvider);
  CardsOfflineStore get _store => ref.read(cardsOfflineStoreProvider);
  bool get _isPreview => ref.read(authProvider).isPreviewMode;

  Future<void> loadInitial() async {
    if (_isPreview) {
      _loadPreviewSample();
      return;
    }
    if (ref.read(authProvider).status != AuthStatus.authenticated) return;

    state = state.copyWith(loading: true, clearError: true);
    // 1. Load local offline cache immediately for zero-latency offline startup
    final cached = await _store.load();
    if (cached.decks.isNotEmpty || cached.cards.isNotEmpty) {
      final recalculated = _recomputeDecksFromCards(cached.decks, cached.cards);
      state = state.copyWith(
        decks: recalculated,
        allCards: cached.cards,
        pendingLogs: cached.pendingLogs,
        lastSeq: cached.lastSeq,
        selectedDeckId: state.selectedDeckId ??
            (recalculated.isNotEmpty ? recalculated.first.id : null),
        loading: false,
      );
    }

    // 2. Sync with backend (push offline outbox -> pull latest -> fetch stats)
    await syncNow(silent: true);
  }

  Future<void> syncNow({bool silent = false}) async {
    if (_isPreview) return;
    if (ref.read(authProvider).status != AuthStatus.authenticated) return;

    state = state.copyWith(
      syncing: true,
      loading: !silent && state.decks.isEmpty,
      clearError: true,
    );

    try {
      // Push pending Append-Only offline review logs first
      var remainingLogs = List<PendingReviewLogModel>.from(state.pendingLogs);
      if (remainingLogs.isNotEmpty) {
        await _repo.syncPush(reviewLogs: remainingLogs);
        remainingLogs = [];
        await _store.savePendingLogs(remainingLogs);
      }

      // Pull full snapshot (or incremental)
      final pulled = await _repo.syncPull(sinceSeq: 0);
      final stats = await _repo.getStats();

      final decks = _recomputeDecksFromCards(pulled.decks, pulled.cards);
      await _store.saveCache(
        lastSeq: pulled.latestSeq,
        decks: decks,
        cards: pulled.cards,
      );

      final selectedId = decks.any((d) => d.id == state.selectedDeckId)
          ? state.selectedDeckId
          : (decks.isNotEmpty ? decks.first.id : null);

      state = state.copyWith(
        decks: decks,
        allCards: pulled.cards,
        selectedDeckId: selectedId,
        clearSelectedDeck: selectedId == null,
        stats: stats,
        pendingLogs: remainingLogs,
        lastSeq: pulled.latestSeq,
        loading: false,
        syncing: false,
        offlineMode: false,
        statusBanner: silent ? state.statusBanner : '闪卡与复习进度已同步完成',
      );
    } catch (e) {
      final localStats = _buildLocalStats(state.allCards, state.stats);
      state = state.copyWith(
        loading: false,
        syncing: false,
        offlineMode: true,
        stats: localStats,
        errorMessage: state.allCards.isEmpty ? e.toString() : null,
        statusBanner: state.allCards.isNotEmpty
            ? '当前离线：已使用本地缓存，复习记录将在联网后自动增量同步'
            : null,
      );
    }
  }

  void selectDeck(String? deckId) {
    state = state.copyWith(
      selectedDeckId: deckId,
      clearSelectedDeck: deckId == null,
    );
  }

  void setSearchQuery(String query) {
    state = state.copyWith(searchQuery: query);
  }

  void clearBanner() => state = state.copyWith(clearBanner: true);

  /// Records a review immediately using client-side FSRS-5 so offline study is instant.
  Future<(StudyCardModel updatedCard, PendingReviewLogModel log)> recordReview({
    required StudyCardModel card,
    required int rating,
    int durationMs = 0,
  }) async {
    final now = DateTime.now().toUtc();
    final deckCfg = state.decks
            .where((d) => d.id == card.deckId)
            .map((d) => d.fsrsConfig)
            .firstOrNull ??
        const FsrsConfigModel();

    final updatedCard = FsrsScheduler.scheduleCard(
      card,
      rating,
      reviewedAt: now,
      config: deckCfg,
    );
    final log = PendingReviewLogModel(
      id: generateClientUuid(),
      cardId: card.cardId,
      rating: rating,
      reviewedAt: now,
      reviewDurationMs: durationMs,
      clientDevice: kIsWeb ? 'web' : 'android',
    );

    final nextCards = state.allCards
        .map((c) => c.cardId == card.cardId ? updatedCard : c)
        .toList();
    final nextDecks = _recomputeDecksFromCards(state.decks, nextCards);
    final nextPending = _isPreview
        ? state.pendingLogs
        : [...state.pendingLogs, log];
    final nextStats = FlashcardStatsModel(
      dueToday: nextCards.where((c) => c.isDueAt(now)).length,
      newAvailable: nextCards
          .where((c) => c.state == 'new' && !c.suspended && !c.isBuriedAt(now))
          .length,
      reviewedToday: state.stats.reviewedToday + 1,
      streakDays: state.stats.streakDays == 0 ? 1 : state.stats.streakDays,
      totalCards: nextCards.length,
      matureCards: nextCards
          .where((c) => c.state == 'review' && c.scheduledDays >= 21)
          .length,
      learningCards: nextCards
          .where((c) => c.state == 'learning' || c.state == 'relearning')
          .length,
      newCards: nextCards.where((c) => c.state == 'new').length,
      heatmap90d: state.stats.heatmap90d,
      forecast7d: state.stats.forecast7d,
    );

    state = state.copyWith(
      allCards: nextCards,
      decks: nextDecks,
      pendingLogs: nextPending,
      stats: nextStats,
    );

    if (!_isPreview) {
      await _store.saveCache(
        lastSeq: state.lastSeq,
        decks: nextDecks,
        cards: nextCards,
      );
      await _store.savePendingLogs(nextPending);
      // Try opportunistic background push (silently stays queued if offline)
      _tryPushOutboxInBackground();
    }

    return (updatedCard, log);
  }

  /// Restores a card locally after Undo (and removes the log if still in pending outbox).
  Future<void> undoLocalReview({
    required StudyCardModel previousCard,
    required String reviewLogId,
  }) async {
    final nextCards = state.allCards
        .map((c) => c.cardId == previousCard.cardId ? previousCard : c)
        .toList();
    final nextDecks = _recomputeDecksFromCards(state.decks, nextCards);
    final nextPending =
        state.pendingLogs.where((l) => l.id != reviewLogId).toList();
    state = state.copyWith(
      allCards: nextCards,
      decks: nextDecks,
      pendingLogs: nextPending,
    );
    if (!_isPreview) {
      await _store.saveCache(
        lastSeq: state.lastSeq,
        decks: nextDecks,
        cards: nextCards,
      );
      await _store.savePendingLogs(nextPending);
    }
  }

  Future<void> _tryPushOutboxInBackground() async {
    if (state.pendingLogs.isEmpty) return;
    final batch = List<PendingReviewLogModel>.from(state.pendingLogs);
    try {
      await _repo.syncPush(reviewLogs: batch);
      final pushedIds = batch.map((e) => e.id).toSet();
      final remaining =
          state.pendingLogs.where((e) => !pushedIds.contains(e.id)).toList();
      await _store.savePendingLogs(remaining);
      state = state.copyWith(pendingLogs: remaining, offlineMode: false);
    } catch (_) {
      state = state.copyWith(offlineMode: true);
    }
  }

  Future<void> suspendOrBuryCard(
    StudyCardModel card, {
    bool? suspended,
    bool buryToday = false,
  }) async {
    final now = DateTime.now().toUtc();
    final tomorrow = DateTime.utc(now.year, now.month, now.day + 1);
    final updated = card.copyWith(
      suspended: suspended ?? card.suspended,
      buriedUntil: buryToday ? tomorrow : card.buriedUntil,
    );
    final nextCards = state.allCards
        .map((c) => c.cardId == card.cardId ? updated : c)
        .toList();
    final nextDecks = _recomputeDecksFromCards(state.decks, nextCards);
    state = state.copyWith(allCards: nextCards, decks: nextDecks);

    if (!_isPreview) {
      await _store.saveCache(
        lastSeq: state.lastSeq,
        decks: nextDecks,
        cards: nextCards,
      );
      try {
        await _repo.updateCard(
          card.cardId,
          suspended: suspended,
          buryToday: buryToday ? true : null,
        );
      } catch (_) {}
    }
  }

  Future<void> seedDemoDecks() async {
    if (_isPreview) {
      _loadPreviewSample();
      return;
    }
    state = state.copyWith(syncing: true, clearError: true);
    try {
      final (notes, cards) = await _repo.seedDemo();
      state = state.copyWith(
        syncing: false,
        statusBanner: cards > 0
            ? '已导入 $notes 组理工科演示笔记（生成 $cards 张闪卡）'
            : '演示牌组已在你的词库中',
      );
      await syncNow(silent: true);
    } catch (e) {
      state = state.copyWith(syncing: false, errorMessage: e.toString());
    }
  }

  Future<bool> createManualCard({
    required String deckName,
    required String kind,
    required String front,
    required String back,
    String extra = '',
    List<String> tags = const [],
  }) async {
    if (_isPreview) {
      final newCard = StudyCardModel(
        cardId: generateClientUuid(),
        deckId: state.decks.firstOrNull?.id ?? 'preview-deck-1',
        deckName: deckName,
        ankiNoteId: generateClientUuid(),
        noteTypeKind: kind,
        fields: kind == 'cloze'
            ? {'Text': front, 'Extra': back.isNotEmpty ? back : extra}
            : {'Front': front, 'Back': back, if (extra.isNotEmpty) 'Extra': extra},
        tags: tags,
      );
      final nextCards = [newCard, ...state.allCards];
      state = state.copyWith(
        allCards: nextCards,
        decks: _recomputeDecksFromCards(state.decks, nextCards),
        statusBanner: '已添加到本地预览牌组',
      );
      return true;
    }
    state = state.copyWith(syncing: true, clearError: true);
    try {
      final created = await _repo.createManualNote(
        deckName: deckName,
        kind: kind,
        front: front,
        back: back,
        extra: extra,
        tags: tags,
      );
      state = state.copyWith(
        syncing: false,
        statusBanner: '已新建 ${created.length} 张闪卡',
      );
      await syncNow(silent: true);
      return true;
    } catch (e) {
      state = state.copyWith(syncing: false, errorMessage: e.toString());
      return false;
    }
  }

  Future<bool> deleteCard(String cardId) async {
    if (_isPreview) {
      final nextCards =
          state.allCards.where((c) => c.cardId != cardId).toList();
      state = state.copyWith(
        allCards: nextCards,
        decks: _recomputeDecksFromCards(state.decks, nextCards),
        statusBanner: '已删除该闪卡',
      );
      return true;
    }

    final prevCards = state.allCards;
    final prevDecks = state.decks;
    final nextCards = prevCards.where((c) => c.cardId != cardId).toList();
    final nextDecks = _recomputeDecksFromCards(prevDecks, nextCards);

    // Optimistic UI removal for snappy feedback
    state = state.copyWith(
      allCards: nextCards,
      decks: nextDecks,
      syncing: true,
      clearError: true,
    );
    try {
      await _repo.deleteCard(cardId);
      await _store.saveCache(
        lastSeq: state.lastSeq,
        decks: nextDecks,
        cards: nextCards,
      );
      state = state.copyWith(
        syncing: false,
        statusBanner: '已删除该闪卡',
      );
      return true;
    } catch (e) {
      state = state.copyWith(
        allCards: prevCards,
        decks: prevDecks,
        syncing: false,
        errorMessage: '删除闪卡失败：$e',
      );
      return false;
    }
  }

  Future<bool> deleteDeck(String deckId) async {
    final target = state.decks.where((d) => d.id == deckId).firstOrNull;
    if (_isPreview) {
      if (target == null) return false;
      final prefix = '${target.name}::';
      final nextDecks = state.decks
          .where((d) => d.id != deckId && !d.name.startsWith(prefix))
          .toList();
      final nextCards = state.allCards
          .where((c) => c.deckId != deckId && !c.deckName.startsWith(prefix))
          .toList();
      state = state.copyWith(
        decks: _recomputeDecksFromCards(nextDecks, nextCards),
        allCards: nextCards,
        clearSelectedDeck: state.selectedDeckId == deckId,
        statusBanner: '已删除牌组',
      );
      return true;
    }
    state = state.copyWith(syncing: true, clearError: true);
    try {
      await _repo.deleteDeck(deckId);
      final prefix = target != null ? '${target.name}::' : null;
      final nextDecks = state.decks
          .where(
            (d) =>
                d.id != deckId &&
                (prefix == null || !d.name.startsWith(prefix)),
          )
          .toList();
      final nextCards = state.allCards
          .where(
            (c) =>
                c.deckId != deckId &&
                (prefix == null || !c.deckName.startsWith(prefix)),
          )
          .toList();
      await _store.saveCache(
        lastSeq: state.lastSeq,
        decks: nextDecks,
        cards: nextCards,
      );
      state = state.copyWith(
        decks: _recomputeDecksFromCards(nextDecks, nextCards),
        allCards: nextCards,
        clearSelectedDeck: state.selectedDeckId == deckId,
        syncing: false,
        statusBanner: '已删除牌组',
      );
      await syncNow(silent: true);
      return true;
    } catch (e) {
      state = state.copyWith(syncing: false, errorMessage: e.toString());
      return false;
    }
  }

  Future<void> updateDeckFsrsConfig(
    String deckId,
    FsrsConfigModel config, {
    String? newName,
  }) async {
    if (_isPreview) return;
    state = state.copyWith(syncing: true, clearError: true);
    try {
      await _repo.updateDeck(deckId, name: newName, fsrsConfig: config);
      state = state.copyWith(
        syncing: false,
        statusBanner: '已保存牌组 FSRS-5 调度参数',
      );
      await syncNow(silent: true);
    } catch (e) {
      state = state.copyWith(syncing: false, errorMessage: e.toString());
    }
  }

  List<DeckSummaryModel> _recomputeDecksFromCards(
    List<DeckSummaryModel> decks,
    List<StudyCardModel> cards,
  ) {
    final now = DateTime.now().toUtc();
    return decks.map((d) {
      final prefix = '${d.name}::';
      int newCnt = 0;
      int learnCnt = 0;
      int reviewCnt = 0;
      int totalCnt = 0;
      for (final c in cards) {
        if (c.deckId != d.id && !c.deckName.startsWith(prefix)) continue;
        totalCnt++;
        if (c.suspended || c.isBuriedAt(now)) continue;
        if (c.state == 'new') {
          newCnt++;
        } else if (c.state == 'learning' || c.state == 'relearning') {
          if (c.dueAt == null || !c.dueAt!.toUtc().isAfter(now)) {
            learnCnt++;
          }
        } else if (c.state == 'review') {
          if (c.dueAt == null || !c.dueAt!.toUtc().isAfter(now)) {
            reviewCnt++;
          }
        }
      }
      return d.copyWith(
        newCount: newCnt,
        learningCount: learnCnt,
        reviewDueCount: reviewCnt,
        dueCount: newCnt + learnCnt + reviewCnt,
        totalCount: totalCnt,
      );
    }).toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  }

  FlashcardStatsModel _buildLocalStats(
    List<StudyCardModel> cards,
    FlashcardStatsModel prev,
  ) {
    final now = DateTime.now().toUtc();
    return FlashcardStatsModel(
      dueToday: cards.where((c) => c.isDueAt(now)).length,
      newAvailable: cards
          .where((c) => c.state == 'new' && !c.suspended && !c.isBuriedAt(now))
          .length,
      reviewedToday: prev.reviewedToday,
      streakDays: prev.streakDays,
      totalCards: cards.length,
      matureCards: cards
          .where((c) => c.state == 'review' && c.scheduledDays >= 21)
          .length,
      learningCards: cards
          .where((c) => c.state == 'learning' || c.state == 'relearning')
          .length,
      newCards: cards.where((c) => c.state == 'new').length,
      heatmap90d: prev.heatmap90d,
      forecast7d: prev.forecast7d,
    );
  }

  void _loadPreviewSample() {
    state = _buildPreviewSampleState();
  }

  CardsState _buildPreviewSampleState() {
    final decks = [
      const DeckSummaryModel(
        id: 'preview-deck-root',
        name: '期末复习',
      ),
      const DeckSummaryModel(
        id: 'preview-deck-calc',
        name: '期末复习::高等数学::定积分',
      ),
      const DeckSummaryModel(
        id: 'preview-deck-thermo',
        name: '期末复习::大学物理::热学',
      ),
      const DeckSummaryModel(
        id: 'preview-deck-prob',
        name: '期末复习::概率论::常见分布',
      ),
    ];

    final cards = [
      StudyCardModel(
        cardId: 'preview-card-1',
        deckId: 'preview-deck-calc',
        deckName: '期末复习::高等数学::定积分',
        ankiNoteId: 'preview-note-1',
        noteTypeKind: 'basic',
        fields: const {
          'Front': r'写出牛顿-莱布尼茨公式及其成立条件。',
          'Back':
              r'若 \(f(x)\) 在 \([a,b]\) 上连续且 \(F^\prime(x)=f(x)\)，则：\[\int_a^b f(x)\,dx = F(b) - F(a)\]',
          'Extra': '可直接在离线预览中体验 FSRS-5 翻面与评分。',
        },
        tags: const ['高等数学', '微积分'],
      ),
      StudyCardModel(
        cardId: 'preview-card-2',
        deckId: 'preview-deck-thermo',
        deckName: '期末复习::大学物理::热学',
        ankiNoteId: 'preview-note-2',
        noteTypeKind: 'cloze',
        templateOrd: 0,
        fields: const {
          'Text':
              r'热力学第一定律微分形式：\(dQ = dE + dA\)，其中理想气体 \(dE = {{c1::\nu C_{V,m}\,dT::内能增量}}\)。',
          'Extra': '点击卡片或按空格键翻面揭示填空。',
        },
        tags: const ['大学物理', '热学', '填空'],
      ),
      StudyCardModel(
        cardId: 'preview-card-3',
        deckId: 'preview-deck-prob',
        deckName: '期末复习::概率论::常见分布',
        ankiNoteId: 'preview-note-3',
        noteTypeKind: 'basic',
        fields: const {
          'Front': r'泊松分布 \(X \sim \text{Poisson}(\lambda)\) 的分布律与期望方差？',
          'Back':
              r'\[P(X=k)=\frac{\lambda^k}{k!}e^{-\lambda}, \quad E(X)=D(X)=\lambda\]',
        },
        tags: const ['概率论', '分布'],
      ),
    ];

    final hydrated = cards
        .map((c) => c.copyWith(intervalPreviews: FsrsScheduler.previewIntervals(c)))
        .toList();
    final computedDecks = _recomputeDecksFromCards(decks, hydrated);
    final now = DateTime.now();
    final heatmap = List<DailyActivityModel>.generate(90, (i) {
      final d = now.subtract(Duration(days: 89 - i));
      final dateStr =
          '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
      final count = (i % 7 == 0) ? 0 : ((i * 5) % 24);
      return DailyActivityModel(date: dateStr, reviews: count);
    });
    final forecast = List<ForecastDayModel>.generate(7, (i) {
      final d = now.add(Duration(days: i));
      final dateStr =
          '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
      return ForecastDayModel(date: dateStr, dueCount: i == 0 ? 3 : (i + 1) * 2);
    });

    return CardsState(
      decks: computedDecks,
      allCards: hydrated,
      selectedDeckId: computedDecks.first.id,
      stats: FlashcardStatsModel(
        dueToday: hydrated.length,
        newAvailable: hydrated.length,
        reviewedToday: 12,
        streakDays: 5,
        totalCards: hydrated.length,
        newCards: hydrated.length,
        heatmap90d: heatmap,
        forecast7d: forecast,
      ),
    );
  }
}
