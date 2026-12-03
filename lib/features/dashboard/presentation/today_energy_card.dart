import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/ui/format.dart';
import '../../../core/ui/liquid_glass.dart';
import '../domain/overview.dart';

/// 概览页顶部的「今日能量」大卡。
///
/// 圆环走的是运动消耗对目标的进度；圆环中间放"摄入 vs 消耗"的比较和一句
/// 中文建议，下面再补一条线性消耗进度条与摄入 / 饮水两行。
class TodayEnergyCard extends StatelessWidget {
  const TodayEnergyCard({super.key, required this.overview, this.onEdit});

  final Overview overview;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final energy = overview.energy;
    final burned = energy.burned;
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

    final overBudget = intake > 0 && burned > 0 && intake > burned;
    final adviceTone = overview.advice?.tone ?? 'info';
    final dangerTone = adviceTone == 'danger';
    final dated = overview.isToday ? '今天' : '';
    final weekday = const [
      '一',
      '二',
      '三',
      '四',
      '五',
      '六',
      '日',
    ][overview.date.weekday - 1];
    final dateLine =
        '$dated${dated.isEmpty ? '' : ' · '}${overview.date.month}月${overview.date.day}日 星期$weekday';

    return ContentSurface(
      padding: const EdgeInsets.fromLTRB(16, 15, 16, 14),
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
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Today',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      dateLine,
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: t.textMuted),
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
          const SizedBox(height: 12),
          Center(
            child: SizedBox(
              width: 182,
              height: 182,
              child: CustomPaint(
                painter: _BurnRingPainter(
                  progress: burnPct,
                  track: t.border.withValues(alpha: 0.35),
                  color: dangerTone ? t.danger : t.amber,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Center(
                    child: _RingCenter(
                      intake: intake,
                      burned: burned,
                      burnTarget: burnTarget,
                      burnPct: burnPct,
                      overBudget: overBudget,
                      adviceText: overview.advice?.text,
                      adviceTone: adviceTone,
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          _ProgressRow(
            label: '运动消耗',
            value: '${fmtNumber(burned)} / ${fmtNumber(burnTarget)} kcal',
            percentLabel: '${(burnPct * 100).round()}%',
            percent: burnPct,
            color: dangerTone ? t.danger : t.amber,
          ),
          const SizedBox(height: 10),
          _ProgressRow(
            label: '摄入',
            value: intakeTarget == null
                ? '${fmtNumber(intake)} / 未设置 kcal'
                : '${fmtNumber(intake)} / ${fmtNumber(intakeTarget)} kcal',
            percentLabel: intakePct == null
                ? '—'
                : '${(intakePct * 100).round()}%',
            percent: intakePct ?? 0,
            color: t.accent,
          ),
          const SizedBox(height: 10),
          _ProgressRow(
            label: '饮水',
            value:
                '${fmtNumber(water / 1000, fraction: 1)} / ${waterTarget == null ? '—' : fmtNumber(waterTarget / 1000, fraction: 1)} L',
            percentLabel: waterPct == null
                ? '—'
                : '${(waterPct * 100).round()}%',
            percent: waterPct ?? 0,
            color: t.info,
          ),
        ],
      ),
    );
  }
}

class _RingCenter extends StatelessWidget {
  const _RingCenter({
    required this.intake,
    required this.burned,
    required this.burnTarget,
    required this.burnPct,
    required this.overBudget,
    required this.adviceText,
    required this.adviceTone,
  });

  final double intake;
  final double burned;
  final double burnTarget;
  final double burnPct;
  final bool overBudget;
  final String? adviceText;
  final String adviceTone;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final bigStyle = Theme.of(context).textTheme.titleLarge?.copyWith(
      fontSize: 25,
      fontWeight: FontWeight.w700,
      height: 1.05,
      letterSpacing: 0,
    );
    final captionStyle = Theme.of(context).textTheme.bodySmall
        ?.copyWith(color: t.textMuted, fontSize: 11);
    final adviceColor = _adviceColor(t, adviceTone);
    final adviceStyle = Theme.of(context).textTheme.bodySmall?.copyWith(
      color: adviceColor,
      fontSize: 10.5,
      height: 1.25,
      fontWeight: FontWeight.w600,
    );

    if (intake > 0 && burned > 0) {
      final sign = overBudget ? '>' : '<';
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              '${fmtNumber(intake)} $sign ${fmtNumber(burned)}',
              maxLines: 1,
              style: bigStyle,
            ),
          ),
          const SizedBox(height: 2),
          Text('摄入 $sign 消耗', style: captionStyle),
          const SizedBox(height: 6),
          Text(
            adviceText ?? (overBudget ? '摄入暂时高于运动消耗' : '摄入没有超过运动消耗'),
            maxLines: 2,
            textAlign: TextAlign.center,
            overflow: TextOverflow.ellipsis,
            style: adviceStyle,
          ),
        ],
      );
    }

    if (intake > 0) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(fmtNumber(intake), style: bigStyle),
          const SizedBox(height: 2),
          Text('kcal · 摄入', style: captionStyle),
          const SizedBox(height: 6),
          Text(
            adviceText ?? '还没有运动消耗记录',
            maxLines: 2,
            textAlign: TextAlign.center,
            overflow: TextOverflow.ellipsis,
            style: adviceStyle,
          ),
        ],
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(fmtNumber(burned), style: bigStyle),
        const SizedBox(height: 2),
        Text('kcal · 运动消耗', style: captionStyle),
        const SizedBox(height: 6),
        Text(
          adviceText ??
              '目标 ${fmtNumber(burnTarget)} kcal · ${(burnPct * 100).round()}%',
          maxLines: 2,
          textAlign: TextAlign.center,
          overflow: TextOverflow.ellipsis,
          style: adviceText == null ? captionStyle : adviceStyle,
        ),
      ],
    );
  }
}

Color _adviceColor(AppTokens tokens, String tone) {
  return switch (tone) {
    'danger' => tokens.danger,
    'warn' => tokens.amber,
    'good' => tokens.info,
    _ => tokens.textMuted,
  };
}

class _ProgressRow extends StatelessWidget {
  const _ProgressRow({
    required this.label,
    required this.value,
    required this.percentLabel,
    required this.percent,
    required this.color,
  });

  final String label;
  final String value;
  final String percentLabel;
  final double percent;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(
              label,
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(fontWeight: FontWeight.w600, fontSize: 12.5),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                value,
                textAlign: TextAlign.right,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: t.textMuted, fontSize: 11.5),
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              width: 38,
              child: Text(
                percentLabel,
                textAlign: TextAlign.right,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: t.textMuted,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 5),
        ClipRRect(
          borderRadius: const BorderRadius.all(Radius.circular(3)),
          child: LinearProgressIndicator(
            value: percent.clamp(0.0, 1.0),
            minHeight: 5,
            backgroundColor: t.border.withValues(alpha: 0.28),
            valueColor: AlwaysStoppedAnimation<Color>(color),
          ),
        ),
      ],
    );
  }
}

class _BurnRingPainter extends CustomPainter {
  const _BurnRingPainter({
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
    final stroke = 9.0;
    final trackPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..color = track;
    canvas.drawCircle(center, radius, trackPaint);

    if (progress <= 0) return;
    final rect = Rect.fromCircle(center: center, radius: radius);
    final arcPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..shader = SweepGradient(
        startAngle: 0,
        endAngle: math.pi * 2,
        colors: [color.withValues(alpha: 0.55), color],
        transform: const GradientRotation(-math.pi / 2),
      ).createShader(rect);
    canvas.drawArc(
      rect,
      -math.pi / 2,
      math.pi * 2 * progress.clamp(0.0, 1.0),
      false,
      arcPaint,
    );
  }

  @override
  bool shouldRepaint(_BurnRingPainter old) =>
      old.progress != progress || old.color != color || old.track != track;
}
