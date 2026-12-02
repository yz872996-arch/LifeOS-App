import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

enum WindowsGpuPreference {
  auto('auto', '自动'),
  powerSaving('power', '节能'),
  highPerformance('high', '高性能');

  const WindowsGpuPreference(this.storageValue, this.label);

  final String storageValue;
  final String label;

  static WindowsGpuPreference fromStorage(String? value) {
    return switch (value?.trim()) {
      'power' => WindowsGpuPreference.powerSaving,
      'high' => WindowsGpuPreference.highPerformance,
      _ => WindowsGpuPreference.auto,
    };
  }
}

@immutable
class WindowsRendererSettings {
  const WindowsRendererSettings({
    this.gpuAcceleration = true,
    this.gpuPreference = WindowsGpuPreference.auto,
  });

  static const defaults = WindowsRendererSettings();

  final bool gpuAcceleration;
  final WindowsGpuPreference gpuPreference;

  WindowsRendererSettings copyWith({
    bool? gpuAcceleration,
    WindowsGpuPreference? gpuPreference,
  }) {
    return WindowsRendererSettings(
      gpuAcceleration: gpuAcceleration ?? this.gpuAcceleration,
      gpuPreference: gpuPreference ?? this.gpuPreference,
    );
  }
}

/// Windows runner 在引擎启动前读取同一个 ini，决定使用 Impeller 还是 Skia。
class WindowsRendererStore {
  WindowsRendererStore({String? filePath})
    : filePath = filePath ?? defaultFilePath();

  final String? filePath;

  static String? defaultFilePath() {
    if (!Platform.isWindows) return null;
    final base = Platform.environment['LOCALAPPDATA'];
    if (base == null || base.isEmpty) return null;
    return p.join(base, 'LifeOS', 'renderer.ini');
  }

  WindowsRendererSettings read() {
    final path = filePath;
    if (path == null) return WindowsRendererSettings.defaults;
    final file = File(path);
    if (!file.existsSync()) return WindowsRendererSettings.defaults;
    try {
      final values = <String, String>{};
      for (final raw in file.readAsLinesSync()) {
        final separator = raw.indexOf('=');
        if (separator <= 0) continue;
        values[raw.substring(0, separator).trim()] = raw
            .substring(separator + 1)
            .trim();
      }
      return WindowsRendererSettings(
        gpuAcceleration: values['gpu_acceleration'] != '0',
        gpuPreference: WindowsGpuPreference.fromStorage(
          values['gpu_preference'],
        ),
      );
    } catch (_) {
      return WindowsRendererSettings.defaults;
    }
  }

  void write(WindowsRendererSettings settings) {
    final path = filePath;
    if (path == null) return;
    try {
      final file = File(path);
      file.parent.createSync(recursive: true);
      file.writeAsStringSync(
        'gpu_acceleration=${settings.gpuAcceleration ? 1 : 0}\n'
        'gpu_preference=${settings.gpuPreference.storageValue}\n',
        flush: true,
      );
    } catch (error) {
      debugPrint('[renderer] 保存渲染设置失败: $error');
    }
  }
}

final windowsRendererStoreProvider = Provider<WindowsRendererStore>(
  (ref) => WindowsRendererStore(),
);

final windowsRendererSettingsProvider =
    NotifierProvider<
      WindowsRendererSettingsController,
      WindowsRendererSettings
    >(WindowsRendererSettingsController.new);

class WindowsRendererSettingsController
    extends Notifier<WindowsRendererSettings> {
  @override
  WindowsRendererSettings build() {
    return ref.watch(windowsRendererStoreProvider).read();
  }

  void setGpuAcceleration(bool value) {
    _update(state.copyWith(gpuAcceleration: value));
  }

  void setGpuPreference(WindowsGpuPreference value) {
    _update(state.copyWith(gpuPreference: value));
  }

  void _update(WindowsRendererSettings next) {
    state = next;
    ref.read(windowsRendererStoreProvider).write(next);
  }
}
