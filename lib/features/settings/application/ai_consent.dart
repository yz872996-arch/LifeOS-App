import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/auth/token_store.dart';
import '../../dashboard/data/overview_cache.dart';

/// 是否允许把健康摘要发给第三方 AI（DeepSeek）生成解读。
/// 默认关闭，必须由用户显式开启；关闭后所有 AI 解读退回本机规则。
final aiConsentProvider = NotifierProvider<AiConsentController, bool>(
  AiConsentController.new,
);

class AiConsentController extends Notifier<bool> {
  static const storageKey = 'lifeos.ai_consent.v2';

  static String keyFor(String scope) =>
      '$storageKey.${Uri.encodeComponent(scope)}';

  @override
  bool build() {
    final lease = ref.watch(sessionLeaseProvider);
    if (!lease.hasResolvedIdentity) return false;
    final prefs = ref.watch(sharedPreferencesProvider);
    // 没有记录就是拒绝，不再默认把健康数据发给第三方。
    return prefs?.getBool(keyFor(lease.scope)) ?? false;
  }

  Future<void> setEnabled(bool value) async {
    final lease = ref.read(sessionLeaseProvider);
    if (!lease.hasResolvedIdentity) return;
    final prefs =
        ref.read(sharedPreferencesProvider) ??
        await SharedPreferences.getInstance();
    if (!lease.sameSession(ref.read(sessionLeaseProvider))) return;
    state = value;
    await prefs.setBool(keyFor(lease.scope), value);
  }
}
