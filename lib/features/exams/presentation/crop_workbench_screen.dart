import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/shiyi_surface_card.dart';
import '../../auth/providers/auth_provider.dart';
import '../../cards/providers/cards_provider.dart';
import '../models/exam_models.dart';
import '../providers/exams_provider.dart';
import '../widgets/ai_live_progress_card.dart';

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
  bool _cancelBatchCrop = false;
  int _batchDone = 0;
  int _batchTotal = 0;
  String _batchSection = '';
  List<int> _failedPageIndices = [];
  bool _saving = false;
  String? _statusMsg;
  String? _activeCropJobId;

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
    final curPage = _currentPage;
    if (sel == null || paper == null || curPage == null) return;

    DraftCropBoxModel? previous;
    String? previousPageId;
    for (int pi = 0; pi <= _pageIndex; pi++) {
      final pid = paper.pages[pi].id;
      final pageBoxes = _boxesByPageId[pid] ?? const [];
      for (final b in pageBoxes) {
        if (b.id == sel.id) break;
        previous = b;
        previousPageId = pid;
      }
    }
    if (previous == null || previousPageId == null) {
      setState(() => _statusMsg = '前面没有可合并的题框');
      return;
    }
    final prevBox = previous;

    // Same page: union into ONE clean rectangle so split stems & (1)(2) become a single box!
    if (previousPageId == curPage.id) {
      final merged = prevBox.copyWith(
        x1: prevBox.x1 < sel.x1 ? prevBox.x1 : sel.x1,
        y1: prevBox.y1 < sel.y1 ? prevBox.y1 : sel.y1,
        x2: prevBox.x2 > sel.x2 ? prevBox.x2 : sel.x2,
        y2: prevBox.y2 > sel.y2 ? prevBox.y2 : sel.y2,
        maxScore: prevBox.maxScore >= sel.maxScore ? prevBox.maxScore : sel.maxScore,
      );
      final list = List<DraftCropBoxModel>.from(_boxesByPageId[curPage.id] ?? const []);
      final prevIdx = list.indexWhere((b) => b.id == prevBox.id);
      if (prevIdx != -1) {
        list[prevIdx] = merged;
      }
      list.removeWhere((b) => b.id == sel.id);
      setState(() {
        _boxesByPageId[curPage.id] = list;
        _selectedBoxId = merged.id;
        _statusMsg =
            '已将同页拆开的题框直接合并为一个完整大框（${merged.paperSection.isNotEmpty ? '${merged.paperSection} · ' : ''}第 ${merged.questionNo} 题）';
      });
      return;
    }

    // Cross-page: link via shared groupKey so backend stitches both crops vertically
    _updateBox(
      sel.copyWith(
        paperSection: prevBox.paperSection,
        questionNo: prevBox.questionNo,
        groupKey: prevBox.groupKey,
        questionType: prevBox.questionType,
        maxScore: prevBox.maxScore,
        label: '${prevBox.label}（续）',
      ),
    );
    setState(
      () => _statusMsg =
          '已将当前框跨页合并到${prevBox.paperSection.isNotEmpty ? '${prevBox.paperSection} · ' : ''}第 ${prevBox.questionNo} 题，确认切题后将自动拼接为一张完整长图',
    );
  }

  String _findPreviousSectionBefore(int pageIdx) {
    final pages = _paper?.pages ?? const <ExamPageModel>[];
    for (var i = pageIdx - 1; i >= 0; i--) {
      final list = _boxesByPageId[pages[i].id] ?? const <DraftCropBoxModel>[];
      for (var j = list.length - 1; j >= 0; j--) {
        final sec = list[j].paperSection.trim();
        if (sec.isNotEmpty) return sec;
      }
    }
    return '';
  }

  Future<void> _jumpToPageDialog() async {
    final pages = _paper?.pages ?? const <ExamPageModel>[];
    if (pages.length <= 1) return;
    final ctrl = TextEditingController(text: '${_pageIndex + 1}');
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('跳转到指定页'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            labelText: '页码（1 ~ ${pages.length}）',
            isDense: true,
          ),
          onSubmitted: (_) => Navigator.of(ctx).pop(),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () {
              final target = int.tryParse(ctrl.text.trim());
              Navigator.of(ctx).pop();
              if (target != null && target >= 1 && target <= pages.length) {
                setState(() {
                  _pageIndex = target - 1;
                  _selectedBoxId = _currentBoxes.firstOrNull?.id;
                });
              }
            },
            child: const Text('跳转'),
          ),
        ],
      ),
    );
    ctrl.dispose();
  }

  Future<void> _runAutoCrop({required bool currentPageOnly}) async {
    if (!currentPageOnly) {
      await _showBatchAutoCropDialog();
      return;
    }
    final page = _currentPage;
    if (page == null) return;
    final prevSec = _findPreviousSectionBefore(_pageIndex);
    final jobId = 'crop_${DateTime.now().microsecondsSinceEpoch}';
    setState(() {
      _aiCropping = true;
      _activeCropJobId = jobId;
      _cancelBatchCrop = false;
      _batchDone = 0;
      _batchTotal = 1;
      _batchSection = prevSec;
      _statusMsg = '正在识别第 ${page.pageNum} 页题目…';
    });
    try {
      final res = await ref.read(examsRepositoryProvider).autoCropPaper(
            widget.paperId,
            pageId: page.id,
            previousSection: prevSec,
            jobId: jobId,
          );
      for (final p in res.pages) {
        if (p.id == page.id) {
          _boxesByPageId[p.id] = List<DraftCropBoxModel>.from(p.draftBoxes);
        }
      }
      final sec = res.detectedSection.isNotEmpty
          ? res.detectedSection
          : _currentBoxes
              .map((b) => b.paperSection.trim())
              .firstWhere((s) => s.isNotEmpty, orElse: () => '');
      if (mounted) {
        setState(() {
          _aiCropping = false;
          _activeCropJobId = null;
          _batchTotal = 0;
          _selectedBoxId = _currentBoxes.firstOrNull?.id;
          if (res.message.isNotEmpty) {
            _statusMsg = '${res.message}（模型：${res.modelUsed}）';
          } else {
            _statusMsg =
                '第 ${page.pageNum} 页 AI 切题完成（模型：${res.modelUsed}，识别 ${_currentBoxes.length} 题'
                '${sec.isNotEmpty ? '，子卷/章节：$sec' : ''}）';
          }
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _aiCropping = false;
          _activeCropJobId = null;
          _batchTotal = 0;
          _statusMsg = 'AI 切题失败：$e';
        });
      }
    }
  }

  Future<void> _showBatchAutoCropDialog() async {
    final pages = _paper?.pages ?? const <ExamPageModel>[];
    if (pages.isEmpty) return;

    final uncroppedIndices = <int>[
      for (var i = 0; i < pages.length; i++)
        if ((_boxesByPageId[pages[i].id] ?? const []).isEmpty) i,
    ];
    final defaultStart = _pageIndex + 1;
    final defaultEnd = (_pageIndex + 6).clamp(1, pages.length);
    final startCtrl = TextEditingController(text: '$defaultStart');
    final endCtrl = TextEditingController(text: '$defaultEnd');
    String mode = uncroppedIndices.isNotEmpty && uncroppedIndices.length < pages.length
        ? 'uncropped'
        : 'range'; // range | uncropped | all

    List<int>? chosenIndices;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text('批量 AI 逐页切题（共 ${pages.length} 页）'),
          content: SizedBox(
            width: 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '为避免大文档超时，系统会逐页切题并每页自动存档，且自动读取左侧装订线套卷时间并向下沿用，随时可暂停。',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 10),
                RadioGroup<String>(
                  groupValue: mode,
                  onChanged: (v) {
                    if (v != null) setLocal(() => mode = v);
                  },
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const RadioListTile<String>(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        value: 'range',
                        title: Text('切指定页码范围（推荐按单套卷分批切）'),
                      ),
                      if (mode == 'range')
                        Padding(
                          padding: const EdgeInsets.fromLTRB(32, 0, 8, 8),
                          child: Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: startCtrl,
                                  keyboardType: TextInputType.number,
                                  decoration: const InputDecoration(
                                    labelText: '起始页',
                                    isDense: true,
                                  ),
                                ),
                              ),
                              const Padding(
                                padding: EdgeInsets.symmetric(horizontal: 10),
                                child: Text('~'),
                              ),
                              Expanded(
                                child: TextField(
                                  controller: endCtrl,
                                  keyboardType: TextInputType.number,
                                  decoration: const InputDecoration(
                                    labelText: '结束页',
                                    isDense: true,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      RadioListTile<String>(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        value: 'uncropped',
                        enabled: uncroppedIndices.isNotEmpty,
                        title: Text('仅切尚未切题的页（剩余 ${uncroppedIndices.length} 页）'),
                      ),
                      RadioListTile<String>(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        value: 'all',
                        title: Text('重新逐页切全部 ${pages.length} 页'),
                      ),
                    ],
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
            FilledButton.icon(
              onPressed: () {
                if (mode == 'range') {
                  var s = int.tryParse(startCtrl.text.trim()) ?? defaultStart;
                  var e = int.tryParse(endCtrl.text.trim()) ?? defaultEnd;
                  s = s.clamp(1, pages.length);
                  e = e.clamp(1, pages.length);
                  if (s > e) {
                    final t = s;
                    s = e;
                    e = t;
                  }
                  chosenIndices = [for (var i = s - 1; i <= e - 1; i++) i];
                } else if (mode == 'uncropped') {
                  chosenIndices = uncroppedIndices;
                } else {
                  chosenIndices = [for (var i = 0; i < pages.length; i++) i];
                }
                Navigator.of(ctx).pop();
              },
              icon: const Icon(Icons.play_arrow_rounded, size: 18),
              label: const Text('开始逐页切题'),
            ),
          ],
        ),
      ),
    );
    startCtrl.dispose();
    endCtrl.dispose();

    if (chosenIndices != null && chosenIndices!.isNotEmpty) {
      await _runBatchAutoCrop(chosenIndices!);
    }
  }

  Future<void> _runBatchAutoCrop(List<int> targetIndices) async {
    final pages = _paper?.pages ?? const <ExamPageModel>[];
    if (pages.isEmpty || targetIndices.isEmpty) return;

    var runningSection = _findPreviousSectionBefore(targetIndices.first);
    var completed = 0;
    var knowledgeSkipped = 0;
    var answerPagesDone = 0;
    var answersMatchedTotal = 0;
    final failedIndices = <int>[];
    var lastError = '';
    var lastModel = '';

    setState(() {
      _aiCropping = true;
      _cancelBatchCrop = false;
      _batchDone = 0;
      _batchTotal = targetIndices.length;
      _batchSection = runningSection;
      _failedPageIndices = [];
      _statusMsg =
          '开始逐页 AI 切题（共 ${targetIndices.length} 页，每页自动保存并带失败重试，不会超时）…';
    });

    for (final idx in targetIndices) {
      if (_cancelBatchCrop || !mounted) break;
      final page = pages[idx];
      // Re-sync runningSection from nearest preceding cropped page when targetIndices is sparse
      if (idx > 0 && runningSection.isEmpty) {
        runningSection = _findPreviousSectionBefore(idx);
      }
      setState(() {
        _pageIndex = idx;
        _selectedBoxId = _boxesByPageId[page.id]?.firstOrNull?.id;
        _statusMsg =
            '正在 AI 切第 ${page.pageNum} 页（进度 $completed / ${targetIndices.length}'
            '${runningSection.isNotEmpty ? ' · 当前子卷：$runningSection' : ''} · 累计 $_totalBoxCount 题）…';
      });
      var pageOk = false;
      for (var attempt = 0; attempt < 2; attempt++) {
        if (_cancelBatchCrop || !mounted) break;
        final jobId = 'crop_${DateTime.now().microsecondsSinceEpoch}';
        if (mounted) setState(() => _activeCropJobId = jobId);
        try {
          final res = await ref.read(examsRepositoryProvider).autoCropPaper(
                widget.paperId,
                pageId: page.id,
                previousSection: runningSection,
                jobId: jobId,
              );
          lastModel = res.modelUsed;
          for (final p in res.pages) {
            if (p.id == page.id) {
              _boxesByPageId[p.id] = List<DraftCropBoxModel>.from(p.draftBoxes);
            }
          }
          final pageBoxes = _boxesByPageId[page.id] ?? const <DraftCropBoxModel>[];
          if (res.pageRole == 'knowledge') {
            knowledgeSkipped++;
          } else if (res.pageRole == 'answer_key') {
            answerPagesDone++;
            answersMatchedTotal += res.answersMatched;
            // Sync updated draft_boxes across preceding pages (auto-attached reference answers)
            for (final p in res.pages) {
              if ((_boxesByPageId[p.id] ?? const []).isNotEmpty) {
                _boxesByPageId[p.id] = List<DraftCropBoxModel>.from(p.draftBoxes);
              }
            }
          } else {
            for (var j = pageBoxes.length - 1; j >= 0; j--) {
              final sec = pageBoxes[j].paperSection.trim();
              if (sec.isNotEmpty) {
                runningSection = sec;
                break;
              }
            }
          }
          pageOk = true;
          completed++;
          if (mounted) {
            setState(() {
              _batchDone = completed + failedIndices.length;
              _batchSection = runningSection;
              _selectedBoxId = pageBoxes.firstOrNull?.id;
            });
          }
          break;
        } catch (e) {
          lastError = e.toString();
          if (attempt == 0 && !_cancelBatchCrop && mounted) {
            setState(() {
              _statusMsg = '第 ${page.pageNum} 页请求波动，2 秒后自动重试一次…';
            });
            await Future<void>.delayed(const Duration(seconds: 2));
          }
        }
      }
      if (!pageOk && !_cancelBatchCrop) {
        failedIndices.add(idx);
        if (mounted) {
          setState(() => _batchDone = completed + failedIndices.length);
        }
      }
    }

    if (mounted) {
      final wasCancelled = _cancelBatchCrop;
      final failedNums =
          failedIndices.map((i) => pages[i].pageNum.toString()).join('、');
      setState(() {
        _aiCropping = false;
        _activeCropJobId = null;
        _cancelBatchCrop = false;
        _batchTotal = 0;
        _failedPageIndices = failedIndices;
        _statusMsg = wasCancelled
            ? '已暂停批量切题（已完成 $completed 页并自动保存，累计 $_totalBoxCount 个题框）'
            : '批量 AI 切题完成（成功 $completed 页'
                '${knowledgeSkipped > 0 ? ' · 自动跳过 $knowledgeSkipped 页知识点' : ''}'
                '${answerPagesDone > 0 ? ' · 提取 $answerPagesDone 页参考答案(匹配 $answersMatchedTotal 题)' : ''}'
                '${failedIndices.isNotEmpty ? ' · 失败 ${failedIndices.length} 页：第 $failedNums 页' : ''}'
                '${lastModel.isNotEmpty ? ' · 模型：$lastModel' : ''} · 累计 $_totalBoxCount 个题框'
                '${failedIndices.isNotEmpty && lastError.isNotEmpty ? '；最近报错：$lastError' : '，点右上角「确认切题」即可刷题'}）';
      });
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
    final pages = _paper?.pages ?? const <ExamPageModel>[];
    if (sel == null || page == null) return;
    final secCtrl = TextEditingController(text: sel.paperSection);
    final noCtrl = TextEditingController(text: sel.questionNo);
    final scoreCtrl = TextEditingController(
      text: sel.maxScore > 0 ? sel.maxScore.toStringAsFixed(0) : '',
    );
    final groupCtrl = TextEditingController(text: sel.groupKey);
    final endPageDefault = (_pageIndex + 6).clamp(_pageIndex + 1, pages.length);
    final endPageCtrl = TextEditingController(text: '$endPageDefault');
    String qtype = sel.questionType;
    bool applySectionToPage = false;
    bool applySectionToRange = false;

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
                    hintText: '例如：2024-12 概率论与数理统计B',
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
                if (pages.length > 1) ...[
                  CheckboxListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      '批量改套卷前缀：第 ${page.pageNum} 页起至指定页',
                      style: const TextStyle(fontSize: 12.5),
                    ),
                    value: applySectionToRange,
                    onChanged: (v) => setLocal(() {
                      applySectionToRange = v ?? false;
                      if (applySectionToRange) applySectionToPage = true;
                    }),
                  ),
                  if (applySectionToRange)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: TextField(
                        controller: endPageCtrl,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText:
                              '同步截止页码（${page.pageNum} ~ ${pages.length}）',
                          isDense: true,
                        ),
                      ),
                    ),
                ],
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
                if (applySectionToRange && pages.length > 1) {
                  final endNum = (int.tryParse(endPageCtrl.text.trim()) ??
                          endPageDefault)
                      .clamp(page.pageNum, pages.length);
                  var updatedPages = 0;
                  for (var pi = _pageIndex; pi < endNum; pi++) {
                    final pid = pages[pi].id;
                    final list = List<DraftCropBoxModel>.from(
                      _boxesByPageId[pid] ?? const [],
                    );
                    if (list.isEmpty) continue;
                    for (var i = 0; i < list.length; i++) {
                      list[i] = list[i].copyWith(paperSection: newSec);
                    }
                    _boxesByPageId[pid] = list;
                    updatedPages++;
                  }
                  setState(() {
                    _statusMsg =
                        '已将第 ${page.pageNum} ~ $endNum 页（共 $updatedPages 页有题框页面）的子卷前缀统一更新为「$newSec」';
                  });
                } else if (applySectionToPage) {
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
    endPageCtrl.dispose();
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
                                InkWell(
                                  borderRadius: BorderRadius.circular(8),
                                  onTap: _jumpToPageDialog,
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 4,
                                    ),
                                    child: Text(
                                      '第 ${_pageIndex + 1} / ${_paper!.pages.length} 页',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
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
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    _statusMsg!,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      color: scheme.onSecondaryContainer,
                                    ),
                                  ),
                                ),
                                if (!_aiCropping &&
                                    _failedPageIndices.isNotEmpty) ...[
                                  const SizedBox(width: 8),
                                  FilledButton.tonalIcon(
                                    style: FilledButton.styleFrom(
                                      visualDensity: VisualDensity.compact,
                                    ),
                                    onPressed: () => _runBatchAutoCrop(
                                      List<int>.from(_failedPageIndices),
                                    ),
                                    icon: const Icon(
                                      Icons.refresh_rounded,
                                      size: 16,
                                    ),
                                    label: Text(
                                      '重试失败页 (${_failedPageIndices.length})',
                                    ),
                                  ),
                                ],
                                if (_aiCropping && _batchTotal > 1) ...[
                                  const SizedBox(width: 8),
                                  FilledButton.tonalIcon(
                                    style: FilledButton.styleFrom(
                                      visualDensity: VisualDensity.compact,
                                    ),
                                    onPressed: _cancelBatchCrop
                                        ? null
                                        : () => setState(
                                              () => _cancelBatchCrop = true,
                                            ),
                                    icon: const Icon(
                                      Icons.pause_circle_outline_rounded,
                                      size: 16,
                                    ),
                                    label: Text(
                                      _cancelBatchCrop ? '暂停中…' : '暂停',
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            if (_aiCropping) ...[
                              const SizedBox(height: 6),
                              AiLiveProgressCard(
                                kind: AiActivityKind.crop,
                                jobId: _activeCropJobId,
                                pollProgress: ref
                                    .read(examsRepositoryProvider)
                                    .fetchAiProgress,
                                modelHint: activeAi?.cropModel ?? '',
                                compact: true,
                              ),
                            ],
                            if (_aiCropping && _batchTotal > 1) ...[
                              const SizedBox(height: 6),
                              LinearProgressIndicator(
                                value: _batchDone / _batchTotal,
                                minHeight: 4,
                                borderRadius: BorderRadius.circular(4),
                              ),
                              if (_batchSection.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(top: 4),
                                  child: Text(
                                    '当前识别套卷：$_batchSection（已完成 $_batchDone / $_batchTotal 页）',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: scheme.onSecondaryContainer
                                          .withValues(alpha: 0.85),
                                    ),
                                  ),
                                ),
                            ],
                          ],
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

    final shortSec = box.paperSection.length > 14
        ? '${box.paperSection.substring(0, 14)}…'
        : box.paperSection;
    final tagParts = <String>[
      if (shortSec.isNotEmpty) shortSec,
      '第${box.questionNo}题',
      questionTypeLabel(box.questionType),
      if (box.maxScore > 0) '${box.maxScore.toStringAsFixed(0)}分',
    ];
    final boxWidth = width.clamp(24.0, canvasWidth);
    final boxHeight = height.clamp(24.0, canvasHeight);
    final floatAbove = top >= 20;

    return Positioned(
      left: left,
      top: top,
      width: boxWidth,
      height: boxHeight,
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
                  color: color.withValues(alpha: selected ? 0.14 : 0.06),
                  border: Border.all(
                    color: color,
                    width: selected ? 2.4 : 1.5,
                  ),
                  borderRadius: BorderRadius.circular(5),
                ),
              ),
            ),
          ),
          // Floating pill sits OUTSIDE above the box border so line 1 of the question is never obscured
          Positioned(
            left: floatAbove ? 0 : (selected ? 18 : 2),
            top: floatAbove ? -19 : 2,
            child: IgnorePointer(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: (canvasWidth - left - 6).clamp(90.0, canvasWidth),
                ),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: floatAbove ? 0.94 : 0.82),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    tagParts.join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      height: 1.25,
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (selected) ...[
            // Four-edge midpoint handles for effortless single-axis resizing
            _EdgeHandle(
              alignment: Alignment.topCenter,
              horizontal: true,
              color: color,
              onDrag: (d) {
                final ny1 = (box.y1 + _dyToNorm(d.dy)).clamp(0, box.y2 - 30);
                onChange(box.copyWith(y1: ny1));
              },
            ),
            _EdgeHandle(
              alignment: Alignment.bottomCenter,
              horizontal: true,
              color: color,
              onDrag: (d) {
                final ny2 = (box.y2 + _dyToNorm(d.dy)).clamp(box.y1 + 30, 1000);
                onChange(box.copyWith(y2: ny2));
              },
            ),
            _EdgeHandle(
              alignment: Alignment.centerLeft,
              horizontal: false,
              color: color,
              onDrag: (d) {
                final nx1 = (box.x1 + _dxToNorm(d.dx)).clamp(0, box.x2 - 30);
                onChange(box.copyWith(x1: nx1));
              },
            ),
            _EdgeHandle(
              alignment: Alignment.centerRight,
              horizontal: false,
              color: color,
              onDrag: (d) {
                final nx2 = (box.x2 + _dxToNorm(d.dx)).clamp(box.x1 + 30, 1000);
                onChange(box.copyWith(x2: nx2));
              },
            ),
            _CornerHandle(
              alignment: Alignment.topLeft,
              color: color,
              onDrag: (d) {
                final nx1 = (box.x1 + _dxToNorm(d.dx)).clamp(0, box.x2 - 30);
                final ny1 = (box.y1 + _dyToNorm(d.dy)).clamp(0, box.y2 - 30);
                onChange(box.copyWith(x1: nx1, y1: ny1));
              },
            ),
            _CornerHandle(
              alignment: Alignment.topRight,
              color: color,
              onDrag: (d) {
                final nx2 = (box.x2 + _dxToNorm(d.dx)).clamp(box.x1 + 30, 1000);
                final ny1 = (box.y1 + _dyToNorm(d.dy)).clamp(0, box.y2 - 30);
                onChange(box.copyWith(x2: nx2, y1: ny1));
              },
            ),
            _CornerHandle(
              alignment: Alignment.bottomLeft,
              color: color,
              onDrag: (d) {
                final nx1 = (box.x1 + _dxToNorm(d.dx)).clamp(0, box.x2 - 30);
                final ny2 = (box.y2 + _dyToNorm(d.dy)).clamp(box.y1 + 30, 1000);
                onChange(box.copyWith(x1: nx1, y2: ny2));
              },
            ),
            _CornerHandle(
              alignment: Alignment.bottomRight,
              color: color,
              onDrag: (d) {
                final nx2 = (box.x2 + _dxToNorm(d.dx)).clamp(box.x1 + 30, 1000);
                final ny2 = (box.y2 + _dyToNorm(d.dy)).clamp(box.y1 + 30, 1000);
                onChange(box.copyWith(x2: nx2, y2: ny2));
              },
            ),
          ],
        ],
      ),
    );
  }
}

class _EdgeHandle extends StatelessWidget {
  const _EdgeHandle({
    required this.alignment,
    required this.horizontal,
    required this.color,
    required this.onDrag,
  });

  final Alignment alignment;
  final bool horizontal;
  final Color color;
  final ValueChanged<Offset> onDrag;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: alignment,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onPanUpdate: (d) => onDrag(d.delta),
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Container(
            width: horizontal ? 30 : 8,
            height: horizontal ? 8 : 30,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(5),
              border: Border.all(color: color, width: 2),
              boxShadow: const [BoxShadow(blurRadius: 3, color: Colors.black26)],
            ),
          ),
        ),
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
          width: 18,
          height: 18,
          decoration: BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
            border: Border.all(color: color, width: 2.2),
            boxShadow: const [BoxShadow(blurRadius: 3, color: Colors.black26)],
          ),
        ),
      ),
    );
  }
}
