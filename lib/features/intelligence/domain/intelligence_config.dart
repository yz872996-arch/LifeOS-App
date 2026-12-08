/// Tunable rules for the decision engine.
///
/// Defaults are deliberately conservative. A later release can load overrides
/// from the server without changing the decision pipeline.
class IntelligenceConfig {
  const IntelligenceConfig({
    this.athleteWeeklyExerciseMinutes = 150,
    this.fatLossBmi = 24,
    this.underweightBmi = 18.5,
    this.initialFatLossDeficitKcal = 300,
    this.adaptiveStepMinKcal = 100,
    this.adaptiveStepMaxKcal = 150,
    this.adaptationIntervalDays = 7,
    this.minHistoryDaysForPersonalization = 3,
    this.lowReadinessSleepHours = 6,
    this.moderateReadinessSleepHours = 7,
    this.lowReadinessHrvRatio = 0.8,
    this.moderateReadinessHrvRatio = 0.9,
    this.lowReadinessRestingHrDelta = 7,
    this.moderateReadinessRestingHrDelta = 4,
    this.fastWeightLossPercentPerWeek = 1,
    this.stalledWeightLossPercentPerWeek = 0.1,
    this.lowReadinessExerciseFactor = 0.6,
    this.athleteStepsTarget = 9000,
    this.athleteExerciseMinutesTarget = 45,
    this.fatLossStepsTarget = 8000,
    this.fatLossExerciseMinutesTarget = 35,
    this.healthFirstStepsTarget = 6000,
    this.healthFirstExerciseMinutesTarget = 20,
    this.trackTransition = const TrackTransitionConfig(),
  });

  final double athleteWeeklyExerciseMinutes;
  final double fatLossBmi;
  final double underweightBmi;
  final double initialFatLossDeficitKcal;
  final double adaptiveStepMinKcal;
  final double adaptiveStepMaxKcal;
  final int adaptationIntervalDays;
  final int minHistoryDaysForPersonalization;
  final double lowReadinessSleepHours;
  final double moderateReadinessSleepHours;
  final double lowReadinessHrvRatio;
  final double moderateReadinessHrvRatio;
  final double lowReadinessRestingHrDelta;
  final double moderateReadinessRestingHrDelta;
  final double fastWeightLossPercentPerWeek;
  final double stalledWeightLossPercentPerWeek;
  final double lowReadinessExerciseFactor;
  final int athleteStepsTarget;
  final int athleteExerciseMinutesTarget;
  final int fatLossStepsTarget;
  final int fatLossExerciseMinutesTarget;
  final int healthFirstStepsTarget;
  final int healthFirstExerciseMinutesTarget;
  final TrackTransitionConfig trackTransition;

  factory IntelligenceConfig.fromJson(Map<String, dynamic> json) {
    double read(String key, double fallback) {
      final value = json[key];
      return value is num ? value.toDouble() : fallback;
    }

    int readInt(String key, int fallback) =>
        read(key, fallback.toDouble()).round();

    const defaults = IntelligenceConfig();
    final transitionJson = json['track_transition'];
    return IntelligenceConfig(
      athleteWeeklyExerciseMinutes: read(
        'athlete_weekly_exercise_minutes',
        defaults.athleteWeeklyExerciseMinutes,
      ),
      fatLossBmi: read('fat_loss_bmi', defaults.fatLossBmi),
      underweightBmi: read('underweight_bmi', defaults.underweightBmi),
      initialFatLossDeficitKcal: read(
        'initial_fat_loss_deficit_kcal',
        defaults.initialFatLossDeficitKcal,
      ),
      adaptiveStepMinKcal: read(
        'adaptive_step_min_kcal',
        defaults.adaptiveStepMinKcal,
      ),
      adaptiveStepMaxKcal: read(
        'adaptive_step_max_kcal',
        defaults.adaptiveStepMaxKcal,
      ),
      adaptationIntervalDays: readInt(
        'adaptation_interval_days',
        defaults.adaptationIntervalDays,
      ),
      minHistoryDaysForPersonalization: readInt(
        'min_history_days_for_personalization',
        defaults.minHistoryDaysForPersonalization,
      ),
      lowReadinessSleepHours: read(
        'low_readiness_sleep_hours',
        defaults.lowReadinessSleepHours,
      ),
      moderateReadinessSleepHours: read(
        'moderate_readiness_sleep_hours',
        defaults.moderateReadinessSleepHours,
      ),
      lowReadinessHrvRatio: read(
        'low_readiness_hrv_ratio',
        defaults.lowReadinessHrvRatio,
      ),
      moderateReadinessHrvRatio: read(
        'moderate_readiness_hrv_ratio',
        defaults.moderateReadinessHrvRatio,
      ),
      lowReadinessRestingHrDelta: read(
        'low_readiness_resting_hr_delta',
        defaults.lowReadinessRestingHrDelta,
      ),
      moderateReadinessRestingHrDelta: read(
        'moderate_readiness_resting_hr_delta',
        defaults.moderateReadinessRestingHrDelta,
      ),
      fastWeightLossPercentPerWeek: read(
        'fast_weight_loss_percent_per_week',
        defaults.fastWeightLossPercentPerWeek,
      ),
      stalledWeightLossPercentPerWeek: read(
        'stalled_weight_loss_percent_per_week',
        defaults.stalledWeightLossPercentPerWeek,
      ),
      lowReadinessExerciseFactor: read(
        'low_readiness_exercise_factor',
        defaults.lowReadinessExerciseFactor,
      ),
      athleteStepsTarget: readInt(
        'athlete_steps_target',
        defaults.athleteStepsTarget,
      ),
      athleteExerciseMinutesTarget: readInt(
        'athlete_exercise_minutes_target',
        defaults.athleteExerciseMinutesTarget,
      ),
      fatLossStepsTarget: readInt(
        'fat_loss_steps_target',
        defaults.fatLossStepsTarget,
      ),
      fatLossExerciseMinutesTarget: readInt(
        'fat_loss_exercise_minutes_target',
        defaults.fatLossExerciseMinutesTarget,
      ),
      healthFirstStepsTarget: readInt(
        'health_first_steps_target',
        defaults.healthFirstStepsTarget,
      ),
      healthFirstExerciseMinutesTarget: readInt(
        'health_first_exercise_minutes_target',
        defaults.healthFirstExerciseMinutesTarget,
      ),
      trackTransition: transitionJson is Map
          ? TrackTransitionConfig.fromJson(
              Map<String, dynamic>.from(transitionJson),
            )
          : defaults.trackTransition,
    );
  }

  Map<String, dynamic> toJson() => {
    'athlete_weekly_exercise_minutes': athleteWeeklyExerciseMinutes,
    'fat_loss_bmi': fatLossBmi,
    'underweight_bmi': underweightBmi,
    'initial_fat_loss_deficit_kcal': initialFatLossDeficitKcal,
    'adaptive_step_min_kcal': adaptiveStepMinKcal,
    'adaptive_step_max_kcal': adaptiveStepMaxKcal,
    'adaptation_interval_days': adaptationIntervalDays,
    'min_history_days_for_personalization': minHistoryDaysForPersonalization,
    'low_readiness_sleep_hours': lowReadinessSleepHours,
    'moderate_readiness_sleep_hours': moderateReadinessSleepHours,
    'low_readiness_hrv_ratio': lowReadinessHrvRatio,
    'moderate_readiness_hrv_ratio': moderateReadinessHrvRatio,
    'low_readiness_resting_hr_delta': lowReadinessRestingHrDelta,
    'moderate_readiness_resting_hr_delta': moderateReadinessRestingHrDelta,
    'fast_weight_loss_percent_per_week': fastWeightLossPercentPerWeek,
    'stalled_weight_loss_percent_per_week': stalledWeightLossPercentPerWeek,
    'low_readiness_exercise_factor': lowReadinessExerciseFactor,
    'athlete_steps_target': athleteStepsTarget,
    'athlete_exercise_minutes_target': athleteExerciseMinutesTarget,
    'fat_loss_steps_target': fatLossStepsTarget,
    'fat_loss_exercise_minutes_target': fatLossExerciseMinutesTarget,
    'health_first_steps_target': healthFirstStepsTarget,
    'health_first_exercise_minutes_target': healthFirstExerciseMinutesTarget,
    'track_transition': trackTransition.toJson(),
  };
}

/// Hysteresis and evidence gates for switching user tracks.
class TrackTransitionConfig {
  const TrackTransitionConfig({
    this.minResidenceDays = 14,
    this.healthToFatLossConfirmDays = 14,
    this.healthToFatLossMinCompletenessPercent = 70,
    this.healthToFatLossMinBodySamples = 7,
    this.fatLossRecoveryDowngradeDays = 7,
    this.fatLossMaxWeeklyLossPercent = 1,
    this.afterDowngradeReevaluateDays = 14,
    this.fatLossToAthleteMinDays = 21,
    this.athleteEvidenceWeeks = 3,
    this.strengthCompletionPercent = 80,
    this.proteinAdherencePercent = 70,
    this.proteinEvidenceMinDaysPerWeek = 5,
    this.evidenceRetryDays = 7,
  });

  final int minResidenceDays;
  final int healthToFatLossConfirmDays;
  final int healthToFatLossMinCompletenessPercent;
  final int healthToFatLossMinBodySamples;
  final int fatLossRecoveryDowngradeDays;
  final double fatLossMaxWeeklyLossPercent;
  final int afterDowngradeReevaluateDays;
  final int fatLossToAthleteMinDays;
  final int athleteEvidenceWeeks;
  final int strengthCompletionPercent;
  final int proteinAdherencePercent;
  final int proteinEvidenceMinDaysPerWeek;

  /// When evidence is missing, retry after this many days so the engine does
  /// not present a new date every hour.
  final int evidenceRetryDays;

  factory TrackTransitionConfig.fromJson(Map<String, dynamic> json) {
    double read(String key, double fallback) {
      final value = json[key];
      return value is num ? value.toDouble() : fallback;
    }

    int readInt(String key, int fallback) =>
        read(key, fallback.toDouble()).round();

    const defaults = TrackTransitionConfig();
    return TrackTransitionConfig(
      minResidenceDays: readInt(
        'min_residence_days',
        defaults.minResidenceDays,
      ),
      healthToFatLossConfirmDays: readInt(
        'health_to_fat_loss_confirm_days',
        defaults.healthToFatLossConfirmDays,
      ),
      healthToFatLossMinCompletenessPercent: readInt(
        'health_to_fat_loss_min_completeness_percent',
        defaults.healthToFatLossMinCompletenessPercent,
      ),
      healthToFatLossMinBodySamples: readInt(
        'health_to_fat_loss_min_body_samples',
        defaults.healthToFatLossMinBodySamples,
      ),
      fatLossRecoveryDowngradeDays: readInt(
        'fat_loss_recovery_downgrade_days',
        defaults.fatLossRecoveryDowngradeDays,
      ),
      fatLossMaxWeeklyLossPercent: read(
        'fat_loss_max_weekly_loss_percent',
        defaults.fatLossMaxWeeklyLossPercent,
      ),
      afterDowngradeReevaluateDays: readInt(
        'after_downgrade_reevaluate_days',
        defaults.afterDowngradeReevaluateDays,
      ),
      fatLossToAthleteMinDays: readInt(
        'fat_loss_to_athlete_min_days',
        defaults.fatLossToAthleteMinDays,
      ),
      athleteEvidenceWeeks: readInt(
        'athlete_evidence_weeks',
        defaults.athleteEvidenceWeeks,
      ),
      strengthCompletionPercent: readInt(
        'strength_completion_percent',
        defaults.strengthCompletionPercent,
      ),
      proteinAdherencePercent: readInt(
        'protein_adherence_percent',
        defaults.proteinAdherencePercent,
      ),
      proteinEvidenceMinDaysPerWeek: readInt(
        'protein_evidence_min_days_per_week',
        defaults.proteinEvidenceMinDaysPerWeek,
      ),
      evidenceRetryDays: readInt(
        'evidence_retry_days',
        defaults.evidenceRetryDays,
      ),
    );
  }

  Map<String, dynamic> toJson() => {
    'min_residence_days': minResidenceDays,
    'health_to_fat_loss_confirm_days': healthToFatLossConfirmDays,
    'health_to_fat_loss_min_completeness_percent':
        healthToFatLossMinCompletenessPercent,
    'health_to_fat_loss_min_body_samples': healthToFatLossMinBodySamples,
    'fat_loss_recovery_downgrade_days': fatLossRecoveryDowngradeDays,
    'fat_loss_max_weekly_loss_percent': fatLossMaxWeeklyLossPercent,
    'after_downgrade_reevaluate_days': afterDowngradeReevaluateDays,
    'fat_loss_to_athlete_min_days': fatLossToAthleteMinDays,
    'athlete_evidence_weeks': athleteEvidenceWeeks,
    'strength_completion_percent': strengthCompletionPercent,
    'protein_adherence_percent': proteinAdherencePercent,
    'protein_evidence_min_days_per_week': proteinEvidenceMinDaysPerWeek,
    'evidence_retry_days': evidenceRetryDays,
  };
}
