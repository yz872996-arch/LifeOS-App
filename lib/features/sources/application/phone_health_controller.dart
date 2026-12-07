import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/api/api_failure.dart';
import '../../../core/auth/session_lease.dart';
import '../../../core/auth/token_store.dart';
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
    this.latestHr,
    this.latestHrAt,
    this.latestHrSource,
    this.latestHrDay,
  });

  final PhoneHealthStatus status;
  final bool syncing;
  final DateTime? lastSyncAt;
  final String? notice;
  final double? latestHr;
  final DateTime? latestHrAt;
  final String? latestHrSource;
  final DateTime? latestHrDay;

  PhoneHealthState copyWith({
    PhoneHealthStatus? status,
    bool? syncing,
    DateTime? lastSyncAt,
    String? notice,
    double? latestHr,
    DateTime? latestHrAt,
    String? latestHrSource,
    DateTime? latestHrDay,
    bool clearNotice = false,
  }) {
    return PhoneHealthState(
      status: status ?? this.status,
      syncing: syncing ?? this.syncing,
      lastSyncAt: lastSyncAt ?? this.lastSyncAt,
      notice: clearNotice ? null : (notice ?? this.notice),
      latestHr: latestHr ?? this.latestHr,
      latestHrAt: latestHrAt ?? this.latestHrAt,
      latestHrSource: latestHrSource ?? this.latestHrSource,
      latestHrDay: latestHrDay ?? this.latestHrDay,
    );
  }
}

class PhoneHealthController extends AsyncNotifier<PhoneHealthState> {
  /// 采集开关是设备级的；记住它属于哪个账号，换号后不自动继承。
  static const _ownerKey = 'lifeos.phone_health.owner_scope';
  int _generation = 0;

  bool _isLeaseCurrent(SessionLease lease) {
    return ref.mounted && lease.sameSession(ref.read(sessionLeaseProvider));
  }

  @override
  Future<PhoneHealthState> build() async {
    final lease = ref.watch(sessionLeaseProvider);
    final generation = ++_generation;
    ref.keepAlive();
    final status = await ref.read(phoneHealthRepositoryProvider).status();
    if (!ref.mounted || generation != _generation || !_isLeaseCurrent(lease)) {
      throw StateError('account scope changed while reading phone health');
    }
    if (status.enabled && lease.hasResolvedIdentity) {
      final prefs = await SharedPreferences.getInstance();
      if (!_isLeaseCurrent(lease)) {
        throw StateError('account scope changed while reading phone health');
      }
      // 升级到这一版之前没有归属记录：认给当前登录的账号一次。
      if (prefs.getString(_ownerKey) == null) {
        await prefs.setString(_ownerKey, lease.scope);
      }
    }
    return PhoneHealthState(status: status);
  }

  Future<bool> _ownedByCurrentAccount(SessionLease lease) async {
    if (!lease.hasResolvedIdentity) return false;
    final prefs = await SharedPreferences.getInstance();
    if (!_isLeaseCurrent(lease)) return false;
    return prefs.getString(_ownerKey) == lease.scope;
  }

  Future<String?> enable() async {
    final lease = ref.read(sessionLeaseProvider);
    if (!lease.hasResolvedIdentity) return '登录状态已变化，请重新登录';
    try {
      final status = await ref.read(phoneHealthRepositoryProvider).enable();
      if (!_isLeaseCurrent(lease)) return null;
      state = AsyncData(
        PhoneHealthState(
          status: status,
          notice: status.enabled ? '手机采集已开启' : null,
        ),
      );
      if (status.enabled) {
        final prefs = await SharedPreferences.getInstance();
        if (!_isLeaseCurrent(lease)) return null;
        await prefs.setString(_ownerKey, lease.scope);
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
    final lease = ref.read(sessionLeaseProvider);
    try {
      final status = await ref.read(phoneHealthRepositoryProvider).disable();
      if (!_isLeaseCurrent(lease)) return null;
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_ownerKey);
      state = AsyncData(PhoneHealthState(status: status, notice: '手机采集已停止'));
      return null;
    } catch (error) {
      return _message(error);
    }
  }

  Future<void> refresh() async {
    final lease = ref.read(sessionLeaseProvider);
    final generation = _generation;
    final current = state.value;
    try {
      final status = await ref.read(phoneHealthRepositoryProvider).status();
      if (!ref.mounted ||
          generation != _generation ||
          !_isLeaseCurrent(lease)) {
        return;
      }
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
    final lease = ref.read(sessionLeaseProvider);
    final value = state.value ?? await future;
    if (!value.status.enabled) return false;
    // 设备级开关不属于当前账号时，绝不把这部手机的健康数据推给新账号。
    if (!await _ownedByCurrentAccount(lease)) return false;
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
    final lease = ref.read(sessionLeaseProvider);
    final current = state.value;
    if (current == null || current.syncing) return false;
    // 手动“同步今天”也必须校验归属，避免换号后把设备级 HealthKit 数据
    // 推到新登录的账号。
    if (!await _ownedByCurrentAccount(lease)) {
      state = AsyncData(current.copyWith(notice: '健康采集属于其他账号，已停止同步'));
      return false;
    }
    state = AsyncData(current.copyWith(syncing: true, clearNotice: true));
    try {
      final result = await ref.read(phoneHealthRepositoryProvider).syncRecent();
      if (!_isLeaseCurrent(lease)) return false;
      final latest = state.value ?? current;
      final notice = result.sentDays > 0
          ? '已同步 ${result.sentDays} 天手机数据'
          : '手机数据已经是最新';
      state = AsyncData(
        latest.copyWith(
          syncing: false,
          lastSyncAt: DateTime.now(),
          notice: silent ? null : notice,
          latestHr: result.latestHr,
          latestHrAt: result.latestHrAt,
          latestHrSource: result.latestHrSource,
          latestHrDay: result.latestHrDay,
        ),
      );
      return result.sentDays > 0;
    } catch (error) {
      if (!_isLeaseCurrent(lease)) return false;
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
