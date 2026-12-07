import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_failure.dart';
import '../../../core/auth/session_lease.dart';
import '../../../core/auth/token_store.dart';
import '../../../core/platform/app_startup_diagnostics.dart';
import '../../../core/ui/format.dart';
import '../../auth/application/session.dart';
import '../../sources/application/phone_health_controller.dart';
import 'data_freshness.dart';
import 'day_override.dart';
import '../data/dashboard_repository.dart';
import '../domain/overview.dart';

/// null 表示“今天”，非空表示正在看历史某天。
final selectedDayProvider = NotifierProvider<SelectedDayController, DateTime?>(
  SelectedDayController.new,
);

class SelectedDayController extends Notifier<DateTime?> {
  @override
  DateTime? build() {
    // 换账号就回到今天，别把上一个账号选的历史日期带过来。
    ref.watch(sessionLeaseProvider);
    ref.keepAlive();
    return null;
  }

  void select(DateTime? day) {
    final next = day == null ? null : DateTime(day.year, day.month, day.day);
    final prev = state;
    // 同一天重复选中是空操作，否则会白白触发一次 overviewProvider 重建。
    if (next == null && prev == null) return;
    if (next != null && prev != null && next.isAtSameMomentAs(prev)) return;
    state = next;
  }
}

final overviewProvider = AsyncNotifierProvider<OverviewController, Overview>(
  OverviewController.new,
);

final overviewRefreshingProvider =
    NotifierProvider<OverviewRefreshingController, bool>(
      OverviewRefreshingController.new,
    );

/// 服务端数据叠加本地手动修正后的结果，页面统一读这个。
final effectiveOverviewProvider = Provider<AsyncValue<Overview>>((ref) {
  final async = ref.watch(overviewProvider);
  final overrides = ref.watch(dayOverrideProvider);
  final phoneHealth = ref.watch(phoneHealthProvider).value;
  return async.whenData((overview) {
    final corrected = applyDayOverride(
      overview,
      overrides[fmtIsoDay(overview.date)],
    );
    return applyLatestPhoneHeartRate(corrected, phoneHealth);
  });
});

/// 服务端概览可能还没落库到刚才的 HealthKit 样本；今天直接叠加本机最新值。
/// 历史日期不参与，防止昨天的样本被当成今天的实时心率。
Overview applyLatestPhoneHeartRate(
  Overview overview,
  PhoneHealthState? phoneHealth,
) {
  if (!overview.isToday || phoneHealth == null) return overview;
  final value = phoneHealth.latestHr;
  final at = phoneHealth.latestHrAt;
  if (value == null || value <= 0 || at == null) return overview;

  final existing = overview.vitals.hr;
  if (existing?.at != null && !at.isAfter(existing!.at!)) return overview;
  final source = phoneHealth.latestHrSource?.trim();
  return overview.copyWith(
    vitals: overview.vitals.copyWith(
      hr: VitalSample(
        value: value,
        at: at,
        day: phoneHealth.latestHrDay ?? DateTime(at.year, at.month, at.day),
        source: source == null || source.isEmpty ? null : source,
      ),
    ),
  );
}

/// 首页微型趋势：近 7 天概览一次取回；失败时静默降级为“暂无趋势”。
final overviewTrendProvider = FutureProvider.autoDispose<List<Overview>>((
  ref,
) async {
  ref.watch(sessionLeaseProvider);
  final end = ref.watch(selectedDayProvider) ?? DateTime.now();
  final repository = ref.read(dashboardRepositoryProvider);
  try {
    return await repository.overviewRange(end: end, days: 7);
  } on ApiFailure catch (failure) {
    await reportUnauthorized(ref, failure);
    rethrow;
  }
});

class OverviewRefreshingController extends Notifier<bool> {
  @override
  bool build() => false;

  void set(bool value) => state = value;
}

class OverviewController extends AsyncNotifier<Overview> {
  // 快网时不要让“正在刷新”人为停留太久，280ms 足够看清状态。
  static const _minimumRefreshPulse = Duration(milliseconds: 280);

  int _generation = 0;
  Future<_OverviewLoadOutcome>? _inFlight;
  int? _inFlightGeneration;
  DateTime? _refreshingSince;
  Timer? _refreshingHide;
  Timer? _retryTimer;
  int _retryAttempt = 0;
  int _unreachableStreak = 0;

  @override
  FutureOr<Overview> build() {
    // 账号切换必须重新取数，否则 B 登录后首屏会先看到 A 的睡眠/心率/支出。
    ref.watch(sessionLeaseProvider);
    _cancelRetry();
    _retryAttempt = 0;
    _unreachableStreak = 0;
    _generation++;
    final day = ref.watch(selectedDayProvider);
    final generation = _generation;
    final lease = ref.read(sessionLeaseProvider);
    final repository = ref.read(dashboardRepositoryProvider);
    final immediate = repository.cachedOverviewNow(day: day);
    if (immediate != null) {
      AppStartupDiagnostics.markDataReady();
      // build() 期间不能改别的 provider，缓存时刻这一笔推迟到本轮之后。
      final cachedAt = repository.cachedOverviewFetchedAtNow(day: day);
      if (cachedAt != null) {
        scheduleMicrotask(() {
          if (!ref.mounted ||
              generation != _generation ||
              !lease.sameSession(ref.read(sessionLeaseProvider))) {
            return;
          }
          ref.read(lastSyncedAtProvider.notifier).seed(cachedAt);
        });
      }
      unawaited(
        _applyOutcome(
          _fetch(day, generation, lease: lease, fresh: true),
          generation,
        ),
      );
      return immediate;
    }
    return _loadFirst(day, generation, lease);
  }

  Future<Overview> _loadFirst(
    DateTime? day,
    int generation,
    SessionLease lease,
  ) async {
    // 网络先出发，磁盘缓存并行读；缓存若先到仍可抢在首帧展示。
    final network = _fetch(day, generation, lease: lease, fresh: false);
    final cached = await ref
        .read(dashboardRepositoryProvider)
        .cachedOverview(day: day);
    if (cached != null) {
      if (ref.mounted &&
          generation == _generation &&
          lease.sameSession(ref.read(sessionLeaseProvider))) {
        AppStartupDiagnostics.markDataReady();
        ref
            .read(lastSyncedAtProvider.notifier)
            .seed(
              ref
                  .read(dashboardRepositoryProvider)
                  .cachedOverviewFetchedAtNow(day: day),
            );
        unawaited(_applyOutcome(network, generation));
      }
      return cached;
    }
    final outcome = await network;
    final value = outcome.value;
    if (value == null) {
      Error.throwWithStackTrace(outcome.error!, outcome.stackTrace!);
    }
    AppStartupDiagnostics.markDataReady();
    return value;
  }

  /// 同一轮加载只保留一个网络请求，冷启动刷新会复用它而不是再发一遍。
  Future<_OverviewLoadOutcome> _fetch(
    DateTime? day,
    int generation, {
    required SessionLease lease,
    required bool fresh,
  }) {
    final active = _inFlight;
    if (active != null && _inFlightGeneration == generation) return active;
    final pending = _capture(
      _load(day, generation, lease: lease, fresh: fresh),
    );
    _inFlight = pending;
    _inFlightGeneration = generation;
    _setRefreshing(generation, true);
    unawaited(
      pending.whenComplete(() {
        if (identical(_inFlight, pending)) {
          _inFlight = null;
          _inFlightGeneration = null;
        }
        _setRefreshing(generation, false);
      }),
    );
    return pending;
  }

  void _setRefreshing(int generation, bool value) {
    // build() 期间不能改别的 provider，状态切换推迟到当前帧之后。
    scheduleMicrotask(() {
      if (!ref.mounted || generation != _generation) return;
      final refreshing = ref.read(overviewRefreshingProvider.notifier);
      _refreshingHide?.cancel();
      if (value) {
        _refreshingSince = DateTime.now();
        refreshing.set(true);
        return;
      }
      final shownAt = _refreshingSince;
      final elapsed = shownAt == null
          ? _minimumRefreshPulse
          : DateTime.now().difference(shownAt);
      final remaining = _minimumRefreshPulse - elapsed;
      if (remaining <= Duration.zero) {
        _refreshingSince = null;
        refreshing.set(false);
        return;
      }
      // 数据已经换了，只让状态提示再停留一小会儿，避免快网下一闪而过。
      _refreshingHide = Timer(remaining, () {
        if (!ref.mounted || generation != _generation) return;
        _refreshingSince = null;
        ref.read(overviewRefreshingProvider.notifier).set(false);
      });
    });
  }

  Future<_OverviewLoadOutcome> _capture(Future<Overview> future) async {
    try {
      final value = await future;
      _cancelRetry();
      _retryAttempt = 0;
      _unreachableStreak = 0;
      return _OverviewLoadOutcome(value: value);
    } catch (error, stackTrace) {
      if (error is ApiFailure && error.isUnreachable) {
        _unreachableStreak++;
        _scheduleRetry();
      }
      return _OverviewLoadOutcome(error: error, stackTrace: stackTrace);
    }
  }

  /// 前台离线时按 10s→20s→30s→60s 退避重试，网络的短暂抖动可以自己恢复。
  void _scheduleRetry() {
    if (_retryTimer != null) return;
    if (_retryAttempt >= 6) return;
    const delays = [10, 20, 30, 60, 60, 60];
    final seconds = delays[_retryAttempt.clamp(0, delays.length - 1)];
    _retryAttempt++;
    _retryTimer = Timer(Duration(seconds: seconds), () {
      _retryTimer = null;
      if (!ref.mounted) return;
      final session = ref.read(sessionProvider).value;
      if (session?.signedIn != true) return;
      unawaited(
        ref
            .read(overviewProvider.notifier)
            .refresh(force: true, background: true),
      );
    });
  }

  void _cancelRetry() {
    _retryTimer?.cancel();
    _retryTimer = null;
  }

  /// 有缓存时静默换新；失败只标记离线，不覆盖已展示数据。
  Future<void> _applyOutcome(
    Future<_OverviewLoadOutcome> pending,
    int generation,
  ) async {
    final outcome = await pending;
    if (!ref.mounted || generation != _generation) return;
    final value = outcome.value;
    if (value != null) {
      state = AsyncData(value);
      ref.read(sessionProvider.notifier).clearConnectivityNotice();
      return;
    }
    final error = outcome.error;
    if (error is ApiFailure) {
      if (error.isUnauthorized) return;
      // 后台刷新偶尔超时很常见（隧道抖动、手机刚解锁）。有缓存时先静默重试，
      // 连续多次连不上再提示，避免用户什么都没做就弹“连接超时”。
      if (error.isUnreachable && _unreachableStreak >= 3) {
        ref.read(sessionProvider.notifier).setConnectivityNotice(error.message);
      }
    }
  }

  /// 手动刷新：成功返回 null，失败返回可以直接展示给用户的原因。
  Future<String?> refresh({bool force = false, bool background = false}) async {
    final active = _inFlight;
    if (!force && active != null && _inFlightGeneration == _generation) {
      final outcome = await active;
      return _applyRefreshOutcome(outcome, _generation, background: background);
    }
    final generation = ++_generation;
    final day = ref.read(selectedDayProvider);
    final lease = ref.read(sessionLeaseProvider);
    final outcome = await _fetch(day, generation, lease: lease, fresh: true);
    return _applyRefreshOutcome(outcome, generation, background: background);
  }

  String? _applyRefreshOutcome(
    _OverviewLoadOutcome outcome,
    int generation, {
    bool background = false,
  }) {
    if (!ref.mounted || generation != _generation) return null;
    final value = outcome.value;
    if (value != null) {
      state = AsyncData(value);
      AppStartupDiagnostics.markDataReady();
      ref.read(sessionProvider.notifier).clearConnectivityNotice();
      ref.invalidate(dailyBudgetProvider);
      return null;
    }
    final error = outcome.error;
    final stackTrace = outcome.stackTrace ?? StackTrace.current;
    if (error is ApiFailure) {
      // 401 会清空会话并回到登录页，先给出明确原因。
      if (error.isUnauthorized) return '登录已失效，请重新登录';
      if (state.value == null) {
        state = AsyncError(error, stackTrace);
      } else if (!background ||
          (error.isUnreachable && _unreachableStreak >= 3)) {
        ref.read(sessionProvider.notifier).setConnectivityNotice(error.message);
      }
      return error.message;
    }
    if (state.value == null && error != null) {
      state = AsyncError(error, stackTrace);
    }
    return '刷新失败，请稍后再试';
  }

  Future<Overview> _load(
    DateTime? day,
    int generation, {
    required SessionLease lease,
    bool fresh = false,
  }) async {
    try {
      final overview = await ref
          .read(dashboardRepositoryProvider)
          .overview(day: day, fresh: fresh);
      // 所有跨 provider 的副作用都必须发生在会话校验之后，否则旧账号的
      // 晚到响应会刷新新账号的“更新于”，或清理新账号同日期的手动修正。
      if (!ref.mounted ||
          generation != _generation ||
          !lease.sameSession(ref.read(sessionLeaseProvider))) {
        return overview;
      }
      ref.read(lastSyncedAtProvider.notifier).mark(DateTime.now());
      // 新数据入库后，未锁定的手动修正自动让位。
      unawaited(ref.read(dayOverrideProvider.notifier).reconcile(overview));
      return overview;
    } on ApiFailure catch (failure) {
      await reportUnauthorized(ref, failure);
      rethrow;
    }
  }
}

class _OverviewLoadOutcome {
  const _OverviewLoadOutcome({this.value, this.error, this.stackTrace});

  final Overview? value;
  final Object? error;
  final StackTrace? stackTrace;
}
