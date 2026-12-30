import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shiyi_app/features/auth/providers/auth_provider.dart';
import 'package:shiyi_app/main.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets(
    'Phase 3 Exams split-pane displays step-by-step grading, mistake-to-flashcard, and wrong book',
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

      // Switch to Exams tab
      await tester.tap(find.text('刷题'));
      await tester.pumpAndSettle();

      // Verify paper dropdown in top toolbar + left-aligned actions + compact question navigator + auto-score + direct solve
      expect(find.byType(DropdownButton<String>), findsOneWidget);
      expect(find.textContaining('答题卡'), findsOneWidget);
      expect(find.textContaining('原题扫描区'), findsOneWidget);
      expect(find.text('#PRE-1'), findsOneWidget);
      expect(find.text('删除试卷'), findsOneWidget);
      expect(find.textContaining('分值 AI 自动'), findsOneWidget);
      expect(find.textContaining('手写作答与 AI 分步批改'), findsOneWidget);
      expect(find.textContaining('AI 读取到的手写作答'), findsOneWidget);
      expect(find.textContaining('逐步骤推导批注'), findsOneWidget);

      // Open grouped Question Directory ("答题卡") and dismiss
      await tester.tap(find.textContaining('答题卡'));
      await tester.pumpAndSettle();
      expect(find.textContaining('搜索题号'), findsOneWidget);
      await tester.tap(find.byTooltip('关闭'));
      await tester.pumpAndSettle();

      // Switch to Direct AI Solve mode (no handwriting needed)
      await tester.tap(find.text('AI 直接解答'));
      await tester.pumpAndSettle();
      expect(find.text('AI 直接解答本题'), findsOneWidget);

      // Switch back to Handwritten Grading mode
      await tester.tap(find.text('手写作答批改'));
      await tester.pumpAndSettle();

      // Open One-Click Mistake-to-Flashcard dialog
      final flashcardBtn = find.text('一键生成拾遗闪卡');
      await tester.ensureVisible(flashcardBtn);
      await tester.tap(flashcardBtn);
      await tester.pumpAndSettle();

      expect(find.text('一键提炼为拾遗 FSRS 闪卡'), findsOneWidget);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();

      // Switch to Low-Token Notebook Lookup (Notein / Offline mode)
      await tester.tap(find.text('题号速查'));
      await tester.pumpAndSettle();
      expect(find.textContaining('低 Token 解答'), findsOneWidget);
      expect(find.textContaining('#PRE-1'), findsWidgets);

      // Switch to Wrong-Question Book mode
      await tester.tap(find.textContaining('错题本 (1)'));
      await tester.pumpAndSettle();
      expect(find.textContaining('查看批改 / 重做'), findsOneWidget);
    },
  );

  testWidgets(
    'Phase 3 Exams renders cleanly on compact Android phone (390x844) with no overflow',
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

      container.read(authProvider.notifier).enterLocalPreviewMode();
      await tester.pumpAndSettle();

      await tester.tap(find.text('刷题'));
      await tester.pumpAndSettle();

      expect(find.textContaining('试卷刷题'), findsOneWidget);
      expect(find.textContaining('原题扫描区'), findsOneWidget);
    },
  );
}
