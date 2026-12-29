import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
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

class ExamsPage extends ConsumerStatefulWidget {
  const ExamsPage({super.key});

  @override
  ConsumerState<ExamsPage> createState() => _ExamsPageState();
}

class _ExamsPageState extends ConsumerState<ExamsPage> {
  int _modeIndex = 0; // 0 = 试卷刷题, 1 = 错题本
  double _splitFraction = 0.48;
  String? _mistakeSubjectFilter;
  String? _mistakeStatusFilter;

  // Answer submission form state
  final _answerTextCtrl = TextEditingController();
  final _refAnswerCtrl = TextEditingController();
  final _followupCtrl = TextEditingController();
  final List<(String filename, Uint8List bytes)> _answerPhotos = [];
  double _maxScore = 10.0;
  String? _lastBoundQuestionId;

  @override
  void dispose() {
    _answerTextCtrl.dispose();
    _refAnswerCtrl.dispose();
    _followupCtrl.dispose();
    super.dispose();
  }

  void _syncQuestionInputs(ExamQuestionModel? q) {
    if (q == null || q.id == _lastBoundQuestionId) return;
    _lastBoundQuestionId = q.id;
    _refAnswerCtrl.text = q.referenceAnswer;
    _answerTextCtrl.clear();
    _answerPhotos.clear();
  }

  Future<void> _pickAnswerPhoto({required bool fromCamera}) async {
    try {
      if (fromCamera && !kIsWeb) {
        final shot = await ImagePicker().pickImage(
          source: ImageSource.camera,
          imageQuality: 90,
        );
        if (shot == null) return;
        final bytes = await shot.readAsBytes();
        if (bytes.isNotEmpty) {
          setState(
            () => _answerPhotos.add(('handwrite_${_answerPhotos.length + 1}.jpg', bytes)),
          );
        }
      } else {
        final picked = await FilePicker.pickFiles(
          type: FileType.custom,
          allowedExtensions: const ['jpg', 'jpeg', 'png', 'webp'],
        );
        for (final f in picked) {
          final bytes = await f.readAsBytes();
          if (bytes.isNotEmpty) _answerPhotos.add((f.name, bytes));
        }
        if (picked.isNotEmpty) setState(() {});
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('获取手写作答图失败：$e')),
        );
      }
    }
  }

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
            final filteredModels = active.availableModels
                .where((m) => query.isEmpty || m.toLowerCase().contains(query))
                .toList();
            final currentModel = targetTask == 'crop'
                ? active.cropModel
                : active.gradeModel;
            final isRefreshing = currentState.testingId == active.id;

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
                            return ListTile(
                              dense: true,
                              leading: Icon(
                                selected
                                    ? Icons.check_circle_rounded
                                    : Icons.smart_toy_outlined,
                                size: 20,
                                color: selected
                                    ? scheme.primary
                                    : scheme.onSurfaceVariant,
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
                              trailing: selected
                                  ? Text(
                                      '当前',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: scheme.primary,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    )
                                  : null,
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
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('整卷参考答案 · ${paper.title}'),
        content: SizedBox(
          width: 520,
          child: TextField(
            controller: ctrl,
            minLines: 5,
            maxLines: 12,
            decoration: const InputDecoration(
              border: OutlineInputBorder(),
              hintText: '粘贴整份试卷的参考答案或评分细则…',
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () async {
              Navigator.of(ctx).pop();
              await ref
                  .read(examsProvider.notifier)
                  .savePaperAnswerKey(paper.id, ctrl.text);
            },
            child: const Text('保存参考答案'),
          ),
        ],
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

    final modeToggle = SegmentedButton<int>(
      showSelectedIcon: false,
      segments: [
        const ButtonSegment(
          value: 0,
          icon: Icon(Icons.description_outlined, size: 17),
          label: Text('试卷刷题'),
        ),
        ButtonSegment(
          value: 1,
          icon: const Icon(Icons.bookmark_remove_outlined, size: 17),
          label: Text('错题本 (${state.mistakes.length})'),
        ),
      ],
      selected: {_modeIndex},
      onSelectionChanged: (s) => setState(() => _modeIndex = s.first),
    );

    final activeAi = aiState.defaultProvider;
    final aiButtonLabel = activeAi == null
        ? '配置 AI 接口'
        : '${activeAi.name} · ${activeAi.gradeModel}';

    final topToolbar = Padding(
      padding: EdgeInsets.fromLTRB(
        layout.horizontalPadding,
        6,
        layout.horizontalPadding,
        10,
      ),
      child: layout.isExpandedOrLarger
          ? Row(
              children: [
                modeToggle,
                const Spacer(),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 280),
                  child: OutlinedButton.icon(
                    onPressed: _showAiModelPickerSheet,
                    icon: Icon(
                      activeAi == null
                          ? Icons.key_off_outlined
                          : Icons.smart_toy_outlined,
                      size: 17,
                    ),
                    label: Text(
                      aiButtonLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                FilledButton.icon(
                  onPressed: _handleUploadPaper,
                  icon: const Icon(Icons.upload_file_outlined, size: 17),
                  label: const Text('上传试卷'),
                ),
              ],
            )
          : Column(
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
              ],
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
          child: _modeIndex == 1
              ? _buildWrongBookView(layout, scheme, state, serverBaseUrl)
              : _buildPapersWorkspace(layout, scheme, state, serverBaseUrl),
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

    // Paper & question selector strip
    final selectorHeader = Padding(
      padding: EdgeInsets.fromLTRB(
        layout.horizontalPadding,
        0,
        layout.horizontalPadding,
        8,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final p in state.papers) ...[
                  ChoiceChip(
                    selected: p.id == activePaper?.id,
                    label: Text('${p.title} · ${p.subject} (${p.questionCount}题)'),
                    onSelected: (_) => notifier.openPaper(p.id),
                  ),
                  const SizedBox(width: 8),
                ],
              ],
            ),
          ),
          if (activePaper != null) ...[
            const SizedBox(height: 8),
            Wrap(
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
                    activePaper.answerKeyText.isEmpty ? '添加整卷参考答案' : '查看/改参考答案',
                  ),
                ),
                for (final q in activePaper.questions)
                  ChoiceChip(
                    visualDensity: VisualDensity.compact,
                    selected: q.id == activeQuestion?.id,
                    avatar: q.latestVerdict == null
                        ? null
                        : Icon(
                            q.latestVerdict == 'correct'
                                ? Icons.check_circle
                                : (q.latestVerdict == 'partial'
                                    ? Icons.warning_amber_rounded
                                    : Icons.cancel),
                            size: 16,
                            color: q.latestVerdict == 'correct'
                                ? Colors.green
                                : (q.latestVerdict == 'partial'
                                    ? Colors.orange
                                    : Colors.red),
                          ),
                    label: Text('第 ${q.questionNo} 题'),
                    onSelected: (_) => notifier.selectQuestion(q.id),
                  ),
              ],
            ),
          ],
        ],
      ),
    );

    if (activePaper != null && activePaper.questions.isEmpty) {
      return Column(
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
                child: Text(
                  '原题扫描区 · 第 ${q.questionNo} 题',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                ),
              ),
              if (q.isWrongBook)
                Chip(
                  visualDensity: VisualDensity.compact,
                  avatar: const Icon(Icons.bookmark, size: 14, color: Colors.red),
                  label: const Text('错题本', style: TextStyle(fontSize: 11.5)),
                ),
            ],
          ),
          const SizedBox(height: 10),
          if (q.croppedImageUrls.isNotEmpty) ...[
            for (final url in q.croppedImageUrls)
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  constraints: const BoxConstraints(maxHeight: 380),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerLow,
                    border: Border.all(color: scheme.outlineVariant),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: InteractiveViewer(
                    minScale: 0.8,
                    maxScale: 4.0,
                    child: Image.network(
                      resolveAbsoluteMediaUrl(serverBaseUrl, url),
                      fit: BoxFit.contain,
                      errorBuilder: (_, _, _) => const Padding(
                        padding: EdgeInsets.all(24),
                        child: Center(child: Text('原题裁剪图加载中')),
                      ),
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 10),
          ],
          if (q.ocrMarkdown.isNotEmpty) ...[
            Text(
              '题干识别文本',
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
              child: SelectableText(
                q.ocrMarkdown,
                style: const TextStyle(fontSize: 14, height: 1.55),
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
        // Answer Submission Card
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
                  const Expanded(
                    child: Text(
                      '手写作答与 AI 分步批改',
                      style:
                          TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                    ),
                  ),
                  DropdownButton<double>(
                    value: _maxScore,
                    underline: const SizedBox.shrink(),
                    items: const [
                      DropdownMenuItem(value: 5.0, child: Text('满分 5')),
                      DropdownMenuItem(value: 10.0, child: Text('满分 10')),
                      DropdownMenuItem(value: 12.0, child: Text('满分 12')),
                      DropdownMenuItem(value: 15.0, child: Text('满分 15')),
                      DropdownMenuItem(value: 20.0, child: Text('满分 20')),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => _maxScore = v);
                    },
                  ),
                ],
              ),
              const SizedBox(height: 10),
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
                    icon: const Icon(Icons.image_outlined, size: 17),
                    label: Text(
                      _answerPhotos.isEmpty
                          ? '选择作答照片'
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
              const SizedBox(height: 10),
              Builder(
                builder: (context) {
                  final activeAi = ref.watch(aiProvidersProvider).defaultProvider;
                  return InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: _showAiModelPickerSheet,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: scheme.outlineVariant.withValues(alpha: 0.7),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.smart_toy_outlined,
                            size: 17,
                            color: scheme.primary,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              activeAi == null
                                  ? '未配置 AI 接口（点击前往配置）'
                                  : '判卷模型：${activeAi.name} · ${activeAi.gradeModel}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          Text(
                            activeAi == null ? '去配置' : '切换',
                            style: TextStyle(
                              fontSize: 12,
                              color: scheme.primary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Icon(
                            Icons.chevron_right_rounded,
                            size: 18,
                            color: scheme.primary,
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: state.grading ? null : () => _submitGrade(q),
                  icon: state.grading
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.grading_rounded),
                  label: Text(state.grading ? 'AI 正在逐步骤审阅推导…' : '提交 AI 分步批改'),
                ),
              ),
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

  Widget _buildAttemptReportCard(
    ColorScheme scheme,
    ExamsState state,
    ExamQuestionModel q,
    ExamAttemptModel attempt,
    String serverBaseUrl,
  ) {
    final verdictColor = switch (attempt.verdict) {
      'correct' => Colors.green.shade700,
      'partial' => Colors.orange.shade800,
      _ => Colors.red.shade700,
    };
    final verdictLabel = switch (attempt.verdict) {
      'correct' => '作答正确',
      'partial' => '部分正确',
      _ => '存在错误',
    };

    return ShiyiSurfaceCard(
      isReadingSurface: true,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Score & Verdict Header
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
                  '$verdictLabel · ${attempt.score.toStringAsFixed(1)} / ${attempt.maxScore.toStringAsFixed(0)} 分',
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
            ],
          ),
          if (attempt.summary.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              attempt.summary,
              style: const TextStyle(fontSize: 14, height: 1.5),
            ),
          ],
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

          // Stage 1 Anti-Hallucination Transcribed Answer + Correction Re-Grade
          if (attempt.aiTranscribedAnswer.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: scheme.outlineVariant.withValues(alpha: 0.7),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'AI 读取到的手写作答（防幻觉核对）',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: state.grading
                            ? null
                            : () => _showCorrectionRegradeDialog(q, attempt),
                        icon: const Icon(Icons.edit_note_rounded, size: 16),
                        label: const Text('识别有误？纠偏重判'),
                      ),
                    ],
                  ),
                  SelectableText(
                    attempt.aiTranscribedAnswer,
                    style: TextStyle(
                      fontSize: 13,
                      color: scheme.onSurfaceVariant,
                      height: 1.45,
                    ),
                  ),
                ],
              ),
            ),
          ],

          // Stage 2 Step-by-Step Analysis Cards
          if (attempt.stepsAnalysis.isNotEmpty) ...[
            const SizedBox(height: 14),
            const Text(
              '逐步骤推导批注',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
            ),
            const SizedBox(height: 8),
            for (final step in attempt.stepsAnalysis) ...[
              _StepAnalysisTile(step: step),
              const SizedBox(height: 8),
            ],
          ],

          // Standard Solution
          if (attempt.standardSolutionMd.isNotEmpty) ...[
            const SizedBox(height: 10),
            const Text(
              '规范标准解答',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
            ),
            const SizedBox(height: 6),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: scheme.primaryContainer.withValues(alpha: 0.3),
                borderRadius: BorderRadius.circular(12),
              ),
              child: SelectableText(
                attempt.standardSolutionMd,
                style: const TextStyle(fontSize: 13.5, height: 1.55),
              ),
            ),
          ],

          // Contextual Follow-up Q&A
          const SizedBox(height: 14),
          const Divider(),
          const SizedBox(height: 6),
          const Text(
            '针对本题继续追问 AI 助教',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
          ),
          if (attempt.followups.isNotEmpty) ...[
            const SizedBox(height: 8),
            for (final msg in attempt.followups)
              Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: msg.role == 'user'
                      ? scheme.primaryContainer.withValues(alpha: 0.45)
                      : scheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      msg.role == 'user' ? '我的追问' : 'AI 助教解答',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: scheme.primary,
                      ),
                    ),
                    const SizedBox(height: 3),
                    SelectableText(
                      msg.content,
                      style: const TextStyle(fontSize: 13, height: 1.5),
                    ),
                  ],
                ),
              ),
          ],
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
        ],
      ),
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
                              '${m.subject} · 第 ${m.questionNo} 题',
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
                      m.ocrMarkdown,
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

class _StepAnalysisTile extends StatelessWidget {
  const _StepAnalysisTile({required this.step});
  final StepAnalysisModel step;

  @override
  Widget build(BuildContext context) {
    final (icon, color) = switch (step.status) {
      'correct' => (Icons.check_circle_rounded, Colors.green.shade700),
      'warning' => (Icons.warning_amber_rounded, Colors.orange.shade800),
      _ => (Icons.cancel_rounded, Colors.red.shade700),
    };

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  step.step,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13.5,
                    color: color,
                  ),
                ),
                if (step.studentWork.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    '作答：${step.studentWork}',
                    style: const TextStyle(fontSize: 12.5),
                  ),
                ],
                if (step.comment.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    step.comment,
                    style: const TextStyle(fontSize: 13, height: 1.45),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
