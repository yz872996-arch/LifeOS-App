import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos_app/core/theme/app_theme.dart';
import 'package:lifeos_app/core/ui/motion.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('程序化刷新时显示正在更新状态', (tester) async {
    Widget indicator({required bool refreshing}) {
      return MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: LifeRefreshIndicator(
            refreshing: refreshing,
            showRefreshingLabel: true,
            semanticLabel: '正在更新数据',
            onRefresh: () async {},
            child: ListView(children: const [SizedBox(height: 600)]),
          ),
        ),
      );
    }

    await tester.pumpWidget(indicator(refreshing: true));
    await tester.pump();
    expect(find.text('正在更新数据'), findsOneWidget);

    await tester.pumpWidget(indicator(refreshing: false));
    await tester.pumpAndSettle();
    expect(find.text('正在更新数据'), findsNothing);
  });

  testWidgets('scroll reveal keeps content in the tree and settles', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: ListView(
            children: [
              SizedBox(height: 220),
              const ScrollReveal(order: 2, child: Text('进入视野')),
            ],
          ),
        ),
      ),
    );

    expect(find.text('进入视野'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 800));
    expect(find.text('进入视野'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('scroll reveal scrubs with the scroll position', (tester) async {
    final revealKey = GlobalKey();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: Column(
              children: [
                const SizedBox(height: 570),
                ScrollReveal(
                  key: revealKey,
                  offset: 56,
                  child: const SizedBox(height: 120, child: Text('连续滚动入场')),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    double opacity() => tester
        .widget<Opacity>(
          find
              .descendant(
                of: find.byKey(revealKey),
                matching: find.byType(Opacity),
              )
              .first,
        )
        .opacity;

    final before = opacity();
    final scrollable = tester.state<ScrollableState>(find.byType(Scrollable));
    scrollable.position.jumpTo(80);
    await tester.pump();
    await tester.pump();
    final after = opacity();

    expect(before, lessThan(0.2));
    expect(after, greaterThan(before));
    expect(tester.takeException(), isNull);
  });

  testWidgets('smooth scroll eases wheel input back to native position', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: LifeScrollSmoother(
            child: ListView(
              children: const [SizedBox(height: 1600, child: Text('内容'))],
            ),
          ),
        ),
      ),
    );

    double pixels() =>
        tester.state<ScrollableState>(find.byType(Scrollable)).position.pixels;

    final pointer = TestPointer(7, PointerDeviceKind.mouse);
    await tester.sendEventToBinding(pointer.hover(const Offset(300, 320)));
    await tester.sendEventToBinding(pointer.scroll(const Offset(0, 180)));
    // The wheel jump is claimed and replayed by the smoother.
    expect(pixels(), 0);

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 32));
    final easing = pixels();
    expect(easing, greaterThan(0));
    expect(easing, lessThan(180));

    for (var i = 0; i < 70; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(pixels(), closeTo(180, 0.5));
    expect(
      find.byKey(const ValueKey('life-scroll-smoother-transform')),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('smooth scroll keeps touch dragging direct', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: LifeScrollSmoother(
            child: ListView(children: const [SizedBox(height: 1600)]),
          ),
        ),
      ),
    );

    double pixels() =>
        tester.state<ScrollableState>(find.byType(Scrollable)).position.pixels;

    final gesture = await tester.startGesture(const Offset(300, 320));
    await gesture.moveBy(const Offset(0, -120));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));

    expect(pixels(), closeTo(120, 8));
    expect(
      find.byKey(const ValueKey('life-scroll-smoother-overlay')),
      findsNothing,
    );
    await gesture.up();
    expect(tester.takeException(), isNull);
  });

  testWidgets('iphone keeps native bouncing momentum', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        scrollBehavior: const LifeScrollBehavior(),
        home: Scaffold(
          body: ListView(children: const [SizedBox(height: 1600)]),
        ),
      ),
    );

    ScrollPhysics? physics = tester
        .state<ScrollableState>(find.byType(Scrollable))
        .position
        .physics;
    BouncingScrollPhysics? bouncing;
    while (physics != null) {
      if (physics is BouncingScrollPhysics) {
        bouncing = physics;
        break;
      }
      physics = physics.parent;
    }

    expect(bouncing, isNotNull);
    expect(bouncing!.decelerationRate, ScrollDecelerationRate.normal);
    expect(tester.takeException(), isNull);
  });

  testWidgets('iphone wheel input is left to the native scrollable', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: LifeScrollSmoother(
            child: ListView(children: const [SizedBox(height: 1600)]),
          ),
        ),
      ),
    );

    double pixels() =>
        tester.state<ScrollableState>(find.byType(Scrollable)).position.pixels;

    final pointer = TestPointer(13, PointerDeviceKind.mouse);
    await tester.sendEventToBinding(pointer.hover(const Offset(300, 320)));
    await tester.sendEventToBinding(pointer.scroll(const Offset(0, 120)));

    expect(pixels(), closeTo(120, 0.5));
    expect(
      find.byKey(const ValueKey('life-scroll-smoother-overlay')),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('iphone touch drag scrubs the reveal effect', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);

    final revealKey = GlobalKey();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        scrollBehavior: const LifeScrollBehavior(),
        home: Scaffold(
          body: LifeScrollSmoother(
            child: ListView(
              children: [
                const SizedBox(height: 570),
                ScrollReveal(
                  key: revealKey,
                  offset: 56,
                  child: const SizedBox(height: 120, child: Text('滑动入场')),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    double opacity() => tester
        .widget<Opacity>(
          find
              .descendant(
                of: find.byKey(revealKey),
                matching: find.byType(Opacity),
              )
              .first,
        )
        .opacity;

    final before = opacity();
    final gesture = await tester.startGesture(const Offset(200, 400));
    await gesture.moveBy(const Offset(0, -160));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    final after = opacity();

    expect(before, lessThan(0.2));
    expect(after, greaterThan(before + 0.3));
    await gesture.up();
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);
  });

  testWidgets('smooth scroll keeps every wheel notch in a burst', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: LifeScrollSmoother(
            child: ListView(children: const [SizedBox(height: 2400)]),
          ),
        ),
      ),
    );

    double pixels() =>
        tester.state<ScrollableState>(find.byType(Scrollable)).position.pixels;

    final pointer = TestPointer(11, PointerDeviceKind.mouse);
    await tester.sendEventToBinding(pointer.hover(const Offset(300, 320)));
    for (var i = 0; i < 4; i++) {
      await tester.sendEventToBinding(pointer.scroll(const Offset(0, 300)));
    }
    await tester.pump();
    for (var i = 0; i < 80; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }

    expect(pixels(), closeTo(1200, 1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('smooth scroll yields to reduced motion', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: LifeScrollSmoother(
            child: ListView(children: const [SizedBox(height: 1600)]),
          ),
        ),
      ),
    );

    double pixels() =>
        tester.state<ScrollableState>(find.byType(Scrollable)).position.pixels;

    final pointer = TestPointer(9, PointerDeviceKind.mouse);
    await tester.sendEventToBinding(pointer.hover(const Offset(300, 320)));
    await tester.sendEventToBinding(pointer.scroll(const Offset(0, 120)));
    // Reduced motion falls straight through to the native scrollable.
    expect(pixels(), closeTo(120, 0.5));
    expect(tester.takeException(), isNull);
  });

  testWidgets('loader and buffer bar support reduced motion', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: const Scaffold(
          body: Column(
            children: [
              LifeLoader(size: 24),
              LifeBufferBar(),
              LifeBufferBar(value: 0.42, height: 6),
            ],
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(LifeLoader), findsOneWidget);
    expect(find.byType(LifeBufferBar), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('section pager slides both pages in the travel direction', (
    tester,
  ) async {
    var index = 0;
    late StateSetter update;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              update = setState;
              return SectionPager(
                index: index,
                children: const [
                  Text('page 0'),
                  Text('page 1'),
                  Text('page 2'),
                ],
              );
            },
          ),
        ),
      ),
    );

    expect(find.text('page 0'), findsOneWidget);
    expect(find.text('page 2'), findsNothing);

    update(() => index = 2);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 180));
    expect(find.text('page 0'), findsOneWidget);
    expect(find.text('page 2'), findsOneWidget);

    final incoming = tester.widget<FractionalTranslation>(
      find
          .ancestor(
            of: find.text('page 2'),
            matching: find.byType(FractionalTranslation),
          )
          .first,
    );
    expect(incoming.translation.dx, greaterThan(0));

    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('page 2'), findsOneWidget);
    expect(find.text('page 0'), findsNothing);

    update(() => index = 0);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 180));
    final backwards = tester.widget<FractionalTranslation>(
      find
          .ancestor(
            of: find.text('page 0'),
            matching: find.byType(FractionalTranslation),
          )
          .first,
    );
    expect(backwards.translation.dx, lessThan(0));

    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('page 0'), findsOneWidget);
    expect(find.text('page 2'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('pull to refresh reveals the buffer signal', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: LifeRefreshIndicator(
            onRefresh: () async {
              await Future<void>.delayed(const Duration(milliseconds: 80));
            },
            child: ListView(children: const [SizedBox(height: 1200)]),
          ),
        ),
      ),
    );
    expect(find.byType(LifeBufferBar), findsNothing);

    final gesture = await tester.startGesture(const Offset(300, 220));
    await gesture.moveBy(const Offset(0, 140));
    await tester.pump();
    expect(find.byType(LifeBufferBar), findsOneWidget);

    await gesture.up();
    await tester.pump(const Duration(milliseconds: 120));
    expect(tester.takeException(), isNull);
  });

  testWidgets('edge drags never stretch the scrollable', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        scrollBehavior: const LifeScrollBehavior(),
        home: Scaffold(
          body: ListView(
            children: const [SizedBox(height: 400, child: Text('列表'))],
          ),
        ),
      ),
    );

    final gesture = await tester.startGesture(const Offset(300, 300));
    await gesture.moveBy(const Offset(0, 140));
    await tester.pump();

    expect(find.byType(StretchingOverscrollIndicator), findsNothing);
    expect(find.byType(GlowingOverscrollIndicator), findsNothing);

    await gesture.up();
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}
