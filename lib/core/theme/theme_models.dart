import 'package:material_ui/material_ui.dart';

enum ShiyiBrightnessMode {
  system('system', '跟随系统'),
  light('light', '浅色'),
  dark('dark', '深色');

  const ShiyiBrightnessMode(this.apiValue, this.label);
  final String apiValue;
  final String label;

  ThemeMode get themeMode => switch (this) {
        ShiyiBrightnessMode.system => ThemeMode.system,
        ShiyiBrightnessMode.light => ThemeMode.light,
        ShiyiBrightnessMode.dark => ThemeMode.dark,
      };

  static ShiyiBrightnessMode fromApi(String? value) {
    return ShiyiBrightnessMode.values.firstWhere(
      (e) => e.apiValue == value,
      orElse: () => ShiyiBrightnessMode.system,
    );
  }
}

enum ShiyiNavBarStyle {
  standard('standard', '标准 MD3 导航栏', '经典 Google 风格贴底导航，干净克制'),
  liquidGlass('liquid_glass', '液态玻璃悬浮栏', '通透磨砂悬浮胶囊与微高光质感');

  const ShiyiNavBarStyle(this.apiValue, this.label, this.description);
  final String apiValue;
  final String label;
  final String description;

  static ShiyiNavBarStyle fromApi(String? value) {
    return ShiyiNavBarStyle.values.firstWhere(
      (e) => e.apiValue == value,
      orElse: () => ShiyiNavBarStyle.liquidGlass,
    );
  }
}

enum TabletMediumNavMode {
  rail('rail', '侧边导航栏'),
  bottomBar('bottom_bar', '底部导航栏');

  const TabletMediumNavMode(this.apiValue, this.label);
  final String apiValue;
  final String label;

  static TabletMediumNavMode fromApi(String? value) {
    return TabletMediumNavMode.values.firstWhere(
      (e) => e.apiValue == value,
      orElse: () => TabletMediumNavMode.rail,
    );
  }
}

/// Curated low-saturation Google & Morandi seed palette (keeps UI refined, never gaudy).
class SeedColorPreset {
  const SeedColorPreset({
    required this.name,
    required this.hex,
  });

  final String name;
  final String hex;

  Color get color => parseHexColor(hex);

  static const List<SeedColorPreset> presets = [
    SeedColorPreset(name: 'Google 蓝', hex: '#4285F4'),
    SeedColorPreset(name: '鼠尾草绿', hex: '#4C7A67'),
    SeedColorPreset(name: '靛青墨', hex: '#3F5E96'),
    SeedColorPreset(name: '石墨灰', hex: '#5F6368'),
    SeedColorPreset(name: '陶土暖棕', hex: '#9A634E'),
    SeedColorPreset(name: '雾霾丁香', hex: '#725B9A'),
    SeedColorPreset(name: '松石青', hex: '#2E7D87'),
    SeedColorPreset(name: '琥珀金', hex: '#9E7428'),
  ];
}

Color parseHexColor(String hex, {Color fallback = const Color(0xFF4285F4)}) {
  final cleaned = hex.trim().replaceFirst('#', '');
  if (cleaned.length != 6) return fallback;
  final value = int.tryParse(cleaned, radix: 16);
  if (value == null) return fallback;
  return Color(0xFF000000 | value);
}

String colorToHex(Color color) {
  final r = (color.r * 255.0).round().clamp(0, 255);
  final g = (color.g * 255.0).round().clamp(0, 255);
  final b = (color.b * 255.0).round().clamp(0, 255);
  return '#${r.toRadixString(16).padLeft(2, '0')}'
      '${g.toRadixString(16).padLeft(2, '0')}'
      '${b.toRadixString(16).padLeft(2, '0')}'.toUpperCase();
}

@immutable
class ShiyiThemeConfig {
  const ShiyiThemeConfig({
    this.brightnessMode = ShiyiBrightnessMode.system,
    this.seedColorHex = '#4285F4',
    this.useDynamicColor = false,
    this.navBarStyle = ShiyiNavBarStyle.liquidGlass,
    this.tabletMediumNav = TabletMediumNavMode.rail,
    this.wallpaperEnabled = false,
    this.wallpaperAssetId,
    this.wallpaperBlur = 6.0,
    this.wallpaperScrimOpacity = 0.65,
    this.cardOpacity = 0.88,
    this.pureReadingSurface = true,
    this.reduceMotion = false,
  });

  final ShiyiBrightnessMode brightnessMode;
  final String seedColorHex;
  final bool useDynamicColor;
  final ShiyiNavBarStyle navBarStyle;
  final TabletMediumNavMode tabletMediumNav;
  final bool wallpaperEnabled;
  final String? wallpaperAssetId;
  final double wallpaperBlur;
  final double wallpaperScrimOpacity;
  final double cardOpacity;
  final bool pureReadingSurface;
  final bool reduceMotion;

  Color get seedColor => parseHexColor(seedColorHex);

  ShiyiThemeConfig copyWith({
    ShiyiBrightnessMode? brightnessMode,
    String? seedColorHex,
    bool? useDynamicColor,
    ShiyiNavBarStyle? navBarStyle,
    TabletMediumNavMode? tabletMediumNav,
    bool? wallpaperEnabled,
    String? wallpaperAssetId,
    bool clearWallpaperAssetId = false,
    double? wallpaperBlur,
    double? wallpaperScrimOpacity,
    double? cardOpacity,
    bool? pureReadingSurface,
    bool? reduceMotion,
  }) {
    return ShiyiThemeConfig(
      brightnessMode: brightnessMode ?? this.brightnessMode,
      seedColorHex: seedColorHex ?? this.seedColorHex,
      useDynamicColor: useDynamicColor ?? this.useDynamicColor,
      navBarStyle: navBarStyle ?? this.navBarStyle,
      tabletMediumNav: tabletMediumNav ?? this.tabletMediumNav,
      wallpaperEnabled: wallpaperEnabled ?? this.wallpaperEnabled,
      wallpaperAssetId: clearWallpaperAssetId
          ? null
          : (wallpaperAssetId ?? this.wallpaperAssetId),
      wallpaperBlur: wallpaperBlur ?? this.wallpaperBlur,
      wallpaperScrimOpacity:
          wallpaperScrimOpacity ?? this.wallpaperScrimOpacity,
      cardOpacity: cardOpacity ?? this.cardOpacity,
      pureReadingSurface: pureReadingSurface ?? this.pureReadingSurface,
      reduceMotion: reduceMotion ?? this.reduceMotion,
    );
  }

  Map<String, dynamic> toJson() => {
        'brightness_mode': brightnessMode.apiValue,
        'seed_color': seedColorHex.toUpperCase(),
        'use_dynamic_color': useDynamicColor,
        'nav_bar_style': navBarStyle.apiValue,
        'tablet_medium_nav': tabletMediumNav.apiValue,
        'wallpaper_enabled': wallpaperEnabled,
        'wallpaper_asset_id': wallpaperAssetId,
        'wallpaper_blur': double.parse(wallpaperBlur.toStringAsFixed(1)),
        'wallpaper_scrim_opacity':
            double.parse(wallpaperScrimOpacity.toStringAsFixed(2)),
        'card_opacity': double.parse(cardOpacity.toStringAsFixed(2)),
        'pure_reading_surface': pureReadingSurface,
        'reduce_motion': reduceMotion,
      };

  factory ShiyiThemeConfig.fromJson(Map<String, dynamic> json) {
    return ShiyiThemeConfig(
      brightnessMode:
          ShiyiBrightnessMode.fromApi(json['brightness_mode'] as String?),
      seedColorHex: (json['seed_color'] as String?)?.toUpperCase() ?? '#4285F4',
      useDynamicColor: (json['use_dynamic_color'] as bool?) ?? false,
      navBarStyle: ShiyiNavBarStyle.fromApi(json['nav_bar_style'] as String?),
      tabletMediumNav:
          TabletMediumNavMode.fromApi(json['tablet_medium_nav'] as String?),
      wallpaperEnabled: (json['wallpaper_enabled'] as bool?) ?? false,
      wallpaperAssetId: json['wallpaper_asset_id'] as String?,
      wallpaperBlur: ((json['wallpaper_blur'] as num?) ?? 6.0)
          .toDouble()
          .clamp(0.0, 25.0),
      wallpaperScrimOpacity: ((json['wallpaper_scrim_opacity'] as num?) ?? 0.65)
          .toDouble()
          .clamp(0.20, 0.92),
      cardOpacity:
          ((json['card_opacity'] as num?) ?? 0.88).toDouble().clamp(0.55, 1.00),
      pureReadingSurface: (json['pure_reading_surface'] as bool?) ?? true,
      reduceMotion: (json['reduce_motion'] as bool?) ?? false,
    );
  }
}
