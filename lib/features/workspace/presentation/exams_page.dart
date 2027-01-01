import 'dart:ui' show PointerDeviceKind;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/layout/window_size_class.dart';
import '../../../core/widgets/shiyi_surface_card.dart';
import '../../auth/providers/auth_provider.dart';
import '../../exams/models/exam_models.dart';
import '../../exams/presentation/mistake_to_flashcard_dialog.dart';
import '../../exams/presentation/upload_exam_sheet.dart';
import '../../exams/providers/exams_provider.dart';
import '../../exams/widgets/ai_live_progress_card.dart';
import '../../exams/widgets/exam_image_lightbox.dart';
import '../../exams/widgets/exam_math_renderer.dart';

class ExamsPage extends ConsumerStatefulWidget {
  const ExamsPage({super.key});

  @override
  ConsumerState<ExamsPage> createState() => _ExamsPageState();
}

class _ExamsPageState extends ConsumerState<ExamsPage> {
  int _modeIndex = 0; // 0 = 试卷刷题, 1 = 题号速查, 2 = 错题本
  int _answerMode = 0; // 0 = 手写作答批改, 1 = AI 直接解答
  double _splitFraction = 0.48;
  String? _paperSectionFilter;
  String? _mistakeSubjectFilter;
  String? _mistakeStatusFilter;

  // Answer submission & direct solve form state
  final _answerTextCtrl = TextEditingController();
  final _solvePromptCtrl = TextEditingController();
  final _refAnswerCtrl = TextEditingController();
  final _followupCtrl = TextEditingController();
  final List<(String filename, Uint8List bytes)> _answerPhotos = [];
  double _maxScore = 0.0; // 0.0 = AI auto-detects printed score & question type
  String? _lastBoundQuestionId;

  // NotebookLM-style low-token Notein / Offline lookup state
  final _lookupQueryCtrl = TextEditingController();
  final _questionStripCtrl = ScrollController();
  final List<(String filename, Uint8List bytes)> _lookupPhotos = [];
  String _lookupMode = 'grade'; // grade | solve
  bool _lookupIncludeNotes = true;

  @override
  void dispose() {
    _answerTextCtrl.dispose();
    _solvePromptCtrl.dispose();
    _refAnswerCtrl.dispose();
    _followupCtrl.dispose();
    _lookupQueryCtrl.dispose();
    _questionStripCtrl.dispose();
    super.dispose();
  }

  void _scrollStripNearIndex(int index, int total) {
    if (!_questionStripCtrl.hasClients || total <= 1 || index < 0) return;
    final maxExtent = _questionStripCtrl.position.maxScrollExtent;
    if (maxExtent <= 0) return;
    final target = ((index / (total - 1)) * maxExtent).clamp(0.0, maxExtent);
    _questionStripCtrl.animateTo(
      target,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
    );
  }

  Future<void> _showQuestionDirectorySheet({
    required ExamPaperDetailModel paper,
    required List<String> distinctSections,
    required String? activeQuestionId,
    required bool isCompact,
  }) async {
    final notifier = ref.read(examsProvider.notifier);
    final searchCtrl = TextEditingController();
    String? sectionFilter =
        distinctSections.contains(_paperSectionFilter) ? _paperSectionFilter : null;
    String statusFilter = 'all'; // all | todo | correct | wrong | solved

    Widget buildBody(BuildContext ctx, void Function(void Function()) setLocal) {
      final scheme = Theme.of(ctx).colorScheme;
      final q = searchCtrl.text.trim().toLowerCase();
      final allQs = paper.questions;
      final correctCnt =
          allQs.where((e) => e.latestVerdict == 'correct').length;
      final wrongCnt = allQs
          .where((e) => e.latestVerdict == 'wrong' || e.latestVerdict == 'partial')
          .length;
      final solvedCnt = allQs.where((e) => e.latestVerdict == 'solved').length;

      final filtered = allQs.where((item) {
        if (sectionFilter != null && item.sectionName.trim() != sectionFilter) {
          return false;
        }
        switch (statusFilter) {
          case 'todo':
            if (item.latestVerdict != null) return false;
          case 'correct':
            if (item.latestVerdict != 'correct') return false;
          case 'wrong':
            if (item.latestVerdict != 'wrong' && item.latestVerdict != 'partial') {
              return false;
            }
          case 'solved':
            if (item.latestVerdict != 'solved') return false;
        }
        if (q.isNotEmpty) {
          final hay =
              '${item.sectionName} ${item.questionNo} #${item.displayCode} ${item.questionTypeLabel}'
                  .toLowerCase();
          if (!hay.contains(q)) return false;
        }
        return true;
      }).toList();

      // Group filtered questions by section while preserving paper order
      final grouped = <String, List<ExamQuestionModel>>{};
      for (final item in filtered) {
        final key = item.sectionName.trim().isEmpty
            ? '本卷题目'
            : item.sectionName.trim();
        (grouped[key] ??= []).add(item);
      }

      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 12, 6),
            child: Row(
              children: [
                Icon(Icons.grid_view_rounded, size: 20, color: scheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '答题卡 · ${paper.title}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        '共 ${allQs.length} 题 · 对 $correctCnt · 错/待补 $wrongCnt · AI已解 $solvedCnt',
                        style: TextStyle(
                          fontSize: 12,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: '关闭',
                  onPressed: () => Navigator.of(ctx).pop(),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
            child: TextField(
              controller: searchCtrl,
              onChanged: (_) => setLocal(() {}),
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search_rounded, size: 19),
                hintText: '搜索题号、子卷名、题型或编号（如 一.1 / #84C）…',
                isDense: true,
                suffixIcon: searchCtrl.text.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.clear_rounded, size: 18),
                        onPressed: () {
                          searchCtrl.clear();
                          setLocal(() {});
                        },
                      ),
              ),
            ),
          ),
          if (distinctSections.length > 1)
            SizedBox(
              height: 38,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                children: [
                  ChoiceChip(
                    showCheckmark: false,
                    visualDensity: VisualDensity.compact,
                    label: Text('全部子卷 (${allQs.length})'),
                    selected: sectionFilter == null,
                    onSelected: (_) {
                      setLocal(() => sectionFilter = null);
                      setState(() => _paperSectionFilter = null);
                    },
                  ),
                  for (final sec in distinctSections) ...[
                    const SizedBox(width: 6),
                    ChoiceChip(
                      showCheckmark: false,
                      visualDensity: VisualDensity.compact,
                      label: Text(
                        '$sec (${allQs.where((e) => e.sectionName.trim() == sec).length})',
                      ),
                      selected: sectionFilter == sec,
                      onSelected: (_) {
                        setLocal(() => sectionFilter = sec);
                        setState(() => _paperSectionFilter = sec);
                      },
                    ),
                  ],
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 8),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final entry in const [
                  ('all', '全部'),
                  ('todo', '未做'),
                  ('correct', '已做对'),
                  ('wrong', '错题/部分'),
                  ('solved', 'AI已解'),
                ])
                  ChoiceChip(
                    showCheckmark: false,
                    visualDensity: VisualDensity.compact,
                    label: Text(entry.$2, style: const TextStyle(fontSize: 12)),
                    selected: statusFilter == entry.$1,
                    onSelected: (_) => setLocal(() => statusFilter = entry.$1),
                  ),
              ],
            ),
          ),
          const Divider(height: 1),
          Flexible(
            child: filtered.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(28),
                    child: Text(
                      '没有匹配条件的题目',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: scheme.onSurfaceVariant),
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
                    shrinkWrap: true,
                    children: [
                      for (final entry in grouped.entries) ...[
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8, top: 4),
                          child: Row(
                            children: [
                              Icon(
                                Icons.folder_outlined,
                                size: 15,
                                color: scheme.primary,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  '${entry.key}（${entry.value.length} 题）',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final item in entry.value)
                              _buildDirectoryTile(
                                ctx: ctx,
                                scheme: scheme,
                                item: item,
                                selected: item.id == activeQuestionId,
                                onTap: () {
                                  Navigator.of(ctx).pop();
                                  notifier.selectQuestion(item.id);
                                  final idx = paper.questions
                                      .indexWhere((e) => e.id == item.id);
                                  _scrollStripNearIndex(
                                    idx,
                                    paper.questions.length,
                                  );
                                },
                              ),
                          ],
                        ),
                        const SizedBox(height: 14),
                      ],
                    ],
                  ),
          ),
        ],
      );
    }

    if (isCompact) {
      await showModalBottomSheet<void>(
        context: context,
        useRootNavigator: true,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setLocal) => ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(ctx).size.height * 0.82,
            ),
            child: buildBody(ctx, setLocal),
          ),
        ),
      );
    } else {
      await showDialog<void>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setLocal) => Dialog(
            insetPadding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: 720,
                maxHeight: MediaQuery.of(ctx).size.height * 0.8,
              ),
              child: buildBody(ctx, setLocal),
            ),
          ),
        ),
      );
    }

    searchCtrl.dispose();
  }

  Widget _buildDirectoryTile({
    required BuildContext ctx,
    required ColorScheme scheme,
    required ExamQuestionModel item,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final statusColor = switch (item.latestVerdict) {
      'correct' => Colors.green,
      'partial' => Colors.orange,
      'solved' => scheme.primary,
      'wrong' => Colors.red,
      _ => null,
    };
    return Tooltip(
      message:
          '${item.sectionName.isNotEmpty ? '${item.sectionName} · ' : ''}第 ${item.questionNo} 题 · ${item.questionTypeLabel} · ${item.maxScoreLabel} (#${item.displayCode})',
      child: Material(
        color: selected
            ? scheme.primaryContainer
            : scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minWidth: 68),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: selected
                    ? scheme.primary
                    : (statusColor?.withValues(alpha: 0.45) ??
                        scheme.outlineVariant.withValues(alpha: 0.7)),
                width: selected ? 1.5 : 1,
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (statusColor != null) ...[
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: statusColor,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 5),
                    ],
                    Text(
                      item.questionNo,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                        color: selected
                            ? scheme.onPrimaryContainer
                            : scheme.onSurface,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  '${item.questionTypeLabel}·${item.maxScoreLabel}',
                  style: TextStyle(
                    fontSize: 10,
                    color: selected
                        ? scheme.onPrimaryContainer.withValues(alpha: 0.8)
                        : scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _syncQuestionInputs(ExamQuestionModel? q) {
    if (q == null || q.id == _lastBoundQuestionId) return;
    _lastBoundQuestionId = q.id;
    _refAnswerCtrl.text = q.referenceAnswer;
    _answerTextCtrl.clear();
    _solvePromptCtrl.clear();
    _answerPhotos.clear();
  }

  Future<void> _pickImagesInto(
    List<(String filename, Uint8List bytes)> target, {
    required bool fromCamera,
    required String prefix,
  }) async {
    try {
      if (!kIsWeb && fromCamera) {
        final shot = await ImagePicker().pickImage(
          source: ImageSource.camera,
          imageQuality: 90,
        );
        if (shot == null) return;
        final bytes = await shot.readAsBytes();
        if (bytes.isNotEmpty) {
          setState(
            () => target.add(('${prefix}_${target.length + 1}.jpg', bytes)),
          );
        }
        return;
      }
      if (!kIsWeb) {
        // Native Android Photo Picker / Gallery (fixes Android FilePicker SAF issues!)
        final shots = await ImagePicker().pickMultiImage(imageQuality: 90);
        if (shots.isEmpty) return;
        for (final img in shots) {
          final bytes = await img.readAsBytes();
          if (bytes.isNotEmpty) {
            final name = img.name.isNotEmpty
                ? img.name
                : '${prefix}_${target.length + 1}.jpg';
            target.add((name, bytes));
          }
        }
        if (mounted) setState(() {});
        return;
      }
      final picked = await FilePicker.pickFiles(type: FileType.image);
      for (final f in picked) {
        final bytes = await f.readAsBytes();
        if (bytes.isNotEmpty) target.add((f.name, bytes));
      }
      if (picked.isNotEmpty && mounted) setState(() {});
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('获取图片失败：$e')),
        );
      }
    }
  }

  Future<void> _pickAnswerPhoto({required bool fromCamera}) => _pickImagesInto(
        _answerPhotos,
        fromCamera: fromCamera,
        prefix: 'handwrite',
      );

  Future<void> _submitGrade(ExamQuestionModel q) async {
    final ok = await ref.read(examsProvider.notifier).submitForGrading(
          questionId: q.id,
          answerText: _answerTextCtrl.text.trim(),
          referenceAnswer: _refAnswerCtrl.text.trim(),
          maxScore: _maxScore,
          answerImages: List.from(_answerPhotos),
        );
    if (ok && mounted) {
      setState(() {
        _answerTextCtrl.clear();
        _answerPhotos.clear();
      });
    }
  }

  Future<void> _submitDirectSolve(ExamQuestionModel q) async {
    final ok = await ref.read(examsProvider.notifier).solveQuestionDirectly(
          questionId: q.id,
          userPrompt: _solvePromptCtrl.text.trim(),
          referenceAnswer: _refAnswerCtrl.text.trim(),
        );
    if (ok && mounted) {
      setState(() => _solvePromptCtrl.clear());
    }
  }

  Future<void> _submitNotebookLookup() async {
    final ok = await ref.read(examsProvider.notifier).runNotebookLookup(
          query: _lookupQueryCtrl.text.trim(),
          mode: _lookupMode,
          includeNotes: _lookupIncludeNotes,
          maxScore: _maxScore,
          noteinImages: List.from(_lookupPhotos),
        );
    if (ok && mounted) {
      setState(() => _lookupPhotos.clear());
    }
  }

  Future<void> _confirmDeletePaper(ExamPaperDetailModel paper) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除试卷'),
        content: Text(
          '确定删除「${paper.title}」吗？该试卷的扫描页、已切题目与批改记录将一并永久删除，无法恢复。',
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
            child: const Text('确认删除'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref.read(examsProvider.notifier).deletePaper(paper.id);
    }
  }

  Future<void> _copyQuestionCode(String code) async {
    await Clipboard.setData(ClipboardData(text: '#$code'));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('已复制题号 #$code，写在 Notein 或纸上后可零 Token 速查'),
        ),
      );
    }
  }

  Future<void> _showCorrectionRegradeDialog(
    ExamQuestionModel q,
    ExamAttemptModel attempt,
  ) async {
    final ctrl = TextEditingController(text: attempt.aiTranscribedAnswer);
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('修正 AI 手写识别并重判'),
        content: SizedBox(
          width: 520,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '如果 AI 看错了某个手写符号、负号或上下标，请直接修正下方转写文本，系统将按你的修正结果重新分步批改：',
                style: TextStyle(fontSize: 12.5, height: 1.45),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: ctrl,
                minLines: 4,
                maxLines: 10,
                decoration: const InputDecoration(
                  border: OutlineInputBorder(),
                  labelText: '修正后的作答推导过程',
                ),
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
              final fixed = ctrl.text.trim();
              if (fixed.isEmpty) return;
              Navigator.of(ctx).pop();
              await ref.read(examsProvider.notifier).submitForGrading(
                    questionId: q.id,
                    correctedTranscription: fixed,
                    referenceAnswer: _refAnswerCtrl.text.trim(),
                    maxScore: attempt.maxScore,
                  );
            },
            child: const Text('按修正结果重判'),
          ),
        ],
      ),
    );
    ctrl.dispose();
  }

  Future<void> _showAiModelPickerSheet() async {
    final aiState = ref.read(aiProvidersProvider);
    final isPreview = ref.read(authProvider).isPreviewMode;
    if (aiState.providers.isEmpty) {
      if (mounted) context.push('/settings/ai');
      return;
    }

    String selectedProviderId =
        aiState.defaultProvider?.id ?? aiState.providers.first.id;
    String targetTask = 'grade'; // grade | crop | all
    final searchCtrl = TextEditingController();
    final manualCtrl = TextEditingController();
    String? feedbackMsg;

    await showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => Consumer(
          builder: (ctx, ref, _) {
            final scheme = Theme.of(ctx).colorScheme;
            final currentState = ref.watch(aiProvidersProvider);
            final providers = currentState.providers;
            final active = providers
                    .where((p) => p.id == selectedProviderId)
                    .firstOrNull ??
                currentState.defaultProvider ??
                providers.first;
            final query = searchCtrl.text.trim().toLowerCase();
            final filteredModels = active.availableModels.where((m) {
              if (query.isNotEmpty) return m.toLowerCase().contains(query);
              return classifyModelVision(m, protocol: active.protocol) !=
                  ModelVisionSupport.nonChat;
            }).toList()
              ..sort((a, b) {
                int rank(String m) =>
                    switch (classifyModelVision(m, protocol: active.protocol)) {
                      ModelVisionSupport.vision => 0,
                      ModelVisionSupport.unknown => 1,
                      ModelVisionSupport.textOnly => 2,
                      ModelVisionSupport.nonChat => 3,
                    };
                final r = rank(a).compareTo(rank(b));
                return r != 0 ? r : a.compareTo(b);
              });
            final currentModel = targetTask == 'crop'
                ? active.cropModel
                : active.gradeModel;
            final isRefreshing = currentState.testingId == active.id;
            final isDetectingVision =
                currentState.detectingVisionId == active.id;

            Future<void> applyModel(String modelId) async {
              final m = modelId.trim();
              if (m.isEmpty) return;
              final nextRouting = Map<String, String>.from(active.modelRouting);
              if (targetTask == 'all') {
                nextRouting['crop'] = m;
                nextRouting['grade'] = m;
                nextRouting['flashcard'] = m;
              } else {
                nextRouting[targetTask] = m;
              }
              final ok = await ref
                  .read(aiProvidersProvider.notifier)
                  .updateProvider(
                    active.id,
                    modelRouting: nextRouting,
                    isDefault: true,
                  );
              if (ok && ctx.mounted) {
                Navigator.of(ctx).pop();
              }
              if (ok && mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      '已切换${targetTask == 'crop' ? '切题' : targetTask == 'all' ? '全部' : '判卷'}模型为：$m',
                    ),
                  ),
                );
              }
            }

            return Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(ctx).viewInsets.bottom,
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(ctx).size.height * 0.82,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 12, 8),
                      child: Row(
                        children: [
                          const Expanded(
                            child: Text(
                              '选择判卷 AI 接口与模型',
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          TextButton.icon(
                            onPressed: () {
                              Navigator.of(ctx).pop();
                              context.push('/settings/ai');
                            },
                            icon: const Icon(Icons.settings_outlined, size: 17),
                            label: const Text('管理接口'),
                          ),
                        ],
                      ),
                    ),
                    // Provider selector strip
                    SizedBox(
                      height: 40,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        itemCount: providers.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 8),
                        itemBuilder: (_, idx) {
                          final p = providers[idx];
                          final isSelected = p.id == active.id;
                          return ChoiceChip(
                            label: Text(p.name),
                            selected: isSelected,
                            onSelected: (_) async {
                              setLocal(() {
                                selectedProviderId = p.id;
                                feedbackMsg = null;
                              });
                              if (!isPreview && p.isOwner && !p.isDefault) {
                                await ref
                                    .read(aiProvidersProvider.notifier)
                                    .updateProvider(p.id, isDefault: true);
                              }
                            },
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 10),
                    // Task selector & refresh models button
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Row(
                        children: [
                          Expanded(
                            child: SegmentedButton<String>(
                              showSelectedIcon: false,
                              segments: const [
                                ButtonSegment(
                                  value: 'grade',
                                  label: Text('判卷模型'),
                                ),
                                ButtonSegment(
                                  value: 'crop',
                                  label: Text('切题模型'),
                                ),
                                ButtonSegment(
                                  value: 'all',
                                  label: Text('全部统一'),
                                ),
                              ],
                              selected: {targetTask},
                              onSelectionChanged: (s) =>
                                  setLocal(() => targetTask = s.first),
                            ),
                          ),
                          const SizedBox(width: 8),
                          IconButton.filledTonal(
                            tooltip: '从接口刷新最新模型列表',
                            onPressed: (isPreview || isRefreshing)
                                ? null
                                : () async {
                                    final res = await ref
                                        .read(aiProvidersProvider.notifier)
                                        .refreshProviderModels(active.id);
                                    setLocal(() => feedbackMsg = res.message);
                                  },
                            icon: isRefreshing
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.refresh_rounded, size: 19),
                          ),
                        ],
                      ),
                    ),
                    if (feedbackMsg != null)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                        child: Text(
                          feedbackMsg!,
                          style: TextStyle(
                            fontSize: 12,
                            color: scheme.primary,
                          ),
                        ),
                      ),
                    if (!isPreview)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            FilledButton.tonalIcon(
                              onPressed: isDetectingVision
                                  ? null
                                  : () async {
                                      setLocal(
                                        () => feedbackMsg =
                                            '正在用测试图探测可用视觉切题模型…',
                                      );
                                      final res = await ref
                                          .read(aiProvidersProvider.notifier)
                                          .detectVisionModels(
                                            active.id,
                                            applyRecommended: true,
                                          );
                                      if (res != null) {
                                        setLocal(
                                          () => feedbackMsg = res.message,
                                        );
                                      }
                                    },
                              icon: isDetectingVision
                                  ? const SizedBox(
                                      width: 14,
                                      height: 14,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(
                                      Icons.visibility_outlined,
                                      size: 16,
                                    ),
                              label: Text(
                                isDetectingVision ? '探测中…' : '自动筛选切题模型',
                              ),
                            ),
                            OutlinedButton.icon(
                              onPressed: currentState.selfTestingId == active.id
                                  ? null
                                  : () async {
                                      setLocal(
                                        () => feedbackMsg =
                                            '正在执行多模态识图与结构化判卷自测…',
                                      );
                                      final res = await ref
                                          .read(aiProvidersProvider.notifier)
                                          .selfTestProvider(active.id);
                                      if (res != null) {
                                        setLocal(
                                          () => feedbackMsg = res.summary,
                                        );
                                      }
                                    },
                              icon: currentState.selfTestingId == active.id
                                  ? const SizedBox(
                                      width: 14,
                                      height: 14,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(
                                      Icons.biotech_outlined,
                                      size: 16,
                                    ),
                              label: Text(
                                currentState.selfTestingId == active.id
                                    ? '自测中…'
                                    : '识图判卷自测',
                              ),
                            ),
                          ],
                        ),
                      ),
                    const SizedBox(height: 10),
                    if (active.availableModels.isNotEmpty) ...[
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        child: TextField(
                          controller: searchCtrl,
                          onChanged: (_) => setLocal(() {}),
                          decoration: const InputDecoration(
                            prefixIcon: Icon(Icons.search_rounded, size: 19),
                            hintText: '筛选已拉取的模型…',
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Flexible(
                        child: ListView.separated(
                          shrinkWrap: true,
                          padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
                          itemCount: filteredModels.length,
                          separatorBuilder: (_, _) => const Divider(height: 1),
                          itemBuilder: (_, idx) {
                            final m = filteredModels[idx];
                            final selected = m == currentModel;
                            final vision = classifyModelVision(
                              m,
                              protocol: active.protocol,
                            );
                            final (capLabel, capColor) = switch (vision) {
                              ModelVisionSupport.vision => (
                                  '支持识图/切题',
                                  Colors.green.shade700,
                                ),
                              ModelVisionSupport.textOnly => (
                                  '仅文本',
                                  Colors.orange.shade800,
                                ),
                              _ => ('待测', scheme.onSurfaceVariant),
                            };
                            return ListTile(
                              dense: true,
                              leading: Icon(
                                selected
                                    ? Icons.check_circle_rounded
                                    : (vision == ModelVisionSupport.vision
                                        ? Icons.visibility_outlined
                                        : Icons.smart_toy_outlined),
                                size: 20,
                                color: selected
                                    ? scheme.primary
                                    : (vision == ModelVisionSupport.vision
                                        ? Colors.green.shade700
                                        : scheme.onSurfaceVariant),
                              ),
                              title: Text(
                                m,
                                style: TextStyle(
                                  fontWeight: selected
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                  color: selected ? scheme.primary : null,
                                ),
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: capColor.withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      capLabel,
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: capColor,
                                      ),
                                    ),
                                  ),
                                  if (selected) ...[
                                    const SizedBox(width: 6),
                                    Text(
                                      '当前',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: scheme.primary,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              onTap: isPreview ? null : () => applyModel(m),
                            );
                          },
                        ),
                      ),
                    ] else ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              '该接口尚未拉取模型列表，点击右上角刷新按钮从服务端拉取，或手动指定模型 ID：',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(
                                  child: TextField(
                                    controller: manualCtrl,
                                    decoration: InputDecoration(
                                      hintText: currentModel,
                                      labelText: '手动输入模型 ID',
                                      isDense: true,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                FilledButton(
                                  onPressed: isPreview
                                      ? null
                                      : () => applyModel(manualCtrl.text),
                                  child: const Text('应用'),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );

    searchCtrl.dispose();
    manualCtrl.dispose();
  }

  Future<void> _showPaperAnswerKeyDialog(ExamPaperDetailModel paper) async {
    final ctrl = TextEditingController(text: paper.answerKeyText);
    var currentPaper = paper;
    var autoExtract = true;
    var uploading = false;
    String? feedbackMsg;
    final serverBaseUrl = ref.read(authProvider).serverUrl;
    final isAndroidNative =
        !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

    Future<void> uploadPickedFiles(
      List<(String filename, Uint8List bytes)> picked,
      void Function(void Function()) setLocal,
    ) async {
      if (picked.isEmpty) return;
      setLocal(() {
        uploading = true;
        feedbackMsg = autoExtract
            ? '正在上传 ${picked.length} 个答案文件并调用 AI 自动提取匹配到对应题目…'
            : '正在上传 ${picked.length} 个参考答案文件…';
      });
      final res = await ref
          .read(examsProvider.notifier)
          .uploadPaperAnswerKeyFiles(
            currentPaper.id,
            files: picked,
            autoExtract: autoExtract,
          );
      if (res != null) {
        setLocal(() {
          uploading = false;
          currentPaper = res.paper;
          ctrl.text = res.paper.answerKeyText;
          feedbackMsg = res.message;
        });
      } else {
        setLocal(() {
          uploading = false;
          feedbackMsg =
              ref.read(examsProvider).errorMessage ?? '上传参考答案失败，请稍后重试';
        });
      }
    }

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          final scheme = Theme.of(ctx).colorScheme;
          return AlertDialog(
            title: Text(
              '整卷参考答案 · ${currentPaper.title}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            content: SizedBox(
              width: 560,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        if (!kIsWeb) ...[
                          FilledButton.tonalIcon(
                            onPressed: uploading
                                ? null
                                : () async {
                                    final shot = await ImagePicker().pickImage(
                                      source: ImageSource.camera,
                                      imageQuality: 92,
                                    );
                                    if (shot == null) return;
                                    final bytes = await shot.readAsBytes();
                                    if (bytes.isEmpty) return;
                                    await uploadPickedFiles(
                                      [('answer_cam.jpg', bytes)],
                                      setLocal,
                                    );
                                  },
                            icon: const Icon(
                              Icons.photo_camera_outlined,
                              size: 16,
                            ),
                            label: const Text('拍照添加答案'),
                          ),
                          OutlinedButton.icon(
                            onPressed: uploading
                                ? null
                                : () async {
                                    final shots = await ImagePicker()
                                        .pickMultiImage(imageQuality: 92);
                                    if (shots.isEmpty) return;
                                    final list = <(String, Uint8List)>[];
                                    for (final img in shots) {
                                      final b = await img.readAsBytes();
                                      if (b.isNotEmpty) {
                                        list.add((
                                          img.name.isNotEmpty
                                              ? img.name
                                              : 'answer_${list.length + 1}.jpg',
                                          b,
                                        ));
                                      }
                                    }
                                    await uploadPickedFiles(list, setLocal);
                                  },
                            icon: const Icon(
                              Icons.photo_library_outlined,
                              size: 16,
                            ),
                            label: const Text('相册选答案图'),
                          ),
                        ],
                        OutlinedButton.icon(
                          onPressed: uploading
                              ? null
                              : () async {
                                  final picked = await FilePicker.pickFiles(
                                    type: isAndroidNative
                                        ? FileType.any
                                        : FileType.custom,
                                    allowedExtensions: isAndroidNative
                                        ? null
                                        : const [
                                            'pdf',
                                            'jpg',
                                            'jpeg',
                                            'png',
                                            'webp',
                                          ],
                                  );
                                  if (picked.isEmpty) return;
                                  final list = <(String, Uint8List)>[];
                                  for (final f in picked) {
                                    final b = await f.readAsBytes();
                                    if (b.isNotEmpty) list.add((f.name, b));
                                  }
                                  await uploadPickedFiles(list, setLocal);
                                },
                          icon: const Icon(
                            Icons.upload_file_outlined,
                            size: 16,
                          ),
                          label: Text(kIsWeb ? '上传答案图片 / PDF' : '选答案 PDF'),
                        ),
                      ],
                    ),
                    SwitchListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        '上传后自动 AI 识别并按章节/题号匹配到各题',
                        style: TextStyle(fontSize: 12.5),
                      ),
                      value: autoExtract,
                      onChanged: uploading
                          ? null
                          : (v) => setLocal(() => autoExtract = v),
                    ),
                    if (uploading)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: AiLiveProgressCard(
                          kind: AiActivityKind.answerKey,
                          compact: true,
                          modelHint: ref
                                  .read(aiProvidersProvider)
                                  .defaultProvider
                                  ?.cropModel ??
                              '',
                        ),
                      ),
                    if (feedbackMsg != null)
                      Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: scheme.secondaryContainer,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          feedbackMsg!,
                          style: TextStyle(
                            fontSize: 12,
                            color: scheme.onSecondaryContainer,
                          ),
                        ),
                      ),
                    if (currentPaper.answerKeyImageUrls.isNotEmpty) ...[
                      Text(
                        '已附带参考答案原图（${currentPaper.answerKeyImageUrls.length} 页，点击可放大核对）',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 6),
                      SizedBox(
                        height: 92,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: currentPaper.answerKeyImageUrls.length,
                          separatorBuilder: (_, _) => const SizedBox(width: 8),
                          itemBuilder: (_, idx) {
                            final relUrl = currentPaper.answerKeyImageUrls[idx];
                            final fullUrl = relUrl.startsWith('http')
                                ? relUrl
                                : '$serverBaseUrl$relUrl';
                            return Stack(
                              children: [
                                InkWell(
                                  borderRadius: BorderRadius.circular(10),
                                  onTap: () {
                                    final allUrls = currentPaper
                                        .answerKeyImageUrls
                                        .map(
                                          (u) => resolveAbsoluteMediaUrl(
                                            serverBaseUrl,
                                            u,
                                          ),
                                        )
                                        .toList();
                                    showExamImageLightbox(
                                      ctx,
                                      imageUrls: allUrls,
                                      initialIndex: idx,
                                      title: '${currentPaper.title} · 参考答案原图',
                                    );
                                  },
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(10),
                                    child: Container(
                                      width: 72,
                                      height: 92,
                                      color: scheme.surfaceContainerHighest,
                                      child: Image.network(
                                        fullUrl,
                                        fit: BoxFit.cover,
                                      ),
                                    ),
                                  ),
                                ),
                                Positioned(
                                  top: 2,
                                  right: 2,
                                  child: InkWell(
                                    onTap: uploading
                                        ? null
                                        : () async {
                                            final upd = await ref
                                                .read(examsProvider.notifier)
                                                .deletePaperAnswerKeyImage(
                                                  currentPaper.id,
                                                  idx,
                                                );
                                            if (upd != null) {
                                              setLocal(
                                                () => currentPaper = upd,
                                              );
                                            }
                                          },
                                    child: Container(
                                      padding: const EdgeInsets.all(2),
                                      decoration: BoxDecoration(
                                        color: Colors.black54,
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: const Icon(
                                        Icons.close_rounded,
                                        size: 14,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
                    TextField(
                      controller: ctrl,
                      minLines: 5,
                      maxLines: 12,
                      decoration: const InputDecoration(
                        border: OutlineInputBorder(),
                        labelText: '结构化参考答案文本（Markdown + LaTeX，可手动微调）',
                        hintText: '粘贴参考答案或由上方拍照/传图自动识别生成…',
                      ),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: uploading ? null : () => Navigator.of(ctx).pop(),
                child: const Text('关闭'),
              ),
              FilledButton(
                onPressed: uploading
                    ? null
                    : () async {
                        Navigator.of(ctx).pop();
                        await ref
                            .read(examsProvider.notifier)
                            .savePaperAnswerKey(currentPaper.id, ctrl.text);
                      },
                child: const Text('保存文本答案'),
              ),
            ],
          );
        },
      ),
    );
    ctrl.dispose();
  }

  Future<void> _handleUploadPaper() async {
    final created = await showUploadExamSheet(context);
    if (created != null && mounted) {
      context.push('/exams/crop/${created.id}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final layout = AdaptiveLayoutInfo.of(context);
    final scheme = Theme.of(context).colorScheme;
    final state = ref.watch(examsProvider);
    final aiState = ref.watch(aiProvidersProvider);
    final notifier = ref.read(examsProvider.notifier);
    final serverBaseUrl = ref.watch(authProvider).serverUrl;

    _syncQuestionInputs(state.activeQuestion);

    final segOverflow = layout.isCompact ? TextOverflow.ellipsis : null;
    final modeToggle = SegmentedButton<int>(
      showSelectedIcon: false,
      style: layout.isCompact
          ? const ButtonStyle(
              padding: WidgetStatePropertyAll(
                EdgeInsets.symmetric(horizontal: 6),
              ),
            )
          : null,
      segments: [
        ButtonSegment(
          value: 0,
          icon: layout.isCompact
              ? null
              : const Icon(Icons.description_outlined, size: 17),
          label: Text(
            '试卷刷题',
            maxLines: 1,
            softWrap: false,
            overflow: segOverflow,
          ),
        ),
        ButtonSegment(
          value: 1,
          icon: layout.isCompact
              ? null
              : const Icon(Icons.manage_search_rounded, size: 17),
          label: Text(
            '题号速查',
            maxLines: 1,
            softWrap: false,
            overflow: segOverflow,
          ),
        ),
        ButtonSegment(
          value: 2,
          icon: layout.isCompact
              ? null
              : const Icon(Icons.bookmark_remove_outlined, size: 17),
          label: Text(
            '错题本 (${state.mistakes.length})',
            maxLines: 1,
            softWrap: false,
            overflow: segOverflow,
          ),
        ),
      ],
      selected: {_modeIndex},
      onSelectionChanged: (s) => setState(() => _modeIndex = s.first),
    );

    final activeAi = aiState.defaultProvider;
    final aiButtonLabel = activeAi == null
        ? '配置 AI 接口'
        : '${activeAi.name} · ${activeAi.gradeModel}';

    final showPaperDropdown = _modeIndex == 0 && state.papers.isNotEmpty;
    final selectedPaperId =
        state.papers.any((p) => p.id == state.activePaper?.id)
            ? state.activePaper!.id
            : state.papers.firstOrNull?.id;

    Widget buildPaperDropdown() {
      return Container(
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: scheme.outlineVariant.withValues(alpha: 0.85),
          ),
        ),
        child: Row(
          children: [
            Icon(
              Icons.description_outlined,
              size: 16,
              color: scheme.primary,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: selectedPaperId,
                  isExpanded: true,
                  isDense: true,
                  borderRadius: BorderRadius.circular(14),
                  icon: Icon(
                    Icons.keyboard_arrow_down_rounded,
                    color: scheme.onSurfaceVariant,
                  ),
                  items: [
                    for (final p in state.papers)
                      DropdownMenuItem<String>(
                        value: p.id,
                        child: Text(
                          '[${p.displayCode}] ${p.title} · ${p.subject} (${p.questionCount}题)',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                  ],
                  onChanged: (id) {
                    if (id != null && id != state.activePaper?.id) {
                      setState(() => _paperSectionFilter = null);
                      notifier.openPaper(id);
                    }
                  },
                ),
              ),
            ),
          ],
        ),
      );
    }

    final topToolbar = Padding(
      padding: EdgeInsets.fromLTRB(
        layout.horizontalPadding,
        6,
        layout.horizontalPadding,
        10,
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final availW = constraints.maxWidth;
          // Single-row desktop/Web bar with Paper Dropdown right in the middle!
          if (availW >= 960) {
            return Row(
              children: [
                modeToggle,
                const SizedBox(width: 12),
                if (showPaperDropdown)
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 400),
                        child: buildPaperDropdown(),
                      ),
                    ),
                  )
                else
                  const Spacer(),
                const SizedBox(width: 10),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 190),
                  child: OutlinedButton.icon(
                    onPressed: _showAiModelPickerSheet,
                    icon: Icon(
                      activeAi == null
                          ? Icons.key_off_outlined
                          : Icons.smart_toy_outlined,
                      size: 16,
                    ),
                    label: Text(
                      aiButtonLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton.icon(
                  onPressed: _handleUploadPaper,
                  icon: const Icon(Icons.upload_file_outlined, size: 16),
                  label: const Text('上传试卷'),
                ),
              ],
            );
          }

          if (availW >= 620) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    modeToggle,
                    const Spacer(),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 200),
                      child: OutlinedButton.icon(
                        onPressed: _showAiModelPickerSheet,
                        icon: Icon(
                          activeAi == null
                              ? Icons.key_off_outlined
                              : Icons.smart_toy_outlined,
                          size: 16,
                        ),
                        label: Text(
                          activeAi == null ? '配置 AI' : activeAi.gradeModel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.icon(
                      onPressed: _handleUploadPaper,
                      icon: const Icon(Icons.upload_file_outlined, size: 16),
                      label: const Text('上传试卷'),
                    ),
                  ],
                ),
                if (showPaperDropdown) ...[
                  const SizedBox(height: 10),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 440),
                    child: buildPaperDropdown(),
                  ),
                ],
              ],
            );
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              modeToggle,
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    flex: 5,
                    child: FilledButton.icon(
                      onPressed: _handleUploadPaper,
                      icon: const Icon(Icons.upload_file_outlined, size: 17),
                      label: const Text('上传试卷'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 5,
                    child: OutlinedButton.icon(
                      onPressed: _showAiModelPickerSheet,
                      icon: Icon(
                        activeAi == null
                            ? Icons.key_off_outlined
                            : Icons.smart_toy_outlined,
                        size: 17,
                      ),
                      label: Text(
                        activeAi == null ? '配置 AI' : activeAi.gradeModel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ],
              ),
              if (showPaperDropdown) ...[
                const SizedBox(height: 10),
                buildPaperDropdown(),
              ],
            ],
          );
        },
      ),
    );

    return Column(
      children: [
        topToolbar,
        if (state.statusBanner != null)
          Padding(
            padding: EdgeInsets.fromLTRB(
              layout.horizontalPadding,
              0,
              layout.horizontalPadding,
              8,
            ),
            child: Material(
              color: scheme.secondaryContainer,
              borderRadius: BorderRadius.circular(14),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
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
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.close, size: 16),
                      onPressed: notifier.clearBanner,
                    ),
                  ],
                ),
              ),
            ),
          ),
        if (state.errorMessage != null)
          Padding(
            padding: EdgeInsets.fromLTRB(
              layout.horizontalPadding,
              0,
              layout.horizontalPadding,
              8,
            ),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: scheme.errorContainer,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(
                state.errorMessage!,
                style: TextStyle(color: scheme.onErrorContainer, fontSize: 12.5),
              ),
            ),
          ),
        Expanded(
          child: switch (_modeIndex) {
            1 => _buildNotebookLookupView(layout, scheme, state, serverBaseUrl),
            2 => _buildWrongBookView(layout, scheme, state, serverBaseUrl),
            _ => _buildPapersWorkspace(layout, scheme, state, serverBaseUrl),
          },
        ),
      ],
    );
  }

  Widget _buildPapersWorkspace(
    AdaptiveLayoutInfo layout,
    ColorScheme scheme,
    ExamsState state,
    String serverBaseUrl,
  ) {
    final notifier = ref.read(examsProvider.notifier);

    if (state.loading && state.papers.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    if (state.papers.isEmpty) {
      return Center(
        child: Padding(
          padding: EdgeInsets.all(layout.horizontalPadding),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: ShiyiSurfaceCard(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.document_scanner_outlined,
                      size: 46, color: scheme.primary),
                  const SizedBox(height: 12),
                  const Text(
                    '上传你的第一份纸质扫描卷',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '支持多页 PDF 或手机直接拍照。系统会自动去阴影增强并切题，你可以拖框微调或跨页合并大题，随后拍照提交手写作答让 AI 分步批改，并将错题一键提炼为 FSRS 闪卡。',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      color: scheme.onSurfaceVariant,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    alignment: WrapAlignment.center,
                    children: [
                      FilledButton.icon(
                        onPressed: _handleUploadPaper,
                        icon: const Icon(Icons.upload_file_outlined),
                        label: const Text('上传试卷 PDF / 图片'),
                      ),
                      FilledButton.tonalIcon(
                        onPressed: notifier.seedDemoExam,
                        icon: const Icon(Icons.auto_awesome_outlined),
                        label: const Text('导入理工科演示卷'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final activePaper = state.activePaper;
    final activeQuestion = state.activeQuestion;

    final distinctSections = (activePaper?.questions ?? const <ExamQuestionModel>[])
        .map((q) => q.sectionName.trim())
        .where((s) => s.isNotEmpty)
        .toSet()
        .toList();
    final effectiveSectionFilter =
        distinctSections.contains(_paperSectionFilter) ? _paperSectionFilter : null;
    final visibleQuestions = (activePaper?.questions ?? const <ExamQuestionModel>[])
        .where(
          (q) =>
              effectiveSectionFilter == null ||
              q.sectionName.trim() == effectiveSectionFilter,
        )
        .toList();

    final activeIdx = visibleQuestions.indexWhere(
      (q) => q.id == activeQuestion?.id,
    );

    void selectVisibleAt(int idx) {
      if (idx < 0 || idx >= visibleQuestions.length) return;
      notifier.selectQuestion(visibleQuestions[idx].id);
      _scrollStripNearIndex(idx, visibleQuestions.length);
    }

    // Left-aligned action buttons + compact sub-paper menu + single-row fixed-height question bar
    final selectorHeader = activePaper == null
        ? const SizedBox.shrink()
        : Padding(
            padding: EdgeInsets.fromLTRB(
              layout.horizontalPadding,
              0,
              layout.horizontalPadding,
              10,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  alignment: WrapAlignment.start,
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    OutlinedButton.icon(
                      onPressed: ref.read(authProvider).isPreviewMode
                          ? null
                          : () => context.push('/exams/crop/${activePaper.id}'),
                      icon: const Icon(Icons.crop_rounded, size: 16),
                      label: Text(
                        activePaper.status == 'ready' ? '调整切题框' : '去微调切题框',
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: ref.read(authProvider).isPreviewMode
                          ? null
                          : () => _showPaperAnswerKeyDialog(activePaper),
                      icon: const Icon(Icons.fact_check_outlined, size: 16),
                      label: Text(
                        activePaper.answerKeyText.isEmpty &&
                                activePaper.answerKeyImageUrls.isEmpty
                            ? '添加参考答案（可拍照）'
                            : '查看/管理参考答案',
                      ),
                    ),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: scheme.error,
                        side: BorderSide(
                          color: scheme.error.withValues(alpha: 0.45),
                        ),
                      ),
                      onPressed: ref.read(authProvider).isPreviewMode
                          ? null
                          : () => _confirmDeletePaper(activePaper),
                      icon: const Icon(Icons.delete_outline_rounded, size: 16),
                      label: const Text('删除试卷'),
                    ),
                    if (distinctSections.length > 1)
                      PopupMenuButton<String>(
                        tooltip: '按子卷筛选',
                        onSelected: (val) => setState(
                          () => _paperSectionFilter = val == '__all__' ? null : val,
                        ),
                        itemBuilder: (_) => [
                          PopupMenuItem<String>(
                            value: '__all__',
                            child: Text(
                              '全部子卷（${activePaper.questions.length} 题）',
                              style: TextStyle(
                                fontWeight: effectiveSectionFilter == null
                                    ? FontWeight.w700
                                    : FontWeight.w400,
                              ),
                            ),
                          ),
                          for (final sec in distinctSections)
                            PopupMenuItem<String>(
                              value: sec,
                              child: Text(
                                '$sec（${activePaper.questions.where((q) => q.sectionName.trim() == sec).length} 题）',
                                style: TextStyle(
                                  fontWeight: effectiveSectionFilter == sec
                                      ? FontWeight.w700
                                      : FontWeight.w400,
                                ),
                              ),
                            ),
                        ],
                        child: Container(
                          height: 36,
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          decoration: BoxDecoration(
                            color: effectiveSectionFilter != null
                                ? scheme.secondaryContainer
                                : scheme.surfaceContainerLow,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                              color: scheme.outlineVariant.withValues(alpha: 0.8),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.folder_outlined,
                                size: 15,
                                color: scheme.primary,
                              ),
                              const SizedBox(width: 6),
                              ConstrainedBox(
                                constraints: const BoxConstraints(maxWidth: 160),
                                child: Text(
                                  effectiveSectionFilter == null
                                      ? '子卷：全部 (${distinctSections.length}套)'
                                      : '子卷：$effectiveSectionFilter',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 2),
                              Icon(
                                Icons.arrow_drop_down_rounded,
                                size: 18,
                                color: scheme.onSurfaceVariant,
                              ),
                            ],
                          ),
                        ),
                      )
                    else if (distinctSections.length == 1)
                      Container(
                        height: 34,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainerLow,
                          borderRadius: BorderRadius.circular(17),
                          border: Border.all(
                            color: scheme.outlineVariant.withValues(alpha: 0.65),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.folder_outlined,
                              size: 14,
                              color: scheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              distinctSections.first,
                              style: TextStyle(
                                fontSize: 12,
                                color: scheme.onSurfaceVariant,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
                if (visibleQuestions.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Container(
                    height: 44,
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: scheme.outlineVariant.withValues(alpha: 0.75),
                      ),
                    ),
                    child: Row(
                      children: [
                        IconButton(
                          tooltip: '上一题',
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 32,
                            minHeight: 32,
                          ),
                          onPressed: activeIdx > 0
                              ? () => selectVisibleAt(activeIdx - 1)
                              : null,
                          icon: const Icon(Icons.chevron_left_rounded, size: 20),
                        ),
                        InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: () => _showQuestionDirectorySheet(
                            paper: activePaper,
                            distinctSections: distinctSections,
                            activeQuestionId: activeQuestion?.id,
                            isCompact: layout.isCompact,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 4,
                            ),
                            child: Text(
                              '${activeIdx >= 0 ? activeIdx + 1 : 1}/${visibleQuestions.length}',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: scheme.onSurfaceVariant,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ),
                        ),
                        Container(
                          width: 1,
                          height: 20,
                          margin: const EdgeInsets.symmetric(horizontal: 4),
                          color: scheme.outlineVariant.withValues(alpha: 0.7),
                        ),
                        Expanded(
                          child: ScrollConfiguration(
                            behavior: const _HorizontalDragScrollBehavior(),
                            child: ListView.separated(
                              controller: _questionStripCtrl,
                              scrollDirection: Axis.horizontal,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 6,
                              ),
                              itemCount: visibleQuestions.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(width: 6),
                              itemBuilder: (_, idx) {
                                final q = visibleQuestions[idx];
                                final selected = q.id == activeQuestion?.id;
                                final prevSec = idx > 0
                                    ? visibleQuestions[idx - 1].sectionName.trim()
                                    : null;
                                final curSec = q.sectionName.trim();
                                final showInlineSectionTag =
                                    effectiveSectionFilter == null &&
                                        distinctSections.length > 1 &&
                                        curSec.isNotEmpty &&
                                        curSec != prevSec;
                                final dotColor = switch (q.latestVerdict) {
                                  'correct' => Colors.green,
                                  'partial' => Colors.orange,
                                  'solved' => scheme.primary,
                                  'wrong' => Colors.red,
                                  _ => null,
                                };
                                final pill = Tooltip(
                                  message:
                                      '${curSec.isNotEmpty ? '$curSec · ' : ''}第 ${q.questionNo} 题 · ${q.questionTypeLabel} · ${q.maxScoreLabel}',
                                  child: Material(
                                    color: selected
                                        ? scheme.primaryContainer
                                        : scheme.surface,
                                    borderRadius: BorderRadius.circular(10),
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(10),
                                      onTap: () => notifier.selectQuestion(q.id),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                        ),
                                        alignment: Alignment.center,
                                        decoration: BoxDecoration(
                                          borderRadius:
                                              BorderRadius.circular(10),
                                          border: Border.all(
                                            color: selected
                                                ? scheme.primary
                                                : scheme.outlineVariant
                                                    .withValues(alpha: 0.75),
                                            width: selected ? 1.4 : 1,
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            if (dotColor != null) ...[
                                              Container(
                                                width: 7,
                                                height: 7,
                                                decoration: BoxDecoration(
                                                  color: dotColor,
                                                  shape: BoxShape.circle,
                                                ),
                                              ),
                                              const SizedBox(width: 5),
                                            ],
                                            Text(
                                              q.questionNo,
                                              style: TextStyle(
                                                fontSize: 12.5,
                                                fontWeight: selected
                                                    ? FontWeight.w700
                                                    : FontWeight.w500,
                                                color: selected
                                                    ? scheme.onPrimaryContainer
                                                    : scheme.onSurface,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                                if (!showInlineSectionTag) return pill;
                                return Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 7,
                                        vertical: 4,
                                      ),
                                      margin: const EdgeInsets.only(right: 6),
                                      decoration: BoxDecoration(
                                        color: scheme.surfaceContainerHighest
                                            .withValues(alpha: 0.8),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        curSec,
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                          color: scheme.onSurfaceVariant,
                                        ),
                                      ),
                                    ),
                                    pill,
                                  ],
                                );
                              },
                            ),
                          ),
                        ),
                        Container(
                          width: 1,
                          height: 20,
                          margin: const EdgeInsets.symmetric(horizontal: 4),
                          color: scheme.outlineVariant.withValues(alpha: 0.7),
                        ),
                        IconButton(
                          tooltip: '下一题',
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 32,
                            minHeight: 32,
                          ),
                          onPressed: activeIdx >= 0 &&
                                  activeIdx < visibleQuestions.length - 1
                              ? () => selectVisibleAt(activeIdx + 1)
                              : null,
                          icon: const Icon(
                            Icons.chevron_right_rounded,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 2),
                        TextButton.icon(
                          style: TextButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                          ),
                          onPressed: () => _showQuestionDirectorySheet(
                            paper: activePaper,
                            distinctSections: distinctSections,
                            activeQuestionId: activeQuestion?.id,
                            isCompact: layout.isCompact,
                          ),
                          icon: const Icon(Icons.grid_view_rounded, size: 16),
                          label: Text(
                            layout.isCompact
                                ? '目录'
                                : '答题卡 (${visibleQuestions.length})',
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          );

    if (activePaper != null && activePaper.questions.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          selectorHeader,
          Expanded(
            child: Center(
              child: ShiyiSurfaceCard(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.crop_free_rounded, size: 42, color: scheme.primary),
                    const SizedBox(height: 10),
                    const Text(
                      '扫描件已预处理完毕，等待确认切题框',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: () =>
                          context.push('/exams/crop/${activePaper.id}'),
                      icon: const Icon(Icons.crop_rounded),
                      label: const Text('打开智能切题微调台'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      );
    }

    if (activeQuestion == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          selectorHeader,
          const Expanded(child: Center(child: Text('请选择一道题目开始作答'))),
        ],
      );
    }

    final leftQuestionPane =
        _buildQuestionScanPane(scheme, activeQuestion, serverBaseUrl);
    final rightGradingPane =
        _buildGradingAndFollowupPane(scheme, state, activeQuestion, serverBaseUrl);

    if (!layout.isLandscapeWide) {
      return ListView(
        padding: EdgeInsets.fromLTRB(
          layout.horizontalPadding,
          0,
          layout.horizontalPadding,
          104,
        ),
        children: [
          selectorHeader,
          leftQuestionPane,
          const SizedBox(height: 14),
          rightGradingPane,
        ],
      );
    }

    // Android Tablet Landscape & Desktop Web: Draggable Split-Pane!
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        selectorHeader,
        Expanded(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              layout.horizontalPadding,
              0,
              layout.horizontalPadding,
              18,
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final totalW = constraints.maxWidth - 20;
                final leftW =
                    (totalW * _splitFraction).clamp(280.0, totalW - 300.0);
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      width: leftW,
                      child: SingleChildScrollView(child: leftQuestionPane),
                    ),
                    GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      onHorizontalDragUpdate: (details) {
                        setState(() {
                          _splitFraction = ((leftW + details.delta.dx) / totalW)
                              .clamp(0.32, 0.68);
                        });
                      },
                      child: SizedBox(
                        width: 20,
                        child: Center(
                          child: Container(
                            width: 4,
                            height: 46,
                            decoration: BoxDecoration(
                              color: scheme.outlineVariant,
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: SingleChildScrollView(child: rightGradingPane),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildQuestionScanPane(
    ColorScheme scheme,
    ExamQuestionModel q,
    String serverBaseUrl,
  ) {
    return ShiyiSurfaceCard(
      isReadingSurface: true,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.crop_free_rounded, size: 19, color: scheme.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '原题扫描区 · ${q.sectionName.isNotEmpty ? '${q.sectionName} · ' : ''}第 ${q.questionNo} 题',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                    Text(
                      '${questionTypeLabel(q.questionType)} · ${q.maxScore > 0 ? '满分 ${q.maxScore.toStringAsFixed(0)} 分' : '分值由 AI 自动识别'}',
                      style: TextStyle(
                        fontSize: 12,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              ActionChip(
                visualDensity: VisualDensity.compact,
                tooltip: '点击复制题号，写在 Notein 或纸上可零 Token 速查',
                avatar: Icon(Icons.tag_rounded, size: 14, color: scheme.primary),
                label: Text(
                  '#${q.displayCode}',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: scheme.primary,
                  ),
                ),
                onPressed: () => _copyQuestionCode(q.displayCode),
              ),
              const SizedBox(width: 6),
              if (q.croppedImageUrls.isNotEmpty)
                IconButton(
                  tooltip: '全屏放大查看原题',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => showExamImageLightbox(
                    context,
                    imageUrls: q.croppedImageUrls
                        .map((u) => resolveAbsoluteMediaUrl(serverBaseUrl, u))
                        .toList(),
                    title:
                        '${q.sectionName.isNotEmpty ? '${q.sectionName} · ' : ''}第 ${q.questionNo} 题 · 原题高清放大',
                  ),
                  icon: Icon(
                    Icons.zoom_in_rounded,
                    size: 20,
                    color: scheme.primary,
                  ),
                ),
              IconButton(
                tooltip: q.isWrongBook ? '移出错题本' : '加入错题本',
                visualDensity: VisualDensity.compact,
                onPressed: ref.read(authProvider).isPreviewMode
                    ? null
                    : () => ref
                        .read(examsProvider.notifier)
                        .updateQuestionMastery(
                          q.id,
                          isWrongBook: !q.isWrongBook,
                        ),
                icon: Icon(
                  q.isWrongBook
                      ? Icons.bookmark_rounded
                      : Icons.bookmark_add_outlined,
                  size: 20,
                  color: q.isWrongBook ? Colors.red : scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (q.croppedImageUrls.isNotEmpty) ...[
            for (int imgIdx = 0; imgIdx < q.croppedImageUrls.length; imgIdx++)
              Padding(
                padding: EdgeInsets.only(
                  bottom: imgIdx < q.croppedImageUrls.length - 1 ? 8 : 0,
                ),
                child: MouseRegion(
                  cursor: SystemMouseCursors.zoomIn,
                  child: GestureDetector(
                    onTap: () => showExamImageLightbox(
                      context,
                      imageUrls: q.croppedImageUrls
                          .map(
                            (u) => resolveAbsoluteMediaUrl(serverBaseUrl, u),
                          )
                          .toList(),
                      initialIndex: imgIdx,
                      title:
                        '${q.sectionName.isNotEmpty ? '${q.sectionName} · ' : ''}第 ${q.questionNo} 题 · 原题高清放大',
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        width: double.infinity,
                        constraints: const BoxConstraints(maxHeight: 380),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          border: Border.all(color: scheme.outlineVariant),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            Image.network(
                              resolveAbsoluteMediaUrl(
                                serverBaseUrl,
                                q.croppedImageUrls[imgIdx],
                              ),
                              fit: BoxFit.contain,
                              errorBuilder: (_, _, _) => const Padding(
                                padding: EdgeInsets.all(24),
                                child: Center(child: Text('原题裁剪图加载中')),
                              ),
                            ),
                            Positioned(
                              right: 8,
                              bottom: 8,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.62),
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.zoom_in_rounded,
                                      size: 14,
                                      color: Colors.white,
                                    ),
                                    SizedBox(width: 4),
                                    Text(
                                      '点击放大',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 10),
          ],
          if (q.ocrMarkdown.isNotEmpty) ...[
            Text(
              '题干识别文本（离线 KaTeX 渲染）',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 4),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(12),
              ),
              child: ExamMathMarkdownView(
                markdown: q.ocrMarkdown,
                backgroundColor: scheme.surfaceContainerLow,
                fontSize: 14.5,
              ),
            ),
            const SizedBox(height: 12),
          ],
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: Text(
              q.referenceAnswer.isEmpty ? '附单题参考答案（可选，提升判卷准确率）' : '单题参考答案（已绑定）',
              style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
            ),
            children: [
              TextField(
                controller: _refAnswerCtrl,
                minLines: 2,
                maxLines: 5,
                decoration: const InputDecoration(
                  border: OutlineInputBorder(),
                  hintText: '输入本题参考答案或关键采分点…',
                ),
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton.tonal(
                  onPressed: () => ref
                      .read(examsProvider.notifier)
                      .saveQuestionReferenceAnswer(q.id, _refAnswerCtrl.text),
                  child: const Text('保存本题参考答案'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildGradingAndFollowupPane(
    ColorScheme scheme,
    ExamsState state,
    ExamQuestionModel q,
    String serverBaseUrl,
  ) {
    final latestAttempt = q.attempts.firstOrNull;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Answer Submission & Direct AI Solve Card
        ShiyiSurfaceCard(
          isReadingSurface: true,
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.auto_awesome_outlined,
                      size: 19, color: scheme.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _answerMode == 0
                          ? '手写作答与 AI 分步批改'
                          : 'AI 直接解答本题（无需手写）',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                  ),
                  if (_answerMode == 0)
                    DropdownButton<double>(
                      value: _maxScore,
                      underline: const SizedBox.shrink(),
                      items: [
                        DropdownMenuItem(
                          value: 0.0,
                          child: Text(
                            q.maxScore > 0
                                ? 'AI 识别 (${q.maxScore.toStringAsFixed(0)}分)'
                                : '分值 AI 自动',
                          ),
                        ),
                        const DropdownMenuItem(value: 5.0, child: Text('指定 5 分')),
                        const DropdownMenuItem(value: 10.0, child: Text('指定 10 分')),
                        const DropdownMenuItem(value: 12.0, child: Text('指定 12 分')),
                        const DropdownMenuItem(value: 15.0, child: Text('指定 15 分')),
                        const DropdownMenuItem(value: 20.0, child: Text('指定 20 分')),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _maxScore = v);
                      },
                    ),
                ],
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: SegmentedButton<int>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(
                      value: 0,
                      icon: Icon(Icons.grading_rounded, size: 16),
                      label: Text('手写作答批改'),
                    ),
                    ButtonSegment(
                      value: 1,
                      icon: Icon(Icons.lightbulb_outline_rounded, size: 16),
                      label: Text('AI 直接解答'),
                    ),
                  ],
                  selected: {_answerMode},
                  onSelectionChanged: (s) =>
                      setState(() => _answerMode = s.first),
                ),
              ),
              const SizedBox(height: 12),
              if (_answerMode == 0) ...[
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    if (!kIsWeb)
                      FilledButton.tonalIcon(
                        onPressed: state.grading
                            ? null
                            : () => _pickAnswerPhoto(fromCamera: true),
                        icon: const Icon(Icons.photo_camera_outlined, size: 17),
                        label: const Text('拍手写作答'),
                      ),
                    OutlinedButton.icon(
                      onPressed: state.grading
                          ? null
                          : () => _pickAnswerPhoto(fromCamera: false),
                      icon: const Icon(Icons.photo_library_outlined, size: 17),
                      label: Text(
                        _answerPhotos.isEmpty
                            ? (kIsWeb ? '选择作答图片' : '相册选作答图')
                            : '已选 ${_answerPhotos.length} 张照片',
                      ),
                    ),
                  ],
                ),
                if (_answerPhotos.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (int i = 0; i < _answerPhotos.length; i++)
                        InputChip(
                          label: Text(_answerPhotos[i].$1),
                          onDeleted: () =>
                              setState(() => _answerPhotos.removeAt(i)),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 10),
                TextField(
                  controller: _answerTextCtrl,
                  minLines: 2,
                  maxLines: 5,
                  decoration: const InputDecoration(
                    border: OutlineInputBorder(),
                    labelText: '文字作答或手写补充说明（客观题/推导思路可直接输入）',
                  ),
                ),
              ] else ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '无需手写作答！直接将本题扫描图发送给 AI，获取完整分步推导、KaTeX 公式详解、继续追问与一键制卡。',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: scheme.onSurface,
                      height: 1.45,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _solvePromptCtrl,
                  minLines: 2,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    border: OutlineInputBorder(),
                    labelText: '补充要求或卡壳点（可选，留空直接完整解答）',
                    hintText: '例如：请重点讲清换元步骤，或只提示第一步思路',
                  ),
                ),
              ],
              const SizedBox(height: 10),
              _buildAiModelSelectorStrip(scheme),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: state.grading
                      ? null
                      : () => _answerMode == 0
                          ? _submitGrade(q)
                          : _submitDirectSolve(q),
                  icon: state.grading
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Icon(
                          _answerMode == 0
                              ? Icons.grading_rounded
                              : Icons.auto_awesome_rounded,
                        ),
                  label: Text(
                    state.grading
                        ? (_answerMode == 0
                            ? 'AI 老师批改中…'
                            : 'AI 老师解答中…')
                        : (_answerMode == 0 ? '提交 AI 分步批改' : 'AI 直接解答本题'),
                  ),
                ),
              ),
              if (state.grading) ...[
                const SizedBox(height: 10),
                AiLiveProgressCard(
                  kind: _answerMode == 0
                      ? AiActivityKind.grade
                      : AiActivityKind.solve,
                  jobId: state.gradingJobId,
                  pollProgress: ref.read(examsProvider.notifier).pollAiProgress,
                  modelHint: ref
                          .watch(aiProvidersProvider)
                          .defaultProvider
                          ?.gradeModel ??
                      '',
                ),
              ],
            ],
          ),
        ),

        if (latestAttempt != null) ...[
          const SizedBox(height: 14),
          _buildAttemptReportCard(
            scheme,
            state,
            q,
            latestAttempt,
            serverBaseUrl,
          ),
        ],
      ],
    );
  }

  Widget _buildAiModelSelectorStrip(ColorScheme scheme) {
    final activeAi = ref.watch(aiProvidersProvider).defaultProvider;
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: _showAiModelPickerSheet,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: scheme.outlineVariant.withValues(alpha: 0.7),
          ),
        ),
        child: Row(
          children: [
            Icon(Icons.smart_toy_outlined, size: 17, color: scheme.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                activeAi == null
                    ? '未配置 AI 接口（点击前往配置）'
                    : '当前模型：${activeAi.name} · ${activeAi.gradeModel}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Text(
              activeAi == null ? '去配置' : '切换 / 自测',
              style: TextStyle(
                fontSize: 12,
                color: scheme.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
            Icon(Icons.chevron_right_rounded, size: 18, color: scheme.primary),
          ],
        ),
      ),
    );
  }

  Widget _buildAttemptReportCard(
    ColorScheme scheme,
    ExamsState state,
    ExamQuestionModel q,
    ExamAttemptModel attempt,
    String serverBaseUrl,
  ) {
    final isSolved = attempt.verdict == 'solved';
    final verdictColor = switch (attempt.verdict) {
      'correct' => Colors.green.shade700,
      'partial' => Colors.orange.shade800,
      'solved' => scheme.primary,
      _ => Colors.red.shade700,
    };
    final verdictLabel = switch (attempt.verdict) {
      'correct' =>
        '作答正确 · ${attempt.score.toStringAsFixed(1)} / ${attempt.maxScore.toStringAsFixed(0)} 分',
      'partial' =>
        '部分正确 · ${attempt.score.toStringAsFixed(1)} / ${attempt.maxScore.toStringAsFixed(0)} 分',
      'solved' => 'AI 直接解答',
      _ =>
        '存在错误 · ${attempt.score.toStringAsFixed(1)} / ${attempt.maxScore.toStringAsFixed(0)} 分',
    };

    return ShiyiSurfaceCard(
      isReadingSurface: true,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Score & Verdict Header + Native Action Buttons
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: verdictColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  verdictLabel,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: verdictColor,
                    fontSize: 13.5,
                  ),
                ),
              ),
              if (attempt.aiModelUsed.isNotEmpty)
                Text(
                  attempt.aiModelUsed,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              FilledButton.tonalIcon(
                onPressed: () =>
                    showMistakeToFlashcardDialog(context, question: q),
                icon: Icon(
                  q.linkedFlashcardNoteId != null
                      ? Icons.check_circle_outline
                      : Icons.auto_awesome_rounded,
                  size: 17,
                ),
                label: Text(
                  q.linkedFlashcardNoteId != null ? '再生成一张闪卡' : '一键生成拾遗闪卡',
                ),
              ),
              if (!isSolved && attempt.aiTranscribedAnswer.isNotEmpty)
                TextButton.icon(
                  onPressed: state.grading
                      ? null
                      : () => _showCorrectionRegradeDialog(q, attempt),
                  icon: const Icon(Icons.edit_note_rounded, size: 16),
                  label: const Text('识别有误？纠偏重判'),
                ),
            ],
          ),
          if (attempt.mistakeTags.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                for (final t in attempt.mistakeTags)
                  Chip(
                    visualDensity: VisualDensity.compact,
                    label: Text('#$t', style: const TextStyle(fontSize: 11.5)),
                  ),
              ],
            ),
          ],

          // Unified Offline KaTeX + Markdown Report (Summary, Transcribed Answer, Steps, Solution, Followups)
          const SizedBox(height: 10),
          ExamAttemptMathBody(
            attempt: attempt,
            backgroundColor: scheme.surface,
          ),

          // Contextual Follow-up Q&A Input
          const SizedBox(height: 14),
          const Divider(),
          const SizedBox(height: 6),
          const Text(
            '针对本题继续追问 AI 助教',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _followupCtrl,
                  decoration: const InputDecoration(
                    hintText: '例如：为什么下限 x=0 不能直接约掉？',
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                  onSubmitted: (val) async {
                    if (val.trim().isEmpty) return;
                    _followupCtrl.clear();
                    await ref
                        .read(examsProvider.notifier)
                        .sendFollowup(attempt.id, val);
                  },
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.tonal(
                onPressed: state.followupLoading
                    ? null
                    : () async {
                        final msg = _followupCtrl.text.trim();
                        if (msg.isEmpty) return;
                        _followupCtrl.clear();
                        await ref
                            .read(examsProvider.notifier)
                            .sendFollowup(attempt.id, msg);
                      },
                child: state.followupLoading
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('追问'),
              ),
            ],
          ),
          if (state.followupLoading) ...[
            const SizedBox(height: 10),
            AiLiveProgressCard(
              kind: AiActivityKind.followup,
              jobId: state.followupJobId,
              pollProgress: ref.read(examsProvider.notifier).pollAiProgress,
              modelHint: ref
                      .watch(aiProvidersProvider)
                      .defaultProvider
                      ?.gradeModel ??
                  '',
              compact: true,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildNotebookLookupView(
    AdaptiveLayoutInfo layout,
    ColorScheme scheme,
    ExamsState state,
    String serverBaseUrl,
  ) {
    final lookup = state.lastLookup;
    final catalog = state.catalog;

    return ListView(
      padding: EdgeInsets.fromLTRB(
        layout.horizontalPadding,
        0,
        layout.horizontalPadding,
        104,
      ),
      children: [
        ShiyiSurfaceCard(
          isReadingSurface: true,
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.manage_search_rounded,
                      size: 20, color: scheme.primary),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      '题号速查 · 线下 / Notein 低 Token 解答',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15.5,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                '在 Notein 或纸上做题时记下题号（如 #2DF-1），回来输入题号或上传 Notein 截图。系统先通过本地索引精准定位单题与对应答案切片，绝不遍历整份题库，大幅节省 Token。',
                style: TextStyle(
                  fontSize: 12.5,
                  color: scheme.onSurfaceVariant,
                  height: 1.5,
                ),
              ),
              if (catalog.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  '快速选择已有题号（共 ${catalog.length} 题）：',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 6),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final item in catalog.take(24)) ...[
                        ActionChip(
                          visualDensity: VisualDensity.compact,
                          avatar: Icon(
                            Icons.tag_rounded,
                            size: 14,
                            color: scheme.primary,
                          ),
                          label: Text(
                            '#${item.questionCode} · ${item.subject} 第${item.questionNo}题',
                            style: const TextStyle(fontSize: 12),
                          ),
                          onPressed: () {
                            final cur = _lookupQueryCtrl.text.trim();
                            final tag = '#${item.questionCode}';
                            if (cur.isEmpty) {
                              _lookupQueryCtrl.text = '$tag ';
                            } else if (!cur.contains(item.questionCode)) {
                              _lookupQueryCtrl.text = '$tag $cur';
                            }
                            setState(() {});
                          },
                        ),
                        const SizedBox(width: 6),
                      ],
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 10),
              TextField(
                controller: _lookupQueryCtrl,
                minLines: 2,
                maxLines: 4,
                decoration: const InputDecoration(
                  border: OutlineInputBorder(),
                  labelText: '题号编码 / 关键词 / 线下作答补充',
                  hintText: '例如：#2DF-1 我的结果是 (e^2)/4，帮我检查哪里错了（或仅填 #2DF-1 直接求解）',
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  if (!kIsWeb)
                    FilledButton.tonalIcon(
                      onPressed: state.lookupLoading
                          ? null
                          : () => _pickImagesInto(
                                _lookupPhotos,
                                fromCamera: false,
                                prefix: 'notein',
                              ),
                      icon: const Icon(Icons.photo_library_outlined, size: 17),
                      label: Text(
                        _lookupPhotos.isEmpty
                            ? '相册选 Notein 截图'
                            : '已选 ${_lookupPhotos.length} 张图',
                      ),
                    ),
                  if (!kIsWeb)
                    OutlinedButton.icon(
                      onPressed: state.lookupLoading
                          ? null
                          : () => _pickImagesInto(
                                _lookupPhotos,
                                fromCamera: true,
                                prefix: 'notein',
                              ),
                      icon: const Icon(Icons.photo_camera_outlined, size: 17),
                      label: const Text('拍纸面草稿'),
                    ),
                  if (kIsWeb)
                    FilledButton.tonalIcon(
                      onPressed: state.lookupLoading
                          ? null
                          : () => _pickImagesInto(
                                _lookupPhotos,
                                fromCamera: false,
                                prefix: 'notein',
                              ),
                      icon: const Icon(Icons.image_outlined, size: 17),
                      label: Text(
                        _lookupPhotos.isEmpty
                            ? '上传 Notein / 线下作答截图'
                            : '已选 ${_lookupPhotos.length} 张图',
                      ),
                    ),
                ],
              ),
              if (_lookupPhotos.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (int i = 0; i < _lookupPhotos.length; i++)
                      InputChip(
                        label: Text(_lookupPhotos[i].$1),
                        onDeleted: () =>
                            setState(() => _lookupPhotos.removeAt(i)),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: SegmentedButton<String>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(
                      value: 'grade',
                      icon: Icon(Icons.grading_rounded, size: 16),
                      label: Text('核对我的作答并批改'),
                    ),
                    ButtonSegment(
                      value: 'solve',
                      icon: Icon(Icons.lightbulb_outline_rounded, size: 16),
                      label: Text('直接给出单题详解'),
                    ),
                  ],
                  selected: {_lookupMode},
                  onSelectionChanged: (s) =>
                      setState(() => _lookupMode = s.first),
                ),
              ),
              const SizedBox(height: 4),
              SwitchListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: const Text('联动 Obsidian 笔记要点'),
                subtitle: const Text('零 Token 本地检索最相关的 1~2 段笔记片段辅助解答'),
                value: _lookupIncludeNotes,
                onChanged: (v) => setState(() => _lookupIncludeNotes = v),
              ),
              const SizedBox(height: 6),
              _buildAiModelSelectorStrip(scheme),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: state.lookupLoading ? null : _submitNotebookLookup,
                  icon: state.lookupLoading
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.bolt_rounded),
                  label: Text(
                    state.lookupLoading
                        ? 'AI 老师速查解答中…'
                        : '定向定位单题并让 AI 解答',
                  ),
                ),
              ),
              if (state.lookupLoading) ...[
                const SizedBox(height: 10),
                AiLiveProgressCard(
                  kind: AiActivityKind.notebookLookup,
                  jobId: state.lookupJobId,
                  pollProgress: ref.read(examsProvider.notifier).pollAiProgress,
                  modelHint: ref
                          .watch(aiProvidersProvider)
                          .defaultProvider
                          ?.gradeModel ??
                      '',
                ),
              ],
            ],
          ),
        ),
        if (lookup != null) ...[
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.green.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.green.withValues(alpha: 0.35)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.savings_outlined,
                        size: 18, color: Colors.green.shade700),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        lookup.tokenSavingsNote,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: Colors.green.shade800,
                        ),
                      ),
                    ),
                  ],
                ),
                if (lookup.referencedNotes.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      for (final title in lookup.referencedNotes)
                        Chip(
                          visualDensity: VisualDensity.compact,
                          avatar: const Icon(Icons.menu_book_outlined, size: 14),
                          label: Text(
                            '引用笔记：$title',
                            style: const TextStyle(fontSize: 11.5),
                          ),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          _buildQuestionScanPane(scheme, lookup.matchedQuestion, serverBaseUrl),
          const SizedBox(height: 12),
          _buildAttemptReportCard(
            scheme,
            state,
            lookup.matchedQuestion,
            lookup.matchedQuestion.attempts.firstOrNull ?? lookup.attempt,
            serverBaseUrl,
          ),
        ],
      ],
    );
  }

  Widget _buildWrongBookView(
    AdaptiveLayoutInfo layout,
    ColorScheme scheme,
    ExamsState state,
    String serverBaseUrl,
  ) {
    final allSubjects = state.mistakes
        .map((m) => m.subject)
        .where((s) => s.isNotEmpty)
        .toSet()
        .toList()
      ..sort();

    final filtered = state.mistakes.where((m) {
      if (_mistakeSubjectFilter != null && m.subject != _mistakeSubjectFilter) {
        return false;
      }
      if (_mistakeStatusFilter != null &&
          m.masteryStatus != _mistakeStatusFilter) {
        return false;
      }
      return true;
    }).toList();

    return ListView(
      padding: EdgeInsets.fromLTRB(
        layout.horizontalPadding,
        0,
        layout.horizontalPadding,
        104,
      ),
      children: [
        // Row 1: Subject filter (single-line scrollable)
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              Text(
                '学科',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(width: 8),
              ChoiceChip(
                showCheckmark: false,
                visualDensity: VisualDensity.compact,
                label: const Text('全部'),
                selected: _mistakeSubjectFilter == null,
                onSelected: (_) => setState(() => _mistakeSubjectFilter = null),
              ),
              for (final sub in allSubjects) ...[
                const SizedBox(width: 6),
                ChoiceChip(
                  showCheckmark: false,
                  visualDensity: VisualDensity.compact,
                  label: Text(sub),
                  selected: _mistakeSubjectFilter == sub,
                  onSelected: (_) =>
                      setState(() => _mistakeSubjectFilter = sub),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 8),
        // Row 2: Mastery status filter (single-line scrollable)
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              Text(
                '状态',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(width: 8),
              for (final st in const [
                (null, '全部'),
                ('wrong', '待攻克'),
                ('reviewing', '复习中'),
                ('mastered', '已掌握'),
              ]) ...[
                ChoiceChip(
                  showCheckmark: false,
                  visualDensity: VisualDensity.compact,
                  label: Text(st.$2),
                  selected: _mistakeStatusFilter == st.$1,
                  onSelected: (_) =>
                      setState(() => _mistakeStatusFilter = st.$1),
                ),
                const SizedBox(width: 6),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (filtered.isEmpty)
          ShiyiSurfaceCard(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                Icon(Icons.check_circle_outline,
                    size: 42, color: scheme.primary),
                const SizedBox(height: 10),
                const Text(
                  '当前筛选下没有错题',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                ),
                const SizedBox(height: 4),
                Text(
                  'AI 批改中判定为「部分正确」或「存在错误」的题目会自动归档至此。',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          )
        else
          for (final m in filtered) ...[
            ShiyiSurfaceCard(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '#${m.displayCode} · ${m.subject} · 第 ${m.questionNo} 题',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 15,
                              ),
                            ),
                            if (m.paperTitle.isNotEmpty)
                              Text(
                                m.paperTitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: m.masteryStatus == 'mastered'
                              ? Colors.green.withValues(alpha: 0.14)
                              : scheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          switch (m.masteryStatus) {
                            'mastered' => '已掌握',
                            'reviewing' => '闪卡复习中',
                            _ => '待攻克',
                          },
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: m.masteryStatus == 'mastered'
                                ? Colors.green.shade700
                                : scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                      if (m.masteryStatus != 'mastered')
                        IconButton(
                          tooltip: '标记已掌握',
                          visualDensity: VisualDensity.compact,
                          onPressed: () => ref
                              .read(examsProvider.notifier)
                              .updateQuestionMastery(
                                m.id,
                                masteryStatus: 'mastered',
                              ),
                          icon: Icon(
                            Icons.check_circle_outline_rounded,
                            size: 20,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                  if (m.ocrMarkdown.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      cleanLatexPreview(m.ocrMarkdown),
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13.5,
                        color: scheme.onSurface,
                        height: 1.45,
                      ),
                    ),
                  ],
                  if (m.mistakeTags.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        for (final t in m.mistakeTags)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: scheme.surfaceContainerLow,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: scheme.outlineVariant
                                    .withValues(alpha: 0.6),
                              ),
                            ),
                            child: Text(
                              '#$t',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 12),
                  // Clean equal-width 2-button bottom bar
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.tonalIcon(
                          onPressed: () async {
                            await ref
                                .read(examsProvider.notifier)
                                .openPaper(m.paperId);
                            await ref
                                .read(examsProvider.notifier)
                                .selectQuestion(m.id);
                            setState(() => _modeIndex = 0);
                          },
                          icon: const Icon(Icons.visibility_outlined, size: 17),
                          label: const Text('查看批改 / 重做'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: () =>
                              showMistakeToFlashcardDialog(context, question: m),
                          icon: const Icon(Icons.auto_awesome_rounded, size: 17),
                          label: Text(
                            m.linkedFlashcardNoteId != null
                                ? '再次制卡'
                                : '一键转闪卡',
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
      ],
    );
  }
}

class _HorizontalDragScrollBehavior extends ScrollBehavior {
  const _HorizontalDragScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => const {
        PointerDeviceKind.touch,
        PointerDeviceKind.mouse,
        PointerDeviceKind.trackpad,
        PointerDeviceKind.stylus,
        PointerDeviceKind.unknown,
      };
}
