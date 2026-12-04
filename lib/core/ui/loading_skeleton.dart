import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// Shares one animation clock across a group of skeleton blocks.
class SkeletonPulse extends StatefulWidget {
  const SkeletonPulse({super.key, required this.child});

  final Widget child;

  @override
  State<SkeletonPulse> createState() => _SkeletonPulseState();
}

class _SkeletonPulseState extends State<SkeletonPulse>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: AppMotion.loadingPulse,
      value: 0.46,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduced = MediaQuery.disableAnimationsOf(context);
    if (reduced) {
      if (_controller.isAnimating) _controller.stop();
      _controller.value = 0.46;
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
    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (context, child) => _SkeletonProgress(
        progress: Curves.easeInOutSine.transform(_controller.value),
        child: child!,
      ),
    );
  }
}

class _SkeletonProgress extends InheritedWidget {
  const _SkeletonProgress({required this.progress, required super.child});

  final double progress;

  static double of(BuildContext context) {
    return context
            .dependOnInheritedWidgetOfExactType<_SkeletonProgress>()
            ?.progress ??
        0.46;
  }

  @override
  bool updateShouldNotify(_SkeletonProgress oldWidget) {
    return oldWidget.progress != progress;
  }
}

/// A stable placeholder block that borrows the same highlight clock as its
/// surrounding [SkeletonPulse].
class SkeletonBox extends StatelessWidget {
  const SkeletonBox({
    super.key,
    this.height,
    this.width,
    this.radius = 8,
    this.borderRadius,
  });

  final double? height;
  final double? width;
  final double radius;
  final BorderRadius? borderRadius;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final progress = _SkeletonProgress.of(context);
    final begin = -1.35 + progress * 2.7;
    return SizedBox(
      width: width,
      height: height,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius:
              borderRadius ?? BorderRadius.all(Radius.circular(radius)),
          gradient: LinearGradient(
            begin: Alignment(begin, 0),
            end: Alignment(begin + 1.15, 0),
            colors: [
              t.border.withValues(alpha: 0.22),
              t.surface.withValues(alpha: 0.72),
              t.border.withValues(alpha: 0.22),
            ],
            stops: const [0, 0.5, 1],
          ),
        ),
      ),
    );
  }
}
