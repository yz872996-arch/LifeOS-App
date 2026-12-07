import 'dart:ui' show ImageFilter;

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/ui/liquid_glass.dart';

/// 设置快捷导航条目，底部弹层与头像下拉菜单共用。
const List<({IconData icon, String title, String path})> _settingsShortcuts = [
  (
    icon: Icons.manage_accounts_outlined,
    title: '账号与家庭',
    path: '/settings/user',
  ),
  (
    icon: Icons.movie_filter_rounded,
    title: '外观与动态背景',
    path: '/settings/appearance',
  ),
  (icon: Icons.palette_outlined, title: '主题与显示', path: '/settings/theme'),
  (icon: Icons.flag_rounded, title: '个人目标', path: '/settings/goals'),
  (icon: Icons.sensors_rounded, title: '数据来源', path: '/settings/sources'),
  (icon: Icons.widgets_outlined, title: '系统集成', path: '/settings/system'),
  (
    icon: Icons.system_update_alt_rounded,
    title: '同步与更新',
    path: '/settings/updates',
  ),
  (icon: Icons.shield_outlined, title: 'AI 与隐私', path: '/settings/privacy'),
];

/// 长按左上角头像弹出的设置快捷导航（底部弹层，供桌面端使用）。
Future<void> showSettingsQuickSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: 0.32),
    builder: (_) => const _SettingsQuickSheet(),
  );
}

/// 点头像弹出的下拉菜单，锚在头像正下方。
Future<void> showSettingsQuickMenu(BuildContext context, Rect anchor) {
  final screen = MediaQuery.sizeOf(context);
  const width = 244.0;
  final estimatedHeight = 46.0 * _settingsShortcuts.length + 34;
  final left = anchor.left.clamp(8.0, screen.width - width - 8);
  var top = anchor.bottom + 10;
  if (top + estimatedHeight > screen.height - 24) {
    top = (anchor.top - estimatedHeight - 10).clamp(24.0, screen.height);
  }
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: '关闭快捷导航',
    barrierColor: Colors.black.withValues(alpha: 0.06),
    transitionDuration: const Duration(milliseconds: 160),
    pageBuilder: (context, animation, _) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: Stack(
          children: [
            Positioned(
              left: left,
              top: top,
              width: width,
              child: const _SettingsQuickMenu(),
            ),
          ],
        ),
      );
    },
  );
}

class _SettingsQuickMenu extends StatelessWidget {
  const _SettingsQuickMenu();

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Material(
      color: Colors.transparent,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 30, sigmaY: 30),
          child: Container(
            decoration: BoxDecoration(
              color: dark
                  ? Colors.black.withValues(alpha: 0.55)
                  : Colors.white.withValues(alpha: 0.72),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                color: dark
                    ? Colors.white.withValues(alpha: 0.10)
                    : Colors.white.withValues(alpha: 0.65),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: dark ? 0.45 : 0.16),
                  blurRadius: 28,
                  offset: const Offset(0, 12),
                ),
              ],
            ),
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final item in _settingsShortcuts)
                  InkWell(
                    onTap: () {
                      Navigator.of(context).pop();
                      context.push(item.path);
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 11,
                      ),
                      child: Row(
                        children: [
                          Icon(item.icon, size: 18, color: t.accent),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              item.title,
                              style: Theme.of(context).textTheme.bodyLarge
                                  ?.copyWith(fontSize: 14.5),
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
      ),
    );
  }
}

class _SettingsQuickSheet extends StatelessWidget {
  const _SettingsQuickSheet();

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: LiquidGlass(
          borderRadius: BorderRadius.circular(28),
          strong: true,
          padding: const EdgeInsets.fromLTRB(8, 10, 8, 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 4, 10, 6),
                child: Row(
                  children: [
                    Text(
                      '设置',
                      style: Theme.of(context).textTheme.titleMedium
                          ?.copyWith(fontSize: 17, fontWeight: FontWeight.w700),
                    ),
                    const Spacer(),
                    IconButton(
                      tooltip: '关闭',
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close_rounded, size: 20),
                      visualDensity: VisualDensity.compact,
                      color: t.textMuted,
                    ),
                  ],
                ),
              ),
              for (final item in _settingsShortcuts)
                InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () {
                    Navigator.of(context).pop();
                    context.push(item.path);
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 12,
                    ),
                    child: Row(
                      children: [
                        SurfaceIcon(
                          icon: item.icon,
                          size: 30,
                          iconSize: 16,
                          color: t.accent,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            item.title,
                            style: Theme.of(context).textTheme.bodyLarge
                                ?.copyWith(fontSize: 16),
                          ),
                        ),
                        Icon(
                          Icons.chevron_right_rounded,
                          size: 18,
                          color: t.textMuted,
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
}
