import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/auth/token_store.dart';
import '../core/theme/app_theme.dart';
import '../core/ui/lifeos_liquid_background.dart';
import '../core/ui/liquid_glass.dart';
import '../core/ui/motion.dart';
import '../features/auth/application/session.dart';
import '../features/auth/application/scope_storage.dart';
import '../features/appearance/application/backdrop_settings.dart';
import '../features/dashboard/application/data_freshness.dart';
import '../features/dashboard/application/overview_controller.dart';
import '../features/dashboard/application/overview_refresh_policy.dart';
import '../features/dashboard/data/overview_cache.dart';
import '../features/sources/application/phone_health_controller.dart';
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

  @override
  void initState() {
    super.initState();
    _lastOverviewRefreshAt = DateTime.now();
    WidgetsBinding.instance.addObserver(this);
    // 冷启动也走一次「同步 + 刷新」：缓存先上屏，网络结果到了再替换，
    // 用户能看到顶部的刷新动画，而不是盯着一个看起来没动静的页面。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(_syncThenRefresh(true));
    });
  }

  @override
  void dispose() {
    for (final timer in _settleTimers) {
      timer.cancel();
    }
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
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
    if (shouldRefresh) _lastOverviewRefreshAt = now;
    unawaited(_syncThenRefresh(shouldRefresh));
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

  @override
  Widget build(BuildContext context) {
    final themePreference = ref.watch(themeSettingsProvider);
    final tint = ref.watch(
      backdropSettingsProvider.select((settings) => settings.glassTint.color),
    );
    ref.listen<String>(accountScopeProvider, (previous, next) {
      if (previous != null && previous != next) {
        unawaited(ref.read(overviewCacheProvider).clearScope(previous));
        unawaited(clearAccountLocalData(previous));
        // 内存里的概览和选中日期都属于旧账号，一起丢掉。
        ref.invalidate(overviewProvider);
        ref.invalidate(selectedDayProvider);
        ref.read(lastSyncedAtProvider.notifier).reset();
      }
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
          return LiquidGlassHost(
            child: LifeOSLiquidBackground(
              brightness: Theme.of(context).brightness,
              motionIntensity: MediaQuery.disableAnimationsOf(context)
                  ? 0
                  : 1,
              child: app,
            ),
          );
        }
        return AmbientBackdrop(child: app);
      },
      locale: const Locale('zh', 'CN'),
      supportedLocales: const [Locale('zh', 'CN'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
    );
  }
}

DateTime _dayOnly(DateTime value) =>
    DateTime(value.year, value.month, value.day);
