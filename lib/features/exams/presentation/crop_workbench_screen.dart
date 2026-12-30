import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/shiyi_surface_card.dart';
import '../../auth/providers/auth_provider.dart';
import '../../cards/providers/cards_provider.dart';
import '../models/exam_models.dart';
import '../providers/exams_provider.dart';

class CropWorkbenchScreen extends ConsumerStatefulWidget {
  const CropWorkbenchScreen({super.key, required this.paperId});
  final String paperId;

  @override
  ConsumerState<CropWorkbenchScreen> createState() =>
      _CropWorkbenchScreenState();
}

class _CropWorkbenchScreenState extends ConsumerState<CropWorkbenchScreen> {
  ExamPaperDetailModel? _paper;
  final Map<String, List<DraftCropBoxModel>> _boxesByPageId = {};
  int _pageIndex = 0;
  String? _selectedBoxId;
  bool _useEnhanced = true;
  bool _loading = true;
  bool _aiCropping = false;
  bool _saving = false;
  String? _statusMsg;

  static const _boxPalette = [
    Color(0xFF1A73E8),
    Color(0xFF1E8E3E),
    Color(0xFFE37400),
    Color(0xFF9334E6),
    Color(0xFFD93025),
    Color(0xFF00838F),
  ];

  @override
  void initState() {
    super.initState();
    _loadPaper();
  }

  Future<void> _loadPaper() async {
    setState(() => _loading = true);
    try {
      final detail =
          await ref.read(examsRepositoryProvider).getPaperDetail(widget.paperId);
      _boxesByPageId.clear();
      for (final p in detail.pages) {
        _boxesByPageId[p.id] = List<DraftCropBoxModel>.from(p.draftBoxes);
      }
      if (mounted) {
        setState(() {
          _paper = detail;
          _pageIndex = 0;
          _selectedBoxId = detail.pages.firstOrNull?.draftBoxes.firstOrNull?.id;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _statusMsg = '加载试卷失败：$e';
        });
      }
    }
  }

  ExamPageModel? get _currentPage {
    final pages = _paper?.pages ?? const [];
    if (pages.isEmpty || _pageIndex >= pages.length) return null;
    return pages[_pageIndex];
  }

  List<DraftCropBoxModel> get _currentBoxes {
    final p = _currentPage;
    if (p == null) return const [];
    return _boxesByPageId[p.id] ?? const [];
  }

  DraftCropBoxModel? get _selectedBox {
    if (_selectedBoxId == null) return null;
    for (final b in _currentBoxes) {
      if (b.id == _selectedBoxId) return b;
    }
    return null;
  }

  int get _totalBoxCount =>
      _boxesByPageId.values.fold<int>(0, (sum, list) => sum + list.length);

  void _updateBox(DraftCropBoxModel updated) {
    final p = _currentPage;
    if (p == null) return;
    final list = List<DraftCropBoxModel>.from(_boxesByPageId[p.id] ?? const []);
    final idx = list.indexWhere((b) => b.id == updated.id);
    if (idx >= 0) {
      list[idx] = updated;
      setState(() => _boxesByPageId[p.id] = list);
    }
  }

  void _addBox() {
    final p = _currentPage;
    if (p == null) return;
    final list = List<DraftCropBoxModel>.from(_boxesByPageId[p.id] ?? const []);
    final nextNum = list.length + 1;
    final id = generateClientUuid();
    // Inherit section name from last box on current page if present
    final inheritedSection = list.isNotEmpty ? list.last.paperSection : '';
    final created = DraftCropBoxModel(
      id: id,
      paperSection: inheritedSection,
      questionNo: '$nextNum',
      questionType: 'calculation',
      maxScore: 0.0, // 0 = AI auto-detect printed score
      groupKey: 'p${p.pageNum}_q${nextNum}_${id.substring(0, 4)}',
      x1: 60,
      y1: 120,
      x2: 940,
      y2: 380,
      label: '第 $nextNum 题',
    );
    list.add(created);
    setState(() {
      _boxesByPageId[p.id] = list;
      _selectedBoxId = id;
    });
  }

  void _deleteSelectedBox() {
    final p = _currentPage;
    final sel = _selectedBox;
    if (p == null || sel == null) return;
    final list = List<DraftCropBoxModel>.from(_boxesByPageId[p.id] ?? const [])
      ..removeWhere((b) => b.id == sel.id);
    setState(() {
      _boxesByPageId[p.id] = list;
      _selectedBoxId = list.firstOrNull?.id;
    });
  }

  void _clearCurrentPageBoxes() {
    final p = _currentPage;
    if (p == null) return;
    setState(() {
      _boxesByPageId[p.id] = [];
      _selectedBoxId = null;
      _statusMsg = '已清空第 ${p.pageNum} 页的全部题框';
    });
  }

  void _mergeWithPreviousBox() {
    final sel = _selectedBox;
    final paper = _paper;
    if (sel == null || paper == null) return;

    DraftCropBoxModel? previous;
    for (int pi = 0; pi <= _pageIndex; pi++) {
      final pageBoxes = _boxesByPageId[paper.pages[pi].id] ?? const [];
      for (final b in pageBoxes) {
        if (b.id == sel.id) break;
        previous = b;
      }
    }
    if (previous == null) {
      setState(() => _statusMsg = '前面没有可合并的题框');
      return;
    }
    _updateBox(
      sel.copyWith(
        paperSection: previous.paperSection,
        questionNo: previous.questionNo,
        groupKey: previous.groupKey,
        questionType: previous.questionType,
        maxScore: previous.maxScore,
        label: '${previous.label}（续）',
      ),
    );
    setState(
      () => _statusMsg =
          '已将当前框合并到${previous!.paperSection.isNotEmpty ? '${previous.paperSection} · ' : ''}第 ${previous.questionNo} 题，确认切题后将自动拼接为一张完整长图',
    );
  }

  Future<void> _runAutoCrop({required bool currentPageOnly}) async {
    final page = _currentPage;
    if (currentPageOnly && page == null) return;
    setState(() {
      _aiCropping = true;
      _statusMsg = currentPageOnly
          ? '正在调用视觉模型识别第 ${page!.pageNum} 页题目（自动判断子卷名、题型与分值）…'
          : '正在调用视觉模型逐页切分整份文档（共 ${_paper?.pages.length ?? 0} 页），请稍候…';
    });
    try {
      final res = await ref.read(examsRepositoryProvider).autoCropPaper(
            widget.paperId,
            pageId: currentPageOnly ? page!.id : null,
          );
      for (final p in res.pages) {
        if (!currentPageOnly || p.id == page!.id) {
          _boxesByPageId[p.id] = List<DraftCropBoxModel>.from(p.draftBoxes);
        }
      }
      if (mounted) {
        setState(() {
          _aiCropping = false;
          _selectedBoxId = _currentBoxes.firstOrNull?.id;
          _statusMsg = currentPageOnly
              ? '第 ${page!.pageNum} 页 AI 切题完成（模型：${res.modelUsed}，识别 ${_currentBoxes.length} 题，已自动判断子卷、题型与分值）'
              : '全卷 AI 切题完成（模型：${res.modelUsed}，共 $_totalBoxCount 个题框）';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _aiCropping = false;
          _statusMsg = 'AI 切题失败：$e';
        });
      }
    }
  }

  Future<void> _autoDetectVisionModel(AiProviderModel provider) async {
    setState(() => _statusMsg = '正在自动探测该接口下可用于视觉切题的模型…');
    final res = await ref
        .read(aiProvidersProvider.notifier)
        .detectVisionModels(provider.id, applyRecommended: true);
    if (!mounted) return;
    if (res != null && res.ok) {
      setState(
        () => _statusMsg =
            '已自动切换到可用视觉切题模型：${res.recommendedCropModel}，现在可以点击「AI 切本页」了！',
      );
    } else {
      setState(
        () => _statusMsg = res?.message ?? '未探测到支持视觉切题的模型，请在 AI 设置中切换或添加视觉模型',
      );
    }
  }

  Future<void> _confirmAndCrop() async {
    if (_totalBoxCount == 0) {
      setState(() => _statusMsg = '当前还没有任何题框，请先点击「AI 切本页」或「新增题框」');
      return;
    }
    setState(() {
      _saving = true;
      _statusMsg = null;
    });
    try {
      await ref
          .read(examsRepositoryProvider)
          .confirmCrops(widget.paperId, _boxesByPageId);
      await ref.read(examsProvider.notifier).loadInitial();
      await ref.read(examsProvider.notifier).openPaper(widget.paperId);
      if (mounted) {
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _statusMsg = '裁剪保存失败：$e';
        });
      }
    }
  }

  Future<void> _editSelectedMeta() async {
    final sel = _selectedBox;
    final page = _currentPage;
    if (sel == null || page == null) return;
    final secCtrl = TextEditingController(text: sel.paperSection);
    final noCtrl = TextEditingController(text: sel.questionNo);
    final scoreCtrl = TextEditingController(
      text: sel.maxScore > 0 ? sel.maxScore.toStringAsFixed(0) : '',
    );
    final groupCtrl = TextEditingController(text: sel.groupKey);
    String qtype = sel.questionType;
    bool applySectionToPage = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('编辑题框属性'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: secCtrl,
                  decoration: const InputDecoration(
                    labelText: '所属子卷 / 套卷名（合集 PDF 防题号冲突，可留空）',
                    hintText: '例如：2024期末A卷、模拟卷二',
                  ),
                ),
                CheckboxListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    '同步应用到本页所有题框',
                    style: TextStyle(fontSize: 12.5),
                  ),
                  value: applySectionToPage,
                  onChanged: (v) =>
                      setLocal(() => applySectionToPage = v ?? false),
                ),
                TextField(
                  controller: noCtrl,
                  decoration: const InputDecoration(labelText: '题号（如 1、2(1)）'),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: qtype,
                        decoration: const InputDecoration(labelText: '题型'),
                        items: const [
                          DropdownMenuItem(
                            value: 'choice',
                            child: Text('选择题'),
                          ),
                          DropdownMenuItem(
                            value: 'fill_blank',
                            child: Text('填空题'),
                          ),
                          DropdownMenuItem(
                            value: 'calculation',
                            child: Text('计算题'),
                          ),
                          DropdownMenuItem(
                            value: 'proof',
                            child: Text('证明题'),
                          ),
                          DropdownMenuItem(
                            value: 'short_answer',
                            child: Text('简答题'),
                          ),
                        ],
                        onChanged: (v) {
                          if (v != null) setLocal(() => qtype = v);
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: scoreCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          labelText: '分值（留空=AI自动）',
                          hintText: '例如 10',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: groupCtrl,
                  decoration: const InputDecoration(
                    labelText: '合并分组 ID（同子卷内相同 ID 将拼成一题）',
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
              onPressed: () {
                final newSec = secCtrl.text.trim();
                final parsedScore = double.tryParse(scoreCtrl.text.trim()) ?? 0.0;
                _updateBox(
                  sel.copyWith(
                    paperSection: newSec,
                    questionNo: noCtrl.text.trim().isEmpty
                        ? sel.questionNo
                        : noCtrl.text.trim(),
                    questionType: qtype,
                    maxScore: parsedScore >= 0 ? parsedScore : 0.0,
                    groupKey: groupCtrl.text.trim().isEmpty
                        ? sel.groupKey
                        : groupCtrl.text.trim(),
                  ),
                );
                if (applySectionToPage) {
                  final list = List<DraftCropBoxModel>.from(
                    _boxesByPageId[page.id] ?? const [],
                  );
                  for (var i = 0; i < list.length; i++) {
                    list[i] = list[i].copyWith(paperSection: newSec);
                  }
                  setState(() => _boxesByPageId[page.id] = list);
                }
                Navigator.of(ctx).pop();
              },
              child: const Text('确定'),
            ),
          ],
        ),
      ),
    );
    secCtrl.dispose();
    noCtrl.dispose();
    scoreCtrl.dispose();
    groupCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final serverBaseUrl = ref.watch(authProvider).serverUrl;
    final aiState = ref.watch(aiProvidersProvider);
    final activeAi = aiState.defaultProvider;
    final cropVision = activeAi == null
        ? ModelVisionSupport.unknown
        : classifyModelVision(activeAi.cropModel, protocol: activeAi.protocol);
    final isTextOnlyCropModel =
        activeAi != null && cropVision == ModelVisionSupport.textOnly;
    final isDetectingVision =
        activeAi != null && aiState.detectingVisionId == activeAi.id;

    final page = _currentPage;
    final boxes = _currentBoxes;
    final sel = _selectedBox;
    final isCompact = MediaQuery.sizeOf(context).width < 600;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          _paper?.title ?? '智能切题微调台',
          overflow: TextOverflow.ellipsis,
        ),
        actions: isCompact
            ? null
            : [
                FilledButton.tonalIcon(
                  onPressed: (_aiCropping || _saving || page == null)
                      ? null
                      : () => _runAutoCrop(currentPageOnly: true),
                  icon: _aiCropping
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.auto_fix_high_rounded, size: 17),
                  label: const Text('AI 切本页'),
                ),
                const SizedBox(width: 8),
                if ((_paper?.pages.length ?? 0) > 1) ...[
                  OutlinedButton.icon(
                    onPressed: (_aiCropping || _saving || page == null)
                        ? null
                        : () => _runAutoCrop(currentPageOnly: false),
                    icon: const Icon(Icons.auto_awesome_motion_outlined,
                        size: 16),
                    label: const Text('AI 切全卷'),
                  ),
                  const SizedBox(width: 8),
                ],
                FilledButton.icon(
                  onPressed: (_saving || _loading || page == null)
                      ? null
                      : _confirmAndCrop,
                  icon: _saving
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.check_rounded, size: 18),
                  label: Text('确认切题 ($_totalBoxCount)'),
                ),
                const SizedBox(width: 12),
              ],
      ),
      bottomNavigationBar: isCompact && !_loading && page != null
          ? SafeArea(
              top: false,
              child: Container(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
                decoration: BoxDecoration(
                  color: scheme.surface,
                  border: Border(
                    top: BorderSide(
                      color: scheme.outlineVariant.withValues(alpha: 0.5),
                    ),
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: FilledButton.tonalIcon(
                        onPressed: (_aiCropping || _saving)
                            ? null
                            : () => _runAutoCrop(currentPageOnly: true),
                        icon: _aiCropping
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.auto_fix_high_rounded, size: 17),
                        label: const Text('AI 切本页'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: _saving ? null : _confirmAndCrop,
                        icon: _saving
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.check_rounded, size: 18),
                        label: Text('确认 ($_totalBoxCount)'),
                      ),
                    ),
                  ],
                ),
              ),
            )
          : null,
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : page == null
              ? const Center(child: Text('该试卷暂无页面'))
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Vision Model Readiness Banner
                    if (activeAi != null && isTextOnlyCropModel)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        color: Colors.orange.withValues(alpha: 0.14),
                        child: Wrap(
                          spacing: 10,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Icon(
                              Icons.warning_amber_rounded,
                              size: 18,
                              color: Colors.orange.shade800,
                            ),
                            Text(
                              '当前切题模型「${activeAi.cropModel}」是纯文本模型，不支持看图切题',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: Colors.orange.shade900,
                              ),
                            ),
                            FilledButton.tonalIcon(
                              onPressed: isDetectingVision
                                  ? null
                                  : () => _autoDetectVisionModel(activeAi),
                              icon: isDetectingVision
                                  ? const SizedBox(
                                      width: 13,
                                      height: 13,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(Icons.visibility_outlined,
                                      size: 15),
                              label: Text(
                                isDetectingVision
                                    ? '探测中…'
                                    : '一键筛选并切换视觉切题模型',
                              ),
                            ),
                          ],
                        ),
                      ),
                    // Top toolbar: page pager + enhanced/raw switch + box actions (left-aligned)
                    Material(
                      color: scheme.surfaceContainerLow,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  onPressed: _pageIndex > 0
                                      ? () => setState(() {
                                            _pageIndex--;
                                            _selectedBoxId =
                                                _currentBoxes.firstOrNull?.id;
                                          })
                                      : null,
                                  icon: const Icon(Icons.chevron_left_rounded),
                                ),
                                Text(
                                  '第 ${_pageIndex + 1} / ${_paper!.pages.length} 页',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  onPressed:
                                      _pageIndex < _paper!.pages.length - 1
                                          ? () => setState(() {
                                                _pageIndex++;
                                                _selectedBoxId = _currentBoxes
                                                    .firstOrNull?.id;
                                              })
                                          : null,
                                  icon: const Icon(Icons.chevron_right_rounded),
                                ),
                              ],
                            ),
                            SegmentedButton<bool>(
                              showSelectedIcon: false,
                              segments: const [
                                ButtonSegment(value: true, label: Text('去阴影')),
                                ButtonSegment(value: false, label: Text('原图')),
                              ],
                              selected: {_useEnhanced},
                              onSelectionChanged: (s) =>
                                  setState(() => _useEnhanced = s.first),
                            ),
                            OutlinedButton.icon(
                              onPressed: _addBox,
                              icon: const Icon(Icons.add_box_outlined, size: 17),
                              label: const Text('新增题框'),
                            ),
                            if (boxes.isNotEmpty)
                              OutlinedButton.icon(
                                onPressed: _clearCurrentPageBoxes,
                                icon: const Icon(Icons.layers_clear_outlined,
                                    size: 16),
                                label: const Text('清空本页'),
                              ),
                            if (isCompact && (_paper?.pages.length ?? 0) > 1)
                              OutlinedButton.icon(
                                onPressed: (_aiCropping || _saving)
                                    ? null
                                    : () => _runAutoCrop(currentPageOnly: false),
                                icon: const Icon(
                                  Icons.auto_awesome_motion_outlined,
                                  size: 16,
                                ),
                                label: const Text('切全卷'),
                              ),
                            if (activeAi != null && !isTextOnlyCropModel)
                              ActionChip(
                                visualDensity: VisualDensity.compact,
                                avatar: Icon(
                                  cropVision == ModelVisionSupport.vision
                                      ? Icons.visibility_outlined
                                      : Icons.smart_toy_outlined,
                                  size: 15,
                                  color: scheme.primary,
                                ),
                                label: Text(
                                  '切题模型：${activeAi.cropModel}',
                                  style: const TextStyle(fontSize: 12),
                                ),
                                onPressed: isDetectingVision
                                    ? null
                                    : () => _autoDetectVisionModel(activeAi),
                              ),
                            if (sel != null) ...[
                              OutlinedButton.icon(
                                onPressed: _editSelectedMeta,
                                icon: const Icon(Icons.edit_outlined, size: 16),
                                label: Text(
                                  '${sel.paperSection.isNotEmpty ? '${sel.paperSection}·' : ''}第${sel.questionNo}题属性',
                                ),
                              ),
                              OutlinedButton.icon(
                                onPressed: _mergeWithPreviousBox,
                                icon: const Icon(Icons.merge_type_rounded,
                                    size: 16),
                                label: const Text('合并到上一题'),
                              ),
                              IconButton(
                                tooltip: '删除选中框',
                                onPressed: _deleteSelectedBox,
                                icon: Icon(Icons.delete_outline,
                                    color: scheme.error),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    if (_statusMsg != null)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        color: scheme.secondaryContainer,
                        child: Text(
                          _statusMsg!,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: scheme.onSecondaryContainer,
                          ),
                        ),
                      )
                    else if (boxes.isEmpty)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        color: scheme.primaryContainer.withValues(alpha: 0.35),
                        child: Text(
                          '第 ${page.pageNum} 页当前为空白画布（未自动乱框）：可点「AI 切本页」自动识别题号、题型、分值与子卷，或点「新增题框」手动框选。',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: scheme.onSurface,
                          ),
                        ),
                      ),
                    // Interactive Crop Canvas
                    Expanded(
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: ShiyiSurfaceCard(
                            isReadingSurface: true,
                            padding: const EdgeInsets.all(8),
                            child: AspectRatio(
                              aspectRatio: page.width /
                                  (page.height <= 0 ? 1 : page.height),
                              child: LayoutBuilder(
                                builder: (context, constraints) {
                                  final cw = constraints.maxWidth;
                                  final ch = constraints.maxHeight;
                                  final imgUrl = resolveAbsoluteMediaUrl(
                                    serverBaseUrl,
                                    _useEnhanced
                                        ? page.previewUrl
                                        : page.rawUrl,
                                  );
                                  return Stack(
                                    clipBehavior: Clip.none,
                                    children: [
                                      Positioned.fill(
                                        child: Image.network(
                                          imgUrl,
                                          fit: BoxFit.fill,
                                          errorBuilder: (_, _, _) => const Center(
                                            child: Text('图像加载中或不可用'),
                                          ),
                                        ),
                                      ),
                                      for (int i = 0; i < boxes.length; i++)
                                        _InteractiveBoxOverlay(
                                          box: boxes[i],
                                          canvasWidth: cw,
                                          canvasHeight: ch,
                                          color: _boxPalette[
                                              i % _boxPalette.length],
                                          selected:
                                              boxes[i].id == _selectedBoxId,
                                          onSelect: () => setState(
                                            () => _selectedBoxId = boxes[i].id,
                                          ),
                                          onChange: _updateBox,
                                        ),
                                    ],
                                  );
                                },
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
    );
  }
}

class _InteractiveBoxOverlay extends StatelessWidget {
  const _InteractiveBoxOverlay({
    required this.box,
    required this.canvasWidth,
    required this.canvasHeight,
    required this.color,
    required this.selected,
    required this.onSelect,
    required this.onChange,
  });

  final DraftCropBoxModel box;
  final double canvasWidth;
  final double canvasHeight;
  final Color color;
  final bool selected;
  final VoidCallback onSelect;
  final ValueChanged<DraftCropBoxModel> onChange;

  int _dxToNorm(double dx) => ((dx / canvasWidth) * 1000).round();
  int _dyToNorm(double dy) => ((dy / canvasHeight) * 1000).round();

  @override
  Widget build(BuildContext context) {
    final left = (box.x1 / 1000.0) * canvasWidth;
    final top = (box.y1 / 1000.0) * canvasHeight;
    final width = ((box.x2 - box.x1) / 1000.0) * canvasWidth;
    final height = ((box.y2 - box.y1) / 1000.0) * canvasHeight;

    final tagParts = <String>[
      if (box.paperSection.isNotEmpty) box.paperSection,
      '第${box.questionNo}题',
      questionTypeLabel(box.questionType),
      if (box.maxScore > 0) '${box.maxScore.toStringAsFixed(0)}分',
    ];

    return Positioned(
      left: left,
      top: top,
      width: width.clamp(24.0, canvasWidth),
      height: height.clamp(24.0, canvasHeight),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: GestureDetector(
              onTap: onSelect,
              onPanUpdate: (d) {
                onSelect();
                final dnx = _dxToNorm(d.delta.dx);
                final dny = _dyToNorm(d.delta.dy);
                final wNorm = box.x2 - box.x1;
                final hNorm = box.y2 - box.y1;
                final nx1 = (box.x1 + dnx).clamp(0, 1000 - wNorm);
                final ny1 = (box.y1 + dny).clamp(0, 1000 - hNorm);
                onChange(
                  box.copyWith(
                    x1: nx1,
                    y1: ny1,
                    x2: nx1 + wNorm,
                    y2: ny1 + hNorm,
                  ),
                );
              },
              child: Container(
                decoration: BoxDecoration(
                  color: color.withValues(alpha: selected ? 0.18 : 0.08),
                  border: Border.all(
                    color: color,
                    width: selected ? 2.5 : 1.5,
                  ),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Align(
                  alignment: Alignment.topLeft,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: color,
                      borderRadius: const BorderRadius.only(
                        topLeft: Radius.circular(4),
                        bottomRight: Radius.circular(6),
                      ),
                    ),
                    child: Text(
                      tagParts.join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (selected) ...[
            _CornerHandle(
              alignment: Alignment.topLeft,
              color: color,
              onDrag: (d) {
                final nx1 = (box.x1 + _dxToNorm(d.dx)).clamp(0, box.x2 - 40);
                final ny1 = (box.y1 + _dyToNorm(d.dy)).clamp(0, box.y2 - 40);
                onChange(box.copyWith(x1: nx1, y1: ny1));
              },
            ),
            _CornerHandle(
              alignment: Alignment.topRight,
              color: color,
              onDrag: (d) {
                final nx2 = (box.x2 + _dxToNorm(d.dx)).clamp(box.x1 + 40, 1000);
                final ny1 = (box.y1 + _dyToNorm(d.dy)).clamp(0, box.y2 - 40);
                onChange(box.copyWith(x2: nx2, y1: ny1));
              },
            ),
            _CornerHandle(
              alignment: Alignment.bottomLeft,
              color: color,
              onDrag: (d) {
                final nx1 = (box.x1 + _dxToNorm(d.dx)).clamp(0, box.x2 - 40);
                final ny2 = (box.y2 + _dyToNorm(d.dy)).clamp(box.y1 + 40, 1000);
                onChange(box.copyWith(x1: nx1, y2: ny2));
              },
            ),
            _CornerHandle(
              alignment: Alignment.bottomRight,
              color: color,
              onDrag: (d) {
                final nx2 = (box.x2 + _dxToNorm(d.dx)).clamp(box.x1 + 40, 1000);
                final ny2 = (box.y2 + _dyToNorm(d.dy)).clamp(box.y1 + 40, 1000);
                onChange(box.copyWith(x2: nx2, y2: ny2));
              },
            ),
          ],
        ],
      ),
    );
  }
}

class _CornerHandle extends StatelessWidget {
  const _CornerHandle({
    required this.alignment,
    required this.color,
    required this.onDrag,
  });

  final Alignment alignment;
  final Color color;
  final ValueChanged<Offset> onDrag;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: alignment,
      child: GestureDetector(
        onPanUpdate: (d) => onDrag(d.delta),
        child: Container(
          width: 22,
          height: 22,
          decoration: BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
            border: Border.all(color: color, width: 2.5),
            boxShadow: const [BoxShadow(blurRadius: 3, color: Colors.black26)],
          ),
        ),
      ),
    );
  }
}
