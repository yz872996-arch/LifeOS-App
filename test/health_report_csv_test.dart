import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos_app/features/dashboard/domain/overview.dart';
import 'package:lifeos_app/features/reports/domain/health_report_csv.dart';

void main() {
  test('health report includes daily metrics and escapes CSV text', () {
    final overview = Overview.fromJson({
      'date': '2026-12-07',
      'energy': {
        'bmr': 1500,
        'intake': 2100,
        'steps': 8000,
        'steps_burn_kcal': 320,
        'exercise_minutes': 30,
        'exercise_burn_kcal': 185,
        'activity_burn_kcal': 505,
      },
      'sleep': {'hours': 7.5, 'wake_time': '07:12'},
      'water_ml': 1800,
      'metrics': [
        {'key': 'weight_kg', 'label': '体重', 'value': 68.4, 'unit': 'kg'},
      ],
      'vitals': {
        'hr': {'value': 72, 'at': '2026-12-07T10:00:00+08:00'},
        'resting': {'value': 56},
        'hrv': {'value': 48.2},
        'stress': {'score': 35, 'label': '适中'},
      },
    });

    final csv = buildHealthReportCsv([overview]);

    expect(csv.startsWith('\uFEFF日期,'), isTrue);
    expect(csv, contains('2026-12-07,8000,2100,505,2005'));
    expect(csv, contains(',7.5,1800,72,56,48.2,35,68.4'));
    expect(csv, contains('全部消耗千卡'));
  });

  test('missing values stay blank instead of becoming zero', () {
    final overview = Overview.fromJson({
      'date': '2026-12-06',
      'energy': {'intake': 0, 'steps': 0},
    });

    final csv = buildHealthReportCsv([overview]);
    final row = csv.trim().split(RegExp(r'\r?\n')).last;

    final fields = row.split(',');
    expect(fields.length, 12);
    expect(fields[0], '2026-12-06');
    expect(fields[4], isEmpty, reason: '总消耗缺失时应留空');
    expect(fields[5], isEmpty, reason: '睡眠缺失时应留空');
    expect(fields[7], isEmpty, reason: '心率缺失时应留空');
    expect(fields[11], isEmpty, reason: '体重缺失时应留空');
  });
}
