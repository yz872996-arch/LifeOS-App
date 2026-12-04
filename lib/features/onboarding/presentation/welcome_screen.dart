import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/ui/brand_mark.dart';
import '../../../core/ui/liquid_glass.dart';
import '../../../core/ui/motion.dart';
import '../../sources/application/sources_controller.dart';
import '../../sources/domain/device_probe.dart';
import '../../sources/domain/fit_models.dart';
import '../application/welcome_controller.dart';

/// First launch probes the device automatically and keeps the result local.
class WelcomeScreen extends ConsumerWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final async = ref.watch(sourcesProvider);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: LifeScrollSmoother(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: PageReveal(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Align(
                          alignment: Alignment.centerLeft,
                          child: LiquidGlass(
                            padding: const EdgeInsets.fromLTRB(10, 8, 14, 8),
                            borderRadius: BorderRadius.circular(AppRadius.pill),
                            child: const BrandMark(size: 28),
                          ),
                        ),
                        const SizedBox(height: 34),
                        Text(
                          '先看看这台设备能做什么',
                          style: Theme.of(context).textTheme.headlineMedium
                              ?.copyWith(
                                fontSize: 32,
                                height: 1.16,
                                fontWeight: FontWeight.w800,
                              ),
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        Text(
                          '首次打开会自动检查健康通道和系统能力。检测只在本机完成，结果用于给出最合适的接入路径。',
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(color: t.textMuted, height: 1.65),
                        ),
                        const SizedBox(height: 22),
                        async.when(
                          loading: () => const _Detecting(),
                          error: (_, _) => _ProbeError(
                            onRetry: () => ref.invalidate(sourcesProvider),
                          ),
                          data: (state) => _Summary(state: state),
                        ),
                        const SizedBox(height: 22),
                        SpringActionButton(
                          label: '登录或注册',
                          icon: Icons.login_rounded,
                          onPressed: () async {
                            await ref
                                .read(welcomeDoneProvider.notifier)
                                .complete();
                            if (context.mounted) context.go('/auth');
                          },
                        ),
                        const SizedBox(height: 7),
                        TextButton.icon(
                          onPressed: () => ref.invalidate(sourcesProvider),
                          icon: const Icon(Icons.refresh_rounded, size: 16),
                          label: const Text('重新检测'),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          '登录后仍可在「设置 · 数据」重新评估。',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: t.textMuted),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Detecting extends StatelessWidget {
  const _Detecting();

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return ContentSurface(
      role: ContentSurfaceRole.group,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const SurfaceIcon(
                icon: Icons.radar_rounded,
                size: 38,
                iconSize: 19,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '正在检测本机能力',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '系统版本、健康入口、蓝牙与配套应用',
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: t.textMuted),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.pill),
            child: LifeBufferBar(
              height: 5,
              trackColor: t.surfaceAlt,
              color: t.accent,
            ),
          ),
        ],
      ),
    );
  }
}

class _ProbeError extends StatelessWidget {
  const _ProbeError({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return ContentSurface(
      role: ContentSurfaceRole.notice,
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          SurfaceIcon(
            icon: Icons.info_outline_rounded,
            color: t.amber,
            size: 36,
            iconSize: 18,
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              '这次没检测成功，不影响继续配对。',
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: t.textMuted),
            ),
          ),
          TextButton(onPressed: onRetry, child: const Text('重试')),
        ],
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({required this.state});

  final SourcesState state;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final probe = state.probe;
    final result = state.assessment;
    final color = switch (result.verdict) {
      FitVerdict.ready => t.accent,
      FitVerdict.conditional => t.amber,
      FitVerdict.blocked => t.danger,
    };

    return ContentSurface(
      role: ContentSurfaceRole.hero,
      padding: const EdgeInsets.all(18),
      highlight: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SurfaceIcon(
                icon: probe.isWindows
                    ? Icons.desktop_windows_rounded
                    : probe.isIOS
                    ? Icons.phone_iphone_rounded
                    : Icons.phone_android_rounded,
                size: 39,
                iconSize: 19,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      probe.displayName.isEmpty ? '这台设备' : probe.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium
                          ?.copyWith(fontSize: 15),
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
                  '可行性 ${result.score}',
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: color, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              SizedBox.square(
                dimension: 78,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox.expand(
                      child: CircularProgressIndicator(
                        value: result.score / 100,
                        strokeWidth: 7,
                        strokeCap: StrokeCap.round,
                        backgroundColor: t.surfaceAlt,
                        color: color,
                      ),
                    ),
                    Text(
                      '${result.score}',
                      style: TextStyle(
                        fontSize: 25,
                        height: 1,
                        fontWeight: FontWeight.w800,
                        color: color,
                        letterSpacing: 0,
                      ),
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
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.1),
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
                    const SizedBox(height: 6),
                    Text(
                      result.headline,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: t.text,
                        height: 1.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              for (final item in _capabilities(probe)) _CapChip(item: item),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.sm,
              vertical: AppSpacing.sm,
            ),
            decoration: BoxDecoration(
              color: t.surfaceAlt.withValues(alpha: 0.66),
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            child: Row(
              children: [
                Icon(Icons.alt_route_rounded, size: 15, color: color),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '首选通道：${result.primaryPath}',
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: t.textMuted),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<_Capability> _capabilities(DeviceProbe probe) {
    if (probe.isIOS) {
      return const [_Capability('Marrow 云同步', true)];
    }
    if (probe.isWindows) {
      return const [_Capability('电脑不采集健康数据', null, always: true)];
    }
    return [
      _Capability('健康连接', probe.healthConnect),
      _Capability('荣耀运动', probe.honorHealth),
      _Capability('华为运动', probe.huaweiHealth),
      _Capability('小米运动', probe.xiaomiHealth),
      _Capability('蓝牙', probe.bluetooth),
    ];
  }
}

class _Capability {
  const _Capability(this.label, this.value, {this.always = false});

  final String label;
  final bool? value;
  final bool always;
}

class _CapChip extends StatelessWidget {
  const _CapChip({required this.item});

  final _Capability item;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final (text, color) = item.always
        ? ('不适用', t.textMuted)
        : switch (item.value) {
            true => ('可用', t.accent),
            false => ('未安装', t.textMuted),
            null => ('未知', t.amber),
          };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: t.surfaceAlt.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            item.label,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: t.textMuted),
          ),
          const SizedBox(width: 4),
          Text(
            text,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: color, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}
