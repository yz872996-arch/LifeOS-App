import 'dart:async';
import 'dart:ui' show ImageFilter, lerpDouble;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/theme/app_theme.dart';
import '../core/ui/liquid_glass.dart';
import '../core/ui/motion.dart';
import '../core/ui/user_avatar.dart';
import '../features/auth/application/session.dart';

enum AppSection { overview, totals, ledger, discover, settings }

extension AppSectionX on AppSection {
  String get path => switch (this) {
    AppSection.overview => '/',
    AppSection.totals => '/totals',
    AppSection.ledger => '/ledger',
    AppSection.discover => '/discover',
    AppSection.settings => '/settings',
  };

  String get label => switch (this) {
    AppSection.overview => '概览',
    AppSection.totals => '总览',
    AppSection.ledger => '记账',
    AppSection.discover => '发现',
    AppSection.settings => '设置',
  };

  IconData get icon => switch (this) {
    AppSection.overview => Icons.space_dashboard_rounded,
    AppSection.totals => Icons.insights_rounded,
    AppSection.ledger => Icons.receipt_long_rounded,
    AppSection.discover => Icons.explore_rounded,
    AppSection.settings => Icons.tune_rounded,
  };
}

class FrameAction {
  const FrameAction({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;
}

/// 五栏底栏在所有平台保持一致；宽屏只放宽内容，不改成侧栏。
class AppFrame extends ConsumerWidget {
  const AppFrame({
    super.key,
    required this.section,
    required this.title,
    required this.actions,
    required this.child,
    this.subtitle,
    this.onSectionSelected,
  });

  final AppSection section;
  final String title;
  final String? subtitle;
  final List<FrameAction> actions;
  final Widget child;
  final ValueChanged<AppSection>? onSectionSelected;

  /// Height of the floating top bar, measured from the safe-area top.
  static const double topBarHeight = 8 + 55;
  static const double _topSafeGap = 8;

  /// Top space a page reserves so its first item starts below the floating
  /// bar, while scrolled content still passes underneath it.
  static double topInset(BuildContext context) {
    final padding = MediaQuery.viewPaddingOf(context);
    if (_isIOS(context)) {
      // iOS：状态栏 + 灵动岛安全区 + 44pt 悬浮导航栏 + 呼吸间距。
      return padding.top + 52 + AppSpacing.lg;
    }
    return padding.top + _topSafeGap + topBarHeight + AppSpacing.sm;
  }

  /// Bottom space for the dock, so content can scroll under it.
  static double bottomInset(BuildContext context) {
    final padding = MediaQuery.viewPaddingOf(context);
    if (_isIOS(context)) {
      // iOS：49pt 标签栏 + Home 指示条 + 呼吸间距。
      return padding.bottom + 56 + AppSpacing.lg;
    }
    return padding.bottom + 10 + 64 + AppSpacing.md;
  }

  static bool _isIOS(BuildContext context) =>
      Theme.of(context).platform == TargetPlatform.iOS;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider).value;
    final user = session?.user;
    if (_isIOS(context)) {
      return _buildIos(context, userName: user?.displayName, avatar: user?.avatar);
    }
    final wide = MediaQuery.sizeOf(context).width >= AppBreakpoints.desktop;
    final horizontal = wide ? AppSpacing.lg : AppSpacing.md;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(
        children: [
          Positioned.fill(child: child),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              minimum: const EdgeInsets.only(top: _topSafeGap),
              bottom: false,
              child: Padding(
                padding: EdgeInsets.fromLTRB(horizontal, 8, horizontal, 0),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxWidth: AppSpacing.desktopMaxContentWidth,
                    ),
                    child: _TopBar(
                      section: section,
                      title: title,
                      subtitle: subtitle,
                      userName: user?.displayName,
                      avatar: user?.avatar,
                      actions: actions,
                    ),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            left: horizontal,
            right: horizontal,
            bottom: 0,
            child: SafeArea(
              top: false,
              minimum: const EdgeInsets.only(bottom: 10),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 620),
                  child: _AppDock(
                    section: section,
                    onSectionSelected: onSectionSelected,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// iOS 版外壳：顶部导航栏紧贴灵动岛下方，底部是原生样式的标签栏。
  Widget _buildIos(
    BuildContext context, {
    String? userName,
    String? avatar,
  }) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(
        children: [
          Positioned.fill(child: child),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: _IosTopBar(
              section: section,
              title: title,
              subtitle: subtitle,
              userName: userName,
              avatar: avatar,
              actions: actions,
              onSectionSelected: onSectionSelected,
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: _IosTabBar(
              section: section,
              onSectionSelected: onSectionSelected,
            ),
          ),
        ],
      ),
    );
  }
}

/// 顶部导航栏。状态栏与灵动岛区域完全留空，内容只在安全区下方绘制。
class _IosTopBar extends StatelessWidget {
  const _IosTopBar({
    required this.section,
    required this.title,
    required this.subtitle,
    required this.userName,
    required this.avatar,
    required this.actions,
    required this.onSectionSelected,
  });

  final AppSection section;
  final String title;
  final String? subtitle;
  final String? userName;
  final String? avatar;
  final List<FrameAction> actions;
  final ValueChanged<AppSection>? onSectionSelected;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final textColor = dark ? Colors.white : Colors.black;
    final topPadding = MediaQuery.viewPaddingOf(context).top;
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    return Stack(
      children: [
        // 无边界模糊：模糊层用渐变遮罩从顶部实到最底部完全透明，
        // 所以看不到任何横线，内容滚上来时自然化开。
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: IgnorePointer(
            child: SizedBox(
              height: topPadding + 76,
              child: ShaderMask(
                blendMode: BlendMode.dstIn,
                shaderCallback: (bounds) => const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.white, Colors.white, Colors.transparent],
                  stops: [0.0, 0.62, 1.0],
                ).createShader(bounds),
                child: reducedMotion
                    ? const SizedBox.expand()
                    : BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
                        child: const SizedBox.expand(),
                      ),
              ),
            ),
          ),
        ),
        SafeArea(
          bottom: false,
          minimum: const EdgeInsets.fromLTRB(16, 4, 16, 0),
          child: SizedBox(
            height: 52,
            child: Row(
              children: [
                _IosCircleButton(
                  userName: userName,
                  avatar: avatar,
                  onTap: () => onSectionSelected?.call(AppSection.settings),
                ),
                Expanded(
                  child: _IosTitleButton(
                    title: title,
                    subtitle: subtitle,
                    color: textColor,
                    onTap: () => _showSectionSwitcher(context),
                  ),
                ),
                _IosActionPill(actions: actions, color: textColor),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _showSectionSwitcher(BuildContext context) async {
    final picked = await showModalBottomSheet<AppSection>(
      context: context,
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      builder: (context) => _IosSectionSheet(current: section),
    );
    if (picked == null || picked == section) return;
    onSectionSelected?.call(picked);
  }
}

/// 左侧圆形玻璃按钮，里面放头像。
class _IosCircleButton extends StatelessWidget {
  const _IosCircleButton({
    required this.userName,
    required this.avatar,
    required this.onTap,
  });

  final String? userName;
  final String? avatar;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 52,
      height: 52,
      child: Material(
        color: Colors.transparent,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: LiquidGlass(
            borderRadius: BorderRadius.circular(26),
            strong: true,
            blur: 0.8,
            child: Center(
              child: userName == null
                  ? const Icon(Icons.menu_rounded, size: 22)
                  : UserAvatar(
                      name: userName!,
                      avatar: avatar ?? '',
                      size: 32,
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 中间标题 + 下拉箭头，点开栏目切换。
class _IosTitleButton extends StatelessWidget {
  const _IosTitleButton({
    required this.title,
    required this.subtitle,
    required this.color,
    required this.onTap,
  });

  final String title;
  final String? subtitle;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 21,
                    fontWeight: FontWeight.w600,
                    color: color,
                    letterSpacing: -0.5,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Icon(
                Icons.keyboard_arrow_down_rounded,
                size: 20,
                color: color.withValues(alpha: 0.45),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 右侧胶囊：把当前栏目最多两个动作装进去。
class _IosActionPill extends StatelessWidget {
  const _IosActionPill({required this.actions, required this.color});

  final List<FrameAction> actions;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final shown = actions.take(2).toList(growable: false);
    if (shown.isEmpty) return const SizedBox(width: 52, height: 52);
    return LiquidGlass(
      borderRadius: BorderRadius.circular(26),
      strong: true,
      blur: 0.8,
      child: SizedBox(
        height: 52,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(width: 4),
            for (final action in shown)
              IconButton(
                tooltip: action.tooltip,
                onPressed: action.onPressed,
                icon: Icon(action.icon, size: 21, color: color),
                visualDensity: VisualDensity.compact,
              ),
            const SizedBox(width: 4),
          ],
        ),
      ),
    );
  }
}

/// 栏目切换面板。
class _IosSectionSheet extends StatelessWidget {
  const _IosSectionSheet({required this.current});

  final AppSection current;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final tint = dark ? const Color(0xFF0A84FF) : const Color(0xFF007AFF);
    final text = dark ? Colors.white : Colors.black;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: LiquidGlass(
          borderRadius: BorderRadius.circular(28),
          strong: true,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final item in AppSection.values)
                InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => Navigator.of(context).pop(item),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 14,
                    ),
                    child: Row(
                      children: [
                        Icon(item.icon, size: 20, color: text),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            item.label,
                            style: TextStyle(
                              fontSize: 16,
                              color: text,
                              fontWeight: item == current
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                            ),
                          ),
                        ),
                        if (item == current)
                          Icon(Icons.check_rounded, size: 19, color: tint),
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

/// iOS 26 悬浮玻璃标签栏：胶囊形玻璃浮在内容之上。
class _IosTabBar extends StatelessWidget {
  const _IosTabBar({required this.section, this.onSectionSelected});

  final AppSection section;
  final ValueChanged<AppSection>? onSectionSelected;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final tint = dark ? const Color(0xFF0A84FF) : const Color(0xFF007AFF);
    final inactive = dark
        ? const Color(0xFF8E8E93)
        : const Color(0xFF8E8E93);
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(12, 0, 12, 6),
      child: LiquidGlass(
        borderRadius: BorderRadius.circular(30),
        strong: true,
        blur: 0.8,
        child: SizedBox(
          height: 56,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Row(
              children: [
                for (final item in AppSection.values)
                  Expanded(
                    child: _IosTabItem(
                      item: item,
                      selected: item == section,
                      tint: tint,
                      inactive: inactive,
                      onTap: item == section
                          ? null
                          : () => onSectionSelected?.call(item),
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

class _IosTabItem extends StatelessWidget {
  const _IosTabItem({
    required this.item,
    required this.selected,
    required this.tint,
    required this.inactive,
    required this.onTap,
  });

  final AppSection item;
  final bool selected;
  final Color tint;
  final Color inactive;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? tint : inactive;
    return Semantics(
      selected: selected,
      button: true,
      label: item.label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(item.icon, size: 22, color: color),
            const SizedBox(height: 1),
            Text(
              item.label,
              style: TextStyle(
                fontSize: 10,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TopBarFrame {
  const _TopBarFrame({
    required this.section,
    required this.title,
    required this.subtitle,
    required this.userName,
    required this.avatar,
    required this.actions,
  });

  factory _TopBarFrame.fromWidget(_TopBar widget) {
    return _TopBarFrame(
      section: widget.section,
      title: widget.title,
      subtitle: widget.subtitle,
      userName: widget.userName,
      avatar: widget.avatar,
      actions: widget.actions,
    );
  }

  final AppSection section;
  final String title;
  final String? subtitle;
  final String? userName;
  final String? avatar;
  final List<FrameAction> actions;
}

class _TopBar extends StatefulWidget {
  const _TopBar({
    required this.section,
    required this.title,
    required this.subtitle,
    required this.userName,
    required this.avatar,
    required this.actions,
  });

  final AppSection section;
  final String title;
  final String? subtitle;
  final String? userName;
  final String? avatar;
  final List<FrameAction> actions;

  @override
  State<_TopBar> createState() => _TopBarState();
}

class _TopBarState extends State<_TopBar> {
  static const double _height = 55;
  static const double _collapsedSize = 44;

  late _TopBarFrame _displayedFrame;
  Timer? _expandTimer;
  bool _collapsed = false;

  @override
  void initState() {
    super.initState();
    _displayedFrame = _TopBarFrame.fromWidget(widget);
  }

  @override
  void didUpdateWidget(covariant _TopBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    final current = _TopBarFrame.fromWidget(widget);
    if (widget.section == oldWidget.section) {
      if (!_collapsed) _displayedFrame = current;
      return;
    }
    if (MediaQuery.disableAnimationsOf(context)) {
      _expandTimer?.cancel();
      _collapsed = false;
      _displayedFrame = current;
      return;
    }
    _expandTimer?.cancel();
    setState(() => _collapsed = true);
    // Keep the circle while the branch pager swaps, then reveal the latest
    // frame. Re-targeting the implicit animation makes rapid taps settle from
    // the current geometry instead of jumping back to a full-width bar.
    _expandTimer = Timer(AppMotion.headerHold, () {
      if (!mounted) return;
      setState(() {
        _collapsed = false;
        _displayedFrame = _TopBarFrame.fromWidget(widget);
      });
    });
  }

  @override
  void dispose() {
    _expandTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final current = _TopBarFrame.fromWidget(widget);
    final compact =
        current.section == AppSection.overview && current.userName != null
        ? UserAvatar(
            name: current.userName!,
            avatar: current.avatar ?? '',
            size: 30,
            showStatus: false,
          )
        : Icon(current.section.icon, size: 19, color: context.tokens.accent);

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        return SizedBox(
          height: _height,
          child: TweenAnimationBuilder<double>(
            tween: Tween<double>(end: _collapsed ? 1 : 0),
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : _collapsed
                ? AppMotion.headerCollapse
                : AppMotion.headerExpand,
            curve: _collapsed ? AppMotion.power3Out : AppMotion.expoOut,
            builder: (context, collapse, _) {
              final shellWidth = lerpDouble(width, _collapsedSize, collapse)!;
              final shellHeight = lerpDouble(
                _height,
                _collapsedSize,
                collapse,
              )!;
              final contentOpacity = (1 - collapse).clamp(0.0, 1.0);
              final compactOpacity = Curves.easeIn.transform(collapse);
              return Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned(
                    left: 0,
                    top: (_height - shellHeight) / 2,
                    width: shellWidth,
                    height: shellHeight,
                    child: IgnorePointer(
                      child: RepaintBoundary(
                        child: LiquidGlass(
                          key: const ValueKey('app-top-bar-shell'),
                          strong: true,
                          padding: EdgeInsets.zero,
                          borderRadius: BorderRadius.circular(
                            _collapsedSize / 2,
                          ),
                          child: const SizedBox.expand(),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    left: 0,
                    top: (_height - shellHeight) / 2,
                    width: shellWidth,
                    height: shellHeight,
                    child: IgnorePointer(
                      ignoring: _collapsed || contentOpacity < 0.98,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(_collapsedSize / 2),
                        child: OverflowBox(
                          alignment: Alignment.centerLeft,
                          minWidth: width,
                          maxWidth: width,
                          minHeight: _height,
                          maxHeight: _height,
                          child: Opacity(
                            opacity: contentOpacity,
                            child: ExcludeSemantics(
                              excluding: contentOpacity < 0.5,
                              child: RepaintBoundary(
                                child: _TopBarRow(
                                  frame: _displayedFrame,
                                  interactive: !_collapsed,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    left: 0,
                    top: (_height - _collapsedSize) / 2,
                    child: IgnorePointer(
                      child: ExcludeSemantics(
                        child: Opacity(
                          opacity: compactOpacity,
                          child: SizedBox.square(
                            dimension: _collapsedSize,
                            child: Center(child: compact),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        );
      },
    );
  }
}

class _TopBarRow extends StatelessWidget {
  const _TopBarRow({required this.frame, required this.interactive});

  final _TopBarFrame frame;
  final bool interactive;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final personal =
        frame.section == AppSection.overview && frame.userName != null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
      child: Row(
        children: [
          SizedBox.square(
            dimension: 39,
            child: personal
                ? UserAvatar(
                    name: frame.userName!,
                    avatar: frame.avatar ?? '',
                    size: 39,
                    showStatus: false,
                  )
                : SurfaceIcon(
                    icon: frame.section.icon,
                    size: 39,
                    iconSize: 19,
                    color: frame.section == AppSection.settings
                        ? t.textMuted
                        : t.accent,
                  ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  personal ? frame.userName! : frame.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontSize: 16,
                    height: 1.2,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  personal ? '用户的主页' : (frame.subtitle ?? frame.section.label),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: t.textMuted, fontSize: 11.5),
                ),
              ],
            ),
          ),
          for (final action in frame.actions)
            Padding(
              padding: const EdgeInsets.only(left: 1),
              child: IgnorePointer(
                ignoring: !interactive,
                child: _FrameActionButton(action: action),
              ),
            ),
        ],
      ),
    );
  }
}

class _AppDock extends StatefulWidget {
  const _AppDock({required this.section, this.onSectionSelected});

  final AppSection section;
  final ValueChanged<AppSection>? onSectionSelected;

  @override
  State<_AppDock> createState() => _AppDockState();
}

class _AppDockState extends State<_AppDock>
    with SingleTickerProviderStateMixin {
  late final AnimationController _slide;
  late double _from;
  late double _to;

  @override
  void initState() {
    super.initState();
    _from = widget.section.index.toDouble();
    _to = _from;
    _slide = AnimationController(
      vsync: this,
      duration: AppMotion.section,
      value: 1,
    );
  }

  @override
  void didUpdateWidget(covariant _AppDock oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.section == oldWidget.section) return;
    _from = _position;
    _to = widget.section.index.toDouble();
    if (MediaQuery.disableAnimationsOf(context)) {
      _slide.value = 1;
    } else {
      _slide.forward(from: 0);
    }
  }

  double get _position =>
      lerpDouble(_from, _to, AppMotion.spring.transform(_slide.value))!;

  @override
  void dispose() {
    _slide.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LiquidGlass(
      strong: true,
      padding: const EdgeInsets.all(6),
      borderRadius: BorderRadius.circular(26),
      child: SizedBox(
        height: 52,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final itemWidth = constraints.maxWidth / AppSection.values.length;
            final items = Positioned.fill(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final item in AppSection.values)
                    Expanded(
                      child: _DockItem(
                        item: item,
                        selected: widget.section == item,
                        onTap: () {
                          final select = widget.onSectionSelected;
                          if (select != null) {
                            select(item);
                          } else {
                            context.go(item.path);
                          }
                        },
                      ),
                    ),
                ],
              ),
            );
            return Stack(
              children: [
                AnimatedBuilder(
                  animation: _slide,
                  child: const RepaintBoundary(child: _DockPill()),
                  builder: (context, pill) {
                    return Positioned(
                      left: 0,
                      top: 0,
                      bottom: 0,
                      width: itemWidth,
                      child: Transform.translate(
                        offset: Offset(_position * itemWidth, 0),
                        // Moving a fixed-size pill avoids rebuilding the
                        // navigation row and re-laying it out every frame.
                        child: pill,
                      ),
                    );
                  },
                ),
                items,
              ],
            );
          },
        ),
      ),
    );
  }
}

class _DockPill extends StatelessWidget {
  const _DockPill();

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: t.accentSoft,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: Border.all(color: t.accent.withValues(alpha: 0.14)),
      ),
    );
  }
}

class _DockItem extends StatelessWidget {
  const _DockItem({
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final AppSection item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final color = selected ? t.accent : t.textMuted;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final labelStyle = Theme.of(context).textTheme.bodySmall?.copyWith(
      color: color,
      fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
      fontSize: 11,
    );
    return SpringPressable(
      onTap: onTap,
      semanticLabel: item.label,
      borderRadius: BorderRadius.circular(AppRadius.pill),
      pressedScale: 0.94,
      hoverScale: 1.015,
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedSlide(
              offset: selected ? const Offset(0, -0.05) : Offset.zero,
              duration: reduceMotion ? Duration.zero : AppMotion.standard,
              curve: AppMotion.spring,
              child: AnimatedScale(
                scale: selected ? 1.14 : 1,
                duration: reduceMotion ? Duration.zero : AppMotion.standard,
                curve: selected ? AppMotion.backOut : AppMotion.smooth,
                child: Icon(item.icon, size: 20, color: color),
              ),
            ),
            const SizedBox(height: 2),
            AnimatedDefaultTextStyle(
              duration: reduceMotion ? Duration.zero : AppMotion.standard,
              curve: AppMotion.smooth,
              style: labelStyle ?? const TextStyle(),
              child: Text(
                item.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FrameActionButton extends StatelessWidget {
  const _FrameActionButton({required this.action});

  final FrameAction action;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Tooltip(
      message: action.tooltip,
      excludeFromSemantics: true,
      child: SpringPressable(
        onTap: action.onPressed,
        semanticLabel: action.tooltip,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        pressedScale: 0.9,
        hoverScale: 1.05,
        hoverColor: t.surface.withValues(alpha: 0.72),
        child: SizedBox.square(
          dimension: 38,
          child: Icon(action.icon, size: 19, color: t.text),
        ),
      ),
    );
  }
}
