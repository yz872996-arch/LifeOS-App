import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/scheduler.dart';

import '../core/auth/token_store.dart';
import '../core/platform/system_integrations.dart';
import '../core/theme/app_theme.dart';
import '../core/ui/format.dart';
import '../core/ui/lifeos_liquid_background.dart';
import '../core/ui/liquid_glass.dart';
import '../core/ui/motion.dart';
import '../core/ui/route_transition.dart';
import '../features/auth/application/session.dart';
import '../features/auth/application/scope_storage.dart';
import '../features/appearance/application/backdrop_settings.dart';
import '../features/dashboard/application/day_override.dart';
import '../features/dashboard/application/data_freshness.dart';
import '../features/dashboard/application/overview_controller.dart';
import '../features/dashboard/application/overview_refresh_policy.dart';
import '../features/dashboard/data/overview_cache.dart';
import '../features/dashboard/domain/overview.dart';
import '../features/sources/application/phone_health_controller.dart';
import '../features/settings/application/system_integration_settings.dart';
import '../features/settings/application/theme_settings.dart';
import 'router.dart';

class LifeOsApp extends ConsumerStatefulWidget {
  const LifeOsApp({super.key});

  @override
  ConsumerState<LifeOsApp> createState() => _LifeOsAppState();
}

class _LifeOsAppState extends ConsumerState<LifeOsApp>
    with WidgetsBindingObserver {
  DateTime _observedDay = _dayOnly(DateTime.now());
  DateTime? _lastOverviewRefreshAt;
  final List<Timer> _settleTimers = [];
  SystemIntentPayload? _pendingSystemIntent;
  late final SystemIntegrations _systemIntegrations;
  ProviderSubscription<AsyncValue<Overview>>? _overviewPublisher;
  DateTime? _lastJankLogAt;

  @override
  void initState() {
    super.initState();
    _systemIntegrations = ref.read(systemIntegrationsProvider);
    _lastOverviewRefreshAt = DateTime.now();
    WidgetsBinding.instance.addObserver(this);
    SchedulerBinding.instance.addTimingsCallback(_reportSlowFrames);
    // 冷启动也走一次「同步 + 刷新」：缓存先上屏，网络结果到了再替换，
    // 用户能看到顶部的刷新动画，而不是盯着一个看起来没动静的页面。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(_systemIntegrations.listen(_handleSystemIntent));
      unawaited(_consumeSystemIntent());
      _syncOverviewPublisher(ref.read(sessionProvider).value?.signedIn == true);
      unawaited(_syncThenRefresh(true));
    });
  }

  @override
  void dispose() {
    for (final timer in _settleTimers) {
      timer.cancel();
    }
    WidgetsBinding.instance.removeObserver(this);
    SchedulerBinding.instance.removeTimingsCallback(_reportSlowFrames);
    _overviewPublisher?.close();
    _systemIntegrations.clearHandler();
    super.dispose();
  }

  /// 只记录明显掉帧，日志量很小；装到真机后可以从 idevicesyslog 里直接看到
  /// 慢在 build 还是 raster，避免再靠猜。
  void _reportSlowFrames(List<FrameTiming> timings) {
    final now = DateTime.now();
    final last = _lastJankLogAt;
    if (last != null && now.difference(last) < const Duration(seconds: 2)) {
      return;
    }
    for (final timing in timings) {
      if (timing.totalSpan.inMilliseconds < 120) continue;
      _lastJankLogAt = now;
      final route = ref
          .read(routerProvider)
          .routerDelegate
          .currentConfiguration
          .uri
          .toString();
      debugPrint(
        '[jank] route=$route total=${timing.totalSpan.inMilliseconds}ms '
        'build=${timing.buildDuration.inMilliseconds}ms '
        'raster=${timing.rasterDuration.inMilliseconds}ms',
      );
      break;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState lifecycle) {
    if (lifecycle != AppLifecycleState.resumed) return;
    final now = DateTime.now();
    final shouldRefresh = shouldRefreshOverviewOnResume(
      now: now,
      lastObservedDay: _observedDay,
      selectedDay: ref.read(selectedDayProvider),
      lastRefreshAt: _lastOverviewRefreshAt,
    );
    _observedDay = _dayOnly(now);
    unawaited(_resumeAfterProbe(shouldRefresh));
  }

  Future<void> _resumeAfterProbe(bool shouldRefresh) async {
    final session = ref.read(sessionProvider).value;
    if (shouldRefresh && session?.signedIn == true) {
      final online = await ref.read(serverOnlineProbeProvider)();
      if (!mounted) return;
      if (!online) {
        ref.read(sessionProvider.notifier).setConnectivityNotice('服务器暂时不可达');
        // 服务端不可用时仍读取本机 HealthKit，至少让实时心率先更新。
        await _syncThenRefresh(false);
        if (mounted) _scheduleReconnectProbe();
        return;
      }
    }
    if (shouldRefresh) _lastOverviewRefreshAt = DateTime.now();
    await _syncThenRefresh(shouldRefresh);
  }

  void _scheduleReconnectProbe() {
    if (!mounted) return;
    for (final timer in _settleTimers) {
      timer.cancel();
    }
    _settleTimers
      ..clear()
      ..add(
        Timer(
          const Duration(seconds: 30),
          () => unawaited(_resumeAfterProbe(true)),
        ),
      );
  }

  /// 先把手机端采集的数据推上去，再拉概览；顺序反了会先读到推送前的旧值。
  Future<void> _syncThenRefresh(bool shouldRefresh) async {
    final session = ref.read(sessionProvider).value;
    if (session?.signedIn != true) return;
    // 先把概览拉下来再推手机数据：健康采集要读系统库、可能要几秒，
    // 挡在前面会让整个首页白等；推送成功后如果确实有新数据再补一次刷新。
    if (shouldRefresh) _refreshOverview();
    var pushed = false;
    try {
      pushed = await ref.read(phoneHealthProvider.notifier).syncIfEnabled();
    } catch (_) {
      // 平台不支持、或用户没开手机采集：静默跳过，别打断首页。
    }
    if (pushed) {
      // 即使回前台还没到自动刷新节流时间，只要手机真的推了新数据就必须取一次；
      // force 会绕开上一轮仍在途的请求，避免读到推送前的旧快照。
      _lastOverviewRefreshAt = DateTime.now();
      _refreshOverview(force: true);
    }
    if (!mounted) return;
    if (shouldRefresh) _scheduleSettleRefreshes();
  }

  /// 打开 App 时，快捷指令/Marrow 往往在几百毫秒到几秒后才把新数据推上来。
  /// 首轮刷新容易正好早于这次推送，所以再补两次轻量刷新接住它。
  void _scheduleSettleRefreshes() {
    if (!mounted) return;
    for (final timer in _settleTimers) {
      timer.cancel();
    }
    _settleTimers
      ..clear()
      ..addAll([
        // 快捷指令读取健康数据通常 1-3 秒，慢的时候会到十几秒。
        Timer(const Duration(seconds: 3), _settleRefresh),
        Timer(const Duration(seconds: 9), _settleRefresh),
        Timer(const Duration(seconds: 20), _settleRefresh),
      ]);
  }

  void _settleRefresh() {
    if (!mounted) return;
    final session = ref.read(sessionProvider).value;
    if (session?.signedIn != true) return;
    // 用户正在看历史日期时不要用今天的数据打扰。
    if (ref.read(selectedDayProvider) != null) return;
    _refreshOverview();
  }

  void _refreshOverview({bool force = false}) {
    final session = ref.read(sessionProvider).value;
    if (session?.signedIn != true) return;
    unawaited(
      ref
          .read(overviewProvider.notifier)
          .refresh(force: force, background: true),
    );
  }

  Future<void> _consumeSystemIntent() async {
    final payload = await _systemIntegrations.consumePendingIntent();
    if (payload != null) await _handleSystemIntent(payload);
  }

  Future<void> _handleSystemIntent(SystemIntentPayload payload) async {
    final session = ref.read(sessionProvider).value;
    if (session?.signedIn != true) {
      _pendingSystemIntent = payload;
      return;
    }
    switch (payload.action) {
      case SystemIntentAction.openToday:
        ref.read(selectedDayProvider.notifier).select(null);
        ref.read(routerProvider).go('/');
        _refreshOverview(force: true);
        return;
      case SystemIntentAction.syncHealth:
        await ref.read(phoneHealthProvider.notifier).syncNow();
        if (mounted) _refreshOverview(force: true);
        return;
      case SystemIntentAction.recordWater:
        await _recordWater(payload.milliliters);
        return;
    }
  }

  void _syncOverviewPublisher(bool signedIn) {
    if (signedIn) {
      _overviewPublisher ??= ref.listenManual<AsyncValue<Overview>>(
        effectiveOverviewProvider,
        (_, next) => _publishOverviewSnapshot(next),
        fireImmediately: true,
      );
      return;
    }
    final subscription = _overviewPublisher;
    _overviewPublisher = null;
    subscription?.close();
  }

  void _publishOverviewSnapshot(AsyncValue<Overview> value) {
    value.whenData((overview) {
      unawaited(
        _systemIntegrations.publishOverview(
          overview,
          liveActivity: ref
              .read(systemIntegrationSettingsProvider)
              .liveActivity,
        ),
      );
    });
  }

  Future<void> _recordWater(int milliliters) async {
    var overview = ref.read(effectiveOverviewProvider).value;
    if (overview == null) {
      await ref.read(overviewProvider.notifier).refresh(force: true);
      overview = ref.read(effectiveOverviewProvider).value;
    }
    if (overview == null || !overview.isToday) return;

    final today = _dayOnly(DateTime.now());
    final current = ref.read(dayOverrideProvider)[fmtIsoDay(today)];
    final water = waterAfterRecording(
      overview: overview,
      currentWaterMl: current?.waterMl,
      milliliters: milliliters,
    );
    final base = current ?? DayOverride.fromOverview(overview);
    await ref
        .read(dayOverrideProvider.notifier)
        .save(today, base.copyWith(waterMl: water, locked: true));
    final updated = ref.read(effectiveOverviewProvider).value;
    if (updated != null) {
      await _systemIntegrations.publishOverview(
        updated,
        liveActivity: ref.read(systemIntegrationSettingsProvider).liveActivity,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final themePreference = ref.watch(themeSettingsProvider);
    final tint = ref.watch(
      backdropSettingsProvider.select((settings) => settings.glassTint.color),
    );
    ref.listen<String>(accountScopeProvider, (previous, next) {
      if (previous != null && previous != next) {
        unawaited(ref.read(overviewCacheProvider).clearScope(previous));
        unawaited(
          clearAccountLocalData(previous).catchError((Object error) {
            debugPrint('[app] 清理旧账号本地数据失败: $error');
          }),
        );
        // 内存里的概览和选中日期都属于旧账号，一起丢掉。
        ref.invalidate(overviewProvider);
        ref.invalidate(selectedDayProvider);
        ref.read(lastSyncedAtProvider.notifier).reset();
        unawaited(_systemIntegrations.clearHomeScreenSnapshot());
        unawaited(_systemIntegrations.endLiveActivity());
      }
    });
    ref.listen<AsyncValue<SessionState>>(sessionProvider, (_, next) {
      final signedIn = next.value?.signedIn == true;
      _syncOverviewPublisher(signedIn);
      if (!signedIn) return;
      final pending = _pendingSystemIntent;
      if (pending == null) return;
      _pendingSystemIntent = null;
      unawaited(_handleSystemIntent(pending));
    });
    return MaterialApp.router(
      title: 'LifeOS',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(glassTint: tint),
      darkTheme: AppTheme.dark(glassTint: tint),
      themeMode: themePreference.mode,
      routerConfig: ref.watch(routerProvider),
      // No stretch or glow on edge drags; Android matches the desktop feel.
      scrollBehavior: const LifeScrollBehavior(),
      builder: (context, child) {
        final app = child ?? const SizedBox.shrink();
        if (Theme.of(context).platform == TargetPlatform.iOS) {
          // iOS 用 FragmentProgram 液态背景；LiquidGlassHost 仍要保留，
          // 卡片才会走真实的折射镜片而不是降级的 Lite 表面。
          return _LiquidAppShell(child: app);
        }
        return AmbientBackdrop(child: app);
      },
      locale: const Locale('zh', 'CN'),
      supportedLocales: const [Locale('zh', 'CN'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
    );
  }
}

/// 只在路由转场状态变化时重建自己。
///
/// 之前 `routeTransitioning` 由 [_LifeOsAppState.build] 直接 watch，转场开始和
/// 结束都会重建整个 MaterialApp / Router，返回最后一帧正好落在这上面，就会
/// 出现“画面抽一下”。背景暂停改由 [LifeOSLiquidBackground.paused] 处理：
/// 既不重建上层页面树，也不改变绘制器参数，恢复时从原相位继续。
class _LiquidAppShell extends ConsumerWidget {
  const _LiquidAppShell({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final paused = ref.watch(routeTransitionProvider);
    return LiquidGlassHost(
      child: LifeOSLiquidBackground(
        brightness: Theme.of(context).brightness,
        // 减少动态效果时整段静止；普通转场只暂停重绘，参数保持不变。
        motionIntensity: MediaQuery.disableAnimationsOf(context) ? 0 : 1,
        paused: paused,
        child: child,
      ),
    );
  }
}

DateTime _dayOnly(DateTime value) =>
    DateTime(value.year, value.month, value.day);
