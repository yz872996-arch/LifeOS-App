import '../../../core/ui/format.dart';
import '../domain/energy_math.dart';
import '../domain/overview.dart';

/// 云端建议到达前的本地兜底。保持短句、只谈健康，云端结果到达后直接替换。
String localOverviewAdvice(Overview overview, String key) {
  return switch (key) {
    'energy' => _energyAdvice(overview),
    'burned' => _stepsAdvice(_steps(overview)),
    'intake' => _intakeAdvice(overview),
    'water' => _waterAdvice(overview.waterMl.toDouble()),
    'steps' => _stepsAdvice(_steps(overview)),
    'hr' => _heartRateAdvice(
      _metric(overview, 'avg_hr') ?? overview.vitals.hr?.value,
    ),
    'stress' => _stressAdvice(overview.vitals.stress?.score),
    'sleep' => _sleepAdvice(
      overview.sleep.hours ?? _metric(overview, 'sleep_hours'),
    ),
    'resting_hr' => _restingAdvice(
      _metric(overview, 'resting_hr') ?? overview.vitals.resting?.value,
    ),
    'active_kcal' => _activeAdvice(_metric(overview, 'active_kcal')),
    'exercise_min' => _exerciseAdvice(_metric(overview, 'exercise_min')),
    'hrv' => _hrvAdvice(_metric(overview, 'hrv')),
    'weight_kg' => _weightAdvice(_metric(overview, 'weight_kg')),
    _ => '',
  };
}

String mergedAdvice(OverviewInsight? insight, Overview overview, String key) {
  final cloud = insight?.items[key]?.trim();
  return cloud == null || cloud.isEmpty || _isVague(cloud)
      ? localOverviewAdvice(overview, key)
      : cloud;
}

/// 只给一句“保持好习惯”这类没有数字、没有动作的空话时，改用本地精确建议。
bool _isVague(String text) {
  final clean = text.replaceAll(RegExp(r'\s+'), '');
  if (RegExp(r'\d').hasMatch(clean)) return false;
  const fillers = [
    '继续保持',
    '保持良好',
    '注意休息',
    '继续努力',
    '状态不错',
    '整体良好',
    '均衡饮食',
    '适量运动',
  ];
  return clean.length <= 18 || fillers.any(clean.contains);
}

String _energyAdvice(Overview overview) {
  final energy = overview.energy;
  final intake = energy.intake;
  final breakdown = computeEnergyBreakdown(overview);
  final allBurn = breakdown.totalBurn ?? breakdown.dailyNeed;
  if (intake > 0 && allBurn != null && allBurn > 0) {
    final diff = intake - allBurn;
    if (diff > 0) {
      return '今天摄入 ${fmtNumber(intake)} 千卡，全部消耗 ${fmtNumber(allBurn)}，'
          '多出 ${fmtNumber(diff)}；晚餐减少约 ${fmtNumber(diff.clamp(0, 600))} 千卡。';
    }
    return '今天摄入 ${fmtNumber(intake)} 千卡，全部消耗 ${fmtNumber(allBurn)}，'
        '仍有 ${fmtNumber(-diff)} 千卡缺口；不饿的话不必硬补。';
  }
  final steps = _steps(overview);
  if (steps > 0) {
    final gap = (8000 - steps).clamp(0, 8000).toDouble();
    return gap > 0
        ? '今天 ${fmtNumber(steps)} 步，距 8,000 步还差 ${fmtNumber(gap)} 步，'
              '约再走 ${_walkMinutes(gap)} 分钟。'
        : '今天 ${fmtNumber(steps)} 步已过 8,000 步，保持日常走动即可。';
  }
  if (!energy.profileReady) {
    return '补全身高、体重、年龄后，基础代谢和活动目标会按你的数据重算。';
  }
  return '今天还没有步数或饮食记录；先记一餐，我才能给出具体差值。';
}

String _intakeAdvice(Overview overview) {
  final intake = overview.energy.intake;
  final target = overview.energy.targetKcal;
  if (intake <= 0) return '今天还没有饮食记录，记一餐后我给出还差多少。';
  if (target != null && target > 0) {
    final diff = (intake - target).abs();
    return intake > target
        ? '已摄入 ${fmtNumber(intake)} 千卡，比目标 ${fmtNumber(target)} 多 '
              '${fmtNumber(diff)}，下一餐减掉这部分。'
        : '已摄入 ${fmtNumber(intake)} 千卡，离目标 ${fmtNumber(target)} 还有 '
              '${fmtNumber(diff)}。';
  }
  return '已摄入 ${fmtNumber(intake)} 千卡；补全每日目标后可以算出剩余额度。';
}

String _stepsAdvice(double steps) {
  if (steps <= 0) return '今天还没有步数记录，先确认手表或手机在同步。';
  if (steps >= 8000) return '今天 ${fmtNumber(steps)} 步，已超过 8,000 步目标。';
  final gap = 8000 - steps;
  return '今天 ${fmtNumber(steps)} 步，距 8,000 步还差 ${fmtNumber(gap)} 步，'
      '约再走 ${_walkMinutes(gap)} 分钟。';
}

String _heartRateAdvice(double? hr) {
  if (hr == null) return '今天还没有心率样本，确认手表贴紧手腕后再同步。';
  if (hr > 110) {
    return '今日平均心率 ${fmtNumber(hr)} bpm，偏高；静坐 3 分钟后复测，仍高于 100 再考虑就医。';
  }
  if (hr < 50) {
    return '今日平均心率 ${fmtNumber(hr)} bpm，偏低；若头晕或乏力先坐下复测，无症状可继续观察。';
  }
  return '今日平均心率 ${fmtNumber(hr)} bpm，处在日常区间；不需要额外处理。';
}

String _stressAdvice(int? score) {
  if (score == null) return 'HRV 数据还不够，先继续佩戴手表。';
  if (score >= 75) {
    return '压力值 $score/100，偏高；现在做 2 分钟 4 秒吸气、6 秒呼气，再决定是否训练。';
  }
  if (score >= 60) {
    return '压力值 $score/100，略高；午后安排 10 分钟散步或闭眼休息。';
  }
  return '压力值 $score/100，恢复状态正常；今晚按平时时间睡即可。';
}

String _sleepAdvice(double? hours) {
  if (hours == null) return '昨晚睡眠还没同步，先确认手表戴着睡。';
  if (hours < 6) {
    return '昨晚睡了 ${fmtNumber(hours, fraction: 1)} 小时，比 7 小时少 '
        '${fmtNumber(7 - hours, fraction: 1)} 小时；今晚提前 30 分钟上床。';
  }
  if (hours < 7) {
    return '昨晚睡了 ${fmtNumber(hours, fraction: 1)} 小时，略少；今天训练强度降一档。';
  }
  if (hours > 9.5) {
    return '昨晚睡了 ${fmtNumber(hours, fraction: 1)} 小时，偏长；起床后先见 10 分钟自然光。';
  }
  return '昨晚睡了 ${fmtNumber(hours, fraction: 1)} 小时，落在 7-9 小时区间。';
}

String _restingAdvice(double? value) {
  if (value == null) return '静息心率还没同步，今晚睡前再看一次。';
  if (value >= 85) {
    return '静息心率 ${fmtNumber(value)} bpm，偏高；今天只做低强度活动，并多喝水。';
  }
  if (value >= 75) {
    return '静息心率 ${fmtNumber(value)} bpm，略高；把今天的高强度训练改成快走。';
  }
  return '静息心率 ${fmtNumber(value)} bpm，处在正常区间。';
}

String _activeAdvice(double? kcal) {
  if (kcal == null || kcal <= 0) return '今天还没有活动消耗记录。';
  if (kcal >= 500) {
    return '活动消耗 ${fmtNumber(kcal)} 千卡，已达标；运动后补 300-500 ml 水。';
  }
  if (kcal < 200) {
    return '活动消耗 ${fmtNumber(kcal)} 千卡，距 500 还差 ${fmtNumber(500 - kcal)}；'
        '再快走 ${_walkMinutes(500 - kcal)} 分钟。';
  }
  return '活动消耗 ${fmtNumber(kcal)} 千卡，再补 ${fmtNumber(500 - kcal)} 到 500 目标。';
}

String _exerciseAdvice(double? minutes) {
  if (minutes == null || minutes <= 0) return '今天还没有锻炼记录；先安排 10 分钟快走。';
  if (minutes >= 30) return '今天锻炼 ${fmtNumber(minutes)} 分钟，已到 30 分钟目标。';
  return '今天锻炼 ${fmtNumber(minutes)} 分钟，距 30 分钟还差 '
      '${fmtNumber(30 - minutes)} 分钟。';
}

String _hrvAdvice(double? value) {
  if (value == null) return 'HRV 还没同步，先别据此判断恢复。';
  if (value < 30) {
    return 'HRV ${fmtNumber(value, fraction: 0)} ms，偏低；今天把训练强度降到平时的 70%。';
  }
  return 'HRV ${fmtNumber(value, fraction: 0)} ms，在可用范围；按原计划训练。';
}

String _weightAdvice(double? value) {
  if (value == null) return '体重还没记录，固定晨起后测量更可比。';
  return '体重 ${fmtNumber(value, fraction: 1)} kg；单日波动不算趋势，看 7 天平均。';
}

String _waterAdvice(double ml) {
  if (ml < 1000) {
    return '今天饮水 ${fmtNumber(ml)} ml，距 2,000 ml 还差 ${fmtNumber(2000 - ml)}；'
        '下一小时先喝 300 ml。';
  }
  if (ml < 1600) {
    return '今天饮水 ${fmtNumber(ml)} ml，距 2,000 ml 还差 ${fmtNumber(2000 - ml)}。';
  }
  return '今天饮水 ${fmtNumber(ml)} ml，接近或达到 2,000 ml。';
}

double _steps(Overview overview) {
  final energy = overview.energy;
  if (energy.steps > 0) return energy.steps;
  return _metric(overview, 'steps') ?? 0;
}

/// 按常见步速 100 步/分钟估算还需走多久。
String _walkMinutes(double stepsOrKcal) {
  final minutes = (stepsOrKcal / 100).ceil();
  return '$minutes';
}

double? _metric(Overview overview, String key) {
  for (final metric in overview.metrics) {
    if (metric.key == key) return metric.value;
  }
  return null;
}
