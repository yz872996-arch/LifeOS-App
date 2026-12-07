import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/auth/token_store.dart';
import '../../../core/platform/phone_health.dart';
import '../../auth/data/auth_repository.dart';

final phoneHealthBridgeProvider = Provider<PhoneHealthBridge>(
  (ref) => const PhoneHealthBridge(),
);

final phoneHealthRepositoryProvider = Provider<PhoneHealthRepository>(
  (ref) => PhoneHealthRepository(ref),
);

class PhoneHealthRepository {
  PhoneHealthRepository(this._ref);

  static const _syncPrefix = 'lifeos.phone_health.synced.v3.';
  static const _legacySyncPrefix = 'lifeos.phone_health.synced.v2.';

  /// 退出登录时按作用域清理存储要用同一份前缀。
  static String syncPrefixFor(String scope) =>
      '$_syncPrefix${Uri.encodeComponent(scope)}.';

  static String legacySyncPrefixFor(String scope) =>
      '$_legacySyncPrefix${Uri.encodeComponent(scope)}.';

  final Ref _ref;

  PhoneHealthBridge get _bridge => _ref.read(phoneHealthBridgeProvider);

  Future<PhoneHealthStatus> status() => _bridge.status();

  Future<PhoneHealthStatus> enable() => _bridge.enable();

  Future<PhoneHealthStatus> disable() => _bridge.disable();

  Future<void> openSettings() => _bridge.openSettings();

  Future<PhoneHealthSyncResult> syncRecent() async {
    final lease = _ref.read(sessionLeaseProvider);
    if (!lease.hasResolvedIdentity) {
      return const PhoneHealthSyncResult.skipped();
    }
    if (!_bridge.supportedPlatform) {
      return const PhoneHealthSyncResult.skipped();
    }
    final cursor = sha256
        .convert(utf8.encode('phone-health|${lease.scope}'))
        .toString();
    final summaries = await _bridge.read(days: 31, cursor: cursor);
    if (summaries.isEmpty) {
      return const PhoneHealthSyncResult(sentDays: 0, skippedDays: 0);
    }

    final prefs = await SharedPreferences.getInstance();
    if (!lease.sameSession(_ref.read(sessionLeaseProvider))) {
      return const PhoneHealthSyncResult.skipped();
    }
    final scope = lease.scope;
    await _purgeLegacyFingerprints(prefs, scope);
    final pending = <PhoneDaySummary>[];
    for (final summary in summaries) {
      final fingerprint = _fingerprint(summary);
      final key = phoneHealthSyncKey(scope, summary.date);
      if (prefs.getString(key) == fingerprint) {
        continue;
      }
      pending.add(summary);
    }
    if (pending.isEmpty) {
      return _result(summaries, sentDays: 0, skippedDays: summaries.length);
    }

    if (!lease.sameSession(_ref.read(sessionLeaseProvider))) {
      return const PhoneHealthSyncResult.skipped();
    }
    await _ref
        .read(apiClientProvider)
        .postJson(
          '/api/v1/phone-health/sync',
          data: {'summaries': pending.map((item) => item.toApiJson()).toList()},
        );

    if (!lease.sameSession(_ref.read(sessionLeaseProvider))) {
      return const PhoneHealthSyncResult.skipped();
    }
    for (final summary in pending) {
      await prefs.setString(
        phoneHealthSyncKey(scope, summary.date),
        _fingerprint(summary),
      );
    }
    return _result(
      summaries,
      sentDays: pending.length,
      skippedDays: summaries.length - pending.length,
    );
  }

  PhoneHealthSyncResult _result(
    List<PhoneDaySummary> summaries, {
    required int sentDays,
    required int skippedDays,
  }) {
    PhoneDaySummary? latest;
    for (final summary in summaries) {
      final at = summary.latestHrAt;
      if (summary.latestHr == null || at == null) continue;
      if (latest?.latestHrAt == null || at.isAfter(latest!.latestHrAt!)) {
        latest = summary;
      }
    }
    return PhoneHealthSyncResult(
      sentDays: sentDays,
      skippedDays: skippedDays,
      latestHr: latest?.latestHr,
      latestHrAt: latest?.latestHrAt,
      latestHrSource: latest?.latestHrSource,
      latestHrDay: latest == null ? null : DateTime.tryParse(latest.date),
    );
  }

  String _fingerprint(PhoneDaySummary summary) {
    // 只留哈希做去重指纹；完整身体数据不落本机存储。
    final raw = jsonEncode(summary.toApiJson());
    return sha256.convert(utf8.encode(raw)).toString();
  }

  Future<void> _purgeLegacyFingerprints(
    SharedPreferences prefs,
    String scope,
  ) async {
    final prefix = legacySyncPrefixFor(scope);
    final keys = prefs
        .getKeys()
        .where((key) => key.startsWith(prefix))
        .toList(growable: false);
    for (final key in keys) {
      await prefs.remove(key);
    }
  }
}

String phoneHealthSyncKey(String accountScope, String day) =>
    '${PhoneHealthRepository.syncPrefixFor(accountScope)}$day';

class PhoneHealthSyncResult {
  const PhoneHealthSyncResult({
    required this.sentDays,
    required this.skippedDays,
    this.latestHr,
    this.latestHrAt,
    this.latestHrSource,
    this.latestHrDay,
  });

  const PhoneHealthSyncResult.skipped()
    : sentDays = 0,
      skippedDays = 0,
      latestHr = null,
      latestHrAt = null,
      latestHrSource = null,
      latestHrDay = null;

  final int sentDays;
  final int skippedDays;
  final double? latestHr;
  final DateTime? latestHrAt;
  final String? latestHrSource;
  final DateTime? latestHrDay;
}
