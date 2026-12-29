import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../models/note_models.dart';
import 'note_content_renderer.dart';

class PlatformNoteRenderer extends StatefulWidget {
  const PlatformNoteRenderer({
    super.key,
    required this.note,
    required this.serverBaseUrl,
    required this.fontSize,
    required this.lineHeight,
    required this.onWikiLinkTap,
    required this.onImageTap,
    this.onPdfTap,
    this.controller,
    this.initialScrollSlug,
  });

  final NoteDetailModel note;
  final String serverBaseUrl;
  final double fontSize;
  final double lineHeight;
  final ValueChanged<String> onWikiLinkTap;
  final ValueChanged<String> onImageTap;
  final NotePdfTapCallback? onPdfTap;
  final NoteRendererController? controller;
  final String? initialScrollSlug;

  @override
  State<PlatformNoteRenderer> createState() => _PlatformNoteRendererState();
}

class _PlatformNoteRendererState extends State<PlatformNoteRenderer> {
  WebViewController? _webCtrl;
  bool _pageReady = false;
  bool _webViewSupported = true;
  String? _lastRenderedKey;

  @override
  void initState() {
    super.initState();
    _initWebView();
  }

  void _initWebView() {
    // In headless widget tests (no platform WebView implementation), fall back cleanly.
    if (WebViewPlatform.instance == null) {
      _webViewSupported = false;
      return;
    }

    final ctrl = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.transparent)
      ..addJavaScriptChannel(
        'ShiyiBridge',
        onMessageReceived: (JavaScriptMessage message) {
          _handleBridgeMessage(message.message);
        },
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (_) {
            _pageReady = true;
            _pushRenderPayload(force: true);
          },
          onNavigationRequest: (req) {
            if (req.url.startsWith('file://') ||
                req.url.startsWith('about:') ||
                req.url.startsWith('https://appassets.androidplatform.net')) {
              return NavigationDecision.navigate;
            }
            return NavigationDecision.prevent;
          },
        ),
      )
      ..loadFlutterAsset('assets/renderer/note_viewer.html');

    _webCtrl = ctrl;
    widget.controller?.attachScroll((slug) {
      if (!_pageReady || _webCtrl == null) return;
      _webCtrl!.runJavaScript('window.scrollToHeading(${jsonEncode(slug)});');
    });
  }

  void _handleBridgeMessage(String raw) {
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      final type = map['type'] as String?;
      if (type == 'ready') {
        _pageReady = true;
        _pushRenderPayload(force: true);
      } else if (type == 'wikilink' && map['target'] is String) {
        widget.onWikiLinkTap(map['target'] as String);
      } else if (type == 'image' && map['src'] is String) {
        widget.onImageTap(map['src'] as String);
      } else if (type == 'pdf' && map['url'] is String) {
        final url = map['url'] as String;
        final filename = (map['filename'] as String?) ?? 'document.pdf';
        final page = (map['page'] as num?)?.toInt() ?? 1;
        widget.onPdfTap?.call(url, filename, page);
      }
    } catch (_) {}
  }

  void _pushRenderPayload({bool force = false}) {
    if (!mounted || !_pageReady || _webCtrl == null) return;
    final payload = buildRendererPayload(
      context: context,
      note: widget.note,
      serverBaseUrl: widget.serverBaseUrl,
      fontSize: widget.fontSize,
      lineHeight: widget.lineHeight,
      scrollToSlug: widget.initialScrollSlug,
    );
    final encoded = jsonEncode(payload);
    if (!force && encoded == _lastRenderedKey) return;
    _lastRenderedKey = encoded;
    _webCtrl!.runJavaScript('window.renderShiyiNote(${jsonEncode(encoded)});');
  }

  @override
  void didUpdateWidget(covariant PlatformNoteRenderer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller?.detach();
      widget.controller?.attachScroll((slug) {
        if (!_pageReady || _webCtrl == null) return;
        _webCtrl!.runJavaScript('window.scrollToHeading(${jsonEncode(slug)});');
      });
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _pushRenderPayload());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    WidgetsBinding.instance.addPostFrameCallback((_) => _pushRenderPayload());
  }

  @override
  void dispose() {
    widget.controller?.detach();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_webViewSupported || _webCtrl == null) {
      // Clean fallback in headless unit tests
      return SingleChildScrollView(
        padding: const EdgeInsets.all(8),
        child: SelectableText(
          widget.note.contentMd,
          style: TextStyle(
            fontSize: widget.fontSize,
            height: widget.lineHeight,
          ),
        ),
      );
    }
    return WebViewWidget(controller: _webCtrl!);
  }
}
