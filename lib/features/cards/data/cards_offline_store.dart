import 'dart:convert';

import '../models/card_models.dart';
import 'cards_storage_stub.dart'
    if (dart.library.io) 'cards_storage_io.dart'
    if (dart.library.js_interop) 'cards_storage_web.dart';

class CardsOfflineSnapshot {
  const CardsOfflineSnapshot({
    this.lastSeq = 0,
    this.decks = const [],
    this.cards = const [],
    this.pendingLogs = const [],
  });

  final int lastSeq;
  final List<DeckSummaryModel> decks;
  final List<StudyCardModel> cards;
  final List<PendingReviewLogModel> pendingLogs;
}

/// Persists decks, cards, and Append-Only offline ReviewLog outbox across restarts.
/// Uses app-documents JSON file on Android (handles 10k+ cards smoothly) and
/// SharedPreferences on Web.
class CardsOfflineStore {
  CardsOfflineStore() : _storage = createCardsRawStorage();

  final CardsRawStorage _storage;
  static const _kCacheFile = 'cards_cache_v1';
  static const _kOutboxFile = 'cards_outbox_v1';

  Future<CardsOfflineSnapshot> load() async {
    int lastSeq = 0;
    List<DeckSummaryModel> decks = const [];
    List<StudyCardModel> cards = const [];
    List<PendingReviewLogModel> pendingLogs = const [];

    final rawCache = await _storage.readJson(_kCacheFile);
    if (rawCache != null && rawCache.isNotEmpty) {
      try {
        final map = jsonDecode(rawCache) as Map<String, dynamic>;
        lastSeq = (map['last_seq'] as num?)?.toInt() ?? 0;
        decks = (map['decks'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(DeckSummaryModel.fromJson)
            .toList();
        cards = (map['cards'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(StudyCardModel.fromJson)
            .toList();
      } catch (_) {}
    }

    final rawOutbox = await _storage.readJson(_kOutboxFile);
    if (rawOutbox != null && rawOutbox.isNotEmpty) {
      try {
        final list = jsonDecode(rawOutbox) as List<dynamic>;
        pendingLogs = list
            .whereType<Map<String, dynamic>>()
            .map(PendingReviewLogModel.fromJson)
            .toList();
      } catch (_) {}
    }

    return CardsOfflineSnapshot(
      lastSeq: lastSeq,
      decks: decks,
      cards: cards,
      pendingLogs: pendingLogs,
    );
  }

  Future<void> saveCache({
    required int lastSeq,
    required List<DeckSummaryModel> decks,
    required List<StudyCardModel> cards,
  }) async {
    final payload = jsonEncode({
      'last_seq': lastSeq,
      'decks': decks.map((d) => d.toJson()).toList(),
      'cards': cards.map((c) => c.toJson()).toList(),
    });
    await _storage.writeJson(_kCacheFile, payload);
  }

  Future<void> savePendingLogs(List<PendingReviewLogModel> logs) async {
    final payload = jsonEncode(logs.map((l) => l.toJson()).toList());
    await _storage.writeJson(_kOutboxFile, payload);
  }
}
