import 'package:flutter/physics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/app_frame.dart';
import '../../../../core/api/api_failure.dart';
import '../../../../core/ui/adaptive_date_picker.dart';
import '../../../../core/ui/format.dart';
import '../../../../core/ui/life_icons.dart';
import '../../../../core/ui/liquid_glass.dart';
import '../../../../core/ui/motion.dart';
import '../../../auth/application/session.dart';
import '../../application/data_freshness.dart';
import '../../application/overview_controller.dart';
import '../../data/dashboard_repository.dart';
import '../../domain/energy_math.dart';
import '../../domain/overview.dart';
import '../greeting.dart';
import '../overview_advice.dart';
import '../overview_widgets.dart';

/// iOS 专属概览页：白卡片 + 发丝分割线，不使用 Android 端的玻璃质感。
class IosOverviewScreen extends ConsumerWidget {
  const IosOverviewScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider).value;
    final overviewAsync = ref.watch(effectiveOverviewProvider);
    final offline = session?.offline ?? false;
    final offlineNotice = offline
        ? offlineNoticeText(
            failure: session?.notice,
            syncedAt: ref.watch(lastSyncedAtProvider),
          )
        : null;

    return overviewAsync.when(
      loading: () => const _IosLoadingSkeleton(),
      error: (error, _) => _IosCentered(
        child: _IosErrorCard(
          message: error is ApiFailure ? error.message : '加载失败，请稍后再试',
          onRetry: () => ref.read(overviewProvider.notifier).refresh(),
        ),
      ),
      data: (overview) => _IosOverviewBody(
        overview: overview,
        offlineNotice: offlineNotice,
        onPickDay: (day) => ref.read(selectedDayProvider.notifier).select(day),
        onOpenMetric: (metric) =>
            openMetricOrHint(context, metric, overview.date),
      ),
    );
  }
}

class _IosOverviewBody extends ConsumerWidget {
  const _IosOverviewBody({
    required this.overview,
    required this.offlineNotice,
    required this.onPickDay,
    required this.onOpenMetric,
  });

  final Overview overview;
  final String? offlineNotice;
  final ValueChanged<DateTime> onPickDay;
  final ValueChanged<Metric> onOpenMetric;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final insight = ref
        .watch(
          overviewInsightProvider(
            OverviewInsightRequest(
              day: overview.date,
              fingerprint: overview.insightFingerprint,
            ),
          ),
        )
        .value;
    final goals = ref.watch(userGoalsProvider).value;
    final breakdown = computeEnergyBreakdown(
      overview,
      sex: goals?.sex ?? '',
      age: goals?.age ?? 0,
      heightCm: goals?.heightCm ?? 0,
      weightKg: goals?.weightKg ?? 0,
    );

    // 顶部：安全区（状态栏 + 灵动岛）之后再让出悬浮导航栏的高度。
    return _IosBackdrop(
      child: SafeArea(
        bottom: false,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(
            _IosSpacing.page,
            AppFrame.iosTopBarHeight(context) + _IosSpacing.lg,
            _IosSpacing.page,
            MediaQuery.viewPaddingOf(context).bottom +
                AppFrame.iosBottomBarHeight(context) +
                _IosSpacing.xl,
          ),
          children: [
            if (offlineNotice != null) ...[
              _IosInlineNotice(icon: LifeIcons.offline, text: offlineNotice!),
              const SizedBox(height: _IosSpacing.md),
            ],
            ScrollReveal(
              order: 0,
              offset: 18,
              scaleFrom: 0.99,
              child: _IosDateRow(
                day: overview.date,
                isToday: overview.isToday,
                greeting: smartGreeting(ref.watch(greetingNowProvider)()),
                onTap: () => _pickDay(context),
              ),
            ),
            const SizedBox(height: _IosSpacing.md),
            ScrollReveal(
              order: 1,
              offset: 30,
              scaleFrom: 0.972,
              child: _IosEnergyCard(
                overview: overview,
                breakdown: breakdown,
                onOpen: () => _showEnergySheet(context, breakdown),
              ),
            ),
            const SizedBox(height: _IosSpacing.xl),
            ScrollReveal(
              order: 2,
              offset: 26,
              scaleFrom: 0.976,
              child: _IosVitalsRow(
                overview: overview,
                onOpen: (metric) => onOpenMetric(metric),
              ),
            ),
            const SizedBox(height: _IosSpacing.xl),
            ScrollReveal(
              order: 3,
              offset: 24,
              scaleFrom: 0.978,
              child: _IosSleepCard(overview: overview),
            ),
            const SizedBox(height: _IosSpacing.xl),
            ScrollReveal(
              order: 4,
              offset: 22,
              scaleFrom: 0.98,
              child: _IosAdviceCard(
                text: mergedAdvice(insight, overview, 'energy'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showEnergySheet(
    BuildContext context,
    EnergyBreakdown breakdown,
  ) {
    return showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.32),
      builder: (_) => _IosEnergySheet(overview: overview, breakdown: breakdown),
    );
  }

  Future<void> _pickDay(BuildContext context) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final picked = await showAdaptiveDatePicker(
      context: context,
      initialDate: overview.date.isAfter(today) ? today : overview.date,
      firstDate: DateTime(today.year - 5),
      lastDate: today,
    );
    if (picked == null) return;
    final day = DateTime(picked.year, picked.month, picked.day);
    if (day.isAtSameMomentAs(overview.date)) return;
    onPickDay(day);
  }
}

class _IosPalette {
  const _IosPalette({
    required this.background,
    required this.card,
    required this.separator,
    required this.primary,
    required this.secondary,
    required this.tertiary,
    required this.tint,
  });

  final Color background;
  final Color card;
  final Color separator;
  final Color primary;
  final Color secondary;
  final Color tertiary;
  final Color tint;

  factory _IosPalette.of(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return dark
        ? const _IosPalette(
            background: Color(0xFF000000),
            card: Color(0xFF1C1C1E),
            separator: Color(0x33FFFFFF),
            primary: Color(0xFFFFFFFF),
            secondary: Color(0x99EBEBF5),
            tertiary: Color(0x4DEBEBF5),
            tint: Color(0xFF0A84FF),
          )
        : const _IosPalette(
            background: Color(0xFFF2F2F7),
            card: Color(0xFFFFFFFF),
            separator: Color(0x1F3C3C43),
            primary: Color(0xFF000000),
            secondary: Color(0x993C3C43),
            tertiary: Color(0x4D3C3C43),
            tint: Color(0xFF007AFF),
          );
  }
}

abstract final class _IosSpacing {
  static const double page = 16;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
}

TextStyle _iosText(
  BuildContext context,
  double size, {
  FontWeight weight = FontWeight.w400,
  Color? color,
  bool tabular = false,
  double? height,
}) {
  return TextStyle(
    fontSize: size,
    fontWeight: weight,
    color: color,
    height: height,
    letterSpacing: 0,
    fontFeatures: tabular ? const [FontFeature.tabularFigures()] : null,
  );
}

class _IosCard extends StatelessWidget {
  const _IosCard({
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(_IosSpacing.lg),
    this.radius = 20,
    this.strong = false,
  });

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsets padding;
  final double radius;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    // 与总览 / 记账 / 发现共用同一套卡片材质，切页时不会出现颜色跳变。
    return ContentSurface(
      borderRadius: BorderRadius.circular(radius),
      role: strong ? ContentSurfaceRole.hero : ContentSurfaceRole.group,
      padding: padding,
      onTap: onTap,
      child: child,
    );
  }
}

class _IosDateRow extends StatelessWidget {
  const _IosDateRow({
    required this.day,
    required this.isToday,
    required this.greeting,
    required this.onTap,
  });

  final DateTime day;
  final bool isToday;
  final String greeting;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = _IosPalette.of(context);
    return Align(
      alignment: Alignment.centerLeft,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Wrap(
          crossAxisAlignment: WrapCrossAlignment.end,
          spacing: 6,
          runSpacing: 2,
          children: [
            Text(
              isToday ? greeting : fmtDayHeader(day),
              style: _iosText(
                context,
                22,
                weight: FontWeight.w700,
                color: palette.primary,
              ),
            ),
            if (isToday)
              Text(
                fmtDayHeader(day),
                style: _iosText(context, 13, color: palette.tertiary),
              ),
          ],
        ),
      ),
    );
  }
}

class _IosEnergyCard extends StatelessWidget {
  const _IosEnergyCard({
    required this.overview,
    required this.breakdown,
    required this.onOpen,
  });

  final Overview overview;
  final EnergyBreakdown breakdown;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final palette = _IosPalette.of(context);
    final energy = overview.energy;
    final intake = breakdown.intake;
    // 圆环的活动消耗不含基础代谢；但判断“吃多了”要和全部消耗比。
    final burned = breakdown.activeBurn;
    final target = energy.targetKcal ?? energy.tdee;
    final allBurn = breakdown.totalBurn ?? breakdown.dailyNeed;
    final over = allBurn != null ? intake > allBurn : false;
    final intakeRemaining = target != null
        ? target - intake
        : (allBurn != null ? allBurn - intake : 0.0);
    final centerValue = intakeRemaining.abs();
    final centerLabel = intakeRemaining >= 0 ? '剩余' : '超出';
    final intakeProgress = target == null || target <= 0
        ? 0.0
        : (intake / target).clamp(0.0, 1.0);
    // 圆环只对比活动消耗与个性化活动目标，基础代谢不参与，避免 BMR 一加就满环。
    final burnTarget = breakdown.activityTarget;
    final burnProgress = burnTarget <= 0
        ? 0.0
        : (burned / burnTarget).clamp(0.0, 1.0);
    final exerciseProgress = (breakdown.exerciseMinutes / 30).clamp(0.0, 1.0);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onLongPress: onOpen,
      onDoubleTap: onOpen,
      child: _IosCard(
        strong: true,
        radius: 24,
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    overview.isToday ? 'Today' : '当日能量',
                    style: _iosText(
                      context,
                      17,
                      weight: FontWeight.w600,
                      color: palette.primary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            LayoutBuilder(
              builder: (context, constraints) {
                final ring = _IosEnergyRing(
                  intake: intakeProgress,
                  burn: burnProgress,
                  exercise: exerciseProgress,
                  centerValue: centerValue,
                  centerLabel: centerLabel,
                  track: palette.separator,
                  labelStyle: _iosText(
                    context,
                    9,
                    weight: FontWeight.w600,
                    color: palette.tertiary,
                  ),
                  valueStyle: _iosText(
                    context,
                    22,
                    weight: FontWeight.w700,
                    color: palette.primary,
                    tabular: true,
                  ),
                  unitStyle: _iosText(
                    context,
                    11,
                    color: palette.secondary,
                  ),
                );
                final stats = Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _IosEnergyStat(
                      label: '摄入',
                      value: intake,
                      color: const Color(0xFFFF453A),
                    ),
                    const SizedBox(height: 10),
                    _IosEnergyStat(
                      label: '消耗',
                      value: burned,
                      color: const Color(0xFFFF9F0A),
                    ),
                    const SizedBox(height: 10),
                    _IosEnergyStat(
                      label: '锻炼',
                      value: breakdown.exerciseMinutes,
                      unit: '分钟',
                      color: const Color(0xFF30D158),
                    ),
                    const SizedBox(height: 10),
                    _IosEnergyStat(
                      label: '活动目标',
                      value: burnTarget,
                      color: palette.tint,
                    ),
                  ],
                );
                final textScale =
                    MediaQuery.textScalerOf(context).scale(13) / 13;
                // 窄屏或大字号时改为上下布局，避免数字和单位互相挤压。
                if (constraints.maxWidth < 260 || textScale > 1.35) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(child: ring),
                      const SizedBox(height: 16),
                      stats,
                    ],
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    ring,
                    const SizedBox(width: 18),
                    Expanded(child: stats),
                  ],
                );
              },
            ),
            const SizedBox(height: 14),
            Text(
              over ? '今天吃得有点多，晚餐清淡些' : '还有余量，按计划吃就好',
              style: _iosText(context, 13, color: palette.secondary),
            ),
          ],
        ),
      ),
    );
  }
}

class _IosEnergyStat extends StatelessWidget {
  const _IosEnergyStat({
    required this.label,
    required this.value,
    required this.color,
    this.unit = '千卡',
  });

  final String label;
  final double value;
  final Color color;
  final String unit;

  @override
  Widget build(BuildContext context) {
    final palette = _IosPalette.of(context);
    final largeText = MediaQuery.textScalerOf(context).scale(13) / 13 > 1.35;
    final labelWidget = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: _iosText(context, 13, color: palette.secondary),
          ),
        ),
      ],
    );
    final valueWidget = Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Text(
          fmtNumber(value),
          style: _iosText(
            context,
            15,
            weight: FontWeight.w600,
            color: palette.primary,
            tabular: true,
          ),
        ),
        const SizedBox(width: 2),
        Text(unit, style: _iosText(context, 11, color: palette.tertiary)),
      ],
    );
    if (largeText) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [labelWidget, const SizedBox(height: 2), valueWidget],
      );
    }
    return Row(
      children: [
        const SizedBox(width: 16),
        Expanded(child: labelWidget),
        const SizedBox(width: 6),
        valueWidget,
      ],
    );
  }
}

/// 三段圆环和中心数字用弹簧追值。
///
/// 数据刷新时整块不再跳变：弧长和剩余量都从当前显示值追到新值；
/// 动画中途再次刷新也能接着当时的位置走，不会从零重播。
class _IosEnergyRing extends StatefulWidget {
  const _IosEnergyRing({
    required this.intake,
    required this.burn,
    required this.exercise,
    required this.centerValue,
    required this.centerLabel,
    required this.track,
    required this.labelStyle,
    required this.valueStyle,
    required this.unitStyle,
  });

  final double intake;
  final double burn;
  final double exercise;
  final double centerValue;
  final String centerLabel;
  final Color track;
  final TextStyle labelStyle;
  final TextStyle valueStyle;
  final TextStyle unitStyle;

  @override
  State<_IosEnergyRing> createState() => _IosEnergyRingState();
}

class _IosEnergyRingState extends State<_IosEnergyRing>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController.unbounded(
    vsync: this,
    value: 1,
  );
  late double _fromIntake = widget.intake;
  late double _fromBurn = widget.burn;
  late double _fromExercise = widget.exercise;
  late double _fromCenter = widget.centerValue;
  late double _toIntake = widget.intake;
  late double _toBurn = widget.burn;
  late double _toExercise = widget.exercise;
  late double _toCenter = widget.centerValue;

  static double _mix(double from, double to, double t) =>
      from + (to - from) * t;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant _IosEnergyRing oldWidget) {
    super.didUpdateWidget(oldWidget);
    final changed =
        widget.intake != _toIntake ||
        widget.burn != _toBurn ||
        widget.exercise != _toExercise ||
        widget.centerValue != _toCenter;
    if (!changed) return;

    // 从「当前正在显示的值」接着走，动画中途刷新也不会跳。
    final t = _controller.value;
    _fromIntake = _mix(_fromIntake, _toIntake, t);
    _fromBurn = _mix(_fromBurn, _toBurn, t);
    _fromExercise = _mix(_fromExercise, _toExercise, t);
    _fromCenter = _mix(_fromCenter, _toCenter, t);
    _toIntake = widget.intake;
    _toBurn = widget.burn;
    _toExercise = widget.exercise;
    _toCenter = widget.centerValue;

    if (MediaQuery.disableAnimationsOf(context)) {
      _fromIntake = _toIntake;
      _fromBurn = _toBurn;
      _fromExercise = _toExercise;
      _fromCenter = _toCenter;
      _controller.value = 1;
      return;
    }
    _controller.value = 0;
    _controller.animateWith(SpringSimulation(LifeSprings.value, 0, 1, 0));
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 124,
      height: 124,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final t = _controller.value;
          return Stack(
            alignment: Alignment.center,
            children: [
              CustomPaint(
                size: const Size.square(124),
                painter: _IosRingPainter(
                  intake: _mix(_fromIntake, _toIntake, t),
                  burn: _mix(_fromBurn, _toBurn, t),
                  exercise: _mix(_fromExercise, _toExercise, t),
                  track: widget.track,
                ),
              ),
              // 内圈留给数字的空间有限：4 位数或大字号时等比缩小，
              // 避免文字压在绿色圆环上。
              SizedBox(
                width: 54,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(widget.centerLabel, style: widget.labelStyle),
                      Text(
                        fmtNumber(_mix(_fromCenter, _toCenter, t)),
                        style: widget.valueStyle,
                      ),
                      Text('千卡', style: widget.unitStyle),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _IosRingPainter extends CustomPainter {
  const _IosRingPainter({
    required this.intake,
    required this.burn,
    required this.exercise,
    required this.track,
  });

  final double intake;
  final double burn;
  final double exercise;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final base = size.width / 2;
    void arc(double radius, double progress, Color color) {
      final rect = Rect.fromCircle(center: center, radius: radius);
      final trackPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 8
        ..strokeCap = StrokeCap.round
        ..color = track.withValues(alpha: 0.35);
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 8
        ..strokeCap = StrokeCap.round
        ..color = color;
      canvas.drawArc(rect, 0, 6.28318530718, false, trackPaint);
      if (progress > 0) {
        canvas.drawArc(
          rect,
          -1.57079632679,
          6.28318530718 * progress.clamp(0.0, 1.0),
          false,
          paint,
        );
      }
    }

    arc(base - 5, intake, const Color(0xFFFF453A));
    arc(base - 18, burn, const Color(0xFFFF9F0A));
    arc(base - 31, exercise, const Color(0xFF30D158));
  }

  @override
  bool shouldRepaint(_IosRingPainter old) =>
      old.intake != intake || old.burn != burn || old.exercise != exercise;
}

/// Today 卡的明细面板：用卡片拆分摄入、活动消耗、基础代谢和全天目标。
class _IosEnergySheet extends StatelessWidget {
  const _IosEnergySheet({required this.overview, required this.breakdown});

  final Overview overview;
  final EnergyBreakdown breakdown;

  @override
  Widget build(BuildContext context) {
    final palette = _IosPalette.of(context);
    final intake = breakdown.intake;
    final active = breakdown.activeBurn;
    final total = breakdown.totalBurn;
    final dailyNeed = breakdown.dailyNeed;
    final intakeTarget = overview.energy.targetKcal ?? dailyNeed;
    final remaining = intakeTarget == null ? null : intakeTarget - intake;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Container(
          decoration: BoxDecoration(
            color: palette.card,
            borderRadius: BorderRadius.circular(28),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.18),
                blurRadius: 24,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 18),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * 0.82,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              overview.isToday ? 'Today' : '当日能量',
                              style: _iosText(
                                context,
                                20,
                                weight: FontWeight.w700,
                                color: palette.primary,
                              ),
                            ),
                            Text(
                              fmtDayHeader(overview.date),
                              style: _iosText(
                                context,
                                12,
                                color: palette.tertiary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: '关闭',
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(LifeIcons.close, size: 20),
                        visualDensity: VisualDensity.compact,
                        color: palette.tertiary,
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: _IosSheetHero(
                          label: '摄入',
                          value: intake,
                          icon: LifeIcons.intake,
                          color: const Color(0xFFFF453A),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _IosSheetHero(
                          label: '消耗',
                          value: active,
                          icon: LifeIcons.activeBurn,
                          color: const Color(0xFFFF9F0A),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _IosSheetHero(
                          label: '全部消耗',
                          value: total,
                          icon: LifeIcons.totalBurn,
                          color: palette.tint,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: _IosSheetTile(
                          label: '步数',
                          value: fmtNumber(breakdown.steps),
                          unit: '步',
                          note: '消耗 ${fmtNumber(breakdown.stepBurn)} 千卡',
                          icon: LifeIcons.steps,
                          color: palette.tint,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _IosSheetTile(
                          label: '锻炼',
                          value: fmtNumber(breakdown.exerciseMinutes),
                          unit: '分钟',
                          note: '消耗 ${fmtNumber(breakdown.exerciseBurn)} 千卡',
                          icon: LifeIcons.exercise,
                          color: const Color(0xFF30D158),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: _IosSheetTile(
                          label: '基础代谢',
                          value: breakdown.basalKcal == null
                              ? '待补全'
                              : fmtNumber(breakdown.basalKcal),
                          unit: breakdown.basalKcal == null ? '' : '千卡',
                          note: '只计入全部消耗',
                          icon: LifeIcons.basal,
                          color: palette.secondary,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _IosSheetTile(
                          label: '活动目标',
                          value: fmtNumber(breakdown.activityTarget),
                          unit: '千卡',
                          note: '步数 + 锻炼',
                          icon: LifeIcons.target,
                          color: const Color(0xFFFF9F0A),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: _IosSheetTile(
                          label: '今日需要',
                          value: dailyNeed == null
                              ? '待补全'
                              : fmtNumber(dailyNeed),
                          unit: dailyNeed == null ? '' : '千卡',
                          note: '基础代谢 + 活动目标',
                          icon: LifeIcons.calendar,
                          color: palette.primary,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _IosSheetTile(
                          label: (remaining ?? 0) >= 0 ? '剩余可摄入' : '已超出目标',
                          value: remaining == null
                              ? '待补全'
                              : fmtNumber(remaining.abs()),
                          unit: remaining == null ? '' : '千卡',
                          note: intakeTarget == null
                              ? '补全目标后计算'
                              : '目标 ${fmtNumber(intakeTarget)} · 已摄入 ${fmtNumber(intake)}',
                          icon: (remaining ?? 0) >= 0
                              ? LifeIcons.wallet
                              : LifeIcons.warning,
                          color: (remaining ?? 0) >= 0
                              ? palette.tint
                              : const Color(0xFFFF9F0A),
                        ),
                      ),
                    ],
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

class _IosSheetHero extends StatelessWidget {
  const _IosSheetHero({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  final String label;
  final double? value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final palette = _IosPalette.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 11),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 15, color: color),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: _iosText(context, 11, color: palette.secondary),
                ),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    value == null ? '—' : fmtNumber(value),
                    style: _iosText(
                      context,
                      19,
                      weight: FontWeight.w700,
                      color: palette.primary,
                      tabular: true,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _IosSheetTile extends StatelessWidget {
  const _IosSheetTile({
    required this.label,
    required this.value,
    required this.unit,
    required this.note,
    required this.icon,
    required this.color,
  });

  final String label;
  final String value;
  final String unit;
  final String note;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final palette = _IosPalette.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
      decoration: BoxDecoration(
        color: palette.separator.withValues(alpha: 0.22),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(icon, size: 14, color: color),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: _iosText(context, 12, color: palette.secondary),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(
                  value,
                  style: _iosText(
                    context,
                    19,
                    weight: FontWeight.w700,
                    color: palette.primary,
                    tabular: true,
                  ),
                ),
                if (unit.isNotEmpty) ...[
                  const SizedBox(width: 3),
                  Text(
                    unit,
                    style: _iosText(context, 10, color: palette.tertiary),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 3),
          Text(
            note,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: _iosText(context, 10, color: palette.tertiary),
          ),
        ],
      ),
    );
  }
}

class _IosVitalsRow extends StatelessWidget {
  const _IosVitalsRow({required this.overview, required this.onOpen});

  final Overview overview;
  final ValueChanged<Metric> onOpen;

  @override
  Widget build(BuildContext context) {
    final hr = overview.vitals.hr;
    final stress = overview.vitals.stress;
    final cardiac = _IosVitalCard(
      icon: LifeIcons.heartRate,
      iconColor: const Color(0xFFFF453A),
      label: '心率',
      value: hr == null ? '—' : fmtNumber(hr.value),
      unit: hr == null ? '' : 'bpm',
      caption: hr?.at == null ? '等待同步' : _heartRateCaption(hr!),
      onTap: () =>
          onOpen(Metric(key: 'hr', label: '心率', value: hr?.value, unit: 'bpm')),
    );
    final mental = _IosVitalCard(
      icon: LifeIcons.stress,
      iconColor: const Color(0xFF5E5CE6),
      label: '压力',
      value: stress?.label ?? '—',
      unit: '',
      caption: stress == null ? '需要 HRV 数据' : '评分 ${stress.score}',
      onTap: () => onOpen(
        Metric(
          key: 'stress',
          label: '压力',
          value: stress?.score.toDouble(),
          unit: '分',
        ),
      ),
    );
    if (MediaQuery.textScalerOf(context).scale(13) / 13 > 1.35) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          cardiac,
          const SizedBox(height: _IosSpacing.md),
          mental,
        ],
      );
    }
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: cardiac),
          const SizedBox(width: _IosSpacing.md),
          Expanded(child: mental),
        ],
      ),
    );
  }

  static String _relative(DateTime at) {
    final diff = DateTime.now().difference(at);
    if (diff.inMinutes < 1) return '刚刚';
    if (diff.inMinutes < 60) return '${diff.inMinutes} 分钟前';
    if (diff.inHours < 24) return '${diff.inHours} 小时前';
    return '${diff.inDays} 天前';
  }

  static String _heartRateCaption(VitalSample sample) {
    final relative = _relative(sample.at!);
    final source = sample.source?.trim();
    return source == null || source.isEmpty ? relative : '$source · $relative';
  }
}

class _IosVitalCard extends StatelessWidget {
  const _IosVitalCard({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.value,
    required this.unit,
    required this.caption,
    required this.onTap,
  });

  final IconData icon;
  final Color iconColor;
  final String label;
  final String value;
  final String unit;
  final String caption;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = _IosPalette.of(context);
    return _IosCard(
      onTap: onTap,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  color: iconColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon, size: 15, color: iconColor),
              ),
              const SizedBox(width: 8),
              Text(
                label,
                style: _iosText(context, 13, color: palette.secondary),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.end,
            spacing: 3,
            children: [
              Text(
                value,
                style: _iosText(
                  context,
                  26,
                  weight: FontWeight.w700,
                  color: palette.primary,
                  tabular: true,
                ),
              ),
              if (unit.isNotEmpty)
                Text(
                  unit,
                  style: _iosText(context, 12, color: palette.tertiary),
                ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            caption,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: _iosText(context, 11, color: palette.tertiary),
          ),
        ],
      ),
    );
  }
}

class _IosSleepCard extends StatelessWidget {
  const _IosSleepCard({required this.overview});

  final Overview overview;

  @override
  Widget build(BuildContext context) {
    final palette = _IosPalette.of(context);
    final hours = overview.sleep.hours;
    final progress = hours == null ? 0.0 : (hours / 8).clamp(0.0, 1.0);
    final largeText = MediaQuery.textScalerOf(context).scale(13) / 13 > 1.35;
    final label = Row(
      children: [
        Icon(LifeIcons.sleep, size: 16, color: const Color(0xFF5E5CE6)),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            overview.sleep.wakeTime == null
                ? '昨晚睡眠'
                : '昨晚 ${overview.sleep.wakeTime} 起床',
            style: _iosText(context, 13, color: palette.secondary),
          ),
        ),
      ],
    );
    final value = Text(
      hours == null
          ? '—'
          : '${hours.floor()} 小时 ${((hours - hours.floor()) * 60).round()} 分',
      style: _iosText(
        context,
        15,
        weight: FontWeight.w600,
        color: palette.primary,
        tabular: true,
      ),
    );
    return _IosCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (largeText)
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [label, const SizedBox(height: 4), value],
            )
          else
            Row(
              children: [
                Expanded(child: label),
                const SizedBox(width: 8),
                value,
              ],
            ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 8,
              backgroundColor: palette.separator,
              valueColor: const AlwaysStoppedAnimation(Color(0xFF5E5CE6)),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            overview.sleep.wakeTime == null
                ? '还没有昨晚的睡眠数据'
                : '目标 8 小时 · 已完成 ${(progress * 100).round()}%',
            style: _iosText(context, 12, color: palette.secondary),
          ),
        ],
      ),
    );
  }
}

class _IosAdviceCard extends StatelessWidget {
  const _IosAdviceCard({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final palette = _IosPalette.of(context);
    return _IosCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 26,
            height: 26,
            decoration: BoxDecoration(
              color: palette.tint.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(LifeIcons.advice, size: 15, color: palette.tint),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '今日建议',
                  style: _iosText(
                    context,
                    12,
                    weight: FontWeight.w600,
                    color: palette.secondary,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  text,
                  style: _iosText(
                    context,
                    14,
                    color: palette.primary,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _IosInlineNotice extends StatelessWidget {
  const _IosInlineNotice({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    const amber = Color(0xFFFF9F0A);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: amber.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Icon(icon, size: 16, color: amber),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: _iosText(context, 12, color: const Color(0xFF8A4E00)),
            ),
          ),
        ],
      ),
    );
  }
}

class _IosCentered extends StatelessWidget {
  const _IosCentered({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Colors.transparent,
      child: Padding(
        padding: EdgeInsets.only(
          top: AppFrame.topInset(context),
          bottom: AppFrame.bottomInset(context),
          left: _IosSpacing.page,
          right: _IosSpacing.page,
        ),
        child: Center(child: child),
      ),
    );
  }
}

/// 页面内容层：背景由 App 根部的 FragmentProgram 液态层提供，这里保持透明，
/// 让玻璃卡片能折射到真实流动的背景。
class _IosBackdrop extends StatelessWidget {
  const _IosBackdrop({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}

/// 加载态：骨架块按 GSAP stagger 的顺序逐个浮起，接着走一遍流光。
class _IosLoadingSkeleton extends StatefulWidget {
  const _IosLoadingSkeleton();

  @override
  State<_IosLoadingSkeleton> createState() => _IosLoadingSkeletonState();
}

class _IosLoadingSkeletonState extends State<_IosLoadingSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _IosBackdrop(
      child: SafeArea(
        bottom: false,
        child: ListView(
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(
            _IosSpacing.page,
            44 + _IosSpacing.lg,
            _IosSpacing.page,
            0,
          ),
          children: [
            _SkeletonBlock(
              index: 0,
              animation: _controller,
              height: 22,
              width: 96,
              radius: 11,
            ),
            const SizedBox(height: _IosSpacing.lg),
            _SkeletonBlock(
              index: 1,
              animation: _controller,
              height: 190,
              radius: 24,
            ),
            const SizedBox(height: _IosSpacing.xl),
            _SkeletonBlock(
              index: 2,
              animation: _controller,
              height: 13,
              width: 72,
              radius: 7,
            ),
            const SizedBox(height: _IosSpacing.sm),
            Row(
              children: [
                Expanded(
                  child: _SkeletonBlock(
                    index: 3,
                    animation: _controller,
                    height: 108,
                    radius: 20,
                  ),
                ),
                const SizedBox(width: _IosSpacing.md),
                Expanded(
                  child: _SkeletonBlock(
                    index: 4,
                    animation: _controller,
                    height: 108,
                    radius: 20,
                  ),
                ),
              ],
            ),
            const SizedBox(height: _IosSpacing.xl),
            _SkeletonBlock(
              index: 5,
              animation: _controller,
              height: 92,
              radius: 20,
            ),
          ],
        ),
      ),
    );
  }
}

class _SkeletonBlock extends StatelessWidget {
  const _SkeletonBlock({
    required this.index,
    required this.animation,
    required this.height,
    required this.radius,
    this.width,
  });

  final int index;
  final Animation<double> animation;
  final double height;
  final double radius;
  final double? width;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final base = dark ? const Color(0xFF1C1C1E) : const Color(0xFFE3E6EB);
    final highlight = dark ? const Color(0xFF2C2C2E) : const Color(0xFFF4F6F9);
    return AnimatedBuilder(
      animation: animation,
      builder: (context, _) {
        // 每个块错开一点相位，形成从左到右扫过的流光。
        final t = (animation.value + index * 0.11) % 1.0;
        final begin = (t * 2) - 1.2;
        return Align(
          alignment: Alignment.centerLeft,
          child: Container(
            width: width ?? double.infinity,
            height: height,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(radius),
              gradient: LinearGradient(
                begin: Alignment(begin - 0.6, 0),
                end: Alignment(begin + 0.6, 0),
                colors: [base, highlight, base],
                stops: const [0.0, 0.5, 1.0],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _IosErrorCard extends StatelessWidget {
  const _IosErrorCard({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final palette = _IosPalette.of(context);
    return _IosCard(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(LifeIcons.cloudOffline, size: 28, color: palette.tertiary),
          const SizedBox(height: 10),
          Text(
            message,
            textAlign: TextAlign.center,
            style: _iosText(context, 14, color: palette.secondary),
          ),
          const SizedBox(height: 14),
          FilledButton.tonal(onPressed: onRetry, child: const Text('重试')),
        ],
      ),
    );
  }
}
