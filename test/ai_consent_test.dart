import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos_app/core/auth/token_store.dart';
import 'package:lifeos_app/features/dashboard/data/overview_cache.dart';
import 'package:lifeos_app/features/settings/application/ai_consent.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('未设置时默认拒绝向第三方 AI 发送健康数据', () async {
    final prefs = await SharedPreferences.getInstance();
    final container = ProviderContainer(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
    );
    addTearDown(container.dispose);

    expect(container.read(aiConsentProvider), isFalse);
  });

  test('同意状态按账号作用域分别保存', () async {
    final store = TokenStore(MemorySecureKeyValueStore());
    await store.init();
    await store.saveSession(
      token: 'token-a',
      serverUrl: 'http://server',
      label: 'A',
      platform: 'ios',
      userJson: '{"id":"user-a"}',
    );
    final prefs = await SharedPreferences.getInstance();
    final container = ProviderContainer(
      overrides: [
        tokenStoreProvider.overrideWithValue(store),
        sharedPreferencesProvider.overrideWithValue(prefs),
      ],
    );
    addTearDown(container.dispose);

    await container.read(aiConsentProvider.notifier).setEnabled(true);
    final scope = container.read(accountScopeProvider);
    expect(prefs.getBool(AiConsentController.keyFor(scope)), isTrue);
    expect(prefs.getBool(AiConsentController.keyFor('另一个账号')), isNull);
  });
}
