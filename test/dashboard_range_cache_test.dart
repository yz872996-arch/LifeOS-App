import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos_app/core/api/api_client.dart';
import 'package:lifeos_app/core/api/api_failure.dart';
import 'package:lifeos_app/core/auth/session_lease.dart';
import 'package:lifeos_app/core/auth/token_store.dart';
import 'package:lifeos_app/features/auth/data/auth_repository.dart';
import 'package:lifeos_app/features/dashboard/data/dashboard_repository.dart';

const _accountLease = SessionLease(
  epoch: 1,
  scope: 'http://server|user-a',
  serverUrl: 'http://server',
  signedIn: true,
  userId: 'user-a',
  tokenHash: '0123456789abcdef',
);

class _AccountLeaseController extends SessionLeaseController {
  @override
  SessionLease build() => _accountLease;
}

class _RangeApi extends ApiClient {
  _RangeApi(this.respond) : super(baseUrl: 'http://10.0.0.2:8000');

  final Future<Map<String, dynamic>> Function(int call) respond;
  int calls = 0;
  int singleCalls = 0;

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
    if (path == '/api/v1/overview') {
      singleCalls++;
      final day = DateTime.parse('${query?['day']}');
      return Future.value(_dayPayload(day));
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
      overrides: [
        sessionLeaseProvider.overrideWith(_AccountLeaseController.new),
        apiClientProvider.overrideWithValue(api),
      ],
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
      overrides: [
        sessionLeaseProvider.overrideWith(_AccountLeaseController.new),
        apiClientProvider.overrideWithValue(api),
      ],
    );
    addTearDown(container.dispose);
    final repo = container.read(dashboardRepositoryProvider);

    await repo.overviewRange(end: DateTime(2026, 12, 3));
    await repo.overviewRange(end: DateTime(2026, 12, 3));

    expect(api.calls, 1);
  });

  test('批量返回天数不完整时退回逐日拉取', () async {
    final api = _RangeApi((_) async => _rangePayload(DateTime(2026, 12, 3), 3));
    final container = ProviderContainer(
      overrides: [
        sessionLeaseProvider.overrideWith(_AccountLeaseController.new),
        apiClientProvider.overrideWithValue(api),
      ],
    );
    addTearDown(container.dispose);
    final repo = container.read(dashboardRepositoryProvider);

    final values = await repo.overviewRange(end: DateTime(2026, 12, 3));

    expect(values, hasLength(7));
    expect(api.calls, 1);
    expect(api.singleCalls, 7);
  });

  test('未授权时不降级逐日拉取', () async {
    final api = _RangeApi(
      (_) async => throw const ApiFailure(
        ApiFailureKind.unauthorized,
        '登录已失效，请重新登录',
        statusCode: 401,
      ),
    );
    final container = ProviderContainer(
      overrides: [
        sessionLeaseProvider.overrideWith(_AccountLeaseController.new),
        apiClientProvider.overrideWithValue(api),
      ],
    );
    addTearDown(container.dispose);
    final repo = container.read(dashboardRepositoryProvider);

    await expectLater(
      repo.overviewRange(end: DateTime(2026, 12, 3)),
      throwsA(isA<ApiFailure>()),
    );
    expect(api.singleCalls, 0);
  });
}
