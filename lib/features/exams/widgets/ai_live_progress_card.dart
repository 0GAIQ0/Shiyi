import 'dart:async';

import 'package:material_ui/material_ui.dart';

/// Semantic task kind controlling the warm classroom-style rotating messages.
enum AiActivityKind {
  grade,
  solve,
  followup,
  notebookLookup,
  crop,
  answerKey,
}

/// Optional real-time stage snapshot polled from `/exams/ai-progress/{job_id}`
/// (lightweight stage metadata only — never streams raw thinking text).
class AiLiveStageSnapshot {
  const AiLiveStageSnapshot({
    this.phase = 'preparing',
    this.stage = '',
    this.model = '',
  });

  final String phase; // preparing | connecting | thinking | generating | refining | done
  final String stage;
  final String model;
}

/// Calm, anxiety-relieving AI activity card showing warm rotating teacher-style
/// descriptions ("AI 老师正在思考…", "AI 老师正在书写板书…"), real backend phase
/// indicators, and a smooth elapsed timer — never dumping raw chain-of-thought.
class AiLiveProgressCard extends StatefulWidget {
  const AiLiveProgressCard({
    super.key,
    required this.kind,
    this.jobId,
    this.pollProgress,
    this.modelHint = '',
    this.compact = false,
  });

  final AiActivityKind kind;
  final String? jobId;
  final Future<AiLiveStageSnapshot?> Function(String jobId)? pollProgress;
  final String modelHint;
  final bool compact;

  @override
  State<AiLiveProgressCard> createState() => _AiLiveProgressCardState();
}

class _AiLiveProgressCardState extends State<AiLiveProgressCard> {
  static const Map<AiActivityKind, List<(IconData, String)>> _messagesByKind = {
    AiActivityKind.grade: [
      (Icons.menu_book_outlined, 'AI 老师正在仔细审阅原题与你的作答…'),
      (Icons.psychology_alt_outlined, 'AI 老师正在思考解题思路与关键采分点…'),
      (Icons.edit_note_rounded, 'AI 老师正在红笔逐步骤核对推导过程…'),
      (Icons.calculate_outlined, 'AI 老师正在校验公式符号与计算结果…'),
      (Icons.draw_outlined, 'AI 老师正在书写板书与标准分步详解…'),
    ],
    AiActivityKind.solve: [
      (Icons.visibility_outlined, 'AI 老师正在端详题干条件与配套图示…'),
      (Icons.psychology_alt_outlined, 'AI 老师正在思考最优解题切入点…'),
      (Icons.functions_rounded, 'AI 老师正在推演关键公式与中间步骤…'),
      (Icons.draw_outlined, 'AI 老师正在书写清晰板书与分步解答…'),
      (Icons.fact_check_outlined, 'AI 老师正在复核最终答案与公式排版…'),
    ],
    AiActivityKind.followup: [
      (Icons.forum_outlined, 'AI 老师正在回顾这道题的上下文…'),
      (Icons.psychology_alt_outlined, 'AI 老师正在思考怎么把这一步讲得更透彻…'),
      (Icons.draw_outlined, 'AI 老师正在书写补充板书回答你的追问…'),
    ],
    AiActivityKind.notebookLookup: [
      (Icons.bolt_rounded, 'AI 老师正在按题号索引快速翻找原题…'),
      (Icons.library_books_outlined, 'AI 老师正在核对参考答案与笔记要点…'),
      (Icons.psychology_alt_outlined, 'AI 老师正在思考你的作答并组织讲解…'),
      (Icons.draw_outlined, 'AI 老师正在书写单题板书与解析…'),
    ],
    AiActivityKind.crop: [
      (Icons.document_scanner_outlined, 'AI 老师正在端详整页试卷版式与标题…'),
      (Icons.straighten_rounded, 'AI 老师正在对照坐标标尺仔细画切题框…'),
      (Icons.crop_outlined, 'AI 老师正在确认每道题的选项与配套插图…'),
      (Icons.auto_fix_high_rounded, 'AI 老师正在精修边界确保不漏字不漏图…'),
    ],
    AiActivityKind.answerKey: [
      (Icons.photo_filter_outlined, 'AI 老师正在阅读你上传的参考答案页…'),
      (Icons.draw_outlined, 'AI 老师正在逐题抄录公式与连写选择题…'),
      (Icons.rule_folder_outlined, 'AI 老师正在把答案精准对应回每道题目…'),
    ],
  };

  Timer? _tickTimer;
  Timer? _cycleTimer;
  Timer? _pollTimer;
  final Stopwatch _stopwatch = Stopwatch();
  int _cycleIdx = 0;
  AiLiveStageSnapshot? _live;
  bool _pollingInFlight = false;

  @override
  void initState() {
    super.initState();
    _stopwatch.start();
    _tickTimer = Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (mounted) setState(() {});
    });
    _cycleTimer = Timer.periodic(const Duration(milliseconds: 2800), (_) {
      if (!mounted) return;
      final list = _messagesByKind[widget.kind]!;
      setState(() => _cycleIdx = (_cycleIdx + 1) % list.length);
    });
    _startPollingIfNeeded();
  }

  @override
  void didUpdateWidget(covariant AiLiveProgressCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.jobId != widget.jobId) {
      _pollTimer?.cancel();
      _live = null;
      _startPollingIfNeeded();
    }
  }

  void _startPollingIfNeeded() {
    final jid = widget.jobId;
    final poller = widget.pollProgress;
    if (jid == null || jid.isEmpty || poller == null) return;
    Future<void> pollOnce() async {
      if (_pollingInFlight || !mounted) return;
      _pollingInFlight = true;
      try {
        final snap = await poller(jid);
        if (mounted && snap != null && snap.stage.isNotEmpty) {
          setState(() => _live = snap);
        }
      } catch (_) {
        // Silently ignore transient polling hiccups; local cycling keeps UI smooth
      } finally {
        _pollingInFlight = false;
      }
    }

    pollOnce();
    _pollTimer = Timer.periodic(
      const Duration(milliseconds: 1100),
      (_) => pollOnce(),
    );
  }

  @override
  void dispose() {
    _tickTimer?.cancel();
    _cycleTimer?.cancel();
    _pollTimer?.cancel();
    _stopwatch.stop();
    super.dispose();
  }

  int _phaseStepIndex(String? phase) {
    return switch (phase) {
      'preparing' || 'connecting' => 0,
      'thinking' => 1,
      'generating' => 2,
      'refining' || 'done' => 3,
      _ => (_cycleIdx.clamp(0, 3)),
    };
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final list = _messagesByKind[widget.kind]!;
    final (cycleIcon, cycleText) = list[_cycleIdx % list.length];
    final secs = _stopwatch.elapsed.inSeconds;
    final liveStage = (_live?.stage ?? '').trim();
    final liveModel = (_live?.model ?? '').trim().isNotEmpty
        ? _live!.model
        : widget.modelHint.trim();

    // Alternate or pair real backend stage (when streaming advances) with warm cycling text
    final bool showLiveAsHeadline =
        liveStage.isNotEmpty && _cycleIdx % 2 == 0;
    final headline = showLiveAsHeadline ? liveStage : cycleText;
    final headlineIcon = showLiveAsHeadline
        ? switch (_live?.phase) {
            'thinking' => Icons.psychology_alt_outlined,
            'generating' => Icons.draw_outlined,
            'refining' => Icons.auto_fix_high_rounded,
            _ => cycleIcon,
          }
        : cycleIcon;

    final stepIdx = _phaseStepIndex(_live?.phase);
    const stepLabels = ['读题', '思考', '板书', '整理'];

    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(
        horizontal: widget.compact ? 11 : 14,
        vertical: widget.compact ? 9 : 12,
      ),
      decoration: BoxDecoration(
        color: scheme.primaryContainer.withValues(alpha: 0.30),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: scheme.primary.withValues(alpha: 0.24),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2.2,
                  color: scheme.primary,
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 360),
                  transitionBuilder: (child, anim) => FadeTransition(
                    opacity: anim,
                    child: SlideTransition(
                      position: Tween<Offset>(
                        begin: const Offset(0, 0.20),
                        end: Offset.zero,
                      ).animate(anim),
                      child: child,
                    ),
                  ),
                  child: Row(
                    key: ValueKey(headline),
                    children: [
                      Icon(headlineIcon, size: 15, color: scheme.primary),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          headline,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: widget.compact ? 12.2 : 13,
                            fontWeight: FontWeight.w600,
                            color: scheme.onSurface,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: scheme.surface.withValues(alpha: 0.85),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '已用 ${secs}s',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: scheme.primary,
                  ),
                ),
              ),
            ],
          ),
          if (!widget.compact) ...[
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                minHeight: 3.5,
                backgroundColor: scheme.primary.withValues(alpha: 0.12),
              ),
            ),
            const SizedBox(height: 7),
            Row(
              children: [
                for (int i = 0; i < stepLabels.length; i++) ...[
                  if (i > 0)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Text(
                        '·',
                        style: TextStyle(
                          color: scheme.onSurfaceVariant.withValues(alpha: 0.5),
                          fontSize: 11,
                        ),
                      ),
                    ),
                  Text(
                    stepLabels[i],
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight:
                          i == stepIdx ? FontWeight.w700 : FontWeight.w500,
                      color: i <= stepIdx
                          ? scheme.primary
                          : scheme.onSurfaceVariant.withValues(alpha: 0.65),
                    ),
                  ),
                ],
                const Spacer(),
                if (liveModel.isNotEmpty)
                  Flexible(
                    child: Text(
                      liveModel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
