import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos_app/core/auth/token_store.dart';
import 'package:lifeos_app/features/dashboard/data/overview_cache.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> _payload(DateTime day) => {
  'date':
      '${day.year.toString().padLeft(4, '0')}-'
      '${day.month.toString().padLeft(2, '0')}-'
      '${day.day.toString().padLeft(2, '0')}',
  'is_today': true,
  'previous_date': '',
  'next_date': '',
  'energy': {
    'target_kcal': 1800,
    'intake': 1200,
    'burned': 200,
    'remaining_kcal': 800,
  },
  'sleep': {'hours': 7.0},
  'water_ml': 900,
};

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('概览快照写入安全存储，prefs 里不再留明文', () async {
    final prefs = await SharedPreferences.getInstance();
    final secure = MemorySecureKeyValueStore();
    final cache = OverviewCache(
      prefs,
      secure: secure,
      initialScope: 'scope-a',
      initialBlob: null,
    );
    final today = DateTime.now();
    await cache.write(
      scope: 'scope-a',
      day: null,
      payload: _payload(today),
    );

    expect(prefs.getString(OverviewCache.keyFor('scope-a')), isNull);
    final stored = await secure.read(OverviewCache.keyFor('scope-a'));
    expect(stored, isNotNull);
    expect(stored, contains('intake'));
    expect(cache.readNow(scope: 'scope-a', day: null)?.energy.intake, 1200);
  });

  test('旧版明文缓存会迁移进安全存储并从 prefs 删除', () async {
    final today = DateTime.now();
    final legacyKey = OverviewCache.legacyKeyFor('scope-a');
    final legacy = jsonEncode({
      'today': {
        'at': today.toUtc().toIso8601String(),
        'payload': _payload(today),
      },
    });
    SharedPreferences.setMockInitialValues({legacyKey: legacy});
    final prefs = await SharedPreferences.getInstance();
    final secure = MemorySecureKeyValueStore();

    await OverviewCache.migrateLegacy(prefs, secure);

    expect(prefs.getString(legacyKey), isNull);
    expect(await secure.read(OverviewCache.keyFor('scope-a')), legacy);
    final cache = OverviewCache(
      prefs,
      secure: secure,
      initialScope: 'scope-a',
      initialBlob: await secure.read(OverviewCache.keyFor('scope-a')),
    );
    expect(cache.readNow(scope: 'scope-a', day: null)?.energy.intake, 1200);
  });
}
