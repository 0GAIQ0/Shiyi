import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/layout/window_size_class.dart';
import '../../../core/widgets/shiyi_surface_card.dart';
import '../../auth/providers/auth_provider.dart';
import '../domain/fsrs_scheduler.dart';
import '../models/card_models.dart';
import '../providers/cards_provider.dart';
import '../widgets/card_content_renderer.dart';

class _UndoEntry {
  const _UndoEntry({
    required this.previousCard,
    required this.reviewLogId,
    required this.previousQueue,
    required this.previousIndex,
  });

  final StudyCardModel previousCard;
  final String reviewLogId;
  final List<StudyCardModel> previousQueue;
  final int previousIndex;
}

class ReviewScreen extends ConsumerStatefulWidget {
  const ReviewScreen({
    super.key,
    this.deckId,
    this.deckName,
    this.practiceMode = false,
    this.startCardId,
  });

  final String? deckId;
  final String? deckName;
  final bool practiceMode;
  final String? startCardId;

  @override
  ConsumerState<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends ConsumerState<ReviewScreen> {
  final FocusNode _keyboardFocus = FocusNode();
  List<StudyCardModel> _queue = const [];
  final List<_UndoEntry> _undoStack = [];
  late bool _isPracticeMode;
  int _practiceIndex = 0;
  bool _showAnswer = false;
  bool _showFsrsInPractice = false;
  int _reviewedCount = 0;
  int _againCount = 0;
  int _initialCount = 0;
  double _fontSize = 18.0;
  DateTime _cardShownAt = DateTime.now();

  @override
  void initState() {
    super.initState();
    _isPracticeMode = widget.practiceMode;
    _initQueue();
  }

  void _initQueue() {
    final state = ref.read(cardsProvider);
    if (_isPracticeMode) {
      final all = state.practiceQueueForDeck(
        widget.deckId,
        startCardId: widget.startCardId,
      );
      _queue = List<StudyCardModel>.from(all);
      _practiceIndex = 0;
    } else {
      final due = state.dueQueueForDeck(widget.deckId);
      _queue = List<StudyCardModel>.from(due);
      _practiceIndex = 0;
    }
    _initialCount = _queue.length;
    _showAnswer = false;
    _showFsrsInPractice = false;
    _cardShownAt = DateTime.now();
  }

  void _switchToPracticeMode() {
    setState(() {
      _isPracticeMode = true;
      _initQueue();
    });
  }

  @override
  void dispose() {
    _keyboardFocus.dispose();
    super.dispose();
  }

  StudyCardModel? get _currentCard {
    if (_queue.isEmpty) return null;
    if (_isPracticeMode) {
      if (_practiceIndex < 0 || _practiceIndex >= _queue.length) return null;
      return _queue[_practiceIndex];
    }
    return _queue.first;
  }

  /// Toggles smoothly between Front and Back so the user can flip back anytime!
  void _toggleFlip() {
    if (_currentCard == null) return;
    setState(() => _showAnswer = !_showAnswer);
  }

  void _practicePrev() {
    if (!_isPracticeMode || _queue.isEmpty) return;
    setState(() {
      _practiceIndex = (_practiceIndex - 1 + _queue.length) % _queue.length;
      _showAnswer = false;
      _showFsrsInPractice = false;
      _cardShownAt = DateTime.now();
    });
  }

  void _practiceNext() {
    if (!_isPracticeMode || _queue.isEmpty) return;
    setState(() {
      _practiceIndex = (_practiceIndex + 1) % _queue.length;
      _showAnswer = false;
      _showFsrsInPractice = false;
      _reviewedCount++;
      _cardShownAt = DateTime.now();
    });
  }

  Future<void> _rate(int rating) async {
    final card = _currentCard;
    if (card == null) return;
    if (!_showAnswer) {
      setState(() => _showAnswer = true);
      return;
    }

    final snapshotQueue = List<StudyCardModel>.from(_queue);
    final snapshotIndex = _practiceIndex;
    final durationMs =
        DateTime.now().difference(_cardShownAt).inMilliseconds.clamp(0, 300000);

    final (updated, log) = await ref.read(cardsProvider.notifier).recordReview(
          card: card,
          rating: rating,
          durationMs: durationMs,
        );

    if (!mounted) return;

    if (_isPracticeMode) {
      final nextQueue = List<StudyCardModel>.from(_queue);
      nextQueue[_practiceIndex] = updated;
      setState(() {
        _undoStack.add(
          _UndoEntry(
            previousCard: card,
            reviewLogId: log.id,
            previousQueue: snapshotQueue,
            previousIndex: snapshotIndex,
          ),
        );
        _queue = nextQueue;
        _practiceIndex = (_practiceIndex + 1) % nextQueue.length;
        _showAnswer = false;
        _showFsrsInPractice = false;
        _reviewedCount++;
        if (rating == FsrsScheduler.ratingAgain) _againCount++;
        _cardShownAt = DateTime.now();
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          duration: const Duration(milliseconds: 1400),
          content: Text(
            '已更新 FSRS 调度：下次间隔 ${FsrsScheduler.formatIntervalLabel(updated.dueAt ?? DateTime.now(), DateTime.now())}',
          ),
        ),
      );
      return;
    }

    final nextQueue = List<StudyCardModel>.from(_queue)..removeAt(0);
    // Keep intraday learning/relearning cards inside the current review session!
    final now = DateTime.now().toUtc();
    if ((updated.state == 'learning' || updated.state == 'relearning') &&
        updated.dueAt != null &&
        updated.dueAt!.difference(now).inMinutes <= 30) {
      final insertIdx = nextQueue.length >= 2 ? 2 : nextQueue.length;
      nextQueue.insert(insertIdx, updated);
    }

    setState(() {
      _undoStack.add(
        _UndoEntry(
          previousCard: card,
          reviewLogId: log.id,
          previousQueue: snapshotQueue,
          previousIndex: snapshotIndex,
        ),
      );
      _queue = nextQueue;
      _showAnswer = false;
      _reviewedCount++;
      if (rating == FsrsScheduler.ratingAgain) _againCount++;
      _cardShownAt = DateTime.now();
    });
  }

  Future<void> _undo() async {
    if (_undoStack.isEmpty) return;
    final last = _undoStack.removeLast();
    await ref.read(cardsProvider.notifier).undoLocalReview(
          previousCard: last.previousCard,
          reviewLogId: last.reviewLogId,
        );
    if (mounted) {
      setState(() {
        _queue = last.previousQueue;
        _practiceIndex = last.previousIndex;
        _showAnswer = false;
        _showFsrsInPractice = false;
        if (_reviewedCount > 0) _reviewedCount--;
        _cardShownAt = DateTime.now();
      });
    }
  }

  Future<void> _suspendOrBury({bool suspend = false, bool bury = false}) async {
    final card = _currentCard;
    if (card == null) return;
    await ref.read(cardsProvider.notifier).suspendOrBuryCard(
          card,
          suspended: suspend ? true : null,
          buryToday: bury,
        );
    if (mounted) {
      final nextQueue = List<StudyCardModel>.from(_queue);
      if (_isPracticeMode) {
        nextQueue.removeAt(_practiceIndex);
        if (_practiceIndex >= nextQueue.length && nextQueue.isNotEmpty) {
          _practiceIndex = 0;
        }
      } else {
        nextQueue.removeAt(0);
      }
      setState(() {
        _queue = nextQueue;
        _showAnswer = false;
        _cardShownAt = DateTime.now();
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(suspend ? '已暂停该卡片' : '已搁置至明日再复习')),
      );
    }
  }

  Future<void> _confirmAndDeleteCurrentCard() async {
    final card = _currentCard;
    if (card == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('确认删除此闪卡？'),
        content: Text(
          card.primaryPreviewText.isNotEmpty
              ? '「${card.primaryPreviewText}」删除后不可恢复。'
              : '删除后该闪卡将被永久移除。',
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
    if (confirmed != true || !mounted) return;
    final ok = await ref.read(cardsProvider.notifier).deleteCard(card.cardId);
    if (!ok || !mounted) return;
    final nextQueue = List<StudyCardModel>.from(_queue);
    if (_isPracticeMode) {
      if (_practiceIndex < nextQueue.length) {
        nextQueue.removeAt(_practiceIndex);
      }
      if (_practiceIndex >= nextQueue.length && nextQueue.isNotEmpty) {
        _practiceIndex = 0;
      }
    } else if (nextQueue.isNotEmpty) {
      nextQueue.removeAt(0);
    }
    setState(() {
      _queue = nextQueue;
      _showAnswer = false;
      _cardShownAt = DateTime.now();
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('已删除该闪卡')),
    );
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.space || key == LogicalKeyboardKey.enter) {
      _toggleFlip();
      return KeyEventResult.handled;
    }
    if (_isPracticeMode) {
      if (key == LogicalKeyboardKey.arrowLeft) {
        _practicePrev();
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.arrowRight) {
        _practiceNext();
        return KeyEventResult.handled;
      }
    }
    if (_showAnswer) {
      if (key == LogicalKeyboardKey.digit1) {
        _rate(FsrsScheduler.ratingAgain);
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.digit2) {
        _rate(FsrsScheduler.ratingHard);
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.digit3) {
        _rate(FsrsScheduler.ratingGood);
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.digit4) {
        _rate(FsrsScheduler.ratingEasy);
        return KeyEventResult.handled;
      }
    }
    if (key == LogicalKeyboardKey.keyZ &&
        HardwareKeyboard.instance.isControlPressed) {
      _undo();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final cardsState = ref.watch(cardsProvider);
    final serverBaseUrl = ref.watch(authProvider).serverUrl;
    final card = _currentCard;
    final totalAvailableInDeck =
        cardsState.practiceQueueForDeck(widget.deckId).length;

    final newLeft = _queue.where((c) => c.state == 'new').length;
    final learnLeft = _queue
        .where((c) => c.state == 'learning' || c.state == 'relearning')
        .length;
    final reviewLeft = _queue.where((c) => c.state == 'review').length;
    final double progress;
    if (_isPracticeMode) {
      progress = _queue.isEmpty ? 1.0 : (_practiceIndex + 1) / _queue.length;
    } else {
      progress = _initialCount == 0
          ? 1.0
          : ((_initialCount - _queue.length).clamp(0, _initialCount) /
              _initialCount);
    }

    final deckCfg = card == null
        ? const FsrsConfigModel()
        : (cardsState.decks
                .where((d) => d.id == card.deckId)
                .map((d) => d.fsrsConfig)
                .firstOrNull ??
            const FsrsConfigModel());
    final previews = card == null
        ? const <String, String>{}
        : FsrsScheduler.previewIntervals(card, config: deckCfg);

    return Focus(
      focusNode: _keyboardFocus,
      autofocus: true,
      onKeyEvent: _handleKeyEvent,
      child: Scaffold(
        appBar: AppBar(
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.deckName ?? '全部闪卡',
                style:
                    const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                overflow: TextOverflow.ellipsis,
              ),
              Text(
                _isPracticeMode
                    ? '自由重温模式 · 第 ${_queue.isEmpty ? 0 : _practiceIndex + 1} / ${_queue.length} 张（点击卡片正反切换）'
                    : (cardsState.pendingLogs.isEmpty
                        ? 'FSRS-5 记忆调度 · 点击卡片可正反翻转'
                        : '待同步离线复习 ${cardsState.pendingLogs.length} 条'),
                style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant),
              ),
            ],
          ),
          actions: [
            IconButton(
              tooltip: '撤销上一张 (Ctrl+Z)',
              onPressed: _undoStack.isEmpty ? null : _undo,
              icon: const Icon(Icons.undo_rounded),
            ),
            IconButton(
              tooltip: '字号调节',
              onPressed: () {
                setState(() {
                  _fontSize = _fontSize >= 22 ? 16 : _fontSize + 2;
                });
              },
              icon: const Icon(Icons.format_size_rounded),
            ),
            if (card != null)
              PopupMenuButton<String>(
                onSelected: (v) {
                  if (v == 'toggle_mode') {
                    setState(() {
                      _isPracticeMode = !_isPracticeMode;
                      _initQueue();
                    });
                  }
                  if (v == 'bury') _suspendOrBury(bury: true);
                  if (v == 'suspend') _suspendOrBury(suspend: true);
                  if (v == 'delete') _confirmAndDeleteCurrentCard();
                },
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: 'toggle_mode',
                    child: Text(
                      _isPracticeMode ? '切回 FSRS 到期模式' : '切换为自由重温全部卡片',
                    ),
                  ),
                  const PopupMenuItem(value: 'bury', child: Text('搁置至明日 (Bury)')),
                  const PopupMenuItem(
                      value: 'suspend', child: Text('暂停此卡 (Suspend)')),
                  const PopupMenuDivider(),
                  PopupMenuItem(
                    value: 'delete',
                    child: Row(
                      children: [
                        Icon(
                          Icons.delete_outline_rounded,
                          size: 18,
                          color: scheme.error,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '删除此卡片',
                          style: TextStyle(color: scheme.error),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
          ],
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(4),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 3.5,
            ),
          ),
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: AdaptiveLayoutInfo.maxFlashcardWidth,
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                child: card == null
                    ? _SessionCompleteView(
                        reviewedCount: _reviewedCount,
                        againCount: _againCount,
                        pendingCount: cardsState.pendingLogs.length,
                        canUndo: _undoStack.isNotEmpty,
                        totalAvailableInDeck: totalAvailableInDeck,
                        onUndo: _undo,
                        onStartPractice: _switchToPracticeMode,
                        onDone: () => Navigator.of(context).pop(),
                      )
                    : Column(
                        children: [
                          // Queue counters & flip status pill
                          Row(
                            children: [
                              if (_isPracticeMode)
                                _QueuePill(
                                  label:
                                      '自由重温 ${_practiceIndex + 1}/${_queue.length}',
                                  color: scheme.primary,
                                )
                              else ...[
                                _QueuePill(
                                  label: '新 $newLeft',
                                  color: Colors.blue,
                                ),
                                const SizedBox(width: 6),
                                _QueuePill(
                                  label: '学 $learnLeft',
                                  color: Colors.orange,
                                ),
                                const SizedBox(width: 6),
                                _QueuePill(
                                  label: '复 $reviewLeft',
                                  color: Colors.green,
                                ),
                              ],
                              const Spacer(),
                              TextButton.icon(
                                style: TextButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                  ),
                                ),
                                onPressed: _toggleFlip,
                                icon: Icon(
                                  _showAnswer
                                      ? Icons.flip_to_front_rounded
                                      : Icons.flip_to_back_rounded,
                                  size: 16,
                                ),
                                label: Text(
                                  _showAnswer ? '翻回正面' : '查看背面',
                                  style: const TextStyle(fontSize: 12.5),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          // Main golden-width reading card (tap anywhere flips front <-> back!)
                          Expanded(
                            child: ShiyiSurfaceCard(
                              isReadingSurface: true,
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Expanded(
                                    child: CardContentRenderer(
                                      card: card,
                                      showAnswer: _showAnswer,
                                      serverBaseUrl: serverBaseUrl,
                                      fontSize: _fontSize,
                                      onTapCard: _toggleFlip,
                                    ),
                                  ),
                                  if (card.tags.isNotEmpty)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 6),
                                      child: Wrap(
                                        spacing: 6,
                                        runSpacing: 4,
                                        children: [
                                          for (final t in card.tags.take(5))
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 8,
                                                vertical: 2,
                                              ),
                                              decoration: BoxDecoration(
                                                color:
                                                    scheme.surfaceContainerLow,
                                                borderRadius:
                                                    BorderRadius.circular(8),
                                              ),
                                              child: Text(
                                                '#$t',
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  color:
                                                      scheme.onSurfaceVariant,
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),
                          // Bottom Controls
                          if (_isPracticeMode)
                            _buildPracticeControls(scheme, previews)
                          else if (!_showAnswer)
                            SizedBox(
                              width: double.infinity,
                              height: 52,
                              child: FilledButton.icon(
                                onPressed: _toggleFlip,
                                icon: const Icon(Icons.visibility_outlined),
                                label: const Text(
                                  '显示答案（点击卡片或按 Space）',
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            )
                          else
                            _buildFsrsRatingRow(scheme, previews),
                        ],
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPracticeControls(
    ColorScheme scheme,
    Map<String, String> previews,
  ) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (_showAnswer && _showFsrsInPractice) ...[
          _buildFsrsRatingRow(scheme, previews),
          const SizedBox(height: 10),
        ],
        Row(
          children: [
            SizedBox(
              height: 48,
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                ),
                onPressed: _queue.length <= 1 ? null : _practicePrev,
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.chevron_left_rounded, size: 20),
                    SizedBox(width: 2),
                    Text('上一张', softWrap: false),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: SizedBox(
                height: 48,
                child: FilledButton.tonalIcon(
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                  ),
                  onPressed: _toggleFlip,
                  icon: Icon(
                    _showAnswer
                        ? Icons.flip_to_front_rounded
                        : Icons.visibility_outlined,
                    size: 18,
                  ),
                  label: Text(
                    _showAnswer ? '翻回正面' : '显示答案',
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.fade,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              height: 48,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                ),
                onPressed: _queue.length <= 1 ? null : _practiceNext,
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('下一张', softWrap: false),
                    SizedBox(width: 2),
                    Icon(Icons.chevron_right_rounded, size: 20),
                  ],
                ),
              ),
            ),
          ],
        ),
        if (_showAnswer)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
              ),
              onPressed: () =>
                  setState(() => _showFsrsInPractice = !_showFsrsInPractice),
              icon: Icon(
                _showFsrsInPractice
                    ? Icons.expand_more_rounded
                    : Icons.tune_rounded,
                size: 16,
              ),
              label: Text(
                _showFsrsInPractice ? '收起 FSRS 重新评分' : '需要同步更新 FSRS 记忆间隔？',
                style: const TextStyle(fontSize: 12),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildFsrsRatingRow(
    ColorScheme scheme,
    Map<String, String> previews,
  ) {
    return Row(
      children: [
        _RatingButton(
          shortcut: '1',
          label: '重来',
          interval: previews['1'] ?? '1分钟',
          tint: Colors.red.shade600,
          onTap: () => _rate(FsrsScheduler.ratingAgain),
        ),
        const SizedBox(width: 8),
        _RatingButton(
          shortcut: '2',
          label: '困难',
          interval: previews['2'] ?? '6分钟',
          tint: Colors.orange.shade700,
          onTap: () => _rate(FsrsScheduler.ratingHard),
        ),
        const SizedBox(width: 8),
        _RatingButton(
          shortcut: '3',
          label: '良好',
          interval: previews['3'] ?? '10分钟',
          tint: Colors.green.shade700,
          onTap: () => _rate(FsrsScheduler.ratingGood),
        ),
        const SizedBox(width: 8),
        _RatingButton(
          shortcut: '4',
          label: '简单',
          interval: previews['4'] ?? '4天',
          tint: scheme.primary,
          onTap: () => _rate(FsrsScheduler.ratingEasy),
        ),
      ],
    );
  }
}

class _QueuePill extends StatelessWidget {
  const _QueuePill({required this.label, required this.color});
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}

class _RatingButton extends StatelessWidget {
  const _RatingButton({
    required this.shortcut,
    required this.label,
    required this.interval,
    required this.tint,
    required this.onTap,
  });

  final String shortcut;
  final String label;
  final String interval;
  final Color tint;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Material(
        color: tint.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 4),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: tint.withValues(alpha: 0.35)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: tint,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  interval,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: tint.withValues(alpha: 0.85),
                  ),
                ),
                Text(
                  '[$shortcut]',
                  style: TextStyle(
                    fontSize: 10,
                    color: tint.withValues(alpha: 0.55),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SessionCompleteView extends StatelessWidget {
  const _SessionCompleteView({
    required this.reviewedCount,
    required this.againCount,
    required this.pendingCount,
    required this.canUndo,
    required this.totalAvailableInDeck,
    required this.onUndo,
    required this.onStartPractice,
    required this.onDone,
  });

  final int reviewedCount;
  final int againCount;
  final int pendingCount;
  final bool canUndo;
  final int totalAvailableInDeck;
  final VoidCallback onUndo;
  final VoidCallback onStartPractice;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final accuracy = reviewedCount == 0
        ? 100
        : (((reviewedCount - againCount) / reviewedCount) * 100).round();

    return Center(
      child: ShiyiSurfaceCard(
        isReadingSurface: true,
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.celebration_outlined, size: 48, color: scheme.primary),
            const SizedBox(height: 12),
            Text(
              reviewedCount == 0 ? '当前暂无 FSRS 到期闪卡' : '本轮到期复习完成！',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
            const SizedBox(height: 8),
            Text(
              reviewedCount == 0
                  ? '牌组内的卡片目前都在 FSRS 记忆保护期内，你仍可随时进入「自由重温」即时翻看或重新评分。'
                  : '本次共复习 $reviewedCount 次，记住率约 $accuracy%'
                      '${pendingCount > 0 ? "（$pendingCount 条离线记录将在联网后同步）" : ""}。',
              textAlign: TextAlign.center,
              style: TextStyle(color: scheme.onSurfaceVariant, height: 1.5),
            ),
            const SizedBox(height: 18),
            if (totalAvailableInDeck > 0) ...[
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: onStartPractice,
                  icon: const Icon(Icons.replay_rounded),
                  label: Text('自由重温全部 $totalAvailableInDeck 张卡片（无视保护期）'),
                ),
              ),
              const SizedBox(height: 10),
            ],
            Row(
              children: [
                if (canUndo) ...[
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: onUndo,
                      icon: const Icon(Icons.undo_rounded, size: 18),
                      label: const Text('撤销上一张'),
                    ),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: FilledButton.tonalIcon(
                    onPressed: onDone,
                    icon: const Icon(Icons.arrow_back_rounded, size: 18),
                    label: const Text('返回牌组'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
