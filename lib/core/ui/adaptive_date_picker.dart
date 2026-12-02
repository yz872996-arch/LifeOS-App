import 'dart:io' show Platform;

import 'package:cupertino_ui/cupertino_ui.dart'
    show
        CupertinoDatePicker,
        CupertinoDatePickerMode,
        CupertinoTheme,
        CupertinoThemeData,
        DatePickerDateOrder,
        showCupertinoModalPopup;
import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// 统一的日期选择入口。
///
/// iOS 使用系统滚轮（CupertinoDatePicker），其余平台保留 Material 日历。
/// 调用方只需要给出日期范围，选择结果统一按“日期”返回。
Future<DateTime?> showAdaptiveDatePicker({
  required BuildContext context,
  required DateTime initialDate,
  required DateTime firstDate,
  required DateTime lastDate,
  bool? useCupertinoStyle,
}) {
  final cupertino = useCupertinoStyle ?? Platform.isIOS;
  final initial = _clampDay(initialDate, firstDate, lastDate);
  if (!cupertino) {
    return showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: firstDate,
      lastDate: lastDate,
      helpText: '选择日期',
      cancelText: '取消',
      confirmText: '确定',
    );
  }
  return _showCupertinoDatePicker(
    context: context,
    initialDate: initial,
    firstDate: firstDate,
    lastDate: lastDate,
  );
}

Future<DateTime?> _showCupertinoDatePicker({
  required BuildContext context,
  required DateTime initialDate,
  required DateTime firstDate,
  required DateTime lastDate,
}) {
  var selected = initialDate;
  return showCupertinoModalPopup<DateTime>(
    context: context,
    builder: (popupContext) {
      final t = popupContext.tokens;
      // 让滚轮的明暗跟随应用主题，而不是跟随系统外观。
      return CupertinoTheme(
        data: CupertinoThemeData(
          brightness: Theme.of(popupContext).brightness,
          primaryColor: t.accent,
        ),
        child: Container(
          color: t.surface,
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  height: 48,
                  child: Row(
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(left: AppSpacing.xs),
                        child: TextButton(
                          onPressed: () => Navigator.of(popupContext).pop(),
                          child: Text(
                            '取消',
                            style: TextStyle(color: t.textMuted),
                          ),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          '选择日期',
                          textAlign: TextAlign.center,
                          style: Theme.of(popupContext).textTheme.bodySmall
                              ?.copyWith(color: t.textMuted),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.only(right: AppSpacing.xs),
                        child: TextButton(
                          onPressed: () =>
                              Navigator.of(popupContext).pop(selected),
                          child: Text(
                            '完成',
                            style: TextStyle(
                              color: t.accent,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Divider(height: 1, color: t.border),
                SizedBox(
                  height: 216,
                  child: CupertinoDatePicker(
                    mode: CupertinoDatePickerMode.date,
                    initialDateTime: initialDate,
                    minimumDate: firstDate,
                    maximumDate: lastDate,
                    dateOrder: DatePickerDateOrder.ymd,
                    backgroundColor: Colors.transparent,
                    onDateTimeChanged: (value) => selected = value,
                  ),
                ),
              ],
            ),
          ),
        ),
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
