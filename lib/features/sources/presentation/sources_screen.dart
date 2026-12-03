import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/ui/detail_scaffold.dart';
import '../../../core/ui/error_text.dart';
import '../../../core/ui/liquid_glass.dart';
import '../../../core/ui/motion.dart';
import '../../dashboard/application/overview_controller.dart';
import '../application/phone_health_controller.dart';
import '../application/sources_controller.dart';
import '../domain/device_probe.dart';
import '../domain/fit_models.dart';

class SourcesScreen extends ConsumerWidget {
  const SourcesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(sourcesProvider);

    return DetailScaffold(
      title: '数据来源',
      subtitle: '检查本机能力并评估接入路径',
      actions: [
        IconButton(
          tooltip: '重新检测',
          onPressed: () => ref.read(sourcesProvider.notifier).reProbe(),
          icon: const Icon(Icons.refresh_rounded, size: 19),
        ),
      ],
      child: async.when(
        loading: () => const _Centered(child: _Loading()),
        error: (error, _) => _Centered(
          child: _LoadError(
            message: userFacingError(error, fallback: '设备能力检测失败，请稍后重试'),
            onRetry: () => ref.invalidate(sourcesProvider),
          ),
        ),
        data: (state) => _Content(state: state),
      ),
    );
  }
}

class _Centered extends StatelessWidget {
  const _Centered({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.page),
          child: child,
        ),
      ),
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        LifeLoader(size: 20, strokeWidth: 2, color: t.textMuted),
        const SizedBox(height: AppSpacing.md),
        Text(
          '正在检测本机能力',
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: t.textMuted),
        ),
      ],
    );
  }
}

class _LoadError extends StatelessWidget {
  const _LoadError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.sensors_off_rounded, size: 32, color: t.textMuted),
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
    );
  }
}

class _Content extends ConsumerWidget {
  const _Content({required this.state});

  final SourcesState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.read(sourcesProvider.notifier);
    return LifeRefreshIndicator(
      onRefresh: controller.reProbe,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= AppBreakpoints.wideContent;
          final maxWidth =
              constraints.maxWidth >= AppBreakpoints.fullWidthContent
              ? AppSpacing.desktopMaxContentWidth
              : wide
              ? 1040.0
              : AppSpacing.maxContentWidth;
          final padding = wide ? AppSpacing.desktopPage : AppSpacing.page;
          final primary = <Widget>[
            ScrollReveal(
              order: 0,
              child: _DeviceCard(
                probe: state.probe,
                onReprobe: controller.reProbe,
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            const ScrollReveal(order: 1, child: _MarrowSyncCard()),
            const SizedBox(height: AppSpacing.lg),
            const ScrollReveal(order: 2, child: _PhoneHealthCard()),
            const SizedBox(height: AppSpacing.lg),
            ScrollReveal(
              order: 3,
              child: _AnswerCard(
                answers: state.answers,
                onChanged: controller.updateAnswers,
              ),
            ),
          ];
          final result = ScrollReveal(
            order: 1,
            child: _ResultCard(
              state: state,
              onExplain: controller.explainWithAi,
            ),
          );
          return LifeScrollSmoother(
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.only(bottom: AppSpacing.xl),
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
                      child: wide
                          ? Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  flex: 5,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: primary,
                                  ),
                                ),
                                const SizedBox(width: AppSpacing.lg),
                                Expanded(flex: 7, child: result),
                              ],
                            )
                          : Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                ...primary,
                                const SizedBox(height: AppSpacing.lg),
                                result,
                              ],
                            ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _DeviceCard extends StatelessWidget {
  const _DeviceCard({required this.probe, required this.onReprobe});

  final DeviceProbe probe;
  final Future<void> Function() onReprobe;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final rows = <_ProbeData>[
      if (probe.isAndroid) ...[
        _ProbeData('Google Play 服务', probe.playServices, 'Health Connect 依赖'),
        _ProbeData('Health Connect', probe.healthConnect, '系统健康库'),
        _ProbeData('荣耀运动健康', probe.honorHealth, '荣耀数据来源'),
        _ProbeData('华为运动健康', probe.huaweiHealth, '华为数据来源'),
        _ProbeData('小米运动健康', probe.xiaomiHealth, '小米数据来源'),
        _ProbeData('蓝牙', probe.bluetooth, '标准设备直连'),
      ] else if (probe.isIOS)
        const _ProbeData('苹果健康', null, 'Marrow 云端同步', status: '云端')
      else
        const _ProbeData('健康数据', null, '电脑不产生健康数据'),
    ];

    return _Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: t.surfaceAlt,
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                ),
                child: Icon(
                  probe.isWindows
                      ? Icons.desktop_windows_rounded
                      : probe.isIOS
                      ? Icons.phone_iphone_rounded
                      : Icons.phone_android_rounded,
                  size: 20,
                  color: t.textMuted,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      probe.displayName.isEmpty ? '当前设备' : probe.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      [
                        probe.platform.toUpperCase(),
                        if (probe.osVersion.isNotEmpty) probe.osVersion,
                      ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: t.textMuted),
                    ),
                  ],
                ),
              ),
              TextButton.icon(
                onPressed: () => onReprobe(),
                icon: const Icon(Icons.refresh_rounded, size: 16),
                label: const Text('重新检测'),
              ),
            ],
          ),
          if (!probe.nativeAvailable && !probe.isWindows) ...[
            const SizedBox(height: AppSpacing.sm),
            _Banner(
              icon: Icons.info_outline_rounded,
              color: t.amber,
              background: t.amberSoft,
              text: probe.error ?? '部分能力无法探测，评估会按保守情况处理',
            ),
          ],
          const SizedBox(height: AppSpacing.sm),
          const Divider(height: 1),
          for (final row in rows) _ProbeRow(data: row),
        ],
      ),
    );
  }
}

class _ProbeData {
  const _ProbeData(this.label, this.value, this.hint, {this.status});

  final String label;
  final bool? value;
  final String hint;
  final String? status;
}

class _ProbeRow extends StatelessWidget {
  const _ProbeRow({required this.data});

  final _ProbeData data;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final (label, color, icon) = data.status != null
        ? (data.status!, t.textMuted, Icons.cloud_sync_rounded)
        : switch (data.value) {
            true => ('可用', t.accent, Icons.check_circle_rounded),
            false => ('未检测到', t.textMuted, Icons.remove_circle_outline_rounded),
            null => ('未知', t.amber, Icons.help_outline_rounded),
          };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Row(
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: Text(
              data.label,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
          Text(
            data.hint,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: t.textMuted),
          ),
          const SizedBox(width: AppSpacing.sm),
          SizedBox(
            width: 64,
            child: Text(
              label,
              textAlign: TextAlign.right,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: color, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

class _MarrowSyncCard extends ConsumerWidget {
  const _MarrowSyncCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final overview = ref.watch(effectiveOverviewProvider);
    final refreshing = ref.watch(overviewRefreshingProvider);
    final metrics = overview.value?.metrics ?? const [];
    final count = metrics.where((m) => m.value != null).length;
    return _Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: t.surfaceAlt,
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                ),
                child: Icon(
                  Icons.cloud_sync_rounded,
                  size: 20,
                  color: count > 0 ? t.accent : t.textMuted,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Marrow 云同步',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    Text(
                      '由 Marrow Automations 自动推送',
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: t.textMuted),
                    ),
                  ],
                ),
              ),
              _Meta(
                icon: count > 0
                    ? Icons.check_circle_rounded
                    : Icons.hourglass_top_rounded,
                text: count > 0 ? '已同步' : '等待数据',
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            '苹果健康可由本机直接读取，也可继续由 iPhone 上的 Marrow 云端推送。',
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: t.textMuted),
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.md,
            runSpacing: AppSpacing.xs,
            children: [
              if (count > 0)
                _Meta(icon: Icons.monitor_heart_rounded, text: '当天 $count 项指标'),
              const _Meta(
                icon: Icons.schedule_rounded,
                text: '按 Marrow 计划自动更新',
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: refreshing ? null : () => _refresh(context, ref),
              icon: refreshing
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.refresh_rounded, size: 16),
              label: Text(refreshing ? '正在刷新' : '刷新数据'),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _refresh(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final message = await ref.read(overviewProvider.notifier).refresh();
    if (!context.mounted) return;
    messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message ?? '数据已更新'),
          duration: const Duration(seconds: 2),
        ),
      );
  }
}

class _PhoneHealthCard extends ConsumerWidget {
  const _PhoneHealthCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final async = ref.watch(phoneHealthProvider);
    return _Panel(
      child: async.when(
        loading: () => const Padding(
          padding: EdgeInsets.symmetric(vertical: AppSpacing.sm),
          child: LifeBufferBar(height: 2),
        ),
        error: (error, _) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('手机自身采集', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: AppSpacing.xs),
            Text(
              error.toString(),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: t.amber,
              ),
            ),
          ],
        ),
        data: (state) {
          final status = state.status;
          final ios = status.platform == 'ios';
          // Apple 只对付费开发者账号签发 HealthKit entitlement；
          // 免费签名（Sideloadly / 个人 Team）装上去会直接报
          // "Missing com.apple.developer.healthkit entitlement"。
          final needsPaidAccount = ios && !status.permissionGranted;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (needsPaidAccount) ...[
                Container(
                  padding: const EdgeInsets.fromLTRB(11, 9, 11, 9),
                  margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                  decoration: BoxDecoration(
                    color: t.amber.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                    border: Border.all(
                      color: t.amber.withValues(alpha: 0.28),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.info_outline_rounded,
                        size: 15,
                        color: t.amber,
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      Expanded(
                        child: Text(
                          '需付费 Apple 开发者账号（¥688/年）。免费签名会被系统拒绝。'
                          '现在用上方的 Marrow 自动化就够了，这里可以不管。',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: t.amber, height: 1.5),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: t.surfaceAlt,
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                    ),
                    child: Icon(
                      Icons.directions_walk_rounded,
                      size: 20,
                      color: status.enabled ? t.accent : t.textMuted,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '手机自身采集',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        Text(
                          ios
                              ? '从 HealthKit 读取当天的步数、心率与活动消耗'
                              : '系统计步器 + 前台服务',
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: t.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Switch.adaptive(
                    value: status.enabled,
                    onChanged: (enabled) => _toggle(context, ref, enabled),
                  ),
                ],
              ),
              if (!status.supported) ...[
                const SizedBox(height: AppSpacing.sm),
                Text(
                  status.error ?? '当前设备不支持本机采集',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: t.amber,
                  ),
                ),
              ],
              if (status.enabled) ...[
                const SizedBox(height: AppSpacing.sm),
                Wrap(
                  spacing: AppSpacing.md,
                  runSpacing: AppSpacing.xs,
                  children: [
                    _Meta(
                      icon: Icons.event_available_rounded,
                      text: '已记录 ${status.daysRecorded} 天',
                    ),
                    if (status.lastDay != null)
                      _Meta(
                        icon: Icons.update_rounded,
                        text: '最近 ${status.lastDay}',
                      ),
                    if (!status.permissionGranted)
                      _Meta(
                        icon: Icons.lock_outline_rounded,
                        text: '需要健康数据权限',
                      ),
                  ],
                ),
              ],
              if (state.notice != null) ...[
                const SizedBox(height: AppSpacing.sm),
                Text(
                  state.notice!,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: t.amber,
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.xs,
                children: [
                  OutlinedButton.icon(
                    onPressed: status.enabled && !state.syncing
                        ? () => ref.read(phoneHealthProvider.notifier).syncNow()
                        : null,
                    icon: state.syncing
                        ? const LifeLoader(size: 14, strokeWidth: 2)
                        : const Icon(Icons.sync_rounded, size: 16),
                    label: Text(state.syncing ? '正在同步' : '同步今天'),
                  ),
                  if (ios)
                    TextButton.icon(
                      onPressed: () =>
                          ref.read(phoneHealthProvider.notifier).openSettings(),
                      icon: const Icon(Icons.open_in_new_rounded, size: 15),
                      label: const Text('打开健康权限'),
                    ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _toggle(
    BuildContext context,
    WidgetRef ref,
    bool enabled,
  ) async {
    final controller = ref.read(phoneHealthProvider.notifier);
    final error = enabled
        ? await controller.enable()
        : await controller.disable();
    if (error == null || !context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error)));
  }
}

class _AnswerCard extends StatefulWidget {
  const _AnswerCard({required this.answers, required this.onChanged});

  final FitAnswers answers;
  final ValueChanged<FitAnswers> onChanged;

  @override
  State<_AnswerCard> createState() => _AnswerCardState();
}

class _AnswerCardState extends State<_AnswerCard> {
  late final TextEditingController _model = TextEditingController(
    text: widget.answers.deviceName,
  );

  @override
  void didUpdateWidget(covariant _AnswerCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    final next = widget.answers.deviceName;
    if (oldWidget.answers.deviceName == next || _model.text == next) return;
    _model.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: next.length),
    );
  }

  @override
  void dispose() {
    _model.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final a = widget.answers;
    return _Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('接入目标', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: AppSpacing.xs),
          Text(
            '这里只评估接入方案，不会切换实际数据源；'
            '实际采集在下方「手机自身采集」开关里。',
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: t.textMuted),
          ),
          const SizedBox(height: AppSpacing.md),
          Text('设备品牌', style: _labelStyle(context)),
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              for (final vendor in FitVendor.values)
                ChoiceChip(
                  label: Text(vendor.label),
                  selected: a.vendor == vendor,
                  showCheckmark: false,
                  onSelected: (_) =>
                      widget.onChanged(a.copyWith(vendor: vendor)),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Text('型号（可选）', style: _labelStyle(context)),
          const SizedBox(height: AppSpacing.xs),
          TextField(
            controller: _model,
            textInputAction: TextInputAction.done,
            maxLength: 40,
            decoration: const InputDecoration(
              hintText: '例如 小米手环 9、华为 WATCH GT 5',
              counterText: '',
            ),
            onChanged: (value) =>
                widget.onChanged(a.copyWith(deviceName: value)),
          ),
          const SizedBox(height: AppSpacing.md),
          Text('需要哪些数据', style: _labelStyle(context)),
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              for (final metric in FitMetric.values)
                FilterChip(
                  label: Text(metric.label),
                  selected: a.metrics.contains(metric),
                  showCheckmark: false,
                  onSelected: (selected) {
                    final next = Set<FitMetric>.from(a.metrics);
                    if (selected) {
                      next.add(metric);
                    } else {
                      next.remove(metric);
                    }
                    widget.onChanged(a.copyWith(metrics: next));
                  },
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Text('同步时效', style: _labelStyle(context)),
          const SizedBox(height: AppSpacing.xs),
          SegmentedButton<FitLatency>(
            showSelectedIcon: false,
            expandedInsets: EdgeInsets.zero,
            segments: [
              for (final item in FitLatency.values)
                ButtonSegment(value: item, label: Text(item.label)),
            ],
            selected: {a.latency},
            onSelectionChanged: (value) =>
                widget.onChanged(a.copyWith(latency: value.first)),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            a.latency.hint,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: t.textMuted),
          ),
          const SizedBox(height: AppSpacing.md),
          Text('有没有企业主体', style: _labelStyle(context)),
          const SizedBox(height: AppSpacing.xs),
          SegmentedButton<EntityStatus>(
            showSelectedIcon: false,
            expandedInsets: EdgeInsets.zero,
            segments: [
              for (final item in EntityStatus.values)
                ButtonSegment(value: item, label: Text(item.label)),
            ],
            selected: {a.entity},
            onSelectionChanged: (value) =>
                widget.onChanged(a.copyWith(entity: value.first)),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            '华为、小米的部分高阶数据只对企业开发者开放。',
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: t.textMuted),
          ),
          const SizedBox(height: AppSpacing.md),
          Text('设备已经绑到这台手机了吗', style: _labelStyle(context)),
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            spacing: AppSpacing.xs,
            children: [
              for (final option in const [
                (true, '已绑定'),
                (false, '还没'),
                (null, '不确定'),
              ])
                ChoiceChip(
                  label: Text(option.$2),
                  selected: a.pairedToPhone == option.$1,
                  showCheckmark: false,
                  onSelected: (_) => widget.onChanged(
                    a.copyWith(
                      pairedToPhone: option.$1,
                      clearPaired: option.$1 == null,
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  TextStyle? _labelStyle(BuildContext context) {
    return Theme.of(context).textTheme.bodySmall
        ?.copyWith(color: context.tokens.textMuted);
  }
}

class _ResultCard extends StatelessWidget {
  const _ResultCard({required this.state, required this.onExplain});

  final SourcesState state;
  final Future<void> Function() onExplain;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final result = state.assessment;
    final color = switch (result.verdict) {
      FitVerdict.ready => t.accent,
      FitVerdict.conditional => t.amber,
      FitVerdict.blocked => t.danger,
    };

    return ContentSurface(
      padding: const EdgeInsets.all(18),
      highlight: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const SurfaceIcon(
                icon: Icons.fact_check_rounded,
                size: 32,
                iconSize: 17,
              ),
              const SizedBox(width: AppSpacing.sm),
              Text(
                '可行性评估',
                style: Theme.of(context).textTheme.titleMedium
                    ?.copyWith(fontSize: 15),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: t.surfaceAlt.withValues(alpha: 0.82),
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
                child: Text(
                  result.confidence == 'high'
                      ? '依据充分'
                      : result.confidence == 'medium'
                      ? '部分推断'
                      : '信息不足',
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: t.textMuted),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              SizedBox.square(
                dimension: 92,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox.expand(
                      child: CircularProgressIndicator(
                        value: result.score / 100,
                        strokeWidth: 8,
                        strokeCap: StrokeCap.round,
                        backgroundColor: t.surfaceAlt,
                        color: color,
                      ),
                    ),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '${result.score}',
                          style: TextStyle(
                            fontSize: 28,
                            height: 1,
                            fontWeight: FontWeight.w800,
                            color: color,
                            letterSpacing: 0,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '/ 100',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: t.textMuted, fontSize: 11),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.sm,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.11),
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                      ),
                      child: Text(
                        result.verdict.label,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: color,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      result.headline,
                      style: Theme.of(context).textTheme.bodyMedium
                          ?.copyWith(fontWeight: FontWeight.w600, height: 1.45),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.md,
            runSpacing: AppSpacing.xxs,
            children: [
              _Meta(
                icon: Icons.schedule_rounded,
                text: result.effortDaysMax <= 1
                    ? '开发量：确认型号后估算'
                    : '开发量：${result.effortDaysMin}-${result.effortDaysMax} 人日',
              ),
              _Meta(
                icon: Icons.alt_route_rounded,
                text: '首选：${result.primaryPath}',
              ),
              _Meta(
                icon: Icons.shield_outlined,
                text: '兜底：${result.fallbackPath}',
              ),
            ],
          ),
          if (result.paths.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.md),
            const Divider(height: 1),
            const SizedBox(height: AppSpacing.sm),
            Text('通道对比', style: _sectionStyle(context)),
            const SizedBox(height: AppSpacing.xs),
            for (final path in result.paths) _PathRow(path: path),
          ],
          if (result.findings.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.md),
            const Divider(height: 1),
            const SizedBox(height: AppSpacing.sm),
            Text('判断依据', style: _sectionStyle(context)),
            const SizedBox(height: AppSpacing.xs),
            for (final finding in result.findings)
              _FindingRow(finding: finding),
          ],
          if (result.nextSteps.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.md),
            const Divider(height: 1),
            const SizedBox(height: AppSpacing.sm),
            Text('下一步', style: _sectionStyle(context)),
            const SizedBox(height: AppSpacing.xs),
            for (var i = 0; i < result.nextSteps.length; i++)
              _StepRow(index: i + 1, text: result.nextSteps[i]),
          ],
          const SizedBox(height: AppSpacing.lg),
          _AiCard(state: state, onExplain: onExplain),
        ],
      ),
    );
  }

  TextStyle? _sectionStyle(BuildContext context) {
    return Theme.of(context).textTheme.bodySmall?.copyWith(
      fontWeight: FontWeight.w600,
      color: context.tokens.textMuted,
    );
  }
}

class _Meta extends StatelessWidget {
  const _Meta({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: t.textMuted),
        const SizedBox(width: 3),
        Text(
          text,
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: t.textMuted),
        ),
      ],
    );
  }
}

class _PathRow extends StatelessWidget {
  const _PathRow({required this.path});

  final FitPath path;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final (icon, color) = switch (path.status) {
      PathStatus.available => (Icons.check_circle_rounded, t.accent),
      PathStatus.conditional => (Icons.pending_rounded, t.amber),
      PathStatus.blocked => (Icons.block_rounded, t.danger),
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(icon, size: 16, color: color),
          ),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  path.name,
                  style: Theme.of(context).textTheme.bodyMedium
                      ?.copyWith(fontWeight: FontWeight.w600),
                ),
                Text(
                  path.detail,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: t.textMuted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FindingRow extends StatelessWidget {
  const _FindingRow({required this.finding});

  final FitFinding finding;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final (icon, color) = switch (finding.level) {
      FindingLevel.good => (Icons.check_circle_rounded, t.accent),
      FindingLevel.info => (Icons.info_outline_rounded, t.info),
      FindingLevel.warn => (Icons.warning_amber_rounded, t.amber),
      FindingLevel.blocker => (Icons.error_outline_rounded, t.danger),
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(icon, size: 16, color: color),
          ),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  finding.title,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: finding.level == FindingLevel.blocker
                        ? t.danger
                        : t.text,
                  ),
                ),
                Text(
                  finding.detail,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: t.textMuted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StepRow extends StatelessWidget {
  const _StepRow({required this.index, required this.text});

  final int index;
  final String text;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 18,
            height: 18,
            margin: const EdgeInsets.only(top: 1),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: t.surfaceAlt,
              borderRadius: BorderRadius.circular(9),
            ),
            child: Text(
              '$index',
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(fontSize: 11, color: t.textMuted),
            ),
          ),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: Text(text, style: Theme.of(context).textTheme.bodyMedium),
          ),
        ],
      ),
    );
  }
}

class _AiCard extends StatelessWidget {
  const _AiCard({required this.state, required this.onExplain});

  final SourcesState state;
  final Future<void> Function() onExplain;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final ai = state.ai;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: t.surfaceAlt,
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.auto_awesome_rounded, size: 16, color: t.info),
              const SizedBox(width: AppSpacing.xs),
              Text('AI 解读', style: Theme.of(context).textTheme.titleMedium),
              const Spacer(),
              if (ai?.model != null)
                Text(
                  ai!.model!,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: t.textMuted),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'AI 只负责解释上面的检测结果，评分和结论由本地规则给出。',
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: t.textMuted),
          ),
          if (state.aiLoading) ...[
            const SizedBox(height: AppSpacing.md),
            Row(
              children: [
                LifeLoader(size: 14, strokeWidth: 2, color: t.textMuted),
                const SizedBox(width: AppSpacing.xs),
                Text(
                  '正在整理',
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: t.textMuted),
                ),
              ],
            ),
          ],
          if (state.aiNotice != null) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(
              state.aiNotice!,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: t.amber),
            ),
          ],
          if (ai != null) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(ai.summary, style: Theme.of(context).textTheme.bodyMedium),
            if (ai.why.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.xs),
              Text(
                ai.why,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: t.textMuted),
              ),
            ],
            if (ai.risks.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(
                '风险',
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(fontWeight: FontWeight.w600),
              ),
              for (final risk in ai.risks)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    '· $risk',
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: t.textMuted),
                  ),
                ),
            ],
            if (ai.steps.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(
                '建议顺序',
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(fontWeight: FontWeight.w600),
              ),
              for (final step in ai.steps)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    '· $step',
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: t.textMuted),
                  ),
                ),
            ],
          ],
          const SizedBox(height: AppSpacing.sm),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: state.aiLoading ? null : () => onExplain(),
              icon: const Icon(Icons.auto_awesome_rounded, size: 16),
              label: Text(ai == null ? '生成解读' : '重新解读'),
            ),
          ),
        ],
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ContentSurface(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: child,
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
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(AppRadius.sm),
      ),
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
