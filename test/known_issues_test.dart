import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos_app/core/api/api_failure.dart';
import 'package:lifeos_app/core/auth/session_lease.dart';
import 'package:lifeos_app/core/auth/token_store.dart';
import 'package:lifeos_app/core/ui/error_text.dart';
import 'package:lifeos_app/core/ui/format.dart';
import 'package:lifeos_app/features/auth/application/session.dart';
import 'package:lifeos_app/features/auth/data/auth_repository.dart';
import 'package:lifeos_app/features/auth/domain/user_profile.dart';
import 'package:lifeos_app/features/dashboard/application/day_override.dart';
import 'package:lifeos_app/features/dashboard/application/overview_controller.dart';
import 'package:lifeos_app/features/dashboard/data/dashboard_repository.dart';
import 'package:lifeos_app/features/dashboard/data/overview_cache.dart';
import 'package:lifeos_app/features/dashboard/domain/overview.dart';
import 'package:lifeos_app/features/dashboard/presentation/metric_detail_screen.dart';
import 'package:lifeos_app/features/friends/data/friends_repository.dart';
import 'package:lifeos_app/features/sources/application/sources_controller.dart';
import 'package:lifeos_app/features/sources/data/fit_repository.dart';
import 'package:lifeos_app/features/sources/domain/device_probe.dart';
import 'package:lifeos_app/features/sources/domain/fit_engine.dart';
import 'package:lifeos_app/features/sources/domain/fit_models.dart';
import 'package:lifeos_app/features/updates/application/update_controller.dart';
import 'package:lifeos_app/features/updates/data/update_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _probe = DeviceProbe(
  platform: 'android',
  manufacturer: 'HONOR',
  model: 'AMP-AN00',
  osVersion: 'Android 16',
  nativeAvailable: true,
);

const _assessment = FitAssessment(
  score: 80,
  verdict: FitVerdict.ready,
  headline: '测试',
  primaryPath: '测试通道',
  fallbackPath: '手动录入',
  paths: [],
  findings: [],
  nextSteps: [],
  effortDaysMin: 1,
  effortDaysMax: 2,
  confidence: 'high',
);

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

Overview _overview(DateTime day, {double intake = 1200}) {
  return Overview(
    date: day,
    isToday: false,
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

class _FlakySecureStore implements SecureKeyValueStore {
  final Map<String, String> values = {};
  int writes = 0;
  int? failAtWrite;

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async {
    writes++;
    if (writes == failAtWrite) {
      failAtWrite = null;
      throw StateError('secure storage unavailable');
    }
    values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    values.remove(key);
  }
}

class _BlockingSecureStore extends _FlakySecureStore {
  final userWriteStarted = Completer<void>();
  final releaseUserWrite = Completer<void>();
  bool blockNextUserWrite = false;

  @override
  Future<void> write(String key, String value) async {
    if (key == 'lifeos.user_profile' && blockNextUserWrite) {
      blockNextUserWrite = false;
      userWriteStarted.complete();
      await releaseUserWrite.future;
    }
    await super.write(key, value);
  }
}

class _SequencedDashboardRepository extends DashboardRepository {
  _SequencedDashboardRepository(super.ref);

  final Map<DateTime, List<Completer<Overview>>> requests = {};

  @override
  Future<Overview> overview({DateTime? day, bool fresh = false}) {
    final requested =
        day ??
        DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day);
    final completer = Completer<Overview>();
    requests.putIfAbsent(requested, () => []).add(completer);
    return completer.future;
  }

  Completer<Overview> take(DateTime day, int index) => requests[day]![index];
}

class _RangeDashboardRepository extends DashboardRepository {
  _RangeDashboardRepository(super.ref);

  int rangeCalls = 0;
  int singleCalls = 0;

  @override
  Future<List<Overview>> overviewRange({
    required DateTime end,
    int days = 7,
  }) async {
    rangeCalls++;
    return [
      for (var i = days - 1; i >= 0; i--)
        _overview(end.subtract(Duration(days: i)), intake: 1000.0 + i),
    ];
  }

  @override
  Future<Overview> overview({DateTime? day, bool fresh = false}) async {
    singleCalls++;
    return _overview(day ?? DateTime(2026, 12, 1));
  }
}

class _OfflineRangeDashboardRepository extends DashboardRepository {
  _OfflineRangeDashboardRepository(super.ref);

  @override
  Future<List<Overview>> overviewRange({required DateTime end, int days = 7}) {
    throw const ApiFailure(ApiFailureKind.network, 'offline');
  }

  @override
  Future<Overview> overview({DateTime? day, bool fresh = false}) async {
    final requested = day ?? DateTime(2026, 12, 1);
    if (requested.day.isEven) {
      throw const ApiFailure(ApiFailureKind.network, 'offline');
    }
    return _overview(requested, intake: requested.day * 100.0);
  }
}

class _SignedInSessionController extends SessionController {
  @override
  Future<SessionState> build() async => const SessionState.signedIn(
    UserProfile(
      id: 'u1',
      username: 'tester',
      displayName: '测试',
      avatar: '',
      role: 'owner',
      familyId: 'f1',
      familyName: '测试家庭',
    ),
  );
}

/// 始终有缓存、但网络请求永远超时：模拟“隧道抖动但页面还有旧数据”。
class _CachedButOfflineRepository extends DashboardRepository {
  _CachedButOfflineRepository(super.ref);

  @override
  Overview? cachedOverviewNow({DateTime? day}) =>
      _overview(day ?? DateTime(2026, 12, 5));

  @override
  Future<Overview> overview({DateTime? day, bool fresh = false}) async {
    throw const ApiFailure(ApiFailureKind.timeout, '连接超时，请检查服务器地址和网络');
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('Windows updater waits for the real app pid and retries copying', () {
    final script = buildWindowsUpdaterScript(
      sourcePath: r'D:\update source',
      installPath: r'C:\LifeOS',
      executablePath: r'C:\LifeOS\LifeOS.exe',
      logPath: r'D:\update.log',
    );

    expect(script, contains(r'param([int]$AppPid)'));
    expect(script, contains(r'Wait-Process -Id $AppPid'));
    expect(script, contains(r'$attempt -le 20'));
    expect(script, isNot(contains(r'Wait-Process -Id $pid')));
  });

  test('secure session write failure rolls memory and storage back', () async {
    final storage = _FlakySecureStore();
    final store = TokenStore(storage);
    await store.init();
    await store.saveSession(
      token: 'old-token',
      serverUrl: 'http://server-a',
      label: 'A',
      platform: 'android',
      userJson: jsonEncode({'id': 'user-a'}),
    );

    storage.writes = 0;
    storage.failAtWrite = 3;
    await expectLater(
      store.saveSession(
        token: 'new-token',
        serverUrl: 'http://server-b',
        label: 'B',
        platform: 'ios',
        userJson: jsonEncode({'id': 'user-b'}),
      ),
      throwsStateError,
    );

    expect(store.cachedToken, 'old-token');
    expect(store.cachedServerUrl, 'http://server-a');
    expect(store.cachedUserId, 'user-a');
    expect(storage.values['lifeos.device_token'], 'old-token');
  });

  test('会话写入按调用顺序串行，旧资料不会在新账号保存后复活', () async {
    final storage = _BlockingSecureStore();
    final store = TokenStore(storage);
    await store.init();
    await store.saveSession(
      token: 'token-a',
      serverUrl: 'http://server',
      label: 'A',
      platform: 'ios',
      userJson: jsonEncode({'id': 'user-a'}),
    );
    final leaseA = store.sessionLease;
    storage.blockNextUserWrite = true;

    final staleWrite = store.saveUserJsonIfLease(
      leaseA,
      jsonEncode({'id': 'user-a', 'display_name': 'A 的旧名字'}),
    );
    await storage.userWriteStarted.future;
    final loginB = store.saveSession(
      token: 'token-b',
      serverUrl: 'http://server',
      label: 'B',
      platform: 'ios',
      userJson: jsonEncode({'id': 'user-b'}),
    );
    storage.releaseUserWrite.complete();

    expect(await staleWrite, isTrue);
    await loginB;
    expect(store.cachedToken, 'token-b');
    expect(store.cachedUserId, 'user-b');
    expect(storage.values['lifeos.user_profile'], contains('user-b'));
  });

  test('locked-only day override is persisted', () {
    final original = _overview(DateTime(2026, 12, 1));
    final locked = DayOverride.fromOverview(original, locked: true);

    expect(locked.isEmpty, isFalse);
    expect(
      applyDayOverride(original, locked).energy.intake,
      original.energy.intake,
    );
  });

  test('首次磁盘读取不会让已删除的手动修正复活', () async {
    final day = DateTime(2026, 12, 1);
    const scope = 'http://server|user-a';
    final storageKey = DayOverrideController.storageKey(scope);
    SharedPreferences.setMockInitialValues({
      storageKey: jsonEncode({
        '2026-12-01': DayOverride.fromOverview(
          _overview(day),
          intake: 900,
        ).toJson(),
      }),
    });
    final container = ProviderContainer(
      overrides: [
        sessionLeaseProvider.overrideWith(_AccountLeaseController.new),
      ],
    );
    addTearDown(container.dispose);

    final notifier = container.read(dayOverrideProvider.notifier);
    await notifier.clear(day);
    await pumpEventQueue();

    expect(container.read(dayOverrideProvider), isEmpty);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(storageKey), isNull);
  });

  test('超过 31 天的快照不再报告写入时刻', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final cache = OverviewCache(prefs);
    const scope = 'local|anonymous';
    final day = DateTime(2026, 12, 1);
    const payload = {
      'date': '2026-12-01',
      'energy': {'intake': 1200, 'burned': 0},
    };

    await cache.write(
      scope: scope,
      day: day,
      payload: payload,
      fetchedAt: DateTime.now().subtract(const Duration(days: 40)),
    );
    expect(cache.readFetchedAtNow(scope: scope, day: day), isNull);

    await cache.write(scope: scope, day: day, payload: payload);
    expect(cache.readFetchedAtNow(scope: scope, day: day), isNotNull);
  });

  test('首次加载期间的手动修正不会互相覆盖', () async {
    final first = DateTime(2026, 12, 1);
    final second = DateTime(2026, 12, 2);
    const scope = 'http://server|user-a';
    final storageKey = DayOverrideController.storageKey(scope);
    SharedPreferences.setMockInitialValues({
      storageKey: jsonEncode({
        '2026-12-01': DayOverride.fromOverview(
          _overview(first),
          intake: 900,
        ).toJson(),
      }),
    });
    final container = ProviderContainer(
      overrides: [
        sessionLeaseProvider.overrideWith(_AccountLeaseController.new),
      ],
    );
    addTearDown(container.dispose);

    final notifier = container.read(dayOverrideProvider.notifier);
    // 磁盘读取还没结束时就开始写第二天：两天都必须保留。
    await notifier.save(
      second,
      DayOverride.fromOverview(_overview(second), intake: 700),
    );
    await pumpEventQueue();

    final state = container.read(dayOverrideProvider);
    expect(state.keys, containsAll(<String>['2026-12-01', '2026-12-02']));
    final prefs = await SharedPreferences.getInstance();
    final persisted =
        jsonDecode(prefs.getString(storageKey)!) as Map<String, dynamic>;
    expect(persisted.keys, containsAll(<String>['2026-12-01', '2026-12-02']));
  });

  test('money formatting keeps two decimal places', () {
    expect(fmtMoney(12.34), '12.34');
    expect(fmtMoney(0.05), '0.05');
    expect(fmtMoney(1234.5), '1,234.5');
  });

  test('overview derives missing navigation dates from the main date', () {
    final overview = Overview.fromJson({
      'date': '2026-12-01',
      'energy': {'intake': 1},
    });

    expect(overview.previousDate, DateTime(2026, 11, 30));
    expect(overview.nextDate, DateTime(2026, 12, 2));
  });

  test(
    'server timestamps respect explicit offsets and accept legacy format',
    () {
      final utc = parseServerDateTime('2026-12-01T00:00:00Z');
      final offset = parseServerDateTime('2026-12-01T08:00:00+08:00');
      final legacy = parseServerDateTime('2026-12-01 08:00:00');

      expect(utc!.isUtc, isFalse);
      expect(utc.isAtSameMomentAs(DateTime.utc(2026, 12, 1)), isTrue);
      expect(offset!.isAtSameMomentAs(DateTime.utc(2026, 12, 1)), isTrue);
      // 无时区按服务器本地时间（+08:00）解释，与设备所在时区无关。
      expect(legacy!.isAtSameMomentAs(DateTime.utc(2026, 12, 1)), isTrue);
    },
  );

  test('clearing a notice does not clear unrelated AI content', () {
    const ai = AiNarrative(
      summary: 'summary',
      why: 'why',
      risks: [],
      steps: [],
    );
    const current = UpdateState(
      currentVersion: '1.0.0',
      currentBuild: 1,
      platform: 'windows',
      notice: 'old error',
    );
    expect(current.copyWith(clearNotice: true).notice, isNull);

    const sources = SourcesState(
      probe: _probe,
      answers: FitAnswers(),
      assessment: _assessment,
      ai: ai,
      aiNotice: 'old error',
    );
    final cleared = sources.copyWith(clearNotice: true);
    expect(cleared.ai, same(ai));
    expect(cleared.aiNotice, isNull);
  });

  test('BLE assessment does not double-charge unavailable bluetooth', () {
    const noBluetooth = DeviceProbe(
      platform: 'android',
      manufacturer: 'Xiaomi',
      model: 'Test',
      osVersion: 'Android 16',
      bluetooth: false,
      nativeAvailable: true,
    );
    final result = evaluateFit(
      noBluetooth,
      const FitAnswers(vendor: FitVendor.ble, metrics: {FitMetric.heartRate}),
    );

    expect(result.score, 90);
    final info = result.findings.where(
      (item) => item.level == FindingLevel.info,
    );
    expect(info, isNotEmpty);
  });

  test('device probe serialization retains diagnostic error', () {
    const probe = DeviceProbe(
      platform: 'windows',
      manufacturer: 'Microsoft',
      model: 'PC',
      osVersion: 'Windows',
      error: 'native channel unavailable',
    );

    expect(probe.toJson()['error'], 'native channel unavailable');
  });

  test('internal exception strings are not shown directly', () {
    expect(
      userFacingError(StateError('database path C:/secret'), fallback: '操作失败'),
      '操作失败',
    );
  });

  test('friend request ids are URL encoded as a single path segment', () {
    final path = friendRequestActionPath('../owner?x=1', 'accept');

    expect(path, contains('..%2Fowner%3Fx%3D1'));
    expect(path, endsWith('/accept'));
  });

  test('a stale refresh cannot overwrite a newer selected day', () async {
    final day1 = DateTime(2026, 12, 1);
    final day2 = DateTime(2026, 11, 30);
    late _SequencedDashboardRepository repository;
    final container = ProviderContainer(
      overrides: [
        dashboardRepositoryProvider.overrideWith((ref) {
          repository = _SequencedDashboardRepository(ref);
          return repository;
        }),
      ],
    );
    addTearDown(container.dispose);

    container.read(selectedDayProvider.notifier).select(day1);
    final initial = container.read(overviewProvider.future);
    repository.take(day1, 0).complete(_overview(day1, intake: 100));
    expect((await initial).date, day1);

    final staleRefresh = container.read(overviewProvider.notifier).refresh();
    container.read(selectedDayProvider.notifier).select(day2);
    final newer = container.read(overviewProvider.future);
    repository.take(day2, 0).complete(_overview(day2, intake: 200));
    expect((await newer).date, day2);

    repository.take(day1, 1).complete(_overview(day1, intake: 999));
    await staleRefresh;
    expect(container.read(overviewProvider).value?.date, day2);
  });

  test(
    'metric trends use one range request when the server supports it',
    () async {
      late _RangeDashboardRepository repository;
      final container = ProviderContainer(
        overrides: [
          dashboardRepositoryProvider.overrideWith((ref) {
            repository = _RangeDashboardRepository(ref);
            return repository;
          }),
        ],
      );
      addTearDown(container.dispose);

      final points = await container.read(
        metricSeriesProvider(
          MetricRequest(MetricKind.intake, DateTime(2026, 12, 1)),
        ).future,
      );

      expect(points, hasLength(7));
      expect(repository.rangeCalls, 1);
      expect(repository.singleCalls, 0);
    },
  );

  test('趋势里失败的日期保持缺失，不会被当成 0', () async {
    final container = ProviderContainer(
      overrides: [
        dashboardRepositoryProvider.overrideWith(
          (ref) => _OfflineRangeDashboardRepository(ref),
        ),
      ],
    );
    addTearDown(container.dispose);

    final points = await container.read(
      metricSeriesProvider(
        MetricRequest(MetricKind.intake, DateTime(2026, 12, 7)),
      ).future,
    );

    expect(points, hasLength(7));
    expect(points[0].value, 100.0);
    expect(points[1].value, isNull);
    expect(points[2].value, 300.0);
    expect(points[3].value, isNull);
    expect(points.last.value, 700.0);
  });

  test('趋势解读忽略缺失日期，不把缺口算进平均和区间', () {
    final day = DateTime(2026, 12, 1);
    final points = [
      for (var i = 0; i < 7; i++)
        MetricPoint(
          day: day.add(Duration(days: i)),
          value: i == 3 ? null : 100.0,
        ),
    ];

    final analysis = MetricAnalysis.describe(MetricKind.intake, points);

    expect(analysis.body, contains('平均 100 kcal'));
    expect(analysis.body, contains('区间 100 kcal - 100 kcal'));
    expect(analysis.body, contains('1 天没有数据'));
  });

  test('后台刷新前两次超时保持安静，第三次才提示离线', () async {
    final container = ProviderContainer(
      overrides: [
        sessionProvider.overrideWith(_SignedInSessionController.new),
        dashboardRepositoryProvider.overrideWith(
          (ref) => _CachedButOfflineRepository(ref),
        ),
      ],
    );
    addTearDown(container.dispose);

    await container.read(sessionProvider.future);
    // 有缓存：首屏立刻有数据，后台那次失败只累计，不弹提示。
    await container.read(overviewProvider.future);
    await pumpEventQueue();
    expect(container.read(sessionProvider).value?.offline, isFalse);

    await container
        .read(overviewProvider.notifier)
        .refresh(force: true, background: true);
    expect(container.read(sessionProvider).value?.offline, isFalse);

    await container
        .read(overviewProvider.notifier)
        .refresh(force: true, background: true);
    expect(container.read(sessionProvider).value?.offline, isTrue);
  });
}
