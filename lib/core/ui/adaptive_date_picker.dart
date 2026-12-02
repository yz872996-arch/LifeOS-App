import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// 统一的日期选择入口。
///
/// 所有平台都使用完整的日历网格（与 Apple 健康的日期选择一致），
/// 不再使用底部滚轮。调用方只需要给出日期范围。
Future<DateTime?> showAdaptiveDatePicker({
  required BuildContext context,
  required DateTime initialDate,
  required DateTime firstDate,
  required DateTime lastDate,
}) {
  final initial = _clampDay(initialDate, firstDate, lastDate);
  return showDatePicker(
    context: context,
    initialDate: initial,
    firstDate: firstDate,
    lastDate: lastDate,
    initialEntryMode: DatePickerEntryMode.calendarOnly,
    helpText: '选择日期',
    cancelText: '取消',
    confirmText: '确定',
    builder: (context, child) {
      final t = context.tokens;
      final base = Theme.of(context);
      return Theme(
        data: base.copyWith(
          datePickerTheme: DatePickerThemeData(
            backgroundColor: t.surface.withValues(alpha: 0.97),
            surfaceTintColor: Colors.transparent,
            headerBackgroundColor: t.accent.withValues(alpha: 0.14),
            headerForegroundColor: t.text,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.xl),
            ),
          ),
          dialogTheme: DialogThemeData(
            backgroundColor: Colors.transparent,
            surfaceTintColor: Colors.transparent,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.xl),
            ),
          ),
        ),
        child: child ?? const SizedBox.shrink(),
      );
    },
  );
}

DateTime _clampDay(DateTime value, DateTime firstDate, DateTime lastDate) {
  final day = DateTime(value.year, value.month, value.day);
  final first = DateTime(firstDate.year, firstDate.month, firstDate.day);
  final last = DateTime(lastDate.year, lastDate.month, lastDate.day);
  if (day.isBefore(first)) return first;
  if (day.isAfter(last)) return last;
  return day;
}
