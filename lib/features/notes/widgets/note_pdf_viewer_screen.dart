import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';

/// Cross-platform in-app PDF reader powered by Shiyi's server-side PyMuPDF
/// on-demand WebP page renderer (`/api/v1/media/{sha}/pdf-info` & `/pdf-page/{n}`).
///
/// Works identically on Android Phone, Android Tablet, and PC Web with tiny
/// bandwidth usage (only viewed pages are fetched as cached WebP images).
class NotePdfViewerScreen extends StatefulWidget {
  const NotePdfViewerScreen({
    super.key,
    required this.pdfUrl,
    required this.filename,
    this.initialPage = 1,
  });

  final String pdfUrl;
  final String filename;
  final int initialPage;

  @override
  State<NotePdfViewerScreen> createState() => _NotePdfViewerScreenState();
}

class _NotePdfViewerScreenState extends State<NotePdfViewerScreen> {
  final Dio _dio = Dio(
    BaseOptions(
      connectTimeout: kIsWeb ? null : const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 30),
    ),
  );

  late final PageController _pageCtrl;
  int _currentPage = 1;
  int _pageCount = 0;
  int _sizeBytes = 0;
  bool _loading = true;
  bool _hdMode = false;
  bool _continuousScroll = false;
  String? _error;

  int get _dpi => _hdMode ? 220 : 145;

  @override
  void initState() {
    super.initState();
    _currentPage = widget.initialPage < 1 ? 1 : widget.initialPage;
    _pageCtrl = PageController(initialPage: _currentPage - 1);
    _loadPdfInfo();
  }

  @override
  void dispose() {
    _pageCtrl.dispose();
    _dio.close();
    super.dispose();
  }

  String _buildEndpointUrl(String suffix, {Map<String, String>? extraQuery}) {
    final uri = Uri.parse(widget.pdfUrl);
    final cleanPath = uri.path.replaceAll(RegExp(r'/+$'), '');
    final query = <String, String>{
      ...uri.queryParameters,
      ...?extraQuery,
    };
    return uri.replace(path: '$cleanPath$suffix', queryParameters: query).toString();
  }

  String _pageImageUrl(int pageNum) =>
      _buildEndpointUrl('/pdf-page/$pageNum', extraQuery: {'dpi': '$_dpi'});

  Future<void> _loadPdfInfo() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final resp = await _dio.get<Map<String, dynamic>>(
        _buildEndpointUrl('/pdf-info'),
      );
      final data = resp.data ?? const <String, dynamic>{};
      final total = (data['page_count'] as num?)?.toInt() ?? 0;
      final size = (data['size_bytes'] as num?)?.toInt() ?? 0;
      if (!mounted) return;
      if (total <= 0) {
        setState(() {
          _loading = false;
          _error = 'PDF 文件为空或无法读取页数';
        });
        return;
      }
      final clampedPage = _currentPage.clamp(1, total);
      setState(() {
        _pageCount = total;
        _sizeBytes = size;
        _currentPage = clampedPage;
        _loading = false;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (_pageCtrl.hasClients && _pageCtrl.page?.round() != clampedPage - 1) {
          _pageCtrl.jumpToPage(clampedPage - 1);
        }
        _precacheNeighbors(clampedPage);
      });
    } on DioException catch (e) {
      if (!mounted) return;
      final detail = e.response?.data is Map
          ? (e.response!.data as Map)['detail']?.toString()
          : null;
      setState(() {
        _loading = false;
        _error = detail ?? '无法加载 PDF（HTTP ${e.response?.statusCode ?? '-'}）';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '加载 PDF 失败：$e';
      });
    }
  }

  void _precacheNeighbors(int page) {
    if (!mounted || _pageCount <= 0) return;
    for (final next in [page + 1, page - 1]) {
      if (next >= 1 && next <= _pageCount) {
        precacheImage(NetworkImage(_pageImageUrl(next)), context).catchError((_) {});
      }
    }
  }

  void _goToPage(int target) {
    if (_pageCount <= 0) return;
    final clamped = target.clamp(1, _pageCount);
    setState(() => _currentPage = clamped);
    if (!_continuousScroll && _pageCtrl.hasClients) {
      _pageCtrl.jumpToPage(clamped - 1);
    }
    _precacheNeighbors(clamped);
  }

  Future<void> _showJumpDialog() async {
    if (_pageCount <= 1) return;
    final ctrl = TextEditingController(text: '$_currentPage');
    final result = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('跳转到指定页'),
        content: TextField(
          controller: ctrl,
          keyboardType: TextInputType.number,
          autofocus: true,
          decoration: InputDecoration(
            labelText: '页码（1 - $_pageCount）',
          ),
          onSubmitted: (v) {
            final parsed = int.tryParse(v.trim());
            Navigator.of(ctx).pop(parsed);
          },
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(int.tryParse(ctrl.text.trim())),
            child: const Text('跳转'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (result != null) {
      _goToPage(result);
    }
  }

  String _formatSize(int bytes) {
    if (bytes <= 0) return '';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
    return '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';
  }

  Widget _buildPageImage(int pageNum, {required bool interactive}) {
    final scheme = Theme.of(context).colorScheme;
    final img = Image.network(
      _pageImageUrl(pageNum),
      fit: BoxFit.contain,
      loadingBuilder: (context, child, progress) {
        if (progress == null) return child;
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircularProgressIndicator(),
              const SizedBox(height: 10),
              Text(
                '正在渲染第 $pageNum 页…',
                style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13),
              ),
            ],
          ),
        );
      },
      errorBuilder: (context, error, stack) => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.broken_image_outlined, size: 42, color: scheme.error),
            const SizedBox(height: 8),
            Text('第 $pageNum 页加载失败', style: TextStyle(color: scheme.error)),
            const SizedBox(height: 8),
            FilledButton.tonal(
              onPressed: () => setState(() {}),
              child: const Text('重试'),
            ),
          ],
        ),
      ),
    );

    if (!interactive) {
      return img;
    }
    return InteractiveViewer(
      minScale: 1.0,
      maxScale: 4.5,
      child: Center(child: img),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final sizeLabel = _formatSize(_sizeBytes);

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.filename,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            if (_pageCount > 0)
              Text(
                '第 $_currentPage / $_pageCount 页'
                '${sizeLabel.isNotEmpty ? ' · $sizeLabel' : ''}'
                ' · ${_hdMode ? '高清' : '标准'}',
                style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant),
              ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: _hdMode ? '切回省流标准画质' : '切换高清画质（220 DPI）',
            onPressed: () {
              setState(() => _hdMode = !_hdMode);
              _precacheNeighbors(_currentPage);
            },
            icon: Icon(
              _hdMode ? Icons.hd_rounded : Icons.hd_outlined,
              color: _hdMode ? scheme.primary : null,
            ),
          ),
          IconButton(
            tooltip: _continuousScroll ? '切换为左右翻页（支持双指缩放）' : '切换为连续竖屏滚动',
            onPressed: () {
              setState(() => _continuousScroll = !_continuousScroll);
              if (!_continuousScroll) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (_pageCtrl.hasClients) {
                    _pageCtrl.jumpToPage(_currentPage - 1);
                  }
                });
              }
            },
            icon: Icon(
              _continuousScroll
                  ? Icons.view_carousel_outlined
                  : Icons.view_day_outlined,
            ),
          ),
          if (_pageCount > 1)
            IconButton(
              tooltip: '跳转页码',
              onPressed: _showJumpDialog,
              icon: const Icon(Icons.find_in_page_outlined),
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.picture_as_pdf_outlined,
                          size: 48,
                          color: scheme.error,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          _error!,
                          textAlign: TextAlign.center,
                          style: TextStyle(color: scheme.error),
                        ),
                        const SizedBox(height: 16),
                        FilledButton.icon(
                          onPressed: _loadPdfInfo,
                          icon: const Icon(Icons.refresh_rounded),
                          label: const Text('重新加载'),
                        ),
                      ],
                    ),
                  ),
                )
              : _continuousScroll
                  ? ListView.separated(
                      padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
                      itemCount: _pageCount,
                      separatorBuilder: (_, _) => const SizedBox(height: 12),
                      itemBuilder: (context, index) {
                        final pageNum = index + 1;
                        return Card(
                          clipBehavior: Clip.antiAlias,
                          child: Column(
                            children: [
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 6,
                                ),
                                color: scheme.surfaceContainerHighest,
                                child: Text(
                                  '第 $pageNum / $_pageCount 页',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                              ConstrainedBox(
                                constraints: const BoxConstraints(minHeight: 280),
                                child: _buildPageImage(pageNum, interactive: true),
                              ),
                            ],
                          ),
                        );
                      },
                    )
                  : Column(
                      children: [
                        Expanded(
                          child: Container(
                            color: scheme.surfaceContainerLowest,
                            child: PageView.builder(
                              controller: _pageCtrl,
                              itemCount: _pageCount,
                              onPageChanged: (idx) {
                                final p = idx + 1;
                                setState(() => _currentPage = p);
                                _precacheNeighbors(p);
                              },
                              itemBuilder: (context, index) => Padding(
                                padding: const EdgeInsets.all(8),
                                child: _buildPageImage(
                                  index + 1,
                                  interactive: true,
                                ),
                              ),
                            ),
                          ),
                        ),
                        if (_pageCount > 1)
                          SafeArea(
                            top: false,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: scheme.surfaceContainerLow,
                                border: Border(
                                  top: BorderSide(color: scheme.outlineVariant),
                                ),
                              ),
                              child: Row(
                                children: [
                                  IconButton(
                                    tooltip: '上一页',
                                    onPressed: _currentPage > 1
                                        ? () => _goToPage(_currentPage - 1)
                                        : null,
                                    icon: const Icon(Icons.chevron_left_rounded),
                                  ),
                                  Expanded(
                                    child: Slider(
                                      value: _currentPage.toDouble(),
                                      min: 1,
                                      max: _pageCount.toDouble(),
                                      divisions: _pageCount > 1 ? _pageCount - 1 : 1,
                                      label: '第 $_currentPage 页',
                                      onChanged: (v) => _goToPage(v.round()),
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: '下一页',
                                    onPressed: _currentPage < _pageCount
                                        ? () => _goToPage(_currentPage + 1)
                                        : null,
                                    icon: const Icon(Icons.chevron_right_rounded),
                                  ),
                                  TextButton(
                                    onPressed: _showJumpDialog,
                                    child: Text('$_currentPage/$_pageCount'),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
    );
  }
}
