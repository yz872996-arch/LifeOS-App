import 'dart:ui' show lerpDouble;

import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoPageRoute;
import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

typedef LifeDetailFlightBuilder = Widget? Function(
  BuildContext context,
  double progress,
  Rect rect,
  BorderRadius borderRadius,
);

class LifeDetailPage<T> extends Page<T> {
  const LifeDetailPage({
    required this.builder,
    super.key,
    this.debugLabel,
    this.flight,
  });

  final WidgetBuilder builder;
  final String? debugLabel;
  final LifeDetailFlight? flight;

  @override
  Route<T> createRoute(BuildContext context) {
    return lifeDetailRouteForPlatform<T>(
      context: context,
      builder: builder,
      debugLabel: debugLabel,
      flight: flight,
      settings: this,
    );
  }
}

/// A shared geometry that can fly from a source card into the detail header.
class LifeDetailFlight {
  const LifeDetailFlight({
    required this.fromRect,
    required this.targetRect,
    required this.builder,
  });

  final Rect? fromRect;
  final Rect targetRect;
  final LifeDetailFlightBuilder builder;
}

/// Every pushed detail screen uses this route so the page motion, reverse
/// duration and iOS edge-pop gesture stay consistent.
Route<T> lifeDetailRoute<T>({
  required WidgetBuilder builder,
  String? debugLabel,
  LifeDetailFlight? flight,
  bool pageFades = true,
  RouteSettings? settings,
}) {
  return _LifeMaterialDetailRoute<T>(
    builder: builder,
    debugLabelOverride: debugLabel,
    flight: flight,
    pageFades: pageFades,
    settings: settings,
  );
}

Route<T> lifeDetailRouteForPlatform<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  String? debugLabel,
  LifeDetailFlight? flight,
  RouteSettings? settings,
}) {
  if (Theme.of(context).platform == TargetPlatform.iOS) {
    return _LifeCupertinoDetailRoute<T>(
      builder: builder,
      debugLabelOverride: debugLabel,
      flight: flight,
      settings: settings,
    );
  }
  return lifeDetailRoute<T>(
    builder: builder,
    debugLabel: debugLabel,
    flight: flight,
    settings: settings,
  );
}

class _LifeCupertinoDetailRoute<T> extends CupertinoPageRoute<T> {
  _LifeCupertinoDetailRoute({
    required super.builder,
    this.debugLabelOverride,
    required this.flight,
    super.settings,
  });

  final LifeDetailFlight? flight;
  final String? debugLabelOverride;

  @override
  String get debugLabel => debugLabelOverride ?? super.debugLabel;

  @override
  Duration get transitionDuration => AppMotion.detail;

  @override
  Duration get reverseTransitionDuration => AppMotion.detailExit;

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final native = super.buildTransitions(
      context,
      animation,
      secondaryAnimation,
      // 给详情页内容一层独立缓存：iOS 侧滑/返回时只做位移动画，
      // 不必每帧重新栅格化整页文字和卡片阴影。
      RepaintBoundary(child: child),
    );
    // iOS 用系统原生的 push/pop（含左边缘返回）。额外的共享元素浮层会在
    // 侧滑时露出垫底色、并且每帧重建一次卡片，既发黑又掉帧。
    return native;
  }
}

class _LifeMaterialDetailRoute<T> extends PageRoute<T> {
  _LifeMaterialDetailRoute({
    required this.builder,
    this.debugLabelOverride,
    required this.flight,
    required this.pageFades,
    super.settings,
  });

  final WidgetBuilder builder;
  final LifeDetailFlight? flight;
  final bool pageFades;
  final String? debugLabelOverride;

  @override
  String get debugLabel => debugLabelOverride ?? super.debugLabel;

  @override
  Duration get transitionDuration => AppMotion.detail;

  @override
  Duration get reverseTransitionDuration => AppMotion.detailExit;

  @override
  bool get opaque => true;

  @override
  Color? get barrierColor => null;

  @override
  String? get barrierLabel => null;

  @override
  bool get maintainState => true;

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) => builder(context);

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    return _LifeFlightLayer(
      animation: animation,
      flight: flight,
      pageFades: pageFades,
      child: _LifeRouteMotion(animation: animation, child: child),
    );
  }
}

class _LifeRouteMotion extends StatelessWidget {
  const _LifeRouteMotion({required this.animation, required this.child});

  final Animation<double> animation;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    final enter = CurvedAnimation(
      parent: animation,
      curve: AppMotion.detailCurve,
      reverseCurve: AppMotion.detailExitCurve,
    );
    final height = MediaQuery.sizeOf(context).height;
    return AnimatedBuilder(
      animation: enter,
      child: RepaintBoundary(child: child),
      builder: (context, child) {
        final value = enter.value;
        return Opacity(
          opacity: Curves.easeOut.transform(value.clamp(0.0, 1.0)),
          child: Transform.translate(
            offset: Offset(0, height * 0.014 * (1 - value)),
            child: Transform.scale(
              scale: lerpDouble(0.985, 1, value),
              alignment: Alignment.topCenter,
              child: child,
            ),
          ),
        );
      },
    );
  }
}

class _LifeFlightLayer extends StatelessWidget {
  const _LifeFlightLayer({
    required this.animation,
    required this.flight,
    required this.pageFades,
    required this.child,
  });

  final Animation<double> animation;
  final LifeDetailFlight? flight;
  final bool pageFades;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final flight = this.flight;
    final source = flight?.fromRect;
    if (flight == null || source == null) return child;
    final page = RepaintBoundary(child: child);
    return Stack(
      fit: StackFit.expand,
      children: [
        // 只有会整体淡入的 Material 路由需要垫一层不透明底色；
        // iOS 走原生 push/pop，垫底会在侧滑返回时露出一条深色/空白。
        if (pageFades)
          Positioned.fill(
            child: ColoredBox(color: Theme.of(context).colorScheme.surface),
          ),
        if (pageFades)
          AnimatedBuilder(
            animation: animation,
            child: page,
            builder: (context, page) {
              final fade = const Interval(
                0.22,
                1,
                curve: AppMotion.detailCurve,
              ).transform(animation.value);
              return Opacity(opacity: fade, child: page);
            },
          )
        else
          page,
        Positioned.fill(
          child: IgnorePointer(
            child: AnimatedBuilder(
              animation: animation,
              builder: (context, _) {
                if (MediaQuery.disableAnimationsOf(context)) {
                  return const SizedBox.shrink();
                }
                final raw = animation.value.clamp(0.0, 1.0);
                final geometry = AppMotion.flightCurve.transform(raw);
                final fade =
                    1 -
                    const Interval(
                      0.7,
                      1,
                      curve: Curves.easeOut,
                    ).transform(raw);
                if (fade <= 0) return const SizedBox.shrink();
                final rect = Rect.lerp(source, flight.targetRect, geometry)!;
                final radius = BorderRadius.circular(
                  14 + (AppRadius.xl - 14) * geometry,
                );
                final flying = flight.builder(context, geometry, rect, radius);
                if (flying == null) return const SizedBox.shrink();
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    Positioned.fromRect(
                      rect: rect,
                      child: Opacity(opacity: fade, child: flying),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}
