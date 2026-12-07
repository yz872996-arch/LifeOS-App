import 'dart:ui' show lerpDouble;

import 'package:material_ui/material_ui.dart';

/// 全局设计 token：颜色、圆角、间距只在这里定义。
@immutable
class AppTokens extends ThemeExtension<AppTokens> {
  const AppTokens({
    required this.pageBg,
    required this.ambientA,
    required this.ambientB,
    required this.ambientC,
    required this.surface,
    required this.surfaceAlt,
    required this.border,
    required this.glassFill,
    required this.glassStrong,
    required this.glassStroke,
    required this.glassHighlight,
    required this.shadow,
    required this.text,
    required this.textMuted,
    required this.accent,
    required this.accentSoft,
    required this.amber,
    required this.amberSoft,
    required this.info,
    required this.infoSoft,
    required this.danger,
  });

  final Color pageBg;
  final Color ambientA;
  final Color ambientB;
  final Color ambientC;
  final Color surface;
  final Color surfaceAlt;
  final Color border;
  final Color glassFill;
  final Color glassStrong;
  final Color glassStroke;
  final Color glassHighlight;
  final Color shadow;
  final Color text;
  final Color textMuted;
  final Color accent;
  final Color accentSoft;
  final Color amber;
  final Color amberSoft;
  final Color info;
  final Color infoSoft;
  final Color danger;

  static const light = AppTokens(
    pageBg: Color(0xFFE6EFF5),
    ambientA: Color(0xFFB8DFFF),
    ambientB: Color(0xFFB9E9E6),
    ambientC: Color(0xFFF3E3BC),
    surface: Color(0xFFFAFDFF),
    surfaceAlt: Color(0xFFE4EDF5),
    border: Color(0xFFB4C8DA),
    glassFill: Color(0x4DFFFFFF),
    glassStrong: Color(0x66FFFFFF),
    glassStroke: Color(0xA6FFFFFF),
    glassHighlight: Color(0xFFFFFFFF),
    shadow: Color(0x2E16354D),
    text: Color(0xFF06121E),
    textMuted: Color(0xFF384B5E),
    accent: Color(0xFF0062C4),
    accentSoft: Color(0xFFD8EAFF),
    amber: Color(0xFF8A4E00),
    amberSoft: Color(0xFFFFE8C2),
    info: Color(0xFF0E7490),
    infoSoft: Color(0xFFD8F3F7),
    danger: Color(0xFFD42F47),
  );

  static const dark = AppTokens(
    pageBg: Color(0xFF050B12),
    ambientA: Color(0xFF0A4F7A),
    ambientB: Color(0xFF075E5E),
    ambientC: Color(0xFF9B743A),
    surface: Color(0xFF0D1924),
    surfaceAlt: Color(0xFF152635),
    border: Color(0xFF294355),
    glassFill: Color(0x260A121A),
    glassStrong: Color(0x400B1520),
    glassStroke: Color(0x3DFFFFFF),
    glassHighlight: Color(0x8AFFFFFF),
    shadow: Color(0xB3000000),
    text: Color(0xFFF2F7FB),
    textMuted: Color(0xFFA6B8C8),
    accent: Color(0xFF66C7FF),
    accentSoft: Color(0xFF103A54),
    amber: Color(0xFFFFC46B),
    amberSoft: Color(0xFF3A2A16),
    info: Color(0xFF7DDFF0),
    infoSoft: Color(0xFF123942),
    danger: Color(0xFFFF8491),
  );

  @override
  AppTokens copyWith({
    Color? pageBg,
    Color? ambientA,
    Color? ambientB,
    Color? ambientC,
    Color? surface,
    Color? surfaceAlt,
    Color? border,
    Color? glassFill,
    Color? glassStrong,
    Color? glassStroke,
    Color? glassHighlight,
    Color? shadow,
    Color? text,
    Color? textMuted,
    Color? accent,
    Color? accentSoft,
    Color? amber,
    Color? amberSoft,
    Color? info,
    Color? infoSoft,
    Color? danger,
  }) {
    return AppTokens(
      pageBg: pageBg ?? this.pageBg,
      ambientA: ambientA ?? this.ambientA,
      ambientB: ambientB ?? this.ambientB,
      ambientC: ambientC ?? this.ambientC,
      surface: surface ?? this.surface,
      surfaceAlt: surfaceAlt ?? this.surfaceAlt,
      border: border ?? this.border,
      glassFill: glassFill ?? this.glassFill,
      glassStrong: glassStrong ?? this.glassStrong,
      glassStroke: glassStroke ?? this.glassStroke,
      glassHighlight: glassHighlight ?? this.glassHighlight,
      shadow: shadow ?? this.shadow,
      text: text ?? this.text,
      textMuted: textMuted ?? this.textMuted,
      accent: accent ?? this.accent,
      accentSoft: accentSoft ?? this.accentSoft,
      amber: amber ?? this.amber,
      amberSoft: amberSoft ?? this.amberSoft,
      info: info ?? this.info,
      infoSoft: infoSoft ?? this.infoSoft,
      danger: danger ?? this.danger,
    );
  }

  @override
  AppTokens lerp(AppTokens? other, double t) {
    if (other == null) return this;
    return AppTokens(
      pageBg: Color.lerp(pageBg, other.pageBg, t)!,
      ambientA: Color.lerp(ambientA, other.ambientA, t)!,
      ambientB: Color.lerp(ambientB, other.ambientB, t)!,
      ambientC: Color.lerp(ambientC, other.ambientC, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceAlt: Color.lerp(surfaceAlt, other.surfaceAlt, t)!,
      border: Color.lerp(border, other.border, t)!,
      glassFill: Color.lerp(glassFill, other.glassFill, t)!,
      glassStrong: Color.lerp(glassStrong, other.glassStrong, t)!,
      glassStroke: Color.lerp(glassStroke, other.glassStroke, t)!,
      glassHighlight: Color.lerp(glassHighlight, other.glassHighlight, t)!,
      shadow: Color.lerp(shadow, other.shadow, t)!,
      text: Color.lerp(text, other.text, t)!,
      textMuted: Color.lerp(textMuted, other.textMuted, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      accentSoft: Color.lerp(accentSoft, other.accentSoft, t)!,
      amber: Color.lerp(amber, other.amber, t)!,
      amberSoft: Color.lerp(amberSoft, other.amberSoft, t)!,
      info: Color.lerp(info, other.info, t)!,
      infoSoft: Color.lerp(infoSoft, other.infoSoft, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
    );
  }
}

class AppSpacing {
  const AppSpacing._();

  static const xxs = 4.0;
  static const xs = 6.0;
  static const sm = 10.0;
  static const md = 14.0;
  static const lg = 20.0;
  static const xl = 28.0;
  static const page = 16.0;
  static const maxContentWidth = 720.0;
  static const desktopPage = 28.0;
  static const desktopMaxContentWidth = 1360.0;
}

class AppRadius {
  const AppRadius._();

  static const sm = 10.0;
  static const md = 13.0;
  static const lg = 16.0;
  static const xl = 22.0;
  static const xxl = 28.0;
  static const pill = 999.0;
}

class AppMotion {
  const AppMotion._();

  static const quick = Duration(milliseconds: 150);
  static const standard = Duration(milliseconds: 280);
  static const reveal = Duration(milliseconds: 520);
  static const route = Duration(milliseconds: 340);
  static const detail = route;
  static const detailExit = standard;

  /// GSAP `expo.out`: a fast start that settles without a visible bounce.
  static const page = Duration(milliseconds: 480);

  /// Branch switch: a short exit beat followed by a light arrival.
  static const section = Duration(milliseconds: 300);

  /// Top-bar geometry: collapse, hold while the page changes, then expand.
  static const headerCollapse = Duration(milliseconds: 165);
  static const headerHold = Duration(milliseconds: 150);
  static const headerExpand = Duration(milliseconds: 280);
  static const loadingPulse = Duration(milliseconds: 1600);

  /// GSAP `power1.out`: quick, gentle settle.
  static const power1Out = Cubic(0.25, 0.46, 0.45, 0.94);

  /// GSAP `power2.out`: used for short scroll and layout reveals.
  static const power2Out = Cubic(0.215, 0.61, 0.355, 1);

  /// GSAP `power3.out`: used when an element should look decisive, not snappy.
  static const power3Out = Cubic(0.165, 0.84, 0.44, 1);

  /// GSAP `power4.out`: long tail without overshoot.
  static const power4Out = Cubic(0.23, 1, 0.32, 1);

  /// One curve for pushed details and left/right section changes.
  static const detailCurve = power3Out;
  static const detailExitCurve = power2Out;
  static const flightCurve = power4Out;

  /// GSAP `expo.out`: long, soft landing for page-level motion.
  static const expoOut = Cubic(0.19, 1, 0.22, 1);

  /// GSAP `back.out(1.7)`: reserved for press feedback and small emphasis.
  static const backOut = Cubic(0.34, 1.56, 0.64, 1);

  /// GSAP `back.out(1.2)`: a hint of elasticity for morphing geometry.
  static const backOutSoft = Cubic(0.34, 1.22, 0.64, 1);

  /// GSAP `sine.inOut`: the breathing rhythm for buffering states.
  static const sineInOut = Cubic(0.37, 0, 0.63, 1);

  static const loaderLoop = Duration(milliseconds: 1450);
  static const bufferLoop = Duration(milliseconds: 1600);
  static const spring = Cubic(0.16, 1.16, 0.32, 1);
  static const smooth = power3Out;
  static const emphasized = Cubic(0.2, 0, 0, 1);
}

class AppBreakpoints {
  const AppBreakpoints._();

  static const desktop = 1000.0;
  static const wideContent = 780.0;
  static const fullWidthContent = 1200.0;
}

extension AppThemeX on BuildContext {
  AppTokens get tokens => Theme.of(this).extension<AppTokens>()!;
}

class AppTheme {
  const AppTheme._();

  static List<Shadow> _textShadows(
    Brightness brightness, {
    bool strong = false,
  }) {
    final dark = brightness == Brightness.dark;
    return [
      Shadow(
        color: Colors.black.withValues(
          alpha: dark ? (strong ? 0.48 : 0.34) : (strong ? 0.28 : 0.18),
        ),
        blurRadius: strong ? 12 : 8,
        offset: const Offset(0, 1),
      ),
    ];
  }

  static ThemeData light({Color? glassTint}) => _build(
    glassTint == null
        ? AppTokens.light
        : _withGlassTint(AppTokens.light, glassTint, Brightness.light),
    Brightness.light,
  );

  static ThemeData dark({Color? glassTint}) => _build(
    glassTint == null
        ? AppTokens.dark
        : _withGlassTint(AppTokens.dark, glassTint, Brightness.dark),
    Brightness.dark,
  );

  /// 液态玻璃着色：只混入玻璃填充与描边，文字和强调色保持对比度。
  static AppTokens _withGlassTint(
    AppTokens base,
    Color tint,
    Brightness brightness,
  ) {
    final light = brightness == Brightness.light;
    return base.copyWith(
      glassFill: Color.alphaBlend(
        tint.withValues(alpha: light ? 0.14 : 0.18),
        base.glassFill,
      ),
      glassStrong: Color.alphaBlend(
        tint.withValues(alpha: light ? 0.20 : 0.24),
        base.glassStrong,
      ),
      glassStroke: Color.alphaBlend(
        tint.withValues(alpha: light ? 0.34 : 0.28),
        base.glassStroke,
      ),
      pageBg: Color.alphaBlend(
        tint.withValues(alpha: light ? 0.05 : 0.08),
        base.pageBg,
      ),
    );
  }

  static ThemeData _build(AppTokens t, Brightness brightness) {
    final scheme =
        ColorScheme.fromSeed(
          seedColor: t.accent,
          brightness: brightness,
        ).copyWith(
          primary: t.accent,
          onPrimary: brightness == Brightness.light
              ? Colors.white
              : const Color(0xFF001521),
          surface: t.surface,
          onSurface: t.text,
          surfaceContainerHighest: t.surfaceAlt,
          outlineVariant: t.border,
          error: t.danger,
        );

    final base = ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: t.pageBg,
      splashFactory: NoSplash.splashFactory,
      focusColor: t.accent.withValues(alpha: 0.12),
      hoverColor: t.accent.withValues(alpha: 0.06),
      highlightColor: t.accent.withValues(alpha: 0.08),
    );

    final textTheme = base.textTheme
        .apply(bodyColor: t.text, displayColor: t.text)
        .copyWith(
          headlineMedium: TextStyle(
            fontSize: 28,
            height: 1.2,
            fontWeight: FontWeight.w700,
            color: t.text,
            letterSpacing: 0,
            shadows: _textShadows(brightness, strong: true),
          ),
          titleLarge: TextStyle(
            fontSize: 20,
            height: 1.3,
            fontWeight: FontWeight.w600,
            color: t.text,
            letterSpacing: 0,
            shadows: _textShadows(brightness, strong: true),
          ),
          titleMedium: TextStyle(
            fontSize: 15,
            height: 1.4,
            fontWeight: FontWeight.w600,
            color: t.text,
            letterSpacing: 0,
            shadows: _textShadows(brightness),
          ),
          bodyLarge: TextStyle(
            fontSize: 15,
            height: 1.5,
            color: t.text,
            letterSpacing: 0,
            shadows: _textShadows(brightness),
          ),
          bodyMedium: TextStyle(
            fontSize: 14,
            height: 1.5,
            color: t.text,
            letterSpacing: 0,
            shadows: _textShadows(brightness),
          ),
          bodySmall: TextStyle(
            fontSize: 12.5,
            height: 1.45,
            color: t.textMuted,
            letterSpacing: 0,
            shadows: _textShadows(brightness),
          ),
          labelLarge: TextStyle(
            fontSize: 14.5,
            fontWeight: FontWeight.w600,
            letterSpacing: 0,
            shadows: _textShadows(brightness),
          ),
        );

    return base.copyWith(
      textTheme: textTheme,
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: textTheme.titleMedium,
        iconTheme: IconThemeData(color: t.text, size: 21),
      ),
      cardTheme: CardThemeData(
        color: t.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          side: BorderSide(color: t.border),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: t.surface.withValues(alpha: 0.82),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 15,
          vertical: 15,
        ),
        hintStyle: textTheme.bodyMedium?.copyWith(color: t.textMuted),
        labelStyle: textTheme.bodySmall,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: BorderSide(color: t.border.withValues(alpha: 0.9)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: BorderSide(color: t.border.withValues(alpha: 0.9)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: BorderSide(color: t.accent, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: BorderSide(color: t.danger),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: BorderSide(color: t.danger, width: 1.4),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 46),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
          elevation: 0,
          backgroundColor: t.accent,
          foregroundColor: brightness == Brightness.light
              ? Colors.white
              : const Color(0xFF001521),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.md),
          ),
          textStyle: textTheme.labelLarge,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 44),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          foregroundColor: t.text,
          side: BorderSide(color: t.border),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.md),
          ),
          textStyle: textTheme.labelLarge,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: t.accent,
          minimumSize: const Size(44, 44),
          textStyle: textTheme.labelLarge,
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          foregroundColor: t.text,
          minimumSize: const Size(42, 42),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.pill),
          ),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: t.surface,
        selectedColor: t.accentSoft,
        disabledColor: t.surfaceAlt,
        side: BorderSide(color: t.border),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.pill),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
        labelStyle: textTheme.bodySmall?.copyWith(
          color: t.text,
          fontWeight: FontWeight.w600,
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: t.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.xl),
          side: BorderSide(color: t.border),
        ),
      ),
      dividerTheme: DividerThemeData(color: t.border, thickness: 1, space: 1),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: t.text,
        contentTextStyle: TextStyle(color: t.surface, fontSize: 14),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? Colors.white
              : t.textMuted,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) =>
              states.contains(WidgetState.selected) ? t.accent : t.surfaceAlt,
        ),
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: t.accent,
        linearTrackColor: t.surfaceAlt,
        circularTrackColor: t.surfaceAlt,
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: _LifeOsPageTransitionBuilder(),
          TargetPlatform.iOS: _LifeOsPageTransitionBuilder(),
          TargetPlatform.macOS: _LifeOsPageTransitionBuilder(),
          TargetPlatform.windows: _LifeOsPageTransitionBuilder(),
          TargetPlatform.linux: _LifeOsPageTransitionBuilder(),
          TargetPlatform.fuchsia: _LifeOsPageTransitionBuilder(),
        },
      ),
      extensions: [t],
    );
  }
}

class _LifeOsPageTransitionBuilder extends PageTransitionsBuilder {
  const _LifeOsPageTransitionBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    final enter = CurvedAnimation(
      parent: animation,
      curve: AppMotion.detailCurve,
      reverseCurve: AppMotion.detailExitCurve,
    );
    return FadeTransition(
      opacity: enter,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, 0.012),
          end: Offset.zero,
        ).animate(enter),
        child: child,
      ),
    );
  }
}

/// 主题里也保留一份插值，方便以后做主题切换动画。
double lerpRadius(double a, double b, double t) => lerpDouble(a, b, t)!;
