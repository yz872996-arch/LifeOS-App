import 'dart:convert';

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

  static const _syncPrefix = 'lifeos.phone_health.synced.v2.';

  /// 退出登录时按作用域清理存储要用同一份前缀。
  static String syncPrefixFor(String scope) =>
      '$_syncPrefix${Uri.encodeComponent(scope)}.';

  final Ref _ref;

  PhoneHealthBridge get _bridge => _ref.read(phoneHealthBridgeProvider);

  Future<PhoneHealthStatus> status() => _bridge.status();

  Future<PhoneHealthStatus> enable() => _bridge.enable();

  Future<PhoneHealthStatus> disable() => _bridge.disable();

  Future<void> openSettings() => _bridge.openSettings();

  Future<PhoneHealthSyncResult> syncRecent() async {
    if (!_bridge.supportedPlatform) {
      return const PhoneHealthSyncResult.skipped();
    }
    final summaries = await _bridge.read(days: 31);
    if (summaries.isEmpty) {
      return const PhoneHealthSyncResult(sentDays: 0, skippedDays: 0);
    }

    final prefs = await SharedPreferences.getInstance();
    final scope = _ref.read(accountScopeProvider);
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
      return PhoneHealthSyncResult(sentDays: 0, skippedDays: summaries.length);
    }

    await _ref
        .read(apiClientProvider)
        .postJson(
          '/api/v1/phone-health/sync',
          data: {'summaries': pending.map((item) => item.toApiJson()).toList()},
        );

    for (final summary in pending) {
      await prefs.setString(
        phoneHealthSyncKey(scope, summary.date),
        _fingerprint(summary),
      );
    }
    return PhoneHealthSyncResult(
      sentDays: pending.length,
      skippedDays: summaries.length - pending.length,
    );
  }

  String _fingerprint(PhoneDaySummary summary) {
    return jsonEncode(summary.toApiJson());
  }
}

String phoneHealthSyncKey(String accountScope, String day) =>
    '${PhoneHealthRepository.syncPrefixFor(accountScope)}$day';

class PhoneHealthSyncResult {
  const PhoneHealthSyncResult({
    required this.sentDays,
    required this.skippedDays,
  });

  const PhoneHealthSyncResult.skipped() : sentDays = 0, skippedDays = 0;

  final int sentDays;
  final int skippedDays;
}
