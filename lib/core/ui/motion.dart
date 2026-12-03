import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/gestures.dart'
    show GestureBinding, PointerScrollEvent, PointerSignalEvent;
import 'package:flutter/scheduler.dart' show Ticker;
import 'package:flutter/services.dart';
import 'package:flutter/rendering.dart' show RenderAbstractViewport;
import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// Keeps edge drags still on every platform, matching the desktop feel.
///
/// Android would otherwise paint a [StretchingOverscrollIndicator], which
/// rescales the whole scrollable including its glass layers. That both
/// distorts the blurred backdrop and drops frames when the user pulls.
class LifeScrollBehavior extends MaterialScrollBehavior {
  const LifeScrollBehavior();

  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) => child;

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) {
    // Phones keep the momentum curve they ship with. On iOS that is
    // BouncingScrollSimulation, which already reproduces UIScrollView's
    // 0.998/ms exponential decay; rebuilding that curve here would only add
    // drift between the finger and the paint. Windows keeps clamping physics
    // because wheel input is smoothed by LifeScrollSmoother instead.
    return switch (getPlatform(context)) {
      TargetPlatform.iOS => const BouncingScrollPhysics(
        decelerationRate: ScrollDecelerationRate.normal,
        parent: RangeMaintainingScrollPhysics(),
      ),
      TargetPlatform.macOS => const BouncingScrollPhysics(
        decelerationRate: ScrollDecelerationRate.fast,
        parent: RangeMaintainingScrollPhysics(),
      ),
      TargetPlatform.android ||
      TargetPlatform.fuchsia ||
      TargetPlatform.linux ||
      TargetPlatform.windows => const ClampingScrollPhysics(
        parent: RangeMaintainingScrollPhysics(),
      ),
    };
  }
}

/// Adds restrained hover, focus, and spring-back feedback around any control.
class SpringPressable extends StatefulWidget {
  const SpringPressable({
    super.key,
    required this.child,
    required this.onTap,
    this.onLongPress,
    this.borderRadius = const BorderRadius.all(Radius.circular(AppRadius.pill)),
    this.semanticLabel,
    this.hoverColor,
    this.pressedScale = 0.97,
    this.hoverScale = 1.012,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final BorderRadius borderRadius;
  final String? semanticLabel;
  final Color? hoverColor;
  final double pressedScale;
  final double hoverScale;

  @override
  State<SpringPressable> createState() => _SpringPressableState();
}

class _SpringPressableState extends State<SpringPressable> {
  bool _pressed = false;
  bool _hovered = false;
  bool _focused = false;

  bool get _enabled => widget.onTap != null || widget.onLongPress != null;

  void _activate() {
    HapticFeedback.lightImpact();
    if (widget.onTap != null) widget.onTap!();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    final scale = !_enabled
        ? 1.0
        : _pressed
        ? widget.pressedScale
        : _hovered
        ? widget.hoverScale
        : 1.0;
    return Semantics(
      button: true,
      enabled: _enabled,
      label: widget.semanticLabel,
      onTap: widget.onTap != null ? _activate : null,
      onLongPress: widget.onLongPress,
      excludeSemantics: widget.semanticLabel != null,
      child: FocusableActionDetector(
        enabled: _enabled,
        mouseCursor: _enabled
            ? SystemMouseCursors.click
            : SystemMouseCursors.basic,
        shortcuts: const {
          SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
        },
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              _activate();
              return null;
            },
          ),
        },
        onShowHoverHighlight: (value) {
          if (_hovered != value) setState(() => _hovered = value);
        },
        onShowFocusHighlight: (value) {
          if (_focused != value) setState(() => _focused = value);
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: _enabled ? (_) => setState(() => _pressed = true) : null,
          onTapUp: _enabled ? (_) => setState(() => _pressed = false) : null,
          onTapCancel: _enabled ? () => setState(() => _pressed = false) : null,
          onTap: widget.onTap != null ? _activate : null,
          onLongPress: widget.onLongPress == null
              ? null
              : () {
                  HapticFeedback.lightImpact();
                  widget.onLongPress!();
                },
          child: AnimatedScale(
            scale: reducedMotion ? 1 : scale,
            duration: reducedMotion
                ? Duration.zero
                : _pressed
                ? const Duration(milliseconds: 90)
                : AppMotion.quick,
            curve: _pressed ? Curves.easeOut : AppMotion.spring,
            child: AnimatedContainer(
              duration: reducedMotion ? Duration.zero : AppMotion.quick,
              curve: AppMotion.smooth,
              decoration: BoxDecoration(
                borderRadius: widget.borderRadius,
                boxShadow: _focused
                    ? [
                        BoxShadow(
                          color: t.accent.withValues(alpha: 0.3),
                          blurRadius: 0,
                          spreadRadius: 2,
                        ),
                      ]
                    : null,
              ),
              child: Stack(
                fit: StackFit.passthrough,
                children: [
                  widget.child,
                  if (widget.hoverColor != null)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: AnimatedContainer(
                          duration: reducedMotion
                              ? Duration.zero
                              : AppMotion.quick,
                          decoration: BoxDecoration(
                            color: _hovered
                                ? widget.hoverColor
                                : Colors.transparent,
                            borderRadius: widget.borderRadius,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Lifts route content into place without replaying on every rebuild.
class PageReveal extends StatefulWidget {
  const PageReveal({
    super.key,
    required this.child,
    this.delay = Duration.zero,
  });

  final Widget child;
  final Duration delay;

  @override
  State<PageReveal> createState() => _PageRevealState();
}

class _PageRevealState extends State<PageReveal>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<Offset> _offset;
  late final Animation<double> _scale;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    final total = AppMotion.reveal + widget.delay;
    _controller = AnimationController(vsync: this, duration: total);
    final start = total.inMicroseconds == 0
        ? 0.0
        : widget.delay.inMicroseconds / total.inMicroseconds;
    final curved = CurvedAnimation(
      parent: _controller,
      curve: Interval(start, 1, curve: AppMotion.smooth),
    );
    _offset = Tween<Offset>(
      begin: const Offset(0, 0.012),
      end: Offset.zero,
    ).animate(curved);
    _scale = Tween<double>(begin: 0.997, end: 1).animate(curved);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 1;
    } else {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SlideTransition(
      position: _offset,
      child: ScaleTransition(scale: _scale, child: widget.child),
    );
  }
}

/// Switches shell branches with a directional cross-slide.
///
/// Every branch stays mounted, so scroll offsets and form state survive a tab
/// change. The branch being left slides out against the travel direction and
/// dissolves; once it clears, the new branch sweeps in from the other side and
/// settles with a soft scale. Only the new branch accepts input and semantics.
class SectionPager extends StatefulWidget {
  const SectionPager({super.key, required this.index, required this.children});

  final int index;
  final List<Widget> children;

  @override
  State<SectionPager> createState() => _SectionPagerState();
}

class _SectionPagerState extends State<SectionPager>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late int _index;
  int? _previous;
  double _direction = 1;

  int _safeIndex(int value) => widget.children.isEmpty
      ? 0
      : value.clamp(0, widget.children.length - 1).toInt();

  @override
  void initState() {
    super.initState();
    _index = _safeIndex(widget.index);
    _controller = AnimationController(
      vsync: this,
      duration: AppMotion.section,
      value: 1,
    )..addStatusListener(_handleStatus);
  }

  void _handleStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed || _previous == null) return;
    setState(() => _previous = null);
  }

  @override
  void didUpdateWidget(covariant SectionPager oldWidget) {
    super.didUpdateWidget(oldWidget);
    final next = _safeIndex(widget.index);
    if (next == _index) return;
    _previous = _index;
    _direction = next > _index ? 1 : -1;
    _index = next;
    if (MediaQuery.disableAnimationsOf(context)) {
      _previous = null;
      _controller.value = 1;
    } else {
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    final previous = _previous;
    final accent = context.tokens.accent;
    return ClipRect(
      child: Stack(
        fit: StackFit.expand,
        children: [
          for (var i = 0; i < widget.children.length; i++)
            Offstage(
              offstage: i != _index && i != previous,
              child: TickerMode(
                enabled: i == _index,
                child: ExcludeFocus(
                  excluding: i != _index,
                  child: ExcludeSemantics(
                    excluding: i != _index,
                    child: IgnorePointer(
                      ignoring: i != _index,
                      child: i == _index
                          ? _SectionPageMotion(
                              animation: _controller,
                              direction: _direction,
                              incoming: true,
                              child: widget.children[i],
                            )
                          : i == previous
                          ? _SectionPageMotion(
                              animation: _controller,
                              direction: _direction,
                              incoming: false,
                              child: widget.children[i],
                            )
                          : widget.children[i],
                    ),
                  ),
                ),
              ),
            ),
          if (previous != null && !reduced)
            Positioned.fill(
              child: IgnorePointer(
                child: AnimatedBuilder(
                  animation: _controller,
                  builder: (context, _) => CustomPaint(
                    painter: _PageSweepPainter(
                      progress: Curves.easeInOutSine.transform(
                        _controller.value,
                      ),
                      color: accent,
                      direction: _direction,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _SectionPageMotion extends StatelessWidget {
  const _SectionPageMotion({
    required this.animation,
    required this.direction,
    required this.incoming,
    required this.child,
  });

  final Animation<double> animation;
  final double direction;
  final bool incoming;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: animation,
      // A boundary lets the page keep its own layer while the transition only
      // re-composites the fade and offset, which matters on phone GPUs.
      child: RepaintBoundary(child: child),
      builder: (context, child) {
        final progress = animation.value;
        if (progress >= 1) return child!;
        final travel = incoming
            ? const Interval(
                0.3,
                1,
                curve: AppMotion.expoOut,
              ).transform(progress)
            : const Interval(
                0,
                0.48,
                curve: Curves.easeInCubic,
              ).transform(progress);
        final fade = incoming
            ? const Interval(
                0.3,
                0.72,
                curve: Curves.easeOut,
              ).transform(progress)
            : 1 -
                  const Interval(
                    0,
                    0.44,
                    curve: Curves.easeIn,
                  ).transform(progress);
        final dx = incoming
            ? 0.34 * direction * (1 - travel)
            : -0.3 * direction * travel;
        final dy = incoming ? 0.018 * (1 - travel) : 0.0;
        final scale = incoming
            ? lerpDouble(0.955, 1, travel)!
            : lerpDouble(1, 0.965, travel)!;
        return Opacity(
          opacity: fade.clamp(0.0, 1.0),
          child: FractionalTranslation(
            translation: Offset(dx, dy),
            child: Transform.scale(scale: scale, child: child),
          ),
        );
      },
    );
  }
}

class _PageSweepPainter extends CustomPainter {
  const _PageSweepPainter({
    required this.progress,
    required this.color,
    required this.direction,
  });

  final double progress;
  final Color color;
  final double direction;

  @override
  void paint(Canvas canvas, Size size) {
    final band = size.width * 0.3;
    final travel = size.width + band;
    final x = direction > 0
        ? -band + travel * progress
        : size.width - travel * progress;
    final rect = Rect.fromLTWH(x, -size.height * 0.2, band, size.height * 1.4);
    final paint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        colors: [
          Colors.transparent,
          color.withValues(alpha: 0.055),
          Colors.white.withValues(alpha: 0.055),
          Colors.transparent,
        ],
        stops: const [0, 0.36, 0.58, 1],
      ).createShader(rect);
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.rotate(-0.12 * direction);
    canvas.translate(-size.width / 2, -size.height / 2);
    canvas.drawRect(rect, paint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _PageSweepPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.color != color ||
        oldDelegate.direction != direction;
  }
}

/// Flutter translation of the GSAP timeline used by route-level navigation.
class AppPageMotion {
  const AppPageMotion._();

  static Widget buildRouteTransition(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    final enter = CurvedAnimation(
      parent: animation,
      curve: AppMotion.expoOut,
      reverseCurve: AppMotion.power2Out,
    );
    final fade = CurvedAnimation(
      parent: animation,
      curve: const Interval(0, 0.72, curve: AppMotion.power2Out),
      reverseCurve: AppMotion.power2Out,
    );
    final settle = CurvedAnimation(
      parent: secondaryAnimation,
      curve: const Interval(0, 0.72, curve: AppMotion.power3Out),
    );
    final viewportHeight = MediaQuery.sizeOf(context).height;
    return AnimatedBuilder(
      animation: Listenable.merge([animation, secondaryAnimation]),
      child: child,
      builder: (context, child) {
        final incoming = enter.value;
        final outgoing = settle.value;
        final scale =
            lerpDouble(0.986, 1, incoming)! * lerpDouble(1, 0.988, outgoing)!;
        final lift = viewportHeight * 0.018 * (1 - incoming) - 6 * outgoing;
        final tilt = Matrix4.identity()
          ..setEntry(3, 2, 0.001)
          ..rotateX(0.012 * (1 - incoming) - 0.008 * outgoing);
        return Opacity(
          opacity: fade.value * (1 - outgoing * 0.16),
          child: Transform(
            alignment: Alignment.center,
            transform: tilt,
            child: Transform.translate(
              offset: Offset(0, lift),
              child: Transform.scale(scale: scale, child: child),
            ),
          ),
        );
      },
    );
  }
}

/// Scrubs content in as it crosses the lower edge of the viewport.
///
/// This is the Flutter counterpart of a GSAP `ScrollTrigger` with `scrub: true`
/// and a `power2.out` transform. Progress follows the user's finger in both
/// directions, so the motion remains visible during fast scrolling.
class ScrollReveal extends StatefulWidget {
  const ScrollReveal({
    super.key,
    required this.child,
    this.order = 0,
    this.offset = 44,
    this.scaleFrom = 0.965,
    this.viewportAnchor = 0.96,
    this.viewportSettle = 0.52,
  });

  final Widget child;
  final int order;
  final double offset;
  final double scaleFrom;
  final double viewportAnchor;
  final double viewportSettle;

  @override
  State<ScrollReveal> createState() => _ScrollRevealState();
}

/// Shares one scroll listener and one post-frame pass across every reveal in
/// the same viewport. A long page can contain dozens of reveal widgets without
/// installing dozens of independent scroll listeners.
class _ScrollRevealBus {
  _ScrollRevealBus._(this.position) {
    position.addListener(_schedule);
  }

  static final Map<ScrollPosition, _ScrollRevealBus> _buses = {};

  final ScrollPosition position;
  final Set<VoidCallback> _listeners = {};
  bool _scheduled = false;

  static _ScrollRevealBus subscribe(
    ScrollPosition position,
    VoidCallback listener,
  ) {
    final bus = _buses.putIfAbsent(
      position,
      () => _ScrollRevealBus._(position),
    );
    bus._listeners.add(listener);
    bus._schedule();
    return bus;
  }

  void unsubscribe(VoidCallback listener) {
    _listeners.remove(listener);
    if (_listeners.isNotEmpty) return;
    position.removeListener(_schedule);
    _buses.remove(position);
  }

  void _schedule() {
    if (_scheduled) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      for (final listener in List<VoidCallback>.of(_listeners)) {
        listener();
      }
    });
  }
}

class _ScrollRevealState extends State<ScrollReveal> {
  final ValueNotifier<double> _progress = ValueNotifier(0);
  ScrollPosition? _position;
  _ScrollRevealBus? _bus;
  bool _scheduled = false;
  int _attempts = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _progress.value = 1;
      _detachPosition();
      return;
    }

    final next = Scrollable.maybeOf(context)?.position;
    if (next == _position) {
      _scheduleCheck();
      return;
    }
    _detachPosition();
    _position = next;
    if (next == null) {
      _progress.value = 1;
      return;
    }
    _bus = _ScrollRevealBus.subscribe(next, _check);
    _attempts = 0;
    _scheduleCheck();
  }

  void _detachPosition() {
    _bus?.unsubscribe(_check);
    _bus = null;
    _position = null;
  }

  void _scheduleCheck() {
    if (_scheduled) return;
    final bus = _bus;
    if (bus == null) {
      _scheduled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _scheduled = false;
        _check();
      });
      return;
    }
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      bus._schedule();
    });
  }

  void _check() {
    if (!mounted) return;
    final position = _position;
    final renderObject = context.findRenderObject();
    if (position == null) {
      _progress.value = 1;
      return;
    }
    if (renderObject is! RenderBox ||
        !renderObject.attached ||
        !renderObject.hasSize) {
      if (_attempts++ < 2) {
        _bus?._schedule();
      }
      return;
    }
    _attempts = 0;
    final viewport = RenderAbstractViewport.maybeOf(renderObject);
    final targetOffset = viewport?.getOffsetToReveal(renderObject, 0).offset;
    if (targetOffset == null) {
      _progress.value = 1;
      return;
    }
    final top = targetOffset - position.pixels;
    final extent = position.viewportDimension;
    final stagger = math.min(widget.order, 5) * extent * 0.012;
    final start = extent * widget.viewportAnchor - stagger;
    final end = extent * widget.viewportSettle - stagger * 0.45;
    final next = ((start - top) / (start - end)).clamp(0.0, 1.0);
    if ((_progress.value - next).abs() > 0.002) {
      _progress.value = next;
    }
  }

  @override
  void dispose() {
    _detachPosition();
    _progress.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<double>(
      valueListenable: _progress,
      child: widget.child,
      builder: (context, progress, child) {
        final value = AppMotion.power2Out.transform(progress);
        if (value >= 0.999) return child!;
        return Opacity(
          opacity: 0.06 + value * 0.94,
          child: Transform.translate(
            offset: Offset(0, widget.offset * (1 - value)),
            child: Transform.scale(
              scale: lerpDouble(widget.scaleFrom, 1, value)!,
              // The reveal only changes its own transform and opacity, so the
              // child can keep a cached layer while the finger moves it.
              child: RepaintBoundary(child: child),
            ),
          ),
        );
      },
    );
  }
}

/// Adds ScrollSmoother-style follow-through to desktop wheel scrolling.
///
/// Wheel events are claimed before the scrollable sees them and replayed into
/// the native [ScrollPosition] with an exponential ease. The list itself keeps
/// scrolling natively, so there is no translated copy of the viewport, no
/// extra layer, and no mismatch between what is painted and what is hit
/// tested.
///
/// Touch platforms bypass this widget entirely and keep their native
/// momentum. This mirrors ScrollSmoother's `smoothTouch: 0` default: bending
/// the content behind a finger causes the stutter this widget is meant to
/// remove.
class LifeScrollSmoother extends StatefulWidget {
  const LifeScrollSmoother({
    super.key,
    required this.child,
    this.follow = const Duration(milliseconds: 140),
    this.maxLag = 260,
  });

  final Widget child;
  final Duration follow;
  final double maxLag;

  @override
  State<LifeScrollSmoother> createState() => _LifeScrollSmootherState();
}

class _LifeScrollSmootherState extends State<LifeScrollSmoother>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  ScrollPosition? _position;
  double _target = 0;
  bool _smoothing = false;
  Duration _lastElapsed = Duration.zero;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context) ||
        !_smoothWheelInput(context)) {
      _stop();
    }
  }

  bool _smoothWheelInput(BuildContext context) {
    return switch (Theme.of(context).platform) {
      TargetPlatform.windows ||
      TargetPlatform.macOS ||
      TargetPlatform.linux => true,
      TargetPlatform.iOS ||
      TargetPlatform.android ||
      TargetPlatform.fuchsia => false,
    };
  }

  ScrollPosition? _resolvePosition() {
    final current = _position;
    if (current != null && current.hasPixels && current.hasContentDimensions) {
      return current;
    }

    ScrollableState? scrollable;
    void visit(Element element) {
      if (scrollable != null) return;
      if (element is StatefulElement && element.state is ScrollableState) {
        scrollable = element.state as ScrollableState;
        return;
      }
      element.visitChildren(visit);
    }

    (context as Element).visitChildren(visit);
    final found = scrollable?.position;
    if (found == null || !found.hasContentDimensions) return null;
    _position = found;
    return found;
  }

  void _onPointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    final delta = event.scrollDelta.dy;
    if (delta == 0) return;
    if (MediaQuery.disableAnimationsOf(context)) return;
    if (!_smoothWheelInput(context)) return;

    final position = _resolvePosition();
    if (position == null) return;

    final base = _smoothing ? _target : position.pixels;
    final next = (base + delta).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    // Nothing can move: let the scrollable deal with edges and overscroll.
    if (next == position.pixels && !_smoothing) return;
    if (next == base && _smoothing) return;

    // Claim the signal here; this listener sits above the scrollable so it is
    // the first resolver registration and the native wheel jump never runs.
    GestureBinding.instance.pointerSignalResolver.register(event, (_) {
      _push(position, next);
    });
  }

  void _push(ScrollPosition position, double next) {
    _position = position;
    if (!_smoothing) {
      _target = position.pixels;
      _smoothing = true;
    }
    _target = next.clamp(position.minScrollExtent, position.maxScrollExtent);
    if (!_ticker.isActive) {
      _lastElapsed = Duration.zero;
      _ticker.start();
    }
  }

  void _stop() {
    _smoothing = false;
    if (_ticker.isActive) _ticker.stop();
  }

  void _tick(Duration elapsed) {
    final position = _position;
    if (position == null || !position.hasPixels) {
      _stop();
      return;
    }
    final seconds =
        (elapsed - _lastElapsed).inMicroseconds /
        Duration.microsecondsPerSecond;
    _lastElapsed = elapsed;
    if (seconds <= 0) return;

    final dt = math.min(seconds, 0.05);
    final remaining = _target - position.pixels;
    if (remaining.abs() <= 0.4) {
      if (remaining.abs() > 0.001) position.jumpTo(_target);
      _stop();
      return;
    }
    final base = math.max(
      widget.follow.inMicroseconds / Duration.microsecondsPerSecond,
      0.01,
    );
    // Keep every wheel notch, but shorten the tail when the target has run
    // far ahead so a fast burst still lands within a few frames.
    final timeConstant = remaining.abs() > widget.maxLag ? base * 0.35 : base;
    final blend = 1 - math.exp(-dt / timeConstant);
    // Keeps fast wheel bursts responsive without overshooting the target.
    final maxStep = 7000 * dt;
    final step = (remaining * blend).clamp(-maxStep, maxStep);
    position.jumpTo(position.pixels + step);
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context) ||
        !_smoothWheelInput(context)) {
      return widget.child;
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        // Translucent so drags and taps still reach the list below, while
        // wheel signals are claimed before the scrollable can use them.
        Positioned.fill(
          child: Listener(
            key: const ValueKey('life-scroll-smoother-overlay'),
            behavior: HitTestBehavior.translucent,
            onPointerDown: (_) => _stop(),
            onPointerSignal: _onPointerSignal,
          ),
        ),
      ],
    );
  }
}

/// A small, brand-specific loader based on a staggered orbiting trail.
class LifeLoader extends StatefulWidget {
  const LifeLoader({
    super.key,
    this.size = 22,
    this.color,
    this.strokeWidth = 2.2,
  });

  final double size;
  final Color? color;
  final double strokeWidth;

  @override
  State<LifeLoader> createState() => _LifeLoaderState();
}

class _LifeLoaderState extends State<LifeLoader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: AppMotion.loaderLoop,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      if (_controller.isAnimating) _controller.stop();
      _controller.value = 0.22;
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.color ?? context.tokens.textMuted;
    return RepaintBoundary(
      child: SizedBox.square(
        dimension: widget.size,
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) => CustomPaint(
            painter: _LifeLoaderPainter(
              progress: _controller.value,
              color: color,
              strokeWidth: widget.strokeWidth,
            ),
          ),
        ),
      ),
    );
  }
}

class _LifeLoaderPainter extends CustomPainter {
  const _LifeLoaderPainter({
    required this.progress,
    required this.color,
    required this.strokeWidth,
  });

  final double progress;
  final Color color;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = math.min(size.width, size.height) * 0.38;
    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth * 0.52
      ..color = color.withValues(alpha: 0.13);
    canvas.drawCircle(center, radius, track);

    final head = -math.pi / 2 + progress * math.pi * 2;
    for (var i = 0; i < 7; i++) {
      final weight = 1 - i / 7;
      final angle = head - i * 0.14;
      final dot = Paint()
        ..color = color.withValues(alpha: 0.06 + weight * weight * 0.68);
      canvas.drawCircle(
        center +
            Offset(math.cos(angle), math.sin(angle)) *
                (radius + strokeWidth * 0.1),
        strokeWidth * (0.24 + weight * 0.36),
        dot,
      );
    }

    final pulse = 0.9 + math.sin(progress * math.pi * 4) * 0.1;
    final core = Paint()..color = color.withValues(alpha: 0.92);
    canvas.drawCircle(center, radius * 0.28 * pulse, core);
  }

  @override
  bool shouldRepaint(covariant _LifeLoaderPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.color != color ||
        oldDelegate.strokeWidth != strokeWidth;
  }
}

/// A soft travelling highlight for indeterminate work, with determinate mode
/// for downloads and other measurable buffering.
class LifeBufferBar extends StatefulWidget {
  const LifeBufferBar({
    super.key,
    this.value,
    this.height = 4,
    this.color,
    this.trackColor,
    this.borderRadius = const BorderRadius.all(Radius.circular(AppRadius.pill)),
    this.semanticLabel = '加载进度',
  });

  final double? value;
  final double height;
  final Color? color;
  final Color? trackColor;
  final BorderRadius borderRadius;
  final String semanticLabel;

  @override
  State<LifeBufferBar> createState() => _LifeBufferBarState();
}

class _LifeBufferBarState extends State<LifeBufferBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: AppMotion.bufferLoop,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncMotion();
  }

  @override
  void didUpdateWidget(covariant LifeBufferBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value == widget.value) return;
    _syncMotion();
  }

  void _syncMotion() {
    final shouldAnimate =
        widget.value == null && !MediaQuery.disableAnimationsOf(context);
    if (shouldAnimate) {
      if (!_controller.isAnimating) _controller.repeat();
    } else if (_controller.isAnimating) {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final color = widget.color ?? t.accent;
    final trackColor = widget.trackColor ?? t.surfaceAlt;
    final reduced = MediaQuery.disableAnimationsOf(context);
    final target = widget.value?.clamp(0.0, 1.0);
    return Semantics(
      label: widget.semanticLabel,
      value: target == null ? null : '${(target * 100).round()}%',
      child: SizedBox(
        height: widget.height,
        child: ClipRRect(
          borderRadius: widget.borderRadius,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final travel = Curves.easeInOutSine.transform(_controller.value);
              final bandWidth = math.max(22.0, constraints.maxWidth * 0.34);
              return Stack(
                fit: StackFit.expand,
                children: [
                  ColoredBox(color: trackColor),
                  if (target != null)
                    TweenAnimationBuilder<double>(
                      tween: Tween<double>(begin: 0, end: target),
                      duration: reduced ? Duration.zero : AppMotion.standard,
                      curve: AppMotion.expoOut,
                      builder: (context, value, _) => Align(
                        alignment: Alignment.centerLeft,
                        child: FractionallySizedBox(
                          widthFactor: value,
                          heightFactor: 1,
                          child: ColoredBox(color: color),
                        ),
                      ),
                    )
                  else
                    Positioned(
                      left: reduced
                          ? constraints.maxWidth * 0.22
                          : (constraints.maxWidth - bandWidth) * travel,
                      top: 0,
                      bottom: 0,
                      width: bandWidth,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              color.withValues(alpha: 0),
                              color.withValues(alpha: 0.92),
                              color.withValues(alpha: 0),
                            ],
                            stops: const [0, 0.5, 1],
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Pull-to-refresh with the app's travelling buffer signal at the content edge.
class LifeRefreshIndicator extends StatefulWidget {
  const LifeRefreshIndicator({
    super.key,
    required this.onRefresh,
    required this.child,
    this.top = 4,
    this.width = 132,
    this.semanticLabel = '正在刷新',
    this.refreshing = false,
    this.showRefreshingLabel = false,
  });

  final RefreshCallback onRefresh;
  final Widget child;
  final double top;
  final double width;
  final String semanticLabel;
  final bool refreshing;
  final bool showRefreshingLabel;

  @override
  State<LifeRefreshIndicator> createState() => _LifeRefreshIndicatorState();
}

class _LifeRefreshIndicatorState extends State<LifeRefreshIndicator> {
  bool _pulling = false;
  bool _refreshing = false;

  bool get _active => _pulling || _refreshing || widget.refreshing;

  Future<void> _refresh() async {
    if (mounted) setState(() => _refreshing = true);
    try {
      await widget.onRefresh();
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  bool _onScrollNotification(ScrollNotification notification) {
    if (notification.depth != 0) return false;
    if (notification is OverscrollNotification &&
        notification.overscroll < -0.1) {
      if (!_pulling) setState(() => _pulling = true);
    } else if (notification is ScrollEndNotification && _pulling) {
      setState(() => _pulling = false);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final reduced = MediaQuery.disableAnimationsOf(context);
    // Keep the buffer signal clear of the status bar on phones.
    final top = widget.top + MediaQuery.paddingOf(context).top;
    return Stack(
      children: [
        NotificationListener<ScrollNotification>(
          onNotification: _onScrollNotification,
          child: RefreshIndicator(
            onRefresh: _refresh,
            color: Colors.transparent,
            backgroundColor: Colors.transparent,
            strokeWidth: 0.1,
            child: widget.child,
          ),
        ),
        Positioned(
          top: top,
          left: 0,
          right: 0,
          child: IgnorePointer(
            child: AnimatedSwitcher(
              duration: reduced ? Duration.zero : AppMotion.quick,
              switchInCurve: AppMotion.expoOut,
              switchOutCurve: AppMotion.power2Out,
              layoutBuilder: (currentChild, previousChildren) => Stack(
                alignment: Alignment.topCenter,
                children: [...previousChildren, ?currentChild],
              ),
              transitionBuilder: (child, animation) {
                final curved = CurvedAnimation(
                  parent: animation,
                  curve: AppMotion.power2Out,
                );
                return FadeTransition(
                  opacity: curved,
                  child: ScaleTransition(
                    scale: Tween<double>(begin: 0.94, end: 1).animate(curved),
                    child: child,
                  ),
                );
              },
              child: _active
                  ? Center(
                      key: const ValueKey('buffering'),
                      child: widget.showRefreshingLabel
                          ? _RefreshStatusPill(label: widget.semanticLabel)
                          : SizedBox(
                              width: widget.width,
                              child: LifeBufferBar(
                                height: 3,
                                color: t.accent,
                                trackColor: t.surfaceAlt.withValues(
                                  alpha: 0.72,
                                ),
                                semanticLabel: widget.semanticLabel,
                              ),
                            ),
                    )
                  : const SizedBox.shrink(key: ValueKey('idle')),
            ),
          ),
        ),
      ],
    );
  }
}

class _RefreshStatusPill extends StatelessWidget {
  const _RefreshStatusPill({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Semantics(
      liveRegion: true,
      label: label,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: t.surface.withValues(alpha: 0.94),
          borderRadius: BorderRadius.circular(AppRadius.pill),
          border: Border.all(color: t.border.withValues(alpha: 0.72)),
          boxShadow: [
            BoxShadow(
              color: t.text.withValues(alpha: 0.07),
              blurRadius: 14,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              LifeLoader(size: 13, strokeWidth: 1.8, color: t.accent),
              const SizedBox(width: 7),
              Text(
                label,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: t.textMuted,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
