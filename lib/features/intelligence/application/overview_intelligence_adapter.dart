import '../../dashboard/data/dashboard_repository.dart';
import '../../dashboard/domain/overview.dart';
import '../domain/intelligence_models.dart';
import '../domain/intelligence_engine.dart';

/// Converts existing dashboard data into the engine's stable input contract.
class OverviewIntelligenceAdapter {
  const OverviewIntelligenceAdapter();

  IntelligenceReport evaluate({
    required Overview overview,
    required UserGoals goals,
    List<Overview> recentDays = const [],
    IntelligenceEvaluator engine = const RuleBasedIntelligenceEngine(),
    TrackState trackState = const TrackState(),
    DateTime? now,
  }) {
    final asOf = now ?? DateTime.now();
    return engine.evaluate(
      IntelligenceInput(
        asOf: asOf,
        profile: bodyProfileFromGoals(goals),
        today: signalFromOverview(overview),
        recentDays: [
          for (final day in recentDays)
            if (!_dateOnly(day.date).isAtSameMomentAs(_dateOnly(overview.date)))
              signalFromOverview(day),
        ],
        adaptiveContext: AdaptiveContext(
          previousCalorieTargetKcal: _positive(overview.energy.targetKcal),
          previousActiveBurnTargetKcal: _positive(
            overview.energy.activityBurnTargetKcal,
          ),
        ),
        trackState: trackState,
      ),
    );
  }

  BodyProfile bodyProfileFromGoals(UserGoals goals) => BodyProfile(
    sex: goals.sex,
    age: goals.age,
    heightCm: goals.heightCm,
    weightKg: goals.weightKg,
    activityLevel: goals.activity,
    basalKcalOverride: goals.bmr,
  );

  DailyHealthSignal signalFromOverview(Overview overview) {
    final metricWeight =
        _metric(overview, 'weight_kg') ?? _metric(overview, 'weight');
    return DailyHealthSignal(
      date: overview.date,
      steps: _positive(
        overview.energy.steps > 0
            ? overview.energy.steps
            : _metric(overview, 'steps'),
      ),
      activeKcal: _positive(
        overview.energy.activityBurnKcal > 0
            ? overview.energy.activityBurnKcal
            : _metric(overview, 'active_kcal'),
      ),
      exerciseMinutes: _positive(
        overview.energy.exerciseMinutes > 0
            ? overview.energy.exerciseMinutes
            : _metric(overview, 'exercise_min'),
      ),
      intakeKcal: _positive(overview.energy.intake),
      sleepHours: _positive(
        overview.sleep.hours ?? _metric(overview, 'sleep_hours'),
      ),
      hrvMs: _positive(_metric(overview, 'hrv') ?? overview.vitals.hrv?.value),
      restingHeartRate: _positive(
        _metric(overview, 'resting_hr') ?? overview.vitals.resting?.value,
      ),
      weightKg: _positive(metricWeight),
      bodyFatPercent: _positive(
        _metric(overview, 'body_fat_pct') ??
            _metric(overview, 'body_fat_percent'),
      ),
      stressScore: _positive(overview.vitals.stress?.score.toDouble()),
      proteinIntakeGrams: _positive(_metric(overview, 'protein_intake_g')),
      proteinTargetGrams: _positive(_metric(overview, 'protein_target_g')),
      strengthTrainingPlanned: _metric(overview, 'strength_planned') == null
          ? null
          : (_metric(overview, 'strength_planned') ?? 0) > 0,
      strengthTrainingCompleted: _metric(overview, 'strength_completed') == null
          ? null
          : (_metric(overview, 'strength_completed') ?? 0) > 0,
      hardTrainingCompleted:
          _metric(overview, 'hard_training_completed') == null
          ? null
          : (_metric(overview, 'hard_training_completed') ?? 0) > 0,
    );
  }

  static double? _metric(Overview overview, String key) {
    for (final metric in overview.metrics) {
      if (metric.key == key) return _positive(metric.value);
    }
    return null;
  }

  static double? _positive(double? value) =>
      value != null && value > 0 ? value : null;

  static DateTime _dateOnly(DateTime value) =>
      DateTime(value.year, value.month, value.day);
}
