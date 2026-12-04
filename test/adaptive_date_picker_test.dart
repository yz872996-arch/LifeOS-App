import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:lifeos_app/core/theme/app_theme.dart';
import 'package:lifeos_app/core/ui/adaptive_date_picker.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  setUpAll(() => initializeDateFormatting('zh_CN'));

  final firstDate = DateTime(2021, 1, 1);
  final lastDate = DateTime(2026, 12, 2);
  final initialDate = DateTime(2026, 11, 30);

  Widget host({
    required ValueChanged<DateTime?> onPicked,
    TargetPlatform platform = TargetPlatform.android,
  }) {
    return MaterialApp(
      theme: AppTheme.light().copyWith(platform: platform),
      locale: const Locale('zh', 'CN'),
      supportedLocales: const [Locale('zh', 'CN')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              final picked = await showAdaptiveDatePicker(
                context: context,
                initialDate: initialDate,
                firstDate: firstDate,
                lastDate: lastDate,
              );
              onPicked(picked);
            },
            child: const Text('打开'),
          ),
        ),
      ),
    );
  }

  testWidgets('Android 也使用自绘月历面板并可选择日期', (tester) async {
    DateTime? picked;
    await tester.pumpWidget(host(onPicked: (value) => picked = value));

    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();

    expect(find.byKey(IosCalendarSheet.sheetKey), findsOneWidget);
    expect(find.text('2026年11月'), findsOneWidget);
    expect(find.byType(DatePickerDialog), findsNothing);

    await tester.tap(find.text('15'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('完成'));
    await tester.pumpAndSettle();

    expect(picked, DateTime(2026, 11, 15));
  });

  testWidgets('iOS 使用苹果风格日历网格并可选择日期', (tester) async {
    DateTime? picked;
    await tester.pumpWidget(
      host(platform: TargetPlatform.iOS, onPicked: (value) => picked = value),
    );

    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();

    expect(find.byKey(IosCalendarSheet.sheetKey), findsOneWidget);
    expect(find.text('2026年11月'), findsOneWidget);
    expect(find.byType(DatePickerDialog), findsNothing);

    await tester.tap(find.text('15'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('完成'));
    await tester.pumpAndSettle();

    expect(picked, DateTime(2026, 11, 15));
  });

  testWidgets('iOS 日历可以切换月份', (tester) async {
    DateTime? picked;
    await tester.pumpWidget(
      host(platform: TargetPlatform.iOS, onPicked: (value) => picked = value),
    );

    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(CupertinoIcons.chevron_right));
    await tester.pumpAndSettle();
    expect(find.text('2026年12月'), findsOneWidget);

    await tester.tap(find.text('1'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('完成'));
    await tester.pumpAndSettle();

    expect(picked, DateTime(2026, 12, 1));
  });
}
