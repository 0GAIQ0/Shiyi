import 'dart:convert';
import 'dart:js_interop';
import 'dart:ui_web' as ui_web;

import 'package:material_ui/material_ui.dart';
import 'package:web/web.dart' as web;

import '../models/card_models.dart';
import 'card_content_renderer.dart';

int _cardIframeCounter = 0;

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
  late final String _viewType;
  late final web.HTMLIFrameElement _iframe;
  late final JSFunction _listener;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _cardIframeCounter++;
    _viewType = 'shiyi-card-iframe-$_cardIframeCounter';
    _iframe = web.HTMLIFrameElement()
      ..src = 'assets/assets/renderer/card_viewer.html'
      ..style.border = 'none'
      ..style.width = '100%'
      ..style.height = '100%';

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
        final type = map['type'] as String?;
        if (type == 'ready') {
          _ready = true;
          _postRender();
        } else if (type == 'tap') {
          widget.onTapCard?.call();
        }
      } catch (_) {}
    }).toJS;
    web.window.addEventListener('message', _listener);
  }

  void _postRender() {
    if (!mounted || !_ready) return;
    final payload = buildCardRendererPayload(
      context: context,
      card: widget.card,
      showAnswer: widget.showAnswer,
      serverBaseUrl: widget.serverBaseUrl,
      fontSize: widget.fontSize,
    );
    _iframe.contentWindow?.postMessage(
      jsonEncode({'action': 'render', 'payload': payload}).toJS,
      '*'.toJS,
    );
  }

  @override
  void didUpdateWidget(covariant PlatformCardRenderer oldWidget) {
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
    return HtmlElementView(viewType: _viewType);
  }
}
