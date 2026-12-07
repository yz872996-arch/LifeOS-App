import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_failure.dart';
import '../../../core/auth/token_store.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/detail_scaffold.dart';
import '../../../core/ui/format.dart';
import '../../../core/ui/life_detail_route.dart';
import '../../../core/ui/liquid_glass.dart';
import '../../../core/ui/motion.dart';
import '../../auth/data/auth_repository.dart';
import '../../auth/application/session.dart';
import '../../settings/application/ai_consent.dart';
import '../domain/overview.dart';

@immutable
class GenericMetricRequest {
  const GenericMetricRequest({
    required this.key,
    required this.label,
    required this.unit,
    required this.day,
  });

  final String key;
  final String label;
  final String unit;
  final DateTime day;

  @override
  bool operator ==(Object other) =>
      other is GenericMetricRequest && other.key == key && other.day == day;

  @override
  int get hashCode => Object.hash(key, day);
}

final genericMetricInsightProvider = FutureProvider.autoDispose
    .family<String?, GenericMetricRequest>((ref, request) async {
      if (!ref.watch(aiConsentProvider)) return null;
      ref.watch(accountScopeProvider);
      try {
        final json = await ref
            .read(apiClientProvider)
            .postJson(
              '/api/v1/insight',
              data: {
                'metric': request.label,
                'metric_key': request.key,
                'unit': request.unit,
                'day': fmtIsoDay(request.day),
                'points': const [],
              },
              receiveTimeout: const Duration(seconds: 11),
            );
        if (json['ok'] != true) return null;
        final summary = (json['summary'] ?? '').toString().trim();
        final advice = (json['advice'] ?? '').toString().trim();
        final value = [
          summary,
          advice,
        ].where((part) => part.isNotEmpty).join('\n');
        return value.isEmpty ? null : value;
      } on ApiFailure catch (failure) {
        if (failure.isUnauthorized) {
          await reportUnauthorized(ref, failure);
        }
        return null;
      } catch (_) {
        return null;
      }
    });

Future<void> openGenericMetricAdvice(
  BuildContext context,
  Metric metric, {
  required DateTime day,
}) {
  unawaited(LifeHaptics.fire(LifeHaptic.impact));
  return Navigator.of(context, rootNavigator: true).push(
    lifeDetailRouteForPlatform<void>(
      context: context,
      debugLabel: 'generic-metric-${metric.key}',
      builder: (_) => GenericMetricDetailScreen(metric: metric, day: day),
    ),
  );
}

class GenericMetricDetailScreen extends ConsumerWidget {
  const GenericMetricDetailScreen({
    super.key,
    required this.metric,
    required this.day,
  });

  final Metric metric;
  final DateTime day;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final request = GenericMetricRequest(
      key: metric.key,
      label: metric.label,
      unit: metric.unit,
      day: DateTime(day.year, day.month, day.day),
    );
    final insight = ref.watch(genericMetricInsightProvider(request));
    final local = _localAdvice(metric);

    return DetailScaffold(
      title: metric.label,
      subtitle: _dayLabel(request.day),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.page,
          AppSpacing.xs,
          AppSpacing.page,
          AppSpacing.xl,
        ),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ScrollReveal(
                    order: 0,
                    child: ContentSurface(
                      role: ContentSurfaceRole.hero,
                      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
                      child: Row(
                        children: [
                          SurfaceIcon(
                            icon: Icons.monitor_heart_rounded,
                            size: 38,
                            iconSize: 19,
                            color: t.info,
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  metric.label,
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(color: t.textMuted),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  _formatMetricValue(metric),
                                  style: const TextStyle(
                                    fontSize: 32,
                                    height: 1.05,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0,
                                    fontFeatures: [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  ScrollReveal(
                    order: 1,
                    child: ContentSurface(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                      child: insight.when(
                        loading: () => _AdviceBody(
                          title: 'AI 正在结合历史数据分析',
                          text: local,
                          busy: true,
                        ),
                        error: (_, _) => _AdviceBody(
                          title: '本地建议',
                          text: local,
                          unavailable: true,
                          onRetry: () => ref.invalidate(
                            genericMetricInsightProvider(request),
                          ),
                        ),
                        data: (value) => _AdviceBody(
                          title: value == null ? '本地建议' : 'AI 解析',
                          text: value ?? local,
                          unavailable: value == null,
                          onRetry: value == null
                              ? () => ref.invalidate(
                                  genericMetricInsightProvider(request),
                                )
                              : null,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    '建议只作生活方式参考，不替代医生诊断。',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: t.textMuted.withValues(alpha: 0.82),
                      fontSize: 11,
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

class _AdviceBody extends StatelessWidget {
  const _AdviceBody({
    required this.title,
    required this.text,
    this.busy = false,
    this.unavailable = false,
    this.onRetry,
  });

  final String title;
  final String text;
  final bool busy;
  final bool unavailable;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            if (busy)
              LifeLoader(size: 14, strokeWidth: 2, color: t.info)
            else
              Icon(Icons.auto_awesome_rounded, size: 16, color: t.info),
            const SizedBox(width: AppSpacing.xs),
            Expanded(
              child: Text(
                title,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: t.info, fontWeight: FontWeight.w700),
              ),
            ),
            if (onRetry != null)
              TextButton(
                onPressed: onRetry,
                style: TextButton.styleFrom(
                  minimumSize: Size.zero,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Text('重试', style: TextStyle(fontSize: 12)),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          text,
          style: Theme.of(context).textTheme.bodyMedium
              ?.copyWith(height: 1.55, fontWeight: FontWeight.w600),
        ),
        if (unavailable) ...[
          const SizedBox(height: AppSpacing.xs),
          Text(
            '云端分析暂时不可用，已先显示本地结论。',
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: t.textMuted, fontSize: 11),
          ),
        ],
      ],
    );
  }
}

String _localAdvice(Metric metric) {
  if (metric.value == null) {
    return '这项指标还没有拿到有效数据，先确认设备授权和同步状态。';
  }
  return '这项指标已经记录。继续在同一时间测量，观察一周趋势比单次数值更有意义。';
}

String _formatMetricValue(Metric metric) {
  final value = metric.value;
  if (value == null) return '—';
  final whole = value == value.roundToDouble();
  return '${fmtNumber(value, fraction: whole ? 0 : 1)}${metric.unit}';
}

String _dayLabel(DateTime day) {
  final now = DateTime.now();
  if (day.year == now.year && day.month == now.month && day.day == now.day) {
    return '今天';
  }
  return '${day.month} 月 ${day.day} 日';
}
