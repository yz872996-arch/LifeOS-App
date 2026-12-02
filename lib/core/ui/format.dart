import 'package:intl/intl.dart';

final _decimal = NumberFormat.decimalPattern('zh_CN');
final _money = NumberFormat('#,##0.##', 'zh_CN');
final Map<int, NumberFormat> _fractionFormats = {};
final _dayHeader = DateFormat('M月d日 EEEE', 'zh_CN');
final _isoDay = DateFormat('yyyy-MM-dd');
final _yearMonth = DateFormat('yyyy年M月', 'zh_CN');

String fmtKcal(num? value) =>
    value == null ? '—' : _decimal.format(value.round());

String fmtNumber(num? value, {int fraction = 0}) {
  if (value == null) return '—';
  final format = _fractionFormats.putIfAbsent(fraction, () {
    final pattern = fraction > 0
        ? '#,##0.${List.filled(fraction, '0').join()}'
        : '#,##0';
    return NumberFormat(pattern, 'zh_CN');
  });
  return format.format(value);
}

String fmtMoney(num? value) => value == null ? '—' : _money.format(value);

String fmtDayHeader(DateTime day) => _dayHeader.format(day);

String fmtIsoDay(DateTime day) => _isoDay.format(day);

String fmtYearMonth(DateTime day) => _yearMonth.format(day);
