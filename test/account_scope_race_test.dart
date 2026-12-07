import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos_app/core/auth/token_store.dart';
import 'package:lifeos_app/core/auth/session_lease.dart';
import 'package:lifeos_app/features/auth/application/session.dart';
import 'package:lifeos_app/features/auth/data/auth_repository.dart';
import 'package:lifeos_app/features/auth/domain/device.dart';
import 'package:lifeos_app/features/auth/domain/user_profile.dart';
import 'package:lifeos_app/features/dashboard/application/data_freshness.dart';
import 'package:lifeos_app/features/dashboard/application/day_override.dart';
import 'package:lifeos_app/features/dashboard/application/day_status.dart';
import 'package:lifeos_app/features/dashboard/application/overview_controller.dart';
import 'package:lifeos_app/features/dashboard/data/dashboard_repository.dart';
import 'package:lifeos_app/features/dashboard/domain/overview.dart';
import 'package:lifeos_app/features/sources/application/sources_controller.dart';
import 'package:lifeos_app/features/sources/data/fit_repository.dart';
import 'package:lifeos_app/features/sources/data/probe_service.dart';
import 'package:lifeos_app/features/sources/domain/device_probe.dart';
import 'package:lifeos_app/features/sources/domain/fit_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _probe = DeviceProbe(
  platform: 'ios',
  manufacturer: 'Apple',
  model: 'iPhone',
  osVersion: 'iOS 27',
  nativeAvailable: true,
);

UserProfile _user(String id, {String? displayName}) {
  return UserProfile(
    id: id,
    username: id,
    displayName: displayName ?? id,
    avatar: '',
    role: 'owner',
    familyId: 'family-$id',
    familyName: '家庭 $id',
  );
}

SessionResult _session(String token, String userId) {
  return SessionResult(
    token: token,
    baseUrl: 'http://server',
    device: Device(
      id: 'device-$userId',
      label: '设备 $userId',
      platform: 'ios',
      role: 'owner',
    ),
    user: _user(userId),
  );
}

Overview _overview(DateTime day, {double intake = 1200}) {
  return Overview(
    date: day,
    isToday: true,
    previousDate: day.subtract(const Duration(days: 1)),
    nextDate: day.add(const Duration(days: 1)),
    energy: Energy(
      bmr: null,
      tdee: null,
      targetKcal: 1800,
      intake: intake,
      burned: 0,
      remainingKcal: 600,
      spent: 0,
      profileReady: false,
    ),
    sleep: const SleepSummary(hours: 7, wakeTime: null),
    meals: const [],
    waterMl: 900,
    workouts: const [],
    expenses: const [],
    money: const MoneySummary(spentToday: 0, spentMonth: 0),
    metrics: const [],
  );
}

class _SwitchAuthRepository extends AuthRepository {
  _SwitchAuthRepository(super.ref);

  final List<SessionResult> logins = [];
  Completer<UserProfile>? profileUpdate;

  @override
  Future<SessionResult> login({
    required String baseUrl,
    required String username,
    required String password,
    required String deviceName,
    required String platform,
  }) async {
    return logins.removeAt(0);
  }

  @override
  Future<UserProfile> updateProfile({String? displayName, String? avatar}) {
    return profileUpdate!.future;
  }
}

class _PendingMeAuthRepository extends AuthRepository {
  _PendingMeAuthRepository(super.ref);

  final List<SessionResult> logins = [];
  final Completer<AuthSnapshot> mePending = Completer<AuthSnapshot>();

  @override
  Future<AuthSnapshot> me() => mePending.future;

  @override
  Future<SessionResult> login({
    required String baseUrl,
    required String username,
    required String password,
    required String deviceName,
    required String platform,
  }) async {
    return logins.removeAt(0);
  }
}

class _BlockingTokenWriteStore implements SecureKeyValueStore {
  final Map<String, String> values = {};
  final tokenWriteStarted = Completer<void>();
  final releaseTokenWrite = Completer<void>();
  bool blockNextTokenWrite = false;

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async {
    if (key == 'lifeos.device_token' && blockNextTokenWrite) {
      blockNextTokenWrite = false;
      tokenWriteStarted.complete();
      await releaseTokenWrite.future;
    }
    values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    values.remove(key);
  }
}

class _MutableScopeTokenStore extends TokenStore {
  _MutableScopeTokenStore() : super(MemorySecureKeyValueStore());

  SessionLease _lease = const SessionLease(
    epoch: 1,
    scope: 'http://server|user-a',
    serverUrl: 'http://server',
    signedIn: true,
    userId: 'user-a',
    tokenHash: 'hash-a',
  );

  @override
  String get dataScope => _lease.scope;

  @override
  SessionLease get sessionLease => _lease;

  void switchScope(String scope) {
    final userId = scope.split('|').last;
    _lease = SessionLease(
      epoch: _lease.epoch + 1,
      scope: scope,
      serverUrl: 'http://server',
      signedIn: true,
      userId: userId,
      tokenHash: 'hash-$userId',
    );
  }
}

class _PendingDashboardRepository extends DashboardRepository {
  _PendingDashboardRepository(this.testRef) : super(testRef);

  final Ref testRef;
  final Map<String, List<Completer<Overview>>> requests = {};

  @override
  Overview? cachedOverviewNow({DateTime? day}) => null;

  @override
  Future<Overview?> cachedOverview({DateTime? day}) async => null;

  @override
  Future<Overview> overview({DateTime? day, bool fresh = false}) {
    final scope = testRef.read(accountScopeProvider);
    final completer = Completer<Overview>();
    requests.putIfAbsent(scope, () => []).add(completer);
    return completer.future;
  }

  Completer<Overview> take(String scope, int index) => requests[scope]![index];
}

class _ImmediateProbeService extends ProbeService {
  @override
  Future<DeviceProbe> probe() async => _probe;
}

class _PendingFitRepository extends FitRepository {
  _PendingFitRepository(super.ref);

  final Completer<FitAiResult> result = Completer<FitAiResult>();

  @override
  Future<FitAiResult> explain({
    required DeviceProbe probe,
    required FitAnswers answers,
    required FitAssessment assessment,
  }) {
    return result.future;
  }
}

void _switchScope(
  ProviderContainer container,
  _MutableScopeTokenStore store,
  String scope,
) {
  store.switchScope(scope);
  container.read(sessionLeaseProvider.notifier).refresh();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('旧账号的资料更新响应不能覆盖新账号会话', () async {
    final store = TokenStore(MemorySecureKeyValueStore());
    await store.init();
    late _SwitchAuthRepository auth;
    final container = ProviderContainer(
      overrides: [
        tokenStoreProvider.overrideWithValue(store),
        authRepositoryProvider.overrideWith((ref) {
          auth = _SwitchAuthRepository(ref);
          return auth;
        }),
      ],
    );
    addTearDown(container.dispose);

    container.read(authRepositoryProvider);
    await container.read(sessionProvider.future);
    final session = container.read(sessionProvider.notifier);
    auth.logins
      ..add(_session('token-a', 'user-a'))
      ..add(_session('token-b', 'user-b'));

    expect(
      await session.login(
        baseUrl: 'http://server',
        username: 'a',
        password: 'password',
        deviceName: 'device-a',
      ),
      isNull,
    );
    auth.profileUpdate = Completer<UserProfile>();
    final staleProfile = session.updateProfile(displayName: 'A 的新名字');

    expect(
      await session.login(
        baseUrl: 'http://server',
        username: 'b',
        password: 'password',
        deviceName: 'device-b',
      ),
      isNull,
    );
    auth.profileUpdate!.complete(_user('user-a', displayName: 'A 的新名字'));

    expect(await staleProfile, isNull);
    expect(store.cachedToken, 'token-b');
    expect(store.cachedUserId, 'user-b');
    expect(container.read(sessionProvider).value?.user?.id, 'user-b');
  });

  test('旧令牌迟到的 401 不能清除新账号登录态', () async {
    final store = TokenStore(MemorySecureKeyValueStore());
    await store.init();
    late _SwitchAuthRepository auth;
    final container = ProviderContainer(
      overrides: [
        tokenStoreProvider.overrideWithValue(store),
        authRepositoryProvider.overrideWith((ref) {
          auth = _SwitchAuthRepository(ref);
          return auth;
        }),
      ],
    );
    addTearDown(container.dispose);

    container.read(authRepositoryProvider);
    await container.read(sessionProvider.future);
    final session = container.read(sessionProvider.notifier);
    auth.logins
      ..add(_session('token-a', 'user-a'))
      ..add(_session('token-b', 'user-b'));
    await session.login(
      baseUrl: 'http://server',
      username: 'a',
      password: 'password',
      deviceName: 'device-a',
    );
    final oldLease = container.read(sessionLeaseProvider);
    await session.login(
      baseUrl: 'http://server',
      username: 'b',
      password: 'password',
      deviceName: 'device-b',
    );

    await session.handleUnauthorized(
      failedEpoch: oldLease.epoch,
      failedTokenHash: oldLease.tokenHash!,
    );

    expect(store.cachedToken, 'token-b');
    expect(container.read(sessionProvider).value?.signedIn, isTrue);
    expect(container.read(sessionProvider).value?.user?.id, 'user-b');
  });

  test('新登录已开始写盘时，旧令牌的 401 仍不能清掉它', () async {
    final storage = _BlockingTokenWriteStore();
    final store = TokenStore(storage);
    await store.init();
    await store.saveSession(
      token: 'token-a',
      serverUrl: 'http://server',
      label: 'A',
      platform: 'ios',
      userJson: jsonEncode(_user('user-a').toJson()),
    );
    final oldLease = store.sessionLease;
    storage.blockNextTokenWrite = true;

    late _PendingMeAuthRepository auth;
    final container = ProviderContainer(
      overrides: [
        tokenStoreProvider.overrideWithValue(store),
        authRepositoryProvider.overrideWith((ref) {
          auth = _PendingMeAuthRepository(ref);
          return auth;
        }),
      ],
    );
    addTearDown(container.dispose);

    await container.read(sessionProvider.future);
    auth.logins.add(_session('token-b', 'user-b'));
    final session = container.read(sessionProvider.notifier);
    final login = session.login(
      baseUrl: 'http://server',
      username: 'b',
      password: 'password',
      deviceName: 'device-b',
    );
    await storage.tokenWriteStarted.future;

    await session.handleUnauthorized(
      failedEpoch: oldLease.epoch,
      failedTokenHash: oldLease.tokenHash!,
    );
    storage.releaseTokenWrite.complete();

    expect(await login, isNull);
    expect(store.cachedToken, 'token-b');
    expect(container.read(sessionProvider).value?.user?.id, 'user-b');
  });

  test('当前租约的 401 仍然会正常退出登录', () async {
    final store = TokenStore(MemorySecureKeyValueStore());
    await store.init();
    late _SwitchAuthRepository auth;
    final container = ProviderContainer(
      overrides: [
        tokenStoreProvider.overrideWithValue(store),
        authRepositoryProvider.overrideWith((ref) {
          auth = _SwitchAuthRepository(ref);
          return auth;
        }),
      ],
    );
    addTearDown(container.dispose);

    container.read(authRepositoryProvider);
    await container.read(sessionProvider.future);
    final session = container.read(sessionProvider.notifier);
    auth.logins.add(_session('token-a', 'user-a'));
    await session.login(
      baseUrl: 'http://server',
      username: 'a',
      password: 'password',
      deviceName: 'device-a',
    );
    final lease = container.read(sessionLeaseProvider);

    await session.handleUnauthorized(
      failedEpoch: lease.epoch,
      failedTokenHash: lease.tokenHash!,
    );

    expect(store.cachedToken, isNull);
    expect(container.read(sessionProvider).value?.signedIn, isFalse);
  });

  test('资料损坏时用令牌指纹隔离，不退化成设备名作用域', () async {
    final store = TokenStore(MemorySecureKeyValueStore());
    await store.init();
    await store.saveSession(
      token: 'damaged-token',
      serverUrl: 'http://server',
      label: '相同设备名',
      platform: 'ios',
      userJson: '{"id":',
    );

    expect(
      store.dataScope,
      matches(RegExp(r'^http://server\|unresolved:[0-9a-f]{16}$')),
    );
    expect(store.dataScope, isNot(contains('相同设备名')));
    expect(store.sessionLease.hasResolvedIdentity, isFalse);
    final container = ProviderContainer(
      overrides: [tokenStoreProvider.overrideWithValue(store)],
    );
    addTearDown(container.dispose);
    expect(
      container
          .read(dashboardRepositoryProvider)
          .cachedOverviewNow(day: DateTime(2026, 12, 7)),
      isNull,
    );
  });

  test('旧概览响应不能刷新新账号同步时间或清理新账号修正', () async {
    final day = DateTime.now();
    final iso = fmtIsoDayForTest(day);
    const scopeA = 'http://server|user-a';
    const scopeB = 'http://server|user-b';
    final overrideB = DayOverride.fromOverview(
      _overview(day, intake: 900),
      intake: 800,
    );
    SharedPreferences.setMockInitialValues({
      DayOverrideController.storageKey(scopeB): jsonEncode({
        iso: overrideB.toJson(),
      }),
    });
    final store = _MutableScopeTokenStore();
    late _PendingDashboardRepository repository;
    final container = ProviderContainer(
      overrides: [
        tokenStoreProvider.overrideWithValue(store),
        dashboardRepositoryProvider.overrideWith((ref) {
          repository = _PendingDashboardRepository(ref);
          return repository;
        }),
      ],
    );
    addTearDown(container.dispose);

    container.read(overviewProvider.future);
    await pumpEventQueue();
    expect(repository.requests[scopeA], hasLength(1));

    _switchScope(container, store, scopeB);
    container.read(overviewProvider);
    await pumpEventQueue();
    expect(repository.requests[scopeB], hasLength(1));
    container.read(dayOverrideProvider);
    await pumpEventQueue();

    repository.take(scopeA, 0).complete(_overview(day, intake: 999));
    await pumpEventQueue();

    expect(container.read(lastSyncedAtProvider), isNull);
    expect(container.read(dayOverrideProvider), contains(iso));

    repository.take(scopeB, 0).complete(_overview(day, intake: 1200));
    await pumpEventQueue();
  });

  test('切号期间开始的手动修正不会写进新账号', () async {
    final day = DateTime(2026, 12, 7);
    const scopeA = 'http://server|user-a';
    final store = _MutableScopeTokenStore();
    final container = ProviderContainer(
      overrides: [tokenStoreProvider.overrideWithValue(store)],
    );
    addTearDown(container.dispose);

    final notifier = container.read(dayOverrideProvider.notifier);
    final pending = notifier.save(
      day,
      DayOverride.fromOverview(_overview(day), intake: 700),
    );
    _switchScope(container, store, 'http://server|user-b');
    await pending;
    await pumpEventQueue();

    expect(container.read(dayOverrideProvider), isEmpty);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(DayOverrideController.storageKey(scopeA)), isNull);
    expect(
      prefs.getString(DayOverrideController.storageKey('http://server|user-b')),
      isNull,
    );
  });

  test('切号期间选择的每日状态不会写进新账号', () async {
    final store = _MutableScopeTokenStore();
    final container = ProviderContainer(
      overrides: [tokenStoreProvider.overrideWithValue(store)],
    );
    addTearDown(container.dispose);

    final notifier = container.read(dayStatusProvider.notifier);
    final pending = notifier.select(const DayStatus(emoji: '🔥', text: '元气满满'));
    _switchScope(container, store, 'http://server|user-b');
    await pending;
    await pumpEventQueue();

    expect(container.read(dayStatusProvider), isNull);
    final prefs = await SharedPreferences.getInstance();
    expect(
      prefs.getString(DayStatusController.storageKey('http://server|user-a')),
      isNull,
    );
    expect(
      prefs.getString(DayStatusController.storageKey('http://server|user-b')),
      isNull,
    );
  });

  test('数据来源页切号后丢弃旧账号晚到的 AI 结果', () async {
    final store = _MutableScopeTokenStore();
    late _PendingFitRepository fit;
    final container = ProviderContainer(
      overrides: [
        tokenStoreProvider.overrideWithValue(store),
        probeServiceProvider.overrideWithValue(_ImmediateProbeService()),
        fitRepositoryProvider.overrideWith((ref) {
          fit = _PendingFitRepository(ref);
          return fit;
        }),
      ],
    );
    addTearDown(container.dispose);

    await container.read(sourcesProvider.future);
    final notifier = container.read(sourcesProvider.notifier);
    final staleAi = notifier.explainWithAi();
    await pumpEventQueue();
    expect(container.read(sourcesProvider).value?.aiLoading, isTrue);

    _switchScope(container, store, 'http://server|user-b');
    await container.read(sourcesProvider.future);
    fit.result.complete(
      const FitAiResult(
        narrative: AiNarrative(
          summary: '旧账号结果',
          why: '旧账号',
          risks: [],
          steps: [],
        ),
      ),
    );
    await staleAi;
    await pumpEventQueue();

    expect(container.read(sourcesProvider).value?.ai, isNull);
    expect(container.read(sourcesProvider).value?.aiLoading, isFalse);
  });
}

String fmtIsoDayForTest(DateTime day) {
  final month = day.month.toString().padLeft(2, '0');
  final date = day.day.toString().padLeft(2, '0');
  return '${day.year}-$month-$date';
}
