/// Shared input and output models for the LifeOS decision engine.
///
/// The engine is intentionally independent from Flutter widgets so the same
/// rules can later run in a background isolate or on the server.
enum IntelligenceConfidence {
  low('低'),
  medium('中'),
  high('高');

  const IntelligenceConfidence(this.label);

  final String label;
}

enum BodyCompositionBand {
  underweight('偏轻'),
  balanced('均衡'),
  overweight('偏高'),
  obese('明显偏高'),
  unknown('未知');

  const BodyCompositionBand(this.label);

  final String label;
}

enum RecoveryLevel {
  low('恢复偏低'),
  moderate('恢复一般'),
  good('恢复良好'),
  unknown('恢复未知');

  const RecoveryLevel(this.label);

  final String label;
}

enum BehaviorPattern {
  consistent('节奏稳定'),
  inconsistent('节奏波动'),
  atRisk('需要轻量启动'),
  unknown('记录不足');

  const BehaviorPattern(this.label);

  final String label;
}

enum UserTrack {
  athlete('运动表现'),
  fatLoss('减脂主导'),
  healthFirst('健康优先');

  const UserTrack(this.label);

  final String label;
}

enum TrainingIntensity {
  recovery('恢复活动'),
  low('低强度'),
  moderate('中等强度'),
  high('较高强度');

  const TrainingIntensity(this.label);

  final String label;
}

enum WeeklySessionType {
  highIntensity('高强度'),
  moderateCardio('中等有氧'),
  lowCardio('低强度有氧'),
  resistanceLower('下肢抗阻'),
  resistanceUpper('上肢抗阻'),
  mobility('活动度'),
  recovery('恢复活动'),
  rest('完全休息');

  const WeeklySessionType(this.label);

  final String label;

  bool get isHard => this == WeeklySessionType.highIntensity;

  bool get isRecovery =>
      this == WeeklySessionType.mobility ||
      this == WeeklySessionType.recovery ||
      this == WeeklySessionType.rest;

  bool get isResistance =>
      this == WeeklySessionType.resistanceLower ||
      this == WeeklySessionType.resistanceUpper;

  bool get isCardio =>
      this == WeeklySessionType.highIntensity ||
      this == WeeklySessionType.moderateCardio ||
      this == WeeklySessionType.lowCardio;
}

enum AdaptationDirection {
  hold('维持'),
  increaseCalories('上调热量'),
  decreaseCalories('下调热量');

  const AdaptationDirection(this.label);

  final String label;
}

/// Static profile supplied by the user.
class BodyProfile {
  const BodyProfile({
    this.sex = '',
    this.age = 0,
    this.heightCm = 0,
    this.weightKg = 0,
    this.bodyFatPercent,
    this.muscleMassKg,
    this.activityLevel = 'sedentary',
    this.basalKcalOverride,
  });

  final String sex;
  final double age;
  final double heightCm;
  final double weightKg;
  final double? bodyFatPercent;
  final double? muscleMassKg;
  final String activityLevel;
  final double? basalKcalOverride;

  bool get hasCoreData =>
      age > 0 && heightCm > 0 && weightKg > 0 && sex.trim().isNotEmpty;

  bool get hasCompositionData =>
      (bodyFatPercent != null && bodyFatPercent! > 0) ||
      (muscleMassKg != null && muscleMassKg! > 0);

  double? get bmi {
    if (heightCm <= 0 || weightKg <= 0) return null;
    final heightM = heightCm / 100;
    return weightKg / (heightM * heightM);
  }
}

/// One day of measured health and activity signals.
///
/// Null means the source did not provide the value. A real zero should only be
/// used when the source confirmed that zero happened.
class DailyHealthSignal {
  const DailyHealthSignal({
    required this.date,
    this.steps,
    this.activeKcal,
    this.exerciseMinutes,
    this.intakeKcal,
    this.sleepHours,
    this.hrvMs,
    this.restingHeartRate,
    this.weightKg,
    this.bodyFatPercent,
    this.stressScore,
    this.proteinIntakeGrams,
    this.proteinTargetGrams,
    this.strengthTrainingPlanned,
    this.strengthTrainingCompleted,
    this.hardTrainingCompleted,
  });

  final DateTime date;
  final double? steps;
  final double? activeKcal;
  final double? exerciseMinutes;
  final double? intakeKcal;
  final double? sleepHours;
  final double? hrvMs;
  final double? restingHeartRate;
  final double? weightKg;
  final double? bodyFatPercent;
  final double? stressScore;
  final double? proteinIntakeGrams;
  final double? proteinTargetGrams;

  /// Null means there was no resistance-training plan for that day.
  final bool? strengthTrainingPlanned;

  /// Null means completion was not measured.
  final bool? strengthTrainingCompleted;

  /// Explicit hard-session evidence used for weekly recovery scheduling.
  final bool? hardTrainingCompleted;

  bool get hasActivityData =>
      steps != null || activeKcal != null || exerciseMinutes != null;

  bool get hasRecoveryData =>
      sleepHours != null ||
      hrvMs != null ||
      restingHeartRate != null ||
      stressScore != null;

  bool get hasAnyData =>
      hasActivityData ||
      hasRecoveryData ||
      intakeKcal != null ||
      weightKg != null ||
      bodyFatPercent != null ||
      proteinIntakeGrams != null ||
      proteinTargetGrams != null ||
      strengthTrainingPlanned != null ||
      strengthTrainingCompleted != null ||
      hardTrainingCompleted != null;
}

/// Targets already known to the app, used only for event-driven adjustments.
class AdaptiveContext {
  const AdaptiveContext({
    this.previousCalorieTargetKcal,
    this.previousActiveBurnTargetKcal,
    this.lastAdjustedOn,
  });

  final double? previousCalorieTargetKcal;
  final double? previousActiveBurnTargetKcal;
  final DateTime? lastAdjustedOn;
}

/// Persisted track state used by the hysteresis state machine.
class TrackState {
  const TrackState({this.currentTrack, this.enteredOn});

  final UserTrack? currentTrack;
  final DateTime? enteredOn;

  factory TrackState.fromJson(Map<String, dynamic> json) {
    final rawTrack = (json['current_track'] ?? '').toString().trim();
    UserTrack? track;
    for (final candidate in UserTrack.values) {
      if (candidate.name == rawTrack) {
        track = candidate;
        break;
      }
    }
    final rawEnteredOn = (json['entered_on'] ?? '').toString().trim();
    final enteredOn = DateTime.tryParse(rawEnteredOn);
    return TrackState(
      currentTrack: track,
      enteredOn: enteredOn == null
          ? null
          : DateTime(enteredOn.year, enteredOn.month, enteredOn.day),
    );
  }

  Map<String, dynamic> toJson() => {
    'current_track': currentTrack?.name,
    'entered_on': _formatDay(enteredOn),
  };
}

class IntelligenceInput {
  IntelligenceInput({
    required this.asOf,
    required this.profile,
    required this.today,
    List<DailyHealthSignal> recentDays = const [],
    this.adaptiveContext = const AdaptiveContext(),
    this.trackState = const TrackState(),
  }) : recentDays = List.unmodifiable(recentDays);

  final DateTime asOf;
  final BodyProfile profile;
  final DailyHealthSignal today;

  /// Previous days. The engine uses 7 for daily decisions and up to 28 for
  /// track-transition evidence.
  final List<DailyHealthSignal> recentDays;
  final AdaptiveContext adaptiveContext;
  final TrackState trackState;
}

class EngineEvidence {
  const EngineEvidence({
    required this.source,
    required this.detail,
    this.confidence = IntelligenceConfidence.medium,
  });

  final String source;
  final String detail;
  final IntelligenceConfidence confidence;

  Map<String, dynamic> toJson() => {
    'source': source,
    'detail': detail,
    'confidence': confidence.name,
  };
}

class BodyAssessment {
  const BodyAssessment({
    required this.band,
    required this.confidence,
    required this.summary,
    required this.evidence,
    required this.missingSignals,
    this.bmi,
    this.bodyFatPercent,
    this.muscleMassKg,
  });

  final BodyCompositionBand band;
  final IntelligenceConfidence confidence;
  final String summary;
  final List<EngineEvidence> evidence;
  final List<String> missingSignals;
  final double? bmi;
  final double? bodyFatPercent;
  final double? muscleMassKg;
}

class RecoveryAssessment {
  const RecoveryAssessment({
    required this.level,
    required this.score,
    required this.confidence,
    required this.summary,
    required this.reasons,
    this.sleepHours,
    this.hrvRatio,
    this.restingHeartRateDelta,
    this.stressScore,
  });

  /// 0-100. Missing signals do not reduce the score; they lower confidence.
  final int score;
  final RecoveryLevel level;
  final IntelligenceConfidence confidence;
  final String summary;
  final List<String> reasons;
  final double? sleepHours;
  final double? hrvRatio;
  final double? restingHeartRateDelta;
  final double? stressScore;
}

class BehaviorAssessment {
  const BehaviorAssessment({
    required this.pattern,
    required this.recordedDays,
    required this.activeDays,
    required this.consistencyPercent,
    required this.weeklyExerciseMinutes,
    required this.confidence,
    required this.summary,
  });

  final BehaviorPattern pattern;
  final int recordedDays;
  final int activeDays;
  final int consistencyPercent;
  final double weeklyExerciseMinutes;
  final IntelligenceConfidence confidence;
  final String summary;
}

class TrackDecision {
  const TrackDecision({
    required this.track,
    required this.confidence,
    required this.summary,
    required this.reasons,
  });

  final UserTrack track;
  final IntelligenceConfidence confidence;
  final String summary;
  final List<String> reasons;
}

class TrackStability {
  const TrackStability({
    required this.currentTrack,
    required this.candidateTrack,
    required this.transitioned,
    required this.daysInTrack,
    required this.nextEligibleDate,
    required this.blockers,
    required this.summary,
  });

  /// Effective track after hysteresis has been applied.
  final UserTrack currentTrack;

  /// Track suggested by the latest measurements before hysteresis.
  final UserTrack candidateTrack;
  final bool transitioned;

  /// Includes the current calendar day.
  final int daysInTrack;
  final DateTime nextEligibleDate;
  final List<String> blockers;
  final String summary;

  Map<String, dynamic> toJson() => {
    'current_track': currentTrack.name,
    'candidate_track': candidateTrack.name,
    'transitioned': transitioned,
    'days_in_track': daysInTrack,
    'next_eligible_date': _formatDay(nextEligibleDate),
    'blockers': blockers,
    'summary': summary,
  };
}

enum ProteinPrecision {
  high('高'),
  medium('中'),
  low('低'),
  unknown('未知');

  const ProteinPrecision(this.label);

  final String label;
}

/// Protein range plus the basis it was derived from.
///
/// The basis is explicit so the AI layer can say "this is a body-weight
/// fallback" instead of presenting an estimate as a measured prescription.
class ProteinTarget {
  const ProteinTarget({
    this.minGrams,
    this.maxGrams,
    required this.basis,
    required this.precision,
    required this.upgradeHint,
  });

  final double? minGrams;
  final double? maxGrams;
  final String basis;
  final ProteinPrecision precision;
  final String upgradeHint;

  bool get isAvailable => minGrams != null && maxGrams != null;

  Map<String, dynamic> toJson() => {
    'protein_target': isAvailable
        ? {'min': minGrams!.round(), 'max': maxGrams!.round(), 'unit': 'g'}
        : null,
    'protein_basis': basis,
    'protein_precision': precision.name,
    'protein_upgrade_hint': upgradeHint,
  };
}

class DailyMovementPlan {
  const DailyMovementPlan({
    required this.stepsTarget,
    required this.exerciseMinutesTarget,
    required this.intensity,
    required this.activeBurnTargetKcal,
    required this.protein,
    required this.summary,
    required this.notes,
    this.basalKcal,
    this.maintenanceKcal,
    this.intakeTargetKcal,
  });

  final int stepsTarget;
  final int exerciseMinutesTarget;
  final TrainingIntensity intensity;
  final double activeBurnTargetKcal;
  final String summary;
  final List<String> notes;
  final double? basalKcal;
  final double? maintenanceKcal;
  final double? intakeTargetKcal;
  final ProteinTarget protein;

  double? get proteinTargetGramsMin => protein.minGrams;
  double? get proteinTargetGramsMax => protein.maxGrams;
}

class WeeklyDayPlan {
  const WeeklyDayPlan({
    required this.date,
    required this.sessionType,
    required this.intensity,
    required this.minutes,
    required this.isRecoveryDay,
    required this.isToday,
    required this.note,
    this.hardGatePassed,
  });

  final DateTime date;
  final WeeklySessionType sessionType;
  final TrainingIntensity intensity;
  final int minutes;
  final bool isRecoveryDay;
  final bool isToday;
  final String note;

  /// Null for non-hard days. False means the slot exists but readiness or
  /// spacing forced a lower-intensity execution.
  final bool? hardGatePassed;

  bool get isHardDay => sessionType.isHard;
}

class WeeklyTrainingPlan {
  const WeeklyTrainingPlan({
    required this.templateId,
    required this.weekStart,
    required this.days,
    required this.today,
    required this.remainingHardDays,
    required this.nextRecoveryDay,
    required this.summary,
  });

  final String templateId;
  final DateTime weekStart;
  final List<WeeklyDayPlan> days;
  final WeeklyDayPlan today;
  final int remainingHardDays;
  final DateTime? nextRecoveryDay;
  final String summary;

  Map<String, dynamic> toJson() => {
    'template_id': templateId,
    'week_start': _formatDay(weekStart),
    'remaining_hard_days': remainingHardDays,
    'next_recovery_day': _formatDay(nextRecoveryDay),
    'today': {
      'date': _formatDay(today.date),
      'session_type': today.sessionType.name,
      'intensity': today.intensity.name,
      'minutes': today.minutes,
      'is_recovery_day': today.isRecoveryDay,
      'hard_gate_passed': today.hardGatePassed,
      'note': today.note,
    },
    'days': [
      for (final day in days)
        {
          'date': _formatDay(day.date),
          'session_type': day.sessionType.name,
          'intensity': day.intensity.name,
          'minutes': day.minutes,
          'is_recovery_day': day.isRecoveryDay,
          'is_today': day.isToday,
          'hard_gate_passed': day.hardGatePassed,
          'note': day.note,
        },
    ],
  };
}

enum DataGapImpact {
  high('高'),
  medium('中'),
  low('低');

  const DataGapImpact(this.label);

  final String label;
}

/// One missing input, scored by how much it matters for the current track.
///
/// [confidenceGainPercent] is a deterministic estimate of how much the
/// decision confidence could improve once the field is supplied.
class DataGapItem {
  const DataGapItem({
    required this.field,
    required this.label,
    required this.impact,
    required this.confidenceGainPercent,
    required this.reason,
  });

  final String field;
  final String label;
  final DataGapImpact impact;
  final int confidenceGainPercent;
  final String reason;

  Map<String, dynamic> toJson() => {
    'field': field,
    'label': label,
    'impact_on_current_track': impact.name,
    'confidence_gain': '+$confidenceGainPercent%',
    'reason': reason,
  };
}

/// Missing fields ordered by their impact on the current track, not by
/// generic field importance. The same gap can rank differently per track.
class DataValueRanking {
  const DataValueRanking({required this.items, required this.summary});

  final List<DataGapItem> items;
  final String summary;

  bool get isEmpty => items.isEmpty;
  bool get isNotEmpty => items.isNotEmpty;

  Map<String, dynamic> toJson() => {
    'missing_fields': [for (final item in items) item.toJson()],
    'summary': summary,
  };
}

class AdaptiveAdjustment {
  const AdaptiveAdjustment({
    required this.direction,
    required this.recommended,
    required this.explanation,
    required this.nextEligibleDate,
    this.deltaKcal,
    this.proposedCalorieTargetKcal,
    this.weeklyWeightChangePercent,
  });

  final AdaptationDirection direction;
  final bool recommended;
  final String explanation;
  final DateTime nextEligibleDate;
  final int? deltaKcal;
  final double? proposedCalorieTargetKcal;
  final double? weeklyWeightChangePercent;
}

class IntelligenceReport {
  const IntelligenceReport({
    required this.generatedAt,
    required this.confidence,
    required this.body,
    required this.recovery,
    required this.behavior,
    required this.track,
    required this.trackStability,
    required this.weeklyPlan,
    required this.dataValueRanking,
    required this.plan,
    required this.adjustment,
    required this.summary,
    required this.primaryAction,
    required this.secondaryActions,
    required this.evidence,
    required this.dataGaps,
  });

  final DateTime generatedAt;
  final IntelligenceConfidence confidence;
  final BodyAssessment body;
  final RecoveryAssessment recovery;
  final BehaviorAssessment behavior;
  final TrackDecision track;
  final TrackStability trackStability;
  final WeeklyTrainingPlan weeklyPlan;
  final DataValueRanking dataValueRanking;
  final DailyMovementPlan plan;
  final AdaptiveAdjustment adjustment;
  final String summary;
  final String primaryAction;
  final List<String> secondaryActions;
  final List<EngineEvidence> evidence;
  final List<String> dataGaps;
}

String? _formatDay(DateTime? value) {
  if (value == null) return null;
  return '${value.year.toString().padLeft(4, '0')}-'
      '${value.month.toString().padLeft(2, '0')}-'
      '${value.day.toString().padLeft(2, '0')}';
}
