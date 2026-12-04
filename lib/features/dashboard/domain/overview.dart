double? _asDouble(dynamic value) => value is num ? value.toDouble() : null;

double _asDouble0(dynamic value) => _asDouble(value) ?? 0;

int _asInt(dynamic value) => value is num ? value.round() : 0;

DateTime? _parseDate(dynamic value) {
  final parsed = DateTime.tryParse((value ?? '').toString().trim());
  if (parsed == null) return null;
  final local = parsed.isUtc ? parsed.toLocal() : parsed;
  return DateTime(local.year, local.month, local.day);
}

DateTime _asDate(dynamic value, {DateTime? fallback}) {
  final result = _parseDate(value) ?? fallback ?? DateTime.now();
  return DateTime(result.year, result.month, result.day);
}

class Overview {
  const Overview({
    required this.date,
    required this.isToday,
    required this.previousDate,
    required this.nextDate,
    required this.energy,
    required this.sleep,
    required this.meals,
    required this.waterMl,
    required this.workouts,
    required this.expenses,
    required this.money,
    required this.metrics,
    this.hasRecentHrv24h = false,
    this.vitals = const Vitals(),
    this.advice,
  });

  final DateTime date;
  final bool isToday;
  final DateTime previousDate;
  final DateTime nextDate;
  final Energy energy;
  final SleepSummary sleep;
  final List<MealGroup> meals;
  final int waterMl;
  final List<Workout> workouts;
  final List<Expense> expenses;
  final MoneySummary money;
  final List<Metric> metrics;
  final bool hasRecentHrv24h;
  final Vitals vitals;
  final Advice? advice;

  /// 传给整页 AI 建议请求的本地指纹。任何健康数值变化都会换一个新请求，
  /// 数值不变时 provider 直接复用，避免日期选择器或重建触发重复生成。
  String get insightFingerprint {
    final metricParts = [
      for (final metric in [...metrics]..sort((a, b) => a.key.compareTo(b.key)))
        '${metric.key}=${metric.value ?? ''}',
    ];
    return [
      _dayKey(date),
      'e:${energy.intake}/${energy.burned}/'
          '${energy.activityBurnKcal}/${energy.exerciseBurnKcal}/'
          '${energy.stepsBurnKcal}/${energy.exerciseMinutes}/${energy.steps}',
      's:${sleep.hours ?? ''}',
      'w:$waterMl',
      'hr:${vitals.hr?.value ?? ''}@${vitals.hr?.at ?? ''}',
      'r:${vitals.resting?.value ?? ''}@${vitals.resting?.at ?? ''}',
      'hrv:${vitals.hrv?.value ?? ''}@${vitals.hrv?.at ?? ''}',
      'st:${vitals.stress?.score ?? ''}',
      metricParts.join(','),
    ].join('|');
  }

  bool get isEmpty =>
      meals.isEmpty &&
      workouts.isEmpty &&
      expenses.isEmpty &&
      metrics.isEmpty &&
      energy.intake == 0 &&
      waterMl == 0;

  /// 趋势图里某天请求失败时的占位，避免整页报错。
  factory Overview.empty(DateTime day) {
    final date = DateTime(day.year, day.month, day.day);
    return Overview(
      date: date,
      isToday: false,
      previousDate: date.subtract(const Duration(days: 1)),
      nextDate: date.add(const Duration(days: 1)),
      energy: const Energy(
        bmr: null,
        tdee: null,
        targetKcal: null,
        intake: 0,
        burned: 0,
        remainingKcal: null,
        spent: 0,
        profileReady: false,
      ),
      sleep: const SleepSummary(hours: null, wakeTime: null),
      meals: const [],
      waterMl: 0,
      workouts: const [],
      expenses: const [],
      money: const MoneySummary(spentToday: 0, spentMonth: 0),
      metrics: const [],
      vitals: const Vitals(),
    );
  }

  factory Overview.fromJson(Map<String, dynamic> json) {
    final energyJson = json['energy'] is Map
        ? Map<String, dynamic>.from(json['energy'] as Map)
        : <String, dynamic>{};
    final sleepJson = json['sleep'] is Map
        ? Map<String, dynamic>.from(json['sleep'] as Map)
        : <String, dynamic>{};
    final moneyJson = json['money'] is Map
        ? Map<String, dynamic>.from(json['money'] as Map)
        : <String, dynamic>{};
    final vitalsJson = json['vitals'] is Map
        ? Map<String, dynamic>.from(json['vitals'] as Map)
        : const <String, dynamic>{};

    final date = _asDate(json['date']);
    return Overview(
      date: date,
      isToday: json['is_today'] == true,
      previousDate:
          _parseDate(json['previous_date']) ??
          date.subtract(const Duration(days: 1)),
      nextDate:
          _parseDate(json['next_date']) ?? date.add(const Duration(days: 1)),
      energy: Energy(
        bmr: _asDouble(energyJson['bmr']),
        tdee: _asDouble(energyJson['tdee']),
        targetKcal: _asDouble(energyJson['target_kcal']),
        intake: _asDouble0(energyJson['intake']),
        burned: _asDouble0(energyJson['burned']),
        remainingKcal: _asDouble(energyJson['remaining_kcal']),
        spent: _asDouble0(energyJson['spent']),
        profileReady: energyJson['profile_ready'] == true,
        burnTargetKcal: _asDouble(energyJson['burn_target_kcal']),
        waterTargetMl: _asDouble(energyJson['water_target_ml']),
        workoutBurned: _asDouble0(energyJson['workout_burned']),
        exerciseMinutes: _asDouble0(energyJson['exercise_minutes']),
        steps: _asDouble0(energyJson['steps']),
        exerciseBurnKcal: _asDouble0(energyJson['exercise_burn_kcal']),
        stepsBurnKcal: _asDouble0(energyJson['steps_burn_kcal']),
        activityBurnKcal: _asDouble0(energyJson['activity_burn_kcal']),
        activityBurnTargetKcal: _asDouble(
          energyJson['activity_burn_target_kcal'],
        ),
      ),
      sleep: SleepSummary(
        hours: _asDouble(sleepJson['hours']),
        wakeTime: sleepJson['wake_time']?.toString(),
      ),
      meals: (json['meals'] is List ? json['meals'] as List : const [])
          .whereType<Map>()
          .map((item) => MealGroup.fromJson(Map<String, dynamic>.from(item)))
          .toList(growable: false),
      waterMl: _asInt(json['water_ml']),
      workouts: (json['workouts'] is List ? json['workouts'] as List : const [])
          .whereType<Map>()
          .map((item) => Workout.fromJson(Map<String, dynamic>.from(item)))
          .toList(growable: false),
      expenses: (json['expenses'] is List ? json['expenses'] as List : const [])
          .whereType<Map>()
          .map((item) => Expense.fromJson(Map<String, dynamic>.from(item)))
          .toList(growable: false),
      money: MoneySummary(
        spentToday: _asDouble0(moneyJson['spent_today']),
        spentMonth: _asDouble0(moneyJson['spent_month']),
        dailyLimit: _asDouble(moneyJson['daily_limit']),
      ),
      metrics: (json['metrics'] is List ? json['metrics'] as List : const [])
          .whereType<Map>()
          .map((item) => Metric.fromJson(Map<String, dynamic>.from(item)))
          .toList(growable: false),
      hasRecentHrv24h: json['has_recent_hrv_24h'] == true,
      vitals: Vitals.fromJson(vitalsJson),
      advice: Advice.tryParse(json['advice']),
    );
  }
}

/// 后端按当前时段、餐次和身体状态生成的一条概览建议。
class Advice {
  const Advice({required this.text, required this.tone, required this.slot});

  final String text;
  final String tone;
  final String slot;

  static Advice? tryParse(dynamic value) {
    if (value is! Map) return null;
    final json = Map<String, dynamic>.from(value);
    final text = (json['text'] ?? '').toString().trim();
    if (text.isEmpty) return null;
    final tone = (json['tone'] ?? 'info').toString().trim();
    return Advice(
      text: text,
      tone: tone.isEmpty ? 'info' : tone,
      slot: (json['slot'] ?? '').toString(),
    );
  }
}

class Energy {
  const Energy({
    required this.bmr,
    required this.tdee,
    required this.targetKcal,
    required this.intake,
    required this.burned,
    required this.remainingKcal,
    required this.spent,
    required this.profileReady,
    this.burnTargetKcal,
    this.waterTargetMl,
    this.workoutBurned = 0,
    this.exerciseMinutes = 0,
    this.steps = 0,
    this.exerciseBurnKcal = 0,
    this.stepsBurnKcal = 0,
    this.activityBurnKcal = 0,
    this.activityBurnTargetKcal,
  });

  final double? bmr;
  final double? tdee;
  final double? targetKcal;
  final double intake;
  final double burned;
  final double? remainingKcal;
  final double spent;
  final bool profileReady;
  final double? burnTargetKcal;
  final double? waterTargetMl;
  final double workoutBurned;
  final double exerciseMinutes;
  final double steps;
  final double exerciseBurnKcal;
  final double stepsBurnKcal;
  final double activityBurnKcal;
  final double? activityBurnTargetKcal;
}

/// 服务端一次生成的全页短建议；缺失的键由前端显示本地兜底。
class OverviewInsight {
  const OverviewInsight({required this.headline, required this.items});

  final String headline;
  final Map<String, String> items;

  static OverviewInsight? fromJson(Map<String, dynamic> json) {
    if (json['ok'] != true) return null;
    final rawItems = json['items'];
    if (rawItems is! Map) return null;
    final items = <String, String>{};
    for (final entry in rawItems.entries) {
      final value = entry.value?.toString().trim() ?? '';
      if (value.isNotEmpty) items[entry.key.toString()] = value;
    }
    if (items.isEmpty) return null;
    return OverviewInsight(
      headline: (json['headline'] ?? '').toString().trim(),
      items: Map.unmodifiable(items),
    );
  }
}

String _dayKey(DateTime day) =>
    '${day.year.toString().padLeft(4, '0')}-'
    '${day.month.toString().padLeft(2, '0')}-'
    '${day.day.toString().padLeft(2, '0')}';

class SleepSummary {
  const SleepSummary({required this.hours, required this.wakeTime});

  final double? hours;
  final String? wakeTime;
}

class MealItem {
  const MealItem({required this.content, required this.kcal});

  final String content;
  final double kcal;

  factory MealItem.fromJson(Map<String, dynamic> json) => MealItem(
    content: (json['content'] ?? '').toString(),
    kcal: _asDouble0(json['kcal']),
  );
}

class MealGroup {
  const MealGroup({
    required this.key,
    required this.label,
    required this.kcal,
    required this.items,
  });

  final String key;
  final String label;
  final double kcal;
  final List<MealItem> items;

  factory MealGroup.fromJson(Map<String, dynamic> json) => MealGroup(
    key: (json['key'] ?? '').toString(),
    label: (json['label'] ?? '').toString(),
    kcal: _asDouble0(json['kcal']),
    items: (json['items'] is List ? json['items'] as List : const [])
        .whereType<Map>()
        .map((item) => MealItem.fromJson(Map<String, dynamic>.from(item)))
        .toList(growable: false),
  );
}

class Workout {
  const Workout({
    required this.name,
    required this.minutes,
    required this.kcal,
  });

  final String name;
  final double? minutes;
  final double? kcal;

  factory Workout.fromJson(Map<String, dynamic> json) => Workout(
    name: (json['name'] ?? '运动').toString(),
    minutes: _asDouble(json['minutes']),
    kcal: _asDouble(json['kcal']),
  );
}

class Expense {
  const Expense({
    required this.item,
    required this.amount,
    required this.category,
    required this.paid,
  });

  final String item;
  final double amount;
  final String category;
  final bool paid;

  factory Expense.fromJson(Map<String, dynamic> json) => Expense(
    item: (json['item'] ?? '支出').toString(),
    amount: _asDouble0(json['amount']),
    category: (json['category'] ?? '').toString(),
    paid: json['paid'] != false,
  );
}

class MoneySummary {
  const MoneySummary({
    required this.spentToday,
    required this.spentMonth,
    this.dailyLimit,
  });

  final double spentToday;
  final double spentMonth;

  /// 每日支出限额；后端未设置时为 null。
  final double? dailyLimit;
}

DateTime? _parseTimestamp(dynamic value) {
  final parsed = DateTime.tryParse((value ?? '').toString().trim());
  if (parsed == null) return null;
  return parsed.isUtc ? parsed.toLocal() : parsed;
}

/// 一条带时间的生命体征样本。
class VitalSample {
  const VitalSample({required this.value, this.at, this.day});

  final double value;

  /// 最近一次写入的时刻。
  final DateTime? at;

  /// 指标归属的那一天；Marrow 补录昨天时与 [at] 不同。
  final DateTime? day;
}

/// HRV 样本，附带个人近 30 天中位数。
class HrvSample extends VitalSample {
  const HrvSample({required super.value, super.at, this.median});

  final double? median;
}

/// 由 HRV 偏离个人基线折算出的压力评估。
class StressReading {
  const StressReading({
    required this.score,
    required this.label,
    this.note = '',
  });

  final int score;
  final String label;
  final String note;
}

/// 概览页顶部的生命体征：最近一次心率、HRV 与压力评估。
class Vitals {
  const Vitals({this.hr, this.resting, this.hrv, this.stress});

  final VitalSample? hr;
  final VitalSample? resting;
  final HrvSample? hrv;
  final StressReading? stress;

  Vitals copyWith({
    VitalSample? hr,
    VitalSample? resting,
    HrvSample? hrv,
    StressReading? stress,
  }) => Vitals(
    hr: hr ?? this.hr,
    resting: resting ?? this.resting,
    hrv: hrv ?? this.hrv,
    stress: stress ?? this.stress,
  );

  factory Vitals.fromJson(Map<String, dynamic> json) {
    VitalSample? hr;
    VitalSample? resting;
    HrvSample? hrv;
    StressReading? stress;

    final hrJson = json['hr'];
    if (hrJson is Map) {
      final map = Map<String, dynamic>.from(hrJson);
      final value = _asDouble(map['value']);
      if (value != null) {
        hr = VitalSample(
          value: value,
          at: _parseTimestamp(map['at']),
          day: _parseDate(map['day']),
        );
      }
    }

    final restingJson = json['resting'];
    if (restingJson is Map) {
      final map = Map<String, dynamic>.from(restingJson);
      final value = _asDouble(map['value']);
      if (value != null) {
        resting = VitalSample(
          value: value,
          at: _parseTimestamp(map['at']),
          day: _parseDate(map['day']),
        );
      }
    }

    final hrvJson = json['hrv'];
    if (hrvJson is Map) {
      final map = Map<String, dynamic>.from(hrvJson);
      final value = _asDouble(map['value']);
      if (value != null) {
        hrv = HrvSample(
          value: value,
          at: _parseTimestamp(map['at']),
          median: _asDouble(map['median']),
        );
      }
    }

    final stressJson = json['stress'];
    if (stressJson is Map) {
      final map = Map<String, dynamic>.from(stressJson);
      final score = _asDouble(map['score']);
      if (score != null) {
        stress = StressReading(
          score: score.round(),
          label: (map['label'] ?? '').toString(),
          note: (map['note'] ?? '').toString(),
        );
      }
    }
    return Vitals(hr: hr, resting: resting, hrv: hrv, stress: stress);
  }
}

class Metric {
  const Metric({
    required this.key,
    required this.label,
    required this.value,
    required this.unit,
  });

  final String key;
  final String label;
  final double? value;
  final String unit;

  factory Metric.fromJson(Map<String, dynamic> json) => Metric(
    key: (json['key'] ?? '').toString(),
    label: (json['label'] ?? json['key'] ?? '').toString(),
    value: _asDouble(json['value']),
    unit: (json['unit'] ?? '').toString(),
  );
}
