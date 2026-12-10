import 'dart:math' as math;

import 'package:intl/intl.dart';

extension DateX on DateTime {
  DateTime get startOfDay => DateTime(year, month, day);
  DateTime get endOfDay => DateTime(year, month, day, 23, 59, 59, 999);
  DateTime get startOfMonth => DateTime(year, month);
  DateTime get endOfMonth =>
      DateTime(year, month + 1).subtract(const Duration(milliseconds: 1));
  DateTime get startOfYear => DateTime(year);
  DateTime get endOfYear =>
      DateTime(year + 1).subtract(const Duration(milliseconds: 1));

  bool isSameDay(DateTime o) => year == o.year && month == o.month && day == o.day;
  bool isSameMonth(DateTime o) => year == o.year && month == o.month;
}

abstract final class DateMath {
  static int daysInMonth(int year, int month) => DateTime(year, month + 1, 0).day;

  /// Creates a date, normalising month overflow and clamping the day to the
  /// month length (e.g. day 31 in February -> 28/29).
  static DateTime clampedDate(int year, int month, int day,
      [int hour = 0, int minute = 0]) {
    final first = DateTime(year, month);
    final dim = daysInMonth(first.year, first.month);
    return DateTime(first.year, first.month, math.min(math.max(day, 1), dim), hour, minute);
  }

  /// Adds [months] keeping [anchorDay] where possible.
  static DateTime addMonths(DateTime date, int months, {int? anchorDay}) {
    return clampedDate(date.year, date.month + months, anchorDay ?? date.day,
        date.hour, date.minute);
  }

  static String monthKey(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}';

  static int daysBetween(DateTime a, DateTime b) =>
      b.startOfDay.difference(a.startOfDay).inDays;
}

/// Display formatting helpers.
abstract final class Fmt {
  static final _day = DateFormat('d MMM yyyy');
  static final _dayShort = DateFormat('d MMM');
  static final _weekday = DateFormat('EEEE, d MMM');
  static final _month = DateFormat('MMMM yyyy');
  static final _monthShort = DateFormat('MMM');
  static final _time = DateFormat('h:mm a');

  static String date(DateTime d) => _day.format(d);
  static String dateShort(DateTime d) => _dayShort.format(d);
  static String month(DateTime d) => _month.format(d);
  static String monthShort(DateTime d) => _monthShort.format(d);
  static String time(DateTime d) => _time.format(d);

  /// "Today", "Yesterday", "Monday, 3 Dec", or full date for older entries.
  static String relativeDay(DateTime d, {DateTime? now}) {
    final n = now ?? DateTime.now();
    final diff = DateMath.daysBetween(d, n);
    if (diff == 0) return 'Today';
    if (diff == 1) return 'Yesterday';
    if (diff == -1) return 'Tomorrow';
    if (diff > 1 && diff < 7) return _weekday.format(d);
    return d.year == n.year ? _weekday.format(d) : _day.format(d);
  }

  /// "Due today", "Due in 3 days", "Overdue by 2 days".
  static String dueIn(DateTime due, {DateTime? now}) {
    final days = DateMath.daysBetween(now ?? DateTime.now(), due);
    if (days == 0) return 'Due today';
    if (days == 1) return 'Due tomorrow';
    if (days > 1) return 'Due in $days days';
    if (days == -1) return 'Overdue by 1 day';
    return 'Overdue by ${-days} days';
  }
}
