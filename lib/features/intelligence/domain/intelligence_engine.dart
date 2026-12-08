import 'dart:math' as math;

import '../../dashboard/domain/energy_math.dart';
import 'intelligence_config.dart';
import 'intelligence_models.dart';

/// A replaceable decision boundary.
///
/// The rule-based implementation owns calculations today. A future model can
/// implement the same interface for wording or recommendation ranking without
/// changing callers or the persisted input contract.
abstract interface class IntelligenceEvaluator {
  IntelligenceReport evaluate(IntelligenceInput input);
}

/// Deterministic, explainable three-layer engine:
/// perception -> track and daily decision -> periodic adaptation.
class RuleBasedIntelligenceEngine implements IntelligenceEvaluator {
  const RuleBasedIntelligenceEngine({this.config = const IntelligenceConfig()});

  final IntelligenceConfig config;

  static const _activityFactors = <String, double>{
    'sedentary': 1.2,
    'light': 1.375,
    'moderate': 1.55,
    'active': 1.725,
    'very_active': 1.9,
  };

  @override
  IntelligenceReport evaluate(IntelligenceInput input) {
    final history = _historyWindow(input);
    final recent = _trailing(history, 7);
    final body = _assessBody(input.profile);
    final recovery = _assessRecovery(input.today, recent);
    final behavior = _assessBehavior(recent);
    final candidateTrack = _chooseCandidateTrack(
      profile: input.profile,
      body: body,
      recovery: recovery,
      behavior: behavior,
    );
    final trackResolution = _resolveTrack(
      input: input,
      history: history,
      body: body,
      recovery: recovery,
      behavior: behavior,
      candidate: candidateTrack,
    );
    final track = trackResolution.decision;
    final trackStability = trackResolution.stability;
    final weeklyPlan = _buildWeeklyPlan(
      track: track.track,
      asOf: input.asOf,
      recovery: recovery,
      history: history,
    );
    final plan = _buildPlan(
      profile: input.profile,
      body: body,
      recovery: recovery,
      track: track.track,
      weeklyPlan: weeklyPlan,
      adaptiveContext: input.adaptiveContext,
    );
    final adjustment = _evaluateAdjustment(
      asOf: input.asOf,
      profile: input.profile,
      today: input.today,
      recent: recent,
      body: body,
      behavior: behavior,
      track: track.track,
      plan: plan,
      adaptiveContext: input.adaptiveContext,
    );
    final dataGaps = _dataGaps(input.profile, input.today, recent, recovery);
    final dataValueRanking = _rankDataGaps(
      profile: input.profile,
      today: input.today,
      recent: recent,
      track: track.track,
    );
    final confidence = _overallConfidence(
      profile: input.profile,
      recent: recent,
      recovery: recovery,
      track: track,
    );
    final primaryAction = _primaryAction(
      today: input.today,
      recovery: recovery,
      behavior: behavior,
      track: track,
      plan: plan,
      weeklyPlan: weeklyPlan,
      dataGaps: dataGaps,
    );
    final secondaryActions = _secondaryActions(
      today: input.today,
      plan: plan,
      adjustment: adjustment,
      track: track.track,
      weeklyPlan: weeklyPlan,
      dataValueRanking: dataValueRanking,
    );

    return IntelligenceReport(
      generatedAt: input.asOf,
      confidence: confidence,
      body: body,
      recovery: recovery,
      behavior: behavior,
      track: track,
      trackStability: trackStability,
      weeklyPlan: weeklyPlan,
      dataValueRanking: dataValueRanking,
      plan: plan,
      adjustment: adjustment,
      summary: _summary(track, recovery, weeklyPlan, plan),
      primaryAction: primaryAction,
      secondaryActions: secondaryActions,
      evidence: [
        ...body.evidence,
        EngineEvidence(
          source: '近期行为',
          detail:
              '近 ${recent.length} 天有 $behavior.recordedDays 天记录，'
              '其中 $behavior.activeDays 天有活动；周锻炼量约 '
              '${behavior.weeklyExerciseMinutes.round()} 分钟。',
          confidence: behavior.confidence,
        ),
        EngineEvidence(
          source: '恢复信号',
          detail: recovery.summary,
          confidence: recovery.confidence,
        ),
        EngineEvidence(
          source: '轨道稳定性',
          detail: trackStability.summary,
          confidence: track.confidence,
        ),
        EngineEvidence(
          source: '周训练模板',
          detail: weeklyPlan.summary,
          confidence: recovery.confidence == IntelligenceConfidence.low
              ? IntelligenceConfidence.medium
              : recovery.confidence,
        ),
      ],
      dataGaps: dataGaps,
    );
  }

  List<DailyHealthSignal> _historyWindow(
    IntelligenceInput input, {
    int historyLimit = 28,
  }) {
    final today = _dateOnly(input.asOf);
    final byDay = <DateTime, DailyHealthSignal>{};
    for (final signal in input.recentDays) {
      final day = _dateOnly(signal.date);
      if (!day.isBefore(today)) continue;
      if (today.difference(day).inDays > 30) continue;
      byDay[day] = signal;
    }
    final orderedDays = byDay.keys.toList()..sort();
    final selected = orderedDays.length <= historyLimit
        ? orderedDays
        : orderedDays.sublist(orderedDays.length - historyLimit);
    return [for (final day in selected) byDay[day]!];
  }

  List<DailyHealthSignal> _trailing(List<DailyHealthSignal> values, int count) {
    if (values.length <= count) return values;
    return values.sublist(values.length - count);
  }

  BodyAssessment _assessBody(BodyProfile profile) {
    final bmi = profile.bmi;
    final bodyFat = _positive(profile.bodyFatPercent);
    final muscle = _positive(profile.muscleMassKg);
    final missing = <String>[
      if (!profile.hasCoreData) '性别、年龄、身高或体重',
      if (bodyFat == null) '体脂率',
      if (muscle == null) '肌肉量',
    ];
    final evidence = <EngineEvidence>[
      if (bmi != null)
        EngineEvidence(
          source: '身体资料',
          detail: 'BMI ${bmi.toStringAsFixed(1)} kg/m²。',
          confidence: profile.hasCoreData
              ? IntelligenceConfidence.medium
              : IntelligenceConfidence.low,
        ),
      if (bodyFat != null)
        EngineEvidence(
          source: '身体成分',
          detail: '体脂率 ${bodyFat.toStringAsFixed(1)}%。',
          confidence: IntelligenceConfidence.high,
        ),
      if (muscle != null)
        EngineEvidence(
          source: '身体成分',
          detail: '肌肉量 ${muscle.toStringAsFixed(1)} kg。',
          confidence: IntelligenceConfidence.high,
        ),
    ];

    final band = _bodyBand(profile, bmi, bodyFat);
    final confidence = !profile.hasCoreData
        ? IntelligenceConfidence.low
        : bodyFat != null && muscle != null
        ? IntelligenceConfidence.high
        : bodyFat != null || muscle != null
        ? IntelligenceConfidence.medium
        : IntelligenceConfidence.low;
    final summary = switch (band) {
      BodyCompositionBand.underweight => '身体资料偏轻，不启用热量缺口。',
      BodyCompositionBand.balanced => '身体资料处于均衡区间。',
      BodyCompositionBand.overweight => '身体成分偏高，优先考虑体成分优化。',
      BodyCompositionBand.obese => '身体成分明显偏高，先建立可持续活动节奏。',
      BodyCompositionBand.unknown => '身体资料不足，暂不据此给出热量结论。',
    };
    return BodyAssessment(
      band: band,
      confidence: confidence,
      summary: summary,
      evidence: evidence,
      missingSignals: missing,
      bmi: bmi,
      bodyFatPercent: bodyFat,
      muscleMassKg: muscle,
    );
  }

  BodyCompositionBand _bodyBand(
    BodyProfile profile,
    double? bmi,
    double? bodyFat,
  ) {
    final highBodyFat = switch (profile.sex.trim().toLowerCase()) {
      'male' => bodyFat != null && bodyFat >= 25,
      'female' => bodyFat != null && bodyFat >= 32,
      _ => bodyFat != null && bodyFat >= 28,
    };
    if (bmi != null && bmi < config.underweightBmi) {
      return BodyCompositionBand.underweight;
    }
    if ((bmi != null && bmi >= 28) || highBodyFat) {
      return BodyCompositionBand.obese;
    }
    if (bmi != null && bmi >= config.fatLossBmi) {
      return BodyCompositionBand.overweight;
    }
    if (bmi != null) return BodyCompositionBand.balanced;
    return BodyCompositionBand.unknown;
  }

  RecoveryAssessment _assessRecovery(
    DailyHealthSignal today,
    List<DailyHealthSignal> recent,
  ) {
    final sleep = _positive(today.sleepHours);
    final hrv = _positive(today.hrvMs);
    final resting = _positive(today.restingHeartRate);
    final stress = _positive(today.stressScore);
    final hrvBaseline = _median([
      for (final day in recent) _positive(day.hrvMs),
    ]);
    final restingBaseline = _median([
      for (final day in recent) _positive(day.restingHeartRate),
    ]);
    final hrvRatio = hrv != null && hrvBaseline != null && hrvBaseline > 0
        ? hrv / hrvBaseline
        : null;
    final restingDelta = resting != null && restingBaseline != null
        ? resting - restingBaseline
        : null;

    var score = 100;
    final reasons = <String>[];
    if (sleep != null) {
      if (sleep < config.lowReadinessSleepHours) {
        score -= 35;
        reasons.add(
          '睡眠 ${sleep.toStringAsFixed(1)} 小时，低于 '
          '${config.lowReadinessSleepHours.toStringAsFixed(0)} 小时。',
        );
      } else if (sleep < config.moderateReadinessSleepHours) {
        score -= 15;
        reasons.add('睡眠 ${sleep.toStringAsFixed(1)} 小时，略少于目标。');
      }
    }
    if (hrvRatio != null) {
      if (hrvRatio < config.lowReadinessHrvRatio) {
        score -= 30;
        reasons.add('HRV 为个人近期的 ${(hrvRatio * 100).round()}%，恢复偏低。');
      } else if (hrvRatio < config.moderateReadinessHrvRatio) {
        score -= 15;
        reasons.add('HRV 略低于个人基线。');
      }
    }
    if (restingDelta != null) {
      if (restingDelta > config.lowReadinessRestingHrDelta) {
        score -= 25;
        reasons.add('静息心率比个人基线高 ${restingDelta.toStringAsFixed(0)} bpm。');
      } else if (restingDelta > config.moderateReadinessRestingHrDelta) {
        score -= 10;
        reasons.add('静息心率轻度高于个人基线。');
      }
    }
    if (stress != null) {
      if (stress >= 75) {
        score -= 15;
        reasons.add('压力评估 ${stress.round()}/100，处于高位。');
      } else if (stress >= 60) {
        score -= 7;
        reasons.add('压力评估 ${stress.round()}/100，略高。');
      }
    }
    score = score.clamp(0, 100);

    final signalCount = [
      sleep,
      hrvRatio,
      restingDelta,
      stress,
    ].where((value) => value != null).length;
    final confidence = signalCount >= 3
        ? IntelligenceConfidence.high
        : signalCount == 2
        ? IntelligenceConfidence.medium
        : IntelligenceConfidence.low;
    final level = signalCount == 0
        ? RecoveryLevel.unknown
        : score < 55
        ? RecoveryLevel.low
        : score < 80
        ? RecoveryLevel.moderate
        : RecoveryLevel.good;
    final summary = switch (level) {
      RecoveryLevel.low => '恢复信号偏低，今天降低训练强度但保留活动。',
      RecoveryLevel.moderate => '恢复一般，可以活动，但不建议强行加量。',
      RecoveryLevel.good => '恢复信号支持按计划活动。',
      RecoveryLevel.unknown => '恢复数据不足，今天按保守强度执行。',
    };
    return RecoveryAssessment(
      level: level,
      score: score,
      confidence: confidence,
      summary: summary,
      reasons: List.unmodifiable(reasons),
      sleepHours: sleep,
      hrvRatio: hrvRatio,
      restingHeartRateDelta: restingDelta,
      stressScore: stress,
    );
  }

  BehaviorAssessment _assessBehavior(List<DailyHealthSignal> recent) {
    final recordedDays = recent.where((day) => day.hasAnyData).length;
    final activeDays = recent.where((day) {
      final steps = _positive(day.steps) ?? 0;
      final exercise = _positive(day.exerciseMinutes) ?? 0;
      final active = _positive(day.activeKcal) ?? 0;
      return steps >= 4000 || exercise >= 10 || active >= 150;
    }).length;
    final weeklyExercise = recent.fold<double>(
      0,
      (sum, day) => sum + (_positive(day.exerciseMinutes) ?? 0),
    );
    final consistency = recent.isEmpty
        ? 0
        : ((recordedDays / recent.length) * 100).round();
    final pattern = recent.length < config.minHistoryDaysForPersonalization
        ? BehaviorPattern.unknown
        : recordedDays <= 1
        ? BehaviorPattern.atRisk
        : consistency < 50
        ? BehaviorPattern.atRisk
        : activeDays >= 4 && consistency >= 70
        ? BehaviorPattern.consistent
        : BehaviorPattern.inconsistent;
    final confidence = recent.length >= 7
        ? IntelligenceConfidence.high
        : recent.length >= config.minHistoryDaysForPersonalization
        ? IntelligenceConfidence.medium
        : IntelligenceConfidence.low;
    final summary = switch (pattern) {
      BehaviorPattern.consistent => '近期活动节奏稳定，可以给完整计划。',
      BehaviorPattern.inconsistent => '近期节奏有波动，先降低单次门槛。',
      BehaviorPattern.atRisk => '近期记录较少，只给最小行动，不推高强度。',
      BehaviorPattern.unknown => '历史不足，行为分群暂不定型。',
    };
    return BehaviorAssessment(
      pattern: pattern,
      recordedDays: recordedDays,
      activeDays: activeDays,
      consistencyPercent: consistency,
      weeklyExerciseMinutes: weeklyExercise,
      confidence: confidence,
      summary: summary,
    );
  }

  TrackDecision _chooseCandidateTrack({
    required BodyProfile profile,
    required BodyAssessment body,
    required RecoveryAssessment recovery,
    required BehaviorAssessment behavior,
  }) {
    if (!profile.hasCoreData) {
      return const TrackDecision(
        track: UserTrack.healthFirst,
        confidence: IntelligenceConfidence.low,
        summary: '身体资料不足，先走健康优先轨道。',
        reasons: ['缺少计算基础代谢所需的核心资料'],
      );
    }
    if (body.band == BodyCompositionBand.underweight) {
      return const TrackDecision(
        track: UserTrack.healthFirst,
        confidence: IntelligenceConfidence.medium,
        summary: '体重偏轻，先恢复和建立活动习惯。',
        reasons: ['BMI 低于偏轻阈值，不开启热量缺口'],
      );
    }
    if (behavior.pattern == BehaviorPattern.atRisk) {
      return const TrackDecision(
        track: UserTrack.healthFirst,
        confidence: IntelligenceConfidence.medium,
        summary: '近期记录不足，先走健康优先轨道。',
        reasons: ['连续低记录时，高强度计划很难持续'],
      );
    }
    if (behavior.weeklyExerciseMinutes >= config.athleteWeeklyExerciseMinutes) {
      return TrackDecision(
        track: UserTrack.athlete,
        confidence: behavior.confidence,
        summary: '近期训练量较高，按运动表现与恢复安排。',
        reasons: [
          '近 7 天锻炼约 ${behavior.weeklyExerciseMinutes.round()} 分钟',
          '恢复状态为${recovery.level.label}',
        ],
      );
    }
    if (body.band == BodyCompositionBand.overweight ||
        body.band == BodyCompositionBand.obese) {
      return TrackDecision(
        track: UserTrack.fatLoss,
        confidence: body.confidence,
        summary: '身体成分偏高，采用保守热量缺口和活动保护。',
        reasons: ['身体成分评估为${body.band.label}', '先以可持续活动为主，不追求快速掉秤'],
      );
    }
    return TrackDecision(
      track: UserTrack.healthFirst,
      confidence: body.confidence,
      summary: '当前以维持健康、稳定活动为目标。',
      reasons: const ['身体成分和近期训练量未触发其它轨道'],
    );
  }

  _TrackResolution _resolveTrack({
    required IntelligenceInput input,
    required List<DailyHealthSignal> history,
    required BodyAssessment body,
    required RecoveryAssessment recovery,
    required BehaviorAssessment behavior,
    required TrackDecision candidate,
  }) {
    final asOf = _dateOnly(input.asOf);
    final persistedTrack = input.trackState.currentTrack;
    if (persistedTrack == null) {
      final nextEligible = _residenceEndDate(
        asOf,
        _trackResidenceDays(candidate.track),
      );
      return _TrackResolution(
        decision: candidate,
        stability: TrackStability(
          currentTrack: candidate.track,
          candidateTrack: candidate.track,
          transitioned: true,
          daysInTrack: 1,
          nextEligibleDate: nextEligible,
          blockers: const [],
          summary: '已进入${candidate.track.label}轨道，今天起开始累计稳定性。',
        ),
      );
    }

    final enteredOn = input.trackState.enteredOn == null
        ? asOf
        : _dateOnly(input.trackState.enteredOn!);
    final daysInTrack = math.max(1, asOf.difference(enteredOn).inDays + 1);
    final minimumResidence = _minimumResidenceDays(
      persistedTrack,
      candidate.track,
    );
    final blockers = <String>[
      if (input.trackState.enteredOn == null) '缺少轨道进入日期，驻留期从今天重新计算。',
    ];
    var nextEligible = _residenceEndDate(enteredOn, minimumResidence);
    var transitionAllowed = false;
    String? transitionReason;

    // Safety downgrade wins over every upgrade path. A training spike must not
    // promote a user whose recovery has been poor for a full week.
    if (persistedTrack != UserTrack.healthFirst) {
      final risk = _fatLossDowngradeRisk(
        asOf: asOf,
        history: history,
        today: input.today,
      );
      if (risk.shouldDowngrade) {
        final reason = risk.reasons.join('；');
        return _TrackResolution(
          decision: TrackDecision(
            track: UserTrack.healthFirst,
            confidence: candidate.confidence,
            summary: reason,
            reasons: [reason],
          ),
          stability: TrackStability(
            currentTrack: UserTrack.healthFirst,
            candidateTrack: candidate.track,
            transitioned: true,
            daysInTrack: 1,
            nextEligibleDate: asOf.add(
              Duration(
                days: config.trackTransition.afterDowngradeReevaluateDays,
              ),
            ),
            blockers: const [],
            summary: '已降级到健康优先轨道：$reason',
          ),
        );
      }
    }

    if (persistedTrack == candidate.track) {
      if (nextEligible.isBefore(asOf)) nextEligible = asOf;
      return _TrackResolution(
        decision: candidate,
        stability: _stability(
          currentTrack: persistedTrack,
          candidateTrack: candidate.track,
          transitioned: false,
          daysInTrack: daysInTrack,
          nextEligibleDate: nextEligible,
          blockers: blockers,
        ),
      );
    }

    if (persistedTrack == UserTrack.healthFirst &&
        candidate.track == UserTrack.fatLoss) {
      if (daysInTrack < minimumResidence) {
        blockers.add(
          '还需稳定 ${minimumResidence - daysInTrack} 天，'
          '才满足减脂轨道最短驻留期。',
        );
      }
      final gate = _fatLossGate(
        asOf: asOf,
        profile: input.profile,
        history: history,
        today: input.today,
        body: body,
      );
      blockers.addAll(gate.blockers);
      transitionAllowed = blockers.isEmpty;
      transitionReason =
          '连续 ${config.trackTransition.healthToFatLossConfirmDays} 天'
          '身体成分与记录完整度达到减脂轨道门槛。';
      if (gate.blockers.isNotEmpty) {
        nextEligible = _laterDate(
          nextEligible,
          asOf.add(Duration(days: config.trackTransition.evidenceRetryDays)),
        );
      }
    } else if (persistedTrack == UserTrack.healthFirst &&
        candidate.track == UserTrack.athlete) {
      if (daysInTrack < minimumResidence) {
        blockers.add(
          '还需稳定 ${minimumResidence - daysInTrack} 天，'
          '才满足运动表现轨道最短驻留期。',
        );
      }
      transitionAllowed = blockers.isEmpty;
      transitionReason =
          '训练量持续达到运动表现门槛，且健康优先轨道已稳定 '
          '$minimumResidence 天。';
    } else if (persistedTrack == UserTrack.fatLoss &&
        candidate.track == UserTrack.healthFirst) {
      blockers.add(
        '未连续 ${config.trackTransition.fatLossRecoveryDowngradeDays} 天恢复偏低，'
        '且周降幅未超过 '
        '${config.trackTransition.fatLossMaxWeeklyLossPercent.toStringAsFixed(0)}%。',
      );
      nextEligible = asOf;
    } else if (persistedTrack == UserTrack.fatLoss &&
        candidate.track == UserTrack.athlete) {
      if (daysInTrack < minimumResidence) {
        blockers.add(
          '还需稳定 ${minimumResidence - daysInTrack} 天，'
          '才满足减脂到运动表现的最短驻留期。',
        );
      }
      final evidence = _athleteUpgradeEvidence(
        asOf: asOf,
        history: history,
        today: input.today,
      );
      blockers.addAll(evidence.blockers);
      transitionAllowed = blockers.isEmpty;
      transitionReason =
          '连续 ${config.trackTransition.athleteEvidenceWeeks} 周抗阻完成率'
          '和蛋白质达标率达到升级门槛。';
      if (evidence.blockers.isNotEmpty) {
        nextEligible = _laterDate(
          nextEligible,
          asOf.add(Duration(days: config.trackTransition.evidenceRetryDays)),
        );
      }
    } else if (persistedTrack == UserTrack.athlete &&
        candidate.track == UserTrack.healthFirst) {
      final safetyDowngrade = body.band == BodyCompositionBand.underweight;
      if (safetyDowngrade) {
        transitionAllowed = true;
        transitionReason = '身体成分偏轻，降级到健康优先轨道。';
        nextEligible = asOf.add(
          Duration(days: config.trackTransition.afterDowngradeReevaluateDays),
        );
      } else if (daysInTrack >= minimumResidence) {
        transitionAllowed = true;
        transitionReason = '近期训练量已不足以维持运动表现轨道。';
      } else {
        blockers.add(
          '还需稳定 ${minimumResidence - daysInTrack} 天，'
          '确认训练量下降不是短期波动。',
        );
      }
    } else if (persistedTrack == UserTrack.athlete &&
        candidate.track == UserTrack.fatLoss) {
      if (daysInTrack < minimumResidence) {
        blockers.add(
          '还需稳定 ${minimumResidence - daysInTrack} 天，'
          '才评估运动表现到减脂轨道。',
        );
      }
      final gate = _fatLossGate(
        asOf: asOf,
        profile: input.profile,
        history: history,
        today: input.today,
        body: body,
      );
      blockers.addAll(gate.blockers);
      transitionAllowed = blockers.isEmpty;
      transitionReason = '身体成分持续达到减脂轨道门槛。';
      if (gate.blockers.isNotEmpty) {
        nextEligible = _laterDate(
          nextEligible,
          asOf.add(Duration(days: config.trackTransition.evidenceRetryDays)),
        );
      }
    } else {
      blockers.add('当前没有满足该方向的状态机升级条件。');
      nextEligible = asOf;
    }

    if (transitionAllowed) {
      final switchedAt = asOf;
      final electedTrack = candidate.track;
      final nextResidence = _residenceEndDate(
        switchedAt,
        _trackResidenceDays(electedTrack),
      );
      final reason = transitionReason ?? '状态机条件满足，切换轨道。';
      final decision = electedTrack == candidate.track
          ? candidate
          : TrackDecision(
              track: electedTrack,
              confidence: candidate.confidence,
              summary: reason,
              reasons: [reason],
            );
      return _TrackResolution(
        decision: decision,
        stability: TrackStability(
          currentTrack: electedTrack,
          candidateTrack: candidate.track,
          transitioned: true,
          daysInTrack: 1,
          nextEligibleDate: nextResidence,
          blockers: const [],
          summary: '已切换到${electedTrack.label}轨道：$reason',
        ),
      );
    }

    final held = _heldTrackDecision(
      currentTrack: persistedTrack,
      candidate: candidate,
      blockers: blockers,
    );
    return _TrackResolution(
      decision: held,
      stability: _stability(
        currentTrack: persistedTrack,
        candidateTrack: candidate.track,
        transitioned: false,
        daysInTrack: daysInTrack,
        nextEligibleDate: nextEligible,
        blockers: blockers,
      ),
    );
  }

  TrackStability _stability({
    required UserTrack currentTrack,
    required UserTrack candidateTrack,
    required bool transitioned,
    required int daysInTrack,
    required DateTime nextEligibleDate,
    required List<String> blockers,
  }) {
    final cleanBlockers = List<String>.unmodifiable(blockers);
    final summary = cleanBlockers.isEmpty
        ? '当前在${currentTrack.label}轨道第 $daysInTrack 天。'
        : '当前在${currentTrack.label}轨道第 $daysInTrack 天；'
              '${cleanBlockers.first}';
    return TrackStability(
      currentTrack: currentTrack,
      candidateTrack: candidateTrack,
      transitioned: transitioned,
      daysInTrack: daysInTrack,
      nextEligibleDate: nextEligibleDate,
      blockers: cleanBlockers,
      summary: summary,
    );
  }

  TrackDecision _heldTrackDecision({
    required UserTrack currentTrack,
    required TrackDecision candidate,
    required List<String> blockers,
  }) {
    final summary = switch (currentTrack) {
      UserTrack.healthFirst => '保持健康优先轨道，等待升级证据稳定。',
      UserTrack.fatLoss => '保持减脂主导轨道，避免单日数据造成来回切换。',
      UserTrack.athlete => '保持运动表现轨道，优先保证恢复与训练连续性。',
    };
    return TrackDecision(
      track: currentTrack,
      confidence: candidate.confidence,
      summary: summary,
      reasons: List.unmodifiable(blockers),
    );
  }

  _TrackGate _fatLossGate({
    required DateTime asOf,
    required BodyProfile profile,
    required List<DailyHealthSignal> history,
    required DailyHealthSignal today,
    required BodyAssessment body,
  }) {
    final windowDays = config.trackTransition.healthToFatLossConfirmDays;
    final start = asOf.subtract(Duration(days: windowDays - 1));
    final window = <DailyHealthSignal>[
      for (final signal in history)
        if (!_dateOnly(signal.date).isBefore(start) &&
            !_dateOnly(signal.date).isAfter(asOf))
          signal,
      if (!_dateOnly(today.date).isBefore(start) &&
          !_dateOnly(today.date).isAfter(asOf))
        today,
    ];
    final recordedDays = window.where((day) => day.hasAnyData).length;
    final bodySamples = window.where((day) {
      return (_positive(day.weightKg) ?? 0) > 0 ||
          (_positive(day.bodyFatPercent) ?? 0) > 0;
    }).length;
    final completeness = (recordedDays / windowDays * 100).round();
    final blockers = <String>[
      if (body.band != BodyCompositionBand.overweight &&
          body.band != BodyCompositionBand.obese)
        '当前身体成分未达到减脂轨道阈值。',
      if (completeness <
          config.trackTransition.healthToFatLossMinCompletenessPercent)
        '近 $windowDays 天记录完整度 $completeness%，'
            '需达到 '
            '${config.trackTransition.healthToFatLossMinCompletenessPercent}%。',
      if (bodySamples < config.trackTransition.healthToFatLossMinBodySamples)
        '近 $windowDays 天只有 $bodySamples 个体重/体脂样本，'
            '至少需要 '
            '${config.trackTransition.healthToFatLossMinBodySamples} 个。',
    ];
    return _TrackGate(blockers: List.unmodifiable(blockers));
  }

  _TrackRisk _fatLossDowngradeRisk({
    required DateTime asOf,
    required List<DailyHealthSignal> history,
    required DailyHealthSignal today,
  }) {
    final recent = _trailing(history, 7);
    final trend = _weeklyWeightTrend([...recent, today]);
    final poorRecoveryDays = _consecutivePoorRecoveryDays(
      asOf: asOf,
      history: history,
      today: today,
    );
    final reasons = <String>[
      if (poorRecoveryDays >=
          config.trackTransition.fatLossRecoveryDowngradeDays)
        '连续 $poorRecoveryDays 天恢复信号偏低',
      if (trend != null &&
          trend < -config.trackTransition.fatLossMaxWeeklyLossPercent)
        '周体重降幅 ${(-trend).toStringAsFixed(2)}%，超过 '
            '${config.trackTransition.fatLossMaxWeeklyLossPercent.toStringAsFixed(0)}%',
    ];
    return _TrackRisk(
      shouldDowngrade: reasons.isNotEmpty,
      reasons: List.unmodifiable(reasons),
    );
  }

  int _consecutivePoorRecoveryDays({
    required DateTime asOf,
    required List<DailyHealthSignal> history,
    required DailyHealthSignal today,
  }) {
    final byDay = <DateTime, DailyHealthSignal>{
      for (final signal in history) _dateOnly(signal.date): signal,
      _dateOnly(today.date): today,
    };
    final hrvBaseline = _median([
      for (final day in history) _positive(day.hrvMs),
    ]);
    final restingBaseline = _median([
      for (final day in history) _positive(day.restingHeartRate),
    ]);
    var streak = 0;
    for (var offset = 0; offset <= history.length; offset++) {
      final day = asOf.subtract(Duration(days: offset));
      final signal = byDay[day];
      if (signal == null ||
          !_isPoorRecovery(
            signal,
            hrvBaseline: hrvBaseline,
            restingBaseline: restingBaseline,
          )) {
        break;
      }
      streak++;
    }
    return streak;
  }

  bool _isPoorRecovery(
    DailyHealthSignal signal, {
    required double? hrvBaseline,
    required double? restingBaseline,
  }) {
    if (!signal.hasRecoveryData) return false;
    final sleep = _positive(signal.sleepHours);
    final hrv = _positive(signal.hrvMs);
    final resting = _positive(signal.restingHeartRate);
    final stress = _positive(signal.stressScore);
    return (sleep != null && sleep < config.lowReadinessSleepHours) ||
        (hrv != null &&
            hrvBaseline != null &&
            hrv < hrvBaseline * config.lowReadinessHrvRatio) ||
        (resting != null &&
            restingBaseline != null &&
            resting > restingBaseline + config.lowReadinessRestingHrDelta) ||
        (stress != null && stress >= 75);
  }

  _AthleteEvidence _athleteUpgradeEvidence({
    required DateTime asOf,
    required List<DailyHealthSignal> history,
    required DailyHealthSignal today,
  }) {
    final evidenceDays = config.trackTransition.athleteEvidenceWeeks * 7;
    final start = asOf.subtract(Duration(days: evidenceDays - 1));
    final byDay = <DateTime, DailyHealthSignal>{
      for (final signal in history) _dateOnly(signal.date): signal,
      _dateOnly(today.date): today,
    };
    final blockers = <String>[];
    for (
      var week = 1;
      week <= config.trackTransition.athleteEvidenceWeeks;
      week++
    ) {
      final weekStart = start.add(Duration(days: (week - 1) * 7));
      final weekSignals = [
        for (var offset = 0; offset < 7; offset++)
          byDay[weekStart.add(Duration(days: offset))],
      ].whereType<DailyHealthSignal>().toList();
      final plannedStrength = weekSignals
          .where((day) => day.strengthTrainingPlanned == true)
          .toList();
      final completedStrength = plannedStrength
          .where((day) => day.strengthTrainingCompleted == true)
          .length;
      if (plannedStrength.isEmpty) {
        blockers.add('抗阻第 $week 周缺少训练计划记录。');
      } else {
        final completion = (completedStrength / plannedStrength.length * 100)
            .round();
        if (completion < config.trackTransition.strengthCompletionPercent) {
          blockers.add(
            '抗阻第 $week 周完成率 $completion%，'
            '需达到 ${config.trackTransition.strengthCompletionPercent}%。',
          );
        }
      }

      final proteinDays = weekSignals.where((day) {
        final target = _positive(day.proteinTargetGrams);
        final intake = _positive(day.proteinIntakeGrams);
        return target != null && intake != null;
      }).toList();
      if (proteinDays.length <
          config.trackTransition.proteinEvidenceMinDaysPerWeek) {
        blockers.add(
          '蛋白质第 $week 周有效记录 ${proteinDays.length}/'
          '${config.trackTransition.proteinEvidenceMinDaysPerWeek} 天。',
        );
      } else {
        final met = proteinDays.where((day) {
          return day.proteinIntakeGrams! >= day.proteinTargetGrams!;
        }).length;
        final adherence = (met / proteinDays.length * 100).round();
        if (adherence < config.trackTransition.proteinAdherencePercent) {
          blockers.add(
            '蛋白质第 $week 周达标率 $adherence%，'
            '需达到 ${config.trackTransition.proteinAdherencePercent}%。',
          );
        }
      }
    }
    return _AthleteEvidence(blockers: List.unmodifiable(blockers));
  }

  int _minimumResidenceDays(UserTrack from, UserTrack to) {
    if (from == UserTrack.fatLoss && to == UserTrack.athlete) {
      return config.trackTransition.fatLossToAthleteMinDays;
    }
    return config.trackTransition.minResidenceDays;
  }

  int _trackResidenceDays(UserTrack track) {
    return track == UserTrack.athlete
        ? config.trackTransition.fatLossToAthleteMinDays
        : config.trackTransition.minResidenceDays;
  }

  DateTime _laterDate(DateTime first, DateTime second) {
    return first.isAfter(second) ? first : second;
  }

  DateTime _residenceEndDate(DateTime enteredOn, int residenceDays) {
    return enteredOn.add(Duration(days: math.max(0, residenceDays - 1)));
  }

  /// Builds a deterministic weekly template and only gates today's slot.
  ///
  /// Slot layout is fixed per weekday so refreshing the overview does not
  /// reshuffle the week. Readiness can lower today's intensity but never
  /// removes the planned high-intensity slot; only an explicit three-day
  /// hard-training streak forces a recovery day.
  WeeklyTrainingPlan _buildWeeklyPlan({
    required UserTrack track,
    required DateTime asOf,
    required RecoveryAssessment recovery,
    required List<DailyHealthSignal> history,
  }) {
    final today = _dateOnly(asOf);
    final weekStart = today.subtract(Duration(days: today.weekday - 1));
    final template = _weeklyTemplate(track);
    final hardStreak = _hardTrainingStreakBefore(history, today);
    final days = <WeeklyDayPlan>[];
    for (var index = 0; index < 7; index++) {
      final date = weekStart.add(Duration(days: index));
      final slot = template[index];
      final isToday = date.isAtSameMomentAs(today);
      var sessionType = slot.type;
      var intensity = slot.intensity;
      var minutes = slot.minutes;
      var isRecoveryDay = sessionType.isRecovery;
      var note = slot.note;
      bool? hardGatePassed;

      if (isToday) {
        if (hardStreak >= 3) {
          if (sessionType.isHard) hardGatePassed = false;
          if (!sessionType.isRecovery &&
              sessionType != WeeklySessionType.rest) {
            sessionType = WeeklySessionType.recovery;
            intensity = TrainingIntensity.recovery;
            minutes = math.max(10, math.min(25, (minutes * 0.5).round()));
            isRecoveryDay = true;
          }
          note = '已连续 $hardStreak 天高强度训练，今天强制恢复。';
        } else {
          if (sessionType.isHard) {
            final gatePassed = recovery.level == RecoveryLevel.good;
            hardGatePassed = gatePassed;
            if (!gatePassed) {
              intensity = TrainingIntensity.moderate;
              note = recovery.level == RecoveryLevel.unknown
                  ? '高强度日缺少恢复数据，今天降为中等强度，槽位保留。'
                  : '恢复状态为${recovery.level.label}，高强度日降为中等强度，槽位保留。';
            }
          }
          if (recovery.level == RecoveryLevel.low &&
              sessionType != WeeklySessionType.rest) {
            intensity = sessionType.isRecovery
                ? TrainingIntensity.recovery
                : TrainingIntensity.low;
            minutes = math.max(
              10,
              (minutes * config.lowReadinessExerciseFactor).round(),
            );
            note = '恢复值 ${recovery.score}/100，保持原计划结构，强度下调但不取消。';
          }
        }
      }

      days.add(
        WeeklyDayPlan(
          date: date,
          sessionType: sessionType,
          intensity: intensity,
          minutes: minutes,
          isRecoveryDay: isRecoveryDay,
          isToday: isToday,
          note: note,
          hardGatePassed: hardGatePassed,
        ),
      );
    }

    final todayPlan = days.firstWhere((day) => day.isToday);
    final remainingHardDays = days
        .where(
          (day) =>
              !day.date.isBefore(today) &&
              day.isHardDay &&
              day.hardGatePassed != false,
        )
        .length;
    DateTime? nextRecoveryDay;
    for (final day in days) {
      if (day.date.isBefore(today) || !day.isRecoveryDay) continue;
      nextRecoveryDay = day.date;
      break;
    }
    final recoveryDays = days.where((day) => day.isRecoveryDay).length;
    final summary = switch (track) {
      UserTrack.athlete =>
        '运动表现周模板：本周高强度日安排在周'
            '${_weekdayLabel(weekStart.add(const Duration(days: 1)).weekday)}，'
            '上下肢抗阻分化，同肌群间隔至少 48 小时，并保留 '
            '$recoveryDays 个恢复或休息日。',
      UserTrack.fatLoss =>
        '减脂周模板：每周 3 次有氧 + 2 次抗阻，结构固定；'
            '每日只按恢复情况调整强度，不随意改变比例。',
      UserTrack.healthFirst =>
        '健康优先周模板：以低强度活动为主，保留 '
            '$recoveryDays 个恢复或休息日，不安排高强度日。',
    };
    return WeeklyTrainingPlan(
      templateId: switch (track) {
        UserTrack.athlete => 'athlete_v1',
        UserTrack.fatLoss => 'fat_loss_v1',
        UserTrack.healthFirst => 'health_first_v1',
      },
      weekStart: weekStart,
      days: List.unmodifiable(days),
      today: todayPlan,
      remainingHardDays: remainingHardDays,
      nextRecoveryDay: nextRecoveryDay,
      summary: summary,
    );
  }

  List<_SessionTemplate> _weeklyTemplate(UserTrack track) {
    return switch (track) {
      UserTrack.athlete => const [
        _SessionTemplate(
          WeeklySessionType.resistanceLower,
          40,
          TrainingIntensity.moderate,
          '下肢抗阻，聚焦主要肌群。',
        ),
        _SessionTemplate(
          WeeklySessionType.highIntensity,
          45,
          TrainingIntensity.high,
          '本周唯一高强度日，readiness 通过才执行。',
        ),
        _SessionTemplate(
          WeeklySessionType.recovery,
          20,
          TrainingIntensity.recovery,
          '高强度日后的恢复活动。',
        ),
        _SessionTemplate(
          WeeklySessionType.resistanceUpper,
          40,
          TrainingIntensity.moderate,
          '上肢抗阻，与下肢日至少间隔 48 小时。',
        ),
        _SessionTemplate(
          WeeklySessionType.lowCardio,
          30,
          TrainingIntensity.low,
          '低强度有氧，促进恢复。',
        ),
        _SessionTemplate(
          WeeklySessionType.mobility,
          20,
          TrainingIntensity.low,
          '活动度与拉伸。',
        ),
        _SessionTemplate(
          WeeklySessionType.rest,
          0,
          TrainingIntensity.recovery,
          '完全休息日。',
        ),
      ],
      UserTrack.fatLoss => const [
        _SessionTemplate(
          WeeklySessionType.moderateCardio,
          35,
          TrainingIntensity.moderate,
          '中等有氧，维持热量缺口。',
        ),
        _SessionTemplate(
          WeeklySessionType.resistanceUpper,
          30,
          TrainingIntensity.moderate,
          '上肢抗阻，保留肌肉量。',
        ),
        _SessionTemplate(
          WeeklySessionType.lowCardio,
          25,
          TrainingIntensity.low,
          '低强度有氧，控制疲劳。',
        ),
        _SessionTemplate(
          WeeklySessionType.resistanceLower,
          30,
          TrainingIntensity.moderate,
          '下肢抗阻，与上肢日间隔 48 小时。',
        ),
        _SessionTemplate(
          WeeklySessionType.moderateCardio,
          35,
          TrainingIntensity.moderate,
          '中等有氧。',
        ),
        _SessionTemplate(
          WeeklySessionType.mobility,
          20,
          TrainingIntensity.low,
          '活动度与恢复。',
        ),
        _SessionTemplate(
          WeeklySessionType.rest,
          0,
          TrainingIntensity.recovery,
          '完全休息日。',
        ),
      ],
      UserTrack.healthFirst => const [
        _SessionTemplate(
          WeeklySessionType.lowCardio,
          15,
          TrainingIntensity.low,
          '低强度有氧，建立习惯。',
        ),
        _SessionTemplate(
          WeeklySessionType.mobility,
          15,
          TrainingIntensity.low,
          '活动度与轻拉伸。',
        ),
        _SessionTemplate(
          WeeklySessionType.lowCardio,
          15,
          TrainingIntensity.low,
          '低强度有氧。',
        ),
        _SessionTemplate(
          WeeklySessionType.mobility,
          15,
          TrainingIntensity.low,
          '活动度与轻拉伸。',
        ),
        _SessionTemplate(
          WeeklySessionType.lowCardio,
          15,
          TrainingIntensity.low,
          '低强度有氧。',
        ),
        _SessionTemplate(
          WeeklySessionType.mobility,
          15,
          TrainingIntensity.low,
          '活动度与轻拉伸。',
        ),
        _SessionTemplate(
          WeeklySessionType.rest,
          0,
          TrainingIntensity.recovery,
          '完全休息日。',
        ),
      ],
    };
  }

  /// Counts consecutive days with explicit hard-training evidence ending
  /// immediately before [today]. Missing evidence breaks the streak.
  int _hardTrainingStreakBefore(
    List<DailyHealthSignal> history,
    DateTime today,
  ) {
    final byDay = <DateTime, DailyHealthSignal>{
      for (final signal in history) _dateOnly(signal.date): signal,
    };
    var streak = 0;
    var cursor = today.subtract(const Duration(days: 1));
    while (true) {
      final signal = byDay[cursor];
      if (signal?.hardTrainingCompleted != true) break;
      streak++;
      cursor = cursor.subtract(const Duration(days: 1));
    }
    return streak;
  }

  static String _weekdayLabel(int weekday) => switch (weekday) {
    DateTime.monday => '一',
    DateTime.tuesday => '二',
    DateTime.wednesday => '三',
    DateTime.thursday => '四',
    DateTime.friday => '五',
    DateTime.saturday => '六',
    _ => '日',
  };

  DailyMovementPlan _buildPlan({
    required BodyProfile profile,
    required BodyAssessment body,
    required RecoveryAssessment recovery,
    required UserTrack track,
    required WeeklyTrainingPlan weeklyPlan,
    required AdaptiveContext adaptiveContext,
  }) {
    final basal =
        _positive(profile.basalKcalOverride) ??
        (profile.hasCoreData
            ? estimateBasalKcal(
                sex: profile.sex,
                age: profile.age,
                heightCm: profile.heightCm,
                weightKg: profile.weightKg,
              )
            : null);
    final activityFactor =
        _activityFactors[profile.activityLevel.trim().toLowerCase()] ??
        _activityFactors['sedentary']!;
    final maintenance = basal == null ? null : basal * activityFactor;
    final intakeTarget = switch (track) {
      UserTrack.fatLoss when maintenance != null => math.max(
        basal!,
        maintenance - config.initialFatLossDeficitKcal,
      ),
      UserTrack.athlete || UserTrack.healthFirst => maintenance,
      _ => null,
    };

    final stepsTarget = switch (track) {
      UserTrack.athlete => config.athleteStepsTarget,
      UserTrack.fatLoss => config.fatLossStepsTarget,
      UserTrack.healthFirst => config.healthFirstStepsTarget,
    };
    final today = weeklyPlan.today;
    final exerciseTarget = today.minutes;
    final intensity = today.intensity;
    final notes = <String>[
      if (today.note.isNotEmpty) today.note,
      if (recovery.level == RecoveryLevel.low && !today.note.startsWith('恢复值'))
        '恢复值 ${recovery.score}/100，训练改为低强度活动，但不取消。',
    ];

    final weightForEstimate = _positive(profile.weightKg) ?? defaultWeightKg;
    final estimatedActiveBurn =
        (estimateStepBurnKcal(
              steps: stepsTarget.toDouble(),
              heightCm: profile.heightCm,
              weightKg: profile.weightKg,
            ) ??
            stepsTarget * defaultKcalPerStep) +
        exerciseTarget * weightForEstimate * 0.095;
    final configuredActiveTarget = _positive(
      adaptiveContext.previousActiveBurnTargetKcal,
    );
    final activeTarget = configuredActiveTarget ?? estimatedActiveBurn;
    if (basal == null) {
      notes.add('缺少身体资料，热量目标留空，活动消耗仅作保守估算。');
    }
    if (!profile.hasCompositionData) {
      notes.add('补充体脂率和肌肉量后，再提高身体成分判断的置信度。');
    }

    final protein = _proteinTarget(profile, track);
    final summary =
        '${track.label}轨道 · 今日${today.sessionType.label}：每日约 '
        '$stepsTarget 步、$exerciseTarget 分钟${intensity.label}活动，活动消耗目标约 '
        '${activeTarget.round()} 千卡'
        '${intakeTarget == null ? '；热量目标待补身体资料' : '，摄入目标约 ${intakeTarget.round()} 千卡'}。';
    return DailyMovementPlan(
      stepsTarget: stepsTarget,
      exerciseMinutesTarget: exerciseTarget,
      intensity: intensity,
      activeBurnTargetKcal: activeTarget,
      summary: summary,
      notes: List.unmodifiable(notes),
      basalKcal: basal,
      maintenanceKcal: maintenance,
      intakeTargetKcal: intakeTarget,
      protein: protein,
    );
  }

  /// Prefers lean body mass when body fat is known; otherwise falls back to
  /// body weight and says so explicitly in the output.
  ProteinTarget _proteinTarget(BodyProfile profile, UserTrack track) {
    final weight = _positive(profile.weightKg);
    if (weight == null) {
      return const ProteinTarget(
        basis: '缺少体重，暂无法估算',
        precision: ProteinPrecision.unknown,
        upgradeHint: '补充体重后才能估算蛋白质目标。',
      );
    }
    final bodyFat = _positive(profile.bodyFatPercent);
    final muscle = _positive(profile.muscleMassKg);
    if (bodyFat != null && bodyFat < 70) {
      final leanMass = weight * (1 - bodyFat / 100);
      final (minPerKg, maxPerKg) = switch (track) {
        UserTrack.athlete => (2.0, 2.6),
        UserTrack.fatLoss => (2.2, 2.8),
        UserTrack.healthFirst => (1.6, 2.0),
      };
      return ProteinTarget(
        minGrams: leanMass * minPerKg,
        maxGrams: leanMass * maxPerKg,
        basis:
            '瘦体重基准（体脂率 ${bodyFat.toStringAsFixed(1)}%，'
            '${minPerKg.toStringAsFixed(1)}–${maxPerKg.toStringAsFixed(1)} '
            'g/kg 瘦体重）',
        precision: ProteinPrecision.high,
        upgradeHint: muscle == null
            ? '已按瘦体重计算；补充肌肉量可进一步细化训练目标。'
            : '体脂率和肌肉量齐全，蛋白质目标已按瘦体重基准计算。',
      );
    }
    final (minPerKg, maxPerKg) = switch (track) {
      UserTrack.athlete => (1.6, 2.2),
      UserTrack.fatLoss => (1.6, 2.0),
      UserTrack.healthFirst => (1.2, 1.6),
    };
    return ProteinTarget(
      minGrams: weight * minPerKg,
      maxGrams: weight * maxPerKg,
      basis:
          '体重兜底（${minPerKg.toStringAsFixed(1)}–'
          '${maxPerKg.toStringAsFixed(1)} g/kg）',
      precision: ProteinPrecision.medium,
      upgradeHint: '补充体脂率后可切换为瘦体重基准，精度提升约 15%。',
    );
  }

  AdaptiveAdjustment _evaluateAdjustment({
    required DateTime asOf,
    required BodyProfile profile,
    required DailyHealthSignal today,
    required List<DailyHealthSignal> recent,
    required BodyAssessment body,
    required BehaviorAssessment behavior,
    required UserTrack track,
    required DailyMovementPlan plan,
    required AdaptiveContext adaptiveContext,
  }) {
    final trend = _weeklyWeightTrend([...recent, today]);
    final lastAdjustedOn = adaptiveContext.lastAdjustedOn == null
        ? null
        : _dateOnly(adaptiveContext.lastAdjustedOn!);
    final nextEligible = lastAdjustedOn == null
        ? _dateOnly(asOf)
        : lastAdjustedOn.add(Duration(days: config.adaptationIntervalDays));
    final previousTarget = _positive(adaptiveContext.previousCalorieTargetKcal);
    if (track != UserTrack.fatLoss) {
      return AdaptiveAdjustment(
        direction: AdaptationDirection.hold,
        recommended: false,
        explanation: '当前不是减脂主导轨道，不做周期性热量增减。',
        nextEligibleDate: nextEligible,
        weeklyWeightChangePercent: trend,
      );
    }
    if (previousTarget == null || trend == null || recent.length < 7) {
      return AdaptiveAdjustment(
        direction: AdaptationDirection.hold,
        recommended: false,
        explanation: '至少需要 7 天记录和现有热量目标，才能做趋势微调。',
        nextEligibleDate: nextEligible,
        weeklyWeightChangePercent: trend,
      );
    }
    if (body.band == BodyCompositionBand.underweight) {
      return AdaptiveAdjustment(
        direction: AdaptationDirection.hold,
        recommended: false,
        explanation: '身体成分偏轻，不继续降低热量。',
        nextEligibleDate: nextEligible,
        weeklyWeightChangePercent: trend,
      );
    }
    if (lastAdjustedOn != null && _dateOnly(asOf).isBefore(nextEligible)) {
      return AdaptiveAdjustment(
        direction: AdaptationDirection.hold,
        recommended: false,
        explanation: '距离上次调整不足 ${config.adaptationIntervalDays} 天，先观察趋势。',
        nextEligibleDate: nextEligible,
        weeklyWeightChangePercent: trend,
      );
    }
    if (behavior.consistencyPercent < 60) {
      return AdaptiveAdjustment(
        direction: AdaptationDirection.hold,
        recommended: false,
        explanation: '记录完整度不足 60%，先不把趋势变化归因于热量目标。',
        nextEligibleDate: nextEligible,
        weeklyWeightChangePercent: trend,
      );
    }

    AdaptationDirection direction;
    int delta;
    if (trend > -config.stalledWeightLossPercentPerWeek) {
      direction = AdaptationDirection.decreaseCalories;
      delta = -config.adaptiveStepMaxKcal.round();
    } else if (trend < -config.fastWeightLossPercentPerWeek) {
      direction = AdaptationDirection.increaseCalories;
      delta = config.adaptiveStepMinKcal.round();
    } else {
      return AdaptiveAdjustment(
        direction: AdaptationDirection.hold,
        recommended: false,
        explanation: '体重趋势仍在目标区间，维持当前目标。',
        nextEligibleDate: nextEligible,
        weeklyWeightChangePercent: trend,
      );
    }

    final floor = math.max(
      (plan.basalKcal ?? previousTarget) * 1.05,
      profile.sex.trim().toLowerCase() == 'female' ? 1200.0 : 1500.0,
    );
    final proposed = math.max(floor, previousTarget + delta);
    final appliedDelta = (proposed - previousTarget).round();
    if (appliedDelta == 0) {
      return AdaptiveAdjustment(
        direction: AdaptationDirection.hold,
        recommended: false,
        explanation: '已接近保守热量下限，不再自动下调。',
        nextEligibleDate: nextEligible,
        proposedCalorieTargetKcal: proposed,
        weeklyWeightChangePercent: trend,
      );
    }
    final boundedDelta = appliedDelta.clamp(
      -config.adaptiveStepMaxKcal.round(),
      config.adaptiveStepMaxKcal.round(),
    );
    return AdaptiveAdjustment(
      direction: direction,
      recommended: true,
      explanation:
          '周体重变化 ${trend.toStringAsFixed(2)}%，建议'
          '${direction == AdaptationDirection.decreaseCalories ? '下调' : '上调'} '
          '${boundedDelta.abs()} 千卡；这是建议，不自动覆盖用户目标。',
      nextEligibleDate: _dateOnly(asOf)
          .add(Duration(days: config.adaptationIntervalDays)),
      deltaKcal: boundedDelta,
      proposedCalorieTargetKcal: previousTarget + boundedDelta,
      weeklyWeightChangePercent: trend,
    );
  }

  double? _weeklyWeightTrend(List<DailyHealthSignal> signals) {
    final samples =
        signals.where((day) => (_positive(day.weightKg) ?? 0) > 0).toList()
          ..sort((a, b) => a.date.compareTo(b.date));
    if (samples.length < 4) return null;
    final firstCount = math.min(3, samples.length ~/ 2);
    final lastCount = firstCount;
    final first = samples.take(firstCount).toList();
    final last = samples.skip(samples.length - lastCount).toList();
    final firstWeight = _average([
      for (final sample in first) sample.weightKg!,
    ]);
    final lastWeight = _average([for (final sample in last) sample.weightKg!]);
    final firstDay = _dateOnly(first.first.date);
    final lastDay = _dateOnly(last.last.date);
    final intervalDays = lastDay.difference(firstDay).inDays;
    if (firstWeight == null ||
        lastWeight == null ||
        firstWeight <= 0 ||
        intervalDays <= 0) {
      return null;
    }
    return (lastWeight - firstWeight) / firstWeight * 100 * 7 / intervalDays;
  }

  /// Ranks missing inputs by how much they change the current track's
  /// decision. Gains are deterministic estimates, not measured outcomes.
  DataValueRanking _rankDataGaps({
    required BodyProfile profile,
    required DailyHealthSignal today,
    required List<DailyHealthSignal> recent,
    required UserTrack track,
  }) {
    final items = <DataGapItem>[];
    void add(String field, String label, int gain, String reason) {
      items.add(
        DataGapItem(
          field: field,
          label: label,
          impact: gain >= 10
              ? DataGapImpact.high
              : gain >= 5
              ? DataGapImpact.medium
              : DataGapImpact.low,
          confidenceGainPercent: gain,
          reason: reason,
        ),
      );
    }

    if (!profile.hasCoreData) {
      add(
        'coreProfile',
        '性别、年龄、身高、体重',
        25,
        '缺少核心身体资料，无法计算基础代谢和摄入目标，所有轨道的结论都会受影响。',
      );
    }
    if (_positive(profile.bodyFatPercent) == null) {
      add(
        'bodyFat',
        '体脂率',
        switch (track) {
          UserTrack.athlete => 10,
          UserTrack.fatLoss => 18,
          UserTrack.healthFirst => 6,
        },
        switch (track) {
          UserTrack.athlete => '运动表现轨道用体脂判断体重变化来自脂肪还是肌肉。',
          UserTrack.fatLoss => '减脂轨道依赖体成分判断热量缺口是否安全。',
          UserTrack.healthFirst => '健康优先轨道只用体脂做长期趋势参考。',
        },
      );
    }
    if (_positive(profile.muscleMassKg) == null) {
      add(
        'muscleMass',
        '肌肉量',
        switch (track) {
          UserTrack.athlete => 14,
          UserTrack.fatLoss => 9,
          UserTrack.healthFirst => 4,
        },
        switch (track) {
          UserTrack.athlete => '运动表现轨道需要肌肉量判断训练刺激和重组空间。',
          UserTrack.fatLoss => '肌肉量用于区分减脂与体重重组，避免只掉体重。',
          UserTrack.healthFirst => '健康优先轨道对肌肉量要求较低，仅作参考。',
        },
      );
    }
    if (today.sleepHours == null) {
      add(
        'sleepHours',
        '睡眠时长',
        switch (track) {
          UserTrack.athlete => 8,
          UserTrack.fatLoss => 5,
          UserTrack.healthFirst => 3,
        },
        switch (track) {
          UserTrack.athlete => '睡眠决定恢复门控，直接影响高强度日是否执行。',
          UserTrack.fatLoss => '睡眠影响恢复和训练完成率。',
          UserTrack.healthFirst => '只影响恢复门控阈值。',
        },
      );
    }
    if (today.hrvMs == null) {
      add(
        'hrv',
        'HRV',
        switch (track) {
          UserTrack.athlete => 10,
          UserTrack.fatLoss => 6,
          UserTrack.healthFirst => 4,
        },
        switch (track) {
          UserTrack.athlete => 'HRV 是判断恢复与高强度日门控的核心信号。',
          UserTrack.fatLoss => 'HRV 帮助判断今天是否适合按计划完成训练。',
          UserTrack.healthFirst => 'HRV 只用于保守估算恢复状态。',
        },
      );
    }
    if (today.restingHeartRate == null) {
      add('restingHeartRate', '静息心率', switch (track) {
        UserTrack.athlete => 6,
        UserTrack.fatLoss => 4,
        UserTrack.healthFirst => 3,
      }, '静息心率与个人基线一起用于恢复门控。');
    }
    if (today.stressScore == null) {
      add('stressScore', '压力值', switch (track) {
        UserTrack.athlete => 4,
        UserTrack.fatLoss => 3,
        UserTrack.healthFirst => 2,
      }, '压力值用于补充恢复判断，缺失时只是少一层参考。');
    }
    final weightSamples = [
      for (final day in recent) _positive(day.weightKg),
      _positive(today.weightKg),
    ].whereType<double>().length;
    if (weightSamples < 4) {
      add(
        'weightTrend',
        '连续体重记录',
        switch (track) {
          UserTrack.athlete => 6,
          UserTrack.fatLoss => 12,
          UserTrack.healthFirst => 4,
        },
        switch (track) {
          UserTrack.athlete => '体重趋势帮助判断训练期体重变化来自肌肉还是脂肪。',
          UserTrack.fatLoss => '减脂轨道需要连续体重样本才能做 7 天趋势微调。',
          UserTrack.healthFirst => '体重趋势只作长期健康参考。',
        },
      );
    }
    if (today.proteinIntakeGrams == null || today.proteinTargetGrams == null) {
      add(
        'protein',
        '蛋白质摄入与目标',
        switch (track) {
          UserTrack.athlete => 6,
          UserTrack.fatLoss => 7,
          UserTrack.healthFirst => 3,
        },
        switch (track) {
          UserTrack.athlete => '蛋白质达标率是升级运动表现轨道的证据之一。',
          UserTrack.fatLoss => '蛋白质摄入决定减脂时能否保留肌肉。',
          UserTrack.healthFirst => '蛋白质只作营养结构参考。',
        },
      );
    }
    if (today.strengthTrainingPlanned == null ||
        today.strengthTrainingCompleted == null) {
      add('strengthTraining', '抗阻训练完成情况', switch (track) {
        UserTrack.athlete => 4,
        UserTrack.fatLoss => 5,
        UserTrack.healthFirst => 2,
      }, '抗阻完成率是判断能否升级运动表现轨道的必要证据。');
    }
    if (today.hardTrainingCompleted == null) {
      add('hardTraining', '高强度训练完成记录', switch (track) {
        UserTrack.athlete => 7,
        UserTrack.fatLoss => 4,
        UserTrack.healthFirst => 2,
      }, '缺少高强度完成记录，周模板无法识别连续硬训练并插入恢复日。');
    }
    if (!today.hasActivityData) {
      add('activity', '当日活动数据', switch (track) {
        UserTrack.athlete => 4,
        UserTrack.fatLoss => 6,
        UserTrack.healthFirst => 8,
      }, '没有活动数据，行为分群只能按最低置信度处理。');
    }
    if (recent.length < config.minHistoryDaysForPersonalization) {
      add(
        'history',
        '至少 ${config.minHistoryDaysForPersonalization} 天活动记录',
        10,
        '历史记录不足，行为分群无法定型，计划只能保守处理。',
      );
    }

    items.sort((a, b) {
      final byGain = b.confidenceGainPercent.compareTo(a.confidenceGainPercent);
      if (byGain != 0) return byGain;
      return a.field.compareTo(b.field);
    });
    final summary = items.isEmpty
        ? '当前${track.label}轨道所需数据已齐全，继续保持记录即可。'
        : '按对${track.label}轨道的影响排序，优先补全 '
              '${items.take(2).map((item) => item.label).join('、')}，'
              '预计可明显提升判断置信度。';
    return DataValueRanking(items: List.unmodifiable(items), summary: summary);
  }

  List<String> _dataGaps(
    BodyProfile profile,
    DailyHealthSignal today,
    List<DailyHealthSignal> recent,
    RecoveryAssessment recovery,
  ) {
    return List.unmodifiable([
      if (!profile.hasCoreData) '身体资料缺少性别、年龄、身高或体重，无法可靠计算基础代谢。',
      if (!profile.hasCompositionData) '缺少体脂率和肌肉量，身体成分判断置信度较低。',
      if (recent.length < config.minHistoryDaysForPersonalization)
        '历史记录不足 ${config.minHistoryDaysForPersonalization} 天，行为分群暂不定型。',
      if (!today.hasRecoveryData && recovery.level == RecoveryLevel.unknown)
        '今天没有睡眠、HRV、静息心率或压力数据，恢复门控只能保守处理。',
      if ((today.weightKg ?? 0) <= 0) '今天没有体重样本，趋势调整只能使用历史体重。',
    ]);
  }

  IntelligenceConfidence _overallConfidence({
    required BodyProfile profile,
    required List<DailyHealthSignal> recent,
    required RecoveryAssessment recovery,
    required TrackDecision track,
  }) {
    if (!profile.hasCoreData ||
        recent.length < config.minHistoryDaysForPersonalization) {
      return IntelligenceConfidence.low;
    }
    if (profile.hasCompositionData &&
        recent.length >= 7 &&
        recovery.confidence != IntelligenceConfidence.low &&
        track.confidence == IntelligenceConfidence.high) {
      return IntelligenceConfidence.high;
    }
    return IntelligenceConfidence.medium;
  }

  String _primaryAction({
    required DailyHealthSignal today,
    required RecoveryAssessment recovery,
    required BehaviorAssessment behavior,
    required TrackDecision track,
    required DailyMovementPlan plan,
    required WeeklyTrainingPlan weeklyPlan,
    required List<String> dataGaps,
  }) {
    if (weeklyPlan.today.sessionType == WeeklySessionType.rest) {
      return '今天是休息日，只保持日常活动，走到 ${plan.stepsTarget} 步即可，不加练。';
    }
    if (recovery.level == RecoveryLevel.low) {
      return '今天把训练换成 ${plan.exerciseMinutesTarget} 分钟低强度'
          '（${plan.intensity.label}），优先把步数走到 ${plan.stepsTarget}。';
    }
    if (behavior.pattern == BehaviorPattern.atRisk) {
      return '先完成一个最小动作：散步 5 分钟或走到 '
          '${math.min(plan.stepsTarget, 2000)} 步。';
    }
    final intake = _positive(today.intakeKcal);
    final intakeTarget = plan.intakeTargetKcal;
    if (intake != null && intakeTarget != null && intake > intakeTarget) {
      return '今天已比摄入目标多 ${(intake - intakeTarget).round()} 千卡，'
          '下一餐优先蛋白质和蔬菜。';
    }
    if (dataGaps.isNotEmpty && !dataGaps.first.startsWith('缺少体脂')) {
      return dataGaps.first;
    }
    return '按 ${plan.stepsTarget} 步、${plan.exerciseMinutesTarget} 分钟'
        '${plan.intensity.label}活动执行，今天先不额外加量。';
  }

  List<String> _secondaryActions({
    required DailyHealthSignal today,
    required DailyMovementPlan plan,
    required AdaptiveAdjustment adjustment,
    required UserTrack track,
    required WeeklyTrainingPlan weeklyPlan,
    required DataValueRanking dataValueRanking,
  }) {
    final actions = <String>[
      if (plan.protein.isAvailable)
        '蛋白质参考 ${plan.proteinTargetGramsMin!.round()}-'
            '${plan.proteinTargetGramsMax!.round()} g'
            '（${plan.protein.basis}），热量之外也要看结构。',
      if (track == UserTrack.athlete) '高强度日前优先保证睡眠和恢复，不连续堆叠高强度。',
      if (weeklyPlan.today.isHardDay)
        '今天是本周高强度日，readiness '
            '${weeklyPlan.today.hardGatePassed == true ? '已通过' : '未通过'}；'
            '未通过时只降强度，槽位保留。'
      else if (weeklyPlan.today.isRecoveryDay)
        '今天是${weeklyPlan.today.sessionType.label}，保持低强度活动即可。'
      else if (weeklyPlan.remainingHardDays > 0)
        '本周还有 ${weeklyPlan.remainingHardDays} 个高强度日，'
            '下次恢复日 ${weeklyPlan.nextRecoveryDay == null ? '未安排' : _monthDay(weeklyPlan.nextRecoveryDay!)}。'
      else if (weeklyPlan.nextRecoveryDay != null)
        '下次恢复日 ${_monthDay(weeklyPlan.nextRecoveryDay!)}。',
      if (dataValueRanking.isNotEmpty)
        '补全${dataValueRanking.items.first.label}对当前轨道帮助最大，'
            '预计置信度 +${dataValueRanking.items.first.confidenceGainPercent}%。',
      if ((_positive(today.steps) ?? 0) < plan.stepsTarget)
        '当前 ${(_positive(today.steps) ?? 0).round()} 步，'
            '还差 ${math.max(0, plan.stepsTarget - (_positive(today.steps) ?? 0).round())} 步。',
      if (adjustment.recommended) adjustment.explanation,
    ];
    return List.unmodifiable(actions);
  }

  String _summary(
    TrackDecision track,
    RecoveryAssessment recovery,
    WeeklyTrainingPlan weeklyPlan,
    DailyMovementPlan plan,
  ) {
    return '${track.track.label} · ${recovery.level.label} · '
        '今日${weeklyPlan.today.sessionType.label} · '
        '${plan.stepsTarget} 步 / ${plan.exerciseMinutesTarget} 分钟';
  }

  static String _monthDay(DateTime value) => '${value.month}月${value.day}日';

  static DateTime _dateOnly(DateTime value) =>
      DateTime(value.year, value.month, value.day);

  static double? _positive(double? value) =>
      value != null && value > 0 ? value : null;

  static double? _median(List<double?> values) {
    final clean = values.whereType<double>().toList()..sort();
    if (clean.isEmpty) return null;
    final middle = clean.length ~/ 2;
    return clean.length.isOdd
        ? clean[middle]
        : (clean[middle - 1] + clean[middle]) / 2;
  }

  static double? _average(List<double> values) {
    if (values.isEmpty) return null;
    return values.reduce((a, b) => a + b) / values.length;
  }
}

class _TrackResolution {
  const _TrackResolution({required this.decision, required this.stability});

  final TrackDecision decision;
  final TrackStability stability;
}

class _TrackGate {
  const _TrackGate({required this.blockers});

  final List<String> blockers;
}

class _TrackRisk {
  const _TrackRisk({required this.shouldDowngrade, required this.reasons});

  final bool shouldDowngrade;
  final List<String> reasons;
}

class _AthleteEvidence {
  const _AthleteEvidence({required this.blockers});

  final List<String> blockers;
}

class _SessionTemplate {
  const _SessionTemplate(this.type, this.minutes, this.intensity, this.note);

  final WeeklySessionType type;
  final int minutes;
  final TrainingIntensity intensity;
  final String note;
}
