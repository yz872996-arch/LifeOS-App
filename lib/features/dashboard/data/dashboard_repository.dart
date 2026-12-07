import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/foundation.dart';

import '../../../core/api/api_failure.dart';
import '../../../core/auth/session_lease.dart';
import '../../../core/auth/token_store.dart';
import '../../../core/cache/scoped_memory_cache.dart';
import '../../../core/ui/format.dart';
import '../../auth/data/auth_repository.dart';
import '../../auth/application/session.dart';
import '../../settings/application/ai_consent.dart';
import '../domain/overview.dart';
import 'overview_cache.dart';

final dashboardRepositoryProvider = Provider<DashboardRepository>(
  (ref) => DashboardRepository(ref),
);

/// 当前账号的每日支出限额；失败时由首页回退到 overview.money.dailyLimit。
final dailyBudgetProvider = FutureProvider.autoDispose<double?>((ref) {
  ref.watch(accountScopeProvider);
  return ref.read(dashboardRepositoryProvider).dailyBudget();
});

/// 用户目标：运动消耗与饮水。未设置时后端返回默认值。
final userGoalsProvider = FutureProvider.autoDispose<UserGoals>((ref) {
  ref.watch(accountScopeProvider);
  return ref.read(dashboardRepositoryProvider).userGoals();
});

/// 服务端 AI 记账建议；按日期缓存，失败时卡片回退本地规则。
final budgetInsightProvider = FutureProvider.autoDispose
    .family<String?, String>((ref, day) {
      ref.watch(accountScopeProvider);
      if (!ref.watch(aiConsentProvider)) {
        return Future<String?>.value(null);
      }
      return ref.read(dashboardRepositoryProvider).budgetInsight(day);
    });

@immutable
class OverviewInsightRequest {
  const OverviewInsightRequest({required this.day, required this.fingerprint});

  final DateTime day;
  final String fingerprint;

  @override
  bool operator ==(Object other) =>
      other is OverviewInsightRequest &&
      other.day == day &&
      other.fingerprint == fingerprint;

  @override
  int get hashCode => Object.hash(day, fingerprint);
}

/// 整页 AI 短建议：一次请求覆盖所有卡片，不阻塞概览首屏。
final overviewInsightProvider = FutureProvider.autoDispose
    .family<OverviewInsight?, OverviewInsightRequest>((ref, request) async {
      ref.watch(accountScopeProvider);
      if (!ref.watch(aiConsentProvider)) return null;
      return ref
          .read(dashboardRepositoryProvider)
          .overviewInsight(day: request.day, fingerprint: request.fingerprint);
    });

class UserGoals {
  const UserGoals({
    required this.burnTargetKcal,
    required this.waterTargetMl,
    this.city = '',
    this.sex = '',
    this.age = 0,
    this.heightCm = 0,
    this.weightKg = 0,
    this.activity = 'sedentary',
    this.bmr,
    this.profileReady = false,
  });

  final double burnTargetKcal;
  final double waterTargetMl;
  final String city;
  final String sex;
  final double age;
  final double heightCm;
  final double weightKg;
  final String activity;
  final double? bmr;
  final bool profileReady;

  factory UserGoals.fromJson(Map<String, dynamic> json) {
    double read(String key, double fallback) {
      final value = json[key];
      return value is num ? value.toDouble() : fallback;
    }

    return UserGoals(
      burnTargetKcal: read('burn_target_kcal', 500),
      waterTargetMl: read('water_target_ml', 2000),
      city: (json['city'] ?? '').toString().trim(),
      sex: (json['sex'] ?? '').toString().trim(),
      age: read('age', 0),
      heightCm: read('height_cm', 0),
      weightKg: read('weight_kg', 0),
      activity: (json['activity'] ?? 'sedentary').toString().trim(),
      bmr: json['bmr'] is num ? (json['bmr'] as num).toDouble() : null,
      profileReady: json['profile_ready'] == true,
    );
  }
}

class DashboardRepository {
  DashboardRepository(this._ref) {
    // 换账号时不等下一次请求，立刻把上一个账号的内存快照丢掉。
    _ref.listen<SessionLease>(sessionLeaseProvider, (previous, next) {
      if (previous == null || !previous.sameSession(next)) _bindLease(next);
    });
  }

  final Ref _ref;
  final ScopedMemoryCache<String, _OverviewCacheEntry> _cache =
      ScopedMemoryCache(maxEntries: 24);
  final ScopedMemoryCache<String, _RangeCacheEntry> _rangeCache =
      ScopedMemoryCache(maxEntries: 8);
  final Map<String, Future<List<Overview>>> _rangeInflight = {};
  Future<void> _cacheWrites = Future<void>.value();
  SessionLease? _lease;

  SessionLease _leaseNow() {
    final lease = _ref.read(sessionLeaseProvider);
    _bindLease(lease);
    return lease;
  }

  void _bindLease(SessionLease lease) {
    if (_lease != null && _lease!.sameSession(lease)) return;
    _lease = lease;
    _cache.clear();
    _rangeCache.clear();
    _rangeInflight.clear();
  }

  /// 首帧优先取内存或磁盘快照；网络刷新由 OverviewController 在后台触发。
  Overview? cachedOverviewNow({DateTime? day}) {
    final lease = _leaseNow();
    if (!lease.hasResolvedIdentity) return null;
    final scope = lease.scope;
    final requested = day == null ? 'today' : fmtIsoDay(day);
    final cacheKey = '$scope|$requested';
    final memory = _cache[cacheKey];
    if (memory != null) return memory.value;
    final disk = _ref
        .read(overviewCacheProvider)
        .readNow(scope: scope, day: day);
    if (disk != null) {
      _cache[cacheKey] = _OverviewCacheEntry(disk, DateTime.now());
    }
    return disk;
  }

  Future<Overview?> cachedOverview({DateTime? day}) async {
    final immediate = cachedOverviewNow(day: day);
    if (immediate != null) return immediate;
    final lease = _leaseNow();
    if (!lease.hasResolvedIdentity) return null;
    final scope = lease.scope;
    final requested = day == null ? 'today' : fmtIsoDay(day);
    final disk = await _ref
        .read(overviewCacheProvider)
        .read(scope: scope, day: day);
    if (disk != null && lease.sameSession(_ref.read(sessionLeaseProvider))) {
      _cache['$scope|$requested'] = _OverviewCacheEntry(disk, DateTime.now());
    }
    return disk;
  }

  /// 磁盘快照的写入时刻：离线横幅靠它说清"这是几点的数据"。
  DateTime? cachedOverviewFetchedAtNow({DateTime? day}) {
    final lease = _leaseNow();
    if (!lease.hasResolvedIdentity) return null;
    return _ref
        .read(overviewCacheProvider)
        .readFetchedAtNow(scope: lease.scope, day: day);
  }

  Future<Overview> overview({DateTime? day, bool fresh = false}) async {
    final lease = _leaseNow();
    final scope = lease.scope;
    final requested = day == null ? 'today' : fmtIsoDay(day);
    final cacheKey = '$scope|$requested';
    final cached = _cache[cacheKey];
    if (!fresh &&
        cached != null &&
        DateTime.now().difference(cached.loadedAt) <
            const Duration(seconds: 20)) {
      return cached.value;
    }
    final json = await _ref
        .read(apiClientProvider)
        .getJson(
          '/api/v1/overview',
          query: day == null ? null : {'day': fmtIsoDay(day)},
        );
    try {
      final value = Overview.fromJson(json);
      // 换号后晚到的响应不写回内存，避免旧账号数据重新滞留。
      final currentLease = _ref.read(sessionLeaseProvider);
      if (lease.sameSession(currentLease)) {
        _cache[cacheKey] = _OverviewCacheEntry(value, DateTime.now());
        // 用户 ID 还没解析出来时不写磁盘，等 /auth/me 确认真实身份。
        if (lease.hasResolvedIdentity) {
          _scheduleCacheWrite(
            cacheKey: cacheKey,
            lease: lease,
            day: day,
            payload: json,
            value: value,
          );
        }
      }
      return value;
    } on Object {
      throw const ApiFailure(ApiFailureKind.badResponse, '数据格式不完整，请确认服务器版本');
    }
  }

  /// 写入串行化；旧请求晚到时不能覆盖已经展示的新快照。
  void _scheduleCacheWrite({
    required String cacheKey,
    required SessionLease lease,
    required DateTime? day,
    required Map<String, dynamic> payload,
    required Overview value,
  }) {
    final cache = _ref.read(overviewCacheProvider);
    _cacheWrites = _cacheWrites
        .then((_) async {
          if (!identical(_cache[cacheKey]?.value, value)) return;
          if (!lease.sameSession(_ref.read(sessionLeaseProvider))) return;
          await cache.write(scope: lease.scope, day: day, payload: payload);
        })
        .catchError((Object _) {});
  }

  /// 近 N 天趋势。首页和详情页会请求同一段范围，
  /// 这里做短时缓存 + 并发合并，避免同一次点击重复打后端。
  Future<List<Overview>> overviewRange({required DateTime end, int days = 7}) {
    final lease = _leaseNow();
    final scope = lease.scope;
    final safeDays = days.clamp(1, 31);
    final key = '$scope|${fmtIsoDay(end)}|$safeDays';
    final cached = lease.hasResolvedIdentity ? _rangeCache[key] : null;
    if (cached != null &&
        DateTime.now().difference(cached.loadedAt) <
            const Duration(seconds: 30)) {
      return Future.value(cached.value);
    }
    final pending = _rangeInflight[key];
    if (pending != null) return pending;
    final future = _fetchOverviewRange(end: end, days: safeDays)
        .then((values) {
          if (lease.hasResolvedIdentity &&
              lease.sameSession(_ref.read(sessionLeaseProvider))) {
            _rangeCache[key] = _RangeCacheEntry(values, DateTime.now());
          }
          return values;
        })
        .whenComplete(() {
          _rangeInflight.remove(key);
        });
    _rangeInflight[key] = future;
    return future;
  }

  Future<List<Overview>> _fetchOverviewRange({
    required DateTime end,
    required int days,
  }) async {
    try {
      final json = await _ref
          .read(apiClientProvider)
          .getJson(
            '/api/v1/overview/range',
            query: {'end': fmtIsoDay(end), 'days': days},
          );
      final raw = json['days'];
      if (raw is! List) {
        throw const ApiFailure(ApiFailureKind.badResponse, '趋势数据格式不正确');
      }
      final values = raw
          .whereType<Map>()
          .map((item) => Overview.fromJson(Map<String, dynamic>.from(item)))
          .toList(growable: false);
      if (values.length != days) {
        throw const ApiFailure(ApiFailureKind.badResponse, '趋势数据天数不完整');
      }
      return values;
    } on ApiFailure catch (failure) {
      if (failure.isUnauthorized) rethrow;
      // 旧服务器没有批量接口（404），或批量返回的条数/格式不可用，
      // 都退回逐日拉取。授权类错误不在此列，避免降级掩盖掉登录失效。
      if (failure.statusCode != 404 &&
          failure.kind != ApiFailureKind.badResponse) {
        rethrow;
      }
      return _fetchRangeByDay(end: end, days: days);
    } on Object {
      // 批量载荷结构异常（解析失败）同样降级，别让一天的脏数据拖垮整段趋势。
      return _fetchRangeByDay(end: end, days: days);
    }
  }

  /// 逐日兜底。实际调用方最多 7 天，不会造成请求风暴。
  Future<List<Overview>> _fetchRangeByDay({
    required DateTime end,
    required int days,
  }) {
    final start = end.subtract(Duration(days: days - 1));
    return Future.wait([
      for (var i = 0; i < days; i++)
        overview(day: start.add(Duration(days: i))),
    ]);
  }

  Future<double?> dailyBudget() async {
    final json = await _ref.read(apiClientProvider).getJson('/api/v1/budget');
    final value = json['daily_total'];
    return value is num ? value.toDouble() : null;
  }

  Future<double> setDailyBudget(double amount) async {
    final json = await _ref
        .read(apiClientProvider)
        .putJson(
          '/api/v1/budget',
          data: {'category': 'daily_total', 'amount': amount},
        );
    final value = json['amount'];
    return value is num ? value.toDouble() : amount;
  }

  Future<UserGoals> userGoals() async {
    final json = await _ref.read(apiClientProvider).getJson('/api/v1/goals');
    return UserGoals.fromJson(json);
  }

  Future<UserGoals> setUserGoals({
    double? burnTargetKcal,
    double? waterTargetMl,
    String? city,
    String? sex,
    double? age,
    double? heightCm,
    double? weightKg,
    String? activity,
  }) async {
    final json = await _ref
        .read(apiClientProvider)
        .putJson(
          '/api/v1/goals',
          data: {
            'burn_target_kcal': ?burnTargetKcal,
            'water_target_ml': ?waterTargetMl,
            'city': ?city,
            'sex': ?sex,
            'age': ?age,
            'height_cm': ?heightCm,
            'weight_kg': ?weightKg,
            'activity': ?activity,
          },
        );
    return UserGoals.fromJson(json);
  }

  Future<OverviewInsight?> overviewInsight({
    required DateTime day,
    required String fingerprint,
  }) async {
    try {
      final json = await _ref
          .read(apiClientProvider)
          .postJson(
            '/api/v1/insight/overview',
            data: {'day': fmtIsoDay(day)},
            receiveTimeout: const Duration(seconds: 10),
          );
      return OverviewInsight.fromJson(json);
    } on ApiFailure catch (failure) {
      if (failure.isUnauthorized) {
        await reportUnauthorized(_ref, failure);
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<String?> budgetInsight(String day) async {
    final json = await _ref
        .read(apiClientProvider)
        .postJson('/api/v1/insight/budget', data: {'day': day});
    if (json['ok'] != true) return null;
    final advice = (json['advice'] ?? '').toString().trim();
    return advice.isEmpty ? null : advice;
  }
}

class _OverviewCacheEntry {
  const _OverviewCacheEntry(this.value, this.loadedAt);

  final Overview value;
  final DateTime loadedAt;
}

class _RangeCacheEntry {
  const _RangeCacheEntry(this.value, this.loadedAt);

  final List<Overview> value;
  final DateTime loadedAt;
}
