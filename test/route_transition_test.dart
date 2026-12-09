import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos_app/core/theme/app_theme.dart';
import 'package:lifeos_app/core/ui/life_detail_route.dart';
import 'package:lifeos_app/core/ui/route_transition.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('页面转场期间暂停背景，结束后自动恢复', (tester) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final observer = LifeRouteTransitionObserver(
      (active) => container.read(routeTransitionProvider.notifier).set(active),
    );
    addTearDown(observer.dispose);

    bool? active;
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          navigatorObservers: [observer],
          home: Consumer(
            builder: (context, ref, _) {
              active = ref.watch(routeTransitionProvider);
              return const Text('home');
            },
          ),
        ),
      ),
    );
    // 首帧的入场动画结束后回到空闲状态。
    await tester.pump(const Duration(milliseconds: 600));
    expect(active, isFalse);

    Navigator.of(tester.element(find.text('home')))
        .push(MaterialPageRoute<void>(builder: (_) => const Text('detail')));
    await tester.pump();
    expect(active, isTrue, reason: '推进页面时应当暂停背景重绘');

    await tester.pumpAndSettle();
    // 转场动画结束后，观察器还要等 160ms 才恢复背景。
    await tester.pump(const Duration(milliseconds: 240));
    await tester.pump();
    await tester.pump();
    expect(
      container.read(routeTransitionProvider),
      isFalse,
      reason: '入场动画结束后应当恢复',
    );
    Navigator.of(tester.element(find.text('detail'))).pop();
    await tester.pump();
    expect(active, isTrue, reason: '返回时也应当暂停背景重绘');

    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 240));
    await tester.pump();
    await tester.pump();
    expect(container.read(routeTransitionProvider), isFalse);
  });

  testWidgets('iOS 侧滑返回完成后真正退出详情页', (tester) async {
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

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: Consumer(
          builder: (context, ref, _) {
            // 根应用会监听这个 provider，并在手势期间重建背景。
            ref.watch(routeTransitionProvider);
            return MaterialApp(
              theme: AppTheme.light(),
              navigatorObservers: [observer],
              home: Builder(
                builder: (context) => Scaffold(
                  body: Center(
                    child: TextButton(
                      onPressed: () => Navigator.of(context).push(
                        lifeDetailRouteForPlatform<void>(
                          context: context,
                          debugLabel: 'sources',
                          builder: (_) => const Scaffold(body: Text('数据来源详情')),
                        ),
                      ),
                      child: const Text('打开详情'),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );

    await tester.tap(find.text('打开详情'));
    await tester.pumpAndSettle();
    expect(find.text('数据来源详情'), findsOneWidget);

    final gesture = await tester.startGesture(const Offset(3, 420));
    await gesture.moveBy(const Offset(260, 0));
    await tester.pump();
    expect(find.text('数据来源详情'), findsOneWidget);
    await gesture.up();
    await tester.pumpAndSettle();

    expect(find.text('数据来源详情'), findsNothing);
    expect(find.text('打开详情'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
