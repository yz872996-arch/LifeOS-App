import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import 'life_icons.dart';
import 'liquid_glass.dart';
import 'motion.dart';

class DetailScaffold extends StatelessWidget {
  const DetailScaffold({
    super.key,
    required this.title,
    required this.child,
    this.subtitle,
    this.actions = const [],
  });

  final String title;
  final String? subtitle;
  final List<Widget> actions;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final wide = MediaQuery.sizeOf(context).width >= AppBreakpoints.desktop;
    final horizontal = wide ? AppSpacing.lg : AppSpacing.md;
    return Scaffold(
      // 不透明底色：转场时不会透出上一页，也不会在返回过程中露出深色底。
      backgroundColor: t.pageBg,
      body: Stack(
        children: [
          // 详情页必须自带不透明底色：路由转场时如果透出上一页，
          // 会看到上一页内容停在半屏，等首帧渲染完才消失。
          const Positioned.fill(child: DetailBackdrop()),
          SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(horizontal, 8, horizontal, 0),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        maxWidth: AppSpacing.desktopMaxContentWidth,
                      ),
                      child: ContentSurface(
                        role: ContentSurfaceRole.hero,
                        padding: const EdgeInsets.fromLTRB(6, 7, 8, 7),
                        borderRadius: BorderRadius.circular(AppRadius.xl),
                        child: Row(
                          children: [
                            Tooltip(
                              message: '返回',
                              child: IconButton(
                                onPressed: () {
                                  LifeHaptics.fire(LifeHaptic.impact);
                                  Navigator.of(context).maybePop();
                                },
                                icon: Icon(
                                  Theme.of(context).platform ==
                                          TargetPlatform.iOS
                                      ? LifeIcons.back
                                      : Icons.arrow_back_rounded,
                                  size: 20,
                                ),
                              ),
                            ),
                            const SizedBox(width: 2),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium
                                        ?.copyWith(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w700,
                                        ),
                                  ),
                                  if (subtitle != null)
                                    Text(
                                      subtitle!,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall
                                          ?.copyWith(
                                            color: t.textMuted,
                                            fontSize: 11.5,
                                          ),
                                    ),
                                ],
                              ),
                            ),
                            ...actions,
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Expanded(child: child),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 详情页的静态底色：用主题色做一层轻渐变，不依赖背景视频纹理。
/// 比透明页更稳，也避免转场时重新合成视频帧。
class DetailBackdrop extends StatelessWidget {
  const DetailBackdrop({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final light = Theme.of(context).brightness == Brightness.light;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            t.pageBg,
            Color.lerp(t.pageBg, t.ambientA, light ? 0.22 : 0.20)!,
            Color.lerp(t.pageBg, t.ambientB, light ? 0.14 : 0.12)!,
          ],
        ),
      ),
    );
  }
}
