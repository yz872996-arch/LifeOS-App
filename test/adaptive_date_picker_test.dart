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

  Widget host({required ValueChanged<DateTime?> onPicked}) {
    return MaterialApp(
      theme: AppTheme.light(),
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

  testWidgets('所有平台都使用完整日历网格', (tester) async {
    DateTime? picked;
    await tester.pumpWidget(host(onPicked: (value) => picked = value));

    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();

    expect(find.byType(DatePickerDialog), findsOneWidget);

    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();

    expect(picked, initialDate);
  });
}
