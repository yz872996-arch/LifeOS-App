import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos_app/core/platform/phone_health.dart';
import 'package:lifeos_app/features/sources/data/phone_health_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('PhoneDaySummary 字段映射', () {
    test('心率与睡眠会被带到上报请求里', () {
      final summary = PhoneDaySummary.fromMap({
        'date': '2026-12-02',
        'steps': 8231,
        'distance_km': 5.9,
        'active_kcal': 329.2,
        'exercise_min': 46,
        'sleep_hours': 7.4,
        'avg_hr': 78.5,
        'resting_hr': 56,
        'latest_hr': 102,
        'latest_hr_at': '2026-12-02T09:41:12.000Z',
        'latest_hr_source': 'Apple Watch',
        'source': 'healthkit_phone',
        'raw_samples': [1, 2, 3],
      });

      final json = summary.toApiJson();
      expect(json['date'], '2026-12-02');
      expect(json['steps'], 8231);
      expect(json['avg_hr'], 78.5);
      expect(json['resting_hr'], 56);
      expect(json['latest_hr'], 102);
      expect(json['latest_hr_source'], 'Apple Watch');
      expect(summary.latestHrAt, isNotNull);
      expect(json['sleep_hours'], 7.4);
      expect(json['source'], 'healthkit_phone');
      // 未列入白名单的字段不能被透传上去。
      expect(json.containsKey('raw_samples'), isFalse);
    });

    test('缺值时不下发空字段，避免覆盖服务端已有数据', () {
      final summary = PhoneDaySummary.fromMap({
        'date': '2026-12-02',
        'steps': 100,
        'source': 'phone_sensor',
      });

      final json = summary.toApiJson();
      expect(summary.avgHr, isNull);
      expect(summary.restingHr, isNull);
      expect(json.containsKey('avg_hr'), isFalse);
      expect(json.containsKey('resting_hr'), isFalse);
      expect(json.containsKey('latest_hr'), isFalse);
      expect(json.containsKey('latest_hr_at'), isFalse);
      expect(json.containsKey('latest_hr_source'), isFalse);
      expect(json.containsKey('sleep_hours'), isFalse);
    });
  });

  group('本地同步指纹的账户隔离', () {
    test('不同账户作用域生成不同的 key', () {
      final a = phoneHealthSyncKey('http://server-a|user-1', '2026-12-02');
      final b = phoneHealthSyncKey('http://server-a|user-2', '2026-12-02');
      final c = phoneHealthSyncKey('http://server-b|user-1', '2026-12-02');

      expect(a, isNot(b));
      expect(a, isNot(c));
      expect(b, isNot(c));
    });

    test('同一账户同一天 key 稳定，账号切换后 key 变化', () {
      final day = '2026-12-02';
      expect(
        phoneHealthSyncKey('http://server-a|user-1', day),
        phoneHealthSyncKey('http://server-a|user-1', day),
      );
      expect(
        phoneHealthSyncKey('http://server-a|user-1', day),
        isNot(phoneHealthSyncKey('http://server-a|user-9', day)),
      );
    });

    test('key 里做了 URL 编码，作用域不会顶破前缀', () {
      final key = phoneHealthSyncKey(
        'http://127.0.0.1:8000|abc123',
        '2026-12-02',
      );
      expect(key.contains('://'), isFalse);
      expect(key.contains('%3A%2F%2F'), isTrue);
      expect(key.endsWith('.2026-12-02'), isTrue);
    });
  });

  test('读取 HealthKit 时把账号游标传给原生端', () async {
    MethodCall? captured;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('lifeos/phone_health'), (
          call,
        ) async {
          captured = call;
          return <dynamic>[];
        });

    try {
      await const PhoneHealthBridge().read(days: 31, cursor: 'account-hash');
      expect(captured?.method, 'read');
      expect(captured?.arguments['days'], 31);
      expect(captured?.arguments['cursor'], 'account-hash');
    } finally {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('lifeos/phone_health'),
            null,
          );
    }
  });
}
