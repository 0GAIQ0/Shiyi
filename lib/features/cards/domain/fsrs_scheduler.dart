import 'dart:math' as math;

import '../models/card_models.dart';

/// Client-side FSRS-5 scheduler mirrored 1:1 with backend `app/services/fsrs_scheduler.py`
/// so Android phone & tablet can review offline with exact next-interval calculation.
class FsrsScheduler {
  static const List<double> defaultWeights = [
    0.40255,
    1.18385,
    3.173,
    15.69105,
    7.1949,
    0.5345,
    1.4604,
    0.0046,
    1.54575,
    0.1192,
    1.01925,
    1.9395,
    0.11,
    0.29605,
    2.2698,
    0.2315,
    2.9898,
    0.51655,
    0.6621,
  ];

  static const double _decay = -0.5;
  static const double _factor = 19.0 / 81.0;

  static const int ratingAgain = 1;
  static const int ratingHard = 2;
  static const int ratingGood = 3;
  static const int ratingEasy = 4;

  static double _clamp(double v, double lo, double hi) =>
      v < lo ? lo : (v > hi ? hi : v);

  static double forgettingCurve(double elapsedDays, double stability) {
    if (stability <= 0) return 0.0;
    final t = elapsedDays < 0 ? 0.0 : elapsedDays;
    return math.pow(1.0 + _factor * t / stability, _decay).toDouble();
  }

  static double _initStability(int rating) =>
      math.max(0.1, defaultWeights[rating - 1]);

  static double _initDifficulty(int rating) {
    final raw =
        defaultWeights[4] - math.exp(defaultWeights[5] * (rating - 1)) + 1.0;
    return _clamp(raw, 1.0, 10.0);
  }

  static double _shortTermStability(double stability, int rating) {
    final s = math.max(0.1, stability);
    return math.max(
      0.1,
      s * math.exp(defaultWeights[17] * (rating - 3 + defaultWeights[18])),
    );
  }

  static double _nextDifficulty(double difficulty, int rating) {
    final d0Easy = _initDifficulty(ratingEasy);
    final deltaD = -defaultWeights[6] * (rating - 3);
    final damped = difficulty + deltaD * ((10.0 - difficulty) / 9.0);
    final meanRev =
        defaultWeights[7] * d0Easy + (1.0 - defaultWeights[7]) * damped;
    return _clamp(meanRev, 1.0, 10.0);
  }

  static double _nextRecallStability(
    double difficulty,
    double stability,
    double retrievability,
    int rating,
  ) {
    final hardPenalty = rating == ratingHard ? defaultWeights[15] : 1.0;
    final easyBonus = rating == ratingEasy ? defaultWeights[16] : 1.0;
    final inc = math.exp(defaultWeights[8]) *
        (11.0 - difficulty) *
        math.pow(math.max(0.1, stability), -defaultWeights[9]).toDouble() *
        (math.exp(defaultWeights[10] * (1.0 - retrievability)) - 1.0) *
        hardPenalty *
        easyBonus;
    return math.max(0.1, stability * (inc + 1.0));
  }

  static double _nextForgetStability(
    double difficulty,
    double stability,
    double retrievability,
  ) {
    final sNew = defaultWeights[11] *
        math.pow(difficulty, -defaultWeights[12]).toDouble() *
        (math.pow(math.max(0.1, stability) + 1.0, defaultWeights[13])
                .toDouble() -
            1.0) *
        math.exp(defaultWeights[14] * (1.0 - retrievability));
    return math.max(0.1, math.min(stability, sNew));
  }

  static int _stabilityToDays(double stability, FsrsConfigModel config) {
    final dr = _clamp(config.desiredRetention, 0.70, 0.97);
    final raw =
        stability / _factor * (math.pow(dr, 1.0 / _decay).toDouble() - 1.0);
    final rounded = raw.round();
    return rounded.clamp(1, config.maximumInterval);
  }

  static String formatIntervalLabel(DateTime dueAt, DateTime now) {
    final secs = dueAt.toUtc().difference(now.toUtc()).inSeconds;
    final safeSecs = secs < 0 ? 0 : secs;
    if (safeSecs < 60) return '<1分钟';
    final minutes = (safeSecs / 60).round();
    if (minutes < 60) return '$minutes分钟';
    final hours = (minutes / 60).round();
    if (hours < 24) return '$hours小时';
    final days = (safeSecs / 86400).round();
    if (days < 30) return '$days天';
    if (days < 365) {
      final months = days / 30.0;
      return months < 10
          ? '${months.toStringAsFixed(1)}个月'
          : '${months.round()}个月';
    }
    final years = days / 365.0;
    return '${years.toStringAsFixed(1)}年';
  }

  static StudyCardModel scheduleCard(
    StudyCardModel card,
    int rating, {
    DateTime? reviewedAt,
    FsrsConfigModel config = const FsrsConfigModel(),
    bool computePreviews = true,
  }) {
    final now = (reviewedAt ?? DateTime.now()).toUtc();
    final elapsedDays = card.lastReviewAt == null
        ? 0.0
        : math.max(
            0.0,
            now.difference(card.lastReviewAt!.toUtc()).inSeconds / 86400.0,
          );
    final reps = card.reps + 1;
    final lapses = card.lapses;
    final learnSteps = config.learningStepsMinutes.isEmpty
        ? const [1, 10]
        : config.learningStepsMinutes;
    final relearnSteps = config.relearningStepsMinutes.isEmpty
        ? const [10]
        : config.relearningStepsMinutes;

    StudyCardModel updated;
    if (card.state == 'new') {
      final s = _initStability(rating);
      final d = _initDifficulty(rating);
      if (rating == ratingAgain) {
        updated = card.copyWith(
          state: 'learning',
          step: 0,
          dueAt: now.add(Duration(minutes: learnSteps[0])),
          stability: s,
          difficulty: d,
          scheduledDays: 0,
          reps: reps,
          lapses: lapses,
          lastReviewAt: now,
        );
      } else if (rating == ratingHard) {
        final hardMin = learnSteps.length >= 2
            ? ((learnSteps[0] + learnSteps[1]) / 2).round()
            : math.max(1, (learnSteps[0] * 1.5).round());
        updated = card.copyWith(
          state: 'learning',
          step: 0,
          dueAt: now.add(Duration(minutes: hardMin)),
          stability: s,
          difficulty: d,
          scheduledDays: 0,
          reps: reps,
          lapses: lapses,
          lastReviewAt: now,
        );
      } else if (rating == ratingGood) {
        if (learnSteps.length >= 2) {
          updated = card.copyWith(
            state: 'learning',
            step: 1,
            dueAt: now.add(Duration(minutes: learnSteps[1])),
            stability: s,
            difficulty: d,
            scheduledDays: 0,
            reps: reps,
            lapses: lapses,
            lastReviewAt: now,
          );
        } else {
          final ivl = _stabilityToDays(s, config);
          updated = card.copyWith(
            state: 'review',
            step: 0,
            dueAt: now.add(Duration(days: ivl)),
            stability: s,
            difficulty: d,
            scheduledDays: ivl,
            reps: reps,
            lapses: lapses,
            lastReviewAt: now,
          );
        }
      } else {
        final ivl = _stabilityToDays(s, config);
        updated = card.copyWith(
          state: 'review',
          step: 0,
          dueAt: now.add(Duration(days: ivl)),
          stability: s,
          difficulty: d,
          scheduledDays: ivl,
          reps: reps,
          lapses: lapses,
          lastReviewAt: now,
        );
      }
    } else if (card.state == 'learning' || card.state == 'relearning') {
      final steps = card.state == 'learning' ? learnSteps : relearnSteps;
      final baseS = card.stability > 0 ? card.stability : _initStability(rating);
      final baseD =
          card.difficulty > 0 ? card.difficulty : _initDifficulty(rating);
      final s = _shortTermStability(baseS, rating);
      final d = _nextDifficulty(baseD, rating);

      if (rating == ratingAgain) {
        updated = card.copyWith(
          state: card.state,
          step: 0,
          dueAt: now.add(Duration(minutes: steps[0])),
          stability: s,
          difficulty: d,
          scheduledDays: 0,
          reps: reps,
          lapses: lapses,
          lastReviewAt: now,
        );
      } else if (rating == ratingHard) {
        final stepIdx = math.min(card.step, steps.length - 1);
        final hardMin = math.max(1, (steps[stepIdx] * 1.5).round());
        updated = card.copyWith(
          state: card.state,
          step: stepIdx,
          dueAt: now.add(Duration(minutes: hardMin)),
          stability: s,
          difficulty: d,
          scheduledDays: 0,
          reps: reps,
          lapses: lapses,
          lastReviewAt: now,
        );
      } else if (rating == ratingGood) {
        final nextStep = card.step + 1;
        if (nextStep < steps.length) {
          updated = card.copyWith(
            state: card.state,
            step: nextStep,
            dueAt: now.add(Duration(minutes: steps[nextStep])),
            stability: s,
            difficulty: d,
            scheduledDays: 0,
            reps: reps,
            lapses: lapses,
            lastReviewAt: now,
          );
        } else {
          final ivl = _stabilityToDays(s, config);
          updated = card.copyWith(
            state: 'review',
            step: 0,
            dueAt: now.add(Duration(days: ivl)),
            stability: s,
            difficulty: d,
            scheduledDays: ivl,
            reps: reps,
            lapses: lapses,
            lastReviewAt: now,
          );
        }
      } else {
        final goodS = _shortTermStability(
          card.stability > 0 ? card.stability : _initStability(ratingGood),
          ratingGood,
        );
        final goodIvl = _stabilityToDays(goodS, config);
        final easyIvl = math
            .max(_stabilityToDays(s, config), goodIvl + 1)
            .clamp(1, config.maximumInterval);
        updated = card.copyWith(
          state: 'review',
          step: 0,
          dueAt: now.add(Duration(days: easyIvl)),
          stability: s,
          difficulty: d,
          scheduledDays: easyIvl,
          reps: reps,
          lapses: lapses,
          lastReviewAt: now,
        );
      }
    } else {
      // Review state
      final sPrev = math.max(0.1, card.stability);
      final dPrev = _clamp(card.difficulty > 0 ? card.difficulty : 5.0, 1.0, 10.0);
      final r = forgettingCurve(elapsedDays, sPrev);

      if (rating == ratingAgain) {
        final sAfter = _nextForgetStability(dPrev, sPrev, r);
        final dAfter = _nextDifficulty(dPrev, ratingAgain);
        updated = card.copyWith(
          state: 'relearning',
          step: 0,
          dueAt: now.add(Duration(minutes: relearnSteps[0])),
          stability: sAfter,
          difficulty: dAfter,
          scheduledDays: 0,
          reps: reps,
          lapses: lapses + 1,
          lastReviewAt: now,
        );
      } else {
        late final double sHard;
        late final double sGood;
        late final double sEasy;
        if (elapsedDays < 1.0) {
          sHard = _shortTermStability(sPrev, ratingHard);
          sGood = _shortTermStability(sPrev, ratingGood);
          sEasy = _shortTermStability(sPrev, ratingEasy);
        } else {
          sHard = _nextRecallStability(dPrev, sPrev, r, ratingHard);
          sGood = _nextRecallStability(dPrev, sPrev, r, ratingGood);
          sEasy = _nextRecallStability(dPrev, sPrev, r, ratingEasy);
        }

        var ivlHard = _stabilityToDays(sHard, config);
        var ivlGood = _stabilityToDays(sGood, config);
        var ivlEasy = _stabilityToDays(sEasy, config);

        ivlHard = math.min(ivlHard, ivlGood);
        if (ivlGood <= ivlHard) ivlGood = ivlHard + 1;
        ivlEasy = math.max(ivlEasy, ivlGood + 1);

        ivlHard = ivlHard.clamp(1, config.maximumInterval);
        ivlGood = ivlGood.clamp(1, config.maximumInterval);
        ivlEasy = ivlEasy.clamp(1, config.maximumInterval);

        final sAfter =
            rating == ratingHard ? sHard : (rating == ratingGood ? sGood : sEasy);
        final ivl =
            rating == ratingHard ? ivlHard : (rating == ratingGood ? ivlGood : ivlEasy);
        final dAfter = _nextDifficulty(dPrev, rating);
        updated = card.copyWith(
          state: 'review',
          step: 0,
          dueAt: now.add(Duration(days: ivl)),
          stability: sAfter,
          difficulty: dAfter,
          scheduledDays: ivl,
          reps: reps,
          lapses: lapses,
          lastReviewAt: now,
        );
      }
    }

    if (!computePreviews) {
      return updated;
    }
    return updated.copyWith(
      intervalPreviews: previewIntervals(updated, now: now, config: config),
    );
  }

  static Map<String, String> previewIntervals(
    StudyCardModel card, {
    DateTime? now,
    FsrsConfigModel config = const FsrsConfigModel(),
  }) {
    final ts = (now ?? DateTime.now()).toUtc();
    return {
      for (final r in const [ratingAgain, ratingHard, ratingGood, ratingEasy])
        '$r': formatIntervalLabel(
          scheduleCard(
                card,
                r,
                reviewedAt: ts,
                config: config,
                computePreviews: false,
              ).dueAt ??
              ts,
          ts,
        ),
    };
  }
}
