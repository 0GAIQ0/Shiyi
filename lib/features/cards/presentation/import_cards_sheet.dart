import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../auth/providers/auth_provider.dart';
import '../models/card_models.dart';
import '../providers/cards_provider.dart';

Future<void> showImportCardsSheet(BuildContext context) async {
  await showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => const _ImportCardsSheet(),
  );
}

class _ImportCardsSheet extends ConsumerStatefulWidget {
  const _ImportCardsSheet();

  @override
  ConsumerState<_ImportCardsSheet> createState() => _ImportCardsSheetState();
}

class _ImportCardsSheetState extends ConsumerState<_ImportCardsSheet>
    with SingleTickerProviderStateMixin {
  late final TabController _tabCtrl;

  // CSV state
  final _csvParentDeckCtrl = TextEditingController();
  final _csvTagsCtrl = TextEditingController();
  List<(String filename, Uint8List bytes)> _csvFiles = const [];
  String _notetype = 'auto';
  String _duplicateMode = 'skip';
  bool _escapeLtGt = true;
  bool _convertLegacyTags = true;
  bool _clozeSafeBraces = false;
  bool _newlineToBr = false;
  bool _skipHeaderRow = false;
  CsvPreviewModel? _preview;

  // APKG state
  final _apkgParentDeckCtrl = TextEditingController();
  final _apkgTagsCtrl = TextEditingController();
  (String filename, Uint8List bytes)? _apkgFile;

  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 2, vsync: this);
    _tabCtrl.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    _csvParentDeckCtrl.dispose();
    _csvTagsCtrl.dispose();
    _apkgParentDeckCtrl.dispose();
    _apkgTagsCtrl.dispose();
    super.dispose();
  }

  bool get _useAnyFileTypeOnAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<void> _pickCsvFiles() async {
    setState(() => _error = null);
    try {
      // Android SAF cannot map custom extensions like .csv/.apkg reliably on all OEMs;
      // use FileType.any on Android and validate file suffix locally.
      final picked = await FilePicker.pickFiles(
        type: _useAnyFileTypeOnAndroid ? FileType.any : FileType.custom,
        allowedExtensions:
            _useAnyFileTypeOnAndroid ? null : const ['csv', 'zip', 'txt'],
      );
      if (picked.isEmpty) return;
      final loaded = <(String, Uint8List)>[];
      final rejected = <String>[];
      for (final f in picked) {
        final lower = f.name.toLowerCase();
        if (!lower.endsWith('.csv') &&
            !lower.endsWith('.zip') &&
            !lower.endsWith('.txt')) {
          rejected.add(f.name);
          continue;
        }
        final bytes = await f.readAsBytes();
        if (bytes.isNotEmpty) {
          loaded.add((f.name, bytes));
        }
      }
      if (loaded.isEmpty) {
        if (rejected.isNotEmpty) {
          setState(
            () => _error =
                '不支持的文件格式（${rejected.join('、')}），请选择 .csv / .zip / .txt 文件',
          );
        }
        return;
      }
      setState(() {
        _csvFiles = loaded;
        _preview = null;
        if (rejected.isNotEmpty) {
          _error = '已忽略非 CSV/ZIP 文件：${rejected.join('、')}';
        }
      });
    } catch (e) {
      setState(() => _error = '选择文件失败：$e');
    }
  }

  Future<void> _runCsvPreview() async {
    if (_csvFiles.isEmpty) {
      setState(() => _error = '请先选择至少一个 CSV 或 ZIP 文件');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final res = await ref.read(cardsRepositoryProvider).previewCsv(
            files: _csvFiles,
            parentDeck: _csvParentDeckCtrl.text.trim(),
            extraTags: _csvTagsCtrl.text.trim(),
            notetype: _notetype,
            escapeLtGt: _escapeLtGt,
            convertLegacyTags: _convertLegacyTags,
            clozeSafeBraces: _clozeSafeBraces,
            newlineToBr: _newlineToBr,
            skipHeaderRow: _skipHeaderRow,
          );
      if (mounted) {
        setState(() {
          _preview = res;
          _busy = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = '预览失败：$e';
        });
      }
    }
  }

  Future<void> _commitCsvImport() async {
    if (_csvFiles.isEmpty) {
      setState(() => _error = '请先选择至少一个 CSV 或 ZIP 文件');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final res = await ref.read(cardsRepositoryProvider).commitCsv(
            files: _csvFiles,
            parentDeck: _csvParentDeckCtrl.text.trim(),
            extraTags: _csvTagsCtrl.text.trim(),
            notetype: _notetype,
            duplicateMode: _duplicateMode,
            escapeLtGt: _escapeLtGt,
            convertLegacyTags: _convertLegacyTags,
            clozeSafeBraces: _clozeSafeBraces,
            newlineToBr: _newlineToBr,
            skipHeaderRow: _skipHeaderRow,
          );
      await ref.read(cardsProvider.notifier).syncNow(silent: true);
      if (mounted) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '导入完成：新增 ${res.importedCards} 张闪卡（清洗 ${res.totalFormulas} 处公式，跳过重复 ${res.skippedDuplicates} 条）',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = '导入失败：$e';
        });
      }
    }
  }

  Future<void> _pickApkgFile() async {
    setState(() => _error = null);
    try {
      // Android has no built-in MIME type for .apkg/.colpkg; FileType.custom hides
      // .apkg files in Android file managers. Always use FileType.any on Android.
      final picked = await FilePicker.pickFiles(
        type: _useAnyFileTypeOnAndroid ? FileType.any : FileType.custom,
        allowedExtensions:
            _useAnyFileTypeOnAndroid ? null : const ['apkg', 'colpkg', 'zip'],
      );
      if (picked.isEmpty) return;
      final f = picked.first;
      final lower = f.name.toLowerCase();
      if (!lower.endsWith('.apkg') &&
          !lower.endsWith('.colpkg') &&
          !lower.endsWith('.zip')) {
        setState(
          () => _error = '所选文件「${f.name}」不是 Anki 牌组包，请选择 .apkg 或 .colpkg 文件',
        );
        return;
      }
      final bytes = await f.readAsBytes();
      if (bytes.isEmpty) {
        setState(() => _error = '所选 .apkg 文件为空');
        return;
      }
      setState(() => _apkgFile = (f.name, bytes));
    } catch (e) {
      setState(() => _error = '选择 .apkg 失败：$e');
    }
  }

  Future<void> _commitApkgImport() async {
    final file = _apkgFile;
    if (file == null) {
      setState(() => _error = '请先选择一个 Anki .apkg 文件');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final res = await ref.read(cardsRepositoryProvider).importApkg(
            filename: file.$1,
            bytes: file.$2,
            parentDeck: _apkgParentDeckCtrl.text.trim(),
            extraTags: _apkgTagsCtrl.text.trim(),
          );
      await ref.read(cardsProvider.notifier).syncNow(silent: true);
      if (mounted) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'APKG 导入完成：新增 ${res.importedCards} 张闪卡、${res.mediaImported} 个媒体文件',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = '导入 .apkg 失败：$e';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isPreview = ref.watch(authProvider).isPreviewMode;
    final onCsvTab = _tabCtrl.index == 0;

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.86,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Clean sheet header
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 12, 4),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      '导入闪卡',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: _busy
                        ? null
                        : () async {
                            Navigator.of(context).pop();
                            await ref
                                .read(cardsProvider.notifier)
                                .seedDemoDecks();
                          },
                    icon: const Icon(Icons.auto_awesome_outlined, size: 17),
                    label: const Text('演示牌组'),
                  ),
                ],
              ),
            ),
            TabBar(
              controller: _tabCtrl,
              tabs: const [
                Tab(text: 'CSV / ZIP 导入'),
                Tab(text: 'Anki .apkg 导入'),
              ],
            ),
            if (isPreview)
              Container(
                width: double.infinity,
                margin: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                decoration: BoxDecoration(
                  color: scheme.secondaryContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '离线预览模式 · 登录后可持久保存导入的牌组',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: scheme.onSecondaryContainer,
                  ),
                ),
              ),
            if (_error != null)
              Container(
                width: double.infinity,
                margin: const EdgeInsets.fromLTRB(20, 10, 20, 0),
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                decoration: BoxDecoration(
                  color: scheme.errorContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  _error!,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: scheme.onErrorContainer,
                  ),
                ),
              ),
            Expanded(
              child: TabBarView(
                controller: _tabCtrl,
                children: [
                  _buildCsvTab(scheme),
                  _buildApkgTab(scheme),
                ],
              ),
            ),
            // Sticky balanced bottom action bar
            Container(
              decoration: BoxDecoration(
                color: scheme.surface,
                border: Border(
                  top: BorderSide(
                    color: scheme.outlineVariant.withValues(alpha: 0.5),
                  ),
                ),
              ),
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
              child: SafeArea(
                top: false,
                child: onCsvTab
                    ? Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: (_busy || isPreview || _csvFiles.isEmpty)
                                  ? null
                                  : _runCsvPreview,
                              icon: const Icon(Icons.preview_outlined, size: 18),
                              label: const Text('预览清洗'),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: FilledButton.icon(
                              onPressed: (_busy || isPreview || _csvFiles.isEmpty)
                                  ? null
                                  : _commitCsvImport,
                              icon: _busy
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(Icons.check_rounded, size: 18),
                              label: const Text('确认导入'),
                            ),
                          ),
                        ],
                      )
                    : SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed:
                              (_busy || isPreview || _apkgFile == null)
                                  ? null
                                  : _commitApkgImport,
                          icon: _busy
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.download_done_rounded),
                          label: const Text('导入 .apkg 牌组'),
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCsvTab(ColorScheme scheme) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
      children: [
        // Balanced dropzone-style file picker
        _FilePickerDropCard(
          icon: Icons.upload_file_rounded,
          title: _csvFiles.isEmpty
              ? '选择 CSV 或 ZIP 文件'
              : '已选 ${_csvFiles.length} 个文件',
          subtitle: _csvFiles.isEmpty
              ? '自动识别合并 CSV 文件头与 NotebookLM 原始公式'
              : _csvFiles.map((e) => e.$1).join('、'),
          hasFile: _csvFiles.isNotEmpty,
          onTap: _busy ? null : _pickCsvFiles,
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _csvParentDeckCtrl,
          decoration: const InputDecoration(
            labelText: '父牌组前缀（可选）',
            hintText: '如 期末复习::大学物理，留空则保留原牌组名',
            isDense: true,
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _csvTagsCtrl,
          decoration: const InputDecoration(
            labelText: '追加标签（可选）',
            hintText: '空格分隔，如 期末 必考',
            isDense: true,
          ),
        ),
        const SizedBox(height: 14),
        Text(
          '卡片模板',
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          child: SegmentedButton<String>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: 'auto', label: Text('自动')),
              ButtonSegment(value: 'basic', label: Text('基础')),
              ButtonSegment(value: 'basic_reversed', label: Text('正反')),
              ButtonSegment(value: 'cloze', label: Text('填空')),
            ],
            selected: {_notetype},
            onSelectionChanged: (s) => setState(() => _notetype = s.first),
          ),
        ),
        const SizedBox(height: 12),
        // Collapsible advanced cleaning options (keeps main screen clean & balanced!)
        Material(
          color: scheme.surfaceContainerLow,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(
              color: scheme.outlineVariant.withValues(alpha: 0.5),
            ),
          ),
          child: Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              tilePadding: const EdgeInsets.symmetric(horizontal: 14),
              childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
              title: const Text(
                '清洗与去重选项',
                style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
              ),
              subtitle: Text(
                '默认已开启 MathJax 转换与重复跳过',
                style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
              ),
              children: [
                SwitchListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: const Text('公式内 < > 转为 \\lt \\gt'),
                  value: _escapeLtGt,
                  onChanged: (v) => setState(() => _escapeLtGt = v),
                ),
                SwitchListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: const Text(r'兼容旧版 [latex] / [$] 标签'),
                  value: _convertLegacyTags,
                  onChanged: (v) => setState(() => _convertLegacyTags = v),
                ),
                SwitchListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Cloze 填空安全（拆开 }}）'),
                  value: _clozeSafeBraces,
                  onChanged: (v) => setState(() => _clozeSafeBraces = v),
                ),
                SwitchListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: const Text('单元格换行转 <br>'),
                  value: _newlineToBr,
                  onChanged: (v) => setState(() => _newlineToBr = v),
                ),
                SwitchListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: const Text('跳过 CSV 首行表头'),
                  value: _skipHeaderRow,
                  onChanged: (v) => setState(() => _skipHeaderRow = v),
                ),
                const SizedBox(height: 6),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '遇到重复卡片时',
                    style: TextStyle(
                      fontSize: 12,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<String>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(value: 'skip', label: Text('跳过保留进度')),
                      ButtonSegment(
                        value: 'update_metadata',
                        label: Text('更新牌组标签'),
                      ),
                    ],
                    selected: {_duplicateMode},
                    onSelectionChanged: (s) =>
                        setState(() => _duplicateMode = s.first),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (_preview != null) ...[
          const SizedBox(height: 14),
          _CsvPreviewCard(preview: _preview!),
        ],
      ],
    );
  }

  Widget _buildApkgTab(ColorScheme scheme) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
      children: [
        _FilePickerDropCard(
          icon: Icons.inventory_2_outlined,
          title: _apkgFile == null ? '选择 Anki .apkg 文件' : _apkgFile!.$1,
          subtitle: '兼容 classic anki2/21 与新版 Anki 23.10+ (zstd)',
          hasFile: _apkgFile != null,
          onTap: _busy ? null : _pickApkgFile,
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _apkgParentDeckCtrl,
          decoration: const InputDecoration(
            labelText: '父牌组前缀（可选）',
            hintText: '留空则保留 .apkg 内部原有牌组结构',
            isDense: true,
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _apkgTagsCtrl,
          decoration: const InputDecoration(
            labelText: '追加标签（可选）',
            hintText: '空格分隔，如 Anki导入',
            isDense: true,
          ),
        ),
      ],
    );
  }
}

class _FilePickerDropCard extends StatelessWidget {
  const _FilePickerDropCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.hasFile,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool hasFile;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: hasFile
          ? scheme.primaryContainer.withValues(alpha: 0.45)
          : scheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: hasFile
                  ? scheme.primary
                  : scheme.outlineVariant.withValues(alpha: 0.8),
              width: hasFile ? 1.5 : 1.0,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: scheme.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: scheme.primary),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14.5,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Icon(Icons.chevron_right_rounded, color: scheme.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}

class _CsvPreviewCard extends StatelessWidget {
  const _CsvPreviewCard({required this.preview});
  final CsvPreviewModel preview;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '清洗预览：${preview.totalCards} 张卡 · ${preview.totalFormulas} 处公式 · 重复 ${preview.duplicatesCount} 条',
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
          ),
          if (preview.detectedAnkiHeaders.isNotEmpty) ...[
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                for (final e in preview.detectedAnkiHeaders.entries)
                  Chip(
                    visualDensity: VisualDensity.compact,
                    label: Text(
                      '#${e.key}:${e.value}',
                      style: const TextStyle(fontSize: 11.5),
                    ),
                  ),
              ],
            ),
          ],
          if (preview.decks.isNotEmpty) ...[
            const SizedBox(height: 8),
            for (final d in preview.decks)
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Text(
                  '• ${d.name}（${d.cardCount} 条）',
                  style: const TextStyle(fontSize: 12.5),
                ),
              ),
          ],
          if (preview.warnings.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: scheme.errorContainer.withValues(alpha: 0.7),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '检测到 ${preview.warnings.length} 条格式提示：',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: scheme.onErrorContainer,
                    ),
                  ),
                  for (final w in preview.warnings.take(5))
                    Text(
                      '· $w',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: scheme.onErrorContainer,
                      ),
                    ),
                ],
              ),
            ),
          ],
          if (preview.sampleCards.isNotEmpty) ...[
            const SizedBox(height: 10),
            for (final s in preview.sampleCards.take(3))
              Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: scheme.surface,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: scheme.outlineVariant.withValues(alpha: 0.6),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '[${s.kind}] ${s.deck}',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: scheme.primary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      s.front,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12.5),
                    ),
                    if (s.back.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        '答：${s.back}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}
