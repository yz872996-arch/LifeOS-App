import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos_app/features/dashboard/data/dashboard_repository.dart';
import 'package:lifeos_app/features/dashboard/domain/overview.dart';
import 'package:lifeos_app/features/intelligence/application/overview_intelligence_adapter.dart';
import 'package:lifeos_app/features/intelligence/domain/intelligence_config.dart';
import 'package:lifeos_app/features/intelligence/domain/intelligence_engine.dart';
import 'package:lifeos_app/features/intelligence/domain/intelligence_models.dart';

final _asOf = DateTime(2026, 12, 8);

BodyProfile _profile({
  String sex = 'male',
  double age = 30,
  double heightCm = 175,
  double weightKg = 70,
  double? bodyFatPercent,
  double? muscleMassKg,
  String activity = 'moderate',
}) => BodyProfile(
  sex: sex,
  age: age,
  heightCm: heightCm,
  weightKg: weightKg,
  bodyFatPercent: bodyFatPercent,
  muscleMassKg: muscleMassKg,
  activityLevel: activity,
);

List<DailyHealthSignal> _history({
  double exerciseMinutes = 20,
  double? sleepHours = 7.5,
  double? hrvMs = 70,
  double? restingHeartRate = 55,
  double? weightKg = 70,
  double? bodyFatPercent,
  double? proteinIntakeGrams,
  double? proteinTargetGrams,
  bool? strengthTrainingPlanned,
  bool? strengthTrainingCompleted,
  bool? hardTrainingCompleted,
  int count = 7,
}) => [
  for (var i = count; i > 0; i--)
    DailyHealthSignal(
      date: _asOf.subtract(Duration(days: i)),
      steps: 7000,
      activeKcal: 260,
      exerciseMinutes: exerciseMinutes,
      sleepHours: sleepHours,
      hrvMs: hrvMs,
      restingHeartRate: restingHeartRate,
      weightKg: weightKg,
      bodyFatPercent: bodyFatPercent,
      proteinIntakeGrams: proteinIntakeGrams,
      proteinTargetGrams: proteinTargetGrams,
      strengthTrainingPlanned: strengthTrainingPlanned,
      strengthTrainingCompleted: strengthTrainingCompleted,
      hardTrainingCompleted: hardTrainingCompleted,
    ),
];

DailyHealthSignal _today({
  double? hrvMs = 70,
  double? restingHeartRate = 55,
  double? sleepHours = 7.5,
  double? steps = 3000,
  double? exerciseMinutes = 0,
  double? intakeKcal = 900,
  double? weightKg = 70,
  double? bodyFatPercent,
  double? proteinIntakeGrams,
  double? proteinTargetGrams,
  bool? strengthTrainingPlanned,
  bool? strengthTrainingCompleted,
  bool? hardTrainingCompleted,
  double? stressScore,
}) => DailyHealthSignal(
  date: _asOf,
  steps: steps,
  activeKcal: 120,
  exerciseMinutes: exerciseMinutes,
  intakeKcal: intakeKcal,
  sleepHours: sleepHours,
  hrvMs: hrvMs,
  restingHeartRate: restingHeartRate,
  weightKg: weightKg,
  bodyFatPercent: bodyFatPercent,
  proteinIntakeGrams: proteinIntakeGrams,
  proteinTargetGrams: proteinTargetGrams,
  strengthTrainingPlanned: strengthTrainingPlanned,
  strengthTrainingCompleted: strengthTrainingCompleted,
  hardTrainingCompleted: hardTrainingCompleted,
  stressScore: stressScore,
);

IntelligenceReport _evaluate({
  BodyProfile? profile,
  DailyHealthSignal? today,
  List<DailyHealthSignal>? recentDays,
  AdaptiveContext adaptiveContext = const AdaptiveContext(),
  TrackState trackState = const TrackState(),
  IntelligenceConfig config = const IntelligenceConfig(),
}) {
  return RuleBasedIntelligenceEngine(config: config).evaluate(
    IntelligenceInput(
      asOf: _asOf,
      profile: profile ?? _profile(),
      today: today ?? _today(),
      recentDays: recentDays ?? _history(),
      adaptiveContext: adaptiveContext,
      trackState: trackState,
    ),
  );
}

void main() {
  group('RuleBasedIntelligenceEngine', () {
    test('身体资料不足时走健康优先且不伪造热量目标', () {
      final report = _evaluate(
        profile: const BodyProfile(),
        today: _today(hrvMs: null, restingHeartRate: null, sleepHours: null),
        recentDays: const [],
      );

      expect(report.track.track, UserTrack.healthFirst);
      expect(report.plan.intakeTargetKcal, isNull);
      expect(report.confidence, IntelligenceConfidence.low);
      expect(report.dataGaps, isNotEmpty);
      expect(report.primaryAction, contains('身体资料'));
    });

    test('高训练量进入运动表现轨道并给出步数、锻炼与摄入目标', () {
      final report = _evaluate(
        profile: _profile(
          weightKg: 68,
          bodyFatPercent: 15,
          muscleMassKg: 32,
          activity: 'active',
        ),
        recentDays: _history(exerciseMinutes: 40),
      );

      expect(report.track.track, UserTrack.athlete);
      expect(report.plan.stepsTarget, 9000);
      expect(report.plan.exerciseMinutesTarget, 45);
      expect(report.plan.intakeTargetKcal, isNotNull);
      expect(report.plan.proteinTargetGramsMin, greaterThan(100));
    });

    test('体脂偏高且训练量普通时走减脂轨道，热量目标保守低于维持量', () {
      final report = _evaluate(
        profile: _profile(
          weightKg: 82,
          bodyFatPercent: 28,
          muscleMassKg: 31,
          activity: 'light',
        ),
        recentDays: _history(exerciseMinutes: 10),
      );

      expect(report.track.track, UserTrack.fatLoss);
      expect(report.plan.intakeTargetKcal, isNotNull);
      expect(
        report.plan.intakeTargetKcal!,
        lessThan(report.plan.maintenanceKcal!),
      );
      expect(report.plan.intensity, TrainingIntensity.moderate);
    });

    test('恢复偏低时降低训练分钟和强度，但保留活动', () {
      final report = _evaluate(
        today: _today(hrvMs: 35, restingHeartRate: 68, sleepHours: 5.2),
      );

      expect(report.recovery.level, RecoveryLevel.low);
      expect(report.plan.intensity, TrainingIntensity.recovery);
      expect(report.plan.exerciseMinutesTarget, lessThan(20));
      expect(report.primaryAction, contains('低强度'));
      expect(report.plan.stepsTarget, greaterThan(0));
    });

    test('体重偏轻时不开启热量缺口', () {
      final report = _evaluate(
        profile: _profile(
          heightCm: 180,
          weightKg: 55,
          bodyFatPercent: 10,
          activity: 'light',
        ),
        recentDays: _history(exerciseMinutes: 5),
      );

      expect(report.body.band, BodyCompositionBand.underweight);
      expect(report.track.track, UserTrack.healthFirst);
      expect(
        report.plan.intakeTargetKcal,
        closeTo(report.plan.maintenanceKcal!, 0.01),
      );
    });

    test('减脂趋势停滞时只建议 100-150 千卡微调并遵守 7 天间隔', () {
      final history = _history(weightKg: 80, exerciseMinutes: 20);
      final report = _evaluate(
        profile: _profile(
          weightKg: 80,
          bodyFatPercent: 28,
          activity: 'moderate',
        ),
        today: _today(weightKg: 80),
        recentDays: history,
        adaptiveContext: AdaptiveContext(
          previousCalorieTargetKcal: 2100,
          lastAdjustedOn: _asOf.subtract(const Duration(days: 8)),
        ),
      );

      expect(report.adjustment.recommended, isTrue);
      expect(report.adjustment.deltaKcal, inInclusiveRange(-150, -100));
      expect(
        report.adjustment.nextEligibleDate,
        _asOf.add(const Duration(days: 7)),
      );
    });

    test('距离上次调整不足 7 天时不改动热量目标', () {
      final report = _evaluate(
        profile: _profile(
          weightKg: 80,
          bodyFatPercent: 28,
          activity: 'moderate',
        ),
        today: _today(weightKg: 80),
        recentDays: _history(weightKg: 80, exerciseMinutes: 20),
        adaptiveContext: AdaptiveContext(
          previousCalorieTargetKcal: 2100,
          lastAdjustedOn: _asOf.subtract(const Duration(days: 3)),
        ),
      );

      expect(report.adjustment.recommended, isFalse);
      expect(report.adjustment.direction, AdaptationDirection.hold);
      expect(report.adjustment.explanation, contains('不足 7 天'));
    });

    test('规则 JSON 可以覆盖默认阈值', () {
      final config = IntelligenceConfig.fromJson({
        'athlete_weekly_exercise_minutes': 60,
        'adaptive_step_max_kcal': 120,
        'track_transition': {
          'health_to_fat_loss_confirm_days': 10,
          'fat_loss_to_athlete_min_days': 30,
        },
      });

      expect(config.athleteWeeklyExerciseMinutes, 60);
      expect(config.adaptiveStepMaxKcal, 120);
      expect(config.adaptationIntervalDays, 7);
      expect(config.trackTransition.healthToFatLossConfirmDays, 10);
      expect(config.trackTransition.fatLossToAthleteMinDays, 30);
    });
  });

  group('轨道切换迟滞状态机', () {
    test('健康优先升减脂时，证据够了也要等待 14 天驻留期', () {
      final report = _evaluate(
        profile: _profile(weightKg: 80, bodyFatPercent: 28, activity: 'light'),
        today: _today(weightKg: 80, bodyFatPercent: 28),
        recentDays: _history(
          count: 14,
          weightKg: 80,
          bodyFatPercent: 28,
          exerciseMinutes: 10,
        ),
        trackState: TrackState(
          currentTrack: UserTrack.healthFirst,
          enteredOn: _asOf.subtract(const Duration(days: 4)),
        ),
      );

      expect(report.trackStability.currentTrack, UserTrack.healthFirst);
      expect(report.trackStability.candidateTrack, UserTrack.fatLoss);
      expect(report.trackStability.transitioned, isFalse);
      expect(report.trackStability.daysInTrack, 5);
      expect(report.trackStability.blockers.join(), contains('还需稳定 9 天'));
    });

    test('健康优先连续 14 天身体成分和记录达标后升级减脂', () {
      final report = _evaluate(
        profile: _profile(weightKg: 80, bodyFatPercent: 28, activity: 'light'),
        today: _today(weightKg: 80, bodyFatPercent: 28),
        recentDays: _history(
          count: 14,
          weightKg: 80,
          bodyFatPercent: 28,
          exerciseMinutes: 10,
        ),
        trackState: TrackState(
          currentTrack: UserTrack.healthFirst,
          enteredOn: _asOf.subtract(const Duration(days: 13)),
        ),
      );

      expect(report.trackStability.transitioned, isTrue);
      expect(report.track.track, UserTrack.fatLoss);
      expect(report.trackStability.daysInTrack, 1);
      expect(
        report.trackStability.nextEligibleDate,
        _asOf.add(const Duration(days: 13)),
      );
    });

    test('减脂轨道连续 7 天恢复偏低时立即降级健康优先', () {
      final poorRecovery = _history(
        sleepHours: 5,
        hrvMs: 35,
        restingHeartRate: 68,
        weightKg: 80,
        bodyFatPercent: 28,
        exerciseMinutes: 10,
      );
      final report = _evaluate(
        profile: _profile(
          weightKg: 80,
          bodyFatPercent: 28,
          activity: 'moderate',
        ),
        today: _today(
          sleepHours: 5,
          hrvMs: 35,
          restingHeartRate: 68,
          weightKg: 80,
          bodyFatPercent: 28,
        ),
        recentDays: poorRecovery,
        trackState: TrackState(
          currentTrack: UserTrack.fatLoss,
          enteredOn: _asOf.subtract(const Duration(days: 2)),
        ),
      );

      expect(report.track.track, UserTrack.healthFirst);
      expect(report.trackStability.transitioned, isTrue);
      expect(report.trackStability.blockers, isEmpty);
      expect(
        report.trackStability.nextEligibleDate,
        _asOf.add(const Duration(days: 14)),
      );
    });

    test('训练量突然升高但恢复连续偏低时，安全降级优先于升级', () {
      final report = _evaluate(
        profile: _profile(weightKg: 80, bodyFatPercent: 28, activity: 'active'),
        today: _today(
          exerciseMinutes: 40,
          sleepHours: 5,
          weightKg: 80,
          bodyFatPercent: 28,
        ),
        recentDays: _history(
          exerciseMinutes: 40,
          sleepHours: 5,
          weightKg: 80,
          bodyFatPercent: 28,
        ),
        trackState: TrackState(
          currentTrack: UserTrack.fatLoss,
          enteredOn: _asOf.subtract(const Duration(days: 10)),
        ),
      );

      expect(report.trackStability.candidateTrack, UserTrack.athlete);
      expect(report.track.track, UserTrack.healthFirst);
      expect(report.trackStability.transitioned, isTrue);
      expect(report.trackStability.summary, contains('恢复信号偏低'));
    });

    test('周降幅超过 1% 时减脂轨道立即降级', () {
      final weights = [88.0, 87.2, 86.4, 85.3, 84.2, 83.1, 82.0];
      final history = [
        for (var i = 0; i < weights.length; i++)
          DailyHealthSignal(
            date: _asOf.subtract(Duration(days: weights.length - i)),
            steps: 7000,
            exerciseMinutes: 10,
            sleepHours: 7.5,
            hrvMs: 70,
            restingHeartRate: 55,
            weightKg: weights[i],
          ),
      ];
      final report = _evaluate(
        profile: _profile(
          weightKg: 80,
          bodyFatPercent: 28,
          activity: 'moderate',
        ),
        today: _today(weightKg: 80, bodyFatPercent: 28),
        recentDays: history,
        trackState: TrackState(
          currentTrack: UserTrack.fatLoss,
          enteredOn: _asOf.subtract(const Duration(days: 10)),
        ),
      );

      expect(report.track.track, UserTrack.healthFirst);
      expect(report.trackStability.transitioned, isTrue);
      expect(report.trackStability.summary, contains('周体重降幅'));
    });

    test('减脂升运动表现缺少抗阻或蛋白质证据时被明确卡住', () {
      final report = _evaluate(
        profile: _profile(weightKg: 80, bodyFatPercent: 28, activity: 'active'),
        today: _today(weightKg: 80, exerciseMinutes: 40),
        recentDays: _history(count: 21, weightKg: 80, exerciseMinutes: 40),
        trackState: TrackState(
          currentTrack: UserTrack.fatLoss,
          enteredOn: _asOf.subtract(const Duration(days: 20)),
        ),
      );

      expect(report.track.track, UserTrack.fatLoss);
      expect(report.trackStability.candidateTrack, UserTrack.athlete);
      expect(
        report.trackStability.blockers.join(),
        contains('抗阻第 1 周缺少训练计划记录'),
      );
      expect(report.trackStability.blockers.join(), contains('蛋白质第 1 周有效记录'));
    });

    test('减脂升运动表现满足 3 周抗阻和蛋白质证据后升级', () {
      final report = _evaluate(
        profile: _profile(weightKg: 80, bodyFatPercent: 28, activity: 'active'),
        today: _today(
          weightKg: 80,
          exerciseMinutes: 40,
          strengthTrainingPlanned: true,
          strengthTrainingCompleted: true,
          proteinIntakeGrams: 140,
          proteinTargetGrams: 120,
        ),
        recentDays: _history(
          count: 21,
          weightKg: 80,
          exerciseMinutes: 40,
          strengthTrainingPlanned: true,
          strengthTrainingCompleted: true,
          proteinIntakeGrams: 140,
          proteinTargetGrams: 120,
        ),
        trackState: TrackState(
          currentTrack: UserTrack.fatLoss,
          enteredOn: _asOf.subtract(const Duration(days: 20)),
        ),
      );

      expect(report.track.track, UserTrack.athlete);
      expect(report.trackStability.transitioned, isTrue);
      expect(report.trackStability.blockers, isEmpty);
      expect(
        report.trackStability.nextEligibleDate,
        _asOf.add(const Duration(days: 20)),
      );
    });

    test('减脂升运动表现还差 2 天时给出明确驻留期提示', () {
      final report = _evaluate(
        profile: _profile(weightKg: 80, bodyFatPercent: 28, activity: 'active'),
        today: _today(
          weightKg: 80,
          exerciseMinutes: 40,
          strengthTrainingPlanned: true,
          strengthTrainingCompleted: true,
          proteinIntakeGrams: 140,
          proteinTargetGrams: 120,
        ),
        recentDays: _history(
          count: 21,
          weightKg: 80,
          exerciseMinutes: 40,
          strengthTrainingPlanned: true,
          strengthTrainingCompleted: true,
          proteinIntakeGrams: 140,
          proteinTargetGrams: 120,
        ),
        trackState: TrackState(
          currentTrack: UserTrack.fatLoss,
          enteredOn: _asOf.subtract(const Duration(days: 18)),
        ),
      );

      expect(report.track.track, UserTrack.fatLoss);
      expect(report.trackStability.daysInTrack, 19);
      expect(report.trackStability.blockers.join(), contains('还需稳定 2 天'));
      expect(
        report.trackStability.nextEligibleDate,
        _asOf.add(const Duration(days: 2)),
      );
    });

    test('轨道状态和稳定性输出可序列化保存', () {
      final state = TrackState.fromJson({
        'current_track': 'fatLoss',
        'entered_on': '2026-12-01',
      });
      expect(state.currentTrack, UserTrack.fatLoss);
      expect(state.enteredOn, DateTime(2026, 12, 1));

      final report = _evaluate(trackState: state);
      final json = report.trackStability.toJson();
      expect(json['current_track'], 'fatLoss');
      expect(json['days_in_track'], 8);
      expect(json['next_eligible_date'], isA<String>());
    });
  });

  group('周训练模板', () {
    BodyProfile athleteProfile() => _profile(
      weightKg: 68,
      bodyFatPercent: 15,
      muscleMassKg: 32,
      activity: 'active',
    );

    BodyProfile fatLossProfile() => _profile(
      weightKg: 82,
      bodyFatPercent: 28,
      muscleMassKg: 31,
      activity: 'light',
    );

    test('运动表现轨道每周只有 1 个高强度日，并保留恢复日', () {
      final report = _evaluate(
        profile: athleteProfile(),
        recentDays: _history(exerciseMinutes: 40),
      );

      expect(report.track.track, UserTrack.athlete);
      expect(
        report.weeklyPlan.days.where((day) => day.isHardDay),
        hasLength(1),
      );
      expect(
        report.weeklyPlan.days.where((day) => day.isRecoveryDay),
        isNotEmpty,
      );
      expect(
        report.weeklyPlan.today.sessionType,
        WeeklySessionType.highIntensity,
      );
      expect(report.weeklyPlan.today.hardGatePassed, isTrue);
      expect(report.plan.intensity, TrainingIntensity.high);
      expect(
        report.plan.exerciseMinutesTarget,
        report.weeklyPlan.today.minutes,
      );
    });

    test('低 readiness 时高强度日降级但槽位保留', () {
      final report = _evaluate(
        profile: athleteProfile(),
        today: _today(hrvMs: 35, restingHeartRate: 68, sleepHours: 5.2),
        recentDays: _history(exerciseMinutes: 40),
      );

      expect(report.recovery.level, RecoveryLevel.low);
      expect(
        report.weeklyPlan.today.sessionType,
        WeeklySessionType.highIntensity,
      );
      expect(report.weeklyPlan.today.hardGatePassed, isFalse);
      expect(report.weeklyPlan.today.intensity, isNot(TrainingIntensity.high));
      expect(report.weeklyPlan.today.minutes, lessThan(45));
      expect(report.plan.intensity, report.weeklyPlan.today.intensity);
      expect(
        report.plan.exerciseMinutesTarget,
        report.weeklyPlan.today.minutes,
      );
      expect(
        report.weeklyPlan.days.where((day) => day.isHardDay),
        hasLength(1),
      );
    });

    test('连续 3 天硬训练后今天强制恢复', () {
      final report = _evaluate(
        profile: athleteProfile(),
        recentDays: _history(
          exerciseMinutes: 40,
          hardTrainingCompleted: true,
          count: 5,
        ),
      );

      expect(report.weeklyPlan.today.sessionType, WeeklySessionType.recovery);
      expect(report.weeklyPlan.today.note, contains('连续'));
      expect(report.weeklyPlan.today.isRecoveryDay, isTrue);
      expect(report.plan.exerciseMinutesTarget, lessThan(45));
      expect(report.plan.intensity, TrainingIntensity.recovery);
    });

    test('抗阻上下肢分化，同一肌群至少间隔 48 小时', () {
      final report = _evaluate(
        profile: athleteProfile(),
        recentDays: _history(exerciseMinutes: 40),
      );

      final resistance = report.weeklyPlan.days
          .where((day) => day.sessionType.isResistance)
          .toList();
      expect(resistance, isNotEmpty);
      expect(
        resistance.map((day) => day.sessionType).toSet(),
        containsAll(<WeeklySessionType>[
          WeeklySessionType.resistanceLower,
          WeeklySessionType.resistanceUpper,
        ]),
      );
      for (var i = 0; i < resistance.length; i++) {
        for (var j = i + 1; j < resistance.length; j++) {
          if (resistance[i].sessionType != resistance[j].sessionType) {
            continue;
          }
          expect(
            resistance[j].date.difference(resistance[i].date).inDays,
            greaterThanOrEqualTo(2),
          );
        }
      }
    });

    test('减脂低 readiness 只降强度，不改变有氧与抗阻结构', () {
      final report = _evaluate(
        profile: fatLossProfile(),
        today: _today(hrvMs: 35, restingHeartRate: 68, sleepHours: 5.2),
        recentDays: _history(exerciseMinutes: 10),
      );

      expect(report.track.track, UserTrack.fatLoss);
      expect(
        report.weeklyPlan.days.where((day) => day.sessionType.isCardio).length,
        3,
      );
      expect(
        report.weeklyPlan.days
            .where((day) => day.sessionType.isResistance)
            .length,
        2,
      );
      expect(
        report.weeklyPlan.today.sessionType,
        WeeklySessionType.resistanceUpper,
      );
      expect(report.plan.intensity, TrainingIntensity.low);
      expect(report.weeklyPlan.today.minutes, lessThan(30));
    });

    test('周计划可以序列化成稳定的 JSON 合同', () {
      final report = _evaluate(
        profile: athleteProfile(),
        recentDays: _history(exerciseMinutes: 40),
      );

      final json = report.weeklyPlan.toJson();
      expect(json['template_id'], 'athlete_v1');
      expect(json['week_start'], '2026-12-07');
      expect(json['remaining_hard_days'], 1);
      expect(json['today'], isA<Map<String, dynamic>>());
      expect(json['days'], hasLength(7));
      expect(
        (json['today'] as Map<String, dynamic>)['hard_gate_passed'],
        isTrue,
      );
    });
  });

  group('蛋白质目标兜底', () {
    test('没有体脂率时使用体重兜底并显式标注来源', () {
      final report = _evaluate(
        profile: _profile(weightKg: 68, activity: 'active'),
        recentDays: _history(exerciseMinutes: 40),
      );

      final protein = report.plan.protein;
      expect(protein.isAvailable, isTrue);
      expect(protein.precision, ProteinPrecision.medium);
      expect(protein.basis, contains('体重兜底'));
      expect(protein.basis, contains('1.6–2.2'));
      expect(protein.upgradeHint, contains('体脂率'));
      expect(protein.upgradeHint, contains('15%'));
      expect(protein.minGrams, closeTo(68 * 1.6, 0.01));
      expect(protein.maxGrams, closeTo(68 * 2.2, 0.01));
      expect(report.secondaryActions.join(), contains('体重兜底'));
    });

    test('有体脂率时切换到瘦体重基准', () {
      final report = _evaluate(
        profile: _profile(weightKg: 68, bodyFatPercent: 15, activity: 'active'),
        recentDays: _history(exerciseMinutes: 40),
      );

      final protein = report.plan.protein;
      final leanMass = 68 * 0.85;
      expect(protein.precision, ProteinPrecision.high);
      expect(protein.basis, contains('瘦体重'));
      expect(protein.minGrams, closeTo(leanMass * 2.0, 0.01));
      expect(protein.maxGrams, closeTo(leanMass * 2.6, 0.01));
      expect(protein.upgradeHint, contains('肌肉量'));
      expect(report.plan.proteinTargetGramsMin, protein.minGrams);
    });

    test('缺少体重时不虚构蛋白质目标', () {
      final report = _evaluate(profile: _profile(weightKg: 0));

      final protein = report.plan.protein;
      expect(protein.isAvailable, isFalse);
      expect(protein.minGrams, isNull);
      expect(protein.maxGrams, isNull);
      expect(protein.precision, ProteinPrecision.unknown);
      expect(protein.basis, contains('缺少体重'));
    });

    test('蛋白质目标可以序列化成 JSON 合同', () {
      final report = _evaluate(
        profile: _profile(weightKg: 68, bodyFatPercent: 15, activity: 'active'),
        recentDays: _history(exerciseMinutes: 40),
      );

      final json = report.plan.protein.toJson();
      final target = json['protein_target'] as Map<String, dynamic>;
      expect(target['min'], isA<int>());
      expect(target['max'], isA<int>());
      expect(target['unit'], 'g');
      expect(json['protein_basis'], contains('瘦体重'));
      expect(json['protein_precision'], 'high');
      expect(json['protein_upgrade_hint'], isNotEmpty);
    });
  });

  group('数据缺口价值排序', () {
    test('同一缺失字段在不同轨道排序不同', () {
      final athlete = _evaluate(
        profile: _profile(weightKg: 68, activity: 'active'),
        recentDays: _history(exerciseMinutes: 40),
      );
      expect(athlete.track.track, UserTrack.athlete);
      expect(athlete.dataValueRanking.items.first.field, 'muscleMass');
      expect(athlete.dataValueRanking.items.first.reason, contains('运动表现'));
      expect(athlete.dataValueRanking.items.first.confidenceGainPercent, 14);

      final fatLoss = _evaluate(
        profile: _profile(weightKg: 82, activity: 'light'),
        recentDays: _history(exerciseMinutes: 10),
      );
      expect(fatLoss.track.track, UserTrack.fatLoss);
      expect(fatLoss.dataValueRanking.items.first.field, 'bodyFat');
      expect(fatLoss.dataValueRanking.items.first.reason, contains('减脂'));
      expect(fatLoss.dataValueRanking.items.first.confidenceGainPercent, 18);
    });

    test('缺口按置信度增益排序并映射影响等级', () {
      final report = _evaluate(
        profile: _profile(weightKg: 68, activity: 'active'),
        recentDays: _history(exerciseMinutes: 40),
      );

      final items = report.dataValueRanking.items;
      expect(items, isNotEmpty);
      for (var i = 1; i < items.length; i++) {
        expect(
          items[i - 1].confidenceGainPercent,
          greaterThanOrEqualTo(items[i].confidenceGainPercent),
        );
      }
      final bodyFat = items.firstWhere((item) => item.field == 'bodyFat');
      expect(bodyFat.impact, DataGapImpact.high);
      final strength = items.firstWhere(
        (item) => item.field == 'strengthTraining',
      );
      expect(strength.impact, DataGapImpact.low);
      expect(report.dataValueRanking.summary, contains('运动表现'));
      expect(report.secondaryActions.join(), contains('补全'));
    });

    test('数据齐全时不虚构缺口', () {
      final report = _evaluate(
        profile: _profile(bodyFatPercent: 15, muscleMassKg: 32),
        recentDays: _history(exerciseMinutes: 40),
        today: _today(
          stressScore: 40,
          proteinIntakeGrams: 120,
          proteinTargetGrams: 110,
          strengthTrainingPlanned: true,
          strengthTrainingCompleted: true,
          hardTrainingCompleted: true,
        ),
      );

      expect(report.track.track, UserTrack.athlete);
      expect(report.dataValueRanking.items, isEmpty);
      expect(report.dataValueRanking.summary, contains('齐全'));
    });

    test('缺口排序可序列化成 JSON 合同', () {
      final report = _evaluate(
        profile: _profile(weightKg: 68, activity: 'active'),
        recentDays: _history(exerciseMinutes: 40),
      );

      final json = report.dataValueRanking.toJson();
      final fields = json['missing_fields'] as List<dynamic>;
      expect(fields, isNotEmpty);
      final first = fields.first as Map<String, dynamic>;
      expect(first['field'], 'muscleMass');
      expect(first['impact_on_current_track'], 'high');
      expect(first['confidence_gain'], '+14%');
      expect(first['reason'], contains('运动表现'));
    });
  });

  group('OverviewIntelligenceAdapter', () {
    test('把现有概览和用户目标映射到同一输入契约', () {
      final overview = Overview.fromJson({
        'date': '2026-12-08',
        'is_today': true,
        'energy': {
          'steps': 8200,
          'exercise_minutes': 30,
          'activity_burn_kcal': 360,
          'intake': 1200,
          'target_kcal': 2100,
          'activity_burn_target_kcal': 400,
        },
        'sleep': {'hours': 7.2},
        'metrics': [
          {'key': 'hrv', 'label': 'HRV', 'value': 72, 'unit': 'ms'},
          {'key': 'resting_hr', 'label': '静息心率', 'value': 55, 'unit': 'bpm'},
          {'key': 'weight_kg', 'label': '体重', 'value': 70, 'unit': 'kg'},
        ],
      });
      final goals = UserGoals(
        burnTargetKcal: 500,
        waterTargetMl: 2000,
        sex: 'male',
        age: 30,
        heightCm: 175,
        weightKg: 70,
        activity: 'moderate',
        bmr: 1650,
        profileReady: true,
      );

      final report = const OverviewIntelligenceAdapter().evaluate(
        overview: overview,
        goals: goals,
        recentDays: const [],
        now: _asOf,
      );

      expect(report.track.track, UserTrack.healthFirst);
      expect(report.plan.basalKcal, 1650);
      expect(report.plan.activeBurnTargetKcal, 400);
      expect(report.recovery.hrvRatio, isNull);
      expect(report.recovery.sleepHours, 7.2);
    });

    test('映射高强度训练完成证据', () {
      final overview = Overview.fromJson({
        'date': '2026-12-08',
        'is_today': true,
        'energy': {
          'steps': 8200,
          'exercise_minutes': 30,
          'activity_burn_kcal': 360,
          'intake': 1200,
          'target_kcal': 2100,
          'activity_burn_target_kcal': 400,
        },
        'metrics': [
          {
            'key': 'hard_training_completed',
            'label': '高强度训练',
            'value': 1,
            'unit': '',
          },
        ],
      });

      final signal = const OverviewIntelligenceAdapter().signalFromOverview(
        overview,
      );
      expect(signal.hardTrainingCompleted, isTrue);
    });
  });
}
