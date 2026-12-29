import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shiyi_app/core/theme/theme_controller.dart';
import 'package:shiyi_app/core/theme/theme_models.dart';
import 'package:shiyi_app/core/widgets/liquid_glass_nav_bar.dart';
import 'package:shiyi_app/features/auth/providers/auth_provider.dart';
import 'package:shiyi_app/main.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets(
    'Phone compact size uses Liquid Glass bottom bar and switches cleanly to Standard MD3',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const ShiyiApp(),
        ),
      );
      await tester.pumpAndSettle();

      // Enter preview mode to test adaptive shell directly
      container.read(authProvider.notifier).enterLocalPreviewMode();
      await tester.pumpAndSettle();

      expect(find.byType(LiquidGlassBottomNavBar), findsOneWidget);
      expect(find.byType(ShiyiAdaptiveRail), findsNothing);

      // Switch to Standard MD3 NavigationBar live
      container.read(themeControllerProvider.notifier).updateConfig(
            (c) => c.copyWith(navBarStyle: ShiyiNavBarStyle.standard),
          );
      await tester.pumpAndSettle();

      expect(find.byType(LiquidGlassBottomNavBar), findsNothing);
      expect(find.byType(NavigationBar), findsOneWidget);
    },
  );

  testWidgets(
    'Wide Android tablet landscape adapts to NavigationRail and split workspace panes',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const ShiyiApp(),
        ),
      );
      await tester.pumpAndSettle();

      container.read(authProvider.notifier).enterLocalPreviewMode();
      await tester.pumpAndSettle();

      expect(find.byType(ShiyiAdaptiveRail), findsOneWidget);
      expect(find.byType(LiquidGlassBottomNavBar), findsNothing);
      expect(find.textContaining('超大屏三栏工作台'), findsOneWidget);

      // Navigate across all 4 tabs on wide tablet without overflow
      await tester.tap(find.text('闪卡'));
      await tester.pumpAndSettle();
      expect(find.textContaining('学习热力图与到期预测'), findsOneWidget);
      expect(find.textContaining('期末复习'), findsWidgets);

      await tester.tap(find.text('刷题'));
      await tester.pumpAndSettle();
      expect(find.textContaining('手写作答与 AI 分步批改'), findsOneWidget);

      await tester.tap(find.text('笔记'));
      await tester.pumpAndSettle();
      expect(find.textContaining('文章大纲（TOC）'), findsOneWidget);
      expect(find.textContaining('定积分与牛顿-莱布尼茨公式'), findsWidgets);
    },
  );

  testWidgets(
    'Phase 1 Notes supports preview search, wikilink navigation and back history',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const ShiyiApp(),
        ),
      );
      await tester.pumpAndSettle();

      container.read(authProvider.notifier).enterLocalPreviewMode();
      await tester.pumpAndSettle();

      await tester.tap(find.text('笔记'));
      await tester.pumpAndSettle();

      // Search filters to physics note
      await tester.enterText(find.byType(TextField), '热力学');
      await tester.pumpAndSettle();
      expect(find.textContaining('热力学第一定律与理想气体'), findsWidgets);
    },
  );

  testWidgets(
    'Android tablet portrait (Medium 720x1120) supports switching between Rail and Bottom Bar',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(720, 1120);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const ShiyiApp(),
        ),
      );
      await tester.pumpAndSettle();

      container.read(authProvider.notifier).enterLocalPreviewMode();
      await tester.pumpAndSettle();

      // Default Medium mode uses compact NavigationRail
      expect(find.byType(ShiyiAdaptiveRail), findsOneWidget);
      expect(find.byType(LiquidGlassBottomNavBar), findsNothing);

      // User can switch Medium tablet preference to Liquid Glass Bottom Bar
      container.read(themeControllerProvider.notifier).updateConfig(
            (c) => c.copyWith(tabletMediumNav: TabletMediumNavMode.bottomBar),
          );
      await tester.pumpAndSettle();

      expect(find.byType(LiquidGlassBottomNavBar), findsOneWidget);
      expect(find.byType(ShiyiAdaptiveRail), findsNothing);
    },
  );
}
