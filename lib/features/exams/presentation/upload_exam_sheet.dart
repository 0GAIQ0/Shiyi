import 'package:dio/dio.dart';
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
    isDismissible: false,
    enableDrag: false,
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
  final List<(String filename, Uint8List bytes)> _answerKeyFiles = [];
  bool _uploading = false;
  int _sentBytes = 0;
  int _totalBytes = 0;
  CancelToken? _cancelToken;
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

  static const _allowedSuffixes = [
    '.pdf',
    '.jpg',
    '.jpeg',
    '.png',
    '.webp',
    '.bmp',
    '.gif',
  ];

  bool get _isAndroidNative =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  void dispose() {
    _cancelToken?.cancel();
    _titleCtrl.dispose();
    _subjectCtrl.dispose();
    _answerKeyCtrl.dispose();
    super.dispose();
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  bool _isSupportedFile(String name, Uint8List bytes) {
    final lower = name.toLowerCase();
    if (_allowedSuffixes.any(lower.endsWith)) return true;
    // Sniff magic bytes for PDF / JPEG / PNG / WebP in case Android SAF omits extension
    if (bytes.length >= 5 &&
        bytes[0] == 0x25 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x44 &&
        bytes[3] == 0x46 &&
        bytes[4] == 0x2D) {
      return true; // %PDF-
    }
    if (bytes.length >= 3 &&
        bytes[0] == 0xFF &&
        bytes[1] == 0xD8 &&
        bytes[2] == 0xFF) {
      return true; // JPEG
    }
    if (bytes.length >= 4 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47) {
      return true; // PNG
    }
    if (bytes.length >= 12 &&
        bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x45 &&
        bytes[10] == 0x42 &&
        bytes[11] == 0x50) {
      return true; // RIFF....WEBP
    }
    return false;
  }

  Future<void> _pickGalleryImages() async {
    setState(() => _error = null);
    try {
      final picker = ImagePicker();
      final shots = await picker.pickMultiImage(imageQuality: 92);
      if (shots.isEmpty) return;
      for (final img in shots) {
        final bytes = await img.readAsBytes();
        if (bytes.isNotEmpty) {
          final fname = img.name.isNotEmpty
              ? img.name
              : 'gallery_page_${_files.length + 1}.jpg';
          _files.add((fname, bytes));
        }
      }
      if (_titleCtrl.text.trim().isEmpty && _files.isNotEmpty) {
        _titleCtrl.text =
            '相册试卷 ${DateTime.now().month}月${DateTime.now().day}日';
      }
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) setState(() => _error = '打开相册选图失败：$e');
    }
  }

  Future<void> _pickFiles() async {
    setState(() => _error = null);
    try {
      // Android SAF with FileType.custom hides/grays out PDFs and images on many OEMs
      // (e.g. HyperOS / Android 14-17). Use FileType.any on Android and validate locally.
      final picked = await FilePicker.pickFiles(
        type: _isAndroidNative ? FileType.any : FileType.custom,
        allowedExtensions: _isAndroidNative
            ? null
            : const ['pdf', 'jpg', 'jpeg', 'png', 'webp'],
      );
      if (picked.isEmpty) return;
      final rejected = <String>[];
      int added = 0;
      for (final f in picked) {
        final bytes = await f.readAsBytes();
        if (bytes.isEmpty) continue;
        if (!_isSupportedFile(f.name, bytes)) {
          rejected.add(f.name);
          continue;
        }
        _files.add((f.name, bytes));
        added++;
      }
      if (_titleCtrl.text.trim().isEmpty && _files.isNotEmpty) {
        _titleCtrl.text = _files.first.$1.replaceAll(RegExp(r'\.[^.]+$'), '');
      }
      if (mounted) {
        setState(() {
          if (added == 0 && rejected.isNotEmpty) {
            _error =
                '不支持的文件格式（${rejected.join('、')}），请选择 PDF 或 JPG/PNG/WebP 图片';
          } else if (rejected.isNotEmpty) {
            _error = '已跳过不支持的文件：${rejected.join('、')}';
          }
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = '选择文件失败：$e');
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
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) setState(() => _error = '调起相机失败：$e');
    }
  }

  Future<void> _takeAnswerKeyPhoto() async {
    setState(() => _error = null);
    try {
      final shot = await ImagePicker().pickImage(
        source: ImageSource.camera,
        imageQuality: 92,
      );
      if (shot == null) return;
      final bytes = await shot.readAsBytes();
      if (bytes.isEmpty) return;
      _answerKeyFiles.add(('answer_cam_${_answerKeyFiles.length + 1}.jpg', bytes));
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) setState(() => _error = '调起相机拍参考答案失败：$e');
    }
  }

  Future<void> _pickAnswerKeyGallery() async {
    setState(() => _error = null);
    try {
      final shots = await ImagePicker().pickMultiImage(imageQuality: 92);
      if (shots.isEmpty) return;
      for (final img in shots) {
        final bytes = await img.readAsBytes();
        if (bytes.isNotEmpty) {
          _answerKeyFiles.add((
            img.name.isNotEmpty
                ? img.name
                : 'answer_img_${_answerKeyFiles.length + 1}.jpg',
            bytes,
          ));
        }
      }
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) setState(() => _error = '打开相册选答案图失败：$e');
    }
  }

  Future<void> _pickAnswerKeyFiles() async {
    setState(() => _error = null);
    try {
      final picked = await FilePicker.pickFiles(
        type: _isAndroidNative ? FileType.any : FileType.custom,
        allowedExtensions: _isAndroidNative
            ? null
            : const ['pdf', 'jpg', 'jpeg', 'png', 'webp'],
      );
      if (picked.isEmpty) return;
      for (final f in picked) {
        final bytes = await f.readAsBytes();
        if (bytes.isNotEmpty && _isSupportedFile(f.name, bytes)) {
          _answerKeyFiles.add((f.name, bytes));
        }
      }
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) setState(() => _error = '选择参考答案文件失败：$e');
    }
  }

  Future<void> _submit() async {
    if (_files.isEmpty) {
      setState(() => _error = '请先从相册选图、选择 PDF 文件或拍摄试卷照片');
      return;
    }
    final total = _files.fold<int>(0, (sum, f) => sum + f.$2.length);
    final cancelToken = CancelToken();
    setState(() {
      _uploading = true;
      _sentBytes = 0;
      _totalBytes = total;
      _cancelToken = cancelToken;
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
          answerKeyFiles: List.from(_answerKeyFiles),
          cancelToken: cancelToken,
          onSendProgress: (sent, tot) {
            if (!mounted) return;
            setState(() {
              _sentBytes = sent;
              _totalBytes = tot > 0 ? tot : total;
            });
          },
        );
    if (!mounted) return;
    setState(() {
      _uploading = false;
      _cancelToken = null;
    });
    if (created != null) {
      Navigator.of(context).pop(created);
    } else {
      setState(
        () => _error = ref.read(examsProvider).errorMessage ?? '上传失败，请稍后重试',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isPreview = ref.watch(authProvider).isPreviewMode;
    final totalSize = _files.fold<int>(0, (sum, f) => sum + f.$2.length);
    final uploadRatio =
        _totalBytes > 0 ? (_sentBytes / _totalBytes).clamp(0.0, 1.0) : 0.0;
    final isProcessingOnServer = _uploading && uploadRatio >= 0.99;

    return PopScope(
      canPop: !_uploading,
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.90,
          ),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      '上传纸质试卷（PDF / 相册 / 拍照）',
                      style:
                          TextStyle(fontSize: 17.5, fontWeight: FontWeight.w700),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: _uploading
                        ? null
                        : () async {
                            Navigator.of(context).pop();
                            await ref
                                .read(examsProvider.notifier)
                                .seedDemoExam();
                          },
                    icon: const Icon(Icons.auto_awesome_outlined, size: 17),
                    label: const Text('演示卷'),
                  ),
                  IconButton(
                    tooltip: '关闭',
                    onPressed:
                        _uploading ? null : () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded, size: 20),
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
                    style: TextStyle(
                      color: scheme.onErrorContainer,
                      fontSize: 12.5,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
              ],
              if (!kIsWeb) ...[
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.tonalIcon(
                        onPressed: _uploading ? null : _pickGalleryImages,
                        icon: const Icon(Icons.photo_library_outlined, size: 18),
                        label: const Text('相册选图'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _uploading ? null : _takePhoto,
                        icon: const Icon(Icons.photo_camera_outlined, size: 18),
                        label: const Text('拍照添加'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _uploading ? null : _pickFiles,
                  icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
                  label: const Text('从文件管理器选 PDF / 图片'),
                ),
              ] else
                FilledButton.tonalIcon(
                  onPressed: _uploading ? null : _pickFiles,
                  icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
                  label: const Text('选择试卷 PDF / 图片（支持多选）'),
                ),
              if (_files.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  '已选 ${_files.length} 个文件 · 共 ${_formatBytes(totalSize)}',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: scheme.primary,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (int i = 0; i < _files.length; i++)
                      InputChip(
                        label: Text(
                          '${_files[i].$1} (${_formatBytes(_files[i].$2.length)})',
                          overflow: TextOverflow.ellipsis,
                        ),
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
                enabled: !_uploading,
                decoration: const InputDecoration(
                  labelText: '试卷名称',
                  hintText: '例如：2025 秋高等数学期末真题 A 卷',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _subjectCtrl,
                enabled: !_uploading,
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
                      onPressed: _uploading
                          ? null
                          : () => setState(() => _subjectCtrl.text = sub),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _answerKeyCtrl,
                enabled: !_uploading,
                minLines: 2,
                maxLines: 5,
                decoration: const InputDecoration(
                  labelText: '整卷参考答案 / 评分标准（可选，支持文字或下方拍照/传图）',
                  hintText: '若试卷/复习题集 PDF 本身已附带参考答案页，切题时会自动识别归档并跳过纯知识点页',
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  if (!kIsWeb) ...[
                    OutlinedButton.icon(
                      onPressed: _uploading ? null : _takeAnswerKeyPhoto,
                      icon: const Icon(Icons.photo_camera_outlined, size: 16),
                      label: const Text('拍参考答案'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _uploading ? null : _pickAnswerKeyGallery,
                      icon: const Icon(Icons.photo_library_outlined, size: 16),
                      label: const Text('相册选答案图'),
                    ),
                  ],
                  OutlinedButton.icon(
                    onPressed: _uploading ? null : _pickAnswerKeyFiles,
                    icon: const Icon(Icons.upload_file_outlined, size: 16),
                    label: Text(kIsWeb ? '上传答案图片 / PDF' : '选答案 PDF'),
                  ),
                ],
              ),
              if (_answerKeyFiles.isNotEmpty) ...[
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (int i = 0; i < _answerKeyFiles.length; i++)
                      InputChip(
                        avatar: const Icon(Icons.fact_check_outlined, size: 15),
                        label: Text(
                          '${_answerKeyFiles[i].$1} (${_formatBytes(_answerKeyFiles[i].$2.length)})',
                          overflow: TextOverflow.ellipsis,
                        ),
                        onDeleted: _uploading
                            ? null
                            : () => setState(() => _answerKeyFiles.removeAt(i)),
                      ),
                  ],
                ),
              ],
              if (_uploading) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer.withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              isProcessingOnServer
                                  ? '文件已送达，云端正在逐页渲染与去阴影增强（多页 PDF 约需 5~20 秒）…'
                                  : '正在上传文件 ${(uploadRatio * 100).round()}%（${_formatBytes(_sentBytes)} / ${_formatBytes(_totalBytes)}）…',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: scheme.onSurface,
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: () => _cancelToken?.cancel('user'),
                            child: const Text('取消'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: LinearProgressIndicator(
                          value: isProcessingOnServer ? null : uploadRatio,
                          minHeight: 6,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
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
                label: Text(
                  _uploading
                      ? (isProcessingOnServer ? '云端解析去阴影中…' : '正在上传…')
                      : '上传并进入切题微调台',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
