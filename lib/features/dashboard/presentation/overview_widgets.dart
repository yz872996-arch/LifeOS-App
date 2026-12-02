import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_failure.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/format.dart';
import '../../../core/ui/liquid_glass.dart';
import '../application/day_status.dart';
import '../data/dashboard_repository.dart';
import '../domain/overview.dart';
import 'metric_detail_screen.dart';

/// 旧后端兼容兜底；新后端通过 overview.energy 下发用户目标。
const double kDefaultBurnTargetKcal = 500;

/// 旧后端兼容兜底；新后端通过 overview.energy 下发用户目标。
const double kDefaultWaterTargetMl = 2000;

/// 概览顶部紧凑能量卡：运动消耗圆环 + 摄入/饮水进度条。
class EnergySummaryCard extends StatelessWidget {
  const EnergySummaryCard({
    super.key,
    required this.overview,
    this.locked = false,
    this.onLongPress,
    this.onDoubleTap,
    this.onOpenBurned,
    this.onOpenIntake,
    this.onOpenWater,
  });

  final Overview overview;
  final bool locked;
  final VoidCallback? onLongPress;
  final VoidCallback? onDoubleTap;
  final VoidCallback? onOpenBurned;
  final VoidCallback? onOpenIntake;
  final VoidCallback? onOpenWater;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final energy = overview.energy;
    final burnTarget = energy.burnTargetKcal ?? kDefaultBurnTargetKcal;
    final waterTarget = energy.waterTargetMl ?? kDefaultWaterTargetMl;
    final burnRatio = (energy.burned / burnTarget).clamp(0.0, 1.0);
    final intakeTarget = energy.targetKcal;
    final intakeRatio = intakeTarget != null && intakeTarget > 0
        ? (energy.intake / intakeTarget).clamp(0.0, 1.0)
        : 0.0;
    final waterRatio = (overview.waterMl / waterTarget).clamp(0.0, 1.0);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onLongPress: onLongPress,
      onDoubleTap: onDoubleTap,
      child: ContentSurface(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (locked)
              Align(
                alignment: Alignment.centerRight,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: _LockChip(label: '已锁定'),
                ),
              ),
            LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= 330;
                final ring = _BurnRing(
                  size: wide ? 112 : 104,
                  compact: true,
                  locked: locked,
                  value: energy.burned,
                  target: burnTarget,
                  ratio: burnRatio,
                  color: t.amber,
                  onTap: onOpenBurned,
                  onLongPress: onLongPress,
                );
                final bars = Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _GoalBar(
                      label: '摄入',
                      valueText: intakeTarget == null
                          ? '${fmtKcal(energy.intake)} / 未设置 kcal'
                          : '${fmtKcal(energy.intake)} / '
                                '${fmtKcal(intakeTarget)} kcal',
                      ratio: intakeRatio,
                      color: t.accent,
                      onTap: onOpenIntake,
                      onLongPress: onLongPress,
                    ),
                    const SizedBox(height: 16),
                    _GoalBar(
                      label: '饮水',
                      valueText:
                          '${fmtNumber(overview.waterMl / 1000, fraction: 1)} / '
                          '${fmtNumber(waterTarget / 1000, fraction: 1)} L',
                      ratio: waterRatio,
                      color: t.info,
                      onTap: onOpenWater,
                      onLongPress: onLongPress,
                    ),
                  ],
                );
                if (!wide) {
                  return Column(
                    children: [ring, const SizedBox(height: 10), bars],
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    ring,
                    const SizedBox(width: 28),
                    Expanded(child: bars),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _BurnRing extends StatelessWidget {
  const _BurnRing({
    required this.size,
    this.compact = false,
    this.locked = false,
    required this.value,
    required this.target,
    required this.ratio,
    required this.color,
    this.onTap,
    this.onLongPress,
  });

  final double size;
  final bool compact;
  final bool locked;
  final double value;
  final double target;
  final double ratio;
  final Color color;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final percent = (ratio * 100).round();
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      onLongPress: onLongPress,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox.square(
            dimension: size,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Positioned.fill(
                  child: CustomPaint(
                    painter: _RingPainter(
                      ratio: ratio,
                      color: color,
                      track: t.surfaceAlt.withValues(alpha: 0.9),
                    ),
                  ),
                ),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      fmtKcal(value),
                      style: Theme.of(context).textTheme.headlineMedium
                          ?.copyWith(
                            fontSize: compact ? 21 : 34,
                            fontWeight: FontWeight.w800,
                            height: 1.05,
                            letterSpacing: 0,
                          ),
                    ),
                    Text(
                      'kcal',
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(
                            color: t.textMuted,
                            fontSize: compact ? 9 : 11,
                          ),
                    ),
                    SizedBox(height: compact ? 2 : 4),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (locked) ...[
                          Icon(
                            Icons.lock_rounded,
                            size: compact ? 9 : 11,
                            color: t.textMuted,
                          ),
                          const SizedBox(width: 2),
                        ],
                        Text(
                          '运动消耗',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: t.textMuted,
                                fontSize: compact ? 9.5 : 11.5,
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
          SizedBox(height: compact ? 4 : 8),
          Text(
            '目标 ${fmtKcal(target)} kcal · $percent%',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: t.textMuted, fontSize: compact ? 9.5 : 11),
          ),
        ],
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter({
    required this.ratio,
    required this.color,
    required this.track,
  });

  final double ratio;
  final Color color;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.width * 0.085;
    final center = size.center(Offset.zero);
    final rect = Rect.fromCircle(
      center: center,
      radius: (size.width - stroke) / 2,
    );
    final trackPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..color = track;
    canvas.drawCircle(center, rect.width / 2, trackPaint);
    if (ratio <= 0) return;
    final progressPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..color = color;
    canvas.drawArc(
      rect,
      -math.pi / 2,
      2 * math.pi * ratio.clamp(0.0, 1.0),
      false,
      progressPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _RingPainter oldDelegate) =>
      oldDelegate.ratio != ratio ||
      oldDelegate.color != color ||
      oldDelegate.track != track;
}

class _GoalBar extends StatelessWidget {
  const _GoalBar({
    required this.label,
    required this.valueText,
    required this.ratio,
    required this.color,
    this.onTap,
    this.onLongPress,
  });

  final String label;
  final String valueText;
  final double ratio;
  final Color color;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final percent = (ratio * 100).round();
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      onLongPress: onLongPress,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                label,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(fontWeight: FontWeight.w700, color: t.text),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  valueText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.right,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: t.textMuted, fontSize: 11.5),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '$percent%',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: color,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 7),
          ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.pill),
            child: SizedBox(
              height: 9,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: ColoredBox(
                      color: t.surfaceAlt.withValues(alpha: 0.85),
                    ),
                  ),
                  Positioned.fill(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: TweenAnimationBuilder<double>(
                        tween: Tween(begin: 0, end: ratio),
                        duration: const Duration(milliseconds: 650),
                        curve: AppMotion.smooth,
                        builder: (context, value, _) => FractionallySizedBox(
                          widthFactor: value,
                          heightFactor: 1,
                          child: ColoredBox(color: color),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 今日状态 + 记账卡片，宽屏并排、窄屏堆叠。
class StatusBudgetRow extends StatelessWidget {
  const StatusBudgetRow({super.key, required this.overview});

  final Overview overview;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final status = TodayStatusCard(overview: overview);
        final budget = BudgetPreviewCard(overview: overview);
        if (constraints.maxWidth < 760) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              status,
              const SizedBox(height: AppSpacing.md),
              budget,
            ],
          );
        }
        return IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: status),
              const SizedBox(width: AppSpacing.md),
              Expanded(child: budget),
            ],
          ),
        );
      },
    );
  }
}

class TodayStatusCard extends ConsumerWidget {
  const TodayStatusCard({super.key, required this.overview});

  final Overview overview;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final status = ref.watch(dayStatusProvider);
    final hrv = _metricValue(overview, 'hrv');
    final hasHrv = overview.hasRecentHrv24h;
    return ContentSurface(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      onTap: () => _pickStatus(context, ref),
      onLongPress: () => _pickStatus(context, ref),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              SurfaceIcon(
                icon: Icons.monitor_heart_rounded,
                size: 30,
                iconSize: 15,
                color: t.info,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  overview.isToday ? '今日状态' : '当日状态',
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontSize: 15, fontWeight: FontWeight.w700),
                ),
              ),
              Icon(Icons.edit_rounded, size: 14, color: t.textMuted),
            ],
          ),
          const SizedBox(height: 12),
          if (hasHrv)
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  hrv == null ? '—' : fmtNumber(hrv),
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontSize: 26,
                    fontWeight: FontWeight.w700,
                    height: 1,
                    letterSpacing: 0,
                  ),
                ),
                const SizedBox(width: 4),
                Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: Text(
                    'ms',
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: t.textMuted, fontSize: 11),
                  ),
                ),
                const Spacer(),
                Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: Text(
                    'HRV · 最近 24 小时',
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: t.textMuted, fontSize: 10.5),
                  ),
                ),
              ],
            )
          else
            Row(
              children: [
                Icon(Icons.watch_off_rounded, size: 16, color: t.textMuted),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '暂无佩戴设备数据',
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: t.textMuted),
                  ),
                ),
              ],
            ),
          const SizedBox(height: 12),
          Divider(height: 1, color: t.border.withValues(alpha: 0.6)),
          const SizedBox(height: 10),
          if (status == null)
            Row(
              children: [
                Icon(
                  Icons.add_circle_outline_rounded,
                  size: 15,
                  color: t.textMuted,
                ),
                const SizedBox(width: 6),
                Text(
                  '添加一个状态',
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: t.textMuted),
                ),
              ],
            )
          else
            Row(
              children: [
                Text(status.emoji, style: const TextStyle(fontSize: 19)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    status.text,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodyMedium
                        ?.copyWith(fontWeight: FontWeight.w600),
                  ),
                ),
                Text(
                  '更换',
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: t.textMuted, fontSize: 11),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _StatusChoice {
  const _StatusChoice(this.status);

  /// null 表示清除当前状态。
  final DayStatus? status;
}

Future<void> _pickStatus(BuildContext context, WidgetRef ref) async {
  final choice = await showModalBottomSheet<_StatusChoice>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (_) => _StatusSheet(current: ref.read(dayStatusProvider)),
  );
  if (choice == null) return;
  await ref.read(dayStatusProvider.notifier).select(choice.status);
}

class _StatusSheet extends StatelessWidget {
  const _StatusSheet({required this.current});

  final DayStatus? current;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      margin: const EdgeInsets.all(AppSpacing.sm),
      padding: EdgeInsets.fromLTRB(
        18,
        14,
        18,
        18 + MediaQuery.paddingOf(context).bottom,
      ),
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        border: Border.all(color: t.border),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '设一个状态',
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontSize: 15, fontWeight: FontWeight.w700),
                ),
              ),
              IconButton(
                tooltip: '关闭',
                onPressed: () => Navigator.of(context).pop(),
                icon: Icon(Icons.close_rounded, size: 18, color: t.textMuted),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final preset in dayStatusPresets)
                GestureDetector(
                  onTap: () => Navigator.of(context).pop(_StatusChoice(preset)),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      color: preset == current
                          ? t.accentSoft
                          : t.surfaceAlt.withValues(alpha: 0.72),
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                      border: Border.all(
                        color: preset == current
                            ? t.accent.withValues(alpha: 0.35)
                            : t.border.withValues(alpha: 0.7),
                      ),
                    ),
                    child: Text(
                      '${preset.emoji} ${preset.text}',
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
            ],
          ),
          if (current != null) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () =>
                    Navigator.of(context).pop(const _StatusChoice(null)),
                icon: Icon(
                  Icons.delete_outline_rounded,
                  size: 16,
                  color: t.textMuted,
                ),
                label: Text('清除当前状态', style: TextStyle(color: t.textMuted)),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class BudgetPreviewCard extends ConsumerWidget {
  const BudgetPreviewCard({super.key, required this.overview});

  final Overview overview;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final budget = ref.watch(dailyBudgetProvider);
    final insight = ref.watch(budgetInsightProvider(fmtIsoDay(overview.date)));
    final limit = budget.value ?? overview.money.dailyLimit;
    final spent = overview.money.spentToday;
    final remaining = limit == null ? null : limit - spent;
    final over = remaining != null && remaining < 0;
    return ContentSurface(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      onTap: () => context.go('/ledger'),
      onLongPress: () => _editBudget(context, ref, limit),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              SurfaceIcon(
                icon: Icons.receipt_long_rounded,
                size: 30,
                iconSize: 15,
                color: t.amber,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  '记账',
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontSize: 15, fontWeight: FontWeight.w700),
                ),
              ),
              IconButton(
                tooltip: '设置每日限额',
                visualDensity: VisualDensity.compact,
                onPressed: () => _editBudget(context, ref, limit),
                icon: Icon(
                  Icons.edit_calendar_rounded,
                  size: 17,
                  color: t.textMuted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _BudgetStat(
                  label: '每日限额',
                  value: limit == null ? '未设置' : '¥${fmtMoney(limit)}',
                  muted: limit == null,
                ),
              ),
              Expanded(
                child: _BudgetStat(label: '今日花销', value: '¥${fmtMoney(spent)}'),
              ),
              Expanded(
                child: _BudgetStat(
                  label: '剩余额度',
                  value: remaining == null
                      ? '—'
                      : over
                      ? '超支 ¥${fmtMoney(-remaining)}'
                      : '¥${fmtMoney(remaining)}',
                  color: over ? t.amber : null,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
            decoration: BoxDecoration(
              color: t.surfaceAlt.withValues(alpha: 0.6),
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.auto_awesome_rounded, size: 14, color: t.accent),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    insight.value ??
                        budgetAdviceText(spent: spent, limit: limit),
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: t.textMuted,
                      fontSize: 11.5,
                      height: 1.35,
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

class _BudgetStat extends StatelessWidget {
  const _BudgetStat({
    required this.label,
    required this.value,
    this.color,
    this.muted = false,
  });

  final String label;
  final String value;
  final Color? color;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: t.textMuted, fontSize: 10.5),
        ),
        const SizedBox(height: 3),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: color ?? (muted ? t.textMuted : t.text),
          ),
        ),
      ],
    );
  }
}

/// 前端规则引擎：真实花销 + 真实限额，后续可替换为服务端 AI 建议。
String budgetAdviceText({required double spent, required double? limit}) {
  if (limit == null || limit <= 0) {
    return '设置每日限额后，这里会根据当天花销给出建议。';
  }
  if (spent <= 0) return '今天还没有支出，按计划来就好。';
  final ratio = spent / limit;
  if (ratio < 0.6) return '今日花销平稳，继续保持。';
  if (ratio < 0.9) return '已用掉 ${(ratio * 100).round()}% 的限额，晚间消费留意一下。';
  if (ratio <= 1) return '快到今日限额了，接下来只保留必要支出。';
  return '已超过今日限额，接下来尽量只保留必要支出。';
}

Future<void> _editBudget(
  BuildContext context,
  WidgetRef ref,
  double? current,
) async {
  final value = await showDialog<double>(
    context: context,
    builder: (_) => _BudgetDialog(initial: current),
  );
  if (value == null || !context.mounted) return;
  final messenger = ScaffoldMessenger.maybeOf(context);
  try {
    await ref.read(dashboardRepositoryProvider).setDailyBudget(value);
    ref.invalidate(dailyBudgetProvider);
    ref.invalidate(budgetInsightProvider);
    messenger?.showSnackBar(const SnackBar(content: Text('每日限额已更新')));
  } on ApiFailure catch (failure) {
    messenger?.showSnackBar(SnackBar(content: Text(failure.message)));
  }
}

class _BudgetDialog extends StatefulWidget {
  const _BudgetDialog({this.initial});

  final double? initial;

  @override
  State<_BudgetDialog> createState() => _BudgetDialogState();
}

class _BudgetDialogState extends State<_BudgetDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initial == null ? '' : fmtNumber(widget.initial, fraction: 0),
  );
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final value = double.tryParse(_controller.text.trim());
    if (value == null || value <= 0) {
      setState(() => _error = '请输入大于 0 的金额');
      return;
    }
    Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return AlertDialog(
      title: const Text('每日限额'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _controller,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              prefixText: '¥ ',
              hintText: '例如 150',
              errorText: _error,
            ),
            onSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: 8),
          Text(
            '用于首页记账卡片计算剩余额度。',
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: t.textMuted, fontSize: 11.5),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(onPressed: _submit, child: const Text('保存')),
      ],
    );
  }
}

class _LockChip extends StatelessWidget {
  const _LockChip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: t.surfaceAlt.withValues(alpha: 0.8),
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: Border.all(color: t.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.lock_rounded, size: 12, color: t.textMuted),
          const SizedBox(width: 4),
          Text(
            label,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: t.textMuted,
              fontWeight: FontWeight.w700,
              fontSize: 10.5,
            ),
          ),
        ],
      ),
    );
  }
}

/// 单项指标网格：移动端 2 列，宽屏自动扩展为 3–5 列。
class MetricGrid extends StatelessWidget {
  const MetricGrid({
    super.key,
    required this.overview,
    this.trends = const [],
    this.onEdit,
  });

  final Overview overview;
  final List<Overview> trends;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final cards = <_GridMetric>[
      _GridMetric(
        label: '步数',
        unit: '步',
        icon: Icons.directions_walk_rounded,
        color: t.accent,
        value: _metricValue(overview, 'steps'),
        format: (value) => fmtNumber(value),
        series: [for (final day in trends) _metricValue(day, 'steps')],
        onTap: () =>
            openMetricDetail(context, MetricKind.steps, day: overview.date),
        onLongPress: onEdit,
      ),
      _GridMetric(
        label: '运动消耗',
        unit: 'kcal',
        icon: Icons.local_fire_department_rounded,
        color: t.amber,
        value: overview.energy.burned,
        format: fmtKcal,
        series: [for (final day in trends) day.energy.burned],
        onTap: () =>
            openMetricDetail(context, MetricKind.burned, day: overview.date),
        onLongPress: onEdit,
      ),
      _GridMetric(
        label: '饮食摄入',
        unit: 'kcal',
        icon: Icons.restaurant_rounded,
        color: t.accent,
        value: overview.energy.intake,
        format: fmtKcal,
        series: [for (final day in trends) day.energy.intake],
        onTap: () =>
            openMetricDetail(context, MetricKind.intake, day: overview.date),
        onLongPress: onEdit,
      ),
      _GridMetric(
        label: '饮水',
        unit: 'L',
        icon: Icons.water_drop_rounded,
        color: t.info,
        value: overview.waterMl.toDouble(),
        format: (value) => fmtNumber(value / 1000, fraction: 1),
        series: [for (final day in trends) day.waterMl.toDouble()],
        onTap: () =>
            openMetricDetail(context, MetricKind.water, day: overview.date),
        onLongPress: onEdit,
      ),
      _GridMetric(
        label: '睡眠',
        unit: 'h',
        icon: Icons.bedtime_rounded,
        color: t.info,
        value: overview.sleep.hours ?? _metricValue(overview, 'sleep_hours'),
        format: (value) => fmtNumber(value, fraction: 1),
        series: [
          for (final day in trends)
            day.sleep.hours ?? _metricValue(day, 'sleep_hours'),
        ],
        onTap: () =>
            openMetricDetail(context, MetricKind.sleep, day: overview.date),
        onLongPress: onEdit,
      ),
      _GridMetric(
        label: '静息心率',
        unit: 'bpm',
        icon: Icons.favorite_rounded,
        color: t.info,
        value: _metricValue(overview, 'resting_hr'),
        format: (value) => fmtNumber(value),
        series: [for (final day in trends) _metricValue(day, 'resting_hr')],
        onTap: () =>
            openMetricDetail(context, MetricKind.restingHr, day: overview.date),
        onLongPress: onEdit,
      ),
      _GridMetric(
        label: 'HRV',
        unit: 'ms',
        icon: Icons.monitor_heart_rounded,
        color: t.amber,
        value: _metricValue(overview, 'hrv'),
        format: (value) => fmtNumber(value),
        series: [for (final day in trends) _metricValue(day, 'hrv')],
        onTap: () =>
            openMetricDetail(context, MetricKind.hrv, day: overview.date),
        onLongPress: onEdit,
      ),
      _GridMetric(
        label: '体重',
        unit: 'kg',
        icon: Icons.monitor_weight_rounded,
        color: t.text,
        value: _metricValue(overview, 'weight_kg'),
        format: (value) => fmtNumber(value, fraction: 1),
        series: [for (final day in trends) _metricValue(day, 'weight_kg')],
        onTap: () =>
            openMetricDetail(context, MetricKind.weight, day: overview.date),
        onLongPress: onEdit,
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final columns = width >= 1150
            ? 5
            : width >= 900
            ? 4
            : width >= 600
            ? 3
            : 2;
        const gap = AppSpacing.sm;
        final cardWidth = (width - gap * (columns - 1)) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final card in cards)
              SizedBox(
                width: cardWidth,
                child: _MetricCard(metric: card),
              ),
          ],
        );
      },
    );
  }
}

class _GridMetric {
  const _GridMetric({
    required this.label,
    required this.unit,
    required this.icon,
    required this.color,
    required this.value,
    required this.format,
    required this.series,
    this.onTap,
    this.onLongPress,
  });

  final String label;
  final String unit;
  final IconData icon;
  final Color color;
  final double? value;
  final String Function(double value) format;
  final List<double?> series;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({required this.metric});

  final _GridMetric metric;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final hasTrend = metric.series.whereType<double>().length >= 2;
    return ContentSurface(
      padding: const EdgeInsets.fromLTRB(12, 11, 12, 10),
      onTap: metric.onTap,
      onLongPress: metric.onLongPress,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SurfaceIcon(
                icon: metric.icon,
                size: 26,
                iconSize: 14,
                color: metric.color,
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  metric.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: t.textMuted,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Flexible(
                child: Text(
                  metric.value == null ? '—' : metric.format(metric.value!),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    height: 1.1,
                    letterSpacing: 0,
                  ),
                ),
              ),
              if (metric.unit.isNotEmpty) ...[
                const SizedBox(width: 4),
                Text(
                  metric.unit,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: t.textMuted, fontSize: 10.5),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 26,
            width: double.infinity,
            child: hasTrend
                ? CustomPaint(
                    painter: SparklinePainter(
                      values: metric.series,
                      color: metric.color,
                    ),
                  )
                : Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      '暂无趋势',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: t.textMuted,
                        fontSize: 10,
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class SparklinePainter extends CustomPainter {
  const SparklinePainter({required this.values, required this.color});

  final List<double?> values;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final valid = values.whereType<double>().toList(growable: false);
    if (valid.length < 2 || values.length < 2) return;
    var min = valid.first;
    var max = valid.first;
    for (final value in valid) {
      if (value < min) min = value;
      if (value > max) max = value;
    }
    final span = max - min;
    final path = Path();
    var started = false;
    Offset? last;
    for (var i = 0; i < values.length; i++) {
      final value = values[i];
      if (value == null) {
        started = false;
        continue;
      }
      final x = values.length == 1 ? 0.0 : size.width * i / (values.length - 1);
      final normalized = span.abs() < 0.0001 ? 0.5 : (value - min) / span;
      final y = size.height - 3 - normalized * (size.height - 6);
      final point = Offset(x, y);
      if (!started) {
        path.moveTo(point.dx, point.dy);
        started = true;
      } else {
        path.lineTo(point.dx, point.dy);
      }
      last = point;
    }
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = color.withValues(alpha: 0.85);
    canvas.drawPath(path, line);
    if (last != null) {
      canvas.drawCircle(last, 2.4, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(covariant SparklinePainter oldDelegate) =>
      !listEquals(oldDelegate.values, values) || oldDelegate.color != color;
}

double? _metricValue(Overview overview, String key) {
  for (final metric in overview.metrics) {
    if (metric.key == key) return metric.value;
  }
  return null;
}
