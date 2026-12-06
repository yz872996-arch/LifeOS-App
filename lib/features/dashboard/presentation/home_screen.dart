import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/app_frame.dart';
import '../../../core/api/api_failure.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/adaptive_date_picker.dart';
import '../../../core/ui/format.dart';
import '../../../core/ui/liquid_glass.dart';
import '../../../core/ui/loading_skeleton.dart';
import '../../../core/ui/motion.dart';
import '../../auth/application/session.dart';
import '../../settings/presentation/body_profile_sheet.dart';
import '../application/data_freshness.dart';
import '../application/day_override.dart';
import '../application/overview_controller.dart';
import '../data/dashboard_repository.dart';
import '../domain/overview.dart';
import 'ios/ios_overview.dart';
import 'overview_widgets.dart';
import 'today_energy_card.dart';

/// 日期标题的点击入口，桌面与移动布局共用。
const Key dayPickerTriggerKey = Key('day-picker-trigger');

class OverviewScreen extends ConsumerWidget {
  const OverviewScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (Theme.of(context).platform == TargetPlatform.iOS) {
      return const IosOverviewScreen();
    }
    final session = ref.watch(sessionProvider).value;
    final overviewAsync = ref.watch(effectiveOverviewProvider);
    final refreshing = ref.watch(overviewRefreshingProvider);
    final offline = session?.offline ?? false;
    final notice = offline
        ? offlineNoticeText(
            failure: session?.notice,
            syncedAt: ref.watch(lastSyncedAtProvider),
          )
        : null;

    return LifeRefreshIndicator(
      refreshing: refreshing,
      top: _refreshBarTop,
      showRefreshingLabel: overviewAsync.hasValue,
      semanticLabel: '正在更新数据',
      onRefresh: () => _refreshFromPull(context, ref),
      child: overviewAsync.when(
        loading: () => const _ScrollBody(child: _LoadingView()),
        error: (error, _) => _ScrollBody(
          child: _ErrorView(
            message: error is ApiFailure ? error.message : '加载失败，请稍后再试',
            onRetry: () => ref.read(overviewProvider.notifier).refresh(),
          ),
        ),
        data: (overview) => _ScrollBody(
          child: _OverviewBody(
            overview: overview,
            offline: offline,
            notice: notice,
          ),
        ),
      ),
    );
  }
}

class TotalsScreen extends ConsumerWidget {
  const TotalsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider).value;
    final overviewAsync = ref.watch(effectiveOverviewProvider);
    final refreshing = ref.watch(overviewRefreshingProvider);
    final offline = session?.offline ?? false;
    final notice = offline
        ? offlineNoticeText(
            failure: session?.notice,
            syncedAt: ref.watch(lastSyncedAtProvider),
          )
        : null;

    return LifeRefreshIndicator(
      refreshing: refreshing,
      top: _refreshBarTop,
      onRefresh: () => _refreshFromPull(context, ref),
      child: overviewAsync.when(
        loading: () => const _ScrollBody(child: _LoadingView()),
        error: (error, _) => _ScrollBody(
          child: _ErrorView(
            message: error is ApiFailure ? error.message : '加载失败，请稍后再试',
            onRetry: () => ref.read(overviewProvider.notifier).refresh(),
          ),
        ),
        data: (overview) => _ScrollBody(
          child: _DashboardBody(
            overview: overview,
            offline: offline,
            notice: notice,
            deviceLabel: session?.device?.label,
            trends:
                ref.watch(overviewTrendProvider).value ?? const <Overview>[],
            onPrevious: () => ref
                .read(selectedDayProvider.notifier)
                .select(overview.previousDate),
            onNext: overview.isToday
                ? null
                : () => ref
                      .read(selectedDayProvider.notifier)
                      .select(overview.nextDate),
            onToday: overview.isToday
                ? null
                : () => ref.read(selectedDayProvider.notifier).select(null),
            onPickDate: (day) =>
                ref.read(selectedDayProvider.notifier).select(day),
          ),
        ),
      ),
    );
  }
}

/// 刷新信号留给顶栏下方的空隙，避免被悬浮顶栏盖住。
const double _refreshBarTop = AppFrame.topBarHeight + AppSpacing.xxs;

/// 顶栏刷新按钮的反馈入口：成功与失败都有明确提示。
Future<void> refreshOverviewWithFeedback(
  BuildContext context,
  WidgetRef ref,
) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final message = await ref.read(overviewProvider.notifier).refresh();
  messenger
    ?..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message ?? '数据已更新'),
        duration: const Duration(seconds: 2),
      ),
    );
}

/// 下拉刷新的反馈入口：进度条已经给出状态，只在失败时补一条提示。
Future<void> _refreshFromPull(BuildContext context, WidgetRef ref) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final message = await ref.read(overviewProvider.notifier).refresh();
  if (message == null) return;
  messenger
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

class _ScrollBody extends StatelessWidget {
  const _ScrollBody({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= AppBreakpoints.wideContent;
        final maxWidth = constraints.maxWidth >= AppBreakpoints.fullWidthContent
            ? AppSpacing.desktopMaxContentWidth
            : wide
            ? 940.0
            : AppSpacing.maxContentWidth;
        final padding = wide ? AppSpacing.desktopPage : AppSpacing.page;
        return LifeScrollSmoother(
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(
              0,
              AppFrame.topInset(context),
              0,
              AppFrame.bottomInset(context),
            ),
            children: [
              Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: maxWidth),
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      padding,
                      wide ? AppSpacing.md : AppSpacing.xs,
                      padding,
                      0,
                    ),
                    child: child,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _LoadingView extends StatefulWidget {
  const _LoadingView();

  @override
  State<_LoadingView> createState() => _LoadingViewState();
}

class _LoadingViewState extends State<_LoadingView> {
  Timer? _timer;
  bool _visible = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer(const Duration(milliseconds: 180), () {
      if (mounted) setState(() => _visible = true);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _timer?.cancel();
      _visible = true;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // A short grace period keeps fast cached loads from flashing a skeleton.
    if (!_visible) return const SizedBox(height: 420);
    return SkeletonPulse(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _SkeletonHero(),
          const SizedBox(height: AppSpacing.lg),
          LayoutBuilder(
            builder: (context, constraints) {
              const gap = AppSpacing.sm;
              final width = (constraints.maxWidth - gap) / 2;
              return Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [
                  for (var i = 0; i < 5; i++)
                    SizedBox(width: width, child: const _SkeletonMetricCard()),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _SkeletonHero extends StatelessWidget {
  const _SkeletonHero();

  @override
  Widget build(BuildContext context) {
    return ContentSurface(
      role: ContentSurfaceRole.hero,
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const SkeletonBox(width: 34, height: 34, radius: 11),
              const SizedBox(width: AppSpacing.sm),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SkeletonBox(width: 92, height: 14, radius: 5),
                    SizedBox(height: 6),
                    SkeletonBox(width: 132, height: 10, radius: 4),
                  ],
                ),
              ),
              SkeletonBox(
                width: 30,
                height: 30,
                borderRadius: BorderRadius.circular(AppRadius.pill),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SkeletonBox(width: 58, height: 11, radius: 4),
                    SizedBox(height: 8),
                    SkeletonBox(width: 112, height: 32, radius: 7),
                    SizedBox(height: 7),
                    SkeletonBox(width: 96, height: 10, radius: 4),
                    SizedBox(height: 9),
                    SkeletonBox(width: 84, height: 20, radius: 10),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              SkeletonBox(
                width: 108,
                height: 108,
                borderRadius: BorderRadius.circular(54),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              for (var i = 0; i < 3; i++) ...[
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SkeletonBox(width: 44, height: 9, radius: 4),
                      SizedBox(height: 6),
                      SkeletonBox(width: 58, height: 14, radius: 5),
                      SizedBox(height: 7),
                      SkeletonBox(width: double.infinity, height: 4, radius: 2),
                    ],
                  ),
                ),
                if (i != 2) const SizedBox(width: AppSpacing.sm),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _SkeletonMetricCard extends StatelessWidget {
  const _SkeletonMetricCard();

  @override
  Widget build(BuildContext context) {
    return ContentSurface(
      role: ContentSurfaceRole.data,
      padding: const EdgeInsets.fromLTRB(13, 11, 13, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              SkeletonBox(width: 24, height: 24, radius: 8),
              SizedBox(width: 7),
              SkeletonBox(width: 48, height: 10, radius: 4),
            ],
          ),
          const SizedBox(height: 10),
          const SkeletonBox(width: 72, height: 24, radius: 6),
          const SizedBox(height: 9),
          SkeletonBox(
            width: double.infinity,
            height: 18,
            borderRadius: BorderRadius.circular(4),
          ),
        ],
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Padding(
      padding: const EdgeInsets.only(top: 72),
      child: Column(
        children: [
          Icon(Icons.cloud_off_rounded, size: 34, color: t.textMuted),
          const SizedBox(height: AppSpacing.md),
          Text(
            message,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium
                ?.copyWith(color: t.textMuted),
          ),
          const SizedBox(height: AppSpacing.lg),
          FilledButton.tonal(onPressed: onRetry, child: const Text('重试')),
        ],
      ),
    );
  }
}

class _OverviewBody extends ConsumerWidget {
  const _OverviewBody({
    required this.overview,
    required this.offline,
    required this.notice,
  });

  final Overview overview;
  final bool offline;
  final String? notice;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final insightRequest = OverviewInsightRequest(
      day: overview.date,
      fingerprint: overview.insightFingerprint,
    );
    final insight = ref.watch(overviewInsightProvider(insightRequest)).value;
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= AppBreakpoints.wideContent;
        final banners = <Widget>[
          if (offline)
            _Banner(
              icon: Icons.wifi_off_rounded,
              text: notice ?? '当前离线，数据可能不是最新的',
              color: t.amber,
              background: t.amberSoft,
            ),
          if (overview.isEmpty) const _EmptyHint(),
        ];

        final health = ScrollReveal(
          order: 1,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TodayEnergyCard(
                overview: overview,
                insight: insight,
                onEdit: () => _openDayEditor(context, ref, overview),
                onEditProfile: () => showBodyProfileSheet(context, ref),
              ),
              const SizedBox(height: AppSpacing.lg),
              MetricGrid(
                overview: overview,
                trends:
                    ref.watch(overviewTrendProvider).value ??
                    const <Overview>[],
                insight: insight,
                onEdit: (id) => _openMetricEditor(context, ref, overview, id),
                showVitals: true,
              ),
            ],
          ),
        );

        final content = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (banners.isNotEmpty) ...[
              ScrollReveal(
                order: 0,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < banners.length; i++) ...[
                      if (i > 0) const SizedBox(height: AppSpacing.sm),
                      banners[i],
                    ],
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.md),
            ],
            health,
          ],
        );
        if (!wide) return content;
        return Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1180),
            child: content,
          ),
        );
      },
    );
  }
}

Future<void> _openDayEditor(
  BuildContext context,
  WidgetRef ref,
  Overview overview,
) async {
  // 用服务端原始值作为基准；传入叠加后的值会让「再次编辑」把修正值误当成
  // 基准，下一次刷新就会被判定为过期而清掉。
  final raw = ref.read(overviewProvider).value ?? overview;
  final current = ref.read(dayOverrideProvider)[fmtIsoDay(raw.date)];
  final result = await showModalBottomSheet<DayOverride>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: 0.38),
    builder: (context) => _DayEditSheet(overview: raw, current: current),
  );
  if (result == null) return;
  await ref.read(dayOverrideProvider.notifier).save(raw.date, result);
}

/// 顶栏「编辑」入口：直接修正当前正在看的那一天。
Future<void> openDayEditorForSelectedDay(
  BuildContext context,
  WidgetRef ref,
) async {
  final overview = ref.read(overviewProvider).value;
  if (overview == null) return;
  await _openDayEditor(context, ref, overview);
}

/// 单张指标卡对应的可编辑字段；压力卡由 HRV 推导，不单独编辑。
class _MetricSpec {
  const _MetricSpec({
    required this.label,
    required this.unit,
    this.dayField,
    this.metricKey,
    this.integer = false,
  });

  final String label;
  final String unit;
  final String? dayField;
  final String? metricKey;
  final bool integer;
}

const Map<String, _MetricSpec> _metricSpecs = {
  'steps': _MetricSpec(
    label: '步数',
    unit: '步',
    metricKey: 'steps',
    integer: true,
  ),
  'burned': _MetricSpec(label: '运动消耗', unit: 'kcal', dayField: 'burned'),
  'intake': _MetricSpec(label: '饮食摄入', unit: 'kcal', dayField: 'intake'),
  'water': _MetricSpec(
    label: '饮水',
    unit: 'ml',
    dayField: 'water',
    integer: true,
  ),
  'sleep': _MetricSpec(label: '睡眠', unit: '小时', dayField: 'sleep'),
  'resting_hr': _MetricSpec(
    label: '静息心率',
    unit: 'bpm',
    metricKey: 'resting_hr',
  ),
  'hrv': _MetricSpec(label: 'HRV', unit: 'ms', metricKey: 'hrv'),
  'weight': _MetricSpec(label: '体重', unit: 'kg', metricKey: 'weight_kg'),
  'hr': _MetricSpec(label: '心率', unit: 'bpm', metricKey: 'heart_rate'),
};

double? _overviewMetricValue(Overview overview, String key) {
  for (final metric in overview.metrics) {
    if (metric.key == key) return metric.value;
  }
  return null;
}

double? _specValue(Overview overview, _MetricSpec spec) {
  final field = spec.dayField;
  if (field == 'intake') return overview.energy.intake;
  if (field == 'burned') return overview.energy.burned;
  if (field == 'sleep') return overview.sleep.hours;
  if (field == 'water') return overview.waterMl.toDouble();
  final key = spec.metricKey ?? '';
  final direct = _overviewMetricValue(overview, key);
  if (direct != null) return direct;
  return switch (key) {
    'avg_hr' => overview.vitals.hr?.value,
    'resting_hr' => overview.vitals.resting?.value,
    'hrv' => overview.vitals.hrv?.value,
    _ => null,
  };
}

bool _hasDayField(DayOverride? current, String field) {
  if (current == null) return false;
  return switch (field) {
    'intake' => current.intake != null,
    'burned' => current.burned != null,
    'sleep' => current.sleepHours != null,
    'water' => current.waterMl != null,
    _ => false,
  };
}

/// 长按某张卡：只改这张卡的数字，整天编辑仍从底部入口进入。
Future<void> _openMetricEditor(
  BuildContext context,
  WidgetRef ref,
  Overview overview,
  String id,
) async {
  final spec = _metricSpecs[id];
  if (spec == null) {
    await _openDayEditor(context, ref, overview);
    return;
  }
  final raw = ref.read(overviewProvider).value ?? overview;
  final current = ref.read(dayOverrideProvider)[fmtIsoDay(raw.date)];
  final hasOverride = spec.dayField != null
      ? _hasDayField(current, spec.dayField!)
      : current?.metricValues.containsKey(spec.metricKey) ?? false;
  final initial = hasOverride
      ? spec.dayField != null
            ? _specValue(applyDayOverride(raw, current), spec)
            : current?.metricValues[spec.metricKey!]
      : _specValue(raw, spec);
  final outcome = await showModalBottomSheet<_MetricEditOutcome>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: 0.38),
    builder: (context) => _MetricEditSheet(
      overview: raw,
      spec: spec,
      initialValue: initial,
      hasOverride: hasOverride,
      locked: current?.locked ?? false,
    ),
  );
  if (outcome == null) return;
  if (!context.mounted) return;
  if (outcome.openDayEditor) {
    await _openDayEditor(context, ref, raw);
    return;
  }
  var next = current ?? DayOverride.fromOverview(raw);
  final field = spec.dayField;
  if (field != null) {
    final value = outcome.value;
    if (field == 'intake') {
      next = next.copyWith(intake: value, clearIntake: value == null);
    } else if (field == 'burned') {
      next = next.copyWith(burned: value, clearBurned: value == null);
    } else if (field == 'sleep') {
      next = next.copyWith(sleepHours: value, clearSleep: value == null);
    } else if (field == 'water') {
      final ml = value?.round();
      next = next.copyWith(waterMl: ml, clearWater: ml == null);
    }
  } else {
    final key = spec.metricKey!;
    final values = Map<String, double>.from(next.metricValues);
    final bases = Map<String, double?>.from(next.baseMetrics);
    if (outcome.value == null) {
      values.remove(key);
      bases.remove(key);
    } else {
      values[key] = outcome.value!;
      bases[key] = _overviewMetricValue(raw, key);
    }
    next = next.copyWith(metricValues: values, baseMetrics: bases);
  }
  next = next.copyWith(locked: outcome.locked);
  await ref.read(dayOverrideProvider.notifier).save(raw.date, next);
}

class _MetricEditOutcome {
  const _MetricEditOutcome.value(this.value, {required this.locked})
    : openDayEditor = false;

  const _MetricEditOutcome.dayEditor()
    : value = null,
      locked = false,
      openDayEditor = true;

  final double? value;
  final bool locked;
  final bool openDayEditor;
}

class _MetricEditSheet extends StatefulWidget {
  const _MetricEditSheet({
    required this.overview,
    required this.spec,
    required this.initialValue,
    required this.hasOverride,
    required this.locked,
  });

  final Overview overview;
  final _MetricSpec spec;
  final double? initialValue;
  final bool hasOverride;
  final bool locked;

  @override
  State<_MetricEditSheet> createState() => _MetricEditSheetState();
}

class _MetricEditSheetState extends State<_MetricEditSheet> {
  late final TextEditingController _value;
  late bool _locked;
  String? _error;

  @override
  void initState() {
    super.initState();
    _value = TextEditingController(text: _format(widget.initialValue));
    _locked = widget.locked;
  }

  static String _format(double? value) {
    if (value == null) return '';
    if (value == value.roundToDouble()) return value.round().toString();
    return value.toStringAsFixed(1);
  }

  @override
  void dispose() {
    _value.dispose();
    super.dispose();
  }

  void _save() {
    final text = _value.text.trim();
    if (text.isEmpty) {
      Navigator.of(context)
          .pop(_MetricEditOutcome.value(null, locked: _locked));
      return;
    }
    final value = double.tryParse(text.replaceAll(',', '.'));
    if (value == null || value.isNaN || value.isInfinite || value < 0) {
      setState(() => _error = '请输入大于或等于 0 的数字');
      return;
    }
    Navigator.of(context).pop(
      _MetricEditOutcome.value(
        widget.spec.integer ? value.roundToDouble() : value,
        locked: _locked,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final insets = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: insets),
      child: Container(
        decoration: BoxDecoration(
          color: t.surface,
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(AppRadius.xxl),
          ),
          border: Border.all(color: t.border),
        ),
        padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    decoration: BoxDecoration(
                      color: t.border,
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  '修改「${widget.spec.label}」',
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontSize: 17, fontWeight: FontWeight.w700),
                ),
                Text(
                  '${fmtDayHeader(widget.overview.date)} · 只改这一项',
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: t.textMuted),
                ),
                const SizedBox(height: AppSpacing.md),
                TextField(
                  controller: _value,
                  autofocus: true,
                  keyboardType: TextInputType.numberWithOptions(
                    decimal: !widget.spec.integer,
                  ),
                  inputFormatters: [
                    TextInputFormatter.withFunction((oldValue, newValue) {
                      if (newValue.text.isEmpty ||
                          RegExp(r'^\d*(?:[.,]\d*)?$')
                              .hasMatch(newValue.text)) {
                        return newValue;
                      }
                      return oldValue;
                    }),
                  ],
                  onChanged: (_) {
                    if (_error != null) setState(() => _error = null);
                  },
                  onSubmitted: (_) => _save(),
                  decoration: InputDecoration(
                    labelText: widget.spec.label,
                    suffixText: widget.spec.unit,
                    isDense: true,
                    errorText: _error,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '锁定修正（新数据入库也不覆盖）',
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(color: t.textMuted),
                      ),
                    ),
                    Switch.adaptive(
                      value: _locked,
                      onChanged: (value) => setState(() => _locked = value),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                FilledButton(onPressed: _save, child: const Text('保存修正')),
                if (widget.hasOverride)
                  TextButton(
                    onPressed: () => Navigator.of(context)
                        .pop(_MetricEditOutcome.value(null, locked: _locked)),
                    child: const Text('清除这项修正'),
                  ),
                TextButton(
                  onPressed: () =>
                      Navigator.of(context)
                          .pop(const _MetricEditOutcome.dayEditor()),
                  child: const Text('修改一整天的数据'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DashboardBody extends ConsumerWidget {
  const _DashboardBody({
    required this.overview,
    required this.offline,
    required this.notice,
    required this.deviceLabel,
    required this.trends,
    required this.onPrevious,
    required this.onNext,
    required this.onToday,
    required this.onPickDate,
  });

  final Overview overview;
  final bool offline;
  final String? notice;
  final String? deviceLabel;
  final List<Overview> trends;
  final VoidCallback onPrevious;
  final VoidCallback? onNext;
  final VoidCallback? onToday;
  final ValueChanged<DateTime> onPickDate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final insightRequest = OverviewInsightRequest(
      day: overview.date,
      fingerprint: overview.insightFingerprint,
    );
    final insight = ref.watch(overviewInsightProvider(insightRequest)).value;
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= AppBreakpoints.wideContent;
        return wide
            ? _desktopBody(context, ref, insight)
            : _mobileBody(context, ref, insight);
      },
    );
  }

  Widget _mobileBody(
    BuildContext context,
    WidgetRef ref,
    OverviewInsight? insight,
  ) {
    final t = context.tokens;
    final extraMetrics = overview.metrics
        .where((metric) => !metricGridRawKeys.contains(metric.key))
        .toList(growable: false);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ScrollReveal(
          order: 0,
          child: _DaySwitcher(
            overview: overview,
            onPrevious: onPrevious,
            onNext: onNext,
            onToday: onToday,
            onPickDate: onPickDate,
          ),
        ),
        if (offline) ...[
          const SizedBox(height: AppSpacing.md),
          _Banner(
            icon: Icons.wifi_off_rounded,
            text: notice ?? '当前离线，数据可能不是最新的',
            color: t.amber,
            background: t.amberSoft,
          ),
        ],
        if (overview.isEmpty) ...[
          const SizedBox(height: AppSpacing.md),
          const _EmptyHint(),
        ],
        const SizedBox(height: AppSpacing.sm),
        ScrollReveal(
          order: 1,
          child: MetricGrid(
            overview: overview,
            trends: trends,
            insight: insight,
            onEdit: (id) => _openMetricEditor(context, ref, overview, id),
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        ScrollReveal(order: 2, child: _MealsSection(meals: overview.meals)),
        const SizedBox(height: AppSpacing.lg),
        ScrollReveal(
          order: 3,
          child: _WorkoutsSection(workouts: overview.workouts),
        ),
        if (extraMetrics.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.lg),
          ScrollReveal(
            order: 4,
            child: _MetricsSection(
              overview: overview,
              insight: insight,
              excludeKeys: metricGridRawKeys,
            ),
          ),
        ],
        if (deviceLabel != null && deviceLabel!.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.lg),
          Center(
            child: Text(
              deviceLabel!,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: t.textMuted),
            ),
          ),
        ],
      ],
    );
  }

  Widget _desktopBody(
    BuildContext context,
    WidgetRef ref,
    OverviewInsight? insight,
  ) {
    final t = context.tokens;
    final hasExtraMetrics = overview.metrics.any(
      (metric) => !metricGridRawKeys.contains(metric.key),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ScrollReveal(
          order: 0,
          child: _DesktopDayBar(
            overview: overview,
            onPrevious: onPrevious,
            onNext: onNext,
            onToday: onToday,
            onPickDate: onPickDate,
          ),
        ),
        if (offline) ...[
          const SizedBox(height: AppSpacing.md),
          _Banner(
            icon: Icons.wifi_off_rounded,
            text: notice ?? '当前离线，数据可能不是最新的',
            color: t.amber,
            background: t.amberSoft,
          ),
        ],
        if (overview.isEmpty) ...[
          const SizedBox(height: AppSpacing.md),
          const _EmptyHint(),
        ],
        const SizedBox(height: AppSpacing.lg),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 8,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ScrollReveal(
                    order: 1,
                    child: MetricGrid(
                      overview: overview,
                      trends: trends,
                      insight: insight,
                      onEdit: (id) =>
                          _openMetricEditor(context, ref, overview, id),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: ScrollReveal(
                          order: 3,
                          child: _MealsSection(meals: overview.meals),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.lg),
                      Expanded(
                        child: ScrollReveal(
                          order: 3,
                          child: _WorkoutsSection(workouts: overview.workouts),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (hasExtraMetrics) ...[
              const SizedBox(width: AppSpacing.lg),
              Expanded(
                flex: 4,
                child: Column(
                  children: [
                    ScrollReveal(
                      order: 1,
                      child: _MetricsPanel(
                        overview: overview,
                        insight: insight,
                        excludeKeys: metricGridRawKeys,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
        if (deviceLabel != null && deviceLabel!.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.lg),
          Text(
            '数据设备：$deviceLabel',
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: t.textMuted),
          ),
        ],
      ],
    );
  }
}

class _DesktopDayBar extends StatelessWidget {
  const _DesktopDayBar({
    required this.overview,
    required this.onPrevious,
    required this.onNext,
    required this.onToday,
    required this.onPickDate,
  });

  final Overview overview;
  final VoidCallback onPrevious;
  final VoidCallback? onNext;
  final VoidCallback? onToday;
  final ValueChanged<DateTime> onPickDate;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return LiquidGlass(
      strong: true,
      padding: const EdgeInsets.fromLTRB(18, 11, 10, 11),
      borderRadius: BorderRadius.circular(AppRadius.xl),
      child: Row(
        children: [
          GestureDetector(
            key: dayPickerTriggerKey,
            behavior: HitTestBehavior.opaque,
            onTap: () => _pickDay(context, overview.date, onPickDate),
            onLongPress: () => _pickDay(context, overview.date, onPickDate),
            child: Semantics(
              button: true,
              label: '选择日期',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    fmtDayHeader(overview.date),
                    style: Theme.of(context).textTheme.headlineMedium
                        ?.copyWith(fontSize: 24, height: 1.15),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    overview.isToday ? '今天' : '历史记录',
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: t.textMuted),
                  ),
                ],
              ),
            ),
          ),
          const Spacer(),
          if (!overview.isToday)
            TextButton(onPressed: onToday, child: const Text('回到今天')),
          const SizedBox(width: AppSpacing.xs),
          _SoftIconButton(
            tooltip: '前一天',
            icon: Icons.chevron_left_rounded,
            onPressed: onPrevious,
          ),
          const SizedBox(width: 4),
          _SoftIconButton(
            tooltip: '后一天',
            icon: Icons.chevron_right_rounded,
            onPressed: onNext,
          ),
        ],
      ),
    );
  }
}

class _SoftIconButton extends StatelessWidget {
  const _SoftIconButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Tooltip(
      message: tooltip,
      excludeFromSemantics: true,
      child: SpringPressable(
        onTap: onPressed,
        semanticLabel: tooltip,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        pressedScale: 0.88,
        hoverScale: 1.06,
        hoverColor: t.surface.withValues(alpha: 0.8),
        child: SizedBox.square(
          dimension: 40,
          child: Icon(
            icon,
            size: 21,
            color: onPressed == null ? t.border : t.text,
          ),
        ),
      ),
    );
  }
}

class _MetricsPanel extends StatelessWidget {
  const _MetricsPanel({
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
    return _Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.monitor_heart_rounded, size: 16, color: t.textMuted),
              const SizedBox(width: AppSpacing.xs),
              Text('更多指标', style: Theme.of(context).textTheme.titleMedium),
              const Spacer(),
              Text(
                metrics.isEmpty ? '暂无' : '${metrics.length} 项',
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: t.textMuted),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          BodyMetricGrid(
            overview: overview,
            insight: insight,
            excludeKeys: excludeKeys,
          ),
        ],
      ),
    );
  }
}

class _DaySwitcher extends StatelessWidget {
  const _DaySwitcher({
    required this.overview,
    required this.onPrevious,
    required this.onNext,
    required this.onToday,
    required this.onPickDate,
  });

  final Overview overview;
  final VoidCallback onPrevious;
  final VoidCallback? onNext;
  final VoidCallback? onToday;
  final ValueChanged<DateTime> onPickDate;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final subtitle = overview.isToday ? '今天' : '历史记录';
    return LiquidGlass(
      strong: true,
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 4),
      borderRadius: BorderRadius.circular(AppRadius.xl),
      child: Row(
        children: [
          _SoftIconButton(
            tooltip: '前一天',
            icon: Icons.chevron_left_rounded,
            onPressed: onPrevious,
          ),
          Expanded(
            child: GestureDetector(
              key: dayPickerTriggerKey,
              behavior: HitTestBehavior.opaque,
              onTap: () => _pickDay(context, overview.date, onPickDate),
              onLongPress: () => _pickDay(context, overview.date, onPickDate),
              child: Semantics(
                button: true,
                label: '选择日期',
                child: Column(
                  children: [
                    Text(
                      fmtDayHeader(overview.date),
                      style: Theme.of(context).textTheme.titleLarge
                          ?.copyWith(fontSize: 17),
                    ),
                    const SizedBox(height: 1),
                    onToday == null
                        ? Text(
                            subtitle,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: t.textMuted),
                          )
                        : SpringPressable(
                            onTap: onToday,
                            semanticLabel: '回到今天',
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              child: Text(
                                '$subtitle · 回到今天',
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(color: t.accent),
                              ),
                            ),
                          ),
                  ],
                ),
              ),
            ),
          ),
          _SoftIconButton(
            tooltip: '后一天',
            icon: Icons.chevron_right_rounded,
            onPressed: onNext,
          ),
        ],
      ),
    );
  }
}

class _MealsSection extends StatelessWidget {
  const _MealsSection({required this.meals});

  final List<MealGroup> meals;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final total = meals.fold<double>(0, (sum, meal) => sum + meal.kcal);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SectionHeader(
          icon: Icons.restaurant_menu_rounded,
          title: '饮食',
          trailing: meals.isEmpty ? null : '${fmtKcal(total)} kcal',
        ),
        const SizedBox(height: AppSpacing.sm),
        _Panel(
          padding: EdgeInsets.zero,
          child: meals.isEmpty
              ? const _EmptyRow(text: '还没有饮食记录')
              : Column(
                  children: [
                    for (var i = 0; i < meals.length; i++) ...[
                      if (i > 0) const Divider(height: 1),
                      _MealRow(meal: meals[i]),
                    ],
                  ],
                ),
        ),
        if (meals.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.xs),
          Text(
            '共 ${meals.fold<int>(0, (sum, meal) => sum + meal.items.length)} 项记录',
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: t.textMuted),
          ),
        ],
      ],
    );
  }
}

class _MealRow extends StatelessWidget {
  const _MealRow({required this.meal});

  final MealGroup meal;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                meal.label,
                style: Theme.of(context).textTheme.bodyMedium
                    ?.copyWith(fontWeight: FontWeight.w600),
              ),
              const Spacer(),
              Text(
                '${fmtKcal(meal.kcal)} kcal',
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: t.textMuted),
              ),
            ],
          ),
          if (meal.items.isNotEmpty) ...[
            const SizedBox(height: 3),
            Text(
              meal.items.map((item) => item.content).join(' · '),
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: t.textMuted),
            ),
          ],
        ],
      ),
    );
  }
}

class _WorkoutsSection extends StatelessWidget {
  const _WorkoutsSection({required this.workouts});

  final List<Workout> workouts;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final total = workouts.fold<double>(
      0,
      (sum, item) => sum + (item.kcal ?? 0),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SectionHeader(
          icon: Icons.directions_run_rounded,
          title: '运动',
          trailing: workouts.isEmpty ? null : '${fmtKcal(total)} kcal',
        ),
        const SizedBox(height: AppSpacing.sm),
        _Panel(
          padding: EdgeInsets.zero,
          child: workouts.isEmpty
              ? const _EmptyRow(text: '还没有运动记录')
              : Column(
                  children: [
                    for (var i = 0; i < workouts.length; i++) ...[
                      if (i > 0) const Divider(height: 1),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.md,
                          vertical: AppSpacing.sm,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                workouts[i].name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.bodyMedium,
                              ),
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Text(
                              [
                                if (workouts[i].minutes != null)
                                  '${fmtNumber(workouts[i].minutes)} 分钟',
                                if (workouts[i].kcal != null)
                                  '${fmtKcal(workouts[i].kcal)} kcal',
                              ].join(' · '),
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: t.textMuted),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
        ),
      ],
    );
  }
}

class _MetricsSection extends StatelessWidget {
  const _MetricsSection({
    required this.overview,
    this.insight,
    this.excludeKeys = const <String>{},
  });

  final Overview overview;
  final OverviewInsight? insight;
  final Set<String> excludeKeys;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _SectionHeader(icon: Icons.monitor_heart_rounded, title: '更多指标'),
        const SizedBox(height: AppSpacing.sm),
        BodyMetricGrid(
          overview: overview,
          insight: insight,
          excludeKeys: excludeKeys,
        ),
      ],
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.icon,
    required this.title,
    this.trailing,
  });

  final IconData icon;
  final String title;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Row(
      children: [
        Container(
          width: 28,
          height: 28,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: t.accentSoft.withValues(alpha: 0.76),
            borderRadius: BorderRadius.circular(9),
          ),
          child: Icon(icon, size: 15, color: t.accent),
        ),
        const SizedBox(width: AppSpacing.sm),
        Text(
          title,
          style: Theme.of(context).textTheme.titleMedium
              ?.copyWith(fontSize: 15, fontWeight: FontWeight.w700),
        ),
        const Spacer(),
        if (trailing != null)
          Text(
            trailing!,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: t.textMuted),
          ),
      ],
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({
    required this.child,
    this.padding = const EdgeInsets.all(AppSpacing.md),
    this.role = ContentSurfaceRole.group,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final ContentSurfaceRole role;

  @override
  Widget build(BuildContext context) {
    return ContentSurface(role: role, padding: padding, child: child);
  }
}

class _EmptyRow extends StatelessWidget {
  const _EmptyRow({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.md,
      ),
      child: Row(
        children: [
          Icon(Icons.remove_circle_outline_rounded, size: 15, color: t.border),
          const SizedBox(width: AppSpacing.xs),
          Text(
            text,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: t.textMuted),
          ),
        ],
      ),
    );
  }
}

class _EmptyHint extends StatelessWidget {
  const _EmptyHint();

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return _Panel(
      role: ContentSurfaceRole.notice,
      child: Row(
        children: [
          Icon(Icons.inbox_outlined, size: 20, color: t.textMuted),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              '这一天还没有记录，手表同步或网页记录后会自动汇总。',
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: t.textMuted),
            ),
          ),
        ],
      ),
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({
    required this.icon,
    required this.text,
    required this.color,
    required this.background,
  });

  final IconData icon;
  final String text;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return ContentSurface(
      role: ContentSurfaceRole.notice,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.sm,
      ),
      borderRadius: BorderRadius.circular(AppRadius.sm),
      color: background.withValues(alpha: 0.58),
      child: Row(
        children: [
          Icon(icon, size: 17, color: color),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: Text(
              text,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: color),
            ),
          ),
        ],
      ),
    );
  }
}

Future<void> _pickDay(
  BuildContext context,
  DateTime current,
  ValueChanged<DateTime> onPicked,
) async {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final initial = current.isAfter(today)
      ? today
      : DateTime(current.year, current.month, current.day);
  final picked = await showAdaptiveDatePicker(
    context: context,
    initialDate: initial,
    firstDate: DateTime(today.year - 5),
    lastDate: today,
  );
  if (picked == null) return;
  // 选了同一天不该重新拉一遍数据：日期没变，页面什么都不用做。
  final pickedDay = DateTime(picked.year, picked.month, picked.day);
  final currentDay = DateTime(current.year, current.month, current.day);
  if (pickedDay.isAtSameMomentAs(currentDay)) return;
  onPicked(pickedDay);
}

class _DayEditSheet extends StatefulWidget {
  const _DayEditSheet({required this.overview, required this.current});

  final Overview overview;
  final DayOverride? current;

  @override
  State<_DayEditSheet> createState() => _DayEditSheetState();
}

class _DayEditSheetState extends State<_DayEditSheet> {
  late final TextEditingController _intake;
  late final TextEditingController _burned;
  late final TextEditingController _sleep;
  late final TextEditingController _water;
  late bool _locked;
  String? _validationError;

  @override
  void initState() {
    super.initState();
    final current = widget.current;
    final overview = widget.overview;
    _intake = TextEditingController(
      text: _formatValue(current?.intake ?? overview.energy.intake),
    );
    _burned = TextEditingController(
      text: _formatValue(current?.burned ?? overview.energy.burned),
    );
    _sleep = TextEditingController(
      text: _formatValue(current?.sleepHours ?? overview.sleep.hours),
    );
    _water = TextEditingController(
      text: _formatValue((current?.waterMl ?? overview.waterMl).toDouble()),
    );
    _locked = current?.locked ?? false;
  }

  static String _formatValue(double? value) {
    if (value == null) return '';
    if (value == value.roundToDouble()) return value.round().toString();
    return value.toStringAsFixed(1);
  }

  @override
  void dispose() {
    _intake.dispose();
    _burned.dispose();
    _sleep.dispose();
    _water.dispose();
    super.dispose();
  }

  ({double? value, String? error}) _read(
    TextEditingController controller,
    String label,
  ) {
    final text = controller.text.trim();
    if (text.isEmpty) return (value: null, error: null);
    final value = double.tryParse(text.replaceAll(',', '.'));
    if (value == null || value.isNaN || value.isInfinite || value < 0) {
      return (value: null, error: '请检查$label，必须是大于或等于 0 的数字');
    }
    return (value: value, error: null);
  }

  void _submit() {
    final intake = _read(_intake, '摄入');
    final burned = _read(_burned, '运动消耗');
    final sleep = _read(_sleep, '睡眠');
    final water = _read(_water, '饮水');
    String? error;
    for (final candidate in [
      intake.error,
      burned.error,
      sleep.error,
      water.error,
    ]) {
      if (candidate != null) {
        error = candidate;
        break;
      }
    }
    if (error != null) {
      setState(() => _validationError = error);
      return;
    }
    final override = DayOverride.fromOverview(
      widget.overview,
      intake: intake.value,
      burned: burned.value,
      sleepHours: sleep.value,
      waterMl: water.value?.round(),
      locked: _locked,
    );
    Navigator.of(context).pop(override);
  }

  void _clear() {
    Navigator.of(context)
        .pop(DayOverride.fromOverview(widget.overview, locked: _locked));
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final insets = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: insets),
      child: Container(
        decoration: BoxDecoration(
          color: t.surface,
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(AppRadius.xxl),
          ),
          border: Border.all(color: t.border),
        ),
        padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    decoration: BoxDecoration(
                      color: t.border,
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  '修正这一天的数据',
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontSize: 17, fontWeight: FontWeight.w700),
                ),
                Text(
                  '${fmtDayHeader(widget.overview.date)} · 新数据入库后会自动覆盖未锁定的修正',
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: t.textMuted),
                ),
                const SizedBox(height: AppSpacing.md),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final twoColumns = constraints.maxWidth >= 420;
                    final fields = <Widget>[
                      _sheetField(_intake, '摄入', 'kcal'),
                      _sheetField(_burned, '运动消耗', 'kcal'),
                      _sheetField(_sleep, '睡眠', '小时'),
                      _sheetField(_water, '饮水', 'ml'),
                    ];
                    if (!twoColumns) {
                      return Column(
                        children: [
                          for (var i = 0; i < fields.length; i++) ...[
                            if (i > 0) const SizedBox(height: AppSpacing.sm),
                            fields[i],
                          ],
                        ],
                      );
                    }
                    return Column(
                      children: [
                        Row(
                          children: [
                            Expanded(child: fields[0]),
                            const SizedBox(width: AppSpacing.sm),
                            Expanded(child: fields[1]),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        Row(
                          children: [
                            Expanded(child: fields[2]),
                            const SizedBox(width: AppSpacing.sm),
                            Expanded(child: fields[3]),
                          ],
                        ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: AppSpacing.sm),
                if (_validationError != null) ...[
                  Text(
                    _validationError!,
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: t.danger),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                ],
                Row(
                  children: [
                    Icon(
                      _locked ? Icons.lock_rounded : Icons.lock_open_rounded,
                      size: 17,
                      color: _locked ? t.accent : t.textMuted,
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Expanded(
                      child: Text(
                        '锁定修正',
                        style: Theme.of(context).textTheme.bodyMedium
                            ?.copyWith(fontWeight: FontWeight.w600),
                      ),
                    ),
                    Switch.adaptive(
                      value: _locked,
                      onChanged: (value) => setState(() => _locked = value),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xs),
                Row(
                  children: [
                    TextButton(onPressed: _clear, child: const Text('清除修正')),
                    const Spacer(),
                    FilledButton(onPressed: _submit, child: const Text('保存')),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _sheetField(
    TextEditingController controller,
    String label,
    String unit,
  ) {
    return TextField(
      controller: controller,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [
        TextInputFormatter.withFunction((oldValue, newValue) {
          if (newValue.text.isEmpty ||
              RegExp(r'^\d*(?:[.,]\d*)?$').hasMatch(newValue.text)) {
            return newValue;
          }
          return oldValue;
        }),
      ],
      onChanged: (_) {
        if (_validationError != null) {
          setState(() => _validationError = null);
        }
      },
      decoration: InputDecoration(
        labelText: label,
        suffixText: unit,
        isDense: true,
      ),
    );
  }
}
