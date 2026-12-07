import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/dashboard/domain/overview.dart';

enum SystemIntentAction { syncHealth, recordWater, openToday }

class SystemIntentPayload {
  const SystemIntentPayload({required this.action, this.milliliters = 250});

  final SystemIntentAction action;
  final int milliliters;

  static SystemIntentPayload? fromMap(Map<Object?, Object?>? raw) {
    if (raw == null) return null;
    final action = switch ('${raw['action'] ?? ''}') {
      'syncHealth' => SystemIntentAction.syncHealth,
      'recordWater' => SystemIntentAction.recordWater,
      'openToday' => SystemIntentAction.openToday,
      _ => null,
    };
    if (action == null) return null;
    final rawMl = raw['milliliters'];
    final ml = rawMl is num ? rawMl.round() : 250;
    return SystemIntentPayload(action: action, milliliters: ml.clamp(50, 2000));
  }
}

class WidgetIntegrationStatus {
  const WidgetIntegrationStatus({
    required this.supported,
    required this.appGroupAvailable,
  });

  const WidgetIntegrationStatus.unsupported()
    : supported = false,
      appGroupAvailable = false;

  final bool supported;
  final bool appGroupAvailable;
}

class NotificationPermissionStatus {
  const NotificationPermissionStatus({
    required this.supported,
    required this.authorization,
  });

  const NotificationPermissionStatus.unsupported()
    : supported = false,
      authorization = 'unsupported';

  final bool supported;
  final String authorization;

  bool get granted =>
      authorization == 'authorized' ||
      authorization == 'provisional' ||
      authorization == 'ephemeral';
}

class LiveActivityStatus {
  const LiveActivityStatus({
    required this.supported,
    required this.enabled,
    required this.active,
  });

  const LiveActivityStatus.unsupported()
    : supported = false,
      enabled = false,
      active = false;

  final bool supported;
  final bool enabled;
  final bool active;
}

class SystemIntegrations {
  const SystemIntegrations();

  static const _intentChannel = MethodChannel('lifeos/intents');
  static const _notificationChannel = MethodChannel(
    'lifeos/local_notifications',
  );
  static const _widgetChannel = MethodChannel('lifeos/widgets');
  static const _liveActivityChannel = MethodChannel('lifeos/live_activity');

  static Future<void> Function(SystemIntentPayload payload)? _handler;
  static bool _listening = false;

  Future<SystemIntentPayload?> consumePendingIntent() async {
    if (!_isAppleMobile) return null;
    try {
      final raw = await _intentChannel.invokeMapMethod<Object?, Object?>(
        'consumePending',
      );
      return SystemIntentPayload.fromMap(raw);
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  Future<void> listen(
    Future<void> Function(SystemIntentPayload) handler,
  ) async {
    _handler = handler;
    if (!_isAppleMobile || _listening) return;
    _listening = true;
    _intentChannel.setMethodCallHandler((call) async {
      if (call.method != 'perform') return null;
      final args = call.arguments;
      final payload = SystemIntentPayload.fromMap(
        args is Map ? Map<Object?, Object?>.from(args) : null,
      );
      if (payload != null) await _handler?.call(payload);
      return null;
    });
  }

  void clearHandler() {
    _handler = null;
  }

  Future<WidgetIntegrationStatus> widgetStatus() async {
    if (!_isAppleMobile) return const WidgetIntegrationStatus.unsupported();
    try {
      final raw = await _widgetChannel.invokeMapMethod<String, Object?>(
        'status',
      );
      return WidgetIntegrationStatus(
        supported: raw?['supported'] == true,
        appGroupAvailable: raw?['app_group_available'] == true,
      );
    } on MissingPluginException {
      return const WidgetIntegrationStatus.unsupported();
    } on PlatformException {
      return const WidgetIntegrationStatus.unsupported();
    }
  }

  Future<void> publishOverview(
    Overview overview, {
    required bool liveActivity,
  }) async {
    if (!_isAppleMobile || !overview.isToday) return;
    final args = widgetSnapshotArguments(overview);
    try {
      await _widgetChannel.invokeMethod<void>('publish', args);
    } on MissingPluginException {
      // Desktop and Android builds do not register the WidgetKit bridge.
    } on PlatformException {
      // WidgetKit can be unavailable in previews or tests.
    }
    if (liveActivity) {
      try {
        await _liveActivityChannel.invokeMethod<void>('publish', {
          ...args,
          'enabled': true,
        });
      } on MissingPluginException {
        // Ignore unsupported platforms.
      } on PlatformException {
        // The settings page surfaces authorization errors when toggled.
      }
    }
  }

  Future<void> clearHomeScreenSnapshot() async {
    if (!_isAppleMobile) return;
    try {
      await _widgetChannel.invokeMethod<void>('clear');
    } on MissingPluginException {
      // Ignore unsupported platforms.
    } on PlatformException {
      // A stale widget is preferable to breaking account switching.
    }
  }

  Future<NotificationPermissionStatus> notificationStatus() async {
    if (!_isAppleMobile) {
      return const NotificationPermissionStatus.unsupported();
    }
    try {
      final raw = await _notificationChannel.invokeMapMethod<String, Object?>(
        'status',
      );
      return NotificationPermissionStatus(
        supported: raw?['supported'] == true,
        authorization: '${raw?['authorization'] ?? 'unknown'}',
      );
    } on MissingPluginException {
      return const NotificationPermissionStatus.unsupported();
    } on PlatformException {
      return const NotificationPermissionStatus.unsupported();
    }
  }

  Future<bool> requestNotificationPermission() async {
    if (!_isAppleMobile) return false;
    try {
      final raw = await _notificationChannel.invokeMapMethod<String, Object?>(
        'requestPermission',
      );
      return raw?['granted'] == true;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<int> scheduleReminders({
    required bool water,
    required bool sedentary,
    required bool backfill,
  }) async {
    if (!_isAppleMobile) return 0;
    try {
      final raw = await _notificationChannel.invokeMapMethod<String, Object?>(
        'schedule',
        {'water': water, 'sedentary': sedentary, 'backfill': backfill},
      );
      final count = raw?['scheduled'];
      return count is num ? count.round() : 0;
    } on MissingPluginException {
      return 0;
    } on PlatformException {
      return 0;
    }
  }

  Future<void> cancelReminders() async {
    if (!_isAppleMobile) return;
    try {
      await _notificationChannel.invokeMethod<void>('cancelAll');
    } on MissingPluginException {
      // Ignore unsupported platforms.
    } on PlatformException {
      // Ignore a missing system notification service.
    }
  }

  Future<LiveActivityStatus> liveActivityStatus() async {
    if (!_isAppleMobile) return const LiveActivityStatus.unsupported();
    try {
      final raw = await _liveActivityChannel.invokeMapMethod<String, Object?>(
        'status',
      );
      return LiveActivityStatus(
        supported: raw?['supported'] == true,
        enabled: raw?['enabled'] == true,
        active: raw?['active'] == true,
      );
    } on MissingPluginException {
      return const LiveActivityStatus.unsupported();
    } on PlatformException {
      return const LiveActivityStatus.unsupported();
    }
  }

  Future<void> endLiveActivity() async {
    if (!_isAppleMobile) return;
    try {
      await _liveActivityChannel.invokeMethod<void>('end');
    } on MissingPluginException {
      // Ignore unsupported platforms.
    } on PlatformException {
      // Ending an already-ended activity is harmless.
    }
  }
}

Map<String, Object> widgetSnapshotArguments(Overview overview) {
  final target = overview.energy.targetKcal ?? 0;
  return {
    'steps': overview.energy.steps,
    'remaining_kcal': overview.energy.remainingKcal ?? 0,
    'target_kcal': target,
    'intake_kcal': overview.energy.intake,
    'burned_kcal': overview.energy.burned,
  };
}

int waterAfterRecording({
  required Overview overview,
  int? currentWaterMl,
  required int milliliters,
}) {
  final base = currentWaterMl ?? overview.waterMl;
  return (base + milliliters.clamp(50, 2000)).clamp(0, 100000);
}

bool get _isAppleMobile =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

final systemIntegrationsProvider = Provider<SystemIntegrations>(
  (ref) => const SystemIntegrations(),
);
