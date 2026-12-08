import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos_app/features/intelligence/domain/intelligence_engine.dart';
import 'package:lifeos_app/features/intelligence/domain/intelligence_models.dart';

const _engine = RuleBasedIntelligenceEngine();
final _baseDay = DateTime(2026, 12, 8);

/// Small seeded generator so the property tests are reproducible without
/// pulling in another dependency.
class _Lcg {
  _Lcg(this._seed);

  int _seed;

  int nextInt(int max) {
    _seed = (_seed * 1103515245 + 12345) & 0x7fffffff;
    return _seed % max;
  }

  double nextDouble() => nextInt(1 << 30) / (1 << 30);

  double range(double min, double max) => min + (max - min) * nextDouble();

  T pick<T>(List<T> values) => values[nextInt(values.length)];
}

int _intensityRank(TrainingIntensity intensity) => switch (intensity) {
  TrainingIntensity.recovery => 0,
  TrainingIntensity.low => 1,
  TrainingIntensity.moderate => 2,
  TrainingIntensity.high => 3,
};

int _confidenceRank(IntelligenceConfidence confidence) => switch (confidence) {
  IntelligenceConfidence.low => 0,
  IntelligenceConfidence.medium => 1,
  IntelligenceConfidence.high => 2,
};

BodyProfile _randomProfile(_Lcg rng) {
  return BodyProfile(
    sex: rng.pick(const ['male', 'female']),
    age: rng.range(18, 70).roundToDouble(),
    heightCm: rng.range(150, 200),
    weightKg: rng.range(45, 150),
    bodyFatPercent: rng.nextInt(2) == 0 ? null : rng.range(10, 40),
    muscleMassKg: rng.nextInt(2) == 0 ? null : rng.range(20, 45),
    activityLevel: rng.pick(const [
      'sedentary',
      'light',
      'moderate',
      'active',
      'very_active',
    ]),
  );
}

List<DailyHealthSignal> _historyFor(
  _Lcg rng,
  DateTime asOf, {
  double? weight,
  double exerciseMinutes = 20,
}) {
  return [
    for (var i = 7; i >= 1; i--)
      DailyHealthSignal(
        date: asOf.subtract(Duration(days: i)),
        steps: rng.range(2000, 12000),
        activeKcal: rng.range(100, 500),
        exerciseMinutes: exerciseMinutes,
        sleepHours: rng.range(5, 9),
        hrvMs: rng.range(40, 90),
        restingHeartRate: rng.range(48, 70),
        weightKg: weight ?? 70,
      ),
  ];
}

DailyHealthSignal _recoverySignal(_Lcg rng, DateTime asOf) {
  return DailyHealthSignal(
    date: asOf,
    steps: 3000,
    activeKcal: 120,
    exerciseMinutes: 10,
    intakeKcal: 900,
    sleepHours: rng.range(3.5, 9.5),
    hrvMs: rng.range(25, 95),
    restingHeartRate: rng.range(45, 85),
    stressScore: rng.range(20, 95),
    weightKg: 70,
  );
}

/// A fully populated day that can be progressively masked. Index order is
/// stable because tests refer to the names list.
class _MaskedScenario {
  static const fields = <String>[
    'today.steps',
    'today.activeKcal',
    'today.exerciseMinutes',
    'today.sleepHours',
    'today.hrvMs',
    'today.restingHeartRate',
    'today.stressScore',
    'today.weightKg',
    'today.protein',
    'today.strengthTraining',
    'today.hardTraining',
    'profile.bodyFat',
    'profile.muscleMass',
    'history.recovery',
    'history.activity',
    'history.weight',
    'profile.core',
  ];

  final Set<int> _dropped = {};

  void drop(int index) => _dropped.add(index);

  bool _keep(int index) => !_dropped.contains(index);

  IntelligenceInput build() {
    final profile = BodyProfile(
      sex: 'male',
      age: _keep(16) ? 30 : 0,
      heightCm: 175,
      weightKg: 70,
      bodyFatPercent: _keep(11) ? 18 : null,
      muscleMassKg: _keep(12) ? 32 : null,
      activityLevel: 'moderate',
    );
    final today = DailyHealthSignal(
      date: _baseDay,
      steps: _keep(0) ? 8000 : null,
      activeKcal: _keep(1) ? 300 : null,
      exerciseMinutes: _keep(2) ? 30 : null,
      intakeKcal: 1800,
      sleepHours: _keep(3) ? 7.5 : null,
      hrvMs: _keep(4) ? 70 : null,
      restingHeartRate: _keep(5) ? 55 : null,
      stressScore: _keep(6) ? 40 : null,
      weightKg: _keep(7) ? 70 : null,
      proteinIntakeGrams: _keep(8) ? 120 : null,
      proteinTargetGrams: _keep(8) ? 110 : null,
      strengthTrainingPlanned: _keep(9) ? true : null,
      strengthTrainingCompleted: _keep(9) ? true : null,
      hardTrainingCompleted: _keep(10) ? true : null,
    );
    final recent = [
      for (var i = 7; i >= 1; i--)
        DailyHealthSignal(
          date: _baseDay.subtract(Duration(days: i)),
          steps: _keep(14) ? 7000 : null,
          activeKcal: _keep(14) ? 260 : null,
          exerciseMinutes: _keep(14) ? 30 : null,
          sleepHours: _keep(13) ? 7.5 : null,
          hrvMs: _keep(13) ? 70 : null,
          restingHeartRate: _keep(13) ? 55 : null,
          weightKg: _keep(15) ? 70 : null,
        ),
    ];
    return IntelligenceInput(
      asOf: _baseDay,
      profile: profile,
      today: today,
      recentDays: recent,
    );
  }
}

void main() {
  test('恢复评分越高，推荐强度不会更低', () {
    final rng = _Lcg(101);
    var comparisons = 0;
    for (var i = 0; i < 200; i++) {
      final profile = _randomProfile(rng);
      final asOf = _baseDay.add(Duration(days: rng.nextInt(28)));
      final history = _historyFor(rng, asOf);
      final a = _engine.evaluate(
        IntelligenceInput(
          asOf: asOf,
          profile: profile,
          today: _recoverySignal(rng, asOf),
          recentDays: history,
        ),
      );
      final b = _engine.evaluate(
        IntelligenceInput(
          asOf: asOf,
          profile: profile,
          today: _recoverySignal(rng, asOf),
          recentDays: history,
        ),
      );
      // Unknown recovery keeps score at 100 by design, so only compare days
      // that actually carry recovery evidence.
      if (a.recovery.level == RecoveryLevel.unknown ||
          b.recovery.level == RecoveryLevel.unknown) {
        continue;
      }
      if (a.recovery.score >= b.recovery.score) continue;
      comparisons++;
      expect(
        _intensityRank(a.plan.intensity),
        lessThanOrEqualTo(_intensityRank(b.plan.intensity)),
        reason:
            'case $i: score ${a.recovery.score} -> ${b.recovery.score}, '
            'intensity ${a.plan.intensity.name} -> ${b.plan.intensity.name}',
      );
    }
    expect(comparisons, greaterThan(20));
  });

  test('任何画像下热量缺口不超过 TDEE 的 25%', () {
    final rng = _Lcg(202);
    var deficitCases = 0;
    for (var i = 0; i < 300; i++) {
      final profile = _randomProfile(rng);
      final asOf = _baseDay.add(Duration(days: rng.nextInt(365)));
      final report = _engine.evaluate(
        IntelligenceInput(
          asOf: asOf,
          profile: profile,
          today: DailyHealthSignal(
            date: asOf,
            steps: rng.range(1000, 12000),
            activeKcal: rng.range(80, 500),
            exerciseMinutes: rng.range(0, 60),
            sleepHours: rng.range(5, 9),
            hrvMs: rng.range(40, 90),
            restingHeartRate: rng.range(48, 70),
            weightKg: profile.weightKg,
          ),
          recentDays: _historyFor(
            rng,
            asOf,
            weight: profile.weightKg,
            exerciseMinutes: rng.range(0, 60),
          ),
        ),
      );
      final maintenance = report.plan.maintenanceKcal;
      final intake = report.plan.intakeTargetKcal;
      if (maintenance == null || intake == null) continue;
      final deficit = maintenance - intake;
      if (deficit > 0) deficitCases++;
      expect(
        intake,
        lessThanOrEqualTo(maintenance + 0.01),
        reason: 'case $i: intake $intake > maintenance $maintenance',
      );
      expect(
        deficit,
        lessThanOrEqualTo(maintenance * 0.25 + 0.01),
        reason:
            'case $i: deficit ${deficit.toStringAsFixed(1)} exceeds 25% of '
            '${maintenance.toStringAsFixed(1)}',
      );
      final basal = report.plan.basalKcal;
      if (basal != null) {
        expect(
          intake,
          greaterThanOrEqualTo(basal - 0.01),
          reason: 'case $i: intake $intake below basal $basal',
        );
      }
    }
    expect(deficitCases, greaterThan(10));
  });

  test('同一输入多次调用结果稳定', () {
    final rng = _Lcg(303);
    for (var i = 0; i < 150; i++) {
      final profile = _randomProfile(rng);
      final asOf = _baseDay.add(Duration(days: rng.nextInt(28)));
      final input = IntelligenceInput(
        asOf: asOf,
        profile: profile,
        today: _recoverySignal(rng, asOf),
        recentDays: _historyFor(rng, asOf),
      );
      final a = _engine.evaluate(input);
      final b = _engine.evaluate(input);

      expect(a.track.track, b.track.track);
      expect(a.confidence, b.confidence);
      expect(a.plan.intensity, b.plan.intensity);
      expect(a.plan.stepsTarget, b.plan.stepsTarget);
      expect(a.plan.exerciseMinutesTarget, b.plan.exerciseMinutesTarget);
      expect(
        jsonEncode(a.weeklyPlan.toJson()),
        jsonEncode(b.weeklyPlan.toJson()),
      );
      expect(
        jsonEncode(a.dataValueRanking.toJson()),
        jsonEncode(b.dataValueRanking.toJson()),
      );
      expect(a.summary, b.summary);
      expect(a.primaryAction, b.primaryAction);
      expect(a.secondaryActions, b.secondaryActions);
      expect(a.adjustment.recommended, b.adjustment.recommended);
      expect(a.adjustment.deltaKcal, b.adjustment.deltaKcal);
    }
  });

  test('缺失数据越多，置信度不会升高', () {
    final rng = _Lcg(404);
    var sawDrop = false;
    for (var i = 0; i < 80; i++) {
      final scenario = _MaskedScenario();
      final full = _engine.evaluate(scenario.build());
      expect(
        _confidenceRank(full.confidence),
        2,
        reason: 'case $i: fully populated input should be high confidence',
      );
      final order = List<int>.generate(_MaskedScenario.fields.length, (i) => i);
      for (var k = order.length - 1; k > 0; k--) {
        final j = rng.nextInt(k + 1);
        final tmp = order[k];
        order[k] = order[j];
        order[j] = tmp;
      }
      var previous = 2;
      for (final drop in order) {
        scenario.drop(drop);
        final report = _engine.evaluate(scenario.build());
        final current = _confidenceRank(report.confidence);
        expect(
          current,
          lessThanOrEqualTo(previous),
          reason:
              'case $i: dropping ${_MaskedScenario.fields[drop]} raised '
              'confidence from $previous to $current',
        );
        if (current < previous) sawDrop = true;
        previous = current;
      }
      expect(
        previous,
        0,
        reason: 'case $i: empty input should end at low confidence',
      );
    }
    expect(sawDrop, isTrue);
  });

  test('热量调整建议至少间隔 7 天', () {
    final profile = BodyProfile(
      sex: 'male',
      age: 30,
      heightCm: 175,
      weightKg: 82,
      bodyFatPercent: 28,
      muscleMassKg: 31,
      activityLevel: 'light',
    );
    DateTime? lastAdjustment;
    var target = 2400.0;
    var adjustments = 0;
    for (var i = 0; i < 16; i++) {
      final day = _baseDay.add(Duration(days: i));
      final report = _engine.evaluate(
        IntelligenceInput(
          asOf: day,
          profile: profile,
          today: DailyHealthSignal(
            date: day,
            steps: 7000,
            activeKcal: 260,
            exerciseMinutes: 20,
            sleepHours: 7.5,
            hrvMs: 70,
            restingHeartRate: 55,
            weightKg: 82,
          ),
          recentDays: [
            for (var back = 7; back >= 1; back--)
              DailyHealthSignal(
                date: day.subtract(Duration(days: back)),
                steps: 7000,
                activeKcal: 260,
                exerciseMinutes: 20,
                sleepHours: 7.5,
                hrvMs: 70,
                restingHeartRate: 55,
                weightKg: 82,
              ),
          ],
          adaptiveContext: AdaptiveContext(
            previousCalorieTargetKcal: target,
            lastAdjustedOn: lastAdjustment,
          ),
        ),
      );
      if (!report.adjustment.recommended) continue;
      adjustments++;
      if (lastAdjustment != null) {
        expect(
          day.difference(lastAdjustment).inDays,
          greaterThanOrEqualTo(7),
          reason: 'day $i adjusted too soon after $lastAdjustment',
        );
      }
      expect(
        report.adjustment.nextEligibleDate.difference(day).inDays,
        greaterThanOrEqualTo(7),
        reason: 'day $i next eligible date violates the 7-day interval',
      );
      lastAdjustment = day;
      target = report.adjustment.proposedCalorieTargetKcal!;
    }
    expect(adjustments, greaterThanOrEqualTo(2));
  });
}
