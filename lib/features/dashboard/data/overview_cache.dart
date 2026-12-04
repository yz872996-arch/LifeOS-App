import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/auth/token_store.dart';
import '../domain/overview.dart';

/// SharedPreferences 在 main 中只初始化一次，缓存读取因此可以走同步路径。
final sharedPreferencesProvider = Provider<SharedPreferences?>((ref) => null);

/// 系统安全存储（Keychain / Keystore）。生产环境由 main 注入，
/// 概览快照不再明文落在 SharedPreferences。
final overviewCacheSecureStoreProvider = Provider<SecureKeyValueStore?>(
  (ref) => null,
);

class OverviewCacheSeed {
  const OverviewCacheSeed({this.scope, this.blob});

  final String? scope;
  final String? blob;
}

/// 冷启动前由 main 预读当前账号的密文，首帧才能同步解出缓存。
final overviewCacheSeedProvider = Provider<OverviewCacheSeed>(
  (ref) => const OverviewCacheSeed(),
);

final overviewCacheProvider = Provider<OverviewCache>(
  (ref) {
    final seed = ref.watch(overviewCacheSeedProvider);
    return OverviewCache(
      ref.watch(sharedPreferencesProvider),
      secure: ref.watch(overviewCacheSecureStoreProvider),
      initialScope: seed.scope,
      initialBlob: seed.blob,
    );
  },
);

/// 本地概览快照。key 必须带账号作用域，避免换账号或换服务器后串数据。
class OverviewCache {
  OverviewCache(
    this._prefs, {
    SecureKeyValueStore? secure,
    String? initialScope,
    String? initialBlob,
    // ignore: prefer_initializing_formals
  }) : _secure = secure {
    if (initialScope != null &&
        initialBlob != null &&
        initialBlob.isNotEmpty) {
      _blobs[initialScope] = initialBlob;
    }
  }

  /// v3 走系统安全存储；v2 是旧的明文 prefs 前缀，只用于迁移清理。
  static const storagePrefix = 'lifeos.overview.cache.v3';
  static const legacyStoragePrefix = 'lifeos.overview.cache.v2';
  static const _maxEntries = 16;
  static const _maxAge = Duration(days: 31);

  final SharedPreferences? _prefs;
  final SecureKeyValueStore? _secure;
  final Map<String, String> _blobs = {};

  static String keyFor(String scope) =>
      '$storagePrefix.${Uri.encodeComponent(scope)}';

  static String legacyKeyFor(String scope) =>
      '$legacyStoragePrefix.${Uri.encodeComponent(scope)}';

  /// 把旧版明文缓存搬进系统安全存储，成功后删除 prefs 里的原文。
  static Future<void> migrateLegacy(
    SharedPreferences prefs,
    SecureKeyValueStore secure,
  ) async {
    final legacyKeys = prefs
        .getKeys()
        .where((key) => key.startsWith('$legacyStoragePrefix.'))
        .toList(growable: false);
    for (final key in legacyKeys) {
      final raw = prefs.getString(key);
      if (raw == null || raw.isEmpty) {
        await prefs.remove(key);
        continue;
      }
      final scope = Uri.decodeComponent(
        key.substring(legacyStoragePrefix.length + 1),
      );
      try {
        await secure.write(keyFor(scope), raw);
        await prefs.remove(key);
      } catch (_) {
        // 安全存储暂不可用时保留旧数据，下次启动再迁移。
      }
    }
  }

  static String slotFor(DateTime? day) {
    if (day == null) return 'today';
    final local = day.toLocal();
    return '${local.year.toString().padLeft(4, '0')}-'
        '${local.month.toString().padLeft(2, '0')}-'
        '${local.day.toString().padLeft(2, '0')}';
  }

  /// 生产环境由 main 注入 SharedPreferences，首帧可直接同步拿到缓存。
  Overview? readNow({required String scope, DateTime? day}) {
    // 注入安全存储后只认内存镜像，绝不再回读 prefs 明文。
    final raw =
        _blobs[scope] ??
        (_secure == null ? _prefs?.getString(keyFor(scope)) : null);
    if (raw != null) _blobs[scope] = raw;
    return _decode(raw, day);
  }

  /// 缓存条目写入时刻（同步）。用于离线时告诉用户"这是几点的快照"。
  DateTime? readFetchedAtNow({required String scope, DateTime? day}) {
    final raw =
        _blobs[scope] ??
        (_secure == null ? _prefs?.getString(keyFor(scope)) : null);
    if (raw != null) _blobs[scope] = raw;
    return _decodeEntryTime(raw, day);
  }

  /// 测试或尚未注入实例时走异步兜底。
  Future<Overview?> read({required String scope, DateTime? day}) async {
    final immediate = readNow(scope: scope, day: day);
    if (immediate != null) return immediate;
    final raw = await _readRaw(scope);
    return _decode(raw, day);
  }

  Future<String?> _readRaw(String scope) async {
    final cached = _blobs[scope];
    if (cached != null) return cached;
    String? raw;
    final secure = _secure;
    if (secure != null) {
      try {
        raw = await secure.read(keyFor(scope));
      } catch (_) {
        raw = null;
      }
    } else {
      final prefs = _prefs ?? await SharedPreferences.getInstance();
      raw = prefs.getString(keyFor(scope));
    }
    if (raw != null && raw.isNotEmpty) _blobs[scope] = raw;
    return raw;
  }

  Future<void> write({
    required String scope,
    DateTime? day,
    required Map<String, dynamic> payload,
    DateTime? fetchedAt,
  }) async {
    final entries = <String, dynamic>{};
    try {
      final raw = await _readRaw(scope);
      final decoded = raw == null || raw.isEmpty ? null : jsonDecode(raw);
      if (decoded is Map) {
        entries.addAll(Map<String, dynamic>.from(decoded));
      }
    } catch (_) {
      // 旧缓存损坏时直接重建。
    }
    entries[slotFor(day)] = {
      'at': (fetchedAt ?? DateTime.now()).toUtc().toIso8601String(),
      'payload': payload,
    };
    final pruned = _prune(entries);
    final blob = jsonEncode(pruned);
    _blobs[scope] = blob;
    try {
      final secure = _secure;
      if (secure != null) {
        await secure.write(keyFor(scope), blob);
      } else {
        final prefs = _prefs ?? await SharedPreferences.getInstance();
        await prefs.setString(keyFor(scope), blob);
      }
    } catch (_) {
      // 缓存失败不能影响真实数据展示。
    }
  }

  Future<void> clearScope(String scope) async {
    _blobs.remove(scope);
    try {
      final secure = _secure;
      if (secure != null) {
        await secure.delete(keyFor(scope));
      }
      final prefs = _prefs ?? await SharedPreferences.getInstance();
      await prefs.remove(keyFor(scope));
      await prefs.remove(legacyKeyFor(scope));
    } catch (_) {
      // 退出登录时清缓存失败不应阻塞退出。
    }
  }

  Overview? _decode(String? raw, DateTime? requestedDay) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final entry = decoded[slotFor(requestedDay)];
      if (entry is! Map) return null;
      final fetchedAt = DateTime.tryParse((entry['at'] ?? '').toString())
          ?.toLocal();
      if (fetchedAt == null) return null;
      if (!_isFresh(fetchedAt)) return null;
      final payload = entry['payload'];
      if (payload is! Map) return null;
      final overview = Overview.fromJson(Map<String, dynamic>.from(payload));
      final now = DateTime.now();
      final expected = requestedDay ?? now;
      if (!_sameDay(overview.date, expected)) return null;
      return overview;
    } catch (_) {
      return null;
    }
  }

  DateTime? _decodeEntryTime(String? raw, DateTime? requestedDay) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final entry = decoded[slotFor(requestedDay)];
      if (entry is! Map) return null;
      final fetchedAt = DateTime.tryParse((entry['at'] ?? '').toString())
          ?.toLocal();
      if (fetchedAt == null || !_isFresh(fetchedAt)) return null;
      return fetchedAt;
    } catch (_) {
      return null;
    }
  }

  /// 超过 31 天的快照和明显来自未来的时间戳都不算数，
  /// 免得离线横幅把一个月前的写入时刻当成"刚才同步过"。
  bool _isFresh(DateTime at) {
    final now = DateTime.now();
    if (at.isAfter(now.add(const Duration(minutes: 1)))) return false;
    return now.difference(at) <= _maxAge;
  }

  Map<String, dynamic> _prune(Map<String, dynamic> entries) {
    if (entries.length <= _maxEntries) return entries;
    final ordered = entries.entries.toList()
      ..sort((a, b) => _entryTime(b.value).compareTo(_entryTime(a.value)));
    return Map<String, dynamic>.fromEntries(ordered.take(_maxEntries));
  }

  DateTime _entryTime(dynamic entry) {
    if (entry is Map) {
      final parsed = DateTime.tryParse((entry['at'] ?? '').toString());
      if (parsed != null) return parsed;
    }
    return DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
  }

  bool _sameDay(DateTime a, DateTime b) {
    final localA = a.toLocal();
    final localB = b.toLocal();
    return localA.year == localB.year &&
        localA.month == localB.month &&
        localA.day == localB.day;
  }
}
