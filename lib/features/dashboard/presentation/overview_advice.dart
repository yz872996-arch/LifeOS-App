import '../domain/overview.dart';

/// 云端建议到达前的本地兜底。保持短句、只谈健康，云端结果到达后直接替换。
String localOverviewAdvice(Overview overview, String key) {
  final energy = overview.energy;
  return switch (key) {
    'energy' => _energyAdvice(energy),
    'burned' => _stepsAdvice(energy.steps),
    'intake' => _energyAdvice(energy),
    'water' => _waterAdvice(overview.waterMl.toDouble()),
    'steps' => _stepsAdvice(energy.steps),
    'hr' => _heartRateAdvice(overview.vitals.hr?.value),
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
    _ => '继续记录，连续几天后我能看出更可靠的趋势。',
  };
}

String mergedAdvice(OverviewInsight? insight, Overview overview, String key) {
  final cloud = insight?.items[key]?.trim();
  return cloud == null || cloud.isEmpty
      ? localOverviewAdvice(overview, key)
      : cloud;
}

String _energyAdvice(Energy energy) {
  if (!energy.profileReady) {
    return '补全身高、体重和年龄后，总消耗会更准确。';
  }
  if (energy.intake > 0 &&
      energy.activityBurnKcal > 0 &&
      energy.intake > energy.activityBurnKcal) {
    return '摄入高于今天的活动消耗，晚餐清淡些。';
  }
  if (energy.exerciseMinutes <= 0 && energy.steps < 3000) {
    return '活动量还少，饭后走十几分钟就够。';
  }
  return '摄入与活动消耗平衡，按计划吃就好。';
}

String _stepsAdvice(double steps) {
  if (steps >= 8000) return '今天活动量已达标，保持这个节奏。';
  if (steps >= 4000) return '再走一段，今天就能接近目标。';
  return '起身走十分钟，先把活动量拉起来。';
}

String _heartRateAdvice(double? hr) {
  if (hr == null) return '等手表同步一次心率后再看。';
  if (hr > 110) return '心率偏高，先停下休息两分钟。';
  if (hr < 50) return '心率偏低，若头晕就先坐下复测。';
  return '心率平稳，保持正常活动。';
}

String _stressAdvice(int? score) {
  if (score == null) return 'HRV 数据还不够，先继续佩戴手表。';
  if (score >= 75) return '压力偏高，做两分钟慢呼吸再继续。';
  if (score >= 60) return '压力有些抬头，午后留十分钟放松。';
  return '恢复状态不错，今晚按点休息。';
}

String _sleepAdvice(double? hours) {
  if (hours == null) return '今晚固定一个上床时间，先稳住睡眠。';
  if (hours < 6) return '睡眠偏短，今晚尽量提前半小时睡。';
  if (hours < 7) return '睡眠略少，今天别把训练排得太满。';
  if (hours > 9.5) return '睡眠偏长，起床后先见见自然光。';
  return '睡眠时长合适，继续保持规律。';
}

String _restingAdvice(double? value) {
  if (value == null) return '静息心率还没同步，今晚再看一次。';
  if (value >= 85) return '静息心率偏高，今天优先休息和补水。';
  if (value >= 75) return '静息心率略高，减少一次高强度训练。';
  return '静息心率平稳，恢复状态正常。';
}

String _activeAdvice(double? kcal) {
  if (kcal == null) return '等待今天的活动能量同步。';
  if (kcal >= 500) return '活动消耗不错，记得补够水和蛋白质。';
  if (kcal < 200) return '活动能量偏少，今天再安排一次散步。';
  return '活动消耗适中，保持日常走动。';
}

String _exerciseAdvice(double? minutes) {
  if (minutes == null) return '今天还没有锻炼记录，安排十分钟也好。';
  if (minutes >= 30) return '锻炼时长达标，今晚注意放松拉伸。';
  return '再补十分钟轻运动，今天更完整。';
}

String _hrvAdvice(double? value) {
  if (value == null) return 'HRV 还没同步，先别据此判断恢复。';
  if (value < 30) return 'HRV 偏低，今天降低训练强度。';
  return 'HRV 在可用范围，按身体感觉安排训练。';
}

String _weightAdvice(double? value) {
  if (value == null) return '体重还没记录，固定晨起后测量更可比。';
  return '看一周趋势就够了，别被单日波动影响。';
}

String _waterAdvice(double ml) {
  if (ml < 1000) return '饮水偏少，下一小时先补一杯水。';
  if (ml < 1600) return '再补两杯水，今天会更接近目标。';
  return '饮水节奏不错，运动后记得继续补。';
}

double? _metric(Overview overview, String key) {
  for (final metric in overview.metrics) {
    if (metric.key == key) return metric.value;
  }
  return null;
}
