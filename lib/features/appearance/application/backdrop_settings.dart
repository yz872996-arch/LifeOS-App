import 'dart:async';
import 'dart:ui' show Color;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/auth/session_lease.dart';
import '../../../core/auth/token_store.dart';

enum BackdropSource { primary, classic, custom }

const Set<String> _backdropVideoExtensions = {'.mp4', '.m4v', '.mov'};

/// 只接受常见视频容器；iOS 相册导出的 MOV 也视为合法 MP4 背景素材。
bool isSupportedBackdropVideo(String path) {
  final lower = path.toLowerCase().trim();
  final dot = lower.lastIndexOf('.');
  if (dot < 0 || dot == lower.length - 1) return false;
  return _backdropVideoExtensions.contains(lower.substring(dot));
}

/// 液态玻璃的着色。null 表示保持主题默认。
enum GlassTint { none, ice, mint, dusk, blush, graphite }

extension GlassTintX on GlassTint {
  String get label => switch (this) {
    GlassTint.none => '默认',
    GlassTint.ice => '冰蓝',
    GlassTint.mint => '薄荷',
    GlassTint.dusk => '暮光',
    GlassTint.blush => '蜜桃',
    GlassTint.graphite => '石墨',
  };

  /// 玻璃染色用的基色；[none] 交给主题决定。
  Color? get color => switch (this) {
    GlassTint.none => null,
    GlassTint.ice => const Color(0xFF7FD3FF),
    GlassTint.mint => const Color(0xFF89E7C6),
    GlassTint.dusk => const Color(0xFFB4A4FF),
    GlassTint.blush => const Color(0xFFFFAFC2),
    GlassTint.graphite => const Color(0xFF8FA6B8),
  };
}

/// Background playback parameters. Persisted locally so each device keeps its
/// own look without touching the family server.
@immutable
class BackdropSettings {
  const BackdropSettings({
    this.enabled = true,
    this.opacity = 0.75,
    this.dim = 0,
    this.blur = 0,
    this.speed = 1,
    this.source = BackdropSource.primary,
    this.customImagePath,
    this.customVideoPath,
    this.glassTint = GlassTint.none,
  });

  static const defaults = BackdropSettings();

  final bool enabled;

  /// 背景画面本身的不透明度；越低越透出底色。
  final double opacity;
  final double dim;
  final double blur;
  final double speed;
  final BackdropSource source;

  /// 用户从相册挑的自定义背景，拷贝到应用目录后的绝对路径。
  final String? customImagePath;
  final String? customVideoPath;
  final GlassTint glassTint;

  bool get hasCustomImage =>
      customImagePath != null && customImagePath!.trim().isNotEmpty;

  bool get hasCustomVideo =>
      customVideoPath != null && customVideoPath!.trim().isNotEmpty;

  /// 界面上的「透明度」：越高越透。
  double get transparency => 1 - opacity;

  BackdropSettings copyWith({
    bool? enabled,
    double? opacity,
    double? dim,
    double? blur,
    double? speed,
    BackdropSource? source,
    String? customImagePath,
    bool clearCustomImage = false,
    String? customVideoPath,
    bool clearCustomVideo = false,
    GlassTint? glassTint,
  }) {
    return BackdropSettings(
      enabled: enabled ?? this.enabled,
      opacity: opacity ?? this.opacity,
      dim: dim ?? this.dim,
      blur: blur ?? this.blur,
      speed: speed ?? this.speed,
      source: source ?? this.source,
      customImagePath: clearCustomImage
          ? null
          : (customImagePath ?? this.customImagePath),
      customVideoPath: clearCustomVideo
          ? null
          : (customVideoPath ?? this.customVideoPath),
      glassTint: glassTint ?? this.glassTint,
    );
  }
}

class BackdropSettingsController extends Notifier<BackdropSettings> {
  BackdropSettingsController({this.initial, this.initialScope});

  final BackdropSettings? initial;
  final String? initialScope;
  bool _dirty = false;
  SessionLease _lease = const SessionLease.anonymous();

  @override
  BackdropSettings build() {
    final lease = ref.watch(sessionLeaseProvider);
    _dirty = false;
    _lease = lease;
    if (initial != null && initialScope == lease.scope) {
      unawaited(_migrateLegacy(lease));
      return initial!;
    }
    _load(lease);
    return BackdropSettings.defaults;
  }

  static const _kEnabled = 'backdrop.enabled';
  static const _kOpacity = 'backdrop.opacity';
  static const _kDim = 'backdrop.dim';
  static const _kBlur = 'backdrop.blur';
  static const _kSpeed = 'backdrop.speed';
  static const _kSource = 'backdrop.source';
  static const _kCustomImage = 'backdrop.custom_image';
  static const _kCustomVideo = 'backdrop.custom_video';
  static const _kTint = 'backdrop.glass_tint';

  String _keyFor(String key, String scope) =>
      '$key.${Uri.encodeComponent(scope)}';

  bool _isLeaseCurrent(SessionLease lease) {
    return ref.mounted && lease.sameSession(ref.read(sessionLeaseProvider));
  }

  Future<void> _load(SessionLease lease) async {
    final prefs = await SharedPreferences.getInstance();
    final loaded = read(prefs, scope: lease.scope);
    await _migrateLegacy(lease);
    if (!_dirty && _isLeaseCurrent(lease)) state = loaded;
  }

  static BackdropSettings read(
    SharedPreferences prefs, {
    String scope = 'local|anonymous',
  }) {
    T? scoped<T>(String key) =>
        prefs.get('$key.${Uri.encodeComponent(scope)}') as T? ??
        prefs.get(key) as T?;
    return BackdropSettings(
      enabled: scoped<bool>(_kEnabled) ?? BackdropSettings.defaults.enabled,
      opacity: (scoped<double>(_kOpacity) ?? BackdropSettings.defaults.opacity)
          .clamp(0.1, 1.0),
      dim: (scoped<double>(_kDim) ?? 0).clamp(0.0, 0.7),
      blur: (scoped<double>(_kBlur) ?? 0).clamp(0.0, 10.0),
      speed: (scoped<double>(_kSpeed) ?? 1).clamp(0.5, 1.5),
      source: _parseSource(scoped<String>(_kSource)),
      customImagePath: scoped<String>(_kCustomImage),
      customVideoPath: scoped<String>(_kCustomVideo),
      glassTint: _parseTint(scoped<String>(_kTint)),
    );
  }

  static BackdropSource _parseSource(String? value) => switch (value) {
    'classic' => BackdropSource.classic,
    'custom' => BackdropSource.custom,
    _ => BackdropSource.primary,
  };

  static GlassTint _parseTint(String? value) => GlassTint.values.firstWhere(
    (item) => item.name == value,
    orElse: () => GlassTint.none,
  );

  void setEnabled(bool value) =>
      _save(state.copyWith(enabled: value), _kEnabled, value);

  void setOpacity(double value) =>
      _save(state.copyWith(opacity: value.clamp(0.1, 1.0)), _kOpacity, value);

  void setTransparency(double value) => setOpacity(1 - value.clamp(0.0, 0.9));

  void setDim(double value) =>
      _save(state.copyWith(dim: value.clamp(0.0, 0.7)), _kDim, value);

  void setBlur(double value) =>
      _save(state.copyWith(blur: value.clamp(0.0, 10.0)), _kBlur, value);

  void setSpeed(double value) =>
      _save(state.copyWith(speed: value.clamp(0.5, 1.5)), _kSpeed, value);

  void setSource(BackdropSource value) =>
      _save(state.copyWith(source: value), _kSource, value.name);

  void setCustomImage(String path) {
    _dirty = true;
    state = state.copyWith(
      customImagePath: path,
      clearCustomVideo: true,
      source: BackdropSource.custom,
    );
    _write(_kCustomImage, path);
    _remove(_kCustomVideo);
    _write(_kSource, BackdropSource.custom.name);
  }

  void setCustomVideo(String path) {
    _dirty = true;
    state = state.copyWith(
      customVideoPath: path,
      clearCustomImage: true,
      source: BackdropSource.custom,
    );
    _write(_kCustomVideo, path);
    _remove(_kCustomImage);
    _write(_kSource, BackdropSource.custom.name);
  }

  void clearCustomImage() {
    _dirty = true;
    state = state.copyWith(
      clearCustomImage: true,
      clearCustomVideo: true,
      source: BackdropSource.primary,
    );
    _remove(_kCustomImage);
    _remove(_kCustomVideo);
    _write(_kSource, BackdropSource.primary.name);
  }

  void clearCustomVideo() {
    _dirty = true;
    final fallback = state.hasCustomImage
        ? BackdropSource.custom
        : BackdropSource.primary;
    state = state.copyWith(clearCustomVideo: true, source: fallback);
    _remove(_kCustomVideo);
    _write(_kSource, fallback.name);
  }

  void setGlassTint(GlassTint value) =>
      _save(state.copyWith(glassTint: value), _kTint, value.name);

  void reset() {
    _dirty = true;
    state = BackdropSettings.defaults;
    _persistDefaults();
  }

  void _save(BackdropSettings next, String key, Object value) {
    _dirty = true;
    state = next;
    _write(key, value);
  }

  Future<void> _write(String key, Object value) async {
    final lease = _lease;
    final prefs = await SharedPreferences.getInstance();
    if (!_isLeaseCurrent(lease)) return;
    final scopedKey = _keyFor(key, lease.scope);
    if (value is bool) {
      await prefs.setBool(scopedKey, value);
    } else if (value is double) {
      await prefs.setDouble(scopedKey, value);
    } else {
      await prefs.setString(scopedKey, value.toString());
    }
  }

  Future<void> _remove(String key) async {
    final lease = _lease;
    final prefs = await SharedPreferences.getInstance();
    if (!_isLeaseCurrent(lease)) return;
    await prefs.remove(_keyFor(key, lease.scope));
  }

  Future<void> _persistDefaults() async {
    final lease = _lease;
    final prefs = await SharedPreferences.getInstance();
    if (!_isLeaseCurrent(lease)) return;
    final keys = [
      _kEnabled,
      _kOpacity,
      _kDim,
      _kBlur,
      _kSpeed,
      _kSource,
      _kCustomImage,
      _kCustomVideo,
      _kTint,
    ];
    for (final key in keys) {
      await prefs.remove(_keyFor(key, lease.scope));
    }
  }

  Future<void> _migrateLegacy(SessionLease lease) async {
    final prefs = await SharedPreferences.getInstance();
    if (!_isLeaseCurrent(lease)) return;
    final keys = [
      _kEnabled,
      _kOpacity,
      _kDim,
      _kBlur,
      _kSpeed,
      _kSource,
      _kCustomImage,
      _kCustomVideo,
      _kTint,
    ];
    for (final key in keys) {
      final scopedKey = _keyFor(key, lease.scope);
      if (prefs.get(scopedKey) != null) continue;
      final legacy = prefs.get(key);
      if (legacy == null) continue;
      if (legacy is bool) {
        await prefs.setBool(scopedKey, legacy);
      } else if (legacy is double) {
        await prefs.setDouble(scopedKey, legacy);
      } else {
        await prefs.setString(scopedKey, legacy.toString());
      }
      await prefs.remove(key);
    }
  }
}

final backdropSettingsProvider =
    NotifierProvider<BackdropSettingsController, BackdropSettings>(
      BackdropSettingsController.new,
    );
