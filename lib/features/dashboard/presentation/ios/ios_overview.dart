import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/app_frame.dart';
import '../../../../core/api/api_failure.dart';
import '../../../../core/ui/adaptive_date_picker.dart';
import '../../../../core/ui/format.dart';
import '../../../../core/ui/liquid_glass.dart';
import '../../../../core/ui/motion.dart';
import '../../../auth/application/session.dart';
import '../../application/overview_controller.dart';
import '../../data/dashboard_repository.dart';
import '../../domain/overview.dart';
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
        offline: offline,
        onPickDay: (day) =>
            ref.read(selectedDayProvider.notifier).select(day),
        onOpenMetric: (metric) =>
            openMetricOrHint(context, metric, overview.date),
      ),
    );
  }
}

class _IosOverviewBody extends ConsumerWidget {
  const _IosOverviewBody({
    required this.overview,
    required this.offline,
    required this.onPickDay,
    required this.onOpenMetric,
  });

  final Overview overview;
  final bool offline;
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

    final metrics = overview.metrics
        .where((metric) => metric.value != null)
        .toList(growable: false);

    // 顶部：安全区（状态栏 + 灵动岛）之后再让出悬浮导航栏的高度。
    return _IosBackdrop(
      child: SafeArea(
        bottom: false,
        child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(
          _IosSpacing.page,
          44 + _IosSpacing.lg,
          _IosSpacing.page,
          MediaQuery.viewPaddingOf(context).bottom + 56 + _IosSpacing.xl,
        ),
        children: [
          if (offline) ...[
            _IosInlineNotice(
              icon: Icons.wifi_off_rounded,
              text: '当前离线，显示的是最近一次同步的数据',
            ),
            const SizedBox(height: _IosSpacing.md),
          ],
          ScrollReveal(
            order: 0,
            offset: 18,
            scaleFrom: 0.99,
            child: _IosDateRow(
              day: overview.date,
              isToday: overview.isToday,
              onTap: () => _pickDay(context),
            ),
          ),
          const SizedBox(height: _IosSpacing.md),
          ScrollReveal(
            order: 1,
            offset: 30,
            scaleFrom: 0.972,
            child: _IosEnergyCard(overview: overview),
          ),
          const SizedBox(height: _IosSpacing.xl),
          _IosSectionHeader(title: '生命体征'),
          const SizedBox(height: _IosSpacing.sm),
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
          _IosSectionHeader(title: '睡眠'),
          const SizedBox(height: _IosSpacing.sm),
          ScrollReveal(
            order: 3,
            offset: 24,
            scaleFrom: 0.978,
            child: _IosSleepCard(overview: overview),
          ),
          if (metrics.isNotEmpty) ...[
            const SizedBox(height: _IosSpacing.xl),
            _IosSectionHeader(title: '身体指标'),
            const SizedBox(height: _IosSpacing.sm),
            ScrollReveal(
              order: 4,
              offset: 24,
              scaleFrom: 0.978,
              child: _IosMetricTiles(metrics: metrics, onOpen: onOpenMetric),
            ),
          ],
          const SizedBox(height: _IosSpacing.xl),
          ScrollReveal(
            order: 5,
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
    letterSpacing: size >= 20 ? -0.4 : -0.1,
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
    final content = Padding(padding: padding, child: child);
    final tapChild = onTap == null
        ? content
        : Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(radius),
              onTap: onTap,
              child: content,
            ),
          );
    return LiquidGlass(
      borderRadius: BorderRadius.circular(radius),
      strong: strong,
      blur: 0.72,
      tint: Theme.of(context).brightness == Brightness.light
          ? Colors.white
          : Colors.black,
      padding: EdgeInsets.zero,
      child: tapChild,
    );
  }
}

class _IosSectionHeader extends StatelessWidget {
  const _IosSectionHeader({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final palette = _IosPalette.of(context);
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 2),
      child: Text(
        title,
        style: _iosText(
          context,
          13,
          weight: FontWeight.w600,
          color: palette.primary.withValues(alpha: 0.55),
        ),
      ),
    );
  }
}

class _IosDateRow extends StatelessWidget {
  const _IosDateRow({
    required this.day,
    required this.isToday,
    required this.onTap,
  });

  final DateTime day;
  final bool isToday;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = _IosPalette.of(context);
    return Align(
      alignment: Alignment.centerLeft,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              isToday ? '今天' : fmtDayHeader(day),
              style: _iosText(
                context,
                22,
                weight: FontWeight.w700,
                color: palette.primary,
              ),
            ),
            if (isToday) ...[
              const SizedBox(width: 6),
              Text(
                fmtDayHeader(day),
                style: _iosText(context, 13, color: palette.tertiary),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _IosEnergyCard extends StatelessWidget {
  const _IosEnergyCard({required this.overview});

  final Overview overview;

  @override
  Widget build(BuildContext context) {
    final palette = _IosPalette.of(context);
    final energy = overview.energy;
    final intake = energy.intake;
    final burned = energy.activityBurnKcal > 0
        ? energy.activityBurnKcal
        : energy.burned;
    final over = intake > burned;
    final diff = (intake - burned).abs();
    final target = energy.targetKcal ?? energy.tdee;
    final intakeProgress = target == null || target <= 0
        ? 0.0
        : (intake / target).clamp(0.0, 1.0);
    final burnTarget = energy.activityBurnTargetKcal ?? energy.burnTargetKcal;
    final burnProgress = burnTarget == null || burnTarget <= 0
        ? 0.0
        : (burned / burnTarget).clamp(0.0, 1.0);
    final exerciseProgress = (energy.exerciseMinutes / 30).clamp(0.0, 1.0);

    return _IosCard(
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
                  '今日能量',
                  style: _iosText(
                    context,
                    17,
                    weight: FontWeight.w600,
                    color: palette.primary,
                  ),
                ),
              ),
              Text(
                over ? '摄入 > 消耗' : '消耗 > 摄入',
                style: _iosText(
                  context,
                  13,
                  weight: FontWeight.w600,
                  color: over ? const Color(0xFFFF9F0A) : palette.tint,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, constraints) {
              final ring = SizedBox(
                width: 124,
                height: 124,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    CustomPaint(
                      size: const Size.square(124),
                      painter: _IosRingPainter(
                        intake: intakeProgress,
                        burn: burnProgress,
                        exercise: exerciseProgress,
                        track: palette.separator,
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
                            Text(
                              fmtNumber(diff),
                              style: _iosText(
                                context,
                                24,
                                weight: FontWeight.w700,
                                color: palette.primary,
                                tabular: true,
                              ),
                            ),
                            Text(
                              '千卡',
                              style: _iosText(
                                context,
                                11,
                                color: palette.secondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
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
                    label: '活动消耗',
                    value: burned,
                    color: const Color(0xFFFF9F0A),
                  ),
                  const SizedBox(height: 10),
                  _IosEnergyStat(
                    label: '锻炼',
                    value: energy.exerciseMinutes,
                    unit: '分钟',
                    color: const Color(0xFF30D158),
                  ),
                ],
              );
              // 320pt 时并排会把「活动消耗」挤成省略号，窄屏改为上下布局。
              if (constraints.maxWidth < 260) {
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
    return Row(
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: _iosText(context, 13, color: palette.secondary),
          ),
        ),
        const SizedBox(width: 6),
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

class _IosVitalsRow extends StatelessWidget {
  const _IosVitalsRow({required this.overview, required this.onOpen});

  final Overview overview;
  final ValueChanged<Metric> onOpen;

  @override
  Widget build(BuildContext context) {
    final hr = overview.vitals.hr;
    final stress = overview.vitals.stress;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: _IosVitalCard(
            icon: Icons.favorite_rounded,
            iconColor: const Color(0xFFFF453A),
            label: '心率',
            value: hr == null ? '—' : fmtNumber(hr.value),
            unit: hr == null ? '' : 'bpm',
            caption: hr?.at == null ? '等待同步' : _relative(hr!.at!),
            onTap: () => onOpen(
              Metric(
                key: 'hr',
                label: '心率',
                value: hr?.value,
                unit: 'bpm',
              ),
            ),
          ),
        ),
        const SizedBox(width: _IosSpacing.md),
        Expanded(
          child: _IosVitalCard(
            icon: Icons.self_improvement_rounded,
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
          ),
        ),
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
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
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
              if (unit.isNotEmpty) ...[
                const SizedBox(width: 3),
                Text(unit, style: _iosText(context, 12, color: palette.tertiary)),
              ],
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
    return _IosCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.bedtime_rounded,
                size: 16,
                color: const Color(0xFF5E5CE6),
              ),
              const SizedBox(width: 6),
              Text(
                overview.sleep.wakeTime == null ? '昨晚睡眠' : '昨晚 ${overview.sleep.wakeTime} 起床',
                style: _iosText(
                  context,
                  13,
                  color: palette.secondary,
                ),
              ),
              const Spacer(),
              Text(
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
              ),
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

class _IosMetricTiles extends StatelessWidget {
  const _IosMetricTiles({required this.metrics, required this.onOpen});

  final List<Metric> metrics;
  final ValueChanged<Metric> onOpen;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = _IosSpacing.md;
        final width = (constraints.maxWidth - gap * 2) / 3;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final metric in metrics)
              SizedBox(
                width: width,
                child: _IosMetricTile(
                  metric: metric,
                  onTap: () => onOpen(metric),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _IosMetricTile extends StatelessWidget {
  const _IosMetricTile({required this.metric, required this.onTap});

  final Metric metric;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = _IosPalette.of(context);
    return _IosCard(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            metric.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: _iosText(context, 11, color: palette.secondary),
          ),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Flexible(
                child: Text(
                  fmtNumber(metric.value, fraction: _fraction(metric)),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: _iosText(
                    context,
                    17,
                    weight: FontWeight.w600,
                    color: palette.primary,
                    tabular: true,
                  ),
                ),
              ),
              if (metric.unit.isNotEmpty) ...[
                const SizedBox(width: 2),
                Text(
                  metric.unit,
                  style: _iosText(context, 10, color: palette.tertiary),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  static int _fraction(Metric metric) {
    final value = metric.value ?? 0;
    if (value == value.roundToDouble()) return 0;
    return 1;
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
            child: Icon(Icons.auto_awesome_rounded, size: 15, color: palette.tint),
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
          Icon(Icons.cloud_off_rounded, size: 28, color: palette.tertiary),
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
