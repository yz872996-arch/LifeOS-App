import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_failure.dart';
import '../../../core/auth/token_store.dart';
import '../../../core/ui/format.dart';
import '../../auth/data/auth_repository.dart';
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
      return ref.read(dashboardRepositoryProvider).budgetInsight(day);
    });

class UserGoals {
  const UserGoals({
    required this.burnTargetKcal,
    required this.waterTargetMl,
    this.city = '',
  });

  final double burnTargetKcal;
  final double waterTargetMl;
  final String city;

  factory UserGoals.fromJson(Map<String, dynamic> json) {
    double read(String key, double fallback) {
      final value = json[key];
      return value is num ? value.toDouble() : fallback;
    }

    return UserGoals(
      burnTargetKcal: read('burn_target_kcal', 500),
      waterTargetMl: read('water_target_ml', 2000),
      city: (json['city'] ?? '').toString().trim(),
    );
  }
}

class DashboardRepository {
  DashboardRepository(this._ref);

  final Ref _ref;
  final Map<String, _OverviewCacheEntry> _cache = {};

  /// 首帧优先取内存或磁盘快照；网络刷新由 OverviewController 在后台触发。
  Overview? cachedOverviewNow({DateTime? day}) {
    final scope = _ref.read(accountScopeProvider);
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
    final scope = _ref.read(accountScopeProvider);
    final requested = day == null ? 'today' : fmtIsoDay(day);
    final disk = await _ref
        .read(overviewCacheProvider)
        .read(scope: scope, day: day);
    if (disk != null) {
      _cache['$scope|$requested'] = _OverviewCacheEntry(disk, DateTime.now());
    }
    return disk;
  }

  /// 磁盘快照的写入时刻：离线横幅靠它说清"这是几点的数据"。
  DateTime? cachedOverviewFetchedAtNow({DateTime? day}) {
    final scope = _ref.read(accountScopeProvider);
    return _ref
        .read(overviewCacheProvider)
        .readFetchedAtNow(scope: scope, day: day);
  }

  Future<Overview> overview({DateTime? day, bool fresh = false}) async {
    final scope = _ref.read(accountScopeProvider);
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
      _cache[cacheKey] = _OverviewCacheEntry(value, DateTime.now());
      await _ref
          .read(overviewCacheProvider)
          .write(scope: scope, day: day, payload: json);
      return value;
    } on Object {
      throw const ApiFailure(ApiFailureKind.badResponse, '数据格式不完整，请确认服务器版本');
    }
  }

  Future<List<Overview>> overviewRange({
    required DateTime end,
    int days = 7,
  }) async {
    try {
      final json = await _ref
          .read(apiClientProvider)
          .getJson(
            '/api/v1/overview/range',
            query: {'end': fmtIsoDay(end), 'days': days.clamp(1, 31)},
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
      if (failure.statusCode != 404) rethrow;
      // 兼容尚未升级批量接口的旧服务器。
      final start = end.subtract(Duration(days: days - 1));
      return Future.wait([
        for (var i = 0; i < days; i++)
          overview(day: start.add(Duration(days: i))),
      ]);
    }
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
  }) async {
    final json = await _ref
        .read(apiClientProvider)
        .putJson(
          '/api/v1/goals',
          data: {
            'burn_target_kcal': ?burnTargetKcal,
            'water_target_ml': ?waterTargetMl,
            'city': ?city,
          },
        );
    return UserGoals.fromJson(json);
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
