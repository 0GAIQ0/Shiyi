import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Opens a fullscreen, high-clarity zoomable lightbox for cropped exam questions,
/// reference answer scans, or handwritten answer photos.
/// Supports pinch-to-zoom, mouse wheel zoom, double-tap 1.0x <-> 2.5x toggle,
/// +/-/1:1 toolbar controls, ESC to close, and multi-image paging.
Future<void> showExamImageLightbox(
  BuildContext context, {
  required List<String> imageUrls,
  int initialIndex = 0,
  String title = '原题放大查看',
}) async {
  if (imageUrls.isEmpty) return;
  final safeIndex = initialIndex.clamp(0, imageUrls.length - 1);
  await showDialog<void>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.90),
    useRootNavigator: true,
    builder: (ctx) => _ExamImageLightboxDialog(
      imageUrls: imageUrls,
      initialIndex: safeIndex,
      title: title,
    ),
  );
}

class _ExamImageLightboxDialog extends StatefulWidget {
  const _ExamImageLightboxDialog({
    required this.imageUrls,
    required this.initialIndex,
    required this.title,
  });

  final List<String> imageUrls;
  final int initialIndex;
  final String title;

  @override
  State<_ExamImageLightboxDialog> createState() =>
      _ExamImageLightboxDialogState();
}

class _ExamImageLightboxDialogState extends State<_ExamImageLightboxDialog> {
  late int _index = widget.initialIndex;
  final TransformationController _transformCtrl = TransformationController();
  double _scale = 1.0;

  @override
  void initState() {
    super.initState();
    _transformCtrl.addListener(_onTransformChanged);
  }

  @override
  void dispose() {
    _transformCtrl.removeListener(_onTransformChanged);
    _transformCtrl.dispose();
    super.dispose();
  }

  void _onTransformChanged() {
    final s = _transformCtrl.value.getMaxScaleOnAxis();
    if ((s - _scale).abs() > 0.02) {
      setState(() => _scale = s);
    }
  }

  void _setScale(double targetScale) {
    final clamped = targetScale.clamp(0.6, 8.0);
    final size = MediaQuery.sizeOf(context);
    final cx = size.width / 2;
    final cy = size.height / 2;
    final matrix = Matrix4.identity()
      ..translateByDouble(cx, cy, 0, 1)
      ..scaleByDouble(clamped, clamped, 1, 1)
      ..translateByDouble(-cx, -cy, 0, 1);
    _transformCtrl.value = matrix;
    setState(() => _scale = clamped);
  }

  void _resetZoom() {
    _transformCtrl.value = Matrix4.identity();
    setState(() => _scale = 1.0);
  }

  void _toggleDoubleTapZoom(TapDownDetails details) {
    if (_scale > 1.35) {
      _resetZoom();
      return;
    }
    const target = 2.4;
    final p = details.localPosition;
    final matrix = Matrix4.identity()
      ..translateByDouble(-p.dx * (target - 1), -p.dy * (target - 1), 0, 1)
      ..scaleByDouble(target, target, 1, 1);
    _transformCtrl.value = matrix;
    setState(() => _scale = target);
  }

  void _switchImage(int next) {
    final clamped = next.clamp(0, widget.imageUrls.length - 1);
    if (clamped == _index) return;
    _resetZoom();
    setState(() => _index = clamped);
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.imageUrls.length;
    final currentUrl = widget.imageUrls[_index];
    final pct = (_scale * 100).round();

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            Navigator.of(context).pop(),
        const SingleActivator(LogicalKeyboardKey.equal): () =>
            _setScale(_scale * 1.3),
        const SingleActivator(LogicalKeyboardKey.add): () =>
            _setScale(_scale * 1.3),
        const SingleActivator(LogicalKeyboardKey.minus): () =>
            _setScale(_scale / 1.3),
        const SingleActivator(LogicalKeyboardKey.digit0): _resetZoom,
        if (total > 1)
          const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
              _switchImage(_index - 1),
        if (total > 1)
          const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
              _switchImage(_index + 1),
      },
      child: Focus(
        autofocus: true,
        child: Dialog.fullscreen(
          backgroundColor: Colors.transparent,
          child: SafeArea(
            child: Stack(
              children: [
                // Tap dim background when at 1x to close
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onTap: () {
                      if (_scale <= 1.05) Navigator.of(context).pop();
                    },
                    child: const SizedBox.expand(),
                  ),
                ),

                // Main interactive zoomable canvas
                Positioned.fill(
                  child: GestureDetector(
                    onDoubleTapDown: _toggleDoubleTapZoom,
                    onDoubleTap: () {},
                    child: InteractiveViewer(
                      transformationController: _transformCtrl,
                      minScale: 0.6,
                      maxScale: 8.0,
                      boundaryMargin: const EdgeInsets.all(140),
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 64,
                          ),
                          child: Container(
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(10),
                              boxShadow: const [
                                BoxShadow(
                                  blurRadius: 24,
                                  color: Colors.black54,
                                ),
                              ],
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: Image.network(
                              currentUrl,
                              fit: BoxFit.contain,
                              loadingBuilder: (ctx, child, progress) {
                                if (progress == null) return child;
                                return const SizedBox(
                                  width: 240,
                                  height: 180,
                                  child: Center(
                                    child: CircularProgressIndicator(),
                                  ),
                                );
                              },
                              errorBuilder: (_, _, _) => const Padding(
                                padding: EdgeInsets.all(32),
                                child: Text('图片加载失败，请稍后重试'),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),

                // Top header bar (Title + Close)
                Positioned(
                  top: 10,
                  left: 16,
                  right: 16,
                  child: Row(
                    children: [
                      Flexible(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.68),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            total > 1
                                ? '${widget.title}（${_index + 1} / $total）'
                                : widget.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                      const Spacer(),
                      IconButton.filled(
                        style: IconButton.styleFrom(
                          backgroundColor: Colors.black.withValues(alpha: 0.68),
                          foregroundColor: Colors.white,
                        ),
                        tooltip: '关闭（ESC）',
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                ),

                // Bottom floating zoom & paging bar
                Positioned(
                  bottom: 16,
                  left: 16,
                  right: 16,
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.72),
                        borderRadius: BorderRadius.circular(28),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.16),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (total > 1) ...[
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              color: Colors.white,
                              onPressed: _index > 0
                                  ? () => _switchImage(_index - 1)
                                  : null,
                              icon: const Icon(Icons.chevron_left_rounded),
                            ),
                            Text(
                              '${_index + 1}/$total',
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              color: Colors.white,
                              onPressed: _index < total - 1
                                  ? () => _switchImage(_index + 1)
                                  : null,
                              icon: const Icon(Icons.chevron_right_rounded),
                            ),
                            Container(
                              width: 1,
                              height: 18,
                              margin:
                                  const EdgeInsets.symmetric(horizontal: 4),
                              color: Colors.white24,
                            ),
                          ],
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            color: Colors.white,
                            tooltip: '缩小',
                            onPressed: () => _setScale(_scale / 1.3),
                            icon: const Icon(Icons.zoom_out_rounded, size: 20),
                          ),
                          InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: _resetZoom,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              child: Text(
                                '$pct%',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            color: Colors.white,
                            tooltip: '放大',
                            onPressed: () => _setScale(_scale * 1.3),
                            icon: const Icon(Icons.zoom_in_rounded, size: 20),
                          ),
                          TextButton(
                            style: TextButton.styleFrom(
                              foregroundColor: Colors.white70,
                              visualDensity: VisualDensity.compact,
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 8),
                            ),
                            onPressed: _resetZoom,
                            child: const Text(
                              '重置',
                              style: TextStyle(fontSize: 12),
                            ),
                          ),
                        ],
                      ),
                    ),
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
