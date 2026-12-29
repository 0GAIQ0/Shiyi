import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../theme/theme_controller.dart';

/// Restrained Google Material 3 card container that automatically respects:
/// - custom wallpaper transparency (`cardOpacity`)
/// - `pureReadingSurface` protection for notes/flashcards readability.
class ShiyiSurfaceCard extends ConsumerWidget {
  const ShiyiSurfaceCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.borderRadius = 20,
    this.isReadingSurface = false,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double borderRadius;
  final bool isReadingSurface;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeState = ref.watch(themeControllerProvider);
    final config = themeState.config;
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final bool hasWallpaper =
        config.wallpaperEnabled && themeState.wallpaperBytes != null;
    final double alpha = (!hasWallpaper ||
            (isReadingSurface && config.pureReadingSurface))
        ? 1.0
        : config.cardOpacity;

    final Color bg = scheme.surfaceContainerLow.withValues(alpha: alpha);
    final Color border = scheme.outlineVariant.withValues(
      alpha: isDark ? 0.35 : 0.65,
    );

    final content = Padding(padding: padding, child: child);

    return Material(
      color: bg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(borderRadius),
        side: BorderSide(color: border, width: 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: onTap != null
          ? InkWell(onTap: onTap, child: content)
          : content,
    );
  }
}
