import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../../core/api/api_failure.dart';
import '../data/update_repository.dart';
import '../domain/client_release.dart';

final updateProvider = AsyncNotifierProvider<UpdateController, UpdateState>(
  UpdateController.new,
);

class UpdateState {
  const UpdateState({
    required this.currentVersion,
    required this.currentBuild,
    required this.platform,
    this.release,
    this.checking = false,
    this.downloading = false,
    this.checked = false,
    this.progress,
    this.notice,
  });

  final String currentVersion;
  final int currentBuild;
  final String platform;
  final ClientRelease? release;
  final bool checking;
  final bool downloading;
  final bool checked;
  final double? progress;
  final String? notice;

  bool get hasUpdate =>
      release != null &&
      compareClientVersions(currentVersion, currentBuild, release!) > 0;

  bool get supported => platform == 'windows' || platform == 'android';

  UpdateState copyWith({
    ClientRelease? release,
    bool? checking,
    bool? downloading,
    bool? checked,
    double? progress,
    String? notice,
    bool clearRelease = false,
    bool clearProgress = false,
    bool clearNotice = false,
  }) {
    return UpdateState(
      currentVersion: currentVersion,
      currentBuild: currentBuild,
      platform: platform,
      release: clearRelease ? null : (release ?? this.release),
      checking: checking ?? this.checking,
      downloading: downloading ?? this.downloading,
      checked: checked ?? this.checked,
      progress: clearProgress ? null : (progress ?? this.progress),
      notice: clearNotice ? null : (notice ?? this.notice),
    );
  }
}

class UpdateController extends AsyncNotifier<UpdateState> {
  @override
  Future<UpdateState> build() async {
    ref.keepAlive();
    final info = await PackageInfo.fromPlatform();
    final platform = Platform.isWindows
        ? 'windows'
        : Platform.isAndroid
        ? 'android'
        : Platform.isIOS
        ? 'ios'
        : 'unknown';
    return UpdateState(
      currentVersion: info.version,
      currentBuild: int.tryParse(info.buildNumber) ?? 0,
      platform: platform,
    );
  }

  Future<void> checkLatest({bool silent = false}) async {
    final current = state.value ?? await future;
    if (current.checking || current.downloading) return;
    if (!current.supported) {
      if (!silent) {
        state = AsyncData(
          current.copyWith(
            checked: true,
            notice: current.platform == 'ios'
                ? 'iOS 版本通过 App Store 或 TestFlight 更新'
                : '当前平台不支持应用内更新',
          ),
        );
      }
      return;
    }
    state = AsyncData(current.copyWith(checking: true, clearNotice: true));
    try {
      final release = await ref.read(updateRepositoryProvider).check();
      final latest = state.value ?? current;
      if (release == null) {
        state = AsyncData(
          latest.copyWith(
            checking: false,
            checked: true,
            clearRelease: true,
            notice: silent ? null : '服务器上暂时没有可用升级包',
            clearNotice: silent,
          ),
        );
        return;
      }
      state = AsyncData(
        latest.copyWith(
          checking: false,
          checked: true,
          release: release,
          clearNotice: true,
        ),
      );
    } catch (error) {
      final latest = state.value ?? current;
      state = AsyncData(
        latest.copyWith(
          checking: false,
          checked: true,
          notice: _message(error),
        ),
      );
    }
  }

  Future<void> installLatest() async {
    final current = state.value;
    final release = current?.release;
    if (current == null || release == null || !current.hasUpdate) return;
    if (current.downloading) return;
    state = AsyncData(
      current.copyWith(downloading: true, progress: 0, clearNotice: true),
    );
    try {
      final prepared = await ref
          .read(updateRepositoryProvider)
          .downloadAndPrepare(
            release,
            onProgress: (received, total) {
              final value = state.value;
              if (value == null || total <= 0) return;
              state = AsyncData(
                value.copyWith(progress: (received / total).clamp(0.0, 1.0)),
              );
            },
          );
      if (Platform.isWindows) {
        await ref.read(updateRepositoryProvider).launchWindowsUpdater(prepared);
        await Future<void>.delayed(const Duration(milliseconds: 600));
        exit(0);
      }
      final message = await ref
          .read(updateRepositoryProvider)
          .install(prepared);
      final latest = state.value ?? current;
      state = AsyncData(
        latest.copyWith(
          downloading: false,
          clearProgress: true,
          notice: message ?? '已打开系统安装器，请按提示完成更新',
        ),
      );
    } catch (error) {
      final latest = state.value ?? current;
      state = AsyncData(
        latest.copyWith(
          downloading: false,
          clearProgress: true,
          notice: _message(error),
        ),
      );
    }
  }

  String _message(Object error) {
    if (error is ApiFailure) return error.message;
    return '更新操作失败，请检查网络后重试';
  }
}
