import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:material_ui/material_ui.dart';

/// FragmentProgram 驱动的液态有机背景。
///
/// 着色器只负责一层低频域扭曲噪声，没有高斯模糊、没有粒子、没有逐帧重建
/// Widget 树：相位、触控和滚动都通过 [Listenable] 直接驱动 [CustomPainter]
/// 重绘，页面本身不会 rebuild。
class LifeOSLiquidBackground extends StatefulWidget {
  const LifeOSLiquidBackground({
    super.key,
    required this.brightness,
    this.motionIntensity = 1.0,
    this.paused = false,
    this.scrollOffset,
    this.touchRadius = 120.0,
    this.child,
  });

  /// 浅色 / 深色模式。
  final Brightness brightness;

  /// 动态强度：0 表示完全静止（省电 / 减弱动态效果），1 为标准呼吸流动。
  final double motionIntensity;

  /// 临时暂停重绘（例如路由转场期间）。
  ///
  /// 与 [motionIntensity] 不同，暂停不会改变绘制器参数、也不会重建图层，
  /// 只是停掉 15fps 的计时器；恢复时从原来的相位继续，避免转场结束的
  /// 瞬间再触发一次全屏重绘，形成“回来了抽一下”的观感。
  final bool paused;

  /// 页面滚动偏移，驱动 0.25x 视差。
  final ValueListenable<double>? scrollOffset;

  /// 触控形变半径，默认 120 逻辑像素。
  final double touchRadius;

  final Widget? child;

  @override
  State<LifeOSLiquidBackground> createState() => _LifeOSLiquidBackgroundState();
}

class _LifeOSLiquidBackgroundState extends State<LifeOSLiquidBackground>
    with TickerProviderStateMixin {
  static const _cycleDuration = Duration(seconds: 30);
  static const _pressInDuration = Duration(milliseconds: 220);
  static const _releaseDuration = Duration(milliseconds: 1200);

  /// 背景是低频呼吸感，15fps 足够；60fps 全屏着色器会白白发热。
  static const _frameInterval = Duration(milliseconds: 66);

  /// 着色器降采样倍率：1/3 分辨率渲染再放大，像素量只剩 1/9。
  static const _shaderDownsample = 3.0;

  /// 触控形变不需要跟满屏幕刷新率：40ms 一次在视觉上仍然连续，
  /// 但全屏着色器的重绘次数从 120 次/秒降到 25 次/秒。
  static const _touchInterval = Duration(milliseconds: 40);

  late final AnimationController _touchController;
  late final AppLifecycleListener _lifecycle;

  /// 相位用挂钟推进，不再跑一个满帧率的 Ticker。
  /// 以前 `AnimationController.repeat()` 会让引擎每个 vsync 都出帧，
  /// 而着色器只要 15fps，等于把帧预算白白吃掉，其它动画就容易卡顿。
  final Stopwatch _phaseClock = Stopwatch();
  DateTime _lastTouchPush = DateTime.fromMillisecondsSinceEpoch(0);

  final ValueNotifier<Offset> _touchPos = ValueNotifier<Offset>(Offset.zero);
  final ValueNotifier<double> _darkFactor = ValueNotifier<double>(0.0);
  final ValueNotifier<double> _internalScroll = ValueNotifier<double>(0.0);
  final ValueNotifier<int> _frameTick = ValueNotifier<int>(0);

  Timer? _frameTimer;
  bool _active = true;

  ui.FragmentProgram? _program;
  Listenable? _repaintListenable;

  @override
  void initState() {
    super.initState();

    _darkFactor.value = widget.brightness == Brightness.dark ? 1.0 : 0.0;

    _syncLoopState();

    _touchController = AnimationController(vsync: this, value: 0.0);

    _rebuildRepaintListenable();
    _loadShader();

    _lifecycle = AppLifecycleListener(
      onStateChange: (state) {
        _active = state == AppLifecycleState.resumed;
        _syncLoopState();
      },
    );
  }

  void _rebuildRepaintListenable() {
    _repaintListenable = Listenable.merge([
      _frameTick,
      _touchController,
      _touchPos,
      _darkFactor,
      widget.scrollOffset ?? _internalScroll,
    ]);
  }

  /// 外部没给滚动源时，由内部的 [NotificationListener] 统一接管。
  ValueListenable<double> get _scrollSource =>
      widget.scrollOffset ?? _internalScroll;

  /// 0..1 的循环相位，按挂钟流逝推进。
  double get _phase {
    final cycle = _cycleDuration.inMicroseconds;
    if (cycle <= 0) return 0;
    return (_phaseClock.elapsedMicroseconds % cycle) / cycle;
  }

  bool _handleScrollNotification(ScrollNotification notification) {
    if (widget.scrollOffset != null) return false;
    if (notification is ScrollUpdateNotification ||
        notification is ScrollMetricsNotification) {
      // 视差只是视觉层，钳一下避免超长列表把噪声场推得太远。
      _internalScroll.value = notification.metrics.pixels.clamp(
        -6000.0,
        6000.0,
      );
    }
    return false;
  }

  Future<void> _loadShader() async {
    try {
      final program = await ui.FragmentProgram.fromAsset(
        'shaders/lifeos_liquid_bg.frag',
      );
      if (!mounted) return;
      setState(() => _program = program);
    } catch (error) {
      // 测试环境或着色器编译失败时退化为纯色底，界面仍然可用。
      debugPrint('LifeOSLiquidBackground shader load failed: $error');
    }
  }

  void _syncLoopState() {
    final intensity = widget.motionIntensity.clamp(0.0, 1.0);
    final shouldRun = intensity > 0.001 && _active && !widget.paused;
    if (!shouldRun) {
      _phaseClock.stop();
      _frameTimer?.cancel();
      _frameTimer = null;
    } else {
      _phaseClock.start();
      _frameTimer ??= Timer.periodic(_frameInterval, (_) {
        _frameTick.value = _frameTick.value == 1 << 30
            ? 0
            : _frameTick.value + 1;
      });
    }
  }

  @override
  void didUpdateWidget(covariant LifeOSLiquidBackground oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.brightness != widget.brightness) {
      _darkFactor.value = widget.brightness == Brightness.dark ? 1.0 : 0.0;
    }
    if (oldWidget.motionIntensity != widget.motionIntensity) {
      _syncLoopState();
    }
    if (oldWidget.paused != widget.paused) {
      _syncLoopState();
    }
    if (oldWidget.scrollOffset != widget.scrollOffset) {
      _rebuildRepaintListenable();
    }
  }

  void _handlePointerDown(PointerDownEvent event) {
    _touchPos.value = event.localPosition;
    _touchController.animateTo(
      1.0,
      duration: _pressInDuration,
      curve: Curves.easeOutCubic,
    );
  }

  void _handlePointerMove(PointerMoveEvent event) {
    final now = DateTime.now();
    if (now.difference(_lastTouchPush) < _touchInterval) return;
    _lastTouchPush = now;
    _touchPos.value = event.localPosition;
  }

  void _handlePointerRelease() {
    _touchController.animateTo(
      0.0,
      duration: _releaseDuration,
      curve: Curves.easeOutCubic,
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _frameTimer?.cancel();
    _touchController.dispose();
    _touchPos.dispose();
    _darkFactor.dispose();
    _internalScroll.dispose();
    _frameTick.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final program = _program;

    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: _handlePointerDown,
      onPointerMove: _handlePointerMove,
      onPointerUp: (_) => _handlePointerRelease(),
      onPointerCancel: (_) => _handlePointerRelease(),
      child: NotificationListener<ScrollNotification>(
        onNotification: _handleScrollNotification,
        child: Stack(
          fit: StackFit.expand,
          children: [
            RepaintBoundary(
              child: program == null
                  ? DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: widget.brightness == Brightness.dark
                              ? const [Color(0xFF08080A), Color(0xFF16141C)]
                              : const [Color(0xFFE2E9F4), Color(0xFFF7F0F3)],
                        ),
                      ),
                    )
                  : LayoutBuilder(
                      builder: (context, constraints) {
                        const scale = _shaderDownsample;
                        final width = (constraints.maxWidth / scale)
                            .ceilToDouble();
                        final height = (constraints.maxHeight / scale)
                            .ceilToDouble();
                        return ClipRect(
                          child: Transform.scale(
                            scale: scale,
                            alignment: Alignment.topLeft,
                            filterQuality: FilterQuality.low,
                            child: SizedBox(
                              width: width,
                              height: height,
                              child: CustomPaint(
                                isComplex: true,
                                willChange: widget.motionIntensity > 0.0,
                                painter: _LiquidGlassPainter(
                                  program: program,
                                  phaseValue: () => _phase,
                                  touchStrength: _touchController,
                                  touchPos: _touchPos,
                                  darkFactor: _darkFactor,
                                  scrollOffset: _scrollSource,
                                  motionIntensity: widget.motionIntensity.clamp(
                                    0.0,
                                    1.0,
                                  ),
                                  touchRadius: widget.touchRadius,
                                  downsample: scale,
                                  repaint: _repaintListenable!,
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
            ),
            if (widget.child != null) widget.child!,
          ],
        ),
      ),
    );
  }
}

class _LiquidGlassPainter extends CustomPainter {
  _LiquidGlassPainter({
    required this.program,
    required this.phaseValue,
    required this.touchStrength,
    required this.touchPos,
    required this.darkFactor,
    required this.scrollOffset,
    required this.motionIntensity,
    required this.touchRadius,
    required this.downsample,
    required Listenable repaint,
  }) : super(repaint: repaint);

  final ui.FragmentProgram program;
  final double Function() phaseValue;
  final Animation<double> touchStrength;
  final ValueListenable<Offset> touchPos;
  final ValueListenable<double> darkFactor;
  final ValueListenable<double> scrollOffset;
  final double motionIntensity;
  final double touchRadius;
  final double downsample;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;

    final scale = downsample <= 0 ? 1.0 : downsample;
    final shader = program.fragmentShader();
    shader
      ..setFloat(0, size.width)
      ..setFloat(1, size.height)
      ..setFloat(2, phaseValue())
      ..setFloat(3, motionIntensity)
      ..setFloat(4, darkFactor.value)
      ..setFloat(5, touchPos.value.dx / scale)
      ..setFloat(6, touchPos.value.dy / scale)
      ..setFloat(7, touchStrength.value)
      ..setFloat(8, scrollOffset.value / scale)
      ..setFloat(9, touchRadius / scale);

    canvas.drawRect(Offset.zero & size, Paint()..shader = shader);
  }

  @override
  bool shouldRepaint(covariant _LiquidGlassPainter oldDelegate) {
    return oldDelegate.motionIntensity != motionIntensity ||
        oldDelegate.touchRadius != touchRadius ||
        oldDelegate.downsample != downsample ||
        oldDelegate.program != program;
  }
}
