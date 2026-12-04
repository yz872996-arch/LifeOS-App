import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_skill/flutter_skill.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app/app.dart';
import 'core/auth/token_store.dart';
import 'core/platform/app_startup_diagnostics.dart';
import 'core/platform/first_run.dart';
import 'features/appearance/application/backdrop_settings.dart';
import 'features/dashboard/data/overview_cache.dart';
import 'features/settings/application/theme_settings.dart';

Future<void> main(List<String> args) async {
  AppStartupDiagnostics.start(args);
  WidgetsFlutterBinding.ensureInitialized();
  if (kDebugMode) {
    FlutterSkillBinding.ensureInitialized();
  }

  final store = TokenStore(
    FlutterSecureKeyValueStore(const FlutterSecureStorage()),
  );
  final firstRun = FirstRunStore();
  final locale = initializeDateFormatting('zh_CN');
  final welcome = firstRun.isWelcomeDone();
  final prefsFuture = SharedPreferences.getInstance();
  await Future.wait([store.init(), locale, prefsFuture]);
  final welcomeDone = await welcome;
  final prefs = await prefsFuture;
  final scope = store.dataScope;
  // 概览快照改存系统安全存储；首次启动把旧版明文 prefs 迁移并删除。
  final secureStore = FlutterSecureKeyValueStore(
    const FlutterSecureStorage(),
  );
  await OverviewCache.migrateLegacy(prefs, secureStore);
  String? cacheBlob;
  try {
    cacheBlob = await secureStore.read(OverviewCache.keyFor(scope));
  } catch (_) {
    cacheBlob = null;
  }
  final themeInitial = ThemeSettingsController.read(prefs, scope: scope);
  final backdropInitial = BackdropSettingsController.read(prefs, scope: scope);

  runApp(
    ProviderScope(
      overrides: [
        tokenStoreProvider.overrideWithValue(store),
        sharedPreferencesProvider.overrideWithValue(prefs),
        overviewCacheSecureStoreProvider.overrideWithValue(secureStore),
        overviewCacheSeedProvider.overrideWithValue(
          OverviewCacheSeed(scope: scope, blob: cacheBlob),
        ),
        firstRunStoreProvider.overrideWithValue(firstRun),
        welcomeDoneInitialProvider.overrideWithValue(welcomeDone),
        themeSettingsProvider.overrideWith(
          () => ThemeSettingsController(
            initial: themeInitial,
            initialScope: scope,
          ),
        ),
        backdropSettingsProvider.overrideWith(
          () => BackdropSettingsController(
            initial: backdropInitial,
            initialScope: scope,
          ),
        ),
      ],
      child: const LifeOsApp(),
    ),
  );
  WidgetsBinding.instance.addPostFrameCallback((_) {
    AppStartupDiagnostics.markFirstFrame();
  });
}
