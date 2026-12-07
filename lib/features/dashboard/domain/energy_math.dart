import 'dart:math' as math;

import 'overview.dart';

/// 依据身体资料估算步数消耗。
///
/// 步幅按身高估算（约为身高的 0.415 倍），步行能耗按 0.5 kcal/(kg·km)
/// 计算，和主流手环的日常步行口径接近。
double? estimateStepBurnKcal({
  required double steps,
  required double heightCm,
  required double weightKg,
}) {
  if (steps <= 0 || heightCm <= 0 || weightKg <= 0) return null;
  final strideM = heightCm * 0.00415;
  final km = steps * strideM / 1000;
  return km * weightKg * 0.5;
}

/// Mifflin-St Jeor 公式；性别未知时取男女差值的中间值。
double? estimateBasalKcal({
  required String sex,
  required double age,
  required double heightCm,
  required double weightKg,
}) {
  if (age <= 0 || heightCm <= 0 || weightKg <= 0) return null;
  final base = 10 * weightKg + 6.25 * heightCm - 5 * age;
  return switch (sex) {
    'male' => base + 5,
    'female' => base - 161,
    _ => base - 78,
  };
}

/// 今日能量卡用的拆解值。
///
/// `activeBurn` 是「消耗」，只含活动（步数 + 锻炼）；`totalBurn` 是
/// 「全部消耗」，额外加上基础代谢。基础代谢永远不进入 `activeBurn`。
class EnergyBreakdown {
  const EnergyBreakdown({
    required this.intake,
    required this.steps,
    required this.exerciseMinutes,
    required this.stepBurn,
    required this.exerciseBurn,
    required this.activeBurn,
    required this.basalKcal,
    required this.stepGoalBurn,
    required this.exerciseGoalBurn,
    required this.activityTarget,
  });

  final double intake;
  final double steps;
  final double exerciseMinutes;
  final double stepBurn;
  final double exerciseBurn;
  final double activeBurn;
  final double? basalKcal;

  /// 目标口径：步数目标与锻炼目标折算出的活动消耗。
  final double stepGoalBurn;
  final double exerciseGoalBurn;
  final double activityTarget;

  double? get totalBurn => basalKcal == null ? null : basalKcal! + activeBurn;

  /// 一整天需要的热量 = 基础代谢 + 活动目标。
  double? get dailyNeed => basalKcal == null
      ? null
      : basalKcal! + activityTarget;

  /// 摄入和活动消耗都有值时才判断“吃多了”，避免空数据误报。
  bool? get intakeOverActive =>
      intake > 0 && activeBurn > 0 ? intake > activeBurn : null;
}

EnergyBreakdown computeEnergyBreakdown(
  Overview overview, {
  String sex = '',
  double age = 0,
  double heightCm = 0,
  double weightKg = 0,
}) {
  final energy = overview.energy;
  final steps = energy.steps > 0
      ? energy.steps
      : (_overviewMetric(overview, 'steps') ?? 0);
  final exerciseMinutes = energy.exerciseMinutes > 0
      ? energy.exerciseMinutes
      : (_overviewMetric(overview, 'exercise_min') ?? 0);
  final localStepBurn =
      estimateStepBurnKcal(
        steps: steps,
        heightCm: heightCm,
        weightKg: weightKg,
      ) ??
      steps * defaultKcalPerStep;
  final stepBurn = energy.stepsBurnKcal > 0
      ? energy.stepsBurnKcal
      : localStepBurn;
  final effectiveWeight = weightKg > 0 ? weightKg : defaultWeightKg;
  final localExerciseBurn = exerciseMinutes * effectiveWeight * 0.095;
  final exerciseBurn = energy.exerciseBurnKcal > 0
      ? energy.exerciseBurnKcal
      : (energy.workoutBurned > 0
            ? energy.workoutBurned
            : localExerciseBurn);
  final basal =
      energy.bmr ??
      estimateBasalKcal(
        sex: sex,
        age: age,
        heightCm: heightCm,
        weightKg: weightKg,
      );

  // 步数消耗是活动消耗的必要组成部分。服务端只给了锻炼、或活动值为 0 时，
  // 也必须把步数加回来，不能因为 max() 选中了较小/缺失的总值而漏掉步数。
  var activeBurn = stepBurn + exerciseBurn;
  if (energy.activityBurnKcal > activeBurn) {
    // 服务端活动消耗更高时说明还包含其他活动，采用更高值，但不会覆盖步数。
    activeBurn = energy.activityBurnKcal;
  }
  if (activeBurn <= 0 && energy.burned > 0) {
    // 老服务端只给总消耗时，减去基础代谢还原活动消耗。
    activeBurn = math.max(0, energy.burned - (basal ?? 0));
  }

  // 活动目标按用户身体数据推算：默认 8000 步 + 30 分钟锻炼。
  final stepGoalBurn =
      estimateStepBurnKcal(
        steps: defaultStepGoal,
        heightCm: heightCm,
        weightKg: weightKg,
      ) ??
      0;
  final exerciseGoalBurn = weightKg > 0
      ? defaultExerciseGoalMinutes * weightKg * 0.095
      : 0.0;
  final computedTarget = stepGoalBurn + exerciseGoalBurn;
  // 优先使用服务端明确给出的活动目标；老服务端的 burn_target_kcal 本身
  // 就是活动目标（默认 500），不能再减基础代谢。
  final serverTarget = energy.activityBurnTargetKcal ?? 0;
  final activityTarget = computedTarget > 0
      ? computedTarget
      : (serverTarget > 0
            ? serverTarget
            : math.max(energy.burnTargetKcal ?? 500, 300.0));
  return EnergyBreakdown(
    intake: energy.intake,
    steps: steps,
    exerciseMinutes: exerciseMinutes,
    stepBurn: stepBurn,
    exerciseBurn: exerciseBurn,
    activeBurn: activeBurn,
    basalKcal: basal,
    stepGoalBurn: stepGoalBurn,
    exerciseGoalBurn: exerciseGoalBurn,
    activityTarget: activityTarget,
  );
}

/// 默认活动目标：8000 步与 30 分钟锻炼。
const double defaultStepGoal = 8000;
const double defaultExerciseGoalMinutes = 30;

/// 身体资料缺失时的保守步数能耗，约 0.04 kcal/步；只用于避免步数被完全漏算。
const double defaultKcalPerStep = 0.04;

/// 身体资料缺失时的锻炼估算体重，避免“锻炼 38 分钟却消耗 0 千卡”。
const double defaultWeightKg = 65;

double? _overviewMetric(Overview overview, String key) {
  for (final metric in overview.metrics) {
    if (metric.key == key) return metric.value;
  }
  return null;
}
