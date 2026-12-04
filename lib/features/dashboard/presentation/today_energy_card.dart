import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/ui/format.dart';
import '../../../core/ui/liquid_glass.dart';
import '../domain/overview.dart';
import 'overview_advice.dart';

/// 概览页顶部的「今日能量」主卡。
///
/// 左侧回答「今天吃了多少」，右侧圆环统计包含基础代谢的总消耗；
/// 下方拆开基础代谢、锻炼和步数，AI 建议只占一条安静注脚。
class TodayEnergyCard extends StatelessWidget {
  const TodayEnergyCard({
    super.key,
    required this.overview,
    this.insight,
    this.onEdit,
    this.onEditProfile,
  });

  final Overview overview;
  final OverviewInsight? insight;
  final VoidCallback? onEdit;
  final VoidCallback? onEditProfile;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final energy = overview.energy;
    final burned = energy.burned;
    final activityBurned = energy.activityBurnKcal > 0
        ? energy.activityBurnKcal
        : energy.workoutBurned;
    final burnTarget = (energy.burnTargetKcal ?? 500).toDouble();
    final burnPct = burnTarget <= 0
        ? 0.0
        : (burned / burnTarget).clamp(0.0, 1.0);
    final intake = energy.intake;
    final intakeTarget = energy.targetKcal;
    final intakePct = (intakeTarget == null || intakeTarget <= 0)
        ? null
        : (intake / intakeTarget).clamp(0.0, 1.0);
    final waterTarget = energy.waterTargetMl;
    final water = overview.waterMl.toDouble();
    final waterPct = (waterTarget == null || waterTarget <= 0)
        ? null
        : (water / waterTarget).clamp(0.0, 1.0);
    final overBudget =
        intake > 0 && activityBurned > 0 && intake > activityBurned;
    final adviceText = mergedAdvice(insight, overview, 'energy');
    final tone = overBudget ? t.danger : t.accent;
    final title = overview.isToday ? '今日能量' : '当日能量';
    final weekday = const [
      '一',
      '二',
      '三',
      '四',
      '五',
      '六',
      '日',
    ][overview.date.weekday - 1];
    final dateLine = [
      if (overview.isToday) '今天',
      '${overview.date.month}月${overview.date.day}日',
      '周$weekday',
    ].join(' · ');

    return ContentSurface(
      role: ContentSurfaceRole.hero,
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      onTap: onEdit == null
          ? null
          : () {
              HapticFeedback.selectionClick();
              onEdit!();
            },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              SurfaceIcon(
                icon: Icons.bolt_rounded,
                size: 34,
                iconSize: 19,
                color: t.amber,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        height: 1.2,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      dateLine,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: t.textMuted, fontSize: 11),
                    ),
                  ],
                ),
              ),
              if (onEdit != null)
                IconButton(
                  onPressed: () {
                    HapticFeedback.selectionClick();
                    onEdit!();
                  },
                  icon: const Icon(Icons.tune_rounded, size: 18),
                  tooltip: '修正今天的记录',
                  visualDensity: VisualDensity.compact,
                  color: t.textMuted,
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: _IntakeBlock(
                  intake: intake,
                  target: intakeTarget,
                  percent: intakePct,
                  burned: activityBurned,
                  overBudget: overBudget,
                  tone: tone,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _BurnRing(
                    percent: burnPct,
                    burned: burned,
                    target: burnTarget,
                    color: overBudget ? t.danger : t.amber,
                  ),
                  if (overBudget) ...[
                    const SizedBox(height: 6),
                    Text(
                      '今天吃得偏多',
                      style: TextStyle(
                        color: t.danger,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0,
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Container(height: 1, color: t.border.withValues(alpha: 0.36)),
          const SizedBox(height: AppSpacing.sm),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _MiniStat(
                  label: '基础代谢',
                  value: energy.bmr == null ? '待补全' : fmtNumber(energy.bmr!),
                  unit: energy.bmr == null ? '' : 'kcal',
                  detail: energy.bmr == null ? '点此填写身体资料' : '全天静息消耗',
                  percent: energy.bmr == null ? 0 : 1,
                  color: t.info,
                  onTap: onEditProfile,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: _MiniStat(
                  label: '锻炼',
                  value: fmtNumber(energy.exerciseBurnKcal),
                  unit: 'kcal',
                  detail: energy.exerciseMinutes > 0
                      ? '${fmtNumber(energy.exerciseMinutes)} 分钟'
                      : '暂无锻炼',
                  percent: burned <= 0 ? 0 : energy.exerciseBurnKcal / burned,
                  color: t.amber,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: _MiniStat(
                  label: '步数',
                  value: fmtNumber(energy.stepsBurnKcal),
                  unit: 'kcal',
                  detail: energy.steps > 0
                      ? '${fmtNumber(energy.steps)} 步'
                      : '暂无步数',
                  percent: burned <= 0 ? 0 : energy.stepsBurnKcal / burned,
                  color: t.accent,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _MiniStat(
                  label: '摄入',
                  value: fmtNumber(intake),
                  unit: intakeTarget == null
                      ? 'kcal'
                      : '/ ${fmtNumber(intakeTarget)}',
                  percent: intakePct ?? 0,
                  color: t.accent,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: _MiniStat(
                  label: '饮水',
                  value: fmtNumber(water / 1000, fraction: 1),
                  unit: waterTarget == null
                      ? 'L'
                      : '/ ${fmtNumber(waterTarget / 1000, fraction: 1)}',
                  percent: waterPct ?? 0,
                  color: t.info,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: _MiniStat(
                  label: '总消耗',
                  value: fmtNumber(burned),
                  unit: '/ ${fmtNumber(burnTarget)}',
                  detail: '含基础代谢',
                  percent: burnPct,
                  color: overBudget ? t.danger : t.amber,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          _AdviceRow(text: adviceText, tone: tone),
        ],
      ),
    );
  }
}

class _IntakeBlock extends StatelessWidget {
  const _IntakeBlock({
    required this.intake,
    required this.target,
    required this.percent,
    required this.burned,
    required this.overBudget,
    required this.tone,
  });

  final double intake;
  final double? target;
  final double? percent;
  final double burned;
  final bool overBudget;
  final Color tone;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '今日摄入',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: t.textMuted,
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 3),
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Flexible(
              child: Text(
                fmtNumber(intake),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 32,
                  height: 1,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ),
            const SizedBox(width: 4),
            Text(
              'kcal',
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: t.textMuted, fontSize: 10.5),
            ),
          ],
        ),
        const SizedBox(height: 5),
        Text(
          target == null
              ? '还没有设置每日目标'
              : '目标 ${fmtNumber(target!)} · ${((percent ?? 0) * 100).round()}%',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: t.textMuted, fontSize: 10.5),
        ),
        if (intake > 0 && burned > 0) ...[
          const SizedBox(height: 7),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: tone.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(AppRadius.pill),
              border: Border.all(color: tone.withValues(alpha: 0.18)),
            ),
            child: Text(
              '${fmtNumber(intake)} ${overBudget ? '>' : '<'} ${fmtNumber(burned)}',
              maxLines: 1,
              style: TextStyle(
                color: tone,
                fontSize: 11,
                fontWeight: FontWeight.w700,
                height: 1.2,
                letterSpacing: 0,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _BurnRing extends StatelessWidget {
  const _BurnRing({
    required this.percent,
    required this.burned,
    required this.target,
    required this.color,
  });

  final double percent;
  final double burned;
  final double target;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return SizedBox.square(
      dimension: 108,
      child: CustomPaint(
        painter: _RingPainter(
          progress: percent,
          track: t.border.withValues(alpha: 0.32),
          color: color,
        ),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${(percent * 100).round()}%',
                style: const TextStyle(
                  fontSize: 21,
                  height: 1,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(height: 3),
              Text('消耗目标', style: TextStyle(color: t.textMuted, fontSize: 9.5)),
              const SizedBox(height: 1),
              Text(
                '${fmtNumber(burned)}/${fmtNumber(target)}',
                style: TextStyle(
                  color: t.textMuted,
                  fontSize: 9,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({
    required this.label,
    required this.value,
    required this.unit,
    required this.percent,
    required this.color,
    this.detail,
    this.onTap,
  });

  final String label;
  final String value;
  final String unit;
  final double percent;
  final Color color;
  final String? detail;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: t.textMuted,
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 2),
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Flexible(
              child: Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 14,
                  height: 1.1,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ),
            const SizedBox(width: 2),
            Flexible(
              child: Text(
                unit,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: t.textMuted, fontSize: 9.5),
              ),
            ),
          ],
        ),
        const SizedBox(height: 5),
        ClipRRect(
          borderRadius: BorderRadius.circular(2),
          child: LinearProgressIndicator(
            value: percent.clamp(0.0, 1.0),
            minHeight: 3.5,
            backgroundColor: t.border.withValues(alpha: 0.26),
            valueColor: AlwaysStoppedAnimation<Color>(color),
          ),
        ),
        if (detail != null) ...[
          const SizedBox(height: 3),
          Text(
            detail!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: onTap == null ? t.textMuted : color,
              fontSize: 9,
              fontWeight: onTap == null ? FontWeight.w500 : FontWeight.w600,
            ),
          ),
        ],
      ],
    );
    if (onTap == null) return content;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: content,
    );
  }
}

class _AdviceRow extends StatelessWidget {
  const _AdviceRow({required this.text, required this.tone});

  final String text;
  final Color tone;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: tone.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(AppRadius.sm),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.auto_awesome_rounded, size: 14, color: tone),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                color: t.textMuted,
                fontSize: 11,
                height: 1.4,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter({
    required this.progress,
    required this.track,
    required this.color,
  });

  final double progress;
  final Color track;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = math.min(size.width, size.height) / 2 - 5;
    const stroke = 8.0;
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..color = track,
    );
    if (progress <= 0) return;
    final rect = Rect.fromCircle(center: center, radius: radius);
    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..shader = SweepGradient(
        startAngle: 0,
        endAngle: math.pi * 2,
        colors: [color.withValues(alpha: 0.45), color],
        transform: const GradientRotation(-math.pi / 2),
      ).createShader(rect);
    canvas.drawArc(
      rect,
      -math.pi / 2,
      math.pi * 2 * progress.clamp(0.0, 1.0),
      false,
      arc,
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.progress != progress || old.color != color || old.track != track;
}
