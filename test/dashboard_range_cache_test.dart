import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos_app/core/api/api_client.dart';
import 'package:lifeos_app/features/auth/data/auth_repository.dart';
import 'package:lifeos_app/features/dashboard/data/dashboard_repository.dart';

class _RangeApi extends ApiClient {
  _RangeApi(this.respond) : super(baseUrl: 'http://10.0.0.2:8000');

  final Future<Map<String, dynamic>> Function(int call) respond;
  int calls = 0;

  @override
  Future<Map<String, dynamic>> getJson(
    String path, {
    Map<String, dynamic>? query,
    bool authenticated = true,
    Duration? connectTimeout,
    Duration? receiveTimeout,
    bool retryOnUnreachable = true,
  }) {
    if (path == '/api/v1/overview/range') {
      calls++;
      return respond(calls);
    }
    throw UnimplementedError(path);
  }
}

Map<String, dynamic> _dayPayload(DateTime day) {
  String iso(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-'
      '${value.month.toString().padLeft(2, '0')}-'
      '${value.day.toString().padLeft(2, '0')}';
  return {
    'date': iso(day),
    'is_today': false,
    'previous_date': iso(day.subtract(const Duration(days: 1))),
    'next_date': iso(day.add(const Duration(days: 1))),
    'energy': {'intake': 1200, 'burned': 200},
    'sleep': {'hours': 7.2},
    'water_ml': 1200,
  };
}

Map<String, dynamic> _rangePayload(DateTime end, int days) => {
  'days': [
    for (var i = days - 1; i >= 0; i--)
      _dayPayload(end.subtract(Duration(days: i))),
  ],
};

void main() {
  test('同一段趋势并发请求只打一次后端', () async {
    final gate = Completer<void>();
    final api = _RangeApi((_) async {
      await gate.future;
      return _rangePayload(DateTime(2026, 12, 3), 7);
    });
    final container = ProviderContainer(
      overrides: [apiClientProvider.overrideWithValue(api)],
    );
    addTearDown(container.dispose);
    final repo = container.read(dashboardRepositoryProvider);

    final first = repo.overviewRange(end: DateTime(2026, 12, 3));
    final second = repo.overviewRange(end: DateTime(2026, 12, 3));
    gate.complete();
    final results = await Future.wait([first, second]);

    expect(api.calls, 1);
    expect(results[0].length, 7);
    expect(results[1].length, 7);
  });

  test('30 秒内再次请求同一段趋势直接复用缓存', () async {
    final api = _RangeApi((_) async => _rangePayload(DateTime(2026, 12, 3), 7));
    final container = ProviderContainer(
      overrides: [apiClientProvider.overrideWithValue(api)],
    );
    addTearDown(container.dispose);
    final repo = container.read(dashboardRepositoryProvider);

    await repo.overviewRange(end: DateTime(2026, 12, 3));
    await repo.overviewRange(end: DateTime(2026, 12, 3));

    expect(api.calls, 1);
  });
}
