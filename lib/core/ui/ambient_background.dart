import 'dart:async';
import 'dart:io' show File, Platform;
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:video_player/video_player.dart';
import 'package:liquid_glass_easy/liquid_glass_easy.dart';

import '../../features/appearance/application/backdrop_settings.dart';

const _phoneVideoAsset = 'asset:///assets/backgrounds/phone_wallpaper.mp4';
const _phonePosterAsset = 'assets/backgrounds/phone_wallpaper_poster.jpg';
const _desktopFallbackVideo = 'asset:///assets/backgrounds/rain_garden.mp4';
const _desktopFallbackPoster = 'assets/backgrounds/rain_garden_poster.png';

/// 手机端用竖屏素材，Windows 端优先播放安装目录里的桌面素材。
bool get _isPhone => Platform.isAndroid || Platform.isIOS;
String get _bundledVideo => _isPhone ? _phoneVideoAsset : _desktopFallbackVideo;
String get _bundledPoster =>
    _isPhone ? _phonePosterAsset : _desktopFallbackPoster;

/// Windows 桌面端的背景视频放在安装目录 `data/backgrounds/ingame.mp4`，
/// 不进入 Flutter 资源包，避免把几十 MB 的素材塞进 Android 安装包。
String? _desktopBackdropPath() {
  if (!Platform.isWindows) return null;
  final dir = File(Platform.resolvedExecutable).parent.path;
  final file = File('$dir/data/backgrounds/ingame.mp4');
  return file.existsSync() ? file.path : null;
}

/// Full-canvas video backdrop, color-graded for both appearances; light mode is
/// a cool, misted interpretation of the footage. Windows plays
/// `data/backgrounds/ingame.mp4` from the install directory when present and
/// falls back to the bundled clip otherwise.
class AmbientBackdrop extends ConsumerWidget {
  const AmbientBackdrop({
    super.key,
    required this.child,
    this.allowVideo = true,
  });

  final Widget child;
  final bool allowVideo;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(backdropSettingsProvider);
    final light = Theme.of(context).brightness == Brightness.light;
    final highContrast = MediaQuery.highContrastOf(context);
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    final customPath = settings.customImagePath;
    final customFile = customPath == null ? null : File(customPath);
    final hasCustom = customFile != null && customFile.existsSync();
    final customVideoPath = settings.customVideoPath;
    final customVideoFile = customVideoPath == null
        ? null
        : File(customVideoPath);
    final hasCustomVideo =
        customVideoFile != null && customVideoFile.existsSync();
    final videoEnabled =
        allowVideo &&
        settings.enabled &&
        !hasCustom &&
        !hasCustomVideo &&
        !reducedMotion &&
        !_isWidgetTest &&
        !kIsWeb;

    final backdrop = Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(
          color: light ? const Color(0xFFDCEAF1) : const Color(0xFF050B12),
        ),
        Positioned.fill(
          child: RepaintBoundary(
            child: _BackdropBlur(
              sigma: settings.blur,
              child: ColorFiltered(
                colorFilter: ColorFilter.matrix(
                  light ? _lightGrade : _darkGrade,
                ),
                child: hasCustom
                    ? Image.file(
                        customFile,
                        fit: BoxFit.cover,
                        alignment: Alignment.center,
                        filterQuality: FilterQuality.medium,
                        excludeFromSemantics: true,
                      )
                    : hasCustomVideo
                    ? _CustomVideoLayer(
                        path: customVideoFile.path,
                        speed: settings.speed,
                        enabled:
                            allowVideo && settings.enabled && !reducedMotion,
                      )
                    : _RainGardenLayer(
                        enabled: videoEnabled,
                        source: settings.source,
                        speed: settings.speed,
                      ),
              ),
            ),
          ),
        ),
        // 用底色直接混合代替 Opacity，避免视频每帧走 saveLayer。
        if (settings.opacity < 0.999)
          Positioned.fill(
            child: IgnorePointer(
              child: ColoredBox(
                color:
                    (light ? const Color(0xFFDCEAF1) : const Color(0xFF050B12))
                        .withValues(alpha: 1 - settings.opacity),
              ),
            ),
          ),
        Positioned.fill(
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: light
                      ? [
                          const Color(0x2EF7FCFF),
                          const Color(0x24DDEFF5),
                          const Color(0x4DE8F1F3),
                          const Color(0x7ADCEAF0),
                        ]
                      : [
                          const Color(0x4D02070D),
                          const Color(0x2602080E),
                          const Color(0x59040A10),
                          const Color(0xA603080D),
                        ],
                  stops: const [0, 0.34, 0.7, 1],
                ),
              ),
            ),
          ),
        ),
        Positioned.fill(
          child: IgnorePointer(
            child: CustomPaint(
              painter: _AmbientFieldPainter(
                light: light,
                highContrast: highContrast,
              ),
            ),
          ),
        ),
        if (settings.dim > 0.001)
          Positioned.fill(
            child: IgnorePointer(
              child: ColoredBox(
                color: Colors.black.withValues(alpha: settings.dim),
              ),
            ),
          ),
      ],
    );

    if (highContrast || _isWidgetTest) {
      return Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(child: backdrop),
          child,
        ],
      );
    }

    // 手机端每帧重抓整屏背景（还叠着视频）是掉帧主因：改成缓存快照，
    // 折射效果仍在，但不再逐帧读回。桌面端保留实时抓取。
    final realTimeCapture = !reducedMotion && !_isPhone;
    return LiquidGlassView(
      backgroundWidget: backdrop,
      pixelRatio: Platform.isWindows ? 0.62 : 0.72,
      refreshRate: _isPhone
          ? LiquidGlassRefreshRate.low
          : LiquidGlassRefreshRate.medium,
      realTimeCapture: realTimeCapture,
      useSync: true,
      child: LiquidGlassHost(child: child),
    );
  }
}

/// Marks the subtree that owns a live [LiquidGlassView] capture.
///
/// Widget tests and high-contrast mode use the shader-free surface instead of
/// starting the background capture pipeline.
class LiquidGlassHost extends InheritedWidget {
  const LiquidGlassHost({super.key, required super.child});

  static bool isAvailable(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<LiquidGlassHost>() != null;

  @override
  bool updateShouldNotify(LiquidGlassHost oldWidget) => false;
}

class _BackdropBlur extends StatelessWidget {
  const _BackdropBlur({required this.sigma, required this.child});

  final double sigma;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (sigma <= 0.05) return child;
    return ImageFiltered(
      imageFilter: ImageFilter.blur(
        sigmaX: sigma,
        sigmaY: sigma,
        tileMode: TileMode.decal,
      ),
      child: child,
    );
  }
}

/// Picks the playback backend: phones use the platform video plugin, desktops
/// use media_kit (mpv), which also handles the external `data/backgrounds` file.
class _RainGardenLayer extends StatelessWidget {
  const _RainGardenLayer({
    required this.enabled,
    required this.source,
    required this.speed,
  });

  final bool enabled;
  final BackdropSource source;
  final double speed;

  @override
  Widget build(BuildContext context) {
    if (_isPhone) {
      return _PhoneVideoLayer(enabled: enabled, source: source, speed: speed);
    }
    return _DesktopVideoLayer(enabled: enabled, source: source, speed: speed);
  }
}

class _DesktopVideoLayer extends StatefulWidget {
  const _DesktopVideoLayer({
    required this.enabled,
    required this.source,
    required this.speed,
  });

  final bool enabled;
  final BackdropSource source;
  final double speed;

  @override
  State<_DesktopVideoLayer> createState() => _DesktopVideoLayerState();
}

class _DesktopVideoLayerState extends State<_DesktopVideoLayer>
    with WidgetsBindingObserver {
  Player? _player;
  VideoController? _controller;
  Timer? _startTimer;
  bool _showVideo = false;
  String? _localVideoPath;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _localVideoPath = _desktopBackdropPath();
    if (widget.enabled) _scheduleStart();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.paused:
      case AppLifecycleState.inactive:
      case AppLifecycleState.detached:
        _player?.pause();
        return;
      case AppLifecycleState.resumed:
        if (!widget.enabled) return;
        final player = _player;
        if (player == null) {
          _scheduleStart();
        } else {
          player.play();
          if (mounted) setState(() => _showVideo = true);
        }
        return;
      case AppLifecycleState.hidden:
        _player?.pause();
        return;
    }
  }

  @override
  void didUpdateWidget(covariant _DesktopVideoLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.source != oldWidget.source) {
      _restart();
      return;
    }
    if (widget.speed != oldWidget.speed) {
      _player?.setRate(widget.speed);
    }
    if (widget.enabled != oldWidget.enabled) {
      if (widget.enabled) {
        _scheduleStart();
      } else {
        _startTimer?.cancel();
        _player?.pause();
        if (mounted) setState(() => _showVideo = false);
      }
    }
  }

  void _scheduleStart() {
    _startTimer?.cancel();
    _startTimer = Timer(const Duration(milliseconds: 220), () {
      if (mounted && widget.enabled) _startVideo();
    });
  }

  String _mediaFor(BackdropSource source) =>
      source == BackdropSource.classic ? _desktopFallbackVideo : _bundledVideo;

  void _restart() {
    final player = _player;
    _player = null;
    _controller = null;
    _showVideo = false;
    player?.dispose();
    if (mounted) setState(() {});
    if (widget.enabled) _scheduleStart();
  }

  Future<void> _startVideo() async {
    if (_player != null) {
      await _player!.play();
      if (mounted) setState(() => _showVideo = true);
      return;
    }
    try {
      MediaKit.ensureInitialized();
      final player = Player();
      _player = player;
      await player.setVolume(0);
      await player.setPlaylistMode(PlaylistMode.loop);
      _controller = VideoController(player);
      player.stream.error.listen(
        (event) => debugPrint('Ambient video stream error: $event'),
      );
      await player.open(
        Media(_localVideoPath ?? _mediaFor(widget.source)),
        play: true,
      );
      await player.setRate(widget.speed);
      await Future<void>.delayed(const Duration(milliseconds: 240));
      if (mounted && widget.enabled) {
        setState(() => _showVideo = true);
      }
    } catch (error, stack) {
      debugPrint('Ambient video unavailable: $error');
      debugPrintStack(stackTrace: stack);
      if (_localVideoPath != null) {
        // 桌面素材缺失或损坏时退回内置雨景，避免留下空白背景。
        _localVideoPath = null;
        _player?.dispose();
        _player = null;
        _controller = null;
        if (mounted) await _startVideo();
        return;
      }
      if (mounted) setState(() => _showVideo = false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _startTimer?.cancel();
    _player?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    return Stack(
      fit: StackFit.expand,
      children: [
        // 外部素材没有配套海报，也先显示内置画面，避免首帧只有底色。
        Image.asset(
          widget.source == BackdropSource.classic
              ? _desktopFallbackPoster
              : _bundledPoster,
          fit: BoxFit.cover,
          alignment: Alignment.center,
          filterQuality: FilterQuality.medium,
          excludeFromSemantics: true,
        ),
        if (controller != null)
          AnimatedOpacity(
            opacity: _showVideo ? 1 : 0,
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 700),
            curve: Curves.easeOutCubic,
            child: Video(
              controller: controller,
              fit: BoxFit.cover,
              fill: Colors.transparent,
              controls: NoVideoControls,
              wakelock: false,
              pauseUponEnteringBackgroundMode: true,
              resumeUponEnteringForegroundMode: true,
            ),
          ),
      ],
    );
  }
}

/// Phone playback through the platform video plugin (ExoPlayer / AVPlayer).
/// media_kit's mpv path stalls at 0 s on Android, so phones never use it.
class _PhoneVideoLayer extends StatefulWidget {
  const _PhoneVideoLayer({
    required this.enabled,
    required this.source,
    required this.speed,
  });

  final bool enabled;
  final BackdropSource source;
  final double speed;

  @override
  State<_PhoneVideoLayer> createState() => _PhoneVideoLayerState();
}

class _PhoneVideoLayerState extends State<_PhoneVideoLayer> {
  VideoPlayerController? _controller;
  bool _ready = false;
  int _generation = 0;

  String get _assetPath => widget.source == BackdropSource.classic
      ? 'assets/backgrounds/rain_garden.mp4'
      : 'assets/backgrounds/phone_wallpaper.mp4';

  String get _posterPath => widget.source == BackdropSource.classic
      ? _desktopFallbackPoster
      : _phonePosterAsset;

  @override
  void initState() {
    super.initState();
    if (widget.enabled) _init();
  }

  @override
  void didUpdateWidget(covariant _PhoneVideoLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.source != oldWidget.source) {
      _disposeController();
      if (widget.enabled) _init();
      return;
    }
    if (widget.speed != oldWidget.speed) {
      _controller?.setPlaybackSpeed(widget.speed);
    }
    if (widget.enabled != oldWidget.enabled) {
      if (widget.enabled) {
        final controller = _controller;
        if (controller == null) {
          _init();
        } else {
          controller.play();
        }
      } else {
        _controller?.pause();
      }
    }
  }

  Future<void> _init() async {
    final generation = ++_generation;
    final controller = VideoPlayerController.asset(_assetPath);
    _controller = controller;
    try {
      await controller.initialize();
      if (generation != _generation) {
        await controller.dispose();
        return;
      }
      await controller.setLooping(true);
      await controller.setVolume(0);
      await controller.setPlaybackSpeed(widget.speed);
      if (widget.enabled) await controller.play();
      if (mounted && generation == _generation) {
        setState(() => _ready = true);
      }
      debugPrint(
        'Ambient video (platform) ready: ${controller.value.size} '
        'playing=${controller.value.isPlaying}',
      );
    } catch (error, stack) {
      debugPrint('Ambient video (platform) unavailable: $error');
      debugPrintStack(stackTrace: stack);
      if (mounted && generation == _generation) {
        setState(() => _ready = false);
      }
    }
  }

  void _disposeController() {
    _generation++;
    final controller = _controller;
    _controller = null;
    _ready = false;
    controller?.dispose();
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    final size = controller?.value.size;
    final hasVideo =
        _ready && controller != null && size != null && size.width > 0;
    return Stack(
      fit: StackFit.expand,
      children: [
        Image.asset(
          _posterPath,
          fit: BoxFit.cover,
          alignment: Alignment.center,
          filterQuality: FilterQuality.medium,
          excludeFromSemantics: true,
        ),
        if (hasVideo)
          AnimatedOpacity(
            opacity: 1,
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 600),
            curve: Curves.easeOutCubic,
            child: FittedBox(
              fit: BoxFit.cover,
              clipBehavior: Clip.hardEdge,
              child: SizedBox(
                width: size.width,
                height: size.height,
                child: VideoPlayer(controller),
              ),
            ),
          ),
      ],
    );
  }
}

/// 用户从相册选择的视频背景，走平台播放器，循环静音播放。
class _CustomVideoLayer extends StatefulWidget {
  const _CustomVideoLayer({
    required this.path,
    required this.speed,
    required this.enabled,
  });

  final String path;
  final double speed;
  final bool enabled;

  @override
  State<_CustomVideoLayer> createState() => _CustomVideoLayerState();
}

class _CustomVideoLayerState extends State<_CustomVideoLayer>
    with WidgetsBindingObserver {
  VideoPlayerController? _controller;
  bool _ready = false;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.enabled) _init();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.paused:
      case AppLifecycleState.inactive:
      case AppLifecycleState.detached:
      case AppLifecycleState.hidden:
        _controller?.pause();
        return;
      case AppLifecycleState.resumed:
        if (widget.enabled) _controller?.play();
        return;
    }
  }

  @override
  void didUpdateWidget(covariant _CustomVideoLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.path != oldWidget.path) {
      _disposeController();
      if (widget.enabled) _init();
      return;
    }
    if (widget.speed != oldWidget.speed) {
      _controller?.setPlaybackSpeed(widget.speed);
    }
    if (widget.enabled != oldWidget.enabled) {
      if (widget.enabled) {
        final controller = _controller;
        if (controller == null) {
          _init();
        } else {
          controller.play();
        }
      } else {
        _controller?.pause();
      }
    }
  }

  Future<void> _init() async {
    final generation = ++_generation;
    final controller = VideoPlayerController.file(File(widget.path));
    _controller = controller;
    try {
      await controller.initialize();
      if (generation != _generation) {
        await controller.dispose();
        return;
      }
      await controller.setLooping(true);
      await controller.setVolume(0);
      await controller.setPlaybackSpeed(widget.speed);
      if (widget.enabled) await controller.play();
      if (mounted && generation == _generation) {
        setState(() => _ready = true);
      }
    } catch (error) {
      debugPrint('Custom backdrop video unavailable: $error');
      if (mounted && generation == _generation) {
        setState(() => _ready = false);
      }
    }
  }

  void _disposeController() {
    _generation++;
    final controller = _controller;
    _controller = null;
    _ready = false;
    controller?.dispose();
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    final size = controller?.value.size;
    final hasVideo =
        _ready && controller != null && size != null && size.width > 0;
    if (!hasVideo) return const SizedBox.expand();
    return FittedBox(
      fit: BoxFit.cover,
      clipBehavior: Clip.hardEdge,
      child: SizedBox(
        width: size.width,
        height: size.height,
        child: VideoPlayer(controller),
      ),
    );
  }
}

class _AmbientFieldPainter extends CustomPainter {
  const _AmbientFieldPainter({required this.light, required this.highContrast});

  final bool light;
  final bool highContrast;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final vignette = Paint()
      ..shader = RadialGradient(
        center: const Alignment(-0.15, -0.3),
        radius: 1.08,
        colors: [
          Colors.transparent,
          if (light) const Color(0x18D4E7EE) else const Color(0x10000000),
          light ? const Color(0x2E9FBBCB) : const Color(0x5C000000),
        ],
        stops: const [0.46, 0.76, 1],
      ).createShader(rect);
    canvas.drawRect(rect, vignette);

    final beam = Paint()
      ..shader = LinearGradient(
        begin: const Alignment(-1, -1),
        end: const Alignment(0.42, 0.78),
        colors: [
          if (light) const Color(0x16FFFFFF) else const Color(0x0A9ED8FF),
          Colors.transparent,
        ],
      ).createShader(rect);
    canvas.drawRect(rect, beam);

    if (!highContrast) {
      final grain = Paint();
      final count = math.min(1100, (size.width * size.height / 2100).round());
      for (var i = 0; i < count; i++) {
        final x = (math.sin(i * 12.9898) * 43758.5453).abs() % 1;
        final y = (math.sin((i + 17) * 78.233) * 24634.6345).abs() % 1;
        grain.color = (light ? Colors.white : Colors.white).withValues(
          alpha: 0.012 + (i % 5) * 0.0025,
        );
        canvas.drawCircle(Offset(x * size.width, y * size.height), 0.42, grain);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _AmbientFieldPainter oldDelegate) {
    return oldDelegate.light != light ||
        oldDelegate.highContrast != highContrast;
  }
}

bool get _isWidgetTest {
  if (kIsWeb) return false;
  return Platform.environment['FLUTTER_TEST'] == 'true';
}

const _lightGrade = <double>[
  0.84,
  0.08,
  0.05,
  0,
  6,
  0.04,
  0.91,
  0.05,
  0,
  10,
  0.03,
  0.06,
  0.88,
  0,
  16,
  0,
  0,
  0,
  1,
  0,
];

const _darkGrade = <double>[
  1.04,
  0,
  0,
  0,
  -13,
  0,
  1.03,
  0,
  0,
  -9,
  0,
  0,
  1.06,
  0,
  -2,
  0,
  0,
  0,
  1,
  0,
];
