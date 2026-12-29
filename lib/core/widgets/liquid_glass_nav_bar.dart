import 'dart:ui';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

class ShiyiNavDestination {
  const ShiyiNavDestination({
    required this.label,
    required this.icon,
    required this.selectedIcon,
  });

  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

const List<ShiyiNavDestination> kShiyiNavDestinations = [
  ShiyiNavDestination(
    label: '今日',
    icon: Icons.today_outlined,
    selectedIcon: Icons.today_rounded,
  ),
  ShiyiNavDestination(
    label: '闪卡',
    icon: Icons.style_outlined,
    selectedIcon: Icons.style_rounded,
  ),
  ShiyiNavDestination(
    label: '刷题',
    icon: Icons.document_scanner_outlined,
    selectedIcon: Icons.document_scanner_rounded,
  ),
  ShiyiNavDestination(
    label: '笔记',
    icon: Icons.menu_book_outlined,
    selectedIcon: Icons.menu_book_rounded,
  ),
];

/// Floating translucent Liquid Glass pill bottom navigation bar.
/// Uses real-time BackdropFilter blur, specular glass border gradient,
/// subtle Material 3 tint, and smooth sliding glass pill indicator.
class LiquidGlassBottomNavBar extends StatelessWidget {
  const LiquidGlassBottomNavBar({
    super.key,
    required this.selectedIndex,
    required this.onSelected,
    required this.reduceMotion,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final bool reduceMotion;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final duration = reduceMotion
        ? Duration.zero
        : const Duration(milliseconds: 220);

    final Color glassTop = isDark
        ? scheme.surfaceContainerHigh.withValues(alpha: 0.62)
        : scheme.surface.withValues(alpha: 0.68);
    final Color glassBottom = isDark
        ? scheme.surfaceContainer.withValues(alpha: 0.48)
        : scheme.surfaceContainerLowest.withValues(alpha: 0.56);

    final Color specularBorder = isDark
        ? Colors.white.withValues(alpha: 0.20)
        : Colors.white.withValues(alpha: 0.78);
    final Color subtleOutline = scheme.outlineVariant.withValues(
      alpha: isDark ? 0.30 : 0.40,
    );

    final Color activePillColor = isDark
        ? scheme.primaryContainer.withValues(alpha: 0.55)
        : scheme.primaryContainer.withValues(alpha: 0.72);

    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(16, 0, 16, 14),
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(32),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.34 : 0.10),
                  blurRadius: 24,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(32),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
                child: Container(
                  height: 66,
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(32),
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [glassTop, glassBottom],
                    ),
                    border: Border.all(
                      color: Color.lerp(subtleOutline, specularBorder, 0.6)!,
                      width: 1.1,
                    ),
                  ),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final count = kShiyiNavDestinations.length;
                      final itemWidth = constraints.maxWidth / count;

                      return Stack(
                        children: [
                          // Sliding frosted glass pill indicator
                          AnimatedPositioned(
                            duration: duration,
                            curve: Curves.easeOutCubic,
                            left: selectedIndex * itemWidth,
                            top: 0,
                            bottom: 0,
                            width: itemWidth,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(26),
                                color: activePillColor,
                                border: Border.all(
                                  color: specularBorder.withValues(
                                    alpha: isDark ? 0.25 : 0.65,
                                  ),
                                  width: 0.9,
                                ),
                              ),
                            ),
                          ),
                          // Tap targets
                          Row(
                            children: [
                              for (int i = 0; i < count; i++)
                                Expanded(
                                  child: _GlassNavItem(
                                    destination: kShiyiNavDestinations[i],
                                    selected: i == selectedIndex,
                                    onTap: () {
                                      HapticFeedback.selectionClick();
                                      onSelected(i);
                                    },
                                  ),
                                ),
                            ],
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _GlassNavItem extends StatelessWidget {
  const _GlassNavItem({
    required this.destination,
    required this.selected,
    required this.onTap,
  });

  final ShiyiNavDestination destination;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final fg = selected ? scheme.onPrimaryContainer : scheme.onSurfaceVariant;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(26),
      splashColor: Colors.transparent,
      highlightColor: Colors.transparent,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            selected ? destination.selectedIcon : destination.icon,
            size: 22,
            color: fg,
          ),
          const SizedBox(height: 2),
          Text(
            destination.label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              color: fg,
              height: 1.1,
            ),
          ),
        ],
      ),
    );
  }
}

/// Matching Liquid Glass or Standard Material 3 NavigationRail for Android Tablets & Web.
class ShiyiAdaptiveRail extends StatelessWidget {
  const ShiyiAdaptiveRail({
    super.key,
    required this.selectedIndex,
    required this.onSelected,
    required this.extended,
    required this.useLiquidGlass,
    required this.onOpenSettings,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final bool extended;
  final bool useLiquidGlass;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final rail = NavigationRail(
      extended: extended,
      selectedIndex: selectedIndex,
      onDestinationSelected: (idx) {
        HapticFeedback.selectionClick();
        onSelected(idx);
      },
      backgroundColor: Colors.transparent,
      labelType: extended
          ? NavigationRailLabelType.none
          : NavigationRailLabelType.all,
      leading: Padding(
        padding: const EdgeInsets.only(top: 12, bottom: 20),
        child: extended
            ? Row(
                children: [
                  const SizedBox(width: 12),
                  Icon(Icons.auto_stories_rounded, color: scheme.primary),
                  const SizedBox(width: 10),
                  Text(
                    '拾遗',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                ],
              )
            : Icon(Icons.auto_stories_rounded, color: scheme.primary, size: 28),
      ),
      trailing: Expanded(
        child: Align(
          alignment: Alignment.bottomCenter,
          child: Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: IconButton(
              tooltip: '设置与外观',
              onPressed: onOpenSettings,
              icon: const Icon(Icons.tune_rounded),
            ),
          ),
        ),
      ),
      destinations: [
        for (final dest in kShiyiNavDestinations)
          NavigationRailDestination(
            icon: Icon(dest.icon),
            selectedIcon: Icon(dest.selectedIcon),
            label: Text(dest.label),
          ),
      ],
    );

    if (!useLiquidGlass) {
      return Container(
        decoration: BoxDecoration(
          color: scheme.surfaceContainerLow,
          border: Border(
            right: BorderSide(
              color: scheme.outlineVariant.withValues(alpha: 0.5),
            ),
          ),
        ),
        child: SafeArea(right: false, child: rail),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(28),
              color: (isDark
                      ? scheme.surfaceContainerHigh
                      : scheme.surfaceContainerLowest)
                  .withValues(alpha: isDark ? 0.56 : 0.66),
              border: Border.all(
                color: (isDark ? Colors.white : Colors.white).withValues(
                  alpha: isDark ? 0.16 : 0.72,
                ),
              ),
            ),
            child: SafeArea(right: false, child: rail),
          ),
        ),
      ),
    );
  }
}
