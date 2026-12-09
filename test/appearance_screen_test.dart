import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos_app/core/theme/app_theme.dart';
import 'package:lifeos_app/features/appearance/application/backdrop_settings.dart';
import 'package:lifeos_app/features/appearance/presentation/appearance_screen.dart';
import 'package:lifeos_app/features/settings/presentation/settings_detail_screens.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _pumpAt(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        home: const AppearanceScreen(),
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('外观页在桌面宽度下正常排布', (tester) async {
    await _pumpAt(tester, const Size(1200, 800));
    expect(tester.takeException(), isNull);
    expect(find.text('透明度'), findsOneWidget);
    expect(find.text('动态背景'), findsWidgets);
    expect(find.text('素材'), findsOneWidget);
    expect(find.text('选择 MP4 作为背景'), findsOneWidget);
  });

  testWidgets('外观页在手机窄屏下正常排布', (tester) async {
    await _pumpAt(tester, const Size(320, 700));
    expect(tester.takeException(), isNull);
    expect(find.text('压暗'), findsOneWidget);
  });

  for (final width in [320.0, 390.0]) {
    testWidgets('主题与显示页 ${width.toInt()}px 包含背景与玻璃设置', (tester) async {
      tester.view.physicalSize = Size(width, 2600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.light(),
            darkTheme: AppTheme.dark(),
            home: const ThemeSettingsScreen(),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('外观模式'), findsOneWidget);
      expect(find.text('动态背景'), findsOneWidget);
      expect(find.text('透明度'), findsOneWidget);
      expect(find.text('模糊'), findsOneWidget);
      expect(find.text('玻璃颜色'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  test('只接受常见视频容器作为 MP4 背景', () {
    expect(isSupportedBackdropVideo('/tmp/backdrop.mp4'), isTrue);
    expect(isSupportedBackdropVideo('/tmp/backdrop.MP4'), isTrue);
    expect(isSupportedBackdropVideo('/tmp/backdrop.mov'), isTrue);
    expect(isSupportedBackdropVideo('/tmp/backdrop.jpg'), isFalse);
    expect(isSupportedBackdropVideo('/tmp/backdrop'), isFalse);
    expect(isSupportedBackdropVideo('/tmp/backdrop.mp4.txt'), isFalse);
  });
}
