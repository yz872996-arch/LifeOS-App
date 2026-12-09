import 'dart:async';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_failure.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/format.dart';
import '../../../core/ui/liquid_glass.dart';
import '../../../core/ui/motion.dart';
import '../application/day_status.dart';
import '../data/dashboard_repository.dart';
import '../domain/overview.dart';
import 'generic_metric_detail_screen.dart';
import 'metric_detail_screen.dart';
import 'overview_advice.dart';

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
    useRootNavigator: true,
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

/// 把后端指标 key 映射到详情页的 [MetricKind]；未覆盖的指标返回 null。
MetricKind? metricKindForKey(String key) => switch (key) {
  'intake' => MetricKind.intake,
  'burned' => MetricKind.burned,
  'sleep' || 'sleep_hours' => MetricKind.sleep,
  'water' || 'water_ml' => MetricKind.water,
  'spend' => MetricKind.spend,
  'steps' => MetricKind.steps,
  'resting_hr' => MetricKind.restingHr,
  'hrv' => MetricKind.hrv,
  'weight_kg' => MetricKind.weight,
  _ => null,
};

/// 指标点击：已知指标进入详情，未知指标给出轻提示。
void openMetricOrHint(BuildContext context, Metric metric, DateTime day) {
  final kind = metricKindForKey(metric.key);
  if (kind != null) {
    openMetricDetail(context, kind, day: day, initialValue: metric.value);
    return;
  }
  openGenericMetricAdvice(context, metric, day: day);
}

String formatMetricValue(Metric metric) {
  final value = metric.value;
  if (value == null) return '—';
  final whole = value == value.roundToDouble();
  return '${fmtNumber(value, fraction: whole ? 0 : 1)}${metric.unit}';
}

/// 身体指标胶囊：点击打开详情，带缩放与震动反馈。
class MetricPill extends StatelessWidget {
  const MetricPill({super.key, required this.metric, required this.day});

  final Metric metric;
  final DateTime day;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final value = formatMetricValue(metric);
    return SpringPressable(
      onTap: () => openMetricOrHint(context, metric, day),
      semanticLabel: '${metric.label} $value',
      borderRadius: BorderRadius.circular(AppRadius.pill),
      pressedScale: 0.95,
      hoverScale: 1.02,
      hoverColor: t.accent.withValues(alpha: 0.05),
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm,
          vertical: AppSpacing.xs + 2,
        ),
        decoration: BoxDecoration(
          color: t.surfaceAlt.withValues(alpha: 0.72),
          borderRadius: BorderRadius.circular(AppRadius.pill),
          border: Border.all(color: t.border.withValues(alpha: 0.72)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              metric.label,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: t.textMuted),
            ),
            const SizedBox(width: AppSpacing.xs),
            Text(
              value,
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }
}

/// 总览页的完整身体指标卡。所有已同步指标都能点开，未知指标也有 AI 解析页。
const metricGridRawKeys = <String>{
  'steps',
  'sleep_hours',
  'resting_hr',
  'hrv',
  'weight_kg',
};

class BodyMetricGrid extends StatelessWidget {
  const BodyMetricGrid({
    super.key,
    required this.overview,
    this.insight,
    this.excludeKeys = const <String>{},
  });

  final Overview overview;
  final OverviewInsight? insight;
  final Set<String> excludeKeys;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final metrics = [
      for (final metric in overview.metrics)
        if (!excludeKeys.contains(metric.key)) metric,
    ];
    if (metrics.isEmpty) {
      return Text(
        '没有更多指标',
        style: Theme.of(context).textTheme.bodySmall
            ?.copyWith(color: t.textMuted),
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final columns = width >= 980
            ? 4
            : width >= 680
            ? 3
            : width >= 330
            ? 2
            : 1;
        const gap = AppSpacing.sm;
        final cardWidth = (width - gap * (columns - 1)) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final metric in metrics)
              SizedBox(
                width: cardWidth,
                child: _BodyMetricCard(
                  metric: metric,
                  day: overview.date,
                  advice: mergedAdvice(insight, overview, metric.key),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _BodyMetricCard extends StatelessWidget {
  const _BodyMetricCard({
    required this.metric,
    required this.day,
    required this.advice,
  });

  final Metric metric;
  final DateTime day;
  final String advice;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final color = _metricColor(t, metric.key);
    return ContentSurface(
      role: ContentSurfaceRole.data,
      padding: const EdgeInsets.fromLTRB(13, 11, 12, 11),
      onTap: () {
        LifeHaptics.fire(LifeHaptic.selection);
        openMetricOrHint(context, metric, day);
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SurfaceIcon(
                icon: _metricIcon(metric.key),
                size: 24,
                iconSize: 13,
                color: color,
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
              Icon(Icons.chevron_right_rounded, size: 16, color: t.textMuted),
            ],
          ),
          const SizedBox(height: 7),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Flexible(
                child: Text(
                  formatMetricValue(metric),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 21,
                    fontWeight: FontWeight.w800,
                    height: 1.05,
                    letterSpacing: 0,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Container(height: 1, color: t.border.withValues(alpha: 0.34)),
          const SizedBox(height: 7),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: Icon(Icons.auto_awesome_rounded, size: 12, color: color),
              ),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  advice,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: t.textMuted,
                    fontSize: 10.5,
                    height: 1.35,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

IconData _metricIcon(String key) => switch (key) {
  'steps' => Icons.directions_walk_rounded,
  'active_kcal' => Icons.local_fire_department_rounded,
  'exercise_min' => Icons.timer_rounded,
  'resting_hr' || 'avg_hr' || 'heart_rate' => Icons.favorite_rounded,
  'hrv' => Icons.monitor_heart_rounded,
  'weight_kg' => Icons.monitor_weight_rounded,
  'sleep_hours' => Icons.bedtime_rounded,
  'distance_km' => Icons.route_rounded,
  'flights' => Icons.stairs_rounded,
  'stand_hours' => Icons.accessibility_new_rounded,
  _ => Icons.insights_rounded,
};

Color _metricColor(AppTokens t, String key) => switch (key) {
  'active_kcal' || 'exercise_min' => t.amber,
  'resting_hr' || 'avg_hr' || 'heart_rate' => t.info,
  'hrv' => t.amber,
  'sleep_hours' => t.info,
  'steps' || 'distance_km' => t.accent,
  _ => t.textMuted,
};

/// 单项指标网格：移动端 2 列，宽屏自动扩展为 3–5 列。
class MetricGrid extends StatelessWidget {
  const MetricGrid({
    super.key,
    required this.overview,
    this.trends = const [],
    this.insight,
    this.onEdit,
    this.showVitals = false,
  });

  final Overview overview;
  final List<Overview> trends;
  final OverviewInsight? insight;

  /// 长按某张卡时回调卡片 id；具体改哪个字段由页面决定。
  final ValueChanged<String>? onEdit;

  /// 概览页只留三张卡（心率 / 压力 / 睡眠）；步数、摄入、锻炼都收进
  /// 今日能量卡。详情页仍然显示完整 8 项。
  final bool showVitals;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    void Function()? longPressFor(String id) =>
        onEdit == null ? null : () => onEdit!(id);
    String adviceFor(String id) => mergedAdvice(insight, overview, id);
    final cards = <_GridMetric>[
      _GridMetric(
        id: 'steps',
        label: '步数',
        unit: '步',
        icon: Icons.directions_walk_rounded,
        color: t.accent,
        value: _metricValue(overview, 'steps'),
        format: (value) => fmtNumber(value),
        series: [for (final day in trends) _metricValue(day, 'steps')],
        advice: adviceFor('steps'),
        onTap: (fromRect) => openMetricDetail(
          context,
          MetricKind.steps,
          day: overview.date,
          initialValue: _metricValue(overview, 'steps'),
          fromRect: fromRect,
        ),
        onLongPress: longPressFor('steps'),
      ),
      _GridMetric(
        id: 'burned',
        label: '总消耗',
        unit: 'kcal',
        icon: Icons.local_fire_department_rounded,
        color: t.amber,
        value: overview.energy.burned,
        format: fmtKcal,
        series: [for (final day in trends) day.energy.burned],
        advice: adviceFor('burned'),
        onTap: (fromRect) => openMetricDetail(
          context,
          MetricKind.burned,
          day: overview.date,
          initialValue: overview.energy.burned,
          fromRect: fromRect,
        ),
        onLongPress: longPressFor('burned'),
      ),
      _GridMetric(
        id: 'intake',
        label: '饮食摄入',
        unit: 'kcal',
        icon: Icons.restaurant_rounded,
        color: t.accent,
        value: overview.energy.intake,
        format: fmtKcal,
        series: [for (final day in trends) day.energy.intake],
        advice: adviceFor('intake'),
        onTap: (fromRect) => openMetricDetail(
          context,
          MetricKind.intake,
          day: overview.date,
          initialValue: overview.energy.intake,
          fromRect: fromRect,
        ),
        onLongPress: longPressFor('intake'),
      ),
      _GridMetric(
        id: 'water',
        label: '饮水',
        unit: 'L',
        icon: Icons.water_drop_rounded,
        color: t.info,
        value: overview.waterMl.toDouble(),
        format: (value) => fmtNumber(value / 1000, fraction: 1),
        series: [for (final day in trends) day.waterMl.toDouble()],
        advice: adviceFor('water'),
        onTap: (fromRect) => openMetricDetail(
          context,
          MetricKind.water,
          day: overview.date,
          initialValue: overview.waterMl.toDouble(),
          fromRect: fromRect,
        ),
        onLongPress: longPressFor('water'),
      ),
      _GridMetric(
        id: 'sleep',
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
        advice: adviceFor('sleep'),
        onTap: (fromRect) => openMetricDetail(
          context,
          MetricKind.sleep,
          day: overview.date,
          initialValue:
              overview.sleep.hours ?? _metricValue(overview, 'sleep_hours'),
          fromRect: fromRect,
        ),
        onLongPress: longPressFor('sleep'),
      ),
      _GridMetric(
        id: 'resting_hr',
        label: '静息心率',
        unit: 'bpm',
        icon: Icons.favorite_rounded,
        color: t.info,
        value:
            _metricValue(overview, 'resting_hr') ??
            overview.vitals.resting?.value,
        format: (value) => fmtNumber(value),
        series: [for (final day in trends) _metricValue(day, 'resting_hr')],
        advice: adviceFor('resting_hr'),
        caption: _metricValue(overview, 'resting_hr') != null
            ? null
            : overview.vitals.resting == null
            ? '今日暂无静息心率'
            : _vitalCaption(overview.vitals.resting!),
        onTap: (fromRect) => openMetricDetail(
          context,
          MetricKind.restingHr,
          day: overview.date,
          initialValue:
              _metricValue(overview, 'resting_hr') ??
              overview.vitals.resting?.value,
          fromRect: fromRect,
        ),
        onLongPress: longPressFor('resting_hr'),
      ),
      _GridMetric(
        id: 'hrv',
        label: 'HRV',
        unit: 'ms',
        icon: Icons.monitor_heart_rounded,
        color: t.amber,
        value: _metricValue(overview, 'hrv'),
        format: (value) => fmtNumber(value),
        series: [for (final day in trends) _metricValue(day, 'hrv')],
        advice: adviceFor('hrv'),
        onTap: (fromRect) => openMetricDetail(
          context,
          MetricKind.hrv,
          day: overview.date,
          initialValue: _metricValue(overview, 'hrv'),
          fromRect: fromRect,
        ),
        onLongPress: longPressFor('hrv'),
      ),
      _GridMetric(
        id: 'weight',
        label: '体重',
        unit: 'kg',
        icon: Icons.monitor_weight_rounded,
        color: t.text,
        value: _metricValue(overview, 'weight_kg'),
        format: (value) => fmtNumber(value, fraction: 1),
        series: [for (final day in trends) _metricValue(day, 'weight_kg')],
        advice: adviceFor('weight_kg'),
        onTap: (fromRect) => openMetricDetail(
          context,
          MetricKind.weight,
          day: overview.date,
          initialValue: _metricValue(overview, 'weight_kg'),
          fromRect: fromRect,
        ),
        onLongPress: longPressFor('weight'),
      ),
    ];

    final byId = {for (final card in cards) card.id: card};
    final visible = showVitals
        ? <_GridMetric>[
            _heartRateCard(context),
            _stressCard(context),
            byId['sleep']!,
          ]
        : cards;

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
            for (final card in visible)
              SizedBox(
                width: cardWidth,
                child: _MetricCard(metric: card),
              ),
          ],
        );
      },
    );
  }

  /// 日平均心率：值来自服务端的 avg_hr 日汇总，不会被本机瞬时样本覆盖。
  _GridMetric _heartRateCard(BuildContext context) {
    final t = context.tokens;
    final sample = overview.vitals.hr;
    final value = overview.metricValue('avg_hr') ?? sample?.value;
    return _GridMetric(
      id: 'hr',
      label: '平均心率',
      unit: 'bpm',
      icon: Icons.favorite_rounded,
      color: t.danger,
      value: value,
      format: (value) => fmtNumber(value),
      series: [for (final day in trends) day.metricValue('avg_hr')],
      advice: mergedAdvice(insight, overview, 'hr'),
      caption: sample == null
          ? value == null
                ? '今日与近期都没有心率'
                : '${overview.isToday ? '今日' : '当日'}平均'
          : _averageVitalCaption(sample, overview.isToday),
      onTap: (_) => openGenericMetricAdvice(
        context,
        Metric(key: 'avg_hr', label: '平均心率', value: value, unit: 'bpm'),
        day: overview.date,
      ),
      onLongPress: onEdit == null ? null : () => onEdit!('hr'),
    );
  }

  String _averageVitalCaption(VitalSample sample, bool isToday) {
    final source = sample.source?.trim();
    final prefix = source == null || source.isEmpty ? '' : '$source · ';
    final day = sample.day;
    final now = DateTime.now();
    final sameDay =
        day != null &&
        day.year == now.year &&
        day.month == now.month &&
        day.day == now.day;
    if (day != null && !sameDay) {
      return '$prefix${day.month}-${day.day.toString().padLeft(2, '0')} 的平均';
    }
    return '$prefix${isToday ? '今日平均' : '当日平均'}';
  }

  /// 压力：把 HRV 相对个人基线的偏离折算成 0-100 分和中文评级。
  _GridMetric _stressCard(BuildContext context) {
    final t = context.tokens;
    final stress = overview.vitals.stress;
    final score = stress?.score.toDouble();
    final color = score == null
        ? t.textMuted
        : score >= 75
        ? t.danger
        : score >= 60
        ? t.amber
        : t.info;
    final hrv = overview.vitals.hrv;
    return _GridMetric(
      id: 'stress',
      label: '压力',
      unit: stress?.label ?? '',
      icon: Icons.psychology_alt_rounded,
      color: color,
      value: score,
      format: (value) => fmtNumber(value),
      series: const [],
      advice: mergedAdvice(insight, overview, 'stress'),
      caption: stress == null
          ? 'HRV 数据不足，暂不评估'
          : hrv == null
          ? null
          : 'HRV ${fmtNumber(hrv.value)} ms',
      onLongPress: onEdit == null ? null : () => onEdit!('stress'),
    );
  }

  String _vitalTime(DateTime? at) {
    if (at == null) return '—';
    final now = DateTime.now();
    final hh = at.hour.toString().padLeft(2, '0');
    final mm = at.minute.toString().padLeft(2, '0');
    final sameDay =
        at.year == now.year && at.month == now.month && at.day == now.day;
    return sameDay
        ? '$hh:$mm'
        : '${at.month}-${at.day.toString().padLeft(2, '0')} $hh:$mm';
  }

  /// 生命体征脚注：先报数据日，再报写入时刻，避免把补录的昨天当成实时值。
  String _vitalCaption(VitalSample sample) {
    final day = sample.day;
    final at = sample.at;
    final source = sample.source?.trim();
    final prefix = source == null || source.isEmpty ? '' : '$source · ';
    final now = DateTime.now();
    final sameDay =
        day != null &&
        day.year == now.year &&
        day.month == now.month &&
        day.day == now.day;
    if (day != null && !sameDay) {
      return '$prefix${day.month}-${day.day.toString().padLeft(2, '0')} 的数据';
    }
    return at == null ? '$prefix手动修正' : '$prefix更新于 ${_vitalTime(at)}';
  }
}

class _GridMetric {
  const _GridMetric({
    required this.id,
    required this.label,
    required this.unit,
    required this.icon,
    required this.color,
    required this.value,
    required this.format,
    required this.series,
    required this.advice,
    this.caption,
    this.onTap,
    this.onLongPress,
  });

  final String id;
  final String label;
  final String unit;
  final IconData icon;
  final Color color;
  final double? value;
  final String Function(double value) format;
  final List<double?> series;
  final String advice;

  /// 没有趋势线时，卡片底部显示的一句话（例如"更新于 20:11"）。
  final String? caption;
  final ValueChanged<Rect?>? onTap;
  final VoidCallback? onLongPress;
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({required this.metric});

  final _GridMetric metric;

  Rect? _globalRect(BuildContext context) {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final hasTrend = metric.series.whereType<double>().length >= 2;
    final onTap = metric.onTap;
    return Builder(
      builder: (cardContext) => ContentSurface(
        role: ContentSurfaceRole.data,
        padding: const EdgeInsets.fromLTRB(13, 11, 13, 10),
        onTap: onTap == null ? null : () => onTap(_globalRect(cardContext)),
        onLongPress: metric.onLongPress,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                SurfaceIcon(
                  icon: metric.icon,
                  size: 24,
                  iconSize: 13,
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
            const SizedBox(height: 7),
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Flexible(
                  child: Text(
                    metric.value == null ? '—' : metric.format(metric.value!),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 25,
                      fontWeight: FontWeight.w800,
                      height: 1.05,
                      letterSpacing: 0,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                if (metric.unit.isNotEmpty) ...[
                  const SizedBox(width: 4),
                  Text(
                    metric.unit,
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: t.textMuted, fontSize: 10),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 7),
            SizedBox(
              height: 24,
              width: double.infinity,
              child: metric.caption != null
                  ? Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        metric.caption!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(color: t.textMuted, fontSize: 10),
                      ),
                    )
                  : hasTrend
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
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(color: t.textMuted, fontSize: 10),
                      ),
                    ),
            ),
            const SizedBox(height: 6),
            Container(height: 1, color: t.border.withValues(alpha: 0.34)),
            const SizedBox(height: 7),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: Icon(
                    Icons.auto_awesome_rounded,
                    size: 12,
                    color: metric.color,
                  ),
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    metric.advice,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: t.textMuted,
                      fontSize: 10.5,
                      height: 1.35,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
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
    Offset? first;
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
        first ??= point;
      } else {
        path.lineTo(point.dx, point.dy);
      }
      last = point;
    }
    if (first != null && last != null) {
      final area = Path.from(path)
        ..lineTo(last.dx, size.height)
        ..lineTo(first.dx, size.height)
        ..close();
      canvas.drawPath(
        area,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [color.withValues(alpha: 0.16), color.withValues(alpha: 0)],
          ).createShader(Offset.zero & size),
      );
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

double? _metricValue(Overview overview, String key) =>
    overview.metricValue(key);
