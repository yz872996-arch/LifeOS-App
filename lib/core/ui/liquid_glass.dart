import 'package:material_ui/material_ui.dart';
import 'package:liquid_glass_easy/liquid_glass_easy.dart';

import '../theme/app_theme.dart';
import 'ambient_background.dart';
import 'motion.dart';

export 'ambient_background.dart' show AmbientBackdrop, LiquidGlassHost;

class LiquidGlass extends StatelessWidget {
  const LiquidGlass({
    super.key,
    required this.child,
    this.padding,
    this.borderRadius = const BorderRadius.all(Radius.circular(AppRadius.xl)),
    this.strong = false,
    this.blur = 0.68,
    this.tint,
    this.showShadow = true,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final BorderRadius borderRadius;
  final bool strong;
  final double blur;
  final Color? tint;
  final bool showShadow;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final highContrast = MediaQuery.highContrastOf(context);
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final baseFill = strong ? t.glassStrong : t.glassFill;
    final fill = tint == null
        ? (strong ? t.glassStrong : t.glassFill)
        : Color.alphaBlend(
            tint!.withValues(alpha: strong ? 0.12 : 0.06),
            baseFill,
          );
    final content = Padding(padding: padding ?? EdgeInsets.zero, child: child);

    if (highContrast) {
      return RepaintBoundary(
        child: ClipRRect(
          borderRadius: borderRadius,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: t.surface,
              borderRadius: borderRadius,
              border: Border.all(color: t.border, width: 1.2),
            ),
            child: content,
          ),
        ),
      );
    }

    final radius = borderRadius.topLeft.x.isFinite
        ? borderRadius.topLeft.x
        : AppRadius.xl;
    final shape = LiquidGlassShape.continuousRoundedRectangle(
      cornerRadius: radius,
      clipQuality: LiquidGlassClipQuality.exact,
    );
    final specular = LiquidGlassLight.specular(
      thickness: strong ? 2.6 : 2.2,
      sharpness: 0.86,
      spread: 0.82,
      intensity: dark ? 1.05 : 1.05,
      color: Colors.white.withValues(alpha: dark ? 0.40 : 0.55),
    );
    final glow = LiquidGlassLight.glow(
      thickness: strong ? 4 : 3.4,
      spread: 0.28,
      intensity: dark ? 0.30 : 0.30,
      oppositeIntensity: 0.55,
      color: Colors.white.withValues(alpha: dark ? 0.08 : 0.14),
    );

    Widget glass;
    if (LiquidGlassHost.isAvailable(context) && !reducedMotion) {
      glass = LiquidGlassLens(
        style: LiquidGlassStyle(
          shape: shape,
          specular: specular,
          glow: glow,
          color: fill,
          blur: blur,
          saturation: dark ? 1.34 : 1.28,
          refractionIndex: strong ? 1.12 : 1.08,
          refractionWidth: strong ? 30 : 24,
          magnification: strong ? 1.04 : 1.022,
          dispersion: strong ? 1.4 : 0.9,
        ),
        child: content,
      );
    } else {
      glass = LiquidGlassLite(
        shape: shape,
        specular: specular,
        glow: glow,
        color: fill,
        blur: blur,
        magnification: strong ? 1.028 : 1.018,
        child: content,
      );
    }

    if (showShadow) {
      glass = LiquidGlassShadow(
        blur: strong ? 10 : 6,
        opacity: dark ? 0.24 : 0.16,
        offset: Offset(0, strong ? 10 : 6),
        cornerRadius: radius,
        inset: 1,
        insideGlass: false,
        child: glass,
      );
    }

    return RepaintBoundary(child: glass);
  }
}

class GlassIconButton extends StatelessWidget {
  const GlassIconButton({
    super.key,
    required this.tooltip,
    required this.icon,
    required this.onPressed,
    this.size = 42,
    this.iconSize = 20,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback? onPressed;
  final double size;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Tooltip(
      message: tooltip,
      excludeFromSemantics: true,
      child: SpringPressable(
        onTap: onPressed,
        semanticLabel: tooltip,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        hoverColor: t.accent.withValues(alpha: 0.07),
        child: LiquidGlass(
          borderRadius: BorderRadius.circular(AppRadius.pill),
          showShadow: false,
          child: SizedBox.square(
            dimension: size,
            child: Icon(
              icon,
              size: iconSize,
              color: onPressed == null ? t.textMuted : t.text,
            ),
          ),
        ),
      ),
    );
  }
}

enum ContentSurfaceRole { hero, data, group, notice }

/// Content stays crisp and mostly opaque so glass remains a functional layer.
class ContentSurface extends StatelessWidget {
  const ContentSurface({
    super.key,
    required this.child,
    this.role = ContentSurfaceRole.group,
    this.padding = const EdgeInsets.all(AppSpacing.md),
    this.borderRadius,
    this.color,
    this.onTap,
    this.onLongPress,
    this.highlight = false,
  });

  final Widget child;
  final ContentSurfaceRole role;
  final EdgeInsetsGeometry padding;
  final BorderRadius? borderRadius;
  final Color? color;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final light = Theme.of(context).brightness == Brightness.light;
    final highContrast = MediaQuery.highContrastOf(context);
    final radius =
        borderRadius ??
        BorderRadius.all(
          Radius.circular(switch (role) {
            ContentSurfaceRole.hero => AppRadius.xl,
            ContentSurfaceRole.data => 14,
            ContentSurfaceRole.group => AppRadius.lg,
            ContentSurfaceRole.notice => AppRadius.md,
          }),
        );
    final fill = switch (role) {
      ContentSurfaceRole.hero =>
        light
            ? [
                t.surface.withValues(alpha: 0.985),
                t.surface.withValues(alpha: 0.93),
              ]
            : [
                t.surface.withValues(alpha: 0.94),
                t.surface.withValues(alpha: 0.86),
              ],
      ContentSurfaceRole.data =>
        light
            ? [
                t.surface.withValues(alpha: 0.97),
                t.surface.withValues(alpha: 0.92),
              ]
            : [
                t.surface.withValues(alpha: 0.90),
                t.surface.withValues(alpha: 0.82),
              ],
      ContentSurfaceRole.group =>
        light
            ? [
                t.surface.withValues(alpha: 0.955),
                t.surface.withValues(alpha: 0.895),
              ]
            : [
                t.surface.withValues(alpha: 0.86),
                t.surface.withValues(alpha: 0.78),
              ],
      ContentSurfaceRole.notice =>
        light
            ? [
                t.surfaceAlt.withValues(alpha: 0.88),
                t.surface.withValues(alpha: 0.84),
              ]
            : [
                t.surfaceAlt.withValues(alpha: 0.80),
                t.surface.withValues(alpha: 0.72),
              ],
    };
    final borderColor = highlight
        ? t.accent.withValues(alpha: 0.30)
        : t.glassStroke.withValues(
            alpha: switch (role) {
              ContentSurfaceRole.hero => 0.56,
              ContentSurfaceRole.data => 0.46,
              ContentSurfaceRole.group => 0.36,
              ContentSurfaceRole.notice => 0.42,
            },
          );
    final shadow = switch (role) {
      ContentSurfaceRole.hero => (
        blur: 18.0,
        offset: 7.0,
        alpha: light ? 0.28 : 0.38,
      ),
      ContentSurfaceRole.data => (
        blur: 8.0,
        offset: 4.0,
        alpha: light ? 0.17 : 0.30,
      ),
      ContentSurfaceRole.group => (
        blur: 10.0,
        offset: 4.0,
        alpha: light ? 0.12 : 0.24,
      ),
      ContentSurfaceRole.notice => (blur: 0.0, offset: 0.0, alpha: 0.0),
    };
    final surface = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: highContrast ? t.surface : color,
        gradient: color == null && !highContrast
            ? LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: fill,
              )
            : null,
        borderRadius: radius,
        border: Border.all(
          color: highContrast ? t.border : borderColor,
          width: highContrast ? 1.2 : 1,
        ),
      ),
      child: child,
    );
    // 卡片曾经逐张挂 BackdropFilter：视频背景下每帧都要重新做一次高斯模糊，
    // 5 张卡就是 5 次全屏采样。提高不透明度后仍是分层表面，但不再模糊背景。
    final glass = ClipRRect(borderRadius: radius, child: surface);
    final shadowed = shadow.alpha <= 0 || highContrast
        ? glass
        : DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: radius,
              boxShadow: [
                BoxShadow(
                  color: t.shadow.withValues(alpha: shadow.alpha),
                  blurRadius: shadow.blur,
                  offset: Offset(0, shadow.offset),
                ),
              ],
            ),
            child: glass,
          );
    if (onTap == null && onLongPress == null) return shadowed;
    return SpringPressable(
      onTap: onTap,
      onLongPress: onLongPress,
      borderRadius: radius,
      pressedScale: 0.985,
      hoverScale: 1.003,
      hoverColor: t.accent.withValues(alpha: 0.035),
      child: shadowed,
    );
  }
}

class SurfaceIcon extends StatelessWidget {
  const SurfaceIcon({
    super.key,
    required this.icon,
    this.color,
    this.size = 40,
    this.iconSize = 20,
  });

  final IconData icon;
  final Color? color;
  final double size;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final tone = color ?? t.textMuted;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: tone.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(size * 0.34),
        border: Border.all(color: tone.withValues(alpha: 0.12)),
      ),
      child: Icon(icon, size: iconSize, color: tone),
    );
  }
}

class SpringActionButton extends StatelessWidget {
  const SpringActionButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.loading = false,
    this.tonal = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool loading;
  final bool tonal;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final scheme = Theme.of(context).colorScheme;
    final foreground = tonal ? t.accent : scheme.onPrimary;
    final disabled = onPressed == null || loading;
    return SpringPressable(
      onTap: disabled ? null : onPressed,
      semanticLabel: label,
      borderRadius: BorderRadius.circular(AppRadius.md),
      pressedScale: 0.975,
      hoverScale: 1.008,
      child: AnimatedOpacity(
        opacity: disabled ? 0.62 : 1,
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : AppMotion.quick,
        child: Container(
          height: 50,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            gradient: tonal
                ? null
                : LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Color.lerp(t.accent, Colors.white, 0.08)!,
                      t.accent,
                    ],
                  ),
            color: tonal ? t.accentSoft : null,
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(
              color: tonal
                  ? t.accent.withValues(alpha: 0.8)
                  : Colors.white.withValues(alpha: 0.18),
            ),
            boxShadow: tonal
                ? null
                : [
                    BoxShadow(
                      color: t.accent.withValues(alpha: 0.2),
                      blurRadius: 18,
                      offset: const Offset(0, 8),
                    ),
                  ],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (loading) ...[
                LifeLoader(size: 17, strokeWidth: 2, color: foreground),
                const SizedBox(width: AppSpacing.sm),
              ] else if (icon != null) ...[
                Icon(icon, size: 18, color: foreground),
                const SizedBox(width: AppSpacing.xs),
              ],
              Text(
                label,
                style: Theme.of(context).textTheme.labelLarge
                    ?.copyWith(color: foreground, fontWeight: FontWeight.w700),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
