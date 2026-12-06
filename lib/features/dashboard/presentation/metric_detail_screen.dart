import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoPageRoute;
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
import '../../../core/ui/loading_skeleton.dart';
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
    MetricKind.burned => '总消耗',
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

  /// 缺失或请求失败的那一天返回 null，避免把"没拿到数据"画成 0。
  double? valueOf(Overview? overview) {
    if (overview == null) return null;
    return switch (this) {
      MetricKind.intake => overview.energy.intake,
      MetricKind.burned => overview.energy.burned,
      MetricKind.sleep => overview.sleep.hours,
      MetricKind.water => overview.waterMl.toDouble(),
      MetricKind.spend => overview.money.spentToday,
      MetricKind.steps => _overviewMetric(overview, 'steps'),
      MetricKind.restingHr => _overviewMetric(overview, 'resting_hr'),
      MetricKind.hrv => _overviewMetric(overview, 'hrv'),
      MetricKind.weight => _overviewMetric(overview, 'weight_kg'),
    };
  }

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

double? _overviewMetric(Overview overview, String key) {
  for (final metric in overview.metrics) {
    if (metric.key == key) return metric.value;
  }
  return null;
}

class MetricPoint {
  const MetricPoint({required this.day, required this.value});

  final DateTime day;
  final double? value;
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

Future<List<Overview?>> _loadTrendSeries(
  Ref ref,
  DashboardRepository repository,
  DateTime end,
  List<DateTime> days,
) async {
  try {
    return await repository.overviewRange(end: end, days: days.length);
  } on ApiFailure catch (failure) {
    if (failure.isUnauthorized) {
      await reportUnauthorized(ref, failure);
      rethrow;
    }
    return Future.wait([
      for (final day in days) _loadTrendDay(ref, repository, day),
    ]);
  }
}

Future<Overview?> _loadTrendDay(
  Ref ref,
  DashboardRepository repository,
  DateTime day,
) async {
  try {
    return await repository.overview(day: day);
  } on ApiFailure catch (failure) {
    if (failure.isUnauthorized) {
      await reportUnauthorized(ref, failure);
      rethrow;
    }
    return null;
  }
}

/// 简洁的趋势解读；AI 不可用时使用，保证详情页始终有内容。
class MetricAnalysis {
  const MetricAnalysis({required this.headline, required this.body});

  final String headline;
  final String body;

  static MetricAnalysis describe(MetricKind kind, List<MetricPoint> points) {
    final recorded = [
      for (final point in points)
        if (point.value != null) point,
    ];
    if (recorded.isEmpty) {
      return const MetricAnalysis(headline: '暂无数据', body: '最近 7 天还没有记录。');
    }
    final values = [for (final point in recorded) point.value!];
    final total = values.fold<double>(0, (sum, value) => sum + value);
    final average = total / values.length;
    final maxValue = values.reduce(math.max);
    final minValue = values.reduce(math.min);
    final maxPoint = recorded[values.indexOf(maxValue)];
    final latest = recorded.last;
    final previous = recorded.length > 1 ? recorded[recorded.length - 2] : null;
    final delta = previous == null ? 0.0 : latest.value! - previous.value!;
    final gapDays = previous == null
        ? 0
        : latest.day.difference(previous.day).inDays;
    // 中间有缺口时"昨天"并不准确，用"上次记录"避免误导。
    final tailMissing = points.last.value == null;
    final compareWord = !tailMissing && gapDays == 1 ? '昨天' : '上次记录';
    final trend = previous == null
        ? '近 7 天只有一天有记录'
        : delta.abs() < math.max(average.abs() * 0.08, 1e-9)
        ? '和$compareWord基本持平'
        : delta > 0
        ? '比$compareWord高 ${kind.format(delta.abs())}'
        : '比$compareWord低 ${kind.format(delta.abs())}';
    final compareAverage = average == 0
        ? '记录值都是 0'
        : latest.value! > average * 1.15
        ? '最近一次高于 7 天平均 ${kind.format(latest.value! - average)}'
        : latest.value! < average * 0.85
        ? '最近一次低于 7 天平均 ${kind.format(average - latest.value!)}'
        : '最近一次接近 7 天平均';
    final missing = points.length - recorded.length;
    final missingNote = missing == 0 ? '' : '，其中 $missing 天没有数据';
    final peak = '${_weekday(maxPoint.day)}最高，为 ${kind.format(maxValue)}';
    return MetricAnalysis(
      headline: '$trend，$compareAverage',
      body:
          '近 7 天平均 ${kind.format(average)}，'
          '区间 ${kind.format(minValue)} - ${kind.format(maxValue)}'
          '$missingNote，$peak。',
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
  final recorded = [
    for (final point in series)
      if (point.value != null) point,
  ];
  if (recorded.isEmpty) return null;
  try {
    final json = await ref
        .read(apiClientProvider)
        .postJson(
          '/api/v1/insight',
          data: {
            'metric': kind.label,
            'metric_key': kind.metricKey,
            'unit': kind.unit,
            'day': fmtIsoDay(recorded.last.day),
            'points': [
              for (final point in recorded)
                {'day': fmtIsoDay(point.day), 'value': point.value},
            ],
          },
          // 后端 LLM 单次最多等 9 秒；多留 2 秒网络余量，
          // 超时立即回退本地趋势解读，而不是一直转圈。
          receiveTimeout: const Duration(seconds: 11),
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
      await reportUnauthorized(ref, failure);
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
  Rect? fromRect,
}) {
  final request = MetricRequest(kind, day ?? DateTime.now());
  // 详情页必须推到根 Navigator。若推到 StatefulShell 的分支 Navigator，
  // AppFrame 的悬浮顶栏会留在下面，详情页自己的 DetailScaffold 再画一层，
  // 就会出现两层导航栏并且返回按钮被遮挡。
  final navigator = Navigator.of(context, rootNavigator: true);
  final page = MetricDetailScreen(
    kind: kind,
    day: request.normalizedDay,
    initialValue: initialValue,
  );
  final targetRect = _detailHeroRect(context);
  final valueText = initialValue == null ? null : kind.format(initialValue);
  // iOS keeps the native interactive-pop gesture and layers the same card
  // flight on top. Android uses the non-interactive custom rectangle route.
  if (Theme.of(context).platform == TargetPlatform.iOS) {
    return navigator.push(
      _MetricCupertinoRoute(
        builder: (_) => page,
        kind: kind,
        fromRect: fromRect,
        targetRect: targetRect,
        valueText: valueText,
      ),
    );
  }
  return navigator.push(
    _MetricFlipRoute(
      kind: kind,
      fromRect: fromRect,
      targetRect: targetRect,
      valueText: valueText,
      child: page,
    ),
  );
}

Rect _detailHeroRect(BuildContext context) {
  final media = MediaQuery.of(context);
  final width = media.size.width;
  final contentWidth = math.min(760.0, width - AppSpacing.page * 2);
  final left = (width - contentWidth) / 2;
  final top = media.padding.top + 8 + 56 + AppSpacing.sm + AppSpacing.xs;
  return Rect.fromLTWH(left, top, contentWidth, 114);
}

/// Cupertino route with an extra GSAP Flip-style card layer.
///
/// The mixin still owns the left-edge gesture, so the native interactive pop
/// remains intact while the card geometry follows the route animation.
class _MetricCupertinoRoute extends CupertinoPageRoute<void> {
  _MetricCupertinoRoute({
    required super.builder,
    required this.kind,
    required this.fromRect,
    required this.targetRect,
    required this.valueText,
  });

  final MetricKind kind;
  final Rect? fromRect;
  final Rect targetRect;
  final String? valueText;

  @override
  Duration get transitionDuration => AppMotion.page;

  @override
  Duration get reverseTransitionDuration => AppMotion.section;

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final source = fromRect;
    final native = super.buildTransitions(
      context,
      animation,
      secondaryAnimation,
      child,
    );
    if (source == null || MediaQuery.disableAnimationsOf(context)) {
      return native;
    }
    return _MetricFlipTransition(
      animation: animation,
      fromRect: source,
      targetRect: targetRect,
      kind: kind,
      valueText: valueText,
      fadePage: false,
      child: native,
    );
  }
}

class _MetricFlipRoute extends PageRoute<void> {
  _MetricFlipRoute({
    required this.kind,
    required this.fromRect,
    required this.targetRect,
    required this.valueText,
    required this.child,
  });

  final MetricKind kind;
  final Rect? fromRect;
  final Rect targetRect;
  final String? valueText;
  final Widget child;

  @override
  Duration get transitionDuration => const Duration(milliseconds: 380);

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 260);

  @override
  bool get opaque => true;

  @override
  Color? get barrierColor => null;

  @override
  String? get barrierLabel => null;

  @override
  bool get maintainState => true;

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) => child;

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final source = fromRect;
    if (source == null || MediaQuery.disableAnimationsOf(context)) {
      return FadeTransition(
        opacity: CurvedAnimation(
          parent: animation,
          curve: AppMotion.power2Out,
          reverseCurve: AppMotion.power2Out,
        ),
        child: child,
      );
    }
    return _MetricFlipTransition(
      animation: animation,
      fromRect: source,
      targetRect: targetRect,
      kind: kind,
      valueText: valueText,
      child: child,
    );
  }
}

class _MetricFlipTransition extends StatelessWidget {
  const _MetricFlipTransition({
    required this.animation,
    required this.fromRect,
    required this.targetRect,
    required this.kind,
    required this.valueText,
    this.fadePage = true,
    required this.child,
  });

  final Animation<double> animation;
  final Rect fromRect;
  final Rect targetRect;
  final MetricKind kind;
  final String? valueText;
  final bool fadePage;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final page = RepaintBoundary(child: child);
    return Stack(
      fit: StackFit.expand,
      children: [
        // 转场第一帧就铺满不透明底色，避免上一页在动画期间透出来。
        const Positioned.fill(child: DetailBackdrop()),
        if (fadePage)
          AnimatedBuilder(
            animation: animation,
            child: page,
            builder: (context, page) {
              final raw = animation.value.clamp(0.0, 1.0);
              final pageFade = const Interval(
                0.28,
                1,
                curve: AppMotion.power2Out,
              ).transform(raw);
              return Opacity(opacity: pageFade.clamp(0.0, 1.0), child: page);
            },
          )
        else
          page,
        // Keep the page layer stable and rebuild only the small flying card.
        Positioned.fill(
          child: IgnorePointer(
            child: AnimatedBuilder(
              animation: animation,
              builder: (context, _) {
                final raw = animation.value.clamp(0.0, 1.0);
                final geometry = AppMotion.power4Out.transform(raw);
                final flightFade =
                    1 -
                    const Interval(
                      0.66,
                      1,
                      curve: Curves.easeOut,
                    ).transform(raw);
                if (flightFade <= 0) return const SizedBox.shrink();
                final rect = Rect.lerp(fromRect, targetRect, geometry)!;
                final radius = BorderRadius.circular(
                  14 + (AppRadius.xl - 14) * geometry,
                );
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    Positioned.fromRect(
                      rect: rect,
                      child: Opacity(
                        opacity: flightFade.clamp(0.0, 1.0),
                        child: _MetricFlightCard(
                          kind: kind,
                          valueText: valueText,
                          borderRadius: radius,
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}

class _MetricFlightCard extends StatelessWidget {
  const _MetricFlightCard({
    required this.kind,
    required this.valueText,
    required this.borderRadius,
  });

  final MetricKind kind;
  final String? valueText;
  final BorderRadius borderRadius;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final light = Theme.of(context).brightness == Brightness.light;
    return RepaintBoundary(
      key: const ValueKey('metric-flight-card'),
      child: Material(
        type: MaterialType.transparency,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: borderRadius,
            border: Border.all(color: t.glassStroke.withValues(alpha: 0.56)),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: light
                  ? [
                      t.surface.withValues(alpha: 0.97),
                      t.surface.withValues(alpha: 0.88),
                    ]
                  : [
                      t.surface.withValues(alpha: 0.92),
                      t.surface.withValues(alpha: 0.76),
                    ],
            ),
            boxShadow: [
              BoxShadow(
                color: t.shadow.withValues(alpha: light ? 0.30 : 0.40),
                blurRadius: 18,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: borderRadius,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.topLeft,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SurfaceIcon(
                          icon: kind.icon,
                          size: 34,
                          iconSize: 18,
                          color: kind.color(t),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Text(
                          kind.label,
                          style: TextStyle(
                            color: t.text,
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0,
                          ),
                        ),
                      ],
                    ),
                    if (valueText != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        valueText!,
                        style: TextStyle(
                          color: t.text,
                          fontSize: 34,
                          height: 1.05,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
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
    return SkeletonPulse(
      child: Column(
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
            role: ContentSurfaceRole.data,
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
                      const Expanded(
                        child: _SkeletonBar(height: 10, radius: 5),
                      ),
                      if (i != 6) const SizedBox(width: 6),
                    ],
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          ContentSurface(
            role: ContentSurfaceRole.group,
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
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: t.info,
                        fontWeight: FontWeight.w700,
                      ),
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
      ),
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
    return FractionallySizedBox(
      widthFactor: widthFactor,
      alignment: Alignment.centerLeft,
      child: SkeletonBox(height: height, radius: radius),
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
    return ContentSurface(
      role: ContentSurfaceRole.hero,
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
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
              fontFeatures: [FontFeature.tabularFigures()],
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
    final values = [
      for (final point in points)
        if (point.value != null) point.value!,
    ];
    final today = points.isEmpty ? null : points.last.value;
    final average = values.isEmpty
        ? null
        : values.fold<double>(0, (sum, value) => sum + value) / values.length;
    final peak = values.isEmpty ? null : values.reduce(math.max);
    final low = values.isEmpty ? null : values.reduce(math.min);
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
            valueText: today == null ? '—' : kind.format(today),
            rightLabel: average == null
                ? '近 7 天暂无记录'
                : '7 天平均 ${kind.format(average)}',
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
                child: _SummaryBox(
                  label: '平均',
                  value: average == null ? '—' : kind.format(average),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: _SummaryBox(
                  label: '最高',
                  value: peak == null ? '—' : kind.format(peak),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: _SummaryBox(
                  label: '最低',
                  value: low == null ? '—' : kind.format(low),
                ),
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
    if (points.isEmpty || points.every((point) => point.value == null)) {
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

  final List<double?> values;
  final Color color;
  final Color grid;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.isEmpty) return;
    final recorded = values.whereType<double>().toList(growable: false);
    final maxValue = recorded.isEmpty
        ? 1.0
        : math.max(recorded.reduce(math.max), 1.0);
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
      final left = gap + i * (barWidth + gap);
      final value = values[i];
      if (value == null) {
        // 没有数据的日期画一条极淡的基线，和真实的 0 区分开。
        final placeholder = RRect.fromRectAndRadius(
          Rect.fromLTWH(left, size.height - 2, barWidth, 2),
          Radius.circular(barWidth / 2),
        );
        canvas.drawRRect(
          placeholder,
          Paint()..color = grid.withValues(alpha: 0.9),
        );
        continue;
      }
      final ratio = (value / maxValue).clamp(0.0, 1.0);
      final height = math.max(size.height * ratio, value > 0 ? 4.0 : 2.0);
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
