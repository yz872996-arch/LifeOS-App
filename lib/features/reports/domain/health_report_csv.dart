import '../../dashboard/domain/energy_math.dart';
import '../../dashboard/domain/overview.dart';

/// Builds an Excel-friendly, privacy-preserving health report from daily
/// overviews. The report is generated entirely on device.
String buildHealthReportCsv(
  List<Overview> days, {
  String sex = '',
  double age = 0,
  double heightCm = 0,
  double weightKg = 0,
}) {
  final buffer = StringBuffer('\uFEFF');
  buffer.writeln(
    [
      '日期',
      '步数',
      '摄入千卡',
      '活动消耗千卡',
      '全部消耗千卡',
      '睡眠小时',
      '饮水毫升',
      '实时心率bpm',
      '静息心率bpm',
      'HRV毫秒',
      '压力评分',
      '体重kg',
    ].map(_escape).join(','),
  );
  for (final day in days) {
    final breakdown = computeEnergyBreakdown(
      day,
      sex: sex,
      age: age,
      heightCm: heightCm,
      weightKg: weightKg,
    );
    buffer.writeln(
      [
        _date(day.date),
        _number(breakdown.steps),
        _number(day.energy.intake),
        _number(breakdown.activeBurn),
        _number(breakdown.totalBurn),
        _number(day.sleep.hours),
        day.waterMl.toString(),
        _number(day.vitals.hr?.value),
        _number(day.vitals.resting?.value),
        _number(day.vitals.hrv?.value),
        _number(day.vitals.stress?.score.toDouble()),
        _number(_metric(day, 'weight_kg')),
      ].map(_escape).join(','),
    );
  }
  return buffer.toString();
}

String _date(DateTime day) =>
    '${day.year.toString().padLeft(4, '0')}-'
    '${day.month.toString().padLeft(2, '0')}-'
    '${day.day.toString().padLeft(2, '0')}';

String _number(double? value) {
  if (value == null) return '';
  if (value == value.roundToDouble()) return value.round().toString();
  return value.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');
}

double? _metric(Overview overview, String key) {
  for (final metric in overview.metrics) {
    if (metric.key == key) return metric.value;
  }
  return null;
}

String _escape(String value) {
  if (!value.contains(RegExp(r'[",\r\n]'))) return value;
  return '"${value.replaceAll('"', '""')}"';
}
