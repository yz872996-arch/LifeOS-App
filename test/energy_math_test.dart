import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos_app/features/dashboard/domain/energy_math.dart';
import 'package:lifeos_app/features/dashboard/domain/overview.dart';
import 'package:lifeos_app/features/dashboard/presentation/greeting.dart';

Overview _overview({
  double intake = 0,
  double burned = 0,
  double? bmr,
  double steps = 0,
  double stepsBurn = 0,
  double exerciseMinutes = 0,
  double exerciseBurn = 0,
  double activityBurn = 0,
  double workoutBurned = 0,
}) => Overview.fromJson({
  'date': '2026-12-06',
  'is_today': true,
  'energy': {
    'intake': intake,
    'burned': burned,
    'bmr': bmr,
    'steps': steps,
    'steps_burn_kcal': stepsBurn,
    'exercise_minutes': exerciseMinutes,
    'exercise_burn_kcal': exerciseBurn,
    'activity_burn_kcal': activityBurn,
    'workout_burned': workoutBurned,
  },
});

void main() {
  group('smartGreeting', () {
    test('按小时切换问候语', () {
      DateTime at(int hour) => DateTime(2026, 12, 6, hour);
      expect(smartGreeting(at(6)), '早上好');
      expect(smartGreeting(at(11)), '中午好');
      expect(smartGreeting(at(15)), '晚上好');
      expect(smartGreeting(at(23)), '夜深了');
      expect(smartGreeting(at(0)), '夜深了');
      expect(smartGreeting(at(3)), '凌晨时分');
    });
  });

  group('estimateStepBurnKcal', () {
    test('按身高估步幅、按体重估能耗', () {
      final kcal = estimateStepBurnKcal(
        steps: 10000,
        heightCm: 175,
        weightKg: 70,
      );
      expect(kcal, isNotNull);
      expect(kcal!, closeTo(254.2, 0.5));
    });

    test('缺身体数据时不瞎算', () {
      expect(
        estimateStepBurnKcal(steps: 10000, heightCm: 0, weightKg: 70),
        isNull,
      );
      expect(
        estimateStepBurnKcal(steps: 0, heightCm: 175, weightKg: 70),
        isNull,
      );
    });
  });

  group('estimateBasalKcal', () {
    test('Mifflin-St Jeor 男女分别计算', () {
      final male = estimateBasalKcal(
        sex: 'male',
        age: 30,
        heightCm: 175,
        weightKg: 70,
      );
      final female = estimateBasalKcal(
        sex: 'female',
        age: 30,
        heightCm: 175,
        weightKg: 70,
      );
      expect(male!, closeTo(1648.75, 0.01));
      expect(female!, closeTo(1482.75, 0.01));
    });
  });

  group('computeEnergyBreakdown', () {
    test('基础代谢不进消耗，只进全部消耗', () {
      final breakdown = computeEnergyBreakdown(
        _overview(
          intake: 1450,
          burned: 2800,
          bmr: 1500,
          steps: 6842,
          stepsBurn: 1000,
          exerciseBurn: 300,
          activityBurn: 1300,
        ),
      );
      expect(breakdown.activeBurn, 1300);
      expect(breakdown.totalBurn, 2800);
      expect(breakdown.intakeOverActive, isTrue);
    });

    test('服务端没给步数消耗时用身体数据补算', () {
      final breakdown = computeEnergyBreakdown(
        _overview(steps: 10000, stepsBurn: 0, exerciseBurn: 0),
        heightCm: 175,
        weightKg: 70,
        age: 30,
        sex: 'male',
      );
      expect(breakdown.stepBurn, closeTo(254.2, 0.5));
      expect(breakdown.activeBurn, closeTo(254.2, 0.5));
      expect(breakdown.basalKcal, closeTo(1648.75, 0.01));
      expect(breakdown.totalBurn, closeTo(1903, 1));
    });

    test('服务端只给总消耗时用总消耗减基础代谢还原活动消耗', () {
      final breakdown = computeEnergyBreakdown(
        _overview(burned: 2200, bmr: 1600),
      );
      expect(breakdown.activeBurn, 600);
      expect(breakdown.totalBurn, 2200);
    });

    test('身体资料缺失时步数仍按保守值计入活动消耗', () {
      final breakdown = computeEnergyBreakdown(
        _overview(steps: 5000, activityBurn: 0),
      );
      expect(breakdown.stepBurn, closeTo(200, 0.01));
      expect(breakdown.activeBurn, closeTo(200, 0.01));
    });

    test('服务端活动值偏低时步数不会被 max 吃掉', () {
      final breakdown = computeEnergyBreakdown(
        _overview(steps: 5000, stepsBurn: 210, activityBurn: 50),
      );
      expect(breakdown.activeBurn, closeTo(210, 0.01));
    });

    test('缺身体资料时锻炼分钟数仍按保守体重估算', () {
      final breakdown = computeEnergyBreakdown(
        _overview(exerciseMinutes: 30),
      );
      expect(breakdown.exerciseBurn, closeTo(185.25, 0.01));
      expect(breakdown.activeBurn, closeTo(185.25, 0.01));
    });
  });
}
