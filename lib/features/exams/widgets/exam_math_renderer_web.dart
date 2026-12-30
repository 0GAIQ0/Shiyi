import 'dart:convert';
import 'dart:js_interop';
import 'dart:ui_web' as ui_web;

import 'package:material_ui/material_ui.dart';
import 'package:web/web.dart' as web;

int _mathIframeCounter = 0;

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
  late final String _viewType;
  late final web.HTMLIFrameElement _iframe;
  late final JSFunction _listener;
  bool _ready = false;
  double _height = 120;
  String? _lastEncoded;

  @override
  void initState() {
    super.initState();
    _mathIframeCounter++;
    _viewType = 'shiyi-math-iframe-$_mathIframeCounter';
    _iframe = web.HTMLIFrameElement()
      ..src = 'assets/assets/renderer/math_viewer.html?id=$_viewType'
      ..style.border = 'none'
      ..style.width = '100%'
      ..style.height = '100%'
      ..style.backgroundColor = 'transparent';

    ui_web.platformViewRegistry.registerViewFactory(
      _viewType,
      (int viewId) => _iframe,
    );

    _listener = ((web.Event ev) {
      final msgEv = ev as web.MessageEvent;
      final data = msgEv.data?.dartify();
      if (data is! String) return;
      try {
        final map = jsonDecode(data) as Map<String, dynamic>;
        // Strictly filter messages by unique iframe viewId so multiple renderers never collide
        if (map['id'] != _viewType) return;
        final type = map['type'] as String?;
        if (type == 'ready') {
          _ready = true;
          _postRender(force: true);
        } else if (type == 'resize') {
          final h = (map['height'] as num?)?.toDouble();
          if (h != null && h > 16 && mounted && (h - _height).abs() >= 2) {
            setState(() => _height = h.clamp(28.0, 12000.0));
          }
        }
      } catch (_) {}
    }).toJS;
    web.window.addEventListener('message', _listener);
  }

  void _postRender({bool force = false}) {
    if (!mounted || !_ready) return;
    final fullPayload = <String, dynamic>{...widget.payload, 'id': _viewType};
    final encoded = jsonEncode(fullPayload);
    if (!force && encoded == _lastEncoded) return;
    _lastEncoded = encoded;
    _iframe.contentWindow?.postMessage(
      jsonEncode({'action': 'render', 'payload': fullPayload}).toJS,
      '*'.toJS,
    );
  }

  @override
  void didUpdateWidget(covariant PlatformExamMathRenderer oldWidget) {
    super.didUpdateWidget(oldWidget);
    WidgetsBinding.instance.addPostFrameCallback((_) => _postRender());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    WidgetsBinding.instance.addPostFrameCallback((_) => _postRender());
  }

  @override
  void dispose() {
    web.window.removeEventListener('message', _listener);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: _height,
      child: HtmlElementView(viewType: _viewType),
    );
  }
}
