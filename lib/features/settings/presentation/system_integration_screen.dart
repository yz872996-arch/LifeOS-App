import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/platform/system_integrations.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/detail_scaffold.dart';
import '../../../core/ui/liquid_glass.dart';
import '../../../core/ui/motion.dart';
import '../application/system_integration_settings.dart';

final widgetIntegrationStatusProvider =
    FutureProvider.autoDispose<WidgetIntegrationStatus>((ref) {
      return ref.read(systemIntegrationsProvider).widgetStatus();
    });

class SystemIntegrationScreen extends ConsumerWidget {
  const SystemIntegrationScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(systemIntegrationSettingsProvider);
    final controller = ref.read(systemIntegrationSettingsProvider.notifier);
    final widgetStatus = ref.watch(widgetIntegrationStatusProvider);
    final t = context.tokens;

    return DetailScaffold(
      title: '系统集成',
      subtitle: '通知、小组件与实时活动',
      child: LifeScrollSmoother(
        child: RefreshIndicator(
          onRefresh: controller.refresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.page,
              AppSpacing.xs,
              AppSpacing.page,
              AppSpacing.xl,
            ),
            children: [
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ContentSurface(
                        role: ContentSurfaceRole.group,
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _SectionHeader(
                              title: '本地提醒',
                              detail: _permissionLabel(settings.permission),
                              color: settings.notificationsGranted
                                  ? t.ambientB
                                  : t.textMuted,
                            ),
                            _ReminderSwitch(
                              icon: Icons.water_drop_outlined,
                              color: t.info,
                              title: '饮水提醒',
                              subtitle: '白天分段提醒补充水分',
                              value: settings.waterReminders,
                              onChanged: controller.setWaterReminders,
                            ),
                            _ReminderSwitch(
                              icon: Icons.directions_walk_rounded,
                              color: t.ambientB,
                              title: '久坐提醒',
                              subtitle: '工作和上课时段提醒起身活动',
                              value: settings.sedentaryReminders,
                              onChanged: controller.setSedentaryReminders,
                            ),
                            _ReminderSwitch(
                              icon: Icons.edit_calendar_outlined,
                              color: t.amber,
                              title: '补记提醒',
                              subtitle: '晚上提醒补齐当天漏记',
                              value: settings.backfillReminder,
                              onChanged: controller.setBackfillReminder,
                            ),
                            if (settings.notice != null)
                              Padding(
                                padding: const EdgeInsets.fromLTRB(4, 2, 4, 8),
                                child: Text(
                                  settings.notice!,
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(color: t.textMuted),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      ContentSurface(
                        role: ContentSurfaceRole.group,
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const _SectionHeader(
                              title: '实时活动',
                              detail: '锁屏与灵动岛',
                            ),
                            _ReminderSwitch(
                              icon: Icons.local_fire_department_outlined,
                              color: t.amber,
                              title: '今日热量额度',
                              subtitle: '常驻显示今天还剩多少千卡',
                              value: settings.liveActivity,
                              onChanged: controller.setLiveActivity,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      ContentSurface(
                        role: ContentSurfaceRole.group,
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                        child: widgetStatus.when(
                          loading: () => const _WidgetStatusRow(
                            title: '小组件数据共享',
                            detail: '正在检查当前签名能力',
                            ok: false,
                          ),
                          error: (_, _) => const _WidgetStatusRow(
                            title: '小组件数据共享',
                            detail: '当前平台不支持小组件',
                            ok: false,
                          ),
                          data: (status) => _WidgetStatusRow(
                            title: '小组件数据共享',
                            detail: !status.supported
                                ? '当前平台不支持 WidgetKit'
                                : status.appGroupAvailable
                                ? 'App Group 已连接，可显示今日数据'
                                : '当前签名未启用 App Group，小组件点开 App 查看',
                            ok: status.appGroupAvailable,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static String _permissionLabel(String value) {
    return switch (value) {
      'authorized' => '通知权限已开启',
      'denied' => '通知权限已关闭',
      'notDetermined' => '首次开启时请求权限',
      'unsupported' => '当前平台不支持',
      _ => '通知权限未知',
    };
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, required this.detail, this.color});

  final String title;
  final String detail;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 0, 2, 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
          Text(
            detail,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: color ?? t.textMuted, fontSize: 11),
          ),
        ],
      ),
    );
  }
}

class _ReminderSwitch extends StatelessWidget {
  const _ReminderSwitch({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final bool value;
  final Future<void> Function(bool) onChanged;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return SwitchListTile.adaptive(
      contentPadding: const EdgeInsets.symmetric(horizontal: 2, vertical: 3),
      secondary: Icon(icon, size: 20, color: color),
      title: Text(
        title,
        style: Theme.of(context).textTheme.bodyMedium
            ?.copyWith(fontWeight: FontWeight.w600),
      ),
      subtitle: Text(
        subtitle,
        style: Theme.of(context).textTheme.bodySmall
            ?.copyWith(color: t.textMuted),
      ),
      value: value,
      onChanged: (next) => onChanged(next),
    );
  }
}

class _WidgetStatusRow extends StatelessWidget {
  const _WidgetStatusRow({
    required this.title,
    required this.detail,
    required this.ok,
  });

  final String title;
  final String detail;
  final bool ok;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Row(
      children: [
        Icon(
          ok ? Icons.check_circle_rounded : Icons.info_outline_rounded,
          color: ok ? t.ambientB : t.textMuted,
          size: 20,
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: Theme.of(context).textTheme.bodyMedium
                    ?.copyWith(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 2),
              Text(
                detail,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: t.textMuted),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
