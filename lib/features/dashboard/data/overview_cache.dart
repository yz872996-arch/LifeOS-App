import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../domain/overview.dart';

/// SharedPreferences 在 main 中只初始化一次，缓存读取因此可以走同步路径。
final sharedPreferencesProvider = Provider<SharedPreferences?>((ref) => null);

final overviewCacheProvider = Provider<OverviewCache>(
  (ref) => OverviewCache(ref.watch(sharedPreferencesProvider)),
);

/// 本地概览快照。key 必须带账号作用域，避免换账号或换服务器后串数据。
class OverviewCache {
  OverviewCache(this._prefs);

  static const storagePrefix = 'lifeos.overview.cache.v2';
  static const _maxEntries = 16;
  static const _maxAge = Duration(days: 31);

  final SharedPreferences? _prefs;

  static String keyFor(String scope) =>
      '$storagePrefix.${Uri.encodeComponent(scope)}';

  static String slotFor(DateTime? day) {
    if (day == null) return 'today';
    final local = day.toLocal();
    return '${local.year.toString().padLeft(4, '0')}-'
        '${local.month.toString().padLeft(2, '0')}-'
        '${local.day.toString().padLeft(2, '0')}';
  }

  /// 生产环境由 main 注入 SharedPreferences，首帧可直接同步拿到缓存。
  Overview? readNow({required String scope, DateTime? day}) {
    final prefs = _prefs;
    if (prefs == null) return null;
    return _decode(prefs.getString(keyFor(scope)), day);
  }

  /// 缓存条目写入时刻（同步）。用于离线时告诉用户"这是几点的快照"。
  DateTime? readFetchedAtNow({required String scope, DateTime? day}) {
    final prefs = _prefs;
    if (prefs == null) return null;
    return _decodeEntryTime(prefs.getString(keyFor(scope)), day);
  }

  /// 测试或尚未注入实例时走异步兜底。
  Future<Overview?> read({required String scope, DateTime? day}) async {
    final immediate = readNow(scope: scope, day: day);
    if (immediate != null) return immediate;
    final prefs = _prefs ?? await SharedPreferences.getInstance();
    return _decode(prefs.getString(keyFor(scope)), day);
  }

  Future<void> write({
    required String scope,
    DateTime? day,
    required Map<String, dynamic> payload,
    DateTime? fetchedAt,
  }) async {
    final prefs = _prefs ?? await SharedPreferences.getInstance();
    final entries = <String, dynamic>{};
    try {
      final raw = prefs.getString(keyFor(scope));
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
    try {
      await prefs.setString(keyFor(scope), jsonEncode(pruned));
    } catch (_) {
      // 缓存失败不能影响真实数据展示。
    }
  }

  Future<void> clearScope(String scope) async {
    final prefs = _prefs ?? await SharedPreferences.getInstance();
    try {
      await prefs.remove(keyFor(scope));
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
      final now = DateTime.now();
      if (now.difference(fetchedAt) > _maxAge ||
          fetchedAt.isAfter(now.add(const Duration(minutes: 1)))) {
        return null;
      }
      final payload = entry['payload'];
      if (payload is! Map) return null;
      final overview = Overview.fromJson(Map<String, dynamic>.from(payload));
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
      return DateTime.tryParse((entry['at'] ?? '').toString())?.toLocal();
    } catch (_) {
      return null;
    }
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
