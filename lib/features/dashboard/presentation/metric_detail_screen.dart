import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_failure.dart';
import '../../../core/auth/token_store.dart';
import '../../../core/cache/scoped_memory_cache.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/detail_scaffold.dart';
import '../../../core/ui/format.dart';
import '../../../core/ui/liquid_glass.dart';
import '../../../core/ui/motion.dart';
import '../../auth/application/session.dart';
import '../../auth/data/auth_repository.dart';
import '../../settings/application/ai_consent.dart';
import '../data/dashboard_repository.dart';
import '../domain/overview.dart';

enum MetricKind {
  intake,
  burned,
  sleep,
  water,
  spend,
  steps,
  restingHr,
  hrv,
  weight,
}

extension MetricKindX on MetricKind {
  String get label => switch (this) {
    MetricKind.intake => '摄入',
    MetricKind.burned => '运动消耗',
    MetricKind.sleep => '睡眠',
    MetricKind.water => '饮水',
    MetricKind.spend => '支出',
    MetricKind.steps => '步数',
    MetricKind.restingHr => '静息心率',
    MetricKind.hrv => 'HRV',
    MetricKind.weight => '体重',
  };

  String get unit => switch (this) {
    MetricKind.intake || MetricKind.burned => 'kcal',
    MetricKind.sleep => '小时',
    MetricKind.water => 'ml',
    MetricKind.spend => '元',
    MetricKind.steps => '步',
    MetricKind.restingHr => 'bpm',
    MetricKind.hrv => 'ms',
    MetricKind.weight => 'kg',
  };

  String get metricKey => switch (this) {
    MetricKind.intake => 'intake',
    MetricKind.burned => 'burned',
    MetricKind.sleep => 'sleep',
    MetricKind.water => 'water',
    MetricKind.spend => 'spend',
    MetricKind.steps => 'steps',
    MetricKind.restingHr => 'resting_hr',
    MetricKind.hrv => 'hrv',
    MetricKind.weight => 'weight_kg',
  };

  IconData get icon => switch (this) {
    MetricKind.intake => Icons.restaurant_rounded,
    MetricKind.burned => Icons.local_fire_department_rounded,
    MetricKind.sleep => Icons.bedtime_rounded,
    MetricKind.water => Icons.water_drop_rounded,
    MetricKind.spend => Icons.payments_rounded,
    MetricKind.steps => Icons.directions_walk_rounded,
    MetricKind.restingHr => Icons.favorite_rounded,
    MetricKind.hrv => Icons.monitor_heart_rounded,
    MetricKind.weight => Icons.monitor_weight_rounded,
  };

  Color color(AppTokens t) => switch (this) {
    MetricKind.intake => t.accent,
    MetricKind.burned => t.amber,
    MetricKind.sleep => t.info,
    MetricKind.water => t.info,
    MetricKind.spend => t.text,
    MetricKind.steps => t.accent,
    MetricKind.restingHr => t.info,
    MetricKind.hrv => t.amber,
    MetricKind.weight => t.text,
  };

  double valueOf(Overview overview) => switch (this) {
    MetricKind.intake => overview.energy.intake,
    MetricKind.burned => overview.energy.burned,
    MetricKind.sleep => overview.sleep.hours ?? 0,
    MetricKind.water => overview.waterMl.toDouble(),
    MetricKind.spend => overview.money.spentToday,
    MetricKind.steps => _overviewMetric(overview, 'steps'),
    MetricKind.restingHr => _overviewMetric(overview, 'resting_hr'),
    MetricKind.hrv => _overviewMetric(overview, 'hrv'),
    MetricKind.weight => _overviewMetric(overview, 'weight_kg'),
  };

  String format(double value) => switch (this) {
    MetricKind.sleep => '${fmtNumber(value, fraction: 1)} $unit',
    MetricKind.spend => '¥${fmtMoney(value)}',
    MetricKind.water => '${fmtNumber(value)} $unit',
    MetricKind.steps => '${fmtNumber(value)} $unit',
    MetricKind.weight => '${fmtNumber(value, fraction: 1)} $unit',
    MetricKind.restingHr ||
    MetricKind.hrv => '${fmtNumber(value, fraction: 1)} $unit',
    _ => '${fmtNumber(value)} $unit',
  };
}

double _overviewMetric(Overview overview, String key) {
  for (final metric in overview.metrics) {
    if (metric.key == key) return metric.value ?? 0;
  }
  return 0;
}

class MetricPoint {
  const MetricPoint({required this.day, required this.value});

  final DateTime day;
  final double value;
}

/// 详情页请求：指标 + 以哪一天作为趋势终点。
@immutable
class MetricRequest {
  const MetricRequest(this.kind, this.day);

  final MetricKind kind;
  final DateTime day;

  DateTime get normalizedDay => DateTime(day.year, day.month, day.day);

  @override
  bool operator ==(Object other) {
    return other is MetricRequest &&
        other.kind == kind &&
        other.normalizedDay == normalizedDay;
  }

  @override
  int get hashCode => Object.hash(kind, normalizedDay);
}

final metricSeriesProvider = FutureProvider.autoDispose
    .family<List<MetricPoint>, MetricRequest>((ref, request) async {
      final repository = ref.read(dashboardRepositoryProvider);
      final end = request.normalizedDay;
      final days = [
        for (var i = 6; i >= 0; i--) end.subtract(Duration(days: i)),
      ];
      final overviews = await _loadTrendSeries(ref, repository, end, days);
      return [
        for (var i = 0; i < overviews.length; i++)
          MetricPoint(day: days[i], value: request.kind.valueOf(overviews[i])),
      ];
    });

Future<List<Overview>> _loadTrendSeries(
  Ref ref,
  DashboardRepository repository,
  DateTime end,
  List<DateTime> days,
) async {
  try {
    return await repository.overviewRange(end: end, days: days.length);
  } on ApiFailure catch (failure) {
    if (failure.isUnauthorized) {
      await ref.read(sessionProvider.notifier).handleUnauthorized();
      rethrow;
    }
    return Future.wait([
      for (final day in days) _loadTrendDay(ref, repository, day),
    ]);
  }
}

Future<Overview> _loadTrendDay(
  Ref ref,
  DashboardRepository repository,
  DateTime day,
) async {
  try {
    return await repository.overview(day: day);
  } on ApiFailure catch (failure) {
    if (failure.isUnauthorized) {
      await ref.read(sessionProvider.notifier).handleUnauthorized();
      rethrow;
    }
    return Overview.empty(day);
  }
}

/// 简洁的趋势解读；AI 不可用时使用，保证详情页始终有内容。
class MetricAnalysis {
  const MetricAnalysis({required this.headline, required this.body});

  final String headline;
  final String body;

  static MetricAnalysis describe(MetricKind kind, List<MetricPoint> points) {
    if (points.isEmpty) {
      return const MetricAnalysis(headline: '暂无数据', body: '最近 7 天还没有记录。');
    }
    final values = points.map((item) => item.value).toList(growable: false);
    final total = values.fold<double>(0, (sum, value) => sum + value);
    final average = total / values.length;
    final maxValue = values.reduce(math.max);
    final minValue = values.reduce(math.min);
    final maxIndex = values.indexOf(maxValue);
    final today = values.last;
    final yesterday = values.length > 1 ? values[values.length - 2] : null;
    final delta = yesterday == null ? 0.0 : today - yesterday;
    final trend = delta.abs() < average * 0.08
        ? '和昨天基本持平'
        : delta > 0
        ? '比昨天高 ${kind.format(delta.abs())}'
        : '比昨天低 ${kind.format(delta.abs())}';
    final compareAverage = average == 0
        ? '近 7 天几乎没有记录'
        : today > average * 1.15
        ? '高于 7 天平均 ${kind.format(today - average)}'
        : today < average * 0.85
        ? '低于 7 天平均 ${kind.format(average - today)}'
        : '接近 7 天平均';
    final peak =
        '${_weekday(points[maxIndex].day)}最高，为 ${kind.format(maxValue)}';
    return MetricAnalysis(
      headline: '$trend，$compareAverage',
      body:
          '近 7 天平均 ${kind.format(average)}，'
          '区间 ${kind.format(minValue)} - ${kind.format(maxValue)}，$peak。',
    );
  }
}

String _weekday(DateTime day) {
  const names = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];
  return names[(day.weekday - 1).clamp(0, 6)];
}

/// AI 解析缓存：只保存成功结果。失败或超时后再次进入会立刻重试，
/// 不会被一次坏结果锁住 10 分钟；换账号立即清空，容量有上限。
final ScopedMemoryCache<String, _InsightCacheEntry> _insightCache =
    ScopedMemoryCache(maxEntries: 32);

String _insightCacheKey(String scope, MetricRequest request) =>
    '$scope|${request.kind.name}|${fmtIsoDay(request.normalizedDay)}';

/// 详情页 AI 解析。公开 provider 便于测试替换成受控结果。
final metricInsightProvider = FutureProvider.autoDispose
    .family<MetricAnalysis?, MetricRequest>((ref, request) async {
      if (!ref.watch(aiConsentProvider)) return null;
      final scope = ref.watch(accountScopeProvider);
      _insightCache.bindScope(scope);
      final cacheKey = _insightCacheKey(scope, request);
      final cached = _insightCache[cacheKey];
      if (cached != null &&
          DateTime.now().difference(cached.loadedAt) <
              const Duration(minutes: 10)) {
        return cached.value;
      }
      final series = await ref.watch(metricSeriesProvider(request).future);
      final result = await _requestInsight(ref, request.kind, series);
      if (result != null) {
        _insightCache[cacheKey] = _InsightCacheEntry(result, DateTime.now());
      }
      return result;
    });

Future<MetricAnalysis?> _requestInsight(
  Ref ref,
  MetricKind kind,
  List<MetricPoint> series,
) async {
  if (series.isEmpty) return null;
  try {
    final json = await ref
        .read(apiClientProvider)
        .postJson(
          '/api/v1/insight',
          data: {
            'metric': kind.label,
            'metric_key': kind.metricKey,
            'unit': kind.unit,
            'day': fmtIsoDay(series.last.day),
            'points': [
              for (final point in series)
                {'day': fmtIsoDay(point.day), 'value': point.value},
            ],
          },
          // 后端 LLM 单次最多等 14 秒；多留 2 秒网络余量，
          // 超时立即回退本地趋势解读，而不是一直转圈。
          receiveTimeout: const Duration(seconds: 16),
        );
    if (json['ok'] != true) return null;
    final summary = (json['summary'] ?? '').toString().trim();
    final advice = (json['advice'] ?? '').toString().trim();
    if (summary.isEmpty && advice.isEmpty) return null;
    return MetricAnalysis(
      headline: summary.isEmpty ? '趋势解读' : summary,
      body: advice.isEmpty ? '暂无更多建议' : advice,
    );
  } on ApiFailure catch (failure) {
    if (failure.isUnauthorized) {
      await ref.read(sessionProvider.notifier).handleUnauthorized();
      rethrow;
    }
    return null;
  } catch (_) {
    return null;
  }
}

class _InsightCacheEntry {
  const _InsightCacheEntry(this.value, this.loadedAt);

  final MetricAnalysis value;
  final DateTime loadedAt;
}

Future<void> openMetricDetail(
  BuildContext context,
  MetricKind kind, {
  DateTime? day,
  double? initialValue,
}) {
  final request = MetricRequest(kind, day ?? DateTime.now());
  // 详情页必须推到根 Navigator。若推到 StatefulShell 的分支 Navigator，
  // AppFrame 的悬浮顶栏会留在下面，详情页自己的 DetailScaffold 再画一层，
  // 就会出现两层导航栏并且返回按钮被遮挡。
  return Navigator.of(context, rootNavigator: true).push(
    PageRouteBuilder<void>(
      transitionDuration: AppMotion.standard,
      reverseTransitionDuration: AppMotion.quick,
      pageBuilder: (context, animation, secondary) => MetricDetailScreen(
        kind: kind,
        day: request.normalizedDay,
        initialValue: initialValue,
      ),
      transitionsBuilder: (context, animation, secondary, child) {
        if (MediaQuery.disableAnimationsOf(context)) return child;
        final curved = CurvedAnimation(
          parent: animation,
          curve: AppMotion.power3Out,
        );
        return FadeTransition(
          opacity: curved,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, 0.03),
              end: Offset.zero,
            ).animate(curved),
            child: child,
          ),
        );
      },
    ),
  );
}

class MetricDetailScreen extends ConsumerWidget {
  const MetricDetailScreen({
    super.key,
    required this.kind,
    required this.day,
    this.initialValue,
  });

  final MetricKind kind;
  final DateTime day;
  final double? initialValue;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final request = MetricRequest(kind, day);
    final series = ref.watch(metricSeriesProvider(request));
    final cached =
        initialValue ?? _cachedOverviewValue(ref, kind, request.normalizedDay);
    return DetailScaffold(
      title: kind.label,
      subtitle: '近 7 天趋势 · 30 天 AI 解析',
      child: LifeScrollSmoother(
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
                child: series.when(
                  loading: () => _DetailLoading(
                    kind: kind,
                    day: request.normalizedDay,
                    initialValue: cached,
                  ),
                  error: (error, _) => _DetailError(
                    kind: kind,
                    day: request.normalizedDay,
                    initialValue: cached,
                    message: error is ApiFailure
                        ? error.message
                        : '暂时读不到这段时间的数据',
                    onRetry: () =>
                        ref.invalidate(metricSeriesProvider(request)),
                  ),
                  data: (points) =>
                      _DetailBody(request: request, points: points),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

double? _cachedOverviewValue(WidgetRef ref, MetricKind kind, DateTime day) {
  final overview = ref
      .read(dashboardRepositoryProvider)
      .cachedOverviewNow(day: day);
  return overview == null ? null : kind.valueOf(overview);
}

/// 首屏骨架：标题和当前值立刻可见，图表区域用占位条过渡。
class _DetailLoading extends StatelessWidget {
  const _DetailLoading({
    required this.kind,
    required this.day,
    this.initialValue,
  });

  final MetricKind kind;
  final DateTime day;
  final double? initialValue;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _MetricHeroCard(
          kind: kind,
          day: day,
          valueText: initialValue == null ? '—' : kind.format(initialValue!),
          rightLabel: '正在同步',
          busy: true,
        ),
        const SizedBox(height: AppSpacing.md),
        ContentSurface(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  LifeLoader(size: 14, strokeWidth: 2, color: t.textMuted),
                  const SizedBox(width: AppSpacing.xs),
                  Text(
                    '正在读取近 7 天数据…',
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: t.textMuted),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              const _SkeletonBar(height: 118, radius: 10),
              const SizedBox(height: AppSpacing.sm),
              Row(
                children: [
                  for (var i = 0; i < 7; i++) ...[
                    const Expanded(child: _SkeletonBar(height: 10, radius: 5)),
                    if (i != 6) const SizedBox(width: 6),
                  ],
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        ContentSurface(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  LifeLoader(size: 14, strokeWidth: 2, color: t.info),
                  const SizedBox(width: AppSpacing.xs),
                  Text(
                    'AI 正在准备解析…',
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: t.info, fontWeight: FontWeight.w700),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              const _SkeletonBar(height: 12, radius: 6),
              const SizedBox(height: 7),
              const _SkeletonBar(height: 12, radius: 6, widthFactor: 0.82),
              const SizedBox(height: 7),
              const _SkeletonBar(height: 12, radius: 6, widthFactor: 0.58),
            ],
          ),
        ),
      ],
    );
  }
}

class _DetailError extends StatelessWidget {
  const _DetailError({
    required this.kind,
    required this.day,
    required this.message,
    required this.onRetry,
    this.initialValue,
  });

  final MetricKind kind;
  final DateTime day;
  final String message;
  final VoidCallback onRetry;
  final double? initialValue;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _MetricHeroCard(
          kind: kind,
          day: day,
          valueText: initialValue == null ? '—' : kind.format(initialValue!),
          rightLabel: '未更新',
        ),
        const SizedBox(height: AppSpacing.md),
        ContentSurface(
          padding: const EdgeInsets.fromLTRB(16, 22, 16, 22),
          child: Column(
            children: [
              Icon(Icons.cloud_off_rounded, size: 26, color: t.textMuted),
              const SizedBox(height: AppSpacing.sm),
              Text(
                message,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium
                    ?.copyWith(color: t.textMuted),
              ),
              const SizedBox(height: AppSpacing.md),
              FilledButton.tonal(onPressed: onRetry, child: const Text('重试')),
            ],
          ),
        ),
      ],
    );
  }
}

class _SkeletonBar extends StatelessWidget {
  const _SkeletonBar({
    required this.height,
    required this.radius,
    this.widthFactor = 1,
  });

  final double height;
  final double radius;
  final double widthFactor;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return FractionallySizedBox(
      widthFactor: widthFactor,
      alignment: Alignment.centerLeft,
      child: Container(
        height: height,
        decoration: BoxDecoration(
          color: t.border.withValues(alpha: 0.42),
          borderRadius: BorderRadius.circular(radius),
        ),
      ),
    );
  }
}

class _MetricHeroCard extends StatelessWidget {
  const _MetricHeroCard({
    required this.kind,
    required this.day,
    required this.valueText,
    required this.rightLabel,
    this.busy = false,
  });

  final MetricKind kind;
  final DateTime day;
  final String valueText;
  final String rightLabel;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return LiquidGlass(
      strong: true,
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      borderRadius: BorderRadius.circular(AppRadius.xxl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SurfaceIcon(
                icon: kind.icon,
                size: 36,
                iconSize: 18,
                color: kind.color(t),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  _dayLabel(day),
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: t.textMuted),
                ),
              ),
              if (busy) ...[
                LifeLoader(size: 12, strokeWidth: 1.8, color: t.textMuted),
                const SizedBox(width: AppSpacing.xs),
              ],
              Text(
                rightLabel,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: t.textMuted),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            valueText,
            style: const TextStyle(
              fontSize: 34,
              height: 1.05,
              fontWeight: FontWeight.w800,
              letterSpacing: 0,
            ),
          ),
        ],
      ),
    );
  }
}

class _DetailBody extends ConsumerWidget {
  const _DetailBody({required this.request, required this.points});

  final MetricRequest request;
  final List<MetricPoint> points;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final kind = request.kind;
    final color = kind.color(t);
    final values = points.map((item) => item.value).toList(growable: false);
    final today = values.isEmpty ? 0.0 : values.last;
    final average = values.isEmpty
        ? 0.0
        : values.fold<double>(0, (sum, value) => sum + value) / values.length;
    final peak = values.isEmpty ? 0.0 : values.reduce(math.max);
    final low = values.isEmpty ? 0.0 : values.reduce(math.min);
    final local = MetricAnalysis.describe(kind, points);
    final ai = ref.watch(metricInsightProvider(request));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ScrollReveal(
          order: 0,
          child: _MetricHeroCard(
            kind: kind,
            day: request.day,
            valueText: kind.format(today),
            rightLabel: '7 天平均 ${kind.format(average)}',
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        ScrollReveal(
          order: 1,
          child: ContentSurface(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '近 7 天',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: t.textMuted,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                _TrendChart(points: points, color: color, kind: kind),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        ScrollReveal(
          order: 2,
          child: Row(
            children: [
              Expanded(
                child: _SummaryBox(label: '平均', value: kind.format(average)),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: _SummaryBox(label: '最高', value: kind.format(peak)),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: _SummaryBox(label: '最低', value: kind.format(low)),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        ScrollReveal(
          order: 3,
          child: ContentSurface(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
            child: ai.when(
              loading: () => _AnalysisContent(
                // 趋势一到就先给本地结论，AI 只是随后增强。
                title: 'AI 正在分析 · 本地结论已可查看',
                analysis: local,
                color: t.info,
                busy: true,
              ),
              error: (_, _) => _AnalysisContent(
                title: '本地分析',
                analysis: local,
                color: t.textMuted,
                unavailable: true,
                onRetry: () => _retryInsight(ref, request),
              ),
              data: (value) => value == null
                  ? _AnalysisContent(
                      title: '本地分析',
                      analysis: local,
                      color: t.textMuted,
                      unavailable: true,
                      onRetry: () => _retryInsight(ref, request),
                    )
                  : _AnalysisContent(
                      title: 'AI 解析',
                      analysis: value,
                      color: t.info,
                    ),
            ),
          ),
        ),
      ],
    );
  }
}

void _retryInsight(WidgetRef ref, MetricRequest request) {
  final scope = ref.read(accountScopeProvider);
  _insightCache.bindScope(scope);
  _insightCache.remove(_insightCacheKey(scope, request));
  ref.invalidate(metricInsightProvider(request));
}

String _dayLabel(DateTime day) {
  final now = DateTime.now();
  if (day.year == now.year && day.month == now.month && day.day == now.day) {
    return '今天';
  }
  return '${day.month} 月 ${day.day} 日';
}

class _AnalysisContent extends StatelessWidget {
  const _AnalysisContent({
    required this.title,
    required this.analysis,
    required this.color,
    this.busy = false,
    this.unavailable = false,
    this.onRetry,
  });

  final String title;
  final MetricAnalysis analysis;
  final Color color;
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
              LifeLoader(size: 14, strokeWidth: 2, color: color)
            else
              Icon(Icons.auto_awesome_rounded, size: 16, color: color),
            const SizedBox(width: AppSpacing.xs),
            Expanded(
              child: Text(
                title,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: color, fontWeight: FontWeight.w700),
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
                child: const Text('重新分析', style: TextStyle(fontSize: 12)),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          analysis.headline,
          style: Theme.of(context).textTheme.bodyMedium
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 3),
        Text(
          analysis.body,
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: t.textMuted, height: 1.55),
        ),
        if (unavailable) ...[
          const SizedBox(height: AppSpacing.xs),
          Text(
            'AI 解析暂时不可用，已先显示本地趋势结论。',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: t.textMuted.withValues(alpha: 0.8),
              fontSize: 11,
            ),
          ),
        ],
      ],
    );
  }
}

class _SummaryBox extends StatelessWidget {
  const _SummaryBox({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return ContentSurface(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 11),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: t.textMuted),
          ),
          const SizedBox(height: 1),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodyMedium
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

class _TrendChart extends StatelessWidget {
  const _TrendChart({
    required this.points,
    required this.color,
    required this.kind,
  });

  final List<MetricPoint> points;
  final Color color;
  final MetricKind kind;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    if (points.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 28),
        child: Text(
          '暂无数据',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: t.textMuted),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 132,
          child: CustomPaint(
            painter: _TrendChartPainter(
              values: [for (final point in points) point.value],
              color: color,
              grid: t.border.withValues(alpha: 0.55),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            for (var i = 0; i < points.length; i++)
              Expanded(
                child: Text(
                  '${points[i].day.month}/${points[i].day.day}',
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: i == points.length - 1 ? t.text : t.textMuted,
                    fontSize: 10.5,
                    fontWeight: i == points.length - 1
                        ? FontWeight.w700
                        : FontWeight.w500,
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _TrendChartPainter extends CustomPainter {
  const _TrendChartPainter({
    required this.values,
    required this.color,
    required this.grid,
  });

  final List<double> values;
  final Color color;
  final Color grid;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.isEmpty) return;
    final maxValue = math.max(values.reduce(math.max), 1);
    final barWidth = size.width / (values.length * 1.9);
    final gap = (size.width - barWidth * values.length) / (values.length + 1);

    final gridPaint = Paint()
      ..color = grid
      ..strokeWidth = 1;
    for (var i = 0; i <= 3; i++) {
      final y = size.height * i / 3;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    for (var i = 0; i < values.length; i++) {
      final ratio = (values[i] / maxValue).clamp(0.0, 1.0);
      final height = math.max(size.height * ratio, values[i] > 0 ? 4.0 : 2.0);
      final left = gap + i * (barWidth + gap);
      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(left, size.height - height, barWidth, height),
        Radius.circular(barWidth / 2),
      );
      final isLast = i == values.length - 1;
      final paint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            color.withValues(alpha: isLast ? 0.95 : 0.6),
            color.withValues(alpha: isLast ? 0.35 : 0.16),
          ],
        ).createShader(rect.outerRect);
      canvas.drawRRect(rect, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _TrendChartPainter oldDelegate) {
    return !listEquals(oldDelegate.values, values) ||
        oldDelegate.color != color ||
        oldDelegate.grid != grid;
  }
}
