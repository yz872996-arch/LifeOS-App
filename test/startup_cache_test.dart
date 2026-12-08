import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos_app/core/api/api_client.dart';
import 'package:lifeos_app/core/api/api_failure.dart';
import 'package:lifeos_app/core/auth/token_store.dart';
import 'package:lifeos_app/features/auth/application/session.dart';
import 'package:lifeos_app/features/auth/data/auth_repository.dart';
import 'package:lifeos_app/features/auth/domain/device.dart';
import 'package:lifeos_app/features/auth/domain/user_profile.dart';
import 'package:lifeos_app/features/dashboard/application/overview_controller.dart';
import 'package:lifeos_app/features/dashboard/application/overview_refresh_policy.dart';
import 'package:lifeos_app/features/dashboard/data/overview_cache.dart';
import 'package:lifeos_app/features/dashboard/domain/overview.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> _payload({
  required DateTime day,
  required double intake,
  required bool today,
}) {
  return {
    'date': _isoDay(day),
    'is_today': today,
    'previous_date': _isoDay(day.subtract(const Duration(days: 1))),
    'next_date': _isoDay(day.add(const Duration(days: 1))),
    'energy': {
      'target_kcal': 1800,
      'intake': intake,
      'burned': 200,
      'remaining_kcal': 800,
    },
    'sleep': {'hours': 7.2},
    'water_ml': 1200,
  };
}

String _isoDay(DateTime day) {
  final local = day.toLocal();
  return '${local.year.toString().padLeft(4, '0')}-'
      '${local.month.toString().padLeft(2, '0')}-'
      '${local.day.toString().padLeft(2, '0')}';
}

UserProfile _user({String id = 'u1', String name = '缓存用户'}) {
  return UserProfile(
    id: id,
    username: id,
    displayName: name,
    avatar: '',
    role: 'owner',
    familyId: 'f1',
    familyName: '测试家庭',
  );
}

Future<TokenStore> _storedSession() async {
  final store = TokenStore(MemorySecureKeyValueStore());
  await store.saveSession(
    token: 'token',
    serverUrl: 'http://10.0.0.2:8000',
    label: '测试手机',
    platform: 'android',
    userJson: jsonEncode(_user().toJson()),
  );
  return store;
}

Future<void> _flush() => Future<void>.delayed(const Duration(milliseconds: 10));

class _FakeApiClient extends ApiClient {
  _FakeApiClient(this.payload) : super(baseUrl: 'http://10.0.0.2:8000');

  final Map<String, dynamic> payload;
  int overviewCalls = 0;
  int meCalls = 0;

  @override
  Future<Map<String, dynamic>> getJson(
    String path, {
    Map<String, dynamic>? query,
    bool authenticated = true,
    Duration? connectTimeout,
    Duration? receiveTimeout,
    bool retryOnUnreachable = true,
  }) async {
    if (path == '/api/v1/overview') overviewCalls++;
    if (path == '/api/v1/auth/me') meCalls++;
    return payload;
  }
}

class _ControlledApiClient extends ApiClient {
  _ControlledApiClient() : super(baseUrl: 'http://10.0.0.2:8000');

  final overviewRequests = <Completer<Map<String, dynamic>>>[];

  @override
  Future<Map<String, dynamic>> getJson(
    String path, {
    Map<String, dynamic>? query,
    bool authenticated = true,
    Duration? connectTimeout,
    Duration? receiveTimeout,
    bool retryOnUnreachable = true,
  }) {
    if (path == '/api/v1/overview') {
      final request = Completer<Map<String, dynamic>>();
      overviewRequests.add(request);
      return request.future;
    }
    return Future.value(<String, dynamic>{});
  }
}

class _FakeAuthRepository extends AuthRepository {
  _FakeAuthRepository(super.ref, this.onMe);

  final Future<AuthSnapshot> Function() onMe;

  @override
  Future<AuthSnapshot> me() => onMe();
}

class _FixedServerUrlController extends ServerUrlController {
  _FixedServerUrlController(this.url);

  final String url;

  @override
  String build() => url;
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('概览缓存按账号与日期隔离，登出可清空作用域', () async {
    final prefs = await SharedPreferences.getInstance();
    final cache = OverviewCache(prefs);
    final today = DateTime.now();
    final payload = _payload(day: today, intake: 1234, today: true);

    await cache.write(scope: 'http://a|u1', day: null, payload: payload);
    expect(cache.readNow(scope: 'http://a|u1', day: null)?.energy.intake, 1234);
    expect(cache.readNow(scope: 'http://a|u2', day: null), isNull);

    await cache.write(
      scope: 'http://a|u3',
      day: null,
      payload: _payload(
        day: today.subtract(const Duration(days: 1)),
        intake: 999,
        today: true,
      ),
    );
    expect(cache.readNow(scope: 'http://a|u3', day: null), isNull);

    await cache.clearScope('http://a|u1');
    expect(cache.readNow(scope: 'http://a|u1', day: null), isNull);
  });

  test('概览首帧同步返回缓存，随后静默换新', () async {
    final prefs = await SharedPreferences.getInstance();
    final store = await _storedSession();
    final today = DateTime.now();
    final cache = OverviewCache(prefs);
    await cache.write(
      scope: store.dataScope,
      day: null,
      payload: _payload(day: today, intake: 1111, today: true),
    );
    final api = _FakeApiClient(_payload(day: today, intake: 2222, today: true));
    final container = ProviderContainer(
      overrides: [
        tokenStoreProvider.overrideWithValue(store),
        sharedPreferencesProvider.overrideWithValue(prefs),
        apiClientProvider.overrideWithValue(api),
      ],
    );
    addTearDown(container.dispose);

    final first = container.read(overviewProvider);
    expect(first, isA<AsyncData<Overview>>());
    expect(first.value?.energy.intake, 1111);

    await _flush();
    expect(api.overviewCalls, 1);
    expect(container.read(overviewProvider).value?.energy.intake, 2222);
  });

  test('缓存后台刷新只发一个请求，并在刷新期间显示状态', () async {
    final prefs = await SharedPreferences.getInstance();
    final store = await _storedSession();
    final today = DateTime.now();
    final cache = OverviewCache(prefs);
    await cache.write(
      scope: store.dataScope,
      day: null,
      payload: _payload(day: today, intake: 1111, today: true),
    );
    final api = _ControlledApiClient();
    final container = ProviderContainer(
      overrides: [
        tokenStoreProvider.overrideWithValue(store),
        sharedPreferencesProvider.overrideWithValue(prefs),
        apiClientProvider.overrideWithValue(api),
      ],
    );
    addTearDown(container.dispose);

    final first = container.read(overviewProvider);
    expect(first.value?.energy.intake, 1111);
    await Future<void>.delayed(Duration.zero);
    expect(container.read(overviewRefreshingProvider), isTrue);

    final refresh = container.read(overviewProvider.notifier).refresh();
    expect(api.overviewRequests, hasLength(1));
    api.overviewRequests.single.complete(
      _payload(day: today, intake: 2222, today: true),
    );
    await refresh;
    await _flush();

    expect(api.overviewRequests, hasLength(1));
    expect(container.read(overviewProvider).value?.energy.intake, 2222);
    await Future<void>.delayed(const Duration(milliseconds: 500));
    expect(container.read(overviewRefreshingProvider), isFalse);
  });

  test('推送后的强制刷新会重新请求并丢弃推送前的旧响应', () async {
    final prefs = await SharedPreferences.getInstance();
    final store = await _storedSession();
    final today = DateTime.now();
    final cache = OverviewCache(prefs);
    await cache.write(
      scope: store.dataScope,
      day: null,
      payload: _payload(day: today, intake: 1111, today: true),
    );
    final api = _ControlledApiClient();
    final container = ProviderContainer(
      overrides: [
        tokenStoreProvider.overrideWithValue(store),
        sharedPreferencesProvider.overrideWithValue(prefs),
        apiClientProvider.overrideWithValue(api),
      ],
    );
    addTearDown(container.dispose);

    container.read(overviewProvider);
    await Future<void>.delayed(Duration.zero);
    expect(api.overviewRequests, hasLength(1));

    final forced = container
        .read(overviewProvider.notifier)
        .refresh(force: true);
    expect(api.overviewRequests, hasLength(2));
    api.overviewRequests[1].complete(
      _payload(day: today, intake: 3333, today: true),
    );
    await forced;
    await _flush();
    expect(container.read(overviewProvider).value?.energy.intake, 3333);

    api.overviewRequests[0].complete(
      _payload(day: today, intake: 2222, today: true),
    );
    await _flush();
    expect(container.read(overviewProvider).value?.energy.intake, 3333);
    await Future<void>.delayed(const Duration(milliseconds: 500));
    expect(container.read(overviewRefreshingProvider), isFalse);
  });

  test('有缓存令牌时会话首帧即登录态，后台再更新资料', () async {
    final store = await _storedSession();
    final completer = Completer<AuthSnapshot>();
    final container = ProviderContainer(
      overrides: [
        tokenStoreProvider.overrideWithValue(store),
        authRepositoryProvider.overrideWith(
          (ref) => _FakeAuthRepository(ref, () => completer.future),
        ),
      ],
    );
    addTearDown(container.dispose);

    final first = container.read(sessionProvider);
    expect(first, isA<AsyncData<SessionState>>());
    expect(first.value?.signedIn, isTrue);
    expect(first.value?.user?.displayName, '缓存用户');

    completer.complete(
      AuthSnapshot(
        device: const Device(
          id: 'd1',
          label: '测试手机',
          platform: 'android',
          role: 'owner',
        ),
        user: _user(name: '服务器最新资料'),
      ),
    );
    await _flush();
    expect(container.read(sessionProvider).value?.user?.displayName, '服务器最新资料');
    expect(container.read(sessionProvider).value?.offline, isFalse);
  });

  test('后台校验遇到 401 会清令牌并退出登录', () async {
    final store = await _storedSession();
    final completer = Completer<AuthSnapshot>();
    final container = ProviderContainer(
      overrides: [
        tokenStoreProvider.overrideWithValue(store),
        authRepositoryProvider.overrideWith(
          (ref) => _FakeAuthRepository(ref, () => completer.future),
        ),
      ],
    );
    addTearDown(container.dispose);

    expect(container.read(sessionProvider).value?.signedIn, isTrue);
    completer.completeError(
      const ApiFailure(ApiFailureKind.unauthorized, '登录已失效'),
    );
    await _flush();

    expect(store.cachedToken, isNull);
    expect(container.read(sessionProvider).value?.signedIn, isFalse);
  });

  test('缓存服务器失联时切回内置地址并丢弃旧令牌', () async {
    final store = await _storedSession();
    var calls = 0;
    final container = ProviderContainer(
      overrides: [
        tokenStoreProvider.overrideWithValue(store),
        serverReachabilityProbeProvider.overrideWithValue((_) async => true),
        authRepositoryProvider.overrideWith(
          (ref) => _FakeAuthRepository(ref, () async {
            calls++;
            if (calls == 1) {
              throw const ApiFailure(ApiFailureKind.network, '连不上服务器');
            }
            return AuthSnapshot(
              device: const Device(
                id: 'd1',
                label: '测试手机',
                platform: 'android',
                role: 'owner',
              ),
              user: _user(name: '回退成功'),
            );
          }),
        ),
      ],
    );
    addTearDown(container.dispose);

    expect(container.read(sessionProvider).value?.signedIn, isTrue);
    await _flush();

    // 只请求一次：令牌不跨域名带过去，所以不在新地址重试 me()。
    expect(calls, 1);
    expect(store.cachedServerUrl, 'http://127.0.0.1:8000');
    expect(store.cachedToken, isNull);
    final session = container.read(sessionProvider).value;
    expect(session?.signedIn, isFalse);
    expect(session?.notice, isNotNull);
  });

  test('内置地址也探测不到时保持离线登录，不清令牌', () async {
    final store = await _storedSession();
    final tokenBefore = store.cachedToken;
    final container = ProviderContainer(
      overrides: [
        tokenStoreProvider.overrideWithValue(store),
        serverReachabilityProbeProvider.overrideWithValue((_) async => false),
        authRepositoryProvider.overrideWith(
          (ref) => _FakeAuthRepository(
            ref,
            () async => throw const ApiFailure(ApiFailureKind.timeout, '连接超时'),
          ),
        ),
      ],
    );
    addTearDown(container.dispose);

    expect(container.read(sessionProvider).value?.signedIn, isTrue);
    await _flush();

    // 网络抖动不该把人踢下线：令牌、地址都保持原样，只标记离线。
    expect(store.cachedToken, tokenBefore);
    expect(store.cachedServerUrl, isNot('http://127.0.0.1:8000'));
    final session = container.read(sessionProvider).value;
    expect(session?.signedIn, isTrue);
    expect(session?.offline, isTrue);
  });

  test('回前台只刷新今天，并遵守 60 秒节流', () {
    final now = DateTime(2026, 12, 1, 8);

    expect(
      shouldRefreshOverviewOnResume(
        now: now,
        lastObservedDay: DateTime(2026, 12, 1),
        selectedDay: null,
        lastRefreshAt: now.subtract(const Duration(seconds: 30)),
      ),
      isFalse,
    );
    expect(
      shouldRefreshOverviewOnResume(
        now: now,
        lastObservedDay: DateTime(2026, 12, 1),
        selectedDay: null,
        lastRefreshAt: now.subtract(const Duration(seconds: 61)),
      ),
      isTrue,
    );
    expect(
      shouldRefreshOverviewOnResume(
        now: now,
        lastObservedDay: DateTime(2026, 11, 30),
        selectedDay: null,
        lastRefreshAt: now,
      ),
      isTrue,
    );
    expect(
      shouldRefreshOverviewOnResume(
        now: now,
        lastObservedDay: DateTime(2026, 12, 1),
        selectedDay: DateTime(2026, 11, 28),
        lastRefreshAt: null,
      ),
      isFalse,
    );
  });

  test('回前台探测只访问当前服务器的健康端点', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final paths = <String>[];
    server.listen((request) async {
      paths.add(request.uri.path);
      request.response.headers.contentType = ContentType.json;
      request.response.write('{"ok":true}');
      await request.response.close();
    });
    addTearDown(() => server.close(force: true));
    final container = ProviderContainer(
      overrides: [
        serverUrlProvider.overrideWith(
          () => _FixedServerUrlController('http://127.0.0.1:${server.port}'),
        ),
      ],
    );
    addTearDown(container.dispose);

    expect(await container.read(serverOnlineProbeProvider)(), isTrue);
    expect(paths, ['/api/v1/health']);
  });

  test('回前台探测遇到 404 仍视为可达（链路通、路由无关）', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      request.response.statusCode = 404;
      request.response.headers.contentType = ContentType.json;
      request.response.write('{"detail":"Not Found"}');
      await request.response.close();
    });
    addTearDown(() => server.close(force: true));
    final container = ProviderContainer(
      overrides: [
        serverUrlProvider.overrideWith(
          () => _FixedServerUrlController('http://127.0.0.1:${server.port}'),
        ),
      ],
    );
    addTearDown(container.dispose);

    expect(await container.read(serverOnlineProbeProvider)(), isTrue);
  });

  test('回前台探测失败时快速返回 false，不抛出网络异常', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final port = server.port;
    await server.close(force: true);
    final container = ProviderContainer(
      overrides: [
        serverUrlProvider.overrideWith(
          () => _FixedServerUrlController('http://127.0.0.1:$port'),
        ),
      ],
    );
    addTearDown(container.dispose);

    expect(await container.read(serverOnlineProbeProvider)(), isFalse);
  });
}
