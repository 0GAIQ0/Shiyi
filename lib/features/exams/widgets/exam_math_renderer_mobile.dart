import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

class PlatformExamMathRenderer extends StatefulWidget {
  const PlatformExamMathRenderer({
    super.key,
    required this.payload,
    required this.fallbackBuilder,
  });

  final Map<String, dynamic> payload;
  final WidgetBuilder fallbackBuilder;

  @override
  State<PlatformExamMathRenderer> createState() =>
      _PlatformExamMathRendererState();
}

class _PlatformExamMathRendererState extends State<PlatformExamMathRenderer> {
  WebViewController? _webCtrl;
  bool _pageReady = false;
  bool _webViewSupported = true;
  double _height = 120;
  String? _lastEncoded;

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
        'ShiyiMathBridge',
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
      ..loadFlutterAsset('assets/renderer/math_viewer.html');
    _webCtrl = ctrl;
  }

  void _handleMessage(String raw) {
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      final type = map['type'] as String?;
      if (type == 'ready') {
        _pageReady = true;
        _pushPayload(force: true);
      } else if (type == 'resize') {
        final h = (map['height'] as num?)?.toDouble();
        if (h != null && h > 16 && mounted && (h - _height).abs() >= 2) {
          setState(() => _height = h.clamp(28.0, 12000.0));
        }
      }
    } catch (_) {}
  }

  void _pushPayload({bool force = false}) {
    if (!mounted || !_pageReady || _webCtrl == null) return;
    final encoded = jsonEncode(widget.payload);
    if (!force && encoded == _lastEncoded) return;
    _lastEncoded = encoded;
    _webCtrl!.runJavaScript('window.renderShiyiMath(${jsonEncode(encoded)});');
  }

  @override
  void didUpdateWidget(covariant PlatformExamMathRenderer oldWidget) {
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
      return widget.fallbackBuilder(context);
    }
    return SizedBox(
      width: double.infinity,
      height: _height,
      child: WebViewWidget(controller: _webCtrl!),
    );
  }
}
