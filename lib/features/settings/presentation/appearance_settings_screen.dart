import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../app/app_scaffold.dart';
import '../../../core/layout/window_size_class.dart';
import '../../../core/theme/theme_controller.dart';
import '../../../core/theme/theme_models.dart';
import '../../../core/widgets/liquid_glass_nav_bar.dart';
import '../../../core/widgets/shiyi_surface_card.dart';

class AppearanceSettingsScreen extends ConsumerStatefulWidget {
  const AppearanceSettingsScreen({super.key});

  @override
  ConsumerState<AppearanceSettingsScreen> createState() =>
      _AppearanceSettingsScreenState();
}

class _AppearanceSettingsScreenState
    extends ConsumerState<AppearanceSettingsScreen> {
  final _hexCtrl = TextEditingController();
  int _previewTab = 0;

  @override
  void dispose() {
    _hexCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickWallpaper() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 1920,
      maxHeight: 1920,
      imageQuality: 85,
    );
    if (picked == null) return;
    final bytes = await picked.readAsBytes();
    await ref.read(themeControllerProvider.notifier).setLocalWallpaper(bytes);
  }

  @override
  Widget build(BuildContext context) {
    final themeState = ref.watch(themeControllerProvider);
    final config = themeState.config;
    final controller = ref.read(themeControllerProvider.notifier);
    final layout = AdaptiveLayoutInfo.of(context);
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return ShiyiWallpaperBackdrop(
      isDark: isDark,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          title: const Text('外观与主题'),
          actions: [
            if (themeState.isSyncing)
              const Padding(
                padding: EdgeInsets.only(right: 16),
                child: SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
          ],
        ),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: AdaptiveLayoutInfo.maxSettingsContentWidth,
            ),
            child: ListView(
              padding: EdgeInsets.fromLTRB(
                layout.horizontalPadding,
                8,
                layout.horizontalPadding,
                32,
              ),
              children: [
                // 1. Live Navigation Bar Preview Card
                ShiyiSurfaceCard(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '导航栏样式实时预览',
                        style: Theme.of(context)
                            .textTheme
                            .titleMedium
                            ?.copyWith(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '当前窗口档位：${layout.displayLabel}（${layout.size.width.round()}×${layout.size.height.round()}dp）',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          vertical: 14,
                          horizontal: 8,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(20),
                          gradient: LinearGradient(
                            colors: [
                              scheme.primaryContainer.withValues(alpha: 0.45),
                              scheme.tertiaryContainer.withValues(alpha: 0.45),
                            ],
                          ),
                        ),
                        child: config.navBarStyle == ShiyiNavBarStyle.liquidGlass
                            ? LiquidGlassBottomNavBar(
                                selectedIndex: _previewTab,
                                reduceMotion: config.reduceMotion,
                                onSelected: (i) =>
                                    setState(() => _previewTab = i),
                              )
                            : ClipRRect(
                                borderRadius: BorderRadius.circular(16),
                                child: NavigationBar(
                                  selectedIndex: _previewTab,
                                  onDestinationSelected: (i) =>
                                      setState(() => _previewTab = i),
                                  destinations: [
                                    for (final d in kShiyiNavDestinations)
                                      NavigationDestination(
                                        icon: Icon(d.icon),
                                        selectedIcon: Icon(d.selectedIcon),
                                        label: d.label,
                                      ),
                                  ],
                                ),
                              ),
                      ),
                      const SizedBox(height: 16),
                      SegmentedButton<ShiyiNavBarStyle>(
                        segments: [
                          for (final style in ShiyiNavBarStyle.values)
                            ButtonSegment(
                              value: style,
                              label: Text(style.label),
                            ),
                        ],
                        selected: {config.navBarStyle},
                        onSelectionChanged: (s) => controller.updateConfig(
                          (c) => c.copyWith(navBarStyle: s.first),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  '平板竖屏 / 分屏导航位置',
                                  style: TextStyle(fontWeight: FontWeight.w500),
                                ),
                                Text(
                                  '中屏宽度（600~839dp）下偏好的导航方式',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          SegmentedButton<TabletMediumNavMode>(
                            segments: [
                              for (final m in TabletMediumNavMode.values)
                                ButtonSegment(value: m, label: Text(m.label)),
                            ],
                            selected: {config.tabletMediumNav},
                            onSelectionChanged: (s) => controller.updateConfig(
                              (c) => c.copyWith(tabletMediumNav: s.first),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // 2. Brightness & Material 3 Seed Color
                ShiyiSurfaceCard(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '配色与明暗模式',
                        style: Theme.of(context)
                            .textTheme
                            .titleMedium
                            ?.copyWith(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 14),
                      SizedBox(
                        width: double.infinity,
                        child: SegmentedButton<ShiyiBrightnessMode>(
                          segments: [
                            for (final mode in ShiyiBrightnessMode.values)
                              ButtonSegment(
                                value: mode,
                                label: Text(mode.label),
                              ),
                          ],
                          selected: {config.brightnessMode},
                          onSelectionChanged: (s) => controller.updateConfig(
                            (c) => c.copyWith(brightnessMode: s.first),
                          ),
                        ),
                      ),
                      if (!kIsWeb &&
                          defaultTargetPlatform == TargetPlatform.android) ...[
                        const SizedBox(height: 10),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('跟随 Android 12+ 系统壁纸动态取色'),
                          subtitle: const Text('自动提取系统 Material You 主题色'),
                          value: config.useDynamicColor,
                          onChanged: (v) => controller.updateConfig(
                            (c) => c.copyWith(useDynamicColor: v),
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),
                      Text(
                        '主题种子色（Material 3 自动派生整套克制配色）',
                        style: TextStyle(
                          fontSize: 13,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: [
                          for (final preset in SeedColorPreset.presets)
                            _SeedColorChip(
                              preset: preset,
                              selected: !config.useDynamicColor &&
                                  config.seedColorHex == preset.hex,
                              onTap: () => controller.updateConfig(
                                (c) => c.copyWith(
                                  useDynamicColor: false,
                                  seedColorHex: preset.hex,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _hexCtrl,
                              decoration: InputDecoration(
                                labelText: '自定义颜色 Hex（当前 ${config.seedColorHex}）',
                                hintText: '#3A6EA5',
                                isDense: true,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          OutlinedButton(
                            onPressed: () {
                              final raw = _hexCtrl.text.trim().toUpperCase();
                              final hex = raw.startsWith('#') ? raw : '#$raw';
                              if (RegExp(r'^#[0-9A-F]{6}$').hasMatch(hex)) {
                                controller.updateConfig(
                                  (c) => c.copyWith(
                                    useDynamicColor: false,
                                    seedColorHex: hex,
                                  ),
                                );
                                _hexCtrl.clear();
                              } else {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('请输入 6 位十六进制颜色，例如 #3A6EA5'),
                                  ),
                                );
                              }
                            },
                            child: const Text('应用色值'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // 3. Custom Wallpaper & Readability Protection
                ShiyiSurfaceCard(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '自定义背景图片与护眼保护',
                        style: Theme.of(context)
                            .textTheme
                            .titleMedium
                            ?.copyWith(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '通过模糊度、遮罩与卡片透明度三联调节，确保换上任意壁纸后文字与数学公式依然清晰护眼。',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 14),
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          FilledButton.tonalIcon(
                            onPressed: _pickWallpaper,
                            icon: const Icon(Icons.photo_library_outlined),
                            label: Text(
                              themeState.wallpaperBytes == null
                                  ? '选择背景图片'
                                  : '更换背景图片',
                            ),
                          ),
                          if (themeState.wallpaperBytes != null)
                            OutlinedButton.icon(
                              onPressed: controller.clearLocalWallpaper,
                              icon: const Icon(Icons.delete_outline_rounded),
                              label: const Text('清除壁纸'),
                            ),
                        ],
                      ),
                      if (themeState.wallpaperBytes != null) ...[
                        const SizedBox(height: 8),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('启用自定义背景'),
                          value: config.wallpaperEnabled,
                          onChanged: (v) => controller.updateConfig(
                            (c) => c.copyWith(wallpaperEnabled: v),
                          ),
                        ),
                        _LabeledSlider(
                          label: '背景高斯模糊',
                          valueText: '${config.wallpaperBlur.toStringAsFixed(1)} px',
                          value: config.wallpaperBlur,
                          min: 0,
                          max: 25,
                          onChanged: (v) => controller.updateConfig(
                            (c) => c.copyWith(wallpaperBlur: v),
                          ),
                        ),
                        _LabeledSlider(
                          label: '遮罩层透明度',
                          valueText:
                              '${(config.wallpaperScrimOpacity * 100).round()}%',
                          value: config.wallpaperScrimOpacity,
                          min: 0.20,
                          max: 0.92,
                          onChanged: (v) => controller.updateConfig(
                            (c) => c.copyWith(wallpaperScrimOpacity: v),
                          ),
                        ),
                        _LabeledSlider(
                          label: '普通卡片不透明度',
                          valueText: '${(config.cardOpacity * 100).round()}%',
                          value: config.cardOpacity,
                          min: 0.55,
                          max: 1.00,
                          onChanged: (v) => controller.updateConfig(
                            (c) => c.copyWith(cardOpacity: v),
                          ),
                        ),
                      ],
                      const Divider(height: 24),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('闪卡与笔记正文区使用纯净不透明底色'),
                        subtitle: const Text('避免壁纸干扰复杂公式与长文阅读'),
                        value: config.pureReadingSurface,
                        onChanged: (v) => controller.updateConfig(
                          (c) => c.copyWith(pureReadingSurface: v),
                        ),
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('减少动效（极简模式）'),
                        subtitle: const Text('关闭导航与页面过渡动画'),
                        value: config.reduceMotion,
                        onChanged: (v) => controller.updateConfig(
                          (c) => c.copyWith(reduceMotion: v),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SeedColorChip extends StatelessWidget {
  const _SeedColorChip({
    required this.preset,
    required this.selected,
    required this.onTap,
  });

  final SeedColorPreset preset;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          color: selected
              ? scheme.secondaryContainer
              : scheme.surfaceContainerHighest.withValues(alpha: 0.45),
          border: Border.all(
            color: selected
                ? scheme.primary
                : scheme.outlineVariant.withValues(alpha: 0.5),
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 18,
              height: 18,
              decoration: BoxDecoration(
                color: preset.color,
                shape: BoxShape.circle,
              ),
              child: selected
                  ? const Icon(Icons.check, size: 12, color: Colors.white)
                  : null,
            ),
            const SizedBox(width: 8),
            Text(
              preset.name,
              style: TextStyle(
                fontSize: 13,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LabeledSlider extends StatelessWidget {
  const _LabeledSlider({
    required this.label,
    required this.valueText,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
  });

  final String label;
  final String valueText;
  final double value;
  final double min;
  final double max;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: const TextStyle(fontSize: 13.5)),
            Text(
              valueText,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
          ],
        ),
        Slider(value: value.clamp(min, max), min: min, max: max, onChanged: onChanged),
      ],
    );
  }
}
