import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos_app/features/intelligence/application/explanation_payload_builder.dart';
import 'package:lifeos_app/features/intelligence/domain/explanation.dart';
import 'package:lifeos_app/features/intelligence/domain/intelligence_engine.dart';
import 'package:lifeos_app/features/intelligence/domain/intelligence_models.dart';

final _defaultDay = DateTime(2026, 12, 8);
const _builder = ExplanationPayloadBuilder();

BodyProfile _profile({
  double weightKg = 70,
  double? bodyFatPercent,
  double? muscleMassKg,
  String activity = 'moderate',
}) => BodyProfile(
  sex: 'male',
  age: 30,
  heightCm: 175,
  weightKg: weightKg,
  bodyFatPercent: bodyFatPercent,
  muscleMassKg: muscleMassKg,
  activityLevel: activity,
);

List<DailyHealthSignal> _history({
  double exerciseMinutes = 20,
  double? weightKg = 70,
  int count = 7,
  DateTime? asOf,
}) {
  final day = asOf ?? _defaultDay;
  return [
    for (var i = count; i >= 1; i--)
      DailyHealthSignal(
        date: day.subtract(Duration(days: i)),
        steps: 7000,
        activeKcal: 260,
        exerciseMinutes: exerciseMinutes,
        sleepHours: 7.5,
        hrvMs: 70,
        restingHeartRate: 55,
        weightKg: weightKg,
      ),
  ];
}

DailyHealthSignal _today({
  double? hrvMs = 70,
  double? restingHeartRate = 55,
  double? sleepHours = 7.5,
  double? steps = 3000,
  double? exerciseMinutes = 0,
  double? intakeKcal = 900,
  double? weightKg = 70,
  double? stressScore,
  double? proteinIntakeGrams,
  double? proteinTargetGrams,
  bool? strengthTrainingPlanned,
  bool? strengthTrainingCompleted,
  bool? hardTrainingCompleted,
  DateTime? asOf,
}) => DailyHealthSignal(
  date: asOf ?? _defaultDay,
  steps: steps,
  activeKcal: 120,
  exerciseMinutes: exerciseMinutes,
  intakeKcal: intakeKcal,
  sleepHours: sleepHours,
  hrvMs: hrvMs,
  restingHeartRate: restingHeartRate,
  weightKg: weightKg,
  stressScore: stressScore,
  proteinIntakeGrams: proteinIntakeGrams,
  proteinTargetGrams: proteinTargetGrams,
  strengthTrainingPlanned: strengthTrainingPlanned,
  strengthTrainingCompleted: strengthTrainingCompleted,
  hardTrainingCompleted: hardTrainingCompleted,
);

IntelligenceReport _evaluate({
  BodyProfile? profile,
  DailyHealthSignal? today,
  List<DailyHealthSignal>? recentDays,
  DateTime? asOf,
}) {
  final day = asOf ?? _defaultDay;
  return const RuleBasedIntelligenceEngine().evaluate(
    IntelligenceInput(
      asOf: day,
      profile: profile ?? _profile(),
      today: today ?? _today(asOf: day),
      recentDays: recentDays ?? _history(asOf: day),
    ),
  );
}

void main() {
  test('恢复偏低时 tone 为 cautious，建议保留最低活动量', () {
    final report = _evaluate(
      profile: _profile(
        weightKg: 68,
        bodyFatPercent: 15,
        muscleMassKg: 32,
        activity: 'active',
      ),
      recentDays: _history(exerciseMinutes: 40),
      today: _today(hrvMs: 35, restingHeartRate: 68, sleepHours: 5.2),
    );

    final payload = _builder.build(report);
    expect(report.recovery.level, RecoveryLevel.low);
    expect(payload.tone, ExplanationTone.cautious);
    expect(payload.decisionSummary, contains('恢复偏低'));
    expect(payload.adherenceHint, contains('步'));
    expect(payload.evidence, isNotEmpty);
    expect(payload.missing, isNotEmpty);
  });

  test('完成率高且恢复良好时 tone 为 encouraging', () {
    final report = _evaluate(
      profile: _profile(
        weightKg: 68,
        bodyFatPercent: 15,
        muscleMassKg: 32,
        activity: 'active',
      ),
      recentDays: _history(exerciseMinutes: 40),
    );

    final payload = report.explanation;
    expect(payload.tone, ExplanationTone.encouraging);
    expect(payload.decisionSummary, contains('高强度'));
  });

  test('缺失体脂率时给出带数字的反事实说明', () {
    final report = _evaluate(
      profile: _profile(weightKg: 82, activity: 'light'),
      recentDays: _history(exerciseMinutes: 10),
    );

    expect(report.track.track, UserTrack.fatLoss);
    final payload = _builder.build(report);
    expect(payload.missing.first.field, 'bodyFat');
    expect(payload.counterfactual, contains('千卡'));
    expect(payload.counterfactual, contains('体脂率'));
    expect(payload.counterfactual, contains('瘦体重'));
    expect(payload.counterfactual, contains('%'));
  });

  test('休息日的结论和保底建议单独处理', () {
    final sunday = DateTime(2026, 12, 13);
    final report = _evaluate(
      profile: _profile(
        weightKg: 68,
        bodyFatPercent: 15,
        muscleMassKg: 32,
        activity: 'active',
      ),
      recentDays: _history(exerciseMinutes: 40, asOf: sunday),
      today: _today(asOf: sunday),
      asOf: sunday,
    );

    final payload = _builder.build(report);
    expect(report.weeklyPlan.today.sessionType, WeeklySessionType.rest);
    expect(payload.decisionSummary, contains('休息日'));
    expect(payload.adherenceHint, contains('步'));
  });

  test('数据齐全时不输出假的缺失或反事实', () {
    final report = _evaluate(
      profile: _profile(
        bodyFatPercent: 15,
        muscleMassKg: 32,
        activity: 'active',
      ),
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

    final payload = _builder.build(report);
    expect(report.track.track, UserTrack.athlete);
    expect(payload.missing, isEmpty);
    expect(payload.counterfactual, isNull);
    expect(payload.adherenceHint, isNotNull);
    expect(payload.tone, ExplanationTone.encouraging);
  });

  test('解释契约可以序列化成稳定 JSON', () {
    final report = _evaluate(
      profile: _profile(weightKg: 82, activity: 'light'),
      recentDays: _history(exerciseMinutes: 10),
    );
    final json = _builder.build(report).toJson();

    expect(
      json.keys,
      containsAll(<String>[
        'decision_summary',
        'evidence',
        'missing',
        'counterfactual',
        'adherence_hint',
        'tone',
      ]),
    );
    expect(json['decision_summary'], isA<String>());
    expect(json['tone'], isA<String>());
    final evidence = json['evidence'] as List<dynamic>;
    expect(evidence, isNotEmpty);
    expect(
      (evidence.first as Map<String, dynamic>).keys,
      containsAll(<String>['source', 'detail', 'confidence']),
    );
    final missing = json['missing'] as List<dynamic>;
    expect(missing, isNotEmpty);
    expect(
      (missing.first as Map<String, dynamic>).keys,
      containsAll(<String>[
        'field',
        'label',
        'impact_on_current_track',
        'confidence_gain',
        'reason',
      ]),
    );
  });
}
