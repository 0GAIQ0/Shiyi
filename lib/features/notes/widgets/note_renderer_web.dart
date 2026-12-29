import 'dart:convert';
import 'dart:js_interop';
import 'dart:ui_web' as ui_web;

import 'package:material_ui/material_ui.dart';
import 'package:web/web.dart' as web;

import '../models/note_models.dart';
import 'note_content_renderer.dart';

int _iframeCounter = 0;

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
  late final String _viewType;
  late final web.HTMLIFrameElement _iframe;
  late final JSFunction _messageListener;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _iframeCounter++;
    _viewType = 'shiyi-note-iframe-$_iframeCounter';
    _iframe = web.HTMLIFrameElement()
      ..src = 'assets/assets/renderer/note_viewer.html'
      ..style.border = 'none'
      ..style.width = '100%'
      ..style.height = '100%';

    ui_web.platformViewRegistry.registerViewFactory(
      _viewType,
      (int viewId) => _iframe,
    );

    _messageListener = ((web.Event ev) {
      final msgEv = ev as web.MessageEvent;
      final data = msgEv.data?.dartify();
      if (data is! String) return;
      try {
        final map = jsonDecode(data) as Map<String, dynamic>;
        final type = map['type'] as String?;
        if (type == 'ready') {
          _ready = true;
          _postRender();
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
    }).toJS;

    web.window.addEventListener('message', _messageListener);
    widget.controller?.attachScroll((slug) {
      if (!_ready) return;
      _iframe.contentWindow?.postMessage(
        jsonEncode({'action': 'scroll', 'slug': slug}).toJS,
        '*'.toJS,
      );
    });
  }

  void _postRender() {
    if (!mounted || !_ready) return;
    final payload = buildRendererPayload(
      context: context,
      note: widget.note,
      serverBaseUrl: widget.serverBaseUrl,
      fontSize: widget.fontSize,
      lineHeight: widget.lineHeight,
      scrollToSlug: widget.initialScrollSlug,
    );
    _iframe.contentWindow?.postMessage(
      jsonEncode({'action': 'render', 'payload': payload}).toJS,
      '*'.toJS,
    );
  }

  @override
  void didUpdateWidget(covariant PlatformNoteRenderer oldWidget) {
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
    widget.controller?.detach();
    web.window.removeEventListener('message', _messageListener);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return HtmlElementView(viewType: _viewType);
  }
}
