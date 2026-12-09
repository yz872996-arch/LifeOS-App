import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/ui/motion.dart';
import '../core/ui/life_icons.dart';
import '../core/ui/life_detail_route.dart';
import '../core/ui/route_transition.dart';
import '../features/appearance/presentation/appearance_screen.dart';
import '../features/auth/application/session.dart';
import '../features/auth/presentation/auth_screen.dart';
import '../features/dashboard/presentation/home_screen.dart';
import '../features/discover/presentation/discover_screen.dart';
import '../features/ledger/presentation/ledger_screen.dart';
import '../features/onboarding/application/welcome_controller.dart';
import '../features/onboarding/presentation/welcome_screen.dart';
import '../features/reports/presentation/health_report_screen.dart';
import '../features/settings/presentation/settings_screen.dart';
import '../features/settings/presentation/settings_detail_screens.dart';
import '../features/settings/presentation/system_integration_screen.dart';
import '../features/settings/presentation/user_settings_screen.dart';
import '../features/sources/presentation/sources_screen.dart';
import '../features/updates/presentation/updates_screen.dart';
import 'app_frame.dart';

final _rootNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'root');

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = ValueNotifier<int>(0);
  final transitionObserver = LifeRouteTransitionObserver(
    (active) => ref.read(routeTransitionProvider.notifier).set(active),
  );
  // 只在"登录 / 退出"这种会改变重定向的状态上刷新路由。
  // 之前监听整个 SessionState：离线提示、资料补全都会重建整棵路由，
  // 正在返回或切页时就会卡住一下。
  ref.listen<bool>(
    sessionProvider.select((value) => value.value?.signedIn ?? false),
    (_, _) => refresh.value++,
  );
  ref.listen<bool>(welcomeDoneProvider, (_, _) => refresh.value++);

  final router = GoRouter(
    navigatorKey: _rootNavigatorKey,
    initialLocation: '/',
    refreshListenable: refresh,
    observers: [transitionObserver],
    redirect: (context, state) {
      final session = ref.read(sessionProvider);
      final location = state.matchedLocation;
      final welcomed = ref.read(welcomeDoneProvider);

      final signedIn = session.value?.signedIn ?? false;
      if (!signedIn) {
        if (!welcomed) {
          return location == '/welcome' ? null : '/welcome';
        }
        if (location == '/welcome') return '/auth';
        return location == '/auth' ? null : '/auth';
      }
      if (location == '/auth' || location == '/welcome') {
        return '/';
      }
      return null;
    },
    routes: [
      GoRoute(path: '/welcome', builder: (_, _) => const WelcomeScreen()),
      GoRoute(path: '/auth', builder: (_, _) => const AuthScreen()),
      StatefulShellRoute(
        builder: (context, state, navigationShell) =>
            _MainShell(navigationShell: navigationShell),
        navigatorContainerBuilder: (context, navigationShell, children) =>
            SectionPager(
              index: navigationShell.currentIndex,
              children: children,
            ),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(path: '/', builder: (_, _) => const OverviewScreen()),
            ],
          ),
          StatefulShellBranch(
            // 预加载让五个分支在壳层首次出现时就完成 build，切页时只付
            // 一次布局与绘制，不会在动画中间停下来建一棵新树。
            preload: true,
            routes: [
              GoRoute(path: '/totals', builder: (_, _) => const TotalsScreen()),
            ],
          ),
          StatefulShellBranch(
            preload: true,
            routes: [
              GoRoute(path: '/ledger', builder: (_, _) => const LedgerScreen()),
            ],
          ),
          StatefulShellBranch(
            preload: true,
            routes: [
              GoRoute(
                path: '/discover',
                builder: (_, _) => const DiscoverScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            preload: true,
            routes: [
              GoRoute(
                path: '/settings',
                builder: (_, _) => const SettingsScreen(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/settings/sources',
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) =>
            _settingsPage(context, state, const SourcesScreen()),
      ),
      GoRoute(
        path: '/settings/updates',
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) =>
            _settingsPage(context, state, const UpdatesScreen()),
      ),
      GoRoute(
        path: '/settings/user',
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) =>
            _settingsPage(context, state, const UserSettingsScreen()),
      ),
      GoRoute(
        path: '/settings/appearance',
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) =>
            _settingsPage(context, state, const AppearanceScreen()),
      ),
      GoRoute(
        path: '/settings/theme',
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) =>
            _settingsPage(context, state, const ThemeSettingsScreen()),
      ),
      GoRoute(
        path: '/settings/goals',
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) =>
            _settingsPage(context, state, const GoalsSettingsScreen()),
      ),
      GoRoute(
        path: '/settings/privacy',
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) =>
            _settingsPage(context, state, const PrivacySettingsScreen()),
      ),
      GoRoute(
        path: '/settings/system',
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) =>
            _settingsPage(context, state, const SystemIntegrationScreen()),
      ),
      GoRoute(
        path: '/settings/report',
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) =>
            _settingsPage(context, state, const HealthReportScreen()),
      ),
    ],
  );

  ref.onDispose(() {
    transitionObserver.dispose();
    router.dispose();
    refresh.dispose();
  });
  return router;
});

Page<void> _settingsPage(
  BuildContext context,
  GoRouterState state,
  Widget child,
) {
  return LifeDetailPage<void>(
    key: state.pageKey,
    debugLabel: state.matchedLocation,
    builder: (_) => child,
  );
}

class _MainShell extends ConsumerWidget {
  const _MainShell({required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final section = AppSection.values[navigationShell.currentIndex];
    final actions = switch (section) {
      AppSection.overview => [
        FrameAction(
          tooltip: '编辑数据',
          icon: Icons.edit_note_rounded,
          iosIcon: LifeIcons.edit,
          onPressed: () => openDayEditorForSelectedDay(context, ref),
        ),
        FrameAction(
          tooltip: '刷新',
          icon: Icons.refresh_rounded,
          iosIcon: LifeIcons.refresh,
          onPressed: () => refreshOverviewWithFeedback(context, ref),
        ),
      ],
      AppSection.totals || AppSection.ledger => [
        FrameAction(
          tooltip: '刷新',
          icon: Icons.refresh_rounded,
          iosIcon: LifeIcons.refresh,
          onPressed: () => refreshOverviewWithFeedback(context, ref),
        ),
      ],
      _ => const <FrameAction>[],
    };
    return AppFrame(
      section: section,
      title: switch (section) {
        AppSection.overview => '概览',
        AppSection.totals => '总览',
        AppSection.ledger => '记账',
        AppSection.discover => '发现',
        AppSection.settings => '设置',
      },
      subtitle: switch (section) {
        AppSection.overview => '家庭健康与日常记录',
        AppSection.totals => '全部数据、历史与明细',
        AppSection.ledger => '每日支出、分类与月度汇总',
        AppSection.discover => '家人、状态与共同记录',
        AppSection.settings => '性能、主题、数据与账号',
      },
      actions: actions,
      onSectionSelected: (next) => navigationShell.goBranch(
        next.index,
        initialLocation: next.index == navigationShell.currentIndex,
      ),
      child: navigationShell,
    );
  }
}
