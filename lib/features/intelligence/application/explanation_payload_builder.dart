import 'dart:math' as math;

import '../domain/explanation.dart';
import '../domain/intelligence_models.dart';

/// Builds the stable explanation contract from an evaluated report.
class ExplanationPayloadBuilder {
  const ExplanationPayloadBuilder();

  ExplanationPayload build(IntelligenceReport report) {
    return ExplanationPayload(
      decisionSummary: _decisionSummary(report),
      evidence: List.unmodifiable(report.evidence),
      missing: List.unmodifiable(report.dataValueRanking.items),
      counterfactual: _counterfactual(report),
      adherenceHint: _adherenceHint(report),
      tone: _tone(report),
    );
  }

  String _decisionSummary(IntelligenceReport report) {
    final today = report.weeklyPlan.today;
    final prefix =
        '${report.track.track.label} · ${report.recovery.level.label}';
    if (today.sessionType == WeeklySessionType.rest) {
      return '$prefix：今天是休息日，保持 ${report.plan.stepsTarget} 步日常活动即可。';
    }
    return '$prefix：今日${today.sessionType.label} '
        '${report.plan.exerciseMinutesTarget} 分钟'
        '（${report.plan.intensity.label}），目标 ${report.plan.stepsTarget} 步。';
  }

  /// Prefers a concrete number over a vague promise: when a calorie target
  /// exists, the current deficit is quoted before naming the upgrade.
  String? _counterfactual(IntelligenceReport report) {
    if (report.dataValueRanking.isEmpty) return null;
    final top = report.dataValueRanking.items.first;
    final gain = top.confidenceGainPercent;
    final maintenance = report.plan.maintenanceKcal;
    final intake = report.plan.intakeTargetKcal;
    final deficit = maintenance != null && intake != null
        ? maintenance - intake
        : null;
    final deficitPercent =
        maintenance != null && maintenance > 0 && deficit != null && deficit > 0
        ? (deficit / maintenance * 100).round()
        : null;
    return switch (top.field) {
      'coreProfile' =>
        '补充性别、年龄、身高和体重后，才能计算基础代谢与摄入目标，'
            '当前所有结论都只是占位。',
      'bodyFat' =>
        deficit != null && deficit > 0 && deficitPercent != null
            ? '当前缺口约 ${deficit.round()} 千卡（维持热量的 $deficitPercent%）；'
                  '补充体脂率后可按瘦体重校准，蛋白质目标也会从体重兜底切换为瘦体重基准，'
                  '置信度预计 +$gain%。'
            : '补充体脂率后可切换到瘦体重基准，蛋白质目标与身体成分判断会更贴合，'
                  '置信度预计 +$gain%。',
      'muscleMass' =>
        '补充肌肉量后，可区分减脂与体重重组'
            '（或判断训练刺激是否足够），置信度预计 +$gain%。',
      'weightTrend' =>
        '再积累几天连续体重后，才能启用 7 天趋势微调；'
            '当前热量目标保持不变，置信度预计 +$gain%。',
      'sleepHours' || 'hrv' || 'restingHeartRate' || 'stressScore' =>
        '补充${top.label}后，恢复门控会更准确，'
            '高强度日是否执行会更有依据，置信度预计 +$gain%。',
      'protein' =>
        '补充蛋白质目标与实际摄入后，可以把热量目标和营养结构一起评估，'
            '置信度预计 +$gain%。',
      'strengthTraining' =>
        '补充抗阻训练完成情况后，'
            '才能判断是否满足升级运动表现轨道的证据，置信度预计 +$gain%。',
      'hardTraining' =>
        '补充高强度训练完成记录后，'
            '周模板才能识别连续硬训练并自动插入恢复日，置信度预计 +$gain%。',
      'activity' || 'history' =>
        '再记录几天活动后，行为分群才能定型，'
            '置信度预计 +$gain%。',
      _ => '补充${top.label}后，当前轨道的判断置信度预计 +$gain%。',
    };
  }

  String? _adherenceHint(IntelligenceReport report) {
    final steps = report.plan.stepsTarget;
    final minutes = report.plan.exerciseMinutesTarget;
    final today = report.weeklyPlan.today;
    if (today.sessionType == WeeklySessionType.rest) {
      final floor = math.max(3000, (steps * 0.6).round());
      return '如果今天不想完全休息，至少走到 $floor 步，避免长时间久坐。';
    }
    if (report.recovery.level == RecoveryLevel.low) {
      return '如果不按降级后的强度执行，至少保持 $steps 步日常活动和 '
          '$minutes 分钟轻活动，不要完全停。';
    }
    if (report.adjustment.recommended) {
      return '如果暂不采纳热量调整，至少维持 $steps 步目标并继续记录体重，'
          '避免用主观感觉替代趋势。';
    }
    if (today.isHardDay && today.hardGatePassed == false) {
      return '如果仍然想训练，先把强度压在中等以下，至少保持 $steps 步，'
          '不要直接跳到高强度。';
    }
    return '如果无法一次完成计划，至少保持 $steps 步；'
        '$minutes 分钟训练可以拆成两段完成。';
  }

  ExplanationTone _tone(IntelligenceReport report) {
    if (report.recovery.level == RecoveryLevel.low ||
        report.confidence == IntelligenceConfidence.low ||
        report.trackStability.summary.contains('降级')) {
      return ExplanationTone.cautious;
    }
    if (report.behavior.pattern == BehaviorPattern.consistent &&
        report.recovery.level == RecoveryLevel.good) {
      return ExplanationTone.encouraging;
    }
    return ExplanationTone.neutral;
  }
}

extension IntelligenceReportExplanation on IntelligenceReport {
  ExplanationPayload get explanation =>
      const ExplanationPayloadBuilder().build(this);
}
