import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/auth/token_store.dart';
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
    required this.baseIntake,
    required this.baseBurned,
    required this.baseSleepHours,
    required this.baseWaterMl,
    this.locked = false,
  });

  final double? intake;
  final double? burned;
  final double? sleepHours;
  final int? waterMl;
  final bool locked;

  final double baseIntake;
  final double baseBurned;
  final double? baseSleepHours;
  final int baseWaterMl;

  bool get isEmpty =>
      !locked &&
      intake == null &&
      burned == null &&
      sleepHours == null &&
      waterMl == null;

  factory DayOverride.fromOverview(
    Overview overview, {
    double? intake,
    double? burned,
    double? sleepHours,
    int? waterMl,
    bool locked = false,
  }) {
    return DayOverride(
      intake: intake,
      burned: burned,
      sleepHours: sleepHours,
      waterMl: waterMl,
      locked: locked,
      baseIntake: overview.energy.intake,
      baseBurned: overview.energy.burned,
      baseSleepHours: overview.sleep.hours,
      baseWaterMl: overview.waterMl,
    );
  }

  DayOverride copyWith({
    double? intake,
    double? burned,
    double? sleepHours,
    int? waterMl,
    bool? locked,
    bool clearIntake = false,
    bool clearBurned = false,
    bool clearSleep = false,
    bool clearWater = false,
  }) {
    return DayOverride(
      intake: clearIntake ? null : (intake ?? this.intake),
      burned: clearBurned ? null : (burned ?? this.burned),
      sleepHours: clearSleep ? null : (sleepHours ?? this.sleepHours),
      waterMl: clearWater ? null : (waterMl ?? this.waterMl),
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
    return false;
  }

  Map<String, dynamic> toJson() => {
    'intake': intake,
    'burned': burned,
    'sleep': sleepHours,
    'water': waterMl,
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
    metrics: overview.metrics,
    hasRecentHrv24h: overview.hasRecentHrv24h,
    vitals: overview.vitals,
    advice: (override.intake != null || override.burned != null)
        ? null
        : overview.advice,
  );
}

final dayOverrideProvider =
    NotifierProvider<DayOverrideController, Map<String, DayOverride>>(
      DayOverrideController.new,
    );

class DayOverrideController extends Notifier<Map<String, DayOverride>> {
  static const _keyPrefix = 'dashboard.day_overrides.v2';
  String _scope = 'local|anonymous';
  int _loadGeneration = 0;

  @override
  Map<String, DayOverride> build() {
    _scope = ref.watch(accountScopeProvider);
    _load(_scope);
    return const {};
  }

  String _keyFor(String scope) => '$_keyPrefix.${Uri.encodeComponent(scope)}';

  Future<void> _load(String scope) async {
    final generation = ++_loadGeneration;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_keyFor(scope));
      if (generation != _loadGeneration || scope != _scope) return;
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
      if (generation != _loadGeneration || scope != _scope) return;
      state = result;
    } catch (_) {
      // 本地缓存损坏时按空处理，不影响主数据。
    }
  }

  DayOverride? of(DateTime day) => state[fmtIsoDay(day)];

  Future<void> save(DateTime day, DayOverride override) async {
    final scope = _scope;
    final next = Map<String, DayOverride>.from(state);
    final key = fmtIsoDay(day);
    if (override.isEmpty) {
      next.remove(key);
    } else {
      next[key] = override;
    }
    state = next;
    await _persist(scope, next);
  }

  Future<void> clear(DateTime day) async {
    final scope = _scope;
    final next = Map<String, DayOverride>.from(state)..remove(fmtIsoDay(day));
    state = next;
    await _persist(scope, next);
  }

  Future<void> toggleLock(DateTime day) async {
    final scope = _scope;
    final key = fmtIsoDay(day);
    final current = state[key];
    if (current == null) return;
    final next = Map<String, DayOverride>.from(state)
      ..[key] = current.copyWith(locked: !current.locked);
    state = next;
    await _persist(scope, next);
  }

  /// 服务端拉到新数据时调用：未锁定的修改如果已经过时就让位。
  Future<void> reconcile(Overview overview) async {
    final scope = _scope;
    final key = fmtIsoDay(overview.date);
    final current = state[key];
    if (current == null || !current.isStale(overview)) return;
    final next = Map<String, DayOverride>.from(state)..remove(key);
    state = next;
    await _persist(scope, next);
  }

  Future<void> _persist(String scope, Map<String, DayOverride> value) async {
    if (scope != _scope) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = _keyFor(scope);
      if (value.isEmpty) {
        await prefs.remove(key);
        return;
      }
      await prefs.setString(
        key,
        jsonEncode(value.map((key, item) => MapEntry(key, item.toJson()))),
      );
    } catch (_) {
      // 写入失败不阻断界面操作。
    }
  }
}
