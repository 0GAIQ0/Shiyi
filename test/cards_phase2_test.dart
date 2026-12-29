import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shiyi_app/features/auth/providers/auth_provider.dart';
import 'package:shiyi_app/features/cards/domain/fsrs_scheduler.dart';
import 'package:shiyi_app/features/cards/models/card_models.dart';
import 'package:shiyi_app/main.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('Dart FSRS-5 scheduler matches progression & interval monotonicity', () {
    final t0 = DateTime.utc(2026, 12, 1, 8, 0);
    const fresh = StudyCardModel(
      cardId: 'c1',
      deckId: 'd1',
      deckName: '高数',
      ankiNoteId: 'n1',
    );

    final previews = FsrsScheduler.previewIntervals(fresh, now: t0);
    expect(previews.keys, containsAll(['1', '2', '3', '4']));

    // New -> Good -> learning step 1 (+10 min)
    final r1 = FsrsScheduler.scheduleCard(
      fresh,
      FsrsScheduler.ratingGood,
      reviewedAt: t0,
    );
    expect(r1.state, 'learning');
    expect(r1.reps, 1);
    expect(r1.dueAt, t0.add(const Duration(minutes: 10)));

    // Learning step 1 -> Good -> Review
    final t1 = t0.add(const Duration(minutes: 10));
    final r2 = FsrsScheduler.scheduleCard(
      r1,
      FsrsScheduler.ratingGood,
      reviewedAt: t1,
    );
    expect(r2.state, 'review');
    expect(r2.scheduledDays, greaterThanOrEqualTo(1));

    // Review due -> Hard <= Good < Easy
    final t2 = r2.dueAt!;
    final hard = FsrsScheduler.scheduleCard(
      r2,
      FsrsScheduler.ratingHard,
      reviewedAt: t2,
    );
    final good = FsrsScheduler.scheduleCard(
      r2,
      FsrsScheduler.ratingGood,
      reviewedAt: t2,
    );
    final easy = FsrsScheduler.scheduleCard(
      r2,
      FsrsScheduler.ratingEasy,
      reviewedAt: t2,
    );
    expect(hard.scheduledDays, lessThanOrEqualTo(good.scheduledDays));
    expect(good.scheduledDays, lessThan(easy.scheduledDays));

    // Lapse increments lapses and moves to relearning
    final again = FsrsScheduler.scheduleCard(
      r2,
      FsrsScheduler.ratingAgain,
      reviewedAt: t2,
    );
    expect(again.state, 'relearning');
    expect(again.lapses, 1);
  });

  testWidgets(
    'Phase 2 Cards supports deck tree, golden-width review, flip and FSRS rating',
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

      // Open Cards tab
      await tester.tap(find.text('闪卡'));
      await tester.pumpAndSettle();

      expect(find.textContaining('今日待复习 3 张'), findsOneWidget);
      expect(find.textContaining('导入 CSV / .apkg'), findsOneWidget);

      // Start review session
      await tester.tap(find.text('开始复习'));
      await tester.pumpAndSettle();

      // Card front shown; tap Show Answer
      expect(find.textContaining('显示答案'), findsOneWidget);
      await tester.tap(find.textContaining('显示答案'));
      await tester.pumpAndSettle();

      // 4 FSRS-5 rating buttons appear + user can flip back to front anytime!
      expect(find.text('重来'), findsOneWidget);
      expect(find.text('困难'), findsOneWidget);
      expect(find.text('良好'), findsOneWidget);
      expect(find.text('简单'), findsOneWidget);
      expect(find.text('翻回正面'), findsOneWidget);

      await tester.tap(find.text('翻回正面'));
      await tester.pumpAndSettle();
      expect(find.textContaining('显示答案'), findsOneWidget);

      // Flip to answer again and rate Easy (4) -> advances to next card
      await tester.tap(find.textContaining('显示答案'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('简单'));
      await tester.pumpAndSettle();
      expect(find.textContaining('显示答案'), findsOneWidget);
    },
  );

  testWidgets(
    'Phase 2 Cards on compact phone (390x844) supports Import Sheet & Free Cram mode with no overflow',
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

      await tester.tap(find.text('闪卡'));
      await tester.pumpAndSettle();

      // Open Import Sheet on compact phone -> zero overflow
      await tester.tap(find.text('导入 CSV / .apkg'));
      await tester.pumpAndSettle();
      expect(find.text('导入闪卡'), findsOneWidget);
      expect(find.text('预览清洗'), findsOneWidget);
      expect(find.text('确认导入'), findsOneWidget);

      // Close sheet via Navigator pop
      Navigator.of(tester.element(find.text('导入闪卡'))).pop();
      await tester.pumpAndSettle();

      // Open Free Cram Review mode (bypasses FSRS protection!)
      await tester.tap(find.text('自由重温'));
      await tester.pumpAndSettle();
      expect(find.text('上一张'), findsOneWidget);
      expect(find.text('下一张'), findsOneWidget);
      expect(find.text('显示答案'), findsOneWidget);
      await tester.tap(find.text('显示答案'));
      await tester.pumpAndSettle();
      expect(find.text('翻回正面'), findsWidgets);
    },
  );
}
