import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/notes_provider.dart';

enum _AddSourceTab { livesync, upload, demo }

class AddNoteSourceDialog extends ConsumerStatefulWidget {
  const AddNoteSourceDialog({super.key});

  @override
  ConsumerState<AddNoteSourceDialog> createState() =>
      _AddNoteSourceDialogState();
}

class _AddNoteSourceDialogState extends ConsumerState<AddNoteSourceDialog> {
  _AddSourceTab _tab = _AddSourceTab.livesync;
  bool _submitting = false;
  bool _e2eeEnabled = false;
  bool _obfuscatePaths = false;
  String? _error;

  // LiveSync fields
  final _lsNameCtrl = TextEditingController(text: '个人 Obsidian 笔记库');
  final _lsUrlCtrl = TextEditingController(text: 'http://127.0.0.1:5984');
  final _lsDbCtrl = TextEditingController(text: 'obsidian');
  final _lsUserCtrl = TextEditingController();
  final _lsPassCtrl = TextEditingController();
  final _lsE2eeCtrl = TextEditingController();

  // Upload fields
  final _upNameCtrl = TextEditingController(text: '上传课程笔记');
  List<(String, Uint8List)> _pickedFiles = const [];

  @override
  void dispose() {
    _lsNameCtrl.dispose();
    _lsUrlCtrl.dispose();
    _lsDbCtrl.dispose();
    _lsUserCtrl.dispose();
    _lsPassCtrl.dispose();
    _lsE2eeCtrl.dispose();
    _upNameCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickFiles() async {
    final useAnyOnAndroid =
        !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
    final files = await FilePicker.pickFiles(
      type: useAnyOnAndroid ? FileType.any : FileType.custom,
      allowedExtensions: useAnyOnAndroid
          ? null
          : const ['zip', 'md', 'markdown', 'pdf', 'png', 'jpg', 'jpeg', 'webp'],
    );
    if (files.isEmpty) return;
    final list = <(String, Uint8List)>[];
    for (final f in files) {
      final bytes = await f.readAsBytes();
      if (bytes.isNotEmpty) {
        list.add((f.name, bytes));
      }
    }
    if (!mounted || list.isEmpty) return;
    setState(() {
      _pickedFiles = list;
      _error = null;
    });
  }

  Future<void> _submit() async {
    setState(() {
      _submitting = true;
      _error = null;
    });
    final notifier = ref.read(notesProvider.notifier);
    try {
      if (_tab == _AddSourceTab.demo) {
        await notifier.seedDemoNotebook();
        if (mounted) Navigator.of(context).pop(true);
        return;
      }

      if (_tab == _AddSourceTab.upload) {
        if (_pickedFiles.isEmpty) {
          setState(() {
            _error = '请先选择 .zip 笔记压缩包或 .md 文件';
            _submitting = false;
          });
          return;
        }
        final res = await notifier.uploadFiles(
          name: _upNameCtrl.text.trim().isEmpty
              ? '上传笔记'
              : _upNameCtrl.text.trim(),
          files: _pickedFiles,
        );
        if (res != null && mounted) {
          Navigator.of(context).pop(true);
        } else if (mounted) {
          setState(() => _error = ref.read(notesProvider).errorMessage);
        }
        return;
      }

      // LiveSync CouchDB
      if (_lsUrlCtrl.text.trim().isEmpty || _lsDbCtrl.text.trim().isEmpty) {
        setState(() {
          _error = '请填写 CouchDB 地址与数据库名称';
          _submitting = false;
        });
        return;
      }
      final created = await notifier.createLiveSyncSource(
        name: _lsNameCtrl.text.trim().isEmpty
            ? 'Obsidian LiveSync'
            : _lsNameCtrl.text.trim(),
        couchdbUrl: _lsUrlCtrl.text.trim(),
        database: _lsDbCtrl.text.trim(),
        username: _lsUserCtrl.text.trim(),
        password: _lsPassCtrl.text,
        e2eeEnabled: _e2eeEnabled,
        e2eePassphrase: _lsE2eeCtrl.text,
        obfuscatePaths: _obfuscatePaths,
      );
      if (created != null && mounted) {
        Navigator.of(context).pop(true);
      } else if (mounted) {
        setState(() => _error = ref.read(notesProvider).errorMessage);
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AlertDialog(
      title: const Text('添加只读笔记源'),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SegmentedButton<_AddSourceTab>(
                segments: const [
                  ButtonSegment(
                    value: _AddSourceTab.livesync,
                    label: Text('LiveSync'),
                  ),
                  ButtonSegment(
                    value: _AddSourceTab.upload,
                    label: Text('上传笔记包'),
                  ),
                  ButtonSegment(
                    value: _AddSourceTab.demo,
                    label: Text('演示笔记'),
                  ),
                ],
                selected: {_tab},
                onSelectionChanged: (s) => setState(() {
                  _tab = s.first;
                  _error = null;
                }),
              ),
              const SizedBox(height: 16),
              if (_tab == _AddSourceTab.livesync) ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '严格只读隔离：拾遗仅向 CouchDB 发送 HTTP GET 拉取变更，绝不回写你的 Obsidian 仓库。建议填写同机内网地址与 CouchDB 只读账号。',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: scheme.onPrimaryContainer,
                      height: 1.45,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _lsNameCtrl,
                  decoration: const InputDecoration(labelText: '笔记本显示名称'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _lsUrlCtrl,
                  decoration: const InputDecoration(
                    labelText: 'CouchDB 地址（同机可填内网/127.0.0.1）',
                    hintText: 'http://127.0.0.1:5984',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _lsDbCtrl,
                  decoration: const InputDecoration(labelText: '数据库名'),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _lsUserCtrl,
                        decoration: const InputDecoration(labelText: '只读用户名'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _lsPassCtrl,
                        obscureText: true,
                        decoration: const InputDecoration(labelText: '密码'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('已开启 LiveSync 端到端加密（E2EE）'),
                  subtitle: const Text('开启后需配合部署 livesync-reader 容器解密同步'),
                  value: _e2eeEnabled,
                  onChanged: (v) => setState(() => _e2eeEnabled = v),
                ),
                if (_e2eeEnabled) ...[
                  TextField(
                    controller: _lsE2eeCtrl,
                    obscureText: true,
                    decoration: const InputDecoration(labelText: 'E2EE 加密口令'),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('开启了路径混淆（Obfuscate paths）'),
                    value: _obfuscatePaths,
                    onChanged: (v) => setState(() => _obfuscatePaths = v),
                  ),
                ],
              ] else if (_tab == _AddSourceTab.upload) ...[
                TextField(
                  controller: _upNameCtrl,
                  decoration: const InputDecoration(labelText: '笔记本名称'),
                ),
                const SizedBox(height: 12),
                FilledButton.tonalIcon(
                  onPressed: _pickFiles,
                  icon: const Icon(Icons.folder_zip_outlined),
                  label: Text(
                    _pickedFiles.isEmpty
                        ? '选择 .zip 笔记压缩包或 .md 文件'
                        : '已选择 ${_pickedFiles.length} 个文件（点击重选）',
                  ),
                ),
                if (_pickedFiles.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    _pickedFiles.map((e) => e.$1).take(5).join('、'),
                    style: TextStyle(
                      fontSize: 12.5,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ] else ...[
                Text(
                  '一键导入 3 篇理工科 Obsidian 演示笔记（高等数学定积分、大学物理热力学、概率论速查），包含行内/块级 KaTeX 公式、分段函数、Callout 提示框、表格、代码高亮与相互跳转的 [[双向链接]]。',
                  style: TextStyle(
                    fontSize: 13.5,
                    color: scheme.onSurfaceVariant,
                    height: 1.55,
                  ),
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(
                  _error!,
                  style: TextStyle(color: scheme.error, fontSize: 13),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _submitting ? null : () => Navigator.of(context).pop(false),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: _submitting ? null : _submit,
          child: _submitting
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(
                  switch (_tab) {
                    _AddSourceTab.livesync => '保存并接入',
                    _AddSourceTab.upload => '上传并建索引',
                    _AddSourceTab.demo => '一键导入演示笔记',
                  },
                ),
        ),
      ],
    );
  }
}
