import 'package:material_ui/material_ui.dart';

import '../models/note_models.dart';
import 'note_renderer_mobile.dart'
    if (dart.library.js_interop) 'note_renderer_web.dart' as impl;

/// Imperative handle so TOC clicks in Flutter scroll smoothly to the exact
/// heading slug inside the local KaTeX/Obsidian HTML renderer.
class NoteRendererController {
  void Function(String slug)? _scrollHandler;

  void attachScroll(void Function(String slug) handler) {
    _scrollHandler = handler;
  }

  void detach() {
    _scrollHandler = null;
  }

  void scrollToHeading(String slug) {
    _scrollHandler?.call(slug);
  }
}

typedef NotePdfTapCallback = void Function(
  String url,
  String filename,
  int page,
);

class NoteContentRenderer extends StatelessWidget {
  const NoteContentRenderer({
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
  Widget build(BuildContext context) {
    return impl.PlatformNoteRenderer(
      note: note,
      serverBaseUrl: serverBaseUrl,
      fontSize: fontSize,
      lineHeight: lineHeight,
      onWikiLinkTap: onWikiLinkTap,
      onImageTap: onImageTap,
      onPdfTap: onPdfTap,
      controller: controller,
      initialScrollSlug: initialScrollSlug,
    );
  }
}

Map<String, dynamic> buildRendererPayload({
  required BuildContext context,
  required NoteDetailModel note,
  required String serverBaseUrl,
  required double fontSize,
  required double lineHeight,
  String? scrollToSlug,
}) {
  final scheme = Theme.of(context).colorScheme;
  final isDark = Theme.of(context).brightness == Brightness.dark;

  String cssHex(Color c) {
    final r = (c.r * 255).round().clamp(0, 255);
    final g = (c.g * 255).round().clamp(0, 255);
    final b = (c.b * 255).round().clamp(0, 255);
    return '#${r.toRadixString(16).padLeft(2, '0')}'
        '${g.toRadixString(16).padLeft(2, '0')}'
        '${b.toRadixString(16).padLeft(2, '0')}';
  }

  String cssRgba(Color c, double a) {
    final r = (c.r * 255).round().clamp(0, 255);
    final g = (c.g * 255).round().clamp(0, 255);
    final b = (c.b * 255).round().clamp(0, 255);
    return 'rgba($r, $g, $b, ${a.toStringAsFixed(2)})';
  }

  return {
    'contentMd': note.contentMd,
    'assetUrls': note.assetUrls,
    'resolvedLinks': note.resolvedLinks,
    'serverBaseUrl': serverBaseUrl,
    'fontSize': fontSize,
    'lineHeight': lineHeight,
    'scrollToSlug': scrollToSlug,
    'isDark': isDark,
    'bg': cssHex(scheme.surfaceContainerLow),
    'fg': cssHex(scheme.onSurface),
    'fgMuted': cssHex(scheme.onSurfaceVariant),
    'primary': cssHex(scheme.primary),
    'primarySoft': cssRgba(scheme.primary, isDark ? 0.22 : 0.12),
    'surfaceSubtle': cssHex(scheme.surfaceContainerHighest),
    'border': cssHex(scheme.outlineVariant),
  };
}
