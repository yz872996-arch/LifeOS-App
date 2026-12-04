import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../dashboard/data/overview_cache.dart';

/// 是否允许把健康摘要发给第三方 AI（DeepSeek）生成解读。
/// 默认保持开启以维持现有体验；关闭后所有 AI 解读退回本机规则。
final aiConsentProvider = NotifierProvider<AiConsentController, bool>(
  AiConsentController.new,
);

class AiConsentController extends Notifier<bool> {
  static const storageKey = 'lifeos.ai_consent.v1';

  @override
  bool build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    return prefs?.getBool(storageKey) ?? true;
  }

  Future<void> setEnabled(bool value) async {
    state = value;
    final prefs =
        ref.read(sharedPreferencesProvider) ??
        await SharedPreferences.getInstance();
    await prefs.setBool(storageKey, value);
  }
}
