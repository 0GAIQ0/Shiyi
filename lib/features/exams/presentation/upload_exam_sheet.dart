import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../auth/providers/auth_provider.dart';
import '../models/exam_models.dart';
import '../providers/exams_provider.dart';

Future<ExamPaperDetailModel?> showUploadExamSheet(BuildContext context) async {
  return showModalBottomSheet<ExamPaperDetailModel>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => const _UploadExamSheet(),
  );
}

class _UploadExamSheet extends ConsumerStatefulWidget {
  const _UploadExamSheet();

  @override
  ConsumerState<_UploadExamSheet> createState() => _UploadExamSheetState();
}

class _UploadExamSheetState extends ConsumerState<_UploadExamSheet> {
  final _titleCtrl = TextEditingController();
  final _subjectCtrl = TextEditingController(text: '高等数学');
  final _answerKeyCtrl = TextEditingController();
  final List<(String filename, Uint8List bytes)> _files = [];
  bool _uploading = false;
  String? _error;

  static const _subjectPresets = [
    '高等数学',
    '线性代数',
    '概率论',
    '大学物理',
    '数据结构',
    '电路与信号',
    '考研政治',
  ];

  @override
  void dispose() {
    _titleCtrl.dispose();
    _subjectCtrl.dispose();
    _answerKeyCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickFiles() async {
    setState(() => _error = null);
    try {
      final picked = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['pdf', 'jpg', 'jpeg', 'png', 'webp'],
      );
      if (picked.isEmpty) return;
      for (final f in picked) {
        final bytes = await f.readAsBytes();
        if (bytes.isNotEmpty) {
          _files.add((f.name, bytes));
        }
      }
      if (_titleCtrl.text.trim().isEmpty && _files.isNotEmpty) {
        _titleCtrl.text = _files.first.$1.replaceAll(RegExp(r'\.[^.]+$'), '');
      }
      setState(() {});
    } catch (e) {
      setState(() => _error = '选择文件失败：$e');
    }
  }

  Future<void> _takePhoto() async {
    setState(() => _error = null);
    try {
      final picker = ImagePicker();
      final shot = await picker.pickImage(
        source: ImageSource.camera,
        imageQuality: 92,
      );
      if (shot == null) return;
      final bytes = await shot.readAsBytes();
      if (bytes.isEmpty) return;
      _files.add(('camera_page_${_files.length + 1}.jpg', bytes));
      if (_titleCtrl.text.trim().isEmpty) {
        _titleCtrl.text = '拍照试卷 ${DateTime.now().month}月${DateTime.now().day}日';
      }
      setState(() {});
    } catch (e) {
      setState(() => _error = '调起相机失败：$e');
    }
  }

  Future<void> _submit() async {
    if (_files.isEmpty) {
      setState(() => _error = '请先选择扫描件 PDF 或拍摄试卷照片');
      return;
    }
    setState(() {
      _uploading = true;
      _error = null;
    });
    final created = await ref.read(examsProvider.notifier).uploadPaper(
          title: _titleCtrl.text.trim().isEmpty
              ? '未命名试卷'
              : _titleCtrl.text.trim(),
          subject: _subjectCtrl.text.trim().isEmpty
              ? '综合'
              : _subjectCtrl.text.trim(),
          answerKeyText: _answerKeyCtrl.text.trim(),
          files: _files,
        );
    if (!mounted) return;
    setState(() => _uploading = false);
    if (created != null) {
      Navigator.of(context).pop(created);
    } else {
      setState(
        () => _error = ref.read(examsProvider).errorMessage ?? '上传失败',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isPreview = ref.watch(authProvider).isPreviewMode;

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.88,
        ),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    '上传纸质试卷（PDF / 扫描拍照）',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                  ),
                ),
                TextButton.icon(
                  onPressed: _uploading
                      ? null
                      : () async {
                          Navigator.of(context).pop();
                          await ref.read(examsProvider.notifier).seedDemoExam();
                        },
                  icon: const Icon(Icons.auto_awesome_outlined, size: 17),
                  label: const Text('演示卷'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (isPreview) ...[
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                decoration: BoxDecoration(
                  color: scheme.secondaryContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '离线预览模式 · 登录后可上传试卷并保存记录',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: scheme.onSecondaryContainer,
                  ),
                ),
              ),
              const SizedBox(height: 10),
            ],
            if (_error != null) ...[
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: scheme.errorContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  _error!,
                  style:
                      TextStyle(color: scheme.onErrorContainer, fontSize: 12.5),
                ),
              ),
              const SizedBox(height: 10),
            ],
            Row(
              children: [
                Expanded(
                  child: FilledButton.tonalIcon(
                    onPressed: _uploading ? null : _pickFiles,
                    icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
                    label: const Text('选 PDF / 图片'),
                  ),
                ),
                if (!kIsWeb) ...[
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _uploading ? null : _takePhoto,
                      icon: const Icon(Icons.photo_camera_outlined, size: 18),
                      label: const Text('拍照添加'),
                    ),
                  ),
                ],
              ],
            ),
            if (_files.isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (int i = 0; i < _files.length; i++)
                    InputChip(
                      label: Text(_files[i].$1, overflow: TextOverflow.ellipsis),
                      onDeleted: _uploading
                          ? null
                          : () => setState(() => _files.removeAt(i)),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 12),
            TextField(
              controller: _titleCtrl,
              decoration: const InputDecoration(
                labelText: '试卷名称',
                hintText: '例如：2025 秋高等数学期末真题 A 卷',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _subjectCtrl,
              decoration: const InputDecoration(labelText: '所属课程 / 学科'),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                for (final sub in _subjectPresets)
                  ActionChip(
                    visualDensity: VisualDensity.compact,
                    label: Text(sub, style: const TextStyle(fontSize: 12)),
                    onPressed: () => setState(() => _subjectCtrl.text = sub),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _answerKeyCtrl,
              minLines: 2,
              maxLines: 5,
              decoration: const InputDecoration(
                labelText: '整卷参考答案 / 评分标准（可选，强烈推荐）',
                hintText: '可粘贴文字或公式参考答案，AI 判卷时将优先以此作为评分依据',
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: (_uploading || isPreview || _files.isEmpty)
                  ? null
                  : _submit,
              icon: _uploading
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.cloud_upload_outlined),
              label: const Text('上传并进入切题微调台'),
            ),
          ],
        ),
      ),
    );
  }
}
