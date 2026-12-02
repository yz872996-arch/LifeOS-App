import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// 统一的日期选择入口。
///
/// iOS 使用完整的月历网格，外观与 Apple 健康/日历一致；Android、Windows
/// 继续使用 Material 日历。两套实现都不再使用底部滚轮。
Future<DateTime?> showAdaptiveDatePicker({
  required BuildContext context,
  required DateTime initialDate,
  required DateTime firstDate,
  required DateTime lastDate,
}) {
  final initial = _clampDay(initialDate, firstDate, lastDate);
  final first = _clampDay(firstDate, firstDate, lastDate);
  final last = _clampDay(lastDate, firstDate, lastDate);

  if (Theme.of(context).platform == TargetPlatform.iOS) {
    return showCupertinoModalPopup<DateTime>(
      context: context,
      useRootNavigator: true,
      builder: (_) => IosCalendarSheet(
        initialDate: initial,
        firstDate: first,
        lastDate: last,
      ),
    );
  }

  return showDatePicker(
    context: context,
    initialDate: initial,
    firstDate: first,
    lastDate: last,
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

/// iOS 风格月历。测试可通过 [sheetKey] 定位。
class IosCalendarSheet extends StatefulWidget {
  const IosCalendarSheet({
    super.key,
    required this.initialDate,
    required this.firstDate,
    required this.lastDate,
  });

  static const Key sheetKey = Key('ios-calendar-sheet');

  final DateTime initialDate;
  final DateTime firstDate;
  final DateTime lastDate;

  @override
  State<IosCalendarSheet> createState() => _IosCalendarSheetState();
}

class _IosCalendarSheetState extends State<IosCalendarSheet> {
  late DateTime _selected;
  late DateTime _visibleMonth;

  @override
  void initState() {
    super.initState();
    _selected = _dayOnly(widget.initialDate);
    _visibleMonth = DateTime(_selected.year, _selected.month);
  }

  DateTime get _firstMonth =>
      DateTime(widget.firstDate.year, widget.firstDate.month);

  DateTime get _lastMonth =>
      DateTime(widget.lastDate.year, widget.lastDate.month);

  bool get _canGoPrevious => _visibleMonth.isAfter(_firstMonth);
  bool get _canGoNext => _visibleMonth.isBefore(_lastMonth);

  void _shiftMonth(int delta) {
    final next = DateTime(_visibleMonth.year, _visibleMonth.month + delta);
    if (next.isBefore(_firstMonth) || next.isAfter(_lastMonth)) return;
    setState(() => _visibleMonth = next);
  }

  void _select(DateTime day) {
    if (day.isBefore(_dayOnly(widget.firstDate)) ||
        day.isAfter(_dayOnly(widget.lastDate))) {
      return;
    }
    setState(() => _selected = day);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Container(
      key: IosCalendarSheet.sheetKey,
      padding: EdgeInsets.only(bottom: bottom + 8),
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(AppRadius.xxl),
        ),
        border: Border.all(color: t.border),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
              child: Row(
                children: [
                  CupertinoButton(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(
                      '取消',
                      style: TextStyle(
                        fontSize: 16,
                        color: t.textMuted,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '选择日期',
                    style: TextStyle(
                      fontSize: 16,
                      color: t.text,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Spacer(),
                  CupertinoButton(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    onPressed: () => Navigator.of(context).pop(_selected),
                    child: Text(
                      '完成',
                      style: TextStyle(
                        fontSize: 16,
                        color: t.accent,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 2),
              child: Row(
                children: [
                  _MonthArrow(
                    icon: CupertinoIcons.chevron_left,
                    enabled: _canGoPrevious,
                    onTap: () => _shiftMonth(-1),
                  ),
                  Expanded(
                    child: Text(
                      '${_visibleMonth.year}年${_visibleMonth.month}月',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: t.text,
                      ),
                    ),
                  ),
                  _MonthArrow(
                    icon: CupertinoIcons.chevron_right,
                    enabled: _canGoNext,
                    onTap: () => _shiftMonth(1),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 4),
            _WeekdayRow(color: t.textMuted),
            const SizedBox(height: 2),
            _MonthGrid(
              month: _visibleMonth,
              selected: _selected,
              firstDate: _dayOnly(widget.firstDate),
              lastDate: _dayOnly(widget.lastDate),
              onSelect: _select,
            ),
          ],
        ),
      ),
    );
  }
}

class _MonthArrow extends StatelessWidget {
  const _MonthArrow({
    required this.icon,
    required this.enabled,
    required this.onTap,
  });

  final IconData icon;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return CupertinoButton(
      padding: EdgeInsets.zero,
      minimumSize: const Size(44, 44),
      onPressed: enabled ? onTap : null,
      child: Icon(
        icon,
        size: 20,
        color: enabled ? t.accent : t.textMuted.withValues(alpha: 0.35),
      ),
    );
  }
}

class _WeekdayRow extends StatelessWidget {
  const _WeekdayRow({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    const labels = ['日', '一', '二', '三', '四', '五', '六'];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Row(
        children: [
          for (final label in labels)
            Expanded(
              child: Center(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: color,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _MonthGrid extends StatelessWidget {
  const _MonthGrid({
    required this.month,
    required this.selected,
    required this.firstDate,
    required this.lastDate,
    required this.onSelect,
  });

  final DateTime month;
  final DateTime selected;
  final DateTime firstDate;
  final DateTime lastDate;
  final ValueChanged<DateTime> onSelect;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final today = _dayOnly(DateTime.now());
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    final leading = DateTime(month.year, month.month, 1).weekday % 7;
    final cellCount = ((leading + daysInMonth + 6) ~/ 7) * 7;
    final rows = cellCount ~/ 7;
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 0, 10, 6),
      child: Column(
        children: [
          for (var row = 0; row < rows; row++)
            SizedBox(
              height: 44,
              child: Row(
                children: [
                  for (var column = 0; column < 7; column++)
                    Expanded(
                      child: _buildCell(
                        t,
                        today,
                        row * 7 + column - leading + 1,
                        daysInMonth,
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildCell(
    AppTokens t,
    DateTime today,
    int day,
    int daysInMonth,
  ) {
    if (day < 1 || day > daysInMonth) return const SizedBox.shrink();
    final date = DateTime(month.year, month.month, day);
    final enabled = !date.isBefore(firstDate) && !date.isAfter(lastDate);
    final isSelected = _sameDay(date, selected);
    final isToday = _sameDay(date, today);
    final foreground = isSelected
        ? Colors.white
        : enabled
        ? t.text
        : t.textMuted.withValues(alpha: 0.35);
    return Semantics(
      button: true,
      selected: isSelected,
      enabled: enabled,
      label: '${month.year}年${month.month}月$day日',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: enabled ? () => onSelect(date) : null,
        child: Center(
          child: Container(
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: isSelected ? t.accent : Colors.transparent,
              shape: BoxShape.circle,
              border: !isSelected && isToday
                  ? Border.all(
                      color: t.accent.withValues(alpha: 0.65),
                      width: 1.4,
                    )
                  : null,
            ),
            child: Text(
              '$day',
              style: TextStyle(
                fontSize: 16,
                fontWeight: isSelected || isToday
                    ? FontWeight.w700
                    : FontWeight.w500,
                color: foreground,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

DateTime _clampDay(DateTime value, DateTime firstDate, DateTime lastDate) {
  final day = _dayOnly(value);
  final first = _dayOnly(firstDate);
  final last = _dayOnly(lastDate);
  if (day.isBefore(first)) return first;
  if (day.isAfter(last)) return last;
  return day;
}

DateTime _dayOnly(DateTime value) =>
    DateTime(value.year, value.month, value.day);

bool _sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;
