import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_failure.dart';
import '../../../core/platform/phone_health.dart';
import '../data/phone_health_repository.dart';

final phoneHealthProvider =
    AsyncNotifierProvider<PhoneHealthController, PhoneHealthState>(
      PhoneHealthController.new,
    );

class PhoneHealthState {
  const PhoneHealthState({
    required this.status,
    this.syncing = false,
    this.lastSyncAt,
    this.notice,
  });

  final PhoneHealthStatus status;
  final bool syncing;
  final DateTime? lastSyncAt;
  final String? notice;

  PhoneHealthState copyWith({
    PhoneHealthStatus? status,
    bool? syncing,
    DateTime? lastSyncAt,
    String? notice,
    bool clearNotice = false,
  }) {
    return PhoneHealthState(
      status: status ?? this.status,
      syncing: syncing ?? this.syncing,
      lastSyncAt: lastSyncAt ?? this.lastSyncAt,
      notice: clearNotice ? null : (notice ?? this.notice),
    );
  }
}

class PhoneHealthController extends AsyncNotifier<PhoneHealthState> {
  @override
  Future<PhoneHealthState> build() async {
    ref.keepAlive();
    return PhoneHealthState(
      status: await ref.read(phoneHealthRepositoryProvider).status(),
    );
  }

  Future<String?> enable() async {
    try {
      final status = await ref.read(phoneHealthRepositoryProvider).enable();
      state = AsyncData(
        PhoneHealthState(
          status: status,
          notice: status.enabled ? '手机采集已开启' : null,
        ),
      );
      if (status.enabled) {
        await syncNow(silent: true);
      }
      return null;
    } on PlatformException catch (error) {
      return error.message ?? '没有拿到系统权限';
    } on MissingPluginException {
      return '当前安装包没有手机采集模块';
    } catch (error) {
      return _message(error);
    }
  }

  Future<String?> disable() async {
    try {
      final status = await ref.read(phoneHealthRepositoryProvider).disable();
      state = AsyncData(PhoneHealthState(status: status, notice: '手机采集已停止'));
      return null;
    } catch (error) {
      return _message(error);
    }
  }

  Future<void> refresh() async {
    final current = state.value;
    try {
      final status = await ref.read(phoneHealthRepositoryProvider).status();
      state = AsyncData(
        current?.copyWith(status: status) ?? PhoneHealthState(status: status),
      );
    } catch (error) {
      state = AsyncError(error, StackTrace.current);
    }
  }

  Future<void> openSettings() async {
    try {
      await ref.read(phoneHealthRepositoryProvider).openSettings();
    } catch (_) {
      // 系统设置页打不开时，权限状态仍会在下次刷新时体现。
    }
  }

  /// 返回是否真的推送了新数据（调用方据此决定要不要再刷一次看板）。
  Future<bool> syncIfEnabled() async {
    final value = state.value ?? await future;
    if (!value.status.enabled) return false;
    // 进程被系统回收后，前台服务不一定已经重新跑起来；这里顺手补启动。
    if (value.status.platform == 'android' &&
        !value.status.running &&
        value.status.permissionGranted) {
      await enable();
      return false;
    }
    return syncNow(silent: true);
  }

  Future<bool> syncNow({bool silent = false}) async {
    final current = state.value;
    if (current == null || current.syncing) return false;
    state = AsyncData(current.copyWith(syncing: true, clearNotice: true));
    try {
      final result = await ref.read(phoneHealthRepositoryProvider).syncRecent();
      final latest = state.value ?? current;
      final notice = result.sentDays > 0
          ? '已同步 ${result.sentDays} 天手机数据'
          : '手机数据已经是最新';
      state = AsyncData(
        latest.copyWith(
          syncing: false,
          lastSyncAt: DateTime.now(),
          notice: silent ? null : notice,
        ),
      );
      return result.sentDays > 0;
    } catch (error) {
      final latest = state.value ?? current;
      state = AsyncData(
        latest.copyWith(syncing: false, notice: _message(error)),
      );
      return false;
    }
  }

  String _message(Object error) {
    if (error is ApiFailure) return error.message;
    if (error is PhoneHealthException) return error.message;
    if (error is PlatformException) {
      return error.message ?? '手机采集操作失败';
    }
    if (error is MissingPluginException) {
      return '当前安装包没有手机采集模块';
    }
    return '手机采集操作失败，请稍后重试';
  }
}
