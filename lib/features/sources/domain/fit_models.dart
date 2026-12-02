/// 设备接入评估的输入与输出模型。
enum FitVendor {
  honor('荣耀手表 / 手环', 'honor'),
  huawei('华为手表 / 手环', 'huawei'),
  xiaomi('小米手环 / 手表', 'xiaomi'),
  apple('Apple Watch', 'apple'),
  ble('标准蓝牙设备', 'ble'),
  phoneOnly('只用手机自身', 'phone_only'),
  unknown('暂不确定', 'unknown');

  const FitVendor(this.label, this.id);

  final String label;
  final String id;
}

enum FitMetric {
  steps('步数'),
  heartRate('心率'),
  sleep('睡眠'),
  spo2('血氧'),
  hrv('HRV'),
  stress('压力'),
  calories('消耗'),
  workout('运动记录'),
  bloodPressure('血压'),
  bloodGlucose('血糖'),
  weight('体重体脂'),
  temperature('体温');

  const FitMetric(this.label);

  final String label;
}

enum FitLatency {
  realtime('秒级', '后台也要接近实时'),
  nearRealtime('分钟级', '几分钟到十几分钟'),
  periodic('小时级', '每小时汇总一次即可');

  const FitLatency(this.label, this.hint);

  final String label;
  final String hint;
}

enum EntityStatus {
  yes('有企业主体'),
  no('没有'),
  unknown('不确定');

  const EntityStatus(this.label);

  final String label;
}

class FitAnswers {
  const FitAnswers({
    this.vendor = FitVendor.unknown,
    this.deviceName = '',
    this.metrics = const {
      FitMetric.steps,
      FitMetric.heartRate,
      FitMetric.sleep,
    },
    this.latency = FitLatency.nearRealtime,
    this.entity = EntityStatus.unknown,
    this.pairedToPhone,
  });

  final FitVendor vendor;
  final String deviceName;
  final Set<FitMetric> metrics;
  final FitLatency latency;
  final EntityStatus entity;

  /// null 表示还没回答。
  final bool? pairedToPhone;

  FitAnswers copyWith({
    FitVendor? vendor,
    String? deviceName,
    Set<FitMetric>? metrics,
    FitLatency? latency,
    EntityStatus? entity,
    bool? pairedToPhone,
    bool clearPaired = false,
  }) {
    return FitAnswers(
      vendor: vendor ?? this.vendor,
      deviceName: deviceName ?? this.deviceName,
      metrics: metrics ?? this.metrics,
      latency: latency ?? this.latency,
      entity: entity ?? this.entity,
      pairedToPhone: clearPaired ? null : (pairedToPhone ?? this.pairedToPhone),
    );
  }

  Map<String, dynamic> toJson() => {
    'vendor': vendor.id,
    'device_name': deviceName,
    'metrics': metrics.map((m) => m.name).toList(),
    'latency': latency.name,
    'entity': entity.name,
    'paired_to_phone': pairedToPhone,
  };
}

enum FitVerdict {
  ready('可直接接入'),
  conditional('需申请或适配'),
  blocked('暂不可行');

  const FitVerdict(this.label);

  final String label;
}

enum FindingLevel { good, info, warn, blocker }

class FitFinding {
  const FitFinding(this.level, this.title, this.detail);

  final FindingLevel level;
  final String title;
  final String detail;
}

enum PathStatus { available, conditional, blocked }

class FitPath {
  const FitPath({
    required this.name,
    required this.status,
    required this.detail,
  });

  final String name;
  final PathStatus status;
  final String detail;
}

class FitAssessment {
  const FitAssessment({
    required this.score,
    required this.verdict,
    required this.headline,
    required this.primaryPath,
    required this.fallbackPath,
    required this.paths,
    required this.findings,
    required this.nextSteps,
    required this.effortDaysMin,
    required this.effortDaysMax,
    required this.confidence,
  });

  final int score;
  final FitVerdict verdict;
  final String headline;
  final String primaryPath;
  final String fallbackPath;
  final List<FitPath> paths;
  final List<FitFinding> findings;
  final List<String> nextSteps;
  final int effortDaysMin;
  final int effortDaysMax;

  /// high / medium / low
  final String confidence;

  Map<String, dynamic> toJson() => {
    'score': score,
    'verdict': verdict.name,
    'headline': headline,
    'primary_path': primaryPath,
    'fallback_path': fallbackPath,
    'paths': [
      for (final p in paths)
        {'name': p.name, 'status': p.status.name, 'detail': p.detail},
    ],
    'findings': [
      for (final f in findings)
        {'level': f.level.name, 'title': f.title, 'detail': f.detail},
    ],
    'next_steps': nextSteps,
    'effort_days': [effortDaysMin, effortDaysMax],
    'confidence': confidence,
  };
}
