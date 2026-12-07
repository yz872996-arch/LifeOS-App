import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'session_lease.dart';

final tokenStoreProvider = Provider<TokenStore>(
  (ref) => TokenStore(MemorySecureKeyValueStore()),
);

final sessionLeaseProvider =
    NotifierProvider<SessionLeaseController, SessionLease>(
      SessionLeaseController.new,
    );

final accountScopeProvider = Provider<String>(
  (ref) => ref.watch(sessionLeaseProvider).scope,
);

class SessionLeaseController extends Notifier<SessionLease> {
  @override
  SessionLease build() => ref.read(tokenStoreProvider).sessionLease;

  void refresh() {
    state = ref.read(tokenStoreProvider).sessionLease;
  }
}

abstract interface class SecureKeyValueStore {
  Future<String?> read(String key);

  Future<void> write(String key, String value);

  Future<void> delete(String key);
}

/// 落盘令牌删不掉时抛出，避免“界面已退出、冷启动又登回来”。
class TokenClearFailure implements Exception {
  const TokenClearFailure(this.message, {this.credentialsCleared = false});

  final String message;
  final bool credentialsCleared;

  @override
  String toString() => message;
}

class FlutterSecureKeyValueStore implements SecureKeyValueStore {
  const FlutterSecureKeyValueStore(this._storage);

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

class MemorySecureKeyValueStore implements SecureKeyValueStore {
  final Map<String, String> _values = {};

  @override
  Future<String?> read(String key) async => _values[key];

  @override
  Future<void> write(String key, String value) async {
    _values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    _values.remove(key);
  }
}

/// 设备令牌与服务器地址都放系统安全存储，不写 SharedPreferences。
class TokenStore {
  TokenStore(this._storage);

  static const _tokenKey = 'lifeos.device_token';
  static const _serverKey = 'lifeos.server_url';
  static const _labelKey = 'lifeos.device_label';
  static const _platformKey = 'lifeos.platform';
  static const _userKey = 'lifeos.user_profile';
  static const _familyKey = 'lifeos.family_profile';

  final SecureKeyValueStore _storage;

  String? _token;
  String? _serverUrl;
  String? _label;
  String? _platform;
  String? _userJson;
  String? _familyJson;
  int _epoch = 0;
  Future<void> _mutation = Future<void>.value();

  String? get cachedToken => _token;
  String? get cachedServerUrl => _serverUrl;
  String? get cachedLabel => _label;
  String? get cachedPlatform => _platform;
  String? get cachedUserJson => _userJson;
  String? get cachedFamilyJson => _familyJson;
  int get sessionEpoch => _epoch;

  String? get tokenHash {
    final token = _token?.trim();
    if (token == null || token.isEmpty) return null;
    return sha256.convert(utf8.encode(token)).toString().substring(0, 16);
  }

  String? get cachedUserId {
    final raw = _userJson;
    if (raw == null || raw.isEmpty) return null;
    try {
      final value = jsonDecode(raw);
      if (value is Map) {
        final id = value['id']?.toString().trim();
        if (id != null && id.isNotEmpty) return id;
      }
    } catch (_) {
      // 损坏时由 dataScope 使用令牌指纹隔离，不能退化成设备名。
    }
    return null;
  }

  /// 业务缓存必须带这个作用域，避免切换账号或服务器后串数据。
  String get dataScope {
    final server = _serverUrl?.trim().isNotEmpty == true
        ? _serverUrl!.trim()
        : 'local';
    final user = cachedUserId;
    if (user != null && user.isNotEmpty) return '$server|$user';
    final token = _token?.trim();
    if (token != null && token.isNotEmpty) {
      // 有令牌但用户 ID 损坏时绝不能退化成设备名，否则两个同标签账号
      // 可能命中同一个缓存桶。用令牌指纹开一个隔离桶，等 /auth/me
      // 返回确定用户 ID 后再切回正式作用域。
      return '$server|unresolved:${tokenHash!}';
    }
    return '$server|anonymous';
  }

  SessionLease get sessionLease {
    final server = _serverUrl?.trim().isNotEmpty == true
        ? _serverUrl!.trim()
        : 'local';
    return SessionLease(
      epoch: _epoch,
      scope: dataScope,
      serverUrl: server,
      signedIn: _token?.isNotEmpty == true,
      userId: cachedUserId,
      tokenHash: tokenHash,
    );
  }

  /// 启动时读一次，之后请求同步取内存值。
  Future<void> init() async {
    _token = await _read(_tokenKey);
    _serverUrl = await _read(_serverKey);
    _label = await _read(_labelKey);
    _platform = await _read(_platformKey);
    _userJson = await _read(_userKey);
    _familyJson = await _read(_familyKey);
  }

  Future<void> saveSession({
    required String token,
    required String serverUrl,
    required String label,
    required String platform,
    String? userJson,
    String? familyJson,
  }) {
    // 登录动作一发起就先推进 epoch；即使安全存储还在排队，旧会话迟到的
    // 401 也已经不能把这个新登录当成“当前凭证”清掉。
    _epoch++;
    return _serialized(() async {
      final previous = _SessionSnapshot(
        token: _token,
        serverUrl: _serverUrl,
        label: _label,
        platform: _platform,
        userJson: _userJson,
        familyJson: _familyJson,
      );
      try {
        await _storage.write(_tokenKey, token);
        await _storage.write(_serverKey, serverUrl);
        await _storage.write(_labelKey, label);
        await _storage.write(_platformKey, platform);
        await _replace(_userKey, userJson);
        await _replace(_familyKey, familyJson);
      } catch (error) {
        await _restore(previous);
        debugPrint('[token_store] 保存会话失败，已回滚内存状态: $error');
        rethrow;
      }
      _apply(
        previous.copyWith(
          token: token,
          serverUrl: serverUrl,
          label: label,
          platform: platform,
          userJson: userJson,
          familyJson: familyJson,
        ),
      );
    });
  }

  Future<void> saveUserJson(String userJson, {String? familyJson}) {
    return _serialized(() => _saveUserJson(userJson, familyJson: familyJson));
  }

  Future<void> _saveUserJson(String userJson, {String? familyJson}) async {
    final previousScope = dataScope;
    _userJson = userJson;
    _familyJson = familyJson;
    await _write(_userKey, userJson);
    if (familyJson != null) {
      await _write(_familyKey, familyJson);
    }
    if (dataScope != previousScope) _epoch++;
  }

  /// 只有凭证租约仍与发起请求时一致，才允许写入用户资料，避免旧账号响应
  /// 覆盖新账号会话。
  Future<bool> saveUserJsonIfLease(
    SessionLease expected,
    String userJson, {
    String? familyJson,
  }) {
    return _serialized(() async {
      if (!expected.sharesCredential(sessionLease)) return false;
      await _saveUserJson(userJson, familyJson: familyJson);
      return true;
    });
  }

  Future<void> saveServerUrl(String url) {
    return _serialized(() async {
      final changed = _serverUrl != url;
      _serverUrl = url;
      await _write(_serverKey, url);
      if (changed) _epoch++;
    });
  }

  Future<void> clearToken() {
    return _serialized(_clearToken);
  }

  Future<void> _clearToken() async {
    const keys = [_tokenKey, _labelKey, _platformKey, _userKey, _familyKey];
    for (final key in keys) {
      await _delete(key);
    }
    // 删除失败在 _delete 里只打日志；这里逐项回读，不能只检查 token。
    String? tokenLeftover;
    var otherLeftovers = 0;
    for (final key in keys) {
      try {
        final value = await _storage.read(key);
        if (value == null || value.isEmpty) continue;
        if (key == _tokenKey) {
          tokenLeftover = value;
        } else {
          otherLeftovers++;
        }
      } catch (error) {
        debugPrint('[token_store] 校验删除结果失败: $error');
        if (key == _tokenKey) {
          tokenLeftover = 'unreadable';
        } else {
          otherLeftovers++;
        }
      }
    }
    if (tokenLeftover != null) {
      throw const TokenClearFailure('本机登录凭证没能删除，请重启 App 后再退出');
    }
    _token = null;
    _label = null;
    _platform = null;
    _userJson = null;
    _familyJson = null;
    _epoch++;
    if (otherLeftovers > 0) {
      throw const TokenClearFailure(
        '登录凭证已清除，但账号资料没能完全删除，请重启 App 后再试',
        credentialsCleared: true,
      );
    }
  }

  Future<T> _serialized<T>(Future<T> Function() action) {
    final completer = Completer<T>();
    _mutation = _mutation.then((_) async {
      try {
        completer.complete(await action());
      } catch (error, stackTrace) {
        completer.completeError(error, stackTrace);
      }
    });
    return completer.future;
  }

  Future<String?> _read(String key) async {
    try {
      return await _storage.read(key);
    } catch (error) {
      debugPrint('[token_store] 读取 $key 失败: $error');
      return null;
    }
  }

  Future<void> _write(String key, String value) async {
    try {
      await _storage.write(key, value);
    } catch (error) {
      debugPrint('[token_store] 写入 $key 失败: $error');
    }
  }

  Future<void> _delete(String key) async {
    try {
      await _storage.delete(key);
    } catch (error) {
      debugPrint('[token_store] 删除 $key 失败: $error');
    }
  }

  Future<void> _replace(String key, String? value) {
    return value == null ? _storage.delete(key) : _storage.write(key, value);
  }

  void _apply(_SessionSnapshot value) {
    _token = value.token;
    _serverUrl = value.serverUrl;
    _label = value.label;
    _platform = value.platform;
    _userJson = value.userJson;
    _familyJson = value.familyJson;
  }

  Future<void> _restore(_SessionSnapshot value) async {
    _apply(value);
    try {
      await _replace(_tokenKey, value.token);
      await _replace(_serverKey, value.serverUrl);
      await _replace(_labelKey, value.label);
      await _replace(_platformKey, value.platform);
      await _replace(_userKey, value.userJson);
      await _replace(_familyKey, value.familyJson);
    } catch (error) {
      debugPrint('[token_store] 回滚安全存储失败: $error');
    }
  }
}

@immutable
class _SessionSnapshot {
  const _SessionSnapshot({
    required this.token,
    required this.serverUrl,
    required this.label,
    required this.platform,
    required this.userJson,
    required this.familyJson,
  });

  final String? token;
  final String? serverUrl;
  final String? label;
  final String? platform;
  final String? userJson;
  final String? familyJson;

  _SessionSnapshot copyWith({
    String? token,
    String? serverUrl,
    String? label,
    String? platform,
    String? userJson,
    String? familyJson,
  }) {
    return _SessionSnapshot(
      token: token,
      serverUrl: serverUrl,
      label: label,
      platform: platform,
      userJson: userJson,
      familyJson: familyJson,
    );
  }
}
