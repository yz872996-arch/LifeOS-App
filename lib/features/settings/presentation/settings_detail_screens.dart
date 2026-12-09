import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/api_failure.dart';
import '../../../core/auth/token_store.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/detail_scaffold.dart';
import '../../../core/ui/format.dart';
import '../../../core/ui/liquid_glass.dart';
import '../../../core/ui/motion.dart';
import '../../appearance/presentation/appearance_screen.dart'
    show PerformanceSettings;
import '../../auth/application/session.dart';
import '../../auth/application/scope_storage.dart';
import '../../auth/data/auth_repository.dart';
import '../../dashboard/application/overview_controller.dart';
import '../../dashboard/data/dashboard_repository.dart';
import '../../dashboard/data/overview_cache.dart';
import '../../sources/application/phone_health_controller.dart';
import '../application/ai_consent.dart';
import '../application/theme_settings.dart';
import 'body_profile_sheet.dart';

class ThemeSettingsScreen extends ConsumerWidget {
  const ThemeSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final preference = ref.watch(themeSettingsProvider);
    final t = context.tokens;
    return DetailScaffold(
      title: '主题与显示',
      subtitle: '外观模式、动态背景与玻璃效果',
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
                constraints: const BoxConstraints(maxWidth: 720),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ContentSurface(
                      role: ContentSurfaceRole.group,
                      padding: const EdgeInsets.all(AppSpacing.md),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            '外观模式',
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          SegmentedButton<AppThemePreference>(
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
                            selected: {preference},
                            showSelectedIcon: false,
                            onSelectionChanged: (value) => ref
                                .read(themeSettingsProvider.notifier)
                                .select(value.first),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    ContentSurface(
                      role: ContentSurfaceRole.group,
                      padding: const EdgeInsets.all(AppSpacing.md),
                      child: const PerformanceSettings(),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    ContentSurface(
                      role: ContentSurfaceRole.group,
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '对比度预览',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(
                                  color: t.textMuted,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          Text(
                            '今日状态',
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            '72 ms',
                            style: Theme.of(context).textTheme.headlineMedium
                                ?.copyWith(fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '最近 24 小时的 HRV 与个人状态',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: t.textMuted),
                          ),
                          const SizedBox(height: AppSpacing.md),
                          Text(
                            '浅色模式使用更深的正文颜色和更实的玻璃底色，'
                            '在明亮壁纸上仍然保持清晰。',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: t.textMuted),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class GoalsSettingsScreen extends StatelessWidget {
  const GoalsSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DetailScaffold(
      title: '个人目标',
      subtitle: '运动消耗、饮水与每日限额',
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
                constraints: const BoxConstraints(maxWidth: 720),
                child: ContentSurface(
                  role: ContentSurfaceRole.group,
                  padding: EdgeInsets.zero,
                  child: const GoalsSettings(),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class PrivacySettingsScreen extends ConsumerWidget {
  const PrivacySettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider).value;
    final user = session?.user;
    final aiAllowed = ref.watch(aiConsentProvider);
    final serverUrl = ref.watch(serverUrlProvider);
    final plaintext = ApiClient.isPlaintextUrl(serverUrl);
    final t = context.tokens;
    final rows = const [
      ('所有健康数据按 user_id 查询', '跨账户数据不会进入同一个结果集'),
      ('AI Prompt 只包含当前账户', 'facts、profile、chat_log 均按账户过滤'),
      ('AI 建议缓存按账户区分', '同一指标不会命中别人的缓存'),
      ('无有效会话时直接拒绝', '缺少 token 时返回 401，不做无身份猜测'),
      ('本机健康快照加密存放', 'Keychain / Keystore 加密，不写明文偏好'),
      ('Android 系统备份已关闭', '健康与账户数据不会随云备份或换机迁移带出'),
    ];
    return DetailScaffold(
      title: 'AI 与隐私',
      subtitle: '账户隔离与本地缓存',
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
                constraints: const BoxConstraints(maxWidth: 720),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ContentSurface(
                      role: ContentSurfaceRole.group,
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            '账户隔离',
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          for (final row in rows)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Icon(
                                    Icons.verified_user_rounded,
                                    size: 17,
                                    color: t.accent,
                                  ),
                                  const SizedBox(width: AppSpacing.sm),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          row.$1,
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodyMedium
                                              ?.copyWith(
                                                fontWeight: FontWeight.w600,
                                              ),
                                        ),
                                        Text(
                                          row.$2,
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodySmall
                                              ?.copyWith(color: t.textMuted),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    ContentSurface(
                      role: ContentSurfaceRole.notice,
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            plaintext
                                ? Icons.wifi_tethering_error_rounded
                                : Icons.lock_rounded,
                            size: 19,
                            color: plaintext ? t.amber : t.accent,
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  plaintext ? '明文局域网连接' : 'HTTPS 加密连接',
                                  style: Theme.of(context).textTheme.bodyMedium
                                      ?.copyWith(fontWeight: FontWeight.w700),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  plaintext
                                      ? '密码、会话和健康数据可能被同一 Wi-Fi '
                                            '下其他设备截获。'
                                      : '传输内容经过 TLS 加密。',
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(
                                        color: t.textMuted,
                                        height: 1.5,
                                      ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    ContentSurface(
                      role: ContentSurfaceRole.group,
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            '第三方 AI 解读',
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            '开启后，生成趋势解读和记账建议时会把近 30 天指标数值、'
                            '性别/年龄/BMI 档案、当天饮食与支出摘要发送到 '
                            'DeepSeek（api.deepseek.com）用于生成文字。'
                            '关闭后只用本机规则，健康数据不出网。',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: t.textMuted, height: 1.5),
                          ),
                          const SizedBox(height: 4),
                          SwitchListTile.adaptive(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('允许发送健康摘要给 DeepSeek'),
                            value: aiAllowed,
                            onChanged: (value) => ref
                                .read(aiConsentProvider.notifier)
                                .setEnabled(value),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    ContentSurface(
                      role: ContentSurfaceRole.data,
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            '当前账户',
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            user == null
                                ? '未登录'
                                : '${user.displayName} · ${user.familyName}',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: t.textMuted),
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          OutlinedButton.icon(
                            onPressed: () => _clearCache(context, ref),
                            icon: const Icon(
                              Icons.cleaning_services_rounded,
                              size: 17,
                            ),
                            label: const Text('清除本机健康缓存'),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _clearCache(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final scope = ref.read(accountScopeProvider);
    await ref.read(overviewCacheProvider).clearScope(scope);
    try {
      await clearAccountLocalData(scope);
    } on AccountLocalDataClearFailure catch (failure) {
      messenger?.showSnackBar(SnackBar(content: Text(failure.message)));
      return;
    }
    ref.invalidate(phoneHealthProvider);
    ref.invalidate(overviewProvider);
    messenger?.showSnackBar(const SnackBar(content: Text('本机健康缓存与同步指纹已清除')));
  }
}

class GoalsSettings extends ConsumerWidget {
  const GoalsSettings({super.key});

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
          icon: Icons.accessibility_new_rounded,
          title: '身体资料与基础代谢',
          value: goals.value?.profileReady == true
              ? 'BMR ${fmtNumber(goals.value!.bmr ?? 0, fraction: 0)} kcal'
              : '待填写',
          onTap: () => showBodyProfileSheet(context, ref, initial: goals.value),
        ),
        const Divider(height: 1),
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
          onTap: () => _editCity(context, ref, initial: city),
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
    await ref.read(dashboardRepositoryProvider).setUserGoals(city: value);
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
            decoration: InputDecoration(hintText: '例如 苏州', errorText: _error),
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
