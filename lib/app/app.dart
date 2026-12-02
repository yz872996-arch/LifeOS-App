import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/auth/token_store.dart';
import '../core/theme/app_theme.dart';
import '../core/ui/liquid_glass.dart';
import '../core/ui/motion.dart';
import '../features/auth/application/session.dart';
import '../features/appearance/application/backdrop_settings.dart';
import '../features/dashboard/application/overview_controller.dart';
import '../features/dashboard/application/overview_refresh_policy.dart';
import '../features/dashboard/data/overview_cache.dart';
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

  @override
  void initState() {
    super.initState();
    _lastOverviewRefreshAt = DateTime.now();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState lifecycle) {
    if (lifecycle == AppLifecycleState.resumed) {
      final now = DateTime.now();
      final shouldRefresh = shouldRefreshOverviewOnResume(
        now: now,
        lastObservedDay: _observedDay,
        selectedDay: ref.read(selectedDayProvider),
        lastRefreshAt: _lastOverviewRefreshAt,
      );
      _observedDay = _dayOnly(now);
      if (shouldRefresh) {
        _lastOverviewRefreshAt = now;
        _refreshOverview();
      }
    }
  }

  void _refreshOverview() {
    final session = ref.read(sessionProvider).value;
    if (session?.signedIn != true) return;
    unawaited(ref.read(overviewProvider.notifier).refresh());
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
      builder: (context, child) =>
          AmbientBackdrop(child: child ?? const SizedBox.shrink()),
      locale: const Locale('zh', 'CN'),
      supportedLocales: const [Locale('zh', 'CN'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
    );
  }
}

DateTime _dayOnly(DateTime value) =>
    DateTime(value.year, value.month, value.day);
