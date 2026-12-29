import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../models/card_models.dart';
import 'card_content_renderer.dart';

class PlatformCardRenderer extends StatefulWidget {
  const PlatformCardRenderer({
    super.key,
    required this.card,
    required this.showAnswer,
    required this.serverBaseUrl,
    required this.fontSize,
    this.onTapCard,
  });

  final StudyCardModel card;
  final bool showAnswer;
  final String serverBaseUrl;
  final double fontSize;
  final VoidCallback? onTapCard;

  @override
  State<PlatformCardRenderer> createState() => _PlatformCardRendererState();
}

class _PlatformCardRendererState extends State<PlatformCardRenderer> {
  WebViewController? _webCtrl;
  bool _pageReady = false;
  bool _webViewSupported = true;
  String? _lastKey;

  @override
  void initState() {
    super.initState();
    _initWebView();
  }

  void _initWebView() {
    if (WebViewPlatform.instance == null) {
      _webViewSupported = false;
      return;
    }

    final ctrl = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.transparent)
      ..addJavaScriptChannel(
        'ShiyiCardBridge',
        onMessageReceived: (JavaScriptMessage msg) {
          _handleMessage(msg.message);
        },
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (_) {
            _pageReady = true;
            _pushPayload(force: true);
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
      ..loadFlutterAsset('assets/renderer/card_viewer.html');
    _webCtrl = ctrl;
  }

  void _handleMessage(String raw) {
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      final type = map['type'] as String?;
      if (type == 'ready') {
        _pageReady = true;
        _pushPayload(force: true);
      } else if (type == 'tap') {
        widget.onTapCard?.call();
      }
    } catch (_) {}
  }

  void _pushPayload({bool force = false}) {
    if (!mounted || !_pageReady || _webCtrl == null) return;
    final payload = buildCardRendererPayload(
      context: context,
      card: widget.card,
      showAnswer: widget.showAnswer,
      serverBaseUrl: widget.serverBaseUrl,
      fontSize: widget.fontSize,
    );
    final encoded = jsonEncode(payload);
    if (!force && encoded == _lastKey) return;
    _lastKey = encoded;
    _webCtrl!.runJavaScript('window.renderShiyiCard(${jsonEncode(encoded)});');
  }

  @override
  void didUpdateWidget(covariant PlatformCardRenderer oldWidget) {
    super.didUpdateWidget(oldWidget);
    WidgetsBinding.instance.addPostFrameCallback((_) => _pushPayload());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    WidgetsBinding.instance.addPostFrameCallback((_) => _pushPayload());
  }

  @override
  Widget build(BuildContext context) {
    if (!_webViewSupported || _webCtrl == null) {
      // Clean fallback for headless widget tests
      final front = widget.card.primaryPreviewText;
      final back = widget.card.secondaryPreviewText;
      return GestureDetector(
        onTap: widget.onTapCard,
        behavior: HitTestBehavior.opaque,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.showAnswer ? '问题与解析' : '问题',
                style: Theme.of(context).textTheme.labelMedium,
              ),
              const SizedBox(height: 12),
              SelectableText(
                front,
                style: TextStyle(fontSize: widget.fontSize, height: 1.6),
              ),
              if (widget.showAnswer && back.isNotEmpty) ...[
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Divider(),
                ),
                SelectableText(
                  back,
                  style: TextStyle(fontSize: widget.fontSize, height: 1.6),
                ),
              ],
            ],
          ),
        ),
      );
    }
    return WebViewWidget(controller: _webCtrl!);
  }
}
