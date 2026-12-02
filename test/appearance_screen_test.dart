import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos_app/core/theme/app_theme.dart';
import 'package:lifeos_app/features/appearance/presentation/appearance_screen.dart';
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
    expect(find.text('动态背景'), findsOneWidget);
    expect(find.text('素材'), findsOneWidget);
  });

  testWidgets('外观页在手机窄屏下正常排布', (tester) async {
    await _pumpAt(tester, const Size(320, 700));
    expect(tester.takeException(), isNull);
    expect(find.text('压暗'), findsOneWidget);
  });
}
