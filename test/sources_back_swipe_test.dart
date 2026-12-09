import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:lifeos_app/core/theme/app_theme.dart';
import 'package:lifeos_app/core/ui/detail_scaffold.dart';
import 'package:lifeos_app/core/ui/life_detail_route.dart';
import 'package:lifeos_app/core/ui/route_transition.dart';
import 'package:material_ui/material_ui.dart';

final _rootNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'root');

GoRouter _buildRouter(NavigatorObserver observer) {
  return GoRouter(
    navigatorKey: _rootNavigatorKey,
    initialLocation: '/settings',
    observers: [observer],
    routes: [
      // 与正式 Router 一样：设置页在 Shell 分支里，数据来源挂在根 Navigator。
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) =>
            Scaffold(body: shell, bottomNavigationBar: const Text('nav')),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/settings',
                builder: (context, state) => ListView(
                  children: [
                    TextButton(
                      onPressed: () => context.push('/settings/sources'),
                      child: const Text('数据来源'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/settings/sources',
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) => LifeDetailPage<void>(
          key: state.pageKey,
          builder: (_) => DetailScaffold(
            title: '数据来源',
            child: ListView(children: const [SizedBox(height: 2000)]),
          ),
        ),
      ),
    ],
  );
}

void main() {
  testWidgets('LifeDetailPage 创建的路由必须带着 page settings', (tester) async {
    final page = LifeDetailPage<void>(
      key: const ValueKey('sources'),
      builder: (_) => const SizedBox.shrink(),
    );
    late Route<void> route;
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(platform: TargetPlatform.iOS),
        home: Builder(
          builder: (context) {
            route = page.createRoute(context);
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    // GoRouter 会拿这个 settings 跟下一次 build 的 Page 比较；
    // 不相等时整个路由被替换，侧滑动画就停在半路。
    expect(route.settings, same(page));
    expect((route.settings as Page<void>).key, const ValueKey('sources'));
  });

  testWidgets('数据来源页从左边右滑可以完整返回，不会停在半路', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final container = ProviderContainer();
    addTearDown(container.dispose);
    final observer = LifeRouteTransitionObserver(
      (active) => container.read(routeTransitionProvider.notifier).set(active),
    );
    addTearDown(observer.dispose);
    final router = _buildRouter(observer);
    addTearDown(router.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: Consumer(
          builder: (context, ref, _) {
            // 根应用会在这个状态变化时重建背景。
            ref.watch(routeTransitionProvider);
            return MaterialApp.router(
              theme: AppTheme.light(),
              routerConfig: router,
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('数据来源'));
    await tester.pumpAndSettle();
    expect(find.byType(DetailScaffold), findsOneWidget);

    final route =
        ModalRoute.of(tester.element(find.byType(DetailScaffold)))!
            as PageRoute<void>;
    final gesture = await tester.startGesture(const Offset(3, 600));
    for (var i = 0; i < 10; i++) {
      await gesture.moveBy(const Offset(26, 0));
      await tester.pump();
    }
    expect(route.animation!.value, lessThan(1));
    await gesture.up();
    await tester.pump();
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 32));
    }

    expect(find.byType(DetailScaffold), findsNothing);
    expect(route.animation!.status, AnimationStatus.dismissed);
    expect(tester.takeException(), isNull);
  });
}
