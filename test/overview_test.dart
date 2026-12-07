import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos_app/core/platform/phone_health.dart';
import 'package:lifeos_app/features/dashboard/application/overview_controller.dart';
import 'package:lifeos_app/features/dashboard/application/day_override.dart';
import 'package:lifeos_app/features/dashboard/domain/overview.dart';
import 'package:lifeos_app/features/sources/application/phone_health_controller.dart';

void main() {
  test('手动修正能覆盖摄入、运动、睡眠和饮水', () {
    final overview = Overview.fromJson({
      'date': '2026-12-01',
      'is_today': true,
      'previous_date': '2026-11-30',
      'next_date': '2026-12-02',
      'energy': {
        'target_kcal': 1800,
        'intake': 1200,
        'burned': 200,
        'remaining_kcal': 800,
      },
      'sleep': {'hours': 6.5},
      'water_ml': 900,
    });
    final override = DayOverride.fromOverview(
      overview,
      intake: 1500,
      burned: 260,
      sleepHours: 7.5,
      waterMl: 1400,
      locked: true,
    );
    final result = applyDayOverride(overview, override);
    expect(result.energy.intake, 1500);
    expect(result.energy.burned, 260);
    expect(result.energy.remainingKcal, closeTo(560, 0.001));
    expect(result.sleep.hours, 7.5);
    expect(result.waterMl, 1400);
  });

  test('未锁定的修正遇到新数据会失效，锁定的保留', () {
    final overview = Overview.fromJson({
      'date': '2026-12-01',
      'is_today': true,
      'energy': {'target_kcal': 1800, 'intake': 1200, 'burned': 200},
      'sleep': {'hours': 6.5},
      'water_ml': 900,
    });
    final unlocked = DayOverride.fromOverview(overview, intake: 1500);
    final locked = DayOverride.fromOverview(
      overview,
      intake: 1500,
      locked: true,
    );
    final fresh = Overview.fromJson({
      'date': '2026-12-01',
      'is_today': true,
      'energy': {'target_kcal': 1800, 'intake': 1320, 'burned': 200},
      'sleep': {'hours': 6.5},
      'water_ml': 900,
    });
    expect(unlocked.isStale(fresh), isTrue);
    expect(locked.isStale(fresh), isFalse);
    expect(unlocked.isStale(overview), isFalse);
  });

  test('单指标修正覆盖卡片和生命体征，并在新样本到达后失效', () {
    final overview = Overview.fromJson({
      'date': '2026-12-03',
      'is_today': true,
      'metrics': [
        {'key': 'steps', 'label': '步数', 'value': 306, 'unit': '步'},
        {'key': 'hrv', 'label': 'HRV', 'value': 80.28, 'unit': 'ms'},
      ],
      'vitals': {
        'hr': {'value': 68, 'at': '2026-12-03 17:53'},
        'resting': {'value': 54, 'at': '2026-12-03 20:11'},
        'hrv': {'value': 80.28, 'at': '2026-12-03 20:11', 'median': 55.56},
      },
    });
    final override = DayOverride.fromOverview(
      overview,
      metricValues: {'steps': 1200, 'avg_hr': 72, 'resting_hr': 58, 'hrv': 55},
      baseMetrics: {
        'steps': 306,
        'avg_hr': null,
        'resting_hr': null,
        'hrv': 80.28,
      },
      locked: true,
    );
    final result = applyDayOverride(overview, override);
    expect(
      result.metrics.firstWhere((metric) => metric.key == 'steps').value,
      1200,
    );
    expect(result.vitals.hr!.value, 72);
    expect(result.vitals.resting!.value, 58);
    expect(result.vitals.hrv!.value, 55);
    expect(result.vitals.stress, isNotNull);

    final fresh = Overview.fromJson({
      'date': '2026-12-03',
      'is_today': true,
      'metrics': [
        {'key': 'steps', 'label': '步数', 'value': 900, 'unit': '步'},
        {'key': 'hrv', 'label': 'HRV', 'value': 80.28, 'unit': 'ms'},
      ],
    });
    expect(override.isStale(fresh), isFalse);
    expect(override.copyWith(locked: false).isStale(fresh), isTrue);
  });

  test('overview 能解析完整数据', () {
    final overview = Overview.fromJson({
      'date': '2026-11-30',
      'is_today': true,
      'previous_date': '2026-11-29',
      'next_date': '2026-12-01',
      'energy': {
        'bmr': 1650,
        'tdee': 1980,
        'target_kcal': 1800,
        'intake': 1420,
        'burned': 320,
        'remaining_kcal': 700,
        'water_ml': 1200,
        'spent': 36.5,
        'profile_ready': true,
      },
      'sleep': {'hours': 7.2, 'wake_time': '07:10'},
      'meals': [
        {
          'key': 'breakfast',
          'label': '早饭',
          'kcal': 420,
          'items': [
            {'id': 1, 'content': '燕麦粥', 'kcal': 420},
          ],
        },
      ],
      'water_ml': 1200,
      'workouts': [
        {'id': 1, 'name': '跑步', 'minutes': 30, 'kcal': 320},
      ],
      'expenses': [
        {'id': 1, 'item': '午饭', 'amount': 26.5, 'category': '餐饮', 'paid': true},
      ],
      'money': {'spent_today': 26.5, 'spent_month': 830},
      'metrics': [
        {'key': 'weight', 'label': '体重', 'value': 68.2, 'unit': 'kg'},
      ],
    });

    expect(overview.date, DateTime(2026, 11, 30));
    expect(overview.isToday, isTrue);
    expect(overview.energy.intake, 1420);
    expect(overview.energy.remainingKcal, 700);
    expect(overview.sleep.hours, 7.2);
    expect(overview.meals.single.items.single.content, '燕麦粥');
    expect(overview.workouts.single.minutes, 30);
    expect(overview.money.spentMonth, 830);
    expect(overview.metrics.single.unit, 'kg');
    expect(overview.isEmpty, isFalse);
  });

  test('本机最新心率只覆盖今天，并保留采样时间和来源', () {
    final today = DateTime.now();
    final at = today.subtract(const Duration(minutes: 3));
    final overview = Overview.fromJson({
      'date':
          '${today.year.toString().padLeft(4, '0')}-'
          '${today.month.toString().padLeft(2, '0')}-'
          '${today.day.toString().padLeft(2, '0')}',
      'is_today': true,
      'vitals': {
        'hr': {
          'value': 70,
          'at': at.subtract(const Duration(minutes: 5)).toIso8601String(),
        },
      },
    });
    final phone = PhoneHealthState(
      status: PhoneHealthStatus.unsupported(),
      latestHr: 102,
      latestHrAt: at,
      latestHrSource: 'Apple Watch',
      latestHrDay: DateTime(today.year, today.month, today.day),
    );

    final merged = applyLatestPhoneHeartRate(overview, phone);
    expect(merged.vitals.hr?.value, 102);
    expect(merged.vitals.hr?.at, at);
    expect(merged.vitals.hr?.source, 'Apple Watch');

    final history = Overview.fromJson({
      'date': '2026-12-01',
      'is_today': false,
      'vitals': {
        'hr': {'value': 70},
      },
    });
    expect(applyLatestPhoneHeartRate(history, phone).vitals.hr?.value, 70);
  });

  test('overview 能容忍空值和缺字段', () {
    final overview = Overview.fromJson({
      'date': '2026-11-30',
      'energy': {'intake': null, 'burned': 0},
      'meals': [],
    });

    expect(overview.energy.intake, 0);
    expect(overview.energy.remainingKcal, isNull);
    expect(overview.meals, isEmpty);
    expect(overview.sleep.hours, isNull);
    expect(overview.isEmpty, isTrue);
  });

  test('overview 解析每日限额', () {
    final overview = Overview.fromJson({
      'date': '2026-12-02',
      'money': {'daily_limit': 150},
    });
    expect(overview.money.dailyLimit, 150);
  });

  test('overview 解析按时间生成的建议', () {
    final overview = Overview.fromJson({
      'date': '2026-12-03',
      'is_today': true,
      'advice': {'text': '午饭还没记，正常吃，饭后走一走', 'tone': 'info', 'slot': 'noon'},
    });

    expect(overview.advice?.text, '午饭还没记，正常吃，饭后走一走');
    expect(overview.advice?.tone, 'info');
    expect(overview.advice?.slot, 'noon');
  });

  test('旧版后端没有建议时保持兼容', () {
    final overview = Overview.fromJson({
      'date': '2026-12-03',
      'energy': {'intake': 0, 'burned': 0},
    });

    expect(overview.advice, isNull);
  });

  test('手动修正能量后不继续显示旧建议', () {
    final overview = Overview.fromJson({
      'date': '2026-12-03',
      'is_today': true,
      'energy': {'intake': 1200, 'burned': 200},
      'advice': {'text': '摄入没有超过运动消耗', 'tone': 'good', 'slot': 'evening'},
    });
    final result = applyDayOverride(
      overview,
      DayOverride.fromOverview(overview, intake: 1800),
    );

    expect(result.advice, isNull);
  });
}
