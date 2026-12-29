import 'package:material_ui/material_ui.dart';

import '../models/card_models.dart';
import 'card_renderer_mobile.dart'
    if (dart.library.js_interop) 'card_renderer_web.dart';

String _colorToHex(Color c) {
  final r = (c.r * 255).round().toRadixString(16).padLeft(2, '0');
  final g = (c.g * 255).round().toRadixString(16).padLeft(2, '0');
  final b = (c.b * 255).round().toRadixString(16).padLeft(2, '0');
  return '#$r$g$b';
}

String _colorToRgba(Color c, double alpha) {
  final r = (c.r * 255).round();
  final g = (c.g * 255).round();
  final b = (c.b * 255).round();
  return 'rgba($r, $g, $b, ${alpha.toStringAsFixed(2)})';
}

Map<String, dynamic> buildCardRendererPayload({
  required BuildContext context,
  required StudyCardModel card,
  required bool showAnswer,
  required String serverBaseUrl,
  double fontSize = 18.0,
}) {
  final theme = Theme.of(context);
  final scheme = theme.colorScheme;
  final isDark = theme.brightness == Brightness.dark;
  return {
    'fields': card.fields,
    'templates': card.templates,
    'css': card.css,
    'templateOrd': card.templateOrd,
    'noteTypeKind': card.noteTypeKind,
    'showAnswer': showAnswer,
    'mediaUrls': card.mediaUrls,
    'serverBaseUrl': serverBaseUrl,
    'bg': _colorToHex(scheme.surface),
    'fg': _colorToHex(scheme.onSurface),
    'fgMuted': _colorToHex(scheme.onSurfaceVariant),
    'primary': _colorToHex(scheme.primary),
    'primarySoft': _colorToRgba(scheme.primary, isDark ? 0.24 : 0.14),
    'surfaceSubtle': _colorToHex(scheme.surfaceContainerLow),
    'border': _colorToHex(scheme.outlineVariant),
    'fontSize': fontSize,
    'isDark': isDark,
  };
}

class CardContentRenderer extends StatelessWidget {
  const CardContentRenderer({
    super.key,
    required this.card,
    required this.showAnswer,
    required this.serverBaseUrl,
    this.fontSize = 18.0,
    this.onTapCard,
  });

  final StudyCardModel card;
  final bool showAnswer;
  final String serverBaseUrl;
  final double fontSize;
  final VoidCallback? onTapCard;

  @override
  Widget build(BuildContext context) {
    return PlatformCardRenderer(
      card: card,
      showAnswer: showAnswer,
      serverBaseUrl: serverBaseUrl,
      fontSize: fontSize,
      onTapCard: onTapCard,
    );
  }
}
