import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 是否有页面路由正在推入或退出。
///
/// iOS 上背景是持续重绘的 FragmentProgram 着色器，玻璃镜片和顶栏模糊都会
/// 每帧重新采样它。路由转场期间把背景动画停住，转场只做位移动画，避免
/// 两套逐帧工作叠在一起造成入/出页面时的停顿。
final routeTransitionProvider = NotifierProvider<RouteTransitionNotifier, bool>(
  RouteTransitionNotifier.new,
);

class RouteTransitionNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void set(bool value) {
    if (state == value) return;
    state = value;
  }
}

/// 观察根导航器上的页面转场，并在动画结束后稍等一帧再恢复背景。
class LifeRouteTransitionObserver extends NavigatorObserver {
  LifeRouteTransitionObserver(this._onChanged);

  final void Function(bool active) _onChanged;
  final Set<Route<dynamic>> _watched = <Route<dynamic>>{};
  Timer? _settle;
  bool _desired = false;
  bool _scheduled = false;

  /// 导航回调可能在 build 阶段触发，直接改 provider 会撞上 Riverpod 的
  /// “build 期间禁止修改状态”保护，所以统一推迟到当前帧之后。
  void _setActive(bool active) {
    _desired = active;
    if (_scheduled) return;
    _scheduled = true;
    scheduleMicrotask(() {
      _scheduled = false;
      _onChanged(_desired);
    });
  }

  void _track(Route<dynamic>? route) {
    if (route == null || !_watched.add(route)) return;
    if (route is TransitionRoute<dynamic>) {
      final animation = route.animation;
      if (animation == null) return;
      animation.addStatusListener(_handleStatus);
      // 首屏路由在观察者挂上之前就已经完成动画，不会再补一次状态回调。
      if (animation.status == AnimationStatus.completed ||
          animation.status == AnimationStatus.dismissed) {
        _handleStatus(animation.status);
      }
    }
  }

  void _handleStatus(AnimationStatus status) {
    if (status == AnimationStatus.forward ||
        status == AnimationStatus.reverse) {
      _settle?.cancel();
      _setActive(true);
      return;
    }
    _settle?.cancel();
    // 等最后一帧合成完再恢复，避免在返回的最后几帧重新开始重绘。
    _settle = Timer(const Duration(milliseconds: 160), _settleIfIdle);
  }

  /// 同一条路由可能连续收到两次 completed（Navigator 会先让旧页
  /// 完成、再补一次状态），不能靠计数判断；稳定后直接看当前动画状态。
  void _settleIfIdle() {
    final running = _watched.any((route) {
      if (route is! TransitionRoute<dynamic>) return false;
      final status = route.animation?.status;
      return status == AnimationStatus.forward ||
          status == AnimationStatus.reverse;
    });
    if (running) return;
    _setActive(false);
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _setActive(true);
    _track(route);
    _track(previousRoute);
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _setActive(true);
    _track(route);
    _track(previousRoute);
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    _setActive(true);
    _track(newRoute);
  }

  @override
  void didStartUserGesture(
    Route<dynamic> route,
    Route<dynamic>? previousRoute,
  ) {
    _setActive(true);
  }

  @override
  void didStopUserGesture() {
    _settle?.cancel();
    _settle = Timer(const Duration(milliseconds: 160), _settleIfIdle);
  }

  void dispose() {
    _settle?.cancel();
    for (final route in _watched) {
      if (route is TransitionRoute<dynamic>) {
        route.animation?.removeStatusListener(_handleStatus);
      }
    }
    _watched.clear();
  }
}
