import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/layout/window_size_class.dart';
import '../../../core/widgets/shiyi_surface_card.dart';
import '../../cards/models/card_models.dart';
import '../../cards/presentation/create_card_dialog.dart';
import '../../cards/presentation/import_cards_sheet.dart';
import '../../cards/providers/cards_provider.dart';
import '../../cards/widgets/heatmap_and_forecast_card.dart';

class _DeckRowItem {
  const _DeckRowItem({
    required this.fullPath,
    required this.label,
    required this.depth,
    required this.hasChildren,
    required this.newCount,
    required this.learningCount,
    required this.reviewDueCount,
    required this.totalCount,
    this.deck,
  });

  final String fullPath;
  final String label;
  final int depth;
  final bool hasChildren;
  final int newCount;
  final int learningCount;
  final int reviewDueCount;
  final int totalCount;
  final DeckSummaryModel? deck;

  int get dueCount => newCount + learningCount + reviewDueCount;
}

class CardsPage extends ConsumerStatefulWidget {
  const CardsPage({super.key});

  @override
  ConsumerState<CardsPage> createState() => _CardsPageState();
}

class _CardsPageState extends ConsumerState<CardsPage> {
  final Set<String> _collapsedPaths = {};
  final _searchCtrl = TextEditingController();
  bool _showStatsOnPhone = false;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _openReview({
    String? deckId,
    String? deckName,
    bool practice = false,
    String? startCardId,
  }) {
    final params = <String, String>{};
    if (deckId != null && deckId.isNotEmpty) params['deckId'] = deckId;
    if (deckName != null && deckName.isNotEmpty) params['deckName'] = deckName;
    if (practice) params['practice'] = 'true';
    if (startCardId != null && startCardId.isNotEmpty) {
      params['cardId'] = startCardId;
    }
    final uri = Uri(
      path: '/cards/review',
      queryParameters: params.isEmpty ? null : params,
    );
    context.push(uri.toString());
  }

  /// On phones, tapping a deck opens a clean root-level bottom sheet with BOTH
  /// FSRS due review, free cram review (bypassing protection!), and browsable cards.
  Future<bool> _confirmAndDeleteDeck(DeckSummaryModel deck) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('确认删除牌组？'),
        content: Text('将删除「${deck.name}」及其下子牌组与全部闪卡，删除后不可恢复。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
              foregroundColor: Theme.of(ctx).colorScheme.onError,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('删除牌组'),
          ),
        ],
      ),
    );
    if (confirmed != true) return false;
    return ref.read(cardsProvider.notifier).deleteDeck(deck.id);
  }

  Future<bool> _confirmAndDeleteCard(StudyCardModel card) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('确认删除此闪卡？'),
        content: Text(
          card.primaryPreviewText.isNotEmpty
              ? '「${card.primaryPreviewText}」删除后不可恢复。'
              : '删除后该闪卡及其复习队列记录将被移除。',
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
              foregroundColor: Theme.of(ctx).colorScheme.onError,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirmed != true) return false;
    return ref.read(cardsProvider.notifier).deleteCard(card.cardId);
  }

  Future<void> _showPhoneDeckSheet(DeckSummaryModel initialDeck) async {
    await showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) {
        return Consumer(
          builder: (ctx, ref, _) {
            final scheme = Theme.of(ctx).colorScheme;
            final st = ref.watch(cardsProvider);
            final deck = st.decks
                    .where((d) => d.id == initialDeck.id)
                    .firstOrNull ??
                initialDeck;
            final cards = st.cardsForDeck(deck.id, query: '');
            return ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(ctx).size.height * 0.80,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 8, 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                deck.name,
                                style: const TextStyle(
                                  fontSize: 16.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                '到期 ${deck.dueCount} 张 · 共 ${cards.length} 张',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'FSRS 参数设置',
                          onPressed: () {
                            Navigator.of(ctx).pop();
                            _showDeckConfigDialog(deck);
                          },
                          icon: const Icon(Icons.tune_rounded),
                        ),
                        IconButton(
                          tooltip: '删除牌组',
                          onPressed: () async {
                            final deleted = await _confirmAndDeleteDeck(deck);
                            if (deleted && ctx.mounted) {
                              Navigator.of(ctx).pop();
                            }
                          },
                          icon: Icon(
                            Icons.delete_outline_rounded,
                            color: scheme.error,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: deck.dueCount == 0
                                ? null
                                : () {
                                    Navigator.of(ctx).pop();
                                    _openReview(
                                      deckId: deck.id,
                                      deckName: deck.name,
                                    );
                                  },
                            icon: const Icon(Icons.play_arrow_rounded, size: 18),
                            label: Text('FSRS 复习 (${deck.dueCount})'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: FilledButton.tonalIcon(
                            onPressed: cards.isEmpty
                                ? null
                                : () {
                                    Navigator.of(ctx).pop();
                                    _openReview(
                                      deckId: deck.id,
                                      deckName: deck.name,
                                      practice: true,
                                    );
                                  },
                            icon: const Icon(Icons.replay_rounded, size: 18),
                            label: Text('自由重温 (${cards.length})'),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Divider(height: 1),
                  Flexible(
                    child: cards.isEmpty
                        ? Padding(
                            padding: const EdgeInsets.all(24),
                            child: Center(
                              child: Text(
                                '此牌组暂无卡片',
                                style: TextStyle(color: scheme.onSurfaceVariant),
                              ),
                            ),
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.fromLTRB(20, 8, 12, 24),
                            itemCount: cards.length,
                            separatorBuilder: (_, _) =>
                                const Divider(height: 1),
                            itemBuilder: (_, idx) {
                              final c = cards[idx];
                              return InkWell(
                                onTap: () {
                                  Navigator.of(ctx).pop();
                                  _openReview(
                                    deckId: deck.id,
                                    deckName: deck.name,
                                    practice: true,
                                    startCardId: c.cardId,
                                  );
                                },
                                child: _CardPreviewListTile(
                                  card: c,
                                  onDelete: () => _confirmAndDeleteCard(c),
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  List<_DeckRowItem> _buildTreeRows(
    List<DeckSummaryModel> decks,
    List<StudyCardModel> allCards,
  ) {
    final now = DateTime.now().toUtc();
    final deckByName = {for (final d in decks) d.name: d};
    final allPaths = <String>{};
    for (final d in decks) {
      final parts = d.name.split('::');
      for (int i = 1; i <= parts.length; i++) {
        allPaths.add(parts.sublist(0, i).join('::'));
      }
    }
    final sortedPaths = allPaths.toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));

    final rows = <_DeckRowItem>[];
    for (final path in sortedPaths) {
      final parts = path.split('::');
      bool hiddenByCollapsedAncestor = false;
      for (int i = 1; i < parts.length; i++) {
        final anc = parts.sublist(0, i).join('::');
        if (_collapsedPaths.contains(anc)) {
          hiddenByCollapsedAncestor = true;
          break;
        }
      }
      if (hiddenByCollapsedAncestor) continue;

      final prefix = '$path::';
      final hasChildren = sortedPaths.any((p) => p.startsWith(prefix));
      int newCnt = 0;
      int learnCnt = 0;
      int revCnt = 0;
      int totalCnt = 0;
      for (final c in allCards) {
        if (c.deckName != path && !c.deckName.startsWith(prefix)) continue;
        totalCnt++;
        if (c.suspended || c.isBuriedAt(now)) continue;
        if (c.state == 'new') {
          newCnt++;
        } else if (c.state == 'learning' || c.state == 'relearning') {
          if (c.dueAt == null || !c.dueAt!.toUtc().isAfter(now)) learnCnt++;
        } else if (c.state == 'review') {
          if (c.dueAt == null || !c.dueAt!.toUtc().isAfter(now)) revCnt++;
        }
      }
      rows.add(
        _DeckRowItem(
          fullPath: path,
          label: parts.last,
          depth: parts.length - 1,
          hasChildren: hasChildren,
          newCount: newCnt,
          learningCount: learnCnt,
          reviewDueCount: revCnt,
          totalCount: totalCnt,
          deck: deckByName[path],
        ),
      );
    }
    return rows;
  }

  Future<void> _showDeckConfigDialog(DeckSummaryModel deck) async {
    final nameCtrl = TextEditingController(text: deck.name);
    double retention = deck.fsrsConfig.desiredRetention;
    final newLimitCtrl = TextEditingController(
      text: deck.fsrsConfig.dailyNewLimit.toString(),
    );
    final revLimitCtrl = TextEditingController(
      text: deck.fsrsConfig.dailyReviewLimit.toString(),
    );

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('牌组设置与 FSRS-5 参数'),
          content: SizedBox(
            width: 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(
                    labelText: '牌组路径（支持 :: 层级）',
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    const Text('目标记忆保留率'),
                    const Spacer(),
                    Text(
                      '${(retention * 100).round()}%',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
                Slider(
                  value: retention,
                  min: 0.75,
                  max: 0.96,
                  divisions: 21,
                  onChanged: (v) => setLocal(() => retention = v),
                ),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: newLimitCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: '每日新卡上限'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        controller: revLimitCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: '每日复习上限'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () async {
                final updatedCfg = FsrsConfigModel(
                  desiredRetention: double.parse(retention.toStringAsFixed(2)),
                  maximumInterval: deck.fsrsConfig.maximumInterval,
                  dailyNewLimit: int.tryParse(newLimitCtrl.text.trim()) ?? 20,
                  dailyReviewLimit:
                      int.tryParse(revLimitCtrl.text.trim()) ?? 200,
                  learningStepsMinutes: deck.fsrsConfig.learningStepsMinutes,
                  relearningStepsMinutes:
                      deck.fsrsConfig.relearningStepsMinutes,
                );
                final newName = nameCtrl.text.trim();
                Navigator.of(ctx).pop();
                await ref.read(cardsProvider.notifier).updateDeckFsrsConfig(
                      deck.id,
                      updatedCfg,
                      newName: newName != deck.name ? newName : null,
                    );
              },
              child: const Text('保存'),
            ),
          ],
        ),
      ),
    );
    nameCtrl.dispose();
    newLimitCtrl.dispose();
    revLimitCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final layout = AdaptiveLayoutInfo.of(context);
    final scheme = Theme.of(context).colorScheme;
    final state = ref.watch(cardsProvider);
    final notifier = ref.read(cardsProvider.notifier);

    final treeRows = _buildTreeRows(state.decks, state.allCards);
    final selectedDeck = state.selectedDeck;
    final visibleCards = state.cardsForDeck(state.selectedDeckId);

    final deckTreePane = ListView(
      padding: EdgeInsets.fromLTRB(
        layout.horizontalPadding,
        8,
        layout.isExpandedOrLarger ? 12 : layout.horizontalPadding,
        104,
      ),
      children: [
        // Balanced Top Summary & Action Card
        ShiyiSurfaceCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '今日待复习 ${state.totalDueCount} 张',
                          style: const TextStyle(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          state.offlineMode
                              ? '离线缓存 · 待同步 ${state.pendingLogs.length} 条'
                              : 'FSRS-5 调度 · 共 ${state.allCards.length} 张闪卡',
                          style: TextStyle(
                            fontSize: 12,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: '同步云端进度',
                    onPressed: state.syncing ? null : () => notifier.syncNow(),
                    icon: state.syncing
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Badge(
                            isLabelVisible: state.pendingLogs.isNotEmpty,
                            label: Text('${state.pendingLogs.length}'),
                            child: const Icon(Icons.sync_rounded),
                          ),
                  ),
                  if (!layout.isExpandedOrLarger)
                    IconButton(
                      tooltip: '统计热力图',
                      isSelected: _showStatsOnPhone,
                      onPressed: () => setState(
                        () => _showStatsOnPhone = !_showStatsOnPhone,
                      ),
                      icon: Icon(
                        _showStatsOnPhone
                            ? Icons.insights_rounded
                            : Icons.insights_outlined,
                        color: _showStatsOnPhone ? scheme.primary : null,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              // Primary Review Row: FSRS Due Review + Always-Available Free Cram Review
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: state.totalDueCount == 0
                          ? null
                          : () => _openReview(),
                      icon: const Icon(Icons.play_arrow_rounded, size: 18),
                      label: const Text('开始复习'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.tonalIcon(
                      onPressed: state.allCards.isEmpty
                          ? null
                          : () => _openReview(practice: true),
                      icon: const Icon(Icons.replay_rounded, size: 18),
                      label: const Text('自由重温'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              // Secondary Action Row: Equal-width Import + New Card
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => showImportCardsSheet(context),
                      icon: const Icon(Icons.upload_file_outlined, size: 17),
                      label: const Text('导入 CSV / .apkg'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => showCreateCardDialog(
                        context,
                        initialDeckName: selectedDeck?.name,
                      ),
                      icon: const Icon(Icons.add_rounded, size: 17),
                      label: const Text('新建卡片'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),

        if (state.statusBanner != null) ...[
          const SizedBox(height: 10),
          Material(
            color: scheme.secondaryContainer,
            borderRadius: BorderRadius.circular(14),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                children: [
                  Icon(Icons.info_outline,
                      size: 18, color: scheme.onSecondaryContainer),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      state.statusBanner!,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: scheme.onSecondaryContainer,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, size: 16),
                    visualDensity: VisualDensity.compact,
                    onPressed: notifier.clearBanner,
                  ),
                ],
              ),
            ),
          ),
        ],

        if (state.errorMessage != null) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: scheme.errorContainer,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              state.errorMessage!,
              style: TextStyle(color: scheme.onErrorContainer, fontSize: 12.5),
            ),
          ),
        ],

        if (!layout.isExpandedOrLarger && _showStatsOnPhone) ...[
          const SizedBox(height: 12),
          HeatmapAndForecastCard(stats: state.stats, compact: true),
        ],

        const SizedBox(height: 12),

        if (state.loading && treeRows.isEmpty)
          const Padding(
            padding: EdgeInsets.all(32),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (treeRows.isEmpty)
          ShiyiSurfaceCard(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                Icon(Icons.style_outlined, size: 42, color: scheme.primary),
                const SizedBox(height: 10),
                const Text(
                  '还没有闪卡牌组',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                Text(
                  '可直接导入 CSV / .apkg 牌组，或先导入演示牌组体验 FSRS-5 复习。',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    color: scheme.onSurfaceVariant,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () => showImportCardsSheet(context),
                        icon: const Icon(Icons.upload_file_outlined, size: 18),
                        label: const Text('导入闪卡'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton.tonalIcon(
                        onPressed: notifier.seedDemoDecks,
                        icon: const Icon(Icons.auto_awesome_outlined, size: 18),
                        label: const Text('演示牌组'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          )
        else
          for (final row in treeRows) ...[
            _DeckTreeTile(
              row: row,
              selected:
                  row.deck != null && row.deck!.id == state.selectedDeckId,
              collapsed: _collapsedPaths.contains(row.fullPath),
              onToggleCollapse: row.hasChildren
                  ? () => setState(() {
                        if (!_collapsedPaths.remove(row.fullPath)) {
                          _collapsedPaths.add(row.fullPath);
                        }
                      })
                  : null,
              onTap: () {
                if (row.deck != null) {
                  notifier.selectDeck(row.deck!.id);
                  if (!layout.isExpandedOrLarger) {
                    _showPhoneDeckSheet(row.deck!);
                  }
                } else if (row.hasChildren) {
                  setState(() {
                    if (!_collapsedPaths.remove(row.fullPath)) {
                      _collapsedPaths.add(row.fullPath);
                    }
                  });
                }
              },
              onPlay: row.deck != null && row.totalCount > 0
                  ? () => _openReview(
                        deckId: row.deck!.id,
                        deckName: row.deck!.name,
                        practice: row.dueCount == 0,
                      )
                  : null,
            ),
            const SizedBox(height: 8),
          ],
      ],
    );

    if (!layout.isExpandedOrLarger) {
      return deckTreePane;
    }

    // Wide Android Tablet / Desktop Web: 2-pane List-Detail workspace
    return Row(
      children: [
        SizedBox(width: 370, child: deckTreePane),
        const VerticalDivider(width: 1),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 36),
            children: [
              HeatmapAndForecastCard(stats: state.stats),
              const SizedBox(height: 16),
              if (selectedDeck != null) ...[
                ShiyiSurfaceCard(
                  isReadingSurface: true,
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  selectedDeck.name,
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleLarge
                                      ?.copyWith(fontWeight: FontWeight.w700),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '新卡 ${selectedDeck.newCount} · 学习中 ${selectedDeck.learningCount} · 待复习 ${selectedDeck.reviewDueCount} · 共 ${selectedDeck.totalCount} 张 · 目标记忆率 ${(selectedDeck.fsrsConfig.desiredRetention * 100).round()}%',
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: '牌组 FSRS 参数',
                            onPressed: () =>
                                _showDeckConfigDialog(selectedDeck),
                            icon: const Icon(Icons.tune_rounded),
                          ),
                          IconButton(
                            tooltip: '删除牌组',
                            onPressed: () => _confirmAndDeleteDeck(selectedDeck),
                            icon: Icon(
                              Icons.delete_outline_rounded,
                              color: scheme.error,
                            ),
                          ),
                          const SizedBox(width: 6),
                          FilledButton.tonalIcon(
                            onPressed: selectedDeck.totalCount == 0
                                ? null
                                : () => _openReview(
                                      deckId: selectedDeck.id,
                                      deckName: selectedDeck.name,
                                      practice: true,
                                    ),
                            icon: const Icon(Icons.replay_rounded, size: 18),
                            label: const Text('自由重温'),
                          ),
                          const SizedBox(width: 8),
                          FilledButton.icon(
                            onPressed: selectedDeck.dueCount == 0
                                ? null
                                : () => _openReview(
                                      deckId: selectedDeck.id,
                                      deckName: selectedDeck.name,
                                    ),
                            icon: const Icon(Icons.play_arrow_rounded),
                            label: Text('FSRS 复习 (${selectedDeck.dueCount})'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: _searchCtrl,
                        onChanged: notifier.setSearchQuery,
                        decoration: InputDecoration(
                          prefixIcon: const Icon(Icons.search_rounded),
                          hintText: '搜索当前牌组内的卡片（点击任意卡片可即时翻看）…',
                          isDense: true,
                          suffixIcon: state.searchQuery.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(Icons.clear, size: 18),
                                  onPressed: () {
                                    _searchCtrl.clear();
                                    notifier.setSearchQuery('');
                                  },
                                )
                              : null,
                        ),
                      ),
                      const SizedBox(height: 12),
                      if (visibleCards.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 20),
                          child: Center(
                            child: Text(
                              '当前筛选条件下没有闪卡',
                              style: TextStyle(color: scheme.onSurfaceVariant),
                            ),
                          ),
                        )
                      else
                        for (final c in visibleCards.take(40)) ...[
                          InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: () => _openReview(
                              deckId: selectedDeck.id,
                              deckName: selectedDeck.name,
                              practice: true,
                              startCardId: c.cardId,
                            ),
                            child: _CardPreviewListTile(
                              card: c,
                              onDelete: () => _confirmAndDeleteCard(c),
                            ),
                          ),
                          const Divider(height: 1),
                        ],
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _DeckTreeTile extends StatelessWidget {
  const _DeckTreeTile({
    required this.row,
    required this.selected,
    required this.collapsed,
    this.onToggleCollapse,
    required this.onTap,
    this.onPlay,
  });

  final _DeckRowItem row;
  final bool selected;
  final bool collapsed;
  final VoidCallback? onToggleCollapse;
  final VoidCallback onTap;
  final VoidCallback? onPlay;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final leftIndent = (row.depth * 18.0).clamp(0.0, 54.0);

    return Padding(
      padding: EdgeInsets.only(left: leftIndent),
      child: ShiyiSurfaceCard(
        onTap: onTap,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            if (row.hasChildren)
              InkWell(
                onTap: onToggleCollapse,
                borderRadius: BorderRadius.circular(12),
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Icon(
                    collapsed
                        ? Icons.chevron_right_rounded
                        : Icons.expand_more_rounded,
                    size: 20,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              )
            else
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Icon(
                  Icons.layers_outlined,
                  size: 18,
                  color: selected ? scheme.primary : scheme.onSurfaceVariant,
                ),
              ),
            const SizedBox(width: 6),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    row.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                      color: selected ? scheme.primary : null,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Wrap(
                    spacing: 8,
                    runSpacing: 2,
                    children: [
                      Text(
                        '新 ${row.newCount}',
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: Colors.blue,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        '学 ${row.learningCount}',
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: Colors.orange,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        '复 ${row.reviewDueCount}',
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: Colors.green,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        '共 ${row.totalCount}',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (onPlay != null)
              IconButton(
                tooltip: row.dueCount > 0 ? '开始 FSRS 复习' : '自由重温此牌组',
                onPressed: onPlay,
                icon: Icon(
                  row.dueCount > 0
                      ? Icons.play_circle_outline_rounded
                      : Icons.replay_circle_filled_outlined,
                  color: row.dueCount > 0
                      ? scheme.primary
                      : scheme.onSurfaceVariant,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _CardPreviewListTile extends StatelessWidget {
  const _CardPreviewListTile({required this.card, this.onDelete});
  final StudyCardModel card;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final stateLabel = switch (card.state) {
      'new' => '新卡',
      'learning' => '学习中',
      'relearning' => '重学中',
      _ => '复习 (${card.scheduledDays}天)',
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  card.primaryPreviewText,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (card.secondaryPreviewText.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    card.secondaryPreviewText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  card.suspended ? '已暂停' : stateLabel,
                  style: TextStyle(
                    fontSize: 11,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
              if (card.noteTypeKind == 'cloze')
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Text(
                    'Cloze c${card.templateOrd + 1}',
                    style: TextStyle(fontSize: 10.5, color: scheme.primary),
                  ),
                ),
            ],
          ),
          if (onDelete != null) ...[
            const SizedBox(width: 2),
            IconButton(
              tooltip: '删除闪卡',
              visualDensity: VisualDensity.compact,
              onPressed: onDelete,
              icon: Icon(
                Icons.delete_outline_rounded,
                size: 19,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
