import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/platform/system_integrations.dart';
import '../../dashboard/application/overview_controller.dart';
import '../../dashboard/data/overview_cache.dart';

@immutable
class SystemIntegrationSettings {
  const SystemIntegrationSettings({
    this.waterReminders = false,
    this.sedentaryReminders = false,
    this.backfillReminder = false,
    this.liveActivity = false,
    this.permission = 'unknown',
    this.notice,
  });

  final bool waterReminders;
  final bool sedentaryReminders;
  final bool backfillReminder;
  final bool liveActivity;
  final String permission;
  final String? notice;

  bool get anyReminder =>
      waterReminders || sedentaryReminders || backfillReminder;

  bool get notificationsGranted =>
      permission == 'authorized' ||
      permission == 'provisional' ||
      permission == 'ephemeral';

  SystemIntegrationSettings copyWith({
    bool? waterReminders,
    bool? sedentaryReminders,
    bool? backfillReminder,
    bool? liveActivity,
    String? permission,
    String? notice,
    bool clearNotice = false,
  }) {
    return SystemIntegrationSettings(
      waterReminders: waterReminders ?? this.waterReminders,
      sedentaryReminders: sedentaryReminders ?? this.sedentaryReminders,
      backfillReminder: backfillReminder ?? this.backfillReminder,
      liveActivity: liveActivity ?? this.liveActivity,
      permission: permission ?? this.permission,
      notice: clearNotice ? null : (notice ?? this.notice),
    );
  }
}

class SystemIntegrationSettingsController
    extends Notifier<SystemIntegrationSettings> {
  static const _waterKey = 'lifeos.reminders.water';
  static const _sedentaryKey = 'lifeos.reminders.sedentary';
  static const _backfillKey = 'lifeos.reminders.backfill';
  static const _liveActivityKey = 'lifeos.live_activity.enabled';

  @override
  SystemIntegrationSettings build() {
    final prefs =
        ref.watch(sharedPreferencesProvider) ??
        ref.read(sharedPreferencesProvider);
    final initial = SystemIntegrationSettings(
      waterReminders: prefs?.getBool(_waterKey) ?? false,
      sedentaryReminders: prefs?.getBool(_sedentaryKey) ?? false,
      backfillReminder: prefs?.getBool(_backfillKey) ?? false,
      liveActivity: prefs?.getBool(_liveActivityKey) ?? false,
    );
    unawaited(_refreshPermission());
    return initial;
  }

  Future<void> refresh() async {
    await _refreshPermission();
    await _applyReminders();
  }

  Future<void> setWaterReminders(bool enabled) async {
    await _setReminder(
      enabled: enabled,
      key: _waterKey,
      update: (state, value) => state.copyWith(waterReminders: value),
    );
  }

  Future<void> setSedentaryReminders(bool enabled) async {
    await _setReminder(
      enabled: enabled,
      key: _sedentaryKey,
      update: (state, value) => state.copyWith(sedentaryReminders: value),
    );
  }

  Future<void> setBackfillReminder(bool enabled) async {
    await _setReminder(
      enabled: enabled,
      key: _backfillKey,
      update: (state, value) => state.copyWith(backfillReminder: value),
    );
  }

  Future<void> setLiveActivity(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_liveActivityKey, enabled);
    state = state.copyWith(liveActivity: enabled, clearNotice: true);
    final overview = ref.read(effectiveOverviewProvider).value;
    if (!enabled) {
      await ref.read(systemIntegrationsProvider).endLiveActivity();
      return;
    }
    if (overview == null || !overview.isToday) {
      state = state.copyWith(notice: '今天的数据加载后会自动开启实时活动');
      return;
    }
    await ref
        .read(systemIntegrationsProvider)
        .publishOverview(overview, liveActivity: true);
  }

  Future<void> _setReminder({
    required bool enabled,
    required String key,
    required SystemIntegrationSettings Function(
      SystemIntegrationSettings state,
      bool value,
    )
    update,
  }) async {
    if (enabled) {
      final status = await ref
          .read(systemIntegrationsProvider)
          .notificationStatus();
      if (!status.granted) {
        final granted = await ref
            .read(systemIntegrationsProvider)
            .requestNotificationPermission();
        if (!granted) {
          state = state.copyWith(
            permission: 'denied',
            notice: '通知权限未开启，提醒没有保存',
            clearNotice: false,
          );
          return;
        }
      }
      state = state.copyWith(permission: 'authorized');
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(key, enabled);
    state = update(state, enabled).copyWith(clearNotice: true);
    await _applyReminders();
  }

  Future<void> _applyReminders() async {
    final service = ref.read(systemIntegrationsProvider);
    if (!state.anyReminder) {
      await service.cancelReminders();
      return;
    }
    final scheduled = await service.scheduleReminders(
      water: state.waterReminders,
      sedentary: state.sedentaryReminders,
      backfill: state.backfillReminder,
    );
    if (!ref.mounted) return;
    state = state.copyWith(
      notice: scheduled > 0 ? '已安排 $scheduled 个本地提醒' : '提醒安排失败，请检查通知权限',
    );
  }

  Future<void> _refreshPermission() async {
    final status = await ref
        .read(systemIntegrationsProvider)
        .notificationStatus();
    if (!ref.mounted) return;
    state = state.copyWith(permission: status.authorization);
  }
}

final systemIntegrationSettingsProvider =
    NotifierProvider<
      SystemIntegrationSettingsController,
      SystemIntegrationSettings
    >(SystemIntegrationSettingsController.new);
