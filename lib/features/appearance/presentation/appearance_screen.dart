import 'dart:io';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/platform/app_startup_diagnostics.dart';
import '../../../core/platform/windows_renderer_settings.dart';
import '../../../core/ui/detail_scaffold.dart';
import '../../../core/ui/liquid_glass.dart';
import '../../../core/ui/motion.dart';
import '../application/backdrop_settings.dart';

class PerformanceSettings extends ConsumerWidget {
  const PerformanceSettings({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(backdropSettingsProvider);
    final controller = ref.read(backdropSettingsProvider.notifier);
    final renderer = Platform.isWindows
        ? ref.watch(windowsRendererSettingsProvider)
        : null;
    final rendererController = Platform.isWindows
        ? ref.read(windowsRendererSettingsProvider.notifier)
        : null;
    final t = context.tokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            SurfaceIcon(
              icon: settings.enabled
                  ? Icons.movie_filter_rounded
                  : Icons.image_rounded,
              size: 38,
              iconSize: 19,
              color: settings.enabled ? t.accent : t.textMuted,
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '动态背景',
                    style: Theme.of(context).textTheme.bodyMedium
                        ?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  Text(
                    settings.enabled ? '循环播放，保留液态玻璃层次' : '使用静态画面',
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: t.textMuted),
                  ),
                ],
              ),
            ),
            Switch.adaptive(
              value: settings.enabled,
              onChanged: controller.setEnabled,
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        _ParamSlider(
          label: '透明度',
          icon: Icons.opacity_rounded,
          value: settings.transparency,
          min: 0,
          max: 0.9,
          divisions: 18,
          display: '${(settings.transparency * 100).round()}%',
          onChanged: controller.setTransparency,
        ),
        _ParamSlider(
          label: '压暗',
          icon: Icons.brightness_4_rounded,
          value: settings.dim,
          min: 0,
          max: 0.7,
          divisions: 14,
          display: '${(settings.dim * 100).round()}%',
          onChanged: controller.setDim,
        ),
        _ParamSlider(
          label: '模糊',
          icon: Icons.blur_on_rounded,
          value: settings.blur,
          min: 0,
          max: 10,
          divisions: 10,
          display: settings.blur <= 0.05
              ? '关'
              : settings.blur.toStringAsFixed(0),
          onChanged: controller.setBlur,
        ),
        _ParamSlider(
          label: '速度',
          icon: Icons.speed_rounded,
          value: settings.speed,
          min: 0.5,
          max: 1.5,
          divisions: 10,
          display: '${settings.speed.toStringAsFixed(1)}×',
          enabled: settings.enabled,
          onChanged: controller.setSpeed,
        ),
        const Divider(height: AppSpacing.lg),
        Row(
          children: [
            Icon(Icons.wallpaper_rounded, size: 17, color: t.textMuted),
            const SizedBox(width: AppSpacing.xs),
            Text(
              '素材',
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(fontWeight: FontWeight.w600),
            ),
            const Spacer(),
            TextButton(onPressed: controller.reset, child: const Text('恢复默认')),
          ],
        ),
        SegmentedButton<BackdropSource>(
          segments: [
            const ButtonSegment(
              value: BackdropSource.primary,
              label: Text('默认'),
              icon: Icon(Icons.auto_awesome_rounded, size: 16),
            ),
            const ButtonSegment(
              value: BackdropSource.classic,
              label: Text('雨景'),
              icon: Icon(Icons.water_drop_rounded, size: 16),
            ),
            if (settings.hasCustomImage || settings.hasCustomVideo)
              ButtonSegment(
                value: BackdropSource.custom,
                label: const Text('我的'),
                icon: const Icon(Icons.photo_library_rounded, size: 16),
              ),
          ],
          selected: {
            settings.source == BackdropSource.custom &&
                    !settings.hasCustomImage &&
                    !settings.hasCustomVideo
                ? BackdropSource.primary
                : settings.source,
          },
          showSelectedIcon: false,
          onSelectionChanged: (value) => controller.setSource(value.first),
        ),
        const SizedBox(height: AppSpacing.sm),
        _CustomBackdropTile(
          settings: settings,
          onPick: () =>
              _pickBackdrop(context, controller, settings.customImagePath),
          onClear: () => _clearBackdrop(controller, settings.customImagePath),
        ),
        const SizedBox(height: AppSpacing.xs),
        _CustomVideoTile(
          settings: settings,
          onPick: () =>
              _pickBackdropVideo(context, controller, settings.customVideoPath),
          onClear: () =>
              _clearBackdropVideo(controller, settings.customVideoPath),
        ),
        const Divider(height: AppSpacing.lg),
        Row(
          children: [
            Icon(Icons.blur_circular_rounded, size: 17, color: t.textMuted),
            const SizedBox(width: AppSpacing.xs),
            Text(
              '玻璃颜色',
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(fontWeight: FontWeight.w600),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          spacing: 10,
          runSpacing: 8,
          children: [
            for (final tint in GlassTint.values)
              _TintSwatch(
                tint: tint,
                selected: settings.glassTint == tint,
                onTap: () => controller.setGlassTint(tint),
              ),
          ],
        ),
        if (renderer != null) ...[
          const Divider(height: AppSpacing.lg),
          _GpuAccelerationPanel(
            settings: renderer,
            controller: rendererController!,
          ),
        ],
      ],
    );
  }

  Future<void> _pickBackdrop(
    BuildContext context,
    BackdropSettingsController controller,
    String? previous,
  ) async {
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 2400,
        maxHeight: 2400,
        imageQuality: 90,
      );
      if (picked == null) return;
      final dir = await getApplicationSupportDirectory();
      final target = File(
        p.join(
          dir.path,
          'backdrop_${DateTime.now().millisecondsSinceEpoch}'
          '${p.extension(picked.path).toLowerCase()}',
        ),
      );
      await target.parent.create(recursive: true);
      await File(picked.path).copy(target.path);
      controller.setCustomImage(target.path);
      if (previous != null && previous != target.path) {
        final old = File(previous);
        if (old.existsSync()) {
          try {
            await old.delete();
          } catch (_) {
            // 旧文件被占用时留给系统清理。
          }
        }
      }
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('选择背景失败：$error')));
    }
  }

  Future<void> _clearBackdrop(
    BackdropSettingsController controller,
    String? previous,
  ) async {
    controller.clearCustomImage();
    if (previous == null) return;
    final old = File(previous);
    if (old.existsSync()) {
      try {
        await old.delete();
      } catch (_) {
        // 忽略清理失败。
      }
    }
  }

  Future<void> _pickBackdropVideo(
    BuildContext context,
    BackdropSettingsController controller,
    String? previous,
  ) async {
    try {
      final picked = await ImagePicker().pickVideo(source: ImageSource.gallery);
      if (picked == null) return;
      if (!isSupportedBackdropVideo(picked.path)) {
        if (!context.mounted) return;
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('请选择 MP4 视频（也支持 MOV）')));
        return;
      }
      final source = File(picked.path);
      final size = await source.length();
      if (size > 200 * 1024 * 1024) {
        if (!context.mounted) return;
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('视频超过 200MB，请换一个更短的片段')));
        return;
      }
      final dir = await getApplicationSupportDirectory();
      final target = File(
        p.join(
          dir.path,
          'backdrop_video_${DateTime.now().millisecondsSinceEpoch}'
          '${p.extension(picked.path).toLowerCase()}',
        ),
      );
      await target.parent.create(recursive: true);
      await source.copy(target.path);
      controller.setCustomVideo(target.path);
      if (previous != null && previous != target.path) {
        final old = File(previous);
        if (old.existsSync()) {
          try {
            await old.delete();
          } catch (_) {
            // 旧文件被占用时留给系统清理。
          }
        }
      }
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('选择视频失败：$error')));
    }
  }

  Future<void> _clearBackdropVideo(
    BackdropSettingsController controller,
    String? previous,
  ) async {
    controller.clearCustomVideo();
    if (previous == null) return;
    final old = File(previous);
    if (old.existsSync()) {
      try {
        await old.delete();
      } catch (_) {
        // 忽略清理失败。
      }
    }
  }
}

class _CustomBackdropTile extends StatelessWidget {
  const _CustomBackdropTile({
    required this.settings,
    required this.onPick,
    required this.onClear,
  });

  final BackdropSettings settings;
  final VoidCallback onPick;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final path = settings.customImagePath;
    final file = path == null ? null : File(path);
    final exists = file != null && file.existsSync();
    return Row(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.sm),
          child: SizedBox.square(
            dimension: 46,
            child: exists
                ? Image.file(
                    file,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => _placeholder(t),
                  )
                : _placeholder(t),
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '自定义背景',
                style: Theme.of(context).textTheme.bodyMedium
                    ?.copyWith(fontWeight: FontWeight.w600),
              ),
              Text(
                exists ? '使用相册中的图片' : '从相册选择一张图片',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: t.textMuted),
              ),
            ],
          ),
        ),
        if (exists)
          IconButton(
            tooltip: '清除自定义背景',
            onPressed: onClear,
            icon: const Icon(Icons.close_rounded, size: 18),
          ),
        TextButton(onPressed: onPick, child: Text(exists ? '更换' : '选择')),
      ],
    );
  }

  Widget _placeholder(AppTokens t) {
    return ColoredBox(
      color: t.surfaceAlt,
      child: Icon(Icons.image_outlined, size: 20, color: t.textMuted),
    );
  }
}

class _CustomVideoTile extends StatelessWidget {
  const _CustomVideoTile({
    required this.settings,
    required this.onPick,
    required this.onClear,
  });

  final BackdropSettings settings;
  final VoidCallback onPick;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final path = settings.customVideoPath;
    final file = path == null ? null : File(path);
    final exists = file != null && file.existsSync();
    return Row(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.sm),
          child: SizedBox.square(
            dimension: 46,
            child: ColoredBox(
              color: t.surfaceAlt,
              child: Icon(
                Icons.movie_creation_outlined,
                size: 20,
                color: exists ? t.accent : t.textMuted,
              ),
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'MP4 背景',
                style: Theme.of(context).textTheme.bodyMedium
                    ?.copyWith(fontWeight: FontWeight.w600),
              ),
              Text(
                exists ? '已选择 MP4 背景' : '选择 MP4 作为背景',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: t.textMuted),
              ),
            ],
          ),
        ),
        if (exists)
          IconButton(
            tooltip: '清除 MP4 背景',
            onPressed: onClear,
            icon: const Icon(Icons.close_rounded, size: 18),
          ),
        TextButton(onPressed: onPick, child: Text(exists ? '更换' : '选择')),
      ],
    );
  }
}

class _TintSwatch extends StatelessWidget {
  const _TintSwatch({
    required this.tint,
    required this.selected,
    required this.onTap,
  });

  final GlassTint tint;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final color = tint.color;
    return Tooltip(
      message: tint.label,
      child: SpringPressable(
        onTap: onTap,
        semanticLabel: '玻璃颜色 ${tint.label}',
        borderRadius: BorderRadius.circular(AppRadius.pill),
        pressedScale: 0.92,
        child: Container(
          width: 38,
          height: 38,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: color == null
                ? null
                : LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      color.withValues(alpha: 0.92),
                      Color.lerp(color, Colors.white, 0.36)!,
                    ],
                  ),
            color: color == null ? t.surfaceAlt : null,
            border: Border.all(
              color: selected ? t.text : t.border,
              width: selected ? 2 : 1,
            ),
          ),
          child: selected
              ? Icon(
                  Icons.check_rounded,
                  size: 17,
                  color: color == null ? t.text : Colors.white,
                )
              : null,
        ),
      ),
    );
  }
}

class _GpuAccelerationPanel extends StatelessWidget {
  const _GpuAccelerationPanel({
    required this.settings,
    required this.controller,
  });

  final WindowsRendererSettings settings;
  final WindowsRendererSettingsController controller;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            SurfaceIcon(
              icon: Icons.memory_rounded,
              size: 38,
              iconSize: 19,
              color: settings.gpuAcceleration ? t.accent : t.textMuted,
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'GPU 加速渲染',
                    style: Theme.of(context).textTheme.bodyMedium
                        ?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  Text(
                    settings.gpuAcceleration
                        ? 'Impeller · ${settings.gpuPreference.label} · 重启后生效'
                        : 'Skia 兼容渲染',
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: t.textMuted),
                  ),
                ],
              ),
            ),
            Switch.adaptive(
              value: settings.gpuAcceleration,
              onChanged: controller.setGpuAcceleration,
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          settings.gpuAcceleration
              ? '原生 runner 会在 Flutter 引擎启动前读取这项配置，并设置渲染器与显卡偏好。'
              : '已切换为兼容渲染。适合显卡驱动异常、花屏或启动失败时排查。',
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: t.textMuted, height: 1.5),
        ),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            _RuntimeTag(
              icon: settings.gpuAcceleration
                  ? Icons.bolt_rounded
                  : Icons.layers_clear_rounded,
              label: settings.gpuAcceleration ? 'Impeller 配置' : 'Skia 配置',
              color: settings.gpuAcceleration ? t.accent : t.textMuted,
            ),
            _RuntimeTag(
              icon: ui.ImageFilter.isShaderFilterSupported
                  ? Icons.check_circle_rounded
                  : Icons.shield_rounded,
              label: ui.ImageFilter.isShaderFilterSupported
                  ? 'GPU 着色器可用'
                  : '兼容着色器路径',
              color: ui.ImageFilter.isShaderFilterSupported ? t.info : t.amber,
            ),
            if (AppStartupDiagnostics.adapter.isNotEmpty)
              _RuntimeTag(
                icon: Icons.memory_rounded,
                label: AppStartupDiagnostics.adapter,
                color: t.textMuted,
              ),
            if (AppStartupDiagnostics.firstFrameMs case final value?)
              _RuntimeTag(
                icon: Icons.timer_outlined,
                label:
                    '首帧 ${_formatStartup(value)}'
                    '${AppStartupDiagnostics.measuresProcessStart ? '（含引擎启动）' : ''}',
                color: value <= 3000 ? t.accent : t.amber,
              ),
            if (AppStartupDiagnostics.dataReadyMs case final value?)
              _RuntimeTag(
                icon: Icons.bolt_rounded,
                label: '数据就绪 ${_formatStartup(value)}',
                color: value <= 3000 ? t.accent : t.amber,
              ),
          ],
        ),
        if (settings.gpuAcceleration) ...[
          const SizedBox(height: AppSpacing.sm),
          SegmentedButton<WindowsGpuPreference>(
            segments: const [
              ButtonSegment(
                value: WindowsGpuPreference.auto,
                label: Text('自动'),
                icon: Icon(Icons.auto_mode_rounded, size: 16),
              ),
              ButtonSegment(
                value: WindowsGpuPreference.powerSaving,
                label: Text('节能'),
                icon: Icon(Icons.battery_saver_rounded, size: 16),
              ),
              ButtonSegment(
                value: WindowsGpuPreference.highPerformance,
                label: Text('高性能'),
                icon: Icon(Icons.bolt_rounded, size: 16),
              ),
            ],
            selected: {settings.gpuPreference},
            showSelectedIcon: false,
            onSelectionChanged: (value) =>
                controller.setGpuPreference(value.first),
          ),
        ],
        const SizedBox(height: AppSpacing.sm),
        Row(
          children: [
            Icon(Icons.restart_alt_rounded, size: 16, color: t.textMuted),
            const SizedBox(width: AppSpacing.xxs),
            Expanded(
              child: Text(
                '更改后重启客户端生效。',
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: t.textMuted),
              ),
            ),
            if (kReleaseMode)
              TextButton(
                onPressed: () => _confirmRestart(context),
                child: const Text('重启'),
              ),
          ],
        ),
      ],
    );
  }

  Future<void> _confirmRestart(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('重启客户端'),
        content: const Text('保存当前设置并重新启动 LifeOS？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('重启'),
          ),
        ],
      ),
    );
    if (confirmed != true || !Platform.isWindows) return;
    final executable = Platform.resolvedExecutable;
    await Process.start(
      executable,
      const <String>[],
      workingDirectory: File(executable).parent.path,
      mode: ProcessStartMode.detached,
    );
    exit(0);
  }
}

class _RuntimeTag extends StatelessWidget {
  const _RuntimeTag({
    required this.icon,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.11),
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: color,
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class AppearanceScreen extends ConsumerWidget {
  const AppearanceScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return DetailScaffold(
      title: '外观与动态背景',
      subtitle: '背景、透明度与动态参数',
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
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: PerformanceSettings(),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ParamSlider extends StatelessWidget {
  const _ParamSlider({
    required this.label,
    required this.icon,
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.display,
    required this.onChanged,
    this.enabled = true,
  });

  final String label;
  final IconData icon;
  final double value;
  final double min;
  final double max;
  final int divisions;
  final String display;
  final ValueChanged<double> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.xs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 15, color: enabled ? t.accent : t.textMuted),
              const SizedBox(width: AppSpacing.xxs),
              Text(
                label,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: enabled ? t.text : t.textMuted,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
                decoration: BoxDecoration(
                  color: t.surfaceAlt,
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
                child: Text(
                  display,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: enabled ? t.accent : t.textMuted,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          Slider(
            value: value.clamp(min, max),
            min: min,
            max: max,
            divisions: divisions,
            onChanged: enabled ? onChanged : null,
          ),
        ],
      ),
    );
  }
}

String _formatStartup(int milliseconds) {
  if (milliseconds < 1000) return '$milliseconds ms';
  return '${(milliseconds / 1000).toStringAsFixed(1)} s';
}
