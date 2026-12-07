import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/app_frame.dart';
import '../../../core/app_info.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/life_icons.dart';
import '../../../core/ui/liquid_glass.dart';
import '../../../core/ui/motion.dart';
import '../../../core/ui/user_avatar.dart';
import '../../auth/application/session.dart';
import '../../updates/application/update_controller.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider).value;
    final user = session?.user;
    final t = context.tokens;
    // 版本号只认安装包里的 PackageInfo，避免和 pubspec 版本脱节。
    final update = ref.watch(updateProvider).value;
    final versionLabel = update == null
        ? 'LifeOS · 构建 $kBuildSha'
        : 'LifeOS ${update.currentVersion} (${update.currentBuild}) · '
              '构建 $kBuildSha';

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
              constraints: const BoxConstraints(maxWidth: 820),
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
                  ScrollReveal(
                    order: 1,
                    child: _SettingsGroup(
                      children: [
                        _SettingsCategoryTile(
                          icon: Icons.flag_rounded,
                          tint: t.accent,
                          title: '个人目标',
                          subtitle: '身体资料、运动消耗、饮水与记账限额',
                          path: '/settings/goals',
                        ),
                        _SettingsCategoryTile(
                          icon: Icons.sensors_rounded,
                          tint: t.info,
                          title: '数据来源',
                          subtitle: '设备检测、健康权限与接入方式',
                          path: '/settings/sources',
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  ScrollReveal(
                    order: 2,
                    child: _SettingsGroup(
                      children: [
                        _SettingsCategoryTile(
                          icon: Icons.palette_outlined,
                          tint: t.amber,
                          title: '主题与显示',
                          subtitle: '深色模式、动态背景与玻璃效果',
                          path: '/settings/theme',
                        ),
                        _SettingsCategoryTile(
                          icon: Icons.movie_filter_rounded,
                          tint: t.info,
                          title: '动态背景',
                          subtitle: '壁纸、视频背景与模糊强度',
                          path: '/settings/appearance',
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  ScrollReveal(
                    order: 3,
                    child: _SettingsGroup(
                      children: [
                        _SettingsCategoryTile(
                          icon: Icons.shield_outlined,
                          tint: t.info,
                          title: 'AI 与隐私',
                          subtitle: '账户隔离、AI 缓存与本机缓存',
                          path: '/settings/privacy',
                        ),
                        _SettingsCategoryTile(
                          icon: Icons.widgets_outlined,
                          tint: t.ambientB,
                          title: '系统集成',
                          subtitle: '本地提醒、小组件与实时活动',
                          path: '/settings/system',
                        ),
                        _SettingsCategoryTile(
                          icon: Theme.of(context).platform == TargetPlatform.iOS
                              ? LifeIcons.report
                              : Icons.description_outlined,
                          tint: t.info,
                          title: '健康报告',
                          subtitle: '在本机生成 CSV，可自行选择日期范围',
                          path: '/settings/report',
                        ),
                        _SettingsCategoryTile(
                          icon: Icons.system_update_alt_rounded,
                          tint: t.accent,
                          title: '同步与更新',
                          subtitle: '检查版本并获取最新客户端',
                          path: '/settings/updates',
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  ScrollReveal(
                    order: 4,
                    child: _SettingsGroup(
                      role: ContentSurfaceRole.notice,
                      children: [
                        _SettingsCategoryTile(
                          icon: Icons.logout_rounded,
                          tint: t.danger,
                          title: '退出登录',
                          subtitle: '需要账号和密码重新登录',
                          danger: true,
                          onTap: () => _confirmSignOut(context, ref),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  Center(
                    child: Text(
                      versionLabel,
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: t.textMuted, fontSize: 11),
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
      final error = await ref.read(sessionProvider.notifier).signOut();
      if (error != null && context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error)));
      }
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
      role: ContentSurfaceRole.hero,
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

/// 设置主页只放分类入口，细节进入独立页面。
class _SettingsGroup extends StatelessWidget {
  const _SettingsGroup({
    required this.children,
    this.role = ContentSurfaceRole.group,
  });

  final List<Widget> children;
  final ContentSurfaceRole role;

  @override
  Widget build(BuildContext context) {
    return ContentSurface(
      role: role,
      borderRadius: const BorderRadius.all(Radius.circular(AppRadius.xl)),
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const Divider(height: 1),
            children[i],
          ],
        ],
      ),
    );
  }
}

class _SettingsCategoryTile extends StatelessWidget {
  const _SettingsCategoryTile({
    required this.icon,
    required this.tint,
    required this.title,
    required this.subtitle,
    this.path,
    this.onTap,
    this.danger = false,
  });

  final IconData icon;
  final Color tint;
  final String title;
  final String subtitle;
  final String? path;
  final VoidCallback? onTap;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return SpringPressable(
      onTap: onTap ?? (path == null ? null : () => context.push(path!)),
      borderRadius: BorderRadius.circular(AppRadius.lg),
      hoverColor: t.accent.withValues(alpha: 0.04),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
        child: Row(
          children: [
            SurfaceIcon(icon: icon, size: 38, iconSize: 18, color: tint),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: danger ? t.danger : t.text,
                    ),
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
