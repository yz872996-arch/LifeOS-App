import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/ui/detail_scaffold.dart';
import '../../../core/ui/liquid_glass.dart';
import '../../../core/ui/motion.dart';
import '../application/update_controller.dart';

class UpdatesScreen extends ConsumerStatefulWidget {
  const UpdatesScreen({super.key});

  @override
  ConsumerState<UpdatesScreen> createState() => _UpdatesScreenState();
}

class _UpdatesScreenState extends ConsumerState<UpdatesScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(updateProvider.notifier).checkLatest(silent: true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(updateProvider);
    return DetailScaffold(
      title: '应用更新',
      subtitle: '保持客户端为最新版本',
      actions: [
        IconButton(
          tooltip: '检查更新',
          onPressed: () => ref.read(updateProvider.notifier).checkLatest(),
          icon: const Icon(Icons.refresh_rounded, size: 19),
        ),
      ],
      child: async.when(
        loading: () =>
            const Center(child: LifeLoader(size: 22, strokeWidth: 2)),
        error: (error, _) => _Centered(
          child: Text(error.toString(), textAlign: TextAlign.center),
        ),
        data: (state) => LifeRefreshIndicator(
          onRefresh: () => ref.read(updateProvider.notifier).checkLatest(),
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
                          child: _UpdateBody(state: state, wide: wide),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _UpdateBody extends ConsumerWidget {
  const _UpdateBody({required this.state, required this.wide});

  final UpdateState state;
  final bool wide;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final primary = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ScrollReveal(order: 0, child: _VersionCard(state: state)),
        const SizedBox(height: AppSpacing.md),
        ScrollReveal(order: 1, child: _ReleaseStatusCard(state: state)),
      ],
    );
    final secondary = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ScrollReveal(order: 1, child: _ReleaseInfoCard(state: state)),
        const SizedBox(height: AppSpacing.md),
        ScrollReveal(order: 2, child: _InstallGuideCard(state: state)),
      ],
    );
    if (!wide) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          primary,
          const SizedBox(height: AppSpacing.md),
          secondary,
        ],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(flex: 6, child: primary),
        const SizedBox(width: AppSpacing.lg),
        Expanded(flex: 4, child: secondary),
      ],
    );
  }
}

class _VersionCard extends StatelessWidget {
  const _VersionCard({required this.state});

  final UpdateState state;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return _Panel(
      child: Row(
        children: [
          SurfaceIcon(
            icon: state.platform == 'windows'
                ? Icons.desktop_windows_rounded
                : Icons.phone_android_rounded,
            color: t.textMuted,
            size: 48,
            iconSize: 23,
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '当前版本',
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: t.textMuted),
                ),
                const SizedBox(height: 2),
                Text(
                  '${state.currentVersion} (${state.currentBuild})',
                  style: Theme.of(context).textTheme.titleLarge
                      ?.copyWith(fontSize: 18),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.sm,
              vertical: AppSpacing.xxs,
            ),
            decoration: BoxDecoration(
              color: t.surfaceAlt,
              borderRadius: BorderRadius.circular(AppRadius.sm),
            ),
            child: Text(
              state.platform.toUpperCase(),
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

class _ReleaseStatusCard extends ConsumerWidget {
  const _ReleaseStatusCard({required this.state});

  final UpdateState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final release = state.release;
    final statusColor = state.hasUpdate ? t.info : t.accent;
    return _Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SurfaceIcon(
                icon: state.hasUpdate
                    ? Icons.system_update_alt_rounded
                    : Icons.verified_rounded,
                color: statusColor,
                size: 40,
                iconSize: 20,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      state.checking
                          ? '正在检查服务器'
                          : state.hasUpdate
                          ? '发现新版本'
                          : state.checked
                          ? '当前已是最新版本'
                          : '检查是否有新版本',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      state.hasUpdate
                          ? '版本 ${release!.version}'
                          : state.checked
                          ? '暂时不需要更新'
                          : '连接服务器获取最近的发布信息',
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: t.textMuted),
                    ),
                  ],
                ),
              ),
              if (state.checking) const LifeLoader(size: 16, strokeWidth: 2),
            ],
          ),
          if (state.hasUpdate) ...[
            const SizedBox(height: AppSpacing.md),
            Wrap(
              spacing: AppSpacing.md,
              runSpacing: AppSpacing.xs,
              children: [
                _Meta(
                  icon: Icons.inventory_2_outlined,
                  text: _formatBytes(release!.size),
                ),
                if (release.mandatory)
                  const _Meta(icon: Icons.priority_high_rounded, text: '重要更新'),
                if (release.build != null)
                  _Meta(
                    icon: Icons.tag_rounded,
                    text: 'Build ${release.build}',
                  ),
              ],
            ),
            if (state.downloading) ...[
              const SizedBox(height: AppSpacing.md),
              LifeBufferBar(value: state.progress, height: 6),
              const SizedBox(height: AppSpacing.xs),
              Text(
                state.progress == null
                    ? '正在下载'
                    : '已下载 ${(state.progress! * 100).round()}%',
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: t.textMuted),
              ),
            ],
            const SizedBox(height: AppSpacing.md),
            FilledButton.icon(
              onPressed: state.downloading
                  ? null
                  : () => ref.read(updateProvider.notifier).installLatest(),
              icon: const Icon(Icons.download_rounded, size: 17),
              label: Text(
                state.platform == 'windows' ? '下载、校验并重启更新' : '下载并打开安装器',
              ),
            ),
          ] else if (!state.checking) ...[
            const SizedBox(height: AppSpacing.md),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: () =>
                    ref.read(updateProvider.notifier).checkLatest(),
                icon: const Icon(Icons.refresh_rounded, size: 17),
                label: const Text('检查更新'),
              ),
            ),
          ],
          if (state.notice != null) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(
              state.notice!,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: t.amber),
            ),
          ],
        ],
      ),
    );
  }
}

class _ReleaseInfoCard extends StatelessWidget {
  const _ReleaseInfoCard({required this.state});

  final UpdateState state;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final release = state.release;
    return _Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('发布信息', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: AppSpacing.sm),
          if (state.hasUpdate && release != null) ...[
            Text(
              '版本 ${release.version}',
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              release.notes.isEmpty ? '这个版本没有附加说明。' : release.notes,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: t.textMuted),
            ),
          ] else ...[
            Text(
              state.checked ? '没有待安装的版本。' : '检查后会在这里显示更新说明。',
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: t.textMuted),
            ),
          ],
        ],
      ),
    );
  }
}

class _InstallGuideCard extends StatelessWidget {
  const _InstallGuideCard({required this.state});

  final UpdateState state;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final steps = state.platform == 'windows'
        ? const ['下载升级包', '校验文件完整性', '关闭并替换当前程序', '自动重新启动']
        : const ['下载升级包', '校验文件完整性', '打开系统安装器', '完成安装后重新打开'];
    return _Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('安装流程', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: AppSpacing.sm),
          for (var i = 0; i < steps.length; i++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Container(
                    width: 22,
                    height: 22,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: t.surfaceAlt,
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: Text(
                      '${i + 1}',
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(fontSize: 11, fontWeight: FontWeight.w600),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      steps[i],
                      style: Theme.of(context).textTheme.bodyMedium,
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
        const SizedBox(width: 4),
        Text(
          text,
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: t.textMuted),
        ),
      ],
    );
  }
}

class _Centered extends StatelessWidget {
  const _Centered({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.page),
        child: child,
      ),
    );
  }
}

String _formatBytes(int bytes) {
  if (bytes <= 0) return '大小未知';
  if (bytes >= 1024 * 1024) {
    return '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';
  }
  return '${(bytes / 1024).toStringAsFixed(0)} KB';
}
