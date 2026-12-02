import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/app_frame.dart';
import '../../../core/api/api_failure.dart';
import '../../../core/app_info.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/format.dart';
import '../../../core/ui/liquid_glass.dart';
import '../../../core/ui/motion.dart';
import '../../../core/ui/user_avatar.dart';
import '../../appearance/presentation/appearance_screen.dart';
import '../../auth/application/session.dart';
import '../../dashboard/application/overview_controller.dart';
import '../../dashboard/data/dashboard_repository.dart';
import '../application/theme_settings.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider).value;
    final user = session?.user;
    final themePreference = ref.watch(themeSettingsProvider);
    final t = context.tokens;

    return LifeScrollSmoother(
      child: ListView(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.page,
          AppFrame.topInset(context),
          AppSpacing.page,
          AppFrame.bottomInset(context),
        ),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 900),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (user != null)
                    ScrollReveal(
                      order: 0,
                      child: _ProfileCard(
                        name: user.displayName,
                        username: user.username,
                        avatar: user.avatar,
                        role: user.roleLabel,
                        family: user.familyName,
                        onTap: () => context.push('/settings/user'),
                      ),
                    ),
                  const SizedBox(height: AppSpacing.lg),
                  const ScrollReveal(
                    order: 1,
                    child: _SettingsSection(
                      title: '性能与外观',
                      icon: Icons.auto_awesome_rounded,
                      child: PerformanceSettings(),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  ScrollReveal(
                    order: 2,
                    child: _SettingsSection(
                      title: '主题设置',
                      icon: Icons.palette_outlined,
                      child: SegmentedButton<AppThemePreference>(
                        segments: [
                          for (final value in AppThemePreference.values)
                            ButtonSegment(
                              value: value,
                              label: Text(value.label),
                              icon: Icon(switch (value) {
                                AppThemePreference.system =>
                                  Icons.brightness_auto_rounded,
                                AppThemePreference.light =>
                                  Icons.light_mode_rounded,
                                AppThemePreference.dark =>
                                  Icons.dark_mode_rounded,
                              }, size: 16),
                            ),
                        ],
                        selected: {themePreference},
                        showSelectedIcon: false,
                        onSelectionChanged: (value) => ref
                            .read(themeSettingsProvider.notifier)
                            .select(value.first),
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  const ScrollReveal(
                    order: 3,
                    child: _SettingsSection(
                      title: '个人目标',
                      icon: Icons.flag_rounded,
                      padded: false,
                      child: _GoalsSettings(),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  const ScrollReveal(
                    order: 4,
                    child: _SettingsSection(
                      title: '数据设置',
                      icon: Icons.storage_rounded,
                      padded: false,
                      child: Column(
                        children: [
                          _SettingsTile(
                            icon: Icons.sensors_rounded,
                            title: '数据来源',
                            subtitle: '设备检测、健康权限与接入方式',
                            path: '/settings/sources',
                          ),
                          Divider(height: 1),
                          _SettingsTile(
                            icon: Icons.system_update_alt_rounded,
                            title: '同步与更新',
                            subtitle: '检查版本并下载最新客户端',
                            path: '/settings/updates',
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  ScrollReveal(
                    order: 5,
                    child: _SettingsSection(
                      title: '用户设置',
                      icon: Icons.manage_accounts_outlined,
                      padded: false,
                      child: Column(
                        children: [
                          const _SettingsTile(
                            icon: Icons.groups_2_outlined,
                            title: '家庭与账号',
                            subtitle: '成员、邀请码与个人资料',
                            path: '/settings/user',
                          ),
                          const Divider(height: 1),
                          _SignOutTile(
                            onTap: () => _confirmSignOut(context, ref),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  Center(
                    child: Text(
                      'LifeOS $kAppVersion · 构建 $kBuildSha',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: t.textMuted,
                        fontSize: 11,
                      ),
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

  Future<void> _confirmSignOut(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('退出登录'),
        content: const Text('退出后需要账号和密码重新登录，确定继续？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('退出'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref.read(sessionProvider.notifier).signOut();
    }
  }
}

class _ProfileCard extends StatelessWidget {
  const _ProfileCard({
    required this.name,
    required this.username,
    required this.avatar,
    required this.role,
    required this.family,
    required this.onTap,
  });

  final String name;
  final String username;
  final String avatar;
  final String role;
  final String family;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return ContentSurface(
      onTap: onTap,
      highlight: true,
      padding: const EdgeInsets.fromLTRB(16, 15, 12, 15),
      child: Row(
        children: [
          UserAvatar(name: name, avatar: avatar, size: 54, showStatus: true),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontSize: 17, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 2),
                Text(
                  username.isEmpty ? family : '@$username · $family',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: t.textMuted),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: t.accentSoft,
              borderRadius: BorderRadius.circular(AppRadius.pill),
            ),
            child: Text(
              role,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: t.accent,
                fontWeight: FontWeight.w700,
                fontSize: 11,
              ),
            ),
          ),
          const SizedBox(width: 4),
          Icon(Icons.chevron_right_rounded, size: 20, color: t.textMuted),
        ],
      ),
    );
  }
}

class _SettingsSection extends StatelessWidget {
  const _SettingsSection({
    required this.title,
    required this.icon,
    required this.child,
    this.padded = true,
  });

  final String title;
  final IconData icon;
  final Widget child;
  final bool padded;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, AppSpacing.xs),
          child: Row(
            children: [
              Icon(icon, size: 16, color: t.textMuted),
              const SizedBox(width: AppSpacing.xs),
              Text(
                title,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: t.textMuted, fontWeight: FontWeight.w700),
              ),
            ],
          ),
        ),
        ContentSurface(
          highlight: true,
          borderRadius: const BorderRadius.all(Radius.circular(AppRadius.xl)),
          padding: padded
              ? const EdgeInsets.all(AppSpacing.md)
              : EdgeInsets.zero,
          child: child,
        ),
      ],
    );
  }
}

class _SettingsTile extends StatelessWidget {
  const _SettingsTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.path,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String path;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return SpringPressable(
      onTap: () => context.push(path),
      borderRadius: BorderRadius.circular(AppRadius.lg),
      hoverColor: t.accent.withValues(alpha: 0.04),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
        child: Row(
          children: [
            SurfaceIcon(icon: icon, size: 38, iconSize: 18),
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
                  const SizedBox(height: 1),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: t.textMuted),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, size: 20, color: t.textMuted),
          ],
        ),
      ),
    );
  }
}

class _SignOutTile extends StatelessWidget {
  const _SignOutTile({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return SpringPressable(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      hoverColor: t.danger.withValues(alpha: 0.04),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 13, 12, 13),
        child: Row(
          children: [
            SurfaceIcon(
              icon: Icons.logout_rounded,
              size: 38,
              iconSize: 18,
              color: t.danger,
            ),
            const SizedBox(width: AppSpacing.sm),
            Text(
              '退出登录',
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: t.danger, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }
}

class _GoalsSettings extends ConsumerWidget {
  const _GoalsSettings();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final goals = ref.watch(userGoalsProvider);
    final budget = ref.watch(dailyBudgetProvider);
    final burn = goals.value?.burnTargetKcal ?? 500;
    final water = goals.value?.waterTargetMl ?? 2000;
    final city = goals.value?.city ?? '';
    final limit = budget.value;
    return Column(
      children: [
        _GoalTile(
          icon: Icons.local_fire_department_rounded,
          title: '运动消耗目标',
          value: '${fmtNumber(burn, fraction: 0)} kcal',
          onTap: () => _editGoal(
            context,
            ref,
            title: '运动消耗目标',
            initial: burn,
            unit: 'kcal',
            hint: '例如 500',
            min: 50,
            max: 3000,
            fraction: 0,
            save: (value) => ref
                .read(dashboardRepositoryProvider)
                .setUserGoals(burnTargetKcal: value),
          ),
        ),
        const Divider(height: 1),
        _GoalTile(
          icon: Icons.water_drop_rounded,
          title: '饮水目标',
          value: '${fmtNumber(water / 1000, fraction: 1)} L',
          onTap: () => _editGoal(
            context,
            ref,
            title: '饮水目标',
            initial: water / 1000,
            unit: 'L',
            hint: '例如 2.0',
            min: 0.2,
            max: 10,
            fraction: 1,
            save: (value) => ref
                .read(dashboardRepositoryProvider)
                .setUserGoals(waterTargetMl: value * 1000),
          ),
        ),
        const Divider(height: 1),
        _GoalTile(
          icon: Icons.location_on_rounded,
          title: '所在城市',
          value: city.isEmpty ? '未设置' : city,
          onTap: () => _editCity(
            context,
            ref,
            initial: city,
          ),
        ),
        const Divider(height: 1),
        _GoalTile(
          icon: Icons.receipt_long_rounded,
          title: '每日记账限额',
          value: limit == null ? '未设置' : '¥${fmtMoney(limit)}',
          onTap: () => _editGoal(
            context,
            ref,
            title: '每日记账限额',
            initial: limit ?? 0,
            unit: '元',
            hint: '例如 150',
            min: 1,
            max: 1000000,
            fraction: 0,
            save: (value) =>
                ref.read(dashboardRepositoryProvider).setDailyBudget(value),
          ),
        ),
      ],
    );
  }
}

class _GoalTile extends StatelessWidget {
  const _GoalTile({
    required this.icon,
    required this.title,
    required this.value,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return SpringPressable(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      hoverColor: t.accent.withValues(alpha: 0.04),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 11, 12, 11),
        child: Row(
          children: [
            SurfaceIcon(icon: icon, size: 38, iconSize: 18),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                title,
                style: Theme.of(context).textTheme.bodyMedium
                    ?.copyWith(fontWeight: FontWeight.w600),
              ),
            ),
            Text(
              value,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: t.textMuted, fontWeight: FontWeight.w600),
            ),
            const SizedBox(width: 4),
            Icon(Icons.chevron_right_rounded, size: 20, color: t.textMuted),
          ],
        ),
      ),
    );
  }
}

Future<void> _editCity(
  BuildContext context,
  WidgetRef ref, {
  required String initial,
}) async {
  final value = await showDialog<String>(
    context: context,
    builder: (_) => _CityDialog(initial: initial),
  );
  if (value == null || !context.mounted) return;
  final messenger = ScaffoldMessenger.maybeOf(context);
  try {
    await ref
        .read(dashboardRepositoryProvider)
        .setUserGoals(city: value);
    ref.invalidate(userGoalsProvider);
    messenger?.showSnackBar(
      const SnackBar(content: Text('所在城市已更新，明早自动生成天气建议')),
    );
  } on ApiFailure catch (failure) {
    messenger?.showSnackBar(SnackBar(content: Text(failure.message)));
  }
}

class _CityDialog extends StatefulWidget {
  const _CityDialog({required this.initial});

  final String initial;

  @override
  State<_CityDialog> createState() => _CityDialogState();
}

class _CityDialogState extends State<_CityDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initial,
  );
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final value = _controller.text.trim();
    if (value.isEmpty) {
      setState(() => _error = '请输入城市名称');
      return;
    }
    Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return AlertDialog(
      title: const Text('所在城市'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _controller,
            autofocus: true,
            textInputAction: TextInputAction.done,
            decoration: InputDecoration(
              hintText: '例如 苏州',
              errorText: _error,
            ),
            onSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: 8),
          Text(
            '用于每日 06:00 获取天气，并写入当天的 AI 健康建议上下文。',
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: t.textMuted, fontSize: 11.5),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(onPressed: _submit, child: const Text('保存')),
      ],
    );
  }
}

Future<void> _editGoal(
  BuildContext context,
  WidgetRef ref, {
  required String title,
  required double initial,
  required String unit,
  required String hint,
  required double min,
  required double max,
  required int fraction,
  required Future<Object?> Function(double value) save,
}) async {
  final value = await showDialog<double>(
    context: context,
    builder: (_) => _GoalDialog(
      title: title,
      initial: initial,
      unit: unit,
      hint: hint,
      min: min,
      max: max,
      fraction: fraction,
    ),
  );
  if (value == null || !context.mounted) return;
  final messenger = ScaffoldMessenger.maybeOf(context);
  try {
    await save(value);
    ref.invalidate(userGoalsProvider);
    ref.invalidate(dailyBudgetProvider);
    ref.invalidate(budgetInsightProvider);
    ref.invalidate(overviewProvider);
    messenger?.showSnackBar(SnackBar(content: Text('$title已更新')));
  } on ApiFailure catch (failure) {
    messenger?.showSnackBar(SnackBar(content: Text(failure.message)));
  }
}

class _GoalDialog extends StatefulWidget {
  const _GoalDialog({
    required this.title,
    required this.initial,
    required this.unit,
    required this.hint,
    required this.min,
    required this.max,
    required this.fraction,
  });

  final String title;
  final double initial;
  final String unit;
  final String hint;
  final double min;
  final double max;
  final int fraction;

  @override
  State<_GoalDialog> createState() => _GoalDialogState();
}

class _GoalDialogState extends State<_GoalDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initial <= 0
        ? ''
        : fmtNumber(widget.initial, fraction: widget.fraction),
  );
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final value = double.tryParse(_controller.text.trim());
    if (value == null || value < widget.min || value > widget.max) {
      setState(() => _error = '请输入 ${widget.min} - ${widget.max} 之间的数值');
      return;
    }
    Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return AlertDialog(
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _controller,
            autofocus: true,
            keyboardType: TextInputType.numberWithOptions(
              decimal: widget.fraction > 0,
            ),
            decoration: InputDecoration(
              suffixText: widget.unit,
              hintText: widget.hint,
              errorText: _error,
            ),
            onSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: 8),
          Text(
            '保存后概览页的圆环和进度条会立即使用新目标。',
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: t.textMuted, fontSize: 11.5),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(onPressed: _submit, child: const Text('保存')),
      ],
    );
  }
}
