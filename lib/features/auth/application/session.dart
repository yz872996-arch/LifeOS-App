import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/api_failure.dart';
import '../../../core/auth/token_store.dart';
import '../../../core/auth/session_lease.dart';
import '../../../core/config/app_config.dart';
import '../../../core/platform/device_info.dart';
import '../data/auth_repository.dart';
import '../domain/device.dart';
import '../domain/user_profile.dart';
import 'scope_storage.dart';

final sessionProvider = AsyncNotifierProvider<SessionController, SessionState>(
  SessionController.new,
);

/// 换服务器地址前先确认新地址真的能应答。
/// 一次网络抖动就清令牌换地址，会把还能用的账号直接踢下线。
final serverReachabilityProbeProvider = Provider<Future<bool> Function(String)>(
  (ref) {
    return (baseUrl) async {
      final client = ApiClient(baseUrl: baseUrl);
      try {
        await client.getJson(
          // /api/health 是服务端"仅本机"接口，走 Funnel/反代会被 404，
          // 必须用公开的 v1 健康端点，否则换服务器地址永远判失败。
          '/api/v1/health',
          authenticated: false,
          connectTimeout: const Duration(seconds: 4),
          receiveTimeout: const Duration(seconds: 4),
          retryOnUnreachable: false,
        );
        return true;
      } catch (_) {
        return false;
      } finally {
        client.close();
      }
    };
  },
);

/// 回前台时先用短超时探一下当前服务器，再决定要不要发正常业务请求。
/// 这样手机刚解锁、隧道还没恢复时，不会把一次普通抖动直接升级成超时提示。
final serverOnlineProbeProvider = Provider<Future<bool> Function()>((ref) {
  return () async {
    final baseUrl = ref.read(serverUrlProvider);
    if (baseUrl.trim().isEmpty) return false;
    final client = ApiClient(baseUrl: baseUrl);
    try {
      await client.getJson(
        // 同上：公网可达的是 /api/v1/health。
        '/api/v1/health',
        authenticated: false,
        // Funnel 中继偶尔抖一下，2 秒太紧，会把正常网络判成离线。
        connectTimeout: const Duration(seconds: 4),
        receiveTimeout: const Duration(seconds: 4),
        retryOnUnreachable: false,
      );
      return true;
    } on ApiFailure catch (failure) {
      // 服务器给了明确 HTTP 应答（哪怕 404）就说明链路是通的，
      // 只有真正连不上/超时才判定离线。
      return failure.statusCode != null;
    } catch (_) {
      return false;
    } finally {
      client.close();
    }
  };
});

class SessionState {
  const SessionState.signedOut({this.notice})
    : signedIn = false,
      user = null,
      device = null,
      family = null,
      offline = false;

  const SessionState.signedIn(
    UserProfile this.user, {
    this.device,
    this.family,
    this.offline = false,
    this.notice,
  }) : signedIn = true;

  final bool signedIn;
  final UserProfile? user;
  final Device? device;
  final FamilyInfo? family;
  final bool offline;
  final String? notice;
}

class SessionController extends AsyncNotifier<SessionState> {
  int _generation = 0;

  @override
  FutureOr<SessionState> build() {
    ref.keepAlive();
    final store = ref.watch(tokenStoreProvider);
    final token = store.cachedToken;
    if (token == null || token.isEmpty) {
      return const SessionState.signedOut();
    }
    final generation = ++_generation;
    unawaited(_revalidateSession(store, generation));
    return _cachedSession(store);
  }

  SessionState _cachedSession(TokenStore store) {
    final user = _cachedUser(store);
    return SessionState.signedIn(
      user,
      device: Device(
        id: '',
        label: store.cachedLabel ?? user.displayName,
        platform: store.cachedPlatform ?? platformName(),
        role: user.role,
      ),
      family: _cachedFamily(store),
    );
  }

  Future<void> _revalidateSession(TokenStore store, int generation) async {
    final lease = store.sessionLease;
    try {
      final snapshot = await _meWithServerFallback();
      if (!ref.mounted ||
          generation != _generation ||
          !lease.sharesCredential(store.sessionLease) ||
          (store.cachedToken ?? '').isEmpty) {
        return;
      }
      state = AsyncData(
        SessionState.signedIn(
          snapshot.user,
          device: snapshot.device,
          family: snapshot.family,
        ),
      );
      await _remember(snapshot.user, snapshot.family, expectedLease: lease);
      ref.read(sessionLeaseProvider.notifier).refresh();
    } on ApiFailure catch (failure) {
      if (!ref.mounted || generation != _generation) return;
      if (failure.isUnauthorized) {
        // 新登录可能已经开始排队写安全存储，但 sessionLeaseProvider 还没刷新。
        // 直接看 TokenStore 的当前 epoch，旧会话迟到的 401 不能清掉新登录。
        final currentLease = ref.read(tokenStoreProvider).sessionLease;
        if (!lease.sharesCredential(currentLease)) return;
        try {
          await store.clearToken();
        } on TokenClearFailure catch (clearFailure) {
          debugPrint('[session] 清理失效令牌失败: ${clearFailure.message}');
        }
        ref.read(sessionLeaseProvider.notifier).refresh();
        state = const AsyncData(SessionState.signedOut(notice: '登录已失效，请重新登录'));
        return;
      }
      // 换地址时会把令牌丢掉；本地已经没有凭证，就别再显示“离线已登录”。
      if ((store.cachedToken ?? '').isEmpty) {
        ref.read(sessionLeaseProvider.notifier).refresh();
        state = const AsyncData(
          SessionState.signedOut(notice: '服务器地址已失效，请重新登录'),
        );
        return;
      }
      final current = state.value;
      if (current?.signedIn == true && current?.user != null) {
        state = AsyncData(
          SessionState.signedIn(
            current!.user!,
            device: current.device,
            family: current.family,
            offline: true,
            notice: failure.message,
          ),
        );
      }
    } catch (_) {
      if (!ref.mounted || generation != _generation) return;
      final current = state.value;
      if (current?.signedIn == true && current?.user != null) {
        state = AsyncData(
          SessionState.signedIn(
            current!.user!,
            device: current.device,
            family: current.family,
            offline: true,
            notice: '连不上服务器，已显示本地缓存',
          ),
        );
      }
    }
  }

  /// 缓存的服务器地址可能因换网络或换域名失效；失败时回退到构建内置地址。
  Future<AuthSnapshot> _meWithServerFallback() async {
    final repository = ref.read(authRepositoryProvider);
    try {
      return await repository.me();
    } on ApiFailure catch (failure) {
      if (failure.isUnauthorized) rethrow;
      // 只有“这个地址连不上”才换地址；5xx、解析失败、限流都不该把
      // 旧服务器签发的 Bearer 令牌发到另一个域名。
      if (!failure.isUnreachable) rethrow;
      final fallback = ApiClient.normalizeBaseUrl(AppConfig.defaultBaseUrl);
      final current = ApiClient.normalizeBaseUrl(ref.read(serverUrlProvider));
      if (fallback.isEmpty || fallback == current) rethrow;
      // 只有新地址真的应答才切换；否则保持离线登录态，等下次再试。
      final reachable = await ref.read(serverReachabilityProbeProvider)(
        fallback,
      );
      if (!reachable) rethrow;
      // 换服务器前先丢掉旧令牌：凭据不跨域名携带，重试若失败就正常走重新登录。
      try {
        await ref.read(tokenStoreProvider).clearToken();
      } on TokenClearFailure catch (clearFailure) {
        debugPrint('[session] 切换服务器前清理令牌失败: ${clearFailure.message}');
        rethrow;
      }
      await ref.read(serverUrlProvider.notifier).save(fallback);
      // 不在新地址重试：令牌已经丢弃，带过去只会是 401。
      rethrow;
    }
  }

  void setConnectivityNotice(String message) {
    final current = state.value;
    if (current?.signedIn != true || current?.user == null) return;
    if (current!.offline && current.notice == message) return;
    state = AsyncData(
      SessionState.signedIn(
        current.user!,
        device: current.device,
        family: current.family,
        offline: true,
        notice: message,
      ),
    );
  }

  void clearConnectivityNotice() {
    final current = state.value;
    if (current?.signedIn != true || current?.user == null) return;
    if (!current!.offline) return;
    state = AsyncData(
      SessionState.signedIn(
        current.user!,
        device: current.device,
        family: current.family,
      ),
    );
  }

  UserProfile _cachedUser(TokenStore store) {
    final raw = store.cachedUserJson;
    if (raw != null && raw.isNotEmpty) {
      try {
        return UserProfile.fromJson(
          Map<String, dynamic>.from(jsonDecode(raw) as Map),
        );
      } catch (_) {
        // 旧版本没有缓存账号资料，退回设备名。
      }
    }
    return UserProfile(
      id: '',
      username: '',
      displayName: store.cachedLabel ?? defaultDeviceLabel(),
      avatar: '',
      role: 'owner',
      familyId: '',
      familyName: 'LifeOS 家庭',
    );
  }

  FamilyInfo? _cachedFamily(TokenStore store) {
    final raw = store.cachedFamilyJson;
    if (raw == null || raw.isEmpty) return null;
    try {
      return FamilyInfo.fromJson(
        Map<String, dynamic>.from(jsonDecode(raw) as Map),
      );
    } catch (_) {
      return null;
    }
  }

  /// 返回 null 表示成功，否则是给界面展示的错误文案。
  Future<String?> login({
    required String baseUrl,
    required String username,
    required String password,
    required String deviceName,
  }) async {
    try {
      final result = await ref
          .read(authRepositoryProvider)
          .login(
            baseUrl: baseUrl,
            username: username,
            password: password,
            deviceName: deviceName,
            platform: platformName(),
          );
      await _applySession(result);
      return null;
    } on ApiFailure catch (failure) {
      return failure.message;
    } catch (_) {
      return '登录失败，请稍后再试';
    }
  }

  Future<String?> register({
    required String baseUrl,
    required String username,
    required String password,
    required String displayName,
    required String inviteCode,
    required String deviceName,
  }) async {
    try {
      final result = await ref
          .read(authRepositoryProvider)
          .register(
            baseUrl: baseUrl,
            username: username,
            password: password,
            displayName: displayName,
            inviteCode: inviteCode,
            deviceName: deviceName,
            platform: platformName(),
          );
      await _applySession(result);
      return null;
    } on ApiFailure catch (failure) {
      return failure.message;
    } catch (_) {
      return '注册失败，请稍后再试';
    }
  }

  Future<void> _applySession(SessionResult result) async {
    _generation++;
    state = AsyncData(await _storeSession(result));
  }

  Future<SessionState> _storeSession(SessionResult result) async {
    final store = ref.read(tokenStoreProvider);
    await store.saveSession(
      token: result.token,
      serverUrl: result.baseUrl,
      label: result.device.label,
      platform: result.device.platform,
      userJson: jsonEncode(result.user.toJson()),
      familyJson: result.family == null
          ? null
          : jsonEncode(result.family!.toJson()),
    );
    ref.read(sessionLeaseProvider.notifier).refresh();
    ref.read(serverUrlProvider.notifier).applyLoaded(result.baseUrl);
    return SessionState.signedIn(
      result.user,
      device: result.device,
      family: result.family,
    );
  }

  Future<bool> _remember(
    UserProfile user,
    FamilyInfo? family, {
    SessionLease? expectedLease,
  }) async {
    final store = ref.read(tokenStoreProvider);
    final userJson = jsonEncode(user.toJson());
    final familyJson = family == null ? null : jsonEncode(family.toJson());
    if (expectedLease != null) {
      return store.saveUserJsonIfLease(
        expectedLease,
        userJson,
        familyJson: familyJson,
      );
    }
    await store.saveUserJson(userJson, familyJson: familyJson);
    return true;
  }

  Future<String?> updateProfile({String? displayName, String? avatar}) async {
    final before = state.value;
    if (before == null || !before.signedIn || before.user == null) {
      return '登录状态已变化，请重新登录';
    }
    final userId = before.user!.id;
    final generation = _generation;
    final store = ref.read(tokenStoreProvider);
    final lease = ref.read(sessionLeaseProvider);
    if (!lease.hasResolvedIdentity) return '登录状态已变化，请重新登录';
    try {
      final user = await ref
          .read(authRepositoryProvider)
          .updateProfile(displayName: displayName, avatar: avatar);
      if (!ref.mounted || generation != _generation) return null;
      final current = state.value;
      if (current == null ||
          !current.signedIn ||
          current.user?.id != userId ||
          !lease.sameSession(store.sessionLease) ||
          user.id != userId) {
        // 请求在途时已经切号，旧响应直接丢弃。
        return null;
      }
      state = AsyncData(
        SessionState.signedIn(
          user,
          device: current.device,
          family: current.family,
          offline: current.offline,
          notice: current.notice,
        ),
      );
      await _remember(user, current.family, expectedLease: lease);
      return null;
    } on ApiFailure catch (failure) {
      return failure.message;
    } catch (_) {
      return '资料更新失败，请稍后再试';
    }
  }

  /// 返回 null 表示退出成功；返回文字表示本地凭证删不掉，界面要提示。
  Future<String?> signOut() async {
    _generation++;
    final current = state.value;
    final lease = ref.read(sessionLeaseProvider);
    if (current != null && current.signedIn) {
      try {
        await ref.read(authRepositoryProvider).revoke();
      } catch (_) {
        // 离线或令牌已失效时，本地退出优先。
      }
    }
    String? localError;
    try {
      await ref.read(tokenStoreProvider).clearToken();
    } on TokenClearFailure catch (failure) {
      // 磁盘上的令牌没删掉：保持已登录，免得冷启动又“自动登录”。
      if (!failure.credentialsCleared) return failure.message;
      localError = failure.message;
    }
    try {
      await clearAccountLocalData(lease.scope);
    } on AccountLocalDataClearFailure catch (failure) {
      localError = failure.message;
    }
    ref.read(sessionLeaseProvider.notifier).refresh();
    state = const AsyncData(SessionState.signedOut());
    return localError;
  }

  Future<void>? _unauthorizedCleanup;

  /// 401 的统一入口：多个请求同时失败时只清理一次登录态。
  Future<void> handleUnauthorized({
    required int failedEpoch,
    required String failedTokenHash,
  }) {
    // 保存新会话时 TokenStore 会先推进 epoch。这里读 TokenStore 而不是
    // 只读 provider，可以覆盖“新登录已开始、provider 尚未刷新”的窗口。
    final current = ref.read(tokenStoreProvider).sessionLease;
    // 旧账号请求迟到的 401 不能清掉新账号的登录态。
    if (current.epoch != failedEpoch || current.tokenHash != failedTokenHash) {
      return Future<void>.value();
    }
    _generation++;
    final generation = _generation;
    final session = state.value;
    if (session != null && !session.signedIn) return Future<void>.value();
    return _unauthorizedCleanup ??= _cleanupUnauthorized(current, generation)
        .whenComplete(() {
          _unauthorizedCleanup = null;
        });
  }

  Future<void> _cleanupUnauthorized(SessionLease lease, int generation) async {
    try {
      await ref.read(tokenStoreProvider).clearToken();
    } on TokenClearFailure catch (failure) {
      // 服务端已经拒绝这个令牌，内存里照样登出；残留的旧令牌下次会被 401 再清一次。
      debugPrint('[session] 清理令牌失败: ${failure.message}');
    }
    if (!ref.mounted || generation != _generation) return;
    final current = ref.read(sessionLeaseProvider);
    if (current.tokenHash != null && current.tokenHash != lease.tokenHash) {
      return;
    }
    try {
      await clearAccountLocalData(lease.scope);
    } on AccountLocalDataClearFailure catch (failure) {
      debugPrint('[session] 清理本地账号数据失败: ${failure.message}');
    }
    if (!ref.mounted || generation != _generation) return;
    ref.read(sessionLeaseProvider.notifier).refresh();
    state = const AsyncData(SessionState.signedOut(notice: '登录已失效，请重新登录'));
  }
}

/// 各 provider 处理 `ApiFailure` 时统一调用这里，不要各自再写一遍 401 分支。
Future<void> reportUnauthorized(Ref ref, ApiFailure failure) async {
  if (!failure.isUnauthorized) return;
  final epoch = failure.sessionEpoch;
  final tokenHash = failure.sessionTokenHash;
  if (epoch == null || tokenHash == null) return;
  await ref
      .read(sessionProvider.notifier)
      .handleUnauthorized(failedEpoch: epoch, failedTokenHash: tokenHash);
}
