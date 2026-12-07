import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos_app/core/platform/system_integrations.dart';
import 'package:lifeos_app/features/dashboard/data/overview_cache.dart';
import 'package:lifeos_app/features/dashboard/domain/overview.dart';
import 'package:lifeos_app/features/settings/application/system_integration_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

Overview _todayOverview({
  double intake = 1200,
  double burned = 500,
  double? remaining = 700,
  double target = 1900,
  double steps = 4321,
  int water = 800,
}) {
  return Overview.fromJson({
    'date': '2026-12-07',
    'is_today': true,
    'energy': {
      'intake': intake,
      'burned': burned,
      'remaining_kcal': remaining,
      'target_kcal': target,
      'steps': steps,
    },
    'water_ml': water,
  });
}

class _FakeSystemIntegrations extends SystemIntegrations {
  _FakeSystemIntegrations({this.granted = true});

  final bool granted;
  final int scheduled = 3;
  int permissionRequests = 0;
  int scheduleCalls = 0;
  int cancelCalls = 0;
  int publishCalls = 0;
  int endCalls = 0;

  @override
  Future<NotificationPermissionStatus> notificationStatus() async {
    return NotificationPermissionStatus(
      supported: true,
      authorization: granted ? 'authorized' : 'denied',
    );
  }

  @override
  Future<bool> requestNotificationPermission() async {
    permissionRequests++;
    return granted;
  }

  @override
  Future<int> scheduleReminders({
    required bool water,
    required bool sedentary,
    required bool backfill,
  }) async {
    scheduleCalls++;
    return scheduled;
  }

  @override
  Future<void> cancelReminders() async {
    cancelCalls++;
  }

  @override
  Future<void> publishOverview(
    Overview overview, {
    required bool liveActivity,
  }) async {
    publishCalls++;
  }

  @override
  Future<void> endLiveActivity() async {
    endCalls++;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('SystemIntentPayload', () {
    test('解析三个受支持的动作并拒绝未知动作', () {
      expect(
        SystemIntentPayload.fromMap({'action': 'syncHealth'})?.action,
        SystemIntentAction.syncHealth,
      );
      expect(
        SystemIntentPayload.fromMap({'action': 'recordWater'})?.action,
        SystemIntentAction.recordWater,
      );
      expect(
        SystemIntentPayload.fromMap({'action': 'openToday'})?.action,
        SystemIntentAction.openToday,
      );
      expect(SystemIntentPayload.fromMap({'action': 'deleteAll'}), isNull);
      expect(SystemIntentPayload.fromMap(null), isNull);
    });

    test('饮水毫升数固定裁剪到 50 到 2000', () {
      expect(
        SystemIntentPayload.fromMap({'action': 'recordWater', 'milliliters': 0})
            ?.milliliters,
        50,
      );
      expect(
        SystemIntentPayload.fromMap({
          'action': 'recordWater',
          'milliliters': 9000,
        })?.milliliters,
        2000,
      );
      expect(
        SystemIntentPayload.fromMap({
          'action': 'recordWater',
          'milliliters': '500',
        })?.milliliters,
        250,
      );
    });
  });

  group('系统快照', () {
    test('Widget 快照字段与概览数值一致', () {
      final overview = _todayOverview();
      final args = widgetSnapshotArguments(overview);
      expect(args['steps'], 4321);
      expect(args['remaining_kcal'], 700);
      expect(args['target_kcal'], 1900);
      expect(args['intake_kcal'], 1200);
      expect(args['burned_kcal'], 500);
    });

    test('记录饮水以当前修正值为基准并限制上限', () {
      final overview = _todayOverview(water: 800);
      expect(
        waterAfterRecording(
          overview: overview,
          currentWaterMl: 1000,
          milliliters: 250,
        ),
        1250,
      );
      expect(waterAfterRecording(overview: overview, milliliters: 5000), 2800);
    });
  });

  test('没有原生桥接时系统集成安全降级', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    const service = SystemIntegrations();

    expect(await service.consumePendingIntent(), isNull);
    expect((await service.notificationStatus()).supported, isFalse);
    expect(await service.requestNotificationPermission(), isFalse);
    expect(
      await service.scheduleReminders(
        water: true,
        sedentary: true,
        backfill: false,
      ),
      0,
    );
    expect((await service.widgetStatus()).supported, isFalse);
    expect((await service.liveActivityStatus()).supported, isFalse);
    await service.publishOverview(_todayOverview(), liveActivity: true);
    await service.clearHomeScreenSnapshot();
    await service.cancelReminders();
    await service.endLiveActivity();
  });

  group('提醒设置', () {
    Future<ProviderContainer> containerWith(
      _FakeSystemIntegrations service,
    ) async {
      final prefs = await SharedPreferences.getInstance();
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          systemIntegrationsProvider.overrideWithValue(service),
        ],
      );
      addTearDown(container.dispose);
      await Future<void>.delayed(Duration.zero);
      return container;
    }

    test('授权后保存开关并安排本地提醒', () async {
      final service = _FakeSystemIntegrations();
      final container = await containerWith(service);

      await container
          .read(systemIntegrationSettingsProvider.notifier)
          .setWaterReminders(true);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('lifeos.reminders.water'), isTrue);
      expect(
        container.read(systemIntegrationSettingsProvider).waterReminders,
        isTrue,
      );
      expect(service.permissionRequests, 0);
      expect(service.scheduleCalls, 1);
      expect(
        container.read(systemIntegrationSettingsProvider).notice,
        '已安排 3 个本地提醒',
      );
    });

    test('拒绝通知权限时不保存开关', () async {
      final service = _FakeSystemIntegrations(granted: false);
      final container = await containerWith(service);

      await container
          .read(systemIntegrationSettingsProvider.notifier)
          .setSedentaryReminders(true);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('lifeos.reminders.sedentary'), isNull);
      expect(
        container.read(systemIntegrationSettingsProvider).sedentaryReminders,
        isFalse,
      );
      expect(service.permissionRequests, 1);
      expect(service.scheduleCalls, 0);
      expect(
        container.read(systemIntegrationSettingsProvider).notice,
        '通知权限未开启，提醒没有保存',
      );
    });

    test('关闭最后一个提醒时取消全部计划', () async {
      final service = _FakeSystemIntegrations();
      final container = await containerWith(service);
      final controller = container.read(
        systemIntegrationSettingsProvider.notifier,
      );

      await controller.setBackfillReminder(true);
      await controller.setBackfillReminder(false);

      expect(service.cancelCalls, 1);
      expect(
        container.read(systemIntegrationSettingsProvider).anyReminder,
        isFalse,
      );
    });
  });
}
