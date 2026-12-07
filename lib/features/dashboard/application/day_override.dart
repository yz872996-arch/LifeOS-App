import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/auth/session_lease.dart';
import '../../../core/auth/token_store.dart';
import '../../../core/storage/scoped_preference_store.dart';
import '../../../core/ui/format.dart';
import '../domain/overview.dart';

/// 某一天的手动修正值。
///
/// 未锁定时，只要服务端数据发生变化就自动让位（新数据直接覆盖）。
/// 锁定后一直保留，直到用户手动解除。
@immutable
class DayOverride {
  const DayOverride({
    this.intake,
    this.burned,
    this.sleepHours,
    this.waterMl,
    this.metricValues = const {},
    required this.baseIntake,
    required this.baseBurned,
    required this.baseSleepHours,
    required this.baseWaterMl,
    this.baseMetrics = const {},
    this.locked = false,
  });

  final double? intake;
  final double? burned;
  final double? sleepHours;
  final int? waterMl;

  /// 单张指标卡的手动修正，键是服务端指标名（steps / avg_hr / hrv …）。
  final Map<String, double> metricValues;
  final bool locked;

  final double baseIntake;
  final double baseBurned;
  final double? baseSleepHours;
  final int baseWaterMl;

  /// 编辑当时的服务端原值，用来判断这条修正是否已经过时。
  final Map<String, double?> baseMetrics;

  bool get isEmpty =>
      !locked &&
      intake == null &&
      burned == null &&
      sleepHours == null &&
      waterMl == null &&
      metricValues.isEmpty;

  factory DayOverride.fromOverview(
    Overview overview, {
    double? intake,
    double? burned,
    double? sleepHours,
    int? waterMl,
    Map<String, double> metricValues = const {},
    Map<String, double?> baseMetrics = const {},
    bool locked = false,
  }) {
    return DayOverride(
      intake: intake,
      burned: burned,
      sleepHours: sleepHours,
      waterMl: waterMl,
      metricValues: metricValues,
      locked: locked,
      baseIntake: overview.energy.intake,
      baseBurned: overview.energy.burned,
      baseSleepHours: overview.sleep.hours,
      baseWaterMl: overview.waterMl,
      baseMetrics: baseMetrics,
    );
  }

  DayOverride copyWith({
    double? intake,
    double? burned,
    double? sleepHours,
    int? waterMl,
    Map<String, double>? metricValues,
    Map<String, double?>? baseMetrics,
    bool? locked,
    bool clearIntake = false,
    bool clearBurned = false,
    bool clearSleep = false,
    bool clearWater = false,
    Set<String> clearMetricKeys = const {},
  }) {
    final nextMetrics = Map<String, double>.from(
      metricValues ?? this.metricValues,
    );
    final nextBases = Map<String, double?>.from(
      baseMetrics ?? this.baseMetrics,
    );
    for (final key in clearMetricKeys) {
      nextMetrics.remove(key);
      nextBases.remove(key);
    }
    return DayOverride(
      intake: clearIntake ? null : (intake ?? this.intake),
      burned: clearBurned ? null : (burned ?? this.burned),
      sleepHours: clearSleep ? null : (sleepHours ?? this.sleepHours),
      waterMl: clearWater ? null : (waterMl ?? this.waterMl),
      metricValues: nextMetrics,
      baseMetrics: nextBases,
      locked: locked ?? this.locked,
      baseIntake: baseIntake,
      baseBurned: baseBurned,
      baseSleepHours: baseSleepHours,
      baseWaterMl: baseWaterMl,
    );
  }

  /// 服务端数据已变化且未锁定时，这条修正应当让位。
  bool isStale(Overview overview) {
    if (locked) return false;
    if (overview.energy.intake != baseIntake) return true;
    if (overview.energy.burned != baseBurned) return true;
    if (overview.sleep.hours != baseSleepHours) return true;
    if (overview.waterMl != baseWaterMl) return true;
    for (final entry in baseMetrics.entries) {
      if (_metricValue(overview, entry.key) != entry.value) return true;
    }
    return false;
  }

  Map<String, dynamic> toJson() => {
    'intake': intake,
    'burned': burned,
    'sleep': sleepHours,
    'water': waterMl,
    'metrics': metricValues,
    'base_metrics': baseMetrics,
    'locked': locked,
    'base_intake': baseIntake,
    'base_burned': baseBurned,
    'base_sleep': baseSleepHours,
    'base_water': baseWaterMl,
  };

  factory DayOverride.fromJson(Map<String, dynamic> json) {
    double? d(dynamic value) => value is num ? value.toDouble() : null;
    int? i(dynamic value) => value is num ? value.round() : null;
    return DayOverride(
      intake: d(json['intake']),
      burned: d(json['burned']),
      sleepHours: d(json['sleep']),
      waterMl: i(json['water']),
      metricValues: _metricMap(json['metrics']),
      baseMetrics: _baseMetricMap(json['base_metrics']),
      locked: json['locked'] == true,
      baseIntake: d(json['base_intake']) ?? 0,
      baseBurned: d(json['base_burned']) ?? 0,
      baseSleepHours: d(json['base_sleep']),
      baseWaterMl: i(json['base_water']) ?? 0,
    );
  }
}

/// 把修正叠加到服务端数据上；不会修改原始数据。
Overview applyDayOverride(Overview overview, DayOverride? override) {
  if (override == null || override.isEmpty) return overview;
  final energy = overview.energy;
  final intake = override.intake ?? energy.intake;
  final burned = override.burned ?? energy.burned;
  final target = energy.targetKcal;
  final metrics = _patchMetrics(overview.metrics, override.metricValues);
  final vitals = _patchVitals(overview.vitals, override.metricValues);
  return Overview(
    date: overview.date,
    isToday: overview.isToday,
    previousDate: overview.previousDate,
    nextDate: overview.nextDate,
    energy: Energy(
      bmr: energy.bmr,
      tdee: energy.tdee,
      targetKcal: target,
      intake: intake,
      burned: burned,
      remainingKcal: target == null ? null : target - intake + burned,
      spent: energy.spent,
      profileReady: energy.profileReady,
      burnTargetKcal: energy.burnTargetKcal,
      waterTargetMl: energy.waterTargetMl,
      workoutBurned: energy.workoutBurned,
      exerciseMinutes: energy.exerciseMinutes,
      steps: energy.steps,
      exerciseBurnKcal: energy.exerciseBurnKcal,
      stepsBurnKcal: energy.stepsBurnKcal,
      activityBurnKcal: energy.activityBurnKcal,
      activityBurnTargetKcal: energy.activityBurnTargetKcal,
    ),
    sleep: SleepSummary(
      hours: override.sleepHours ?? overview.sleep.hours,
      wakeTime: overview.sleep.wakeTime,
    ),
    meals: overview.meals,
    waterMl: override.waterMl ?? overview.waterMl,
    workouts: overview.workouts,
    expenses: overview.expenses,
    money: overview.money,
    metrics: metrics,
    hasRecentHrv24h: overview.hasRecentHrv24h,
    vitals: vitals,
    advice: (override.intake != null || override.burned != null)
        ? null
        : overview.advice,
  );
}

const Map<String, (String, String)> _metricDefaults = {
  'steps': ('步数', '步'),
  'avg_hr': ('心率', 'bpm'),
  'heart_rate': ('实时心率', 'bpm'),
  'resting_hr': ('静息心率', 'bpm'),
  'hrv': ('HRV', 'ms'),
  'weight_kg': ('体重', 'kg'),
  'sleep_hours': ('睡眠', 'h'),
};

double? _metricValue(Overview overview, String key) {
  for (final metric in overview.metrics) {
    if (metric.key == key) return metric.value;
  }
  return null;
}

List<Metric> _patchMetrics(List<Metric> source, Map<String, double> values) {
  if (values.isEmpty) return source;
  final out = <Metric>[];
  final seen = <String>{};
  for (final metric in source) {
    seen.add(metric.key);
    final value = values[metric.key];
    out.add(
      value == null
          ? metric
          : Metric(
              key: metric.key,
              label: metric.label,
              value: value,
              unit: metric.unit,
            ),
    );
  }
  for (final entry in values.entries) {
    if (seen.contains(entry.key)) continue;
    final defaults = _metricDefaults[entry.key];
    out.add(
      Metric(
        key: entry.key,
        label: defaults?.$1 ?? entry.key,
        value: entry.value,
        unit: defaults?.$2 ?? '',
      ),
    );
  }
  return List.unmodifiable(out);
}

Vitals _patchVitals(Vitals vitals, Map<String, double> values) {
  if (values.isEmpty) return vitals;
  var next = vitals;
  final hr = values['avg_hr'];
  if (hr != null) next = next.copyWith(hr: VitalSample(value: hr));
  final resting = values['resting_hr'];
  if (resting != null) {
    next = next.copyWith(resting: VitalSample(value: resting));
  }
  final hrvValue = values['hrv'];
  if (hrvValue != null) {
    final median = vitals.hrv?.median;
    next = next.copyWith(
      hrv: HrvSample(value: hrvValue, median: median),
      stress: _stressFrom(hrvValue, median),
    );
  }
  return next;
}

/// 与后端 `_stress_from_hrv` 同一口径：HRV 相对个人 30 天中位数的偏离。
const List<(int, String)> _stressLabels = [
  (30, '很放松'),
  (45, '放松'),
  (60, '正常'),
  (75, '偏高'),
  (101, '偏高明显'),
];

StressReading? _stressFrom(double hrv, double? median) {
  if (median == null || median <= 0) return null;
  final ratio = hrv / median;
  final score = (50 * (1 + (1 - ratio))).round().clamp(5, 95);
  for (final (limit, label) in _stressLabels) {
    if (score < limit) return StressReading(score: score, label: label);
  }
  return null;
}

Map<String, double> _metricMap(dynamic raw) {
  if (raw is! Map) return const {};
  final out = <String, double>{};
  raw.forEach((key, value) {
    if (value is num) out[key.toString()] = value.toDouble();
  });
  return out;
}

Map<String, double?> _baseMetricMap(dynamic raw) {
  if (raw is! Map) return const {};
  final out = <String, double?>{};
  raw.forEach((key, value) {
    out[key.toString()] = value is num ? value.toDouble() : null;
  });
  return out;
}

final dayOverrideProvider =
    NotifierProvider<DayOverrideController, Map<String, DayOverride>>(
      DayOverrideController.new,
    );

class DayOverrideController extends Notifier<Map<String, DayOverride>> {
  static const _keyPrefix = 'dashboard.day_overrides.v2';
  SessionLease _lease = const SessionLease.anonymous();
  int _loadGeneration = 0;
  int _persistGeneration = 0;

  /// 首次磁盘读取完成前，任何修改都要等它落地，否则旧数据会把
  /// 刚做的删除/修改覆盖回去（“已过时的手动修正复活”）。
  Future<void> _ready = Future<void>.value();

  @override
  Map<String, DayOverride> build() {
    final lease = ref.watch(sessionLeaseProvider);
    _lease = lease;
    _ready = lease.hasResolvedIdentity ? _load(lease) : Future<void>.value();
    return const {};
  }

  /// 退出登录时按作用域清理存储要用同一份拼法。
  static String storageKey(String scope) =>
      '$_keyPrefix.${Uri.encodeComponent(scope)}';

  bool _isLeaseCurrent(SessionLease lease) {
    return ref.mounted && lease.sameSession(ref.read(sessionLeaseProvider));
  }

  Future<void> _load(SessionLease lease) async {
    final generation = ++_loadGeneration;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = ScopedPreferenceStore(prefs).readString(_keyPrefix, lease);
      if (generation != _loadGeneration ||
          lease != _lease ||
          !_isLeaseCurrent(lease)) {
        return;
      }
      if (raw == null || raw.isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return;
      final result = <String, DayOverride>{};
      decoded.forEach((key, value) {
        if (value is Map) {
          result[key.toString()] = DayOverride.fromJson(
            Map<String, dynamic>.from(value),
          );
        }
      });
      if (generation != _loadGeneration ||
          lease != _lease ||
          !_isLeaseCurrent(lease)) {
        return;
      }
      state = result;
    } catch (_) {
      // 本地缓存损坏时按空处理，不影响主数据。
    }
  }

  DayOverride? of(DateTime day) => state[fmtIsoDay(day)];

  Future<void> save(DateTime day, DayOverride override) async {
    final lease = _lease;
    if (!lease.hasResolvedIdentity) return;
    await _ready;
    if (!_isLeaseCurrent(lease)) return;
    final next = Map<String, DayOverride>.from(state);
    final key = fmtIsoDay(day);
    if (override.isEmpty) {
      next.remove(key);
    } else {
      next[key] = override;
    }
    state = next;
    await _persist(lease, next);
  }

  Future<void> clear(DateTime day) async {
    final lease = _lease;
    if (!lease.hasResolvedIdentity) return;
    await _ready;
    if (!_isLeaseCurrent(lease)) return;
    final next = Map<String, DayOverride>.from(state)..remove(fmtIsoDay(day));
    state = next;
    await _persist(lease, next);
  }

  Future<void> toggleLock(DateTime day) async {
    final lease = _lease;
    if (!lease.hasResolvedIdentity) return;
    await _ready;
    if (!_isLeaseCurrent(lease)) return;
    final key = fmtIsoDay(day);
    final current = state[key];
    if (current == null) return;
    final next = Map<String, DayOverride>.from(state)
      ..[key] = current.copyWith(locked: !current.locked);
    state = next;
    await _persist(lease, next);
  }

  /// 服务端拉到新数据时调用：未锁定的修改如果已经过时就让位。
  Future<void> reconcile(Overview overview) async {
    final lease = _lease;
    if (!lease.hasResolvedIdentity) return;
    await _ready;
    if (!_isLeaseCurrent(lease)) return;
    final key = fmtIsoDay(overview.date);
    final current = state[key];
    if (current == null || !current.isStale(overview)) return;
    final next = Map<String, DayOverride>.from(state)..remove(key);
    state = next;
    await _persist(lease, next);
  }

  Future<void> _persist(
    SessionLease lease,
    Map<String, DayOverride> value,
  ) async {
    final generation = ++_persistGeneration;
    try {
      final prefs = await SharedPreferences.getInstance();
      // 更晚的一次写入已经排队或已落盘时，这次的结果作废，避免乱序覆盖。
      if (generation != _persistGeneration || !_isLeaseCurrent(lease)) return;
      final store = ScopedPreferenceStore(prefs);
      if (value.isEmpty) {
        await store.remove(_keyPrefix, lease);
        return;
      }
      await store.writeString(
        _keyPrefix,
        lease,
        jsonEncode(value.map((key, item) => MapEntry(key, item.toJson()))),
      );
    } catch (_) {
      // 写入失败不阻断界面操作。
    }
  }
}
