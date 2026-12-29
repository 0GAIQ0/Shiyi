import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/layout/window_size_class.dart';
import '../core/theme/theme_controller.dart';
import '../core/theme/theme_models.dart';
import '../core/widgets/liquid_glass_nav_bar.dart';
import '../features/auth/providers/auth_provider.dart';
import '../features/settings/providers/app_update_provider.dart';

/// Root adaptive application shell:
/// - Renders optional custom wallpaper + blur + brightness-aware scrim behind all pages
/// - Dynamically adapts navigation across Android phone portrait, Android tablet portrait/split,
///   Android tablet landscape, and desktop web.
class ShiyiAppShell extends ConsumerWidget {
  const ShiyiAppShell({
    super.key,
    required this.navigationShell,
  });

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final layout = AdaptiveLayoutInfo.of(context);
    final themeState = ref.watch(themeControllerProvider);
    final config = themeState.config;
    final auth = ref.watch(authProvider);
    final hasUpdate =
        ref.watch(appUpdateProvider.select((s) => s.hasUpdate));
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final bool useBottomBar = layout.isCompact ||
        (layout.isMedium &&
            config.tabletMediumNav == TabletMediumNavMode.bottomBar);
    final bool isLiquidGlass =
        config.navBarStyle == ShiyiNavBarStyle.liquidGlass;
    final bool extendRail = layout.isLarge;

    final currentTitle =
        kShiyiNavDestinations[navigationShell.currentIndex].label;

    final bodyContent = Column(
      children: [
        // Top minimal Google-style header bar
        SafeArea(
          bottom: false,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              layout.horizontalPadding,
              10,
              layout.horizontalPadding - 4,
              6,
            ),
            child: Row(
              children: [
                if (useBottomBar) ...[
                  Icon(
                    Icons.auto_stories_rounded,
                    color: scheme.primary,
                    size: 24,
                  ),
                  const SizedBox(width: 8),
                ],
                Text(
                  currentTitle,
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        letterSpacing: -0.3,
                      ),
                ),
                const SizedBox(width: 10),
                if (auth.isPreviewMode)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: scheme.tertiaryContainer,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      '本地预览',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: scheme.onTertiaryContainer,
                      ),
                    ),
                  ),
                const Spacer(),
                IconButton(
                  tooltip: '外观与主题',
                  onPressed: () => context.push('/settings/appearance'),
                  icon: const Icon(Icons.palette_outlined),
                ),
                const SizedBox(width: 2),
                InkWell(
                  onTap: () => context.push('/settings'),
                  borderRadius: BorderRadius.circular(20),
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      CircleAvatar(
                        radius: 18,
                        backgroundColor: scheme.primaryContainer,
                        foregroundColor: scheme.onPrimaryContainer,
                        child: Text(
                          (auth.user?.displayName.isNotEmpty == true
                                  ? auth.user!.displayName.characters.first
                                  : '拾')
                              .toUpperCase(),
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (hasUpdate)
                        Positioned(
                          right: -1,
                          top: -1,
                          child: Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              color: scheme.error,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: scheme.surface,
                                width: 1.5,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        Expanded(child: navigationShell),
      ],
    );

    final Widget scaffold = useBottomBar
        ? Scaffold(
            backgroundColor: Colors.transparent,
            extendBody: isLiquidGlass,
            body: bodyContent,
            bottomNavigationBar: isLiquidGlass
                ? LiquidGlassBottomNavBar(
                    selectedIndex: navigationShell.currentIndex,
                    reduceMotion: config.reduceMotion,
                    onSelected: (i) => navigationShell.goBranch(i),
                  )
                : NavigationBar(
                    selectedIndex: navigationShell.currentIndex,
                    onDestinationSelected: (i) => navigationShell.goBranch(i),
                    destinations: [
                      for (final d in kShiyiNavDestinations)
                        NavigationDestination(
                          icon: Icon(d.icon),
                          selectedIcon: Icon(d.selectedIcon),
                          label: d.label,
                        ),
                    ],
                  ),
          )
        : Scaffold(
            backgroundColor: Colors.transparent,
            body: Row(
              children: [
                ShiyiAdaptiveRail(
                  selectedIndex: navigationShell.currentIndex,
                  extended: extendRail,
                  useLiquidGlass: isLiquidGlass,
                  onSelected: (i) => navigationShell.goBranch(i),
                  onOpenSettings: () => context.push('/settings'),
                ),
                Expanded(child: bodyContent),
              ],
            ),
          );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
        statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarIconBrightness:
            isDark ? Brightness.light : Brightness.dark,
      ),
      child: ShiyiWallpaperBackdrop(
        isDark: isDark,
        child: scaffold,
      ),
    );
  }
}

/// Global background layer rendering either clean Material 3 surface or
/// custom wallpaper + Gaussian blur + brightness-appropriate scrim overlay.
class ShiyiWallpaperBackdrop extends ConsumerWidget {
  const ShiyiWallpaperBackdrop({
    super.key,
    required this.isDark,
    required this.child,
  });

  final bool isDark;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeState = ref.watch(themeControllerProvider);
    final config = themeState.config;
    final scheme = Theme.of(context).colorScheme;
    final bytes = themeState.wallpaperBytes;

    if (!config.wallpaperEnabled || bytes == null) {
      return ColoredBox(color: scheme.surface, child: child);
    }

    final scrimColor = (isDark ? Colors.black : Colors.white)
        .withValues(alpha: config.wallpaperScrimOpacity);

    return Stack(
      fit: StackFit.expand,
      children: [
        Image.memory(bytes, fit: BoxFit.cover, gaplessPlayback: true),
        if (config.wallpaperBlur > 0.1)
          BackdropFilter(
            filter: ImageFilter.blur(
              sigmaX: config.wallpaperBlur,
              sigmaY: config.wallpaperBlur,
            ),
            child: const SizedBox.expand(),
          ),
        ColoredBox(color: scrimColor),
        child,
      ],
    );
  }
}
