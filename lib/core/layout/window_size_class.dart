import 'package:material_ui/material_ui.dart';

/// Material 3 Window Size Classes + aspect-ratio aware layout classification
/// tailored for Android phones (20:9), Android tablets (16:10 / 3:2 portrait & landscape),
/// split-screen multi-window, and desktop web.
enum WindowSizeClass {
  /// Width < 600dp: Android phone portrait, narrow split-screen / floating window.
  compact,

  /// 600dp <= Width < 840dp: Android tablet portrait (10:16 / 2:3), foldable, 1:1 split-screen.
  medium,

  /// 840dp <= Width < 1200dp: Android tablet landscape (16:10 / 3:2).
  expanded,

  /// Width >= 1200dp: Large Android tablet landscape / desktop browser.
  large,
}

@immutable
class AdaptiveLayoutInfo {
  const AdaptiveLayoutInfo({
    required this.size,
    required this.sizeClass,
    required this.aspectRatio,
  });

  final Size size;
  final WindowSizeClass sizeClass;
  final double aspectRatio;

  factory AdaptiveLayoutInfo.of(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final width = size.width;
    final height = size.height <= 0 ? 1.0 : size.height;
    final ratio = width / height;

    final WindowSizeClass cls;
    if (width < 600) {
      cls = WindowSizeClass.compact;
    } else if (width < 840) {
      cls = WindowSizeClass.medium;
    } else if (width < 1200) {
      cls = WindowSizeClass.expanded;
    } else {
      cls = WindowSizeClass.large;
    }
    return AdaptiveLayoutInfo(size: size, sizeClass: cls, aspectRatio: ratio);
  }

  bool get isCompact => sizeClass == WindowSizeClass.compact;
  bool get isMedium => sizeClass == WindowSizeClass.medium;
  bool get isExpandedOrLarger =>
      sizeClass == WindowSizeClass.expanded || sizeClass == WindowSizeClass.large;
  bool get isLarge => sizeClass == WindowSizeClass.large;

  /// True when screen is genuinely wide (landscape tablet / desktop),
  /// not just tall portrait tablet.
  bool get isLandscapeWide => isExpandedOrLarger && aspectRatio >= 1.15;

  /// Comfortable grid column count for dashboard / exam library cards.
  int get gridColumns => switch (sizeClass) {
        WindowSizeClass.compact => 1,
        WindowSizeClass.medium => 2,
        WindowSizeClass.expanded => 2,
        WindowSizeClass.large => 3,
      };

  /// Horizontal page padding scaled smoothly by screen size.
  double get horizontalPadding => switch (sizeClass) {
        WindowSizeClass.compact => 16,
        WindowSizeClass.medium => 24,
        WindowSizeClass.expanded => 28,
        WindowSizeClass.large => 32,
      };

  /// Golden reading line width caps for wide tablets so text/cards never stretch awkwardly.
  static const double maxFlashcardWidth = 720;
  static const double maxNoteReadingWidth = 760;
  static const double maxSettingsContentWidth = 820;

  String get displayLabel => switch (sizeClass) {
        WindowSizeClass.compact => '窄屏模式（手机 / 窄分屏）',
        WindowSizeClass.medium => '中屏模式（平板竖屏 / 分屏）',
        WindowSizeClass.expanded => '宽屏工作台（平板横屏）',
        WindowSizeClass.large => '超大屏三栏工作台',
      };
}
