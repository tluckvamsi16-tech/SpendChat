import '../../core/utils/date_utils.dart';

class DateExtraction {
  const DateExtraction(this.date, this.remaining);

  /// Null when the text contained no date expression.
  final DateTime? date;
  final String remaining;
}

/// Finds natural date expressions in short entries:
/// "today", "yesterday", "day before yesterday", "3 days ago",
/// "monday", "last friday", "on 5th", "5/12", "12-03-2026", "5 dec", "dec 5".
abstract final class DateExtractor {
  static const _months = {
    'jan': 1, 'january': 1, 'feb': 2, 'february': 2, 'mar': 3, 'march': 3,
    'apr': 4, 'april': 4, 'may': 5, 'jun': 6, 'june': 6, 'jul': 7, 'july': 7,
    'aug': 8, 'august': 8, 'sep': 9, 'sept': 9, 'september': 9, 'oct': 10,
    'october': 10, 'nov': 11, 'november': 11, 'dec': 12, 'december': 12,
  };

  static const _weekdays = {
    'monday': DateTime.monday, 'tuesday': DateTime.tuesday,
    'wednesday': DateTime.wednesday, 'thursday': DateTime.thursday,
    'friday': DateTime.friday, 'saturday': DateTime.saturday,
    'sunday': DateTime.sunday,
  };

  static final _monthAlt = _months.keys.toList()..sort((a, b) => b.length.compareTo(a.length));
  static final _monthPattern = _monthAlt.join('|');

  static DateExtraction extract(String input, DateTime now) {
    var text = ' ${input.toLowerCase()} ';
    DateTime? found;

    String cut(Match m) {
      return text.replaceRange(m.start, m.end, ' ');
    }

    DateTime atNoon(DateTime d) => DateTime(d.year, d.month, d.day, 12);
    DateTime keepTime(DateTime d) =>
        DateTime(d.year, d.month, d.day, now.hour, now.minute, now.second);

    // Relative words
    final rel = <RegExp, int>{
      RegExp(r'\bday before yesterday\b'): -2,
      RegExp(r'\byesterday\b'): -1,
      RegExp(r'\blast night\b'): -1,
      RegExp(r'\btoday\b'): 0,
      RegExp(r'\btonight\b'): 0,
    };
    for (final entry in rel.entries) {
      final m = entry.key.firstMatch(text);
      if (m != null) {
        final d = now.add(Duration(days: entry.value));
        found = entry.value == 0 ? keepTime(d) : atNoon(d);
        text = cut(m);
        break;
      }
    }

    if (found == null) {
      final m = RegExp(r'\b(\d{1,2}) days? ago\b').firstMatch(text);
      if (m != null) {
        final n = int.parse(m.group(1)!);
        found = atNoon(now.subtract(Duration(days: n)));
        text = cut(m);
      }
    }

    // Weekdays: "monday", "last monday", "on monday"
    if (found == null) {
      final m = RegExp(r'\b(last |on )?(monday|tuesday|wednesday|thursday|friday|saturday|sunday)\b')
          .firstMatch(text);
      if (m != null) {
        final target = _weekdays[m.group(2)]!;
        var diff = (now.weekday - target) % 7;
        if (diff == 0 && (m.group(1)?.trim() == 'last')) diff = 7;
        found = diff == 0 ? keepTime(now) : atNoon(now.subtract(Duration(days: diff)));
        text = cut(m);
      }
    }

    // dd/mm(/yy) or dd-mm(-yyyy)
    if (found == null) {
      // "." is deliberately not a separator: "12.50" is an amount, not a date.
      final m = RegExp(r'\b(\d{1,2})[/\-](\d{1,2})(?:[/\-](\d{2,4}))?\b').firstMatch(text);
      if (m != null) {
        final d = _build(now, int.parse(m.group(1)!), int.parse(m.group(2)!), m.group(3));
        if (d != null) {
          found = d.isSameDay(now) ? keepTime(d) : atNoon(d);
          text = cut(m);
        }
      }
    }

    // "5 dec", "5th december 2026"
    if (found == null) {
      final m = RegExp('\\b(\\d{1,2})(?:st|nd|rd|th)?\\s+($_monthPattern)\\b(?:\\s+(\\d{4}))?')
          .firstMatch(text);
      if (m != null) {
        final d = _build(now, int.parse(m.group(1)!), _months[m.group(2)]!, m.group(3));
        if (d != null) {
          found = d.isSameDay(now) ? keepTime(d) : atNoon(d);
          text = cut(m);
        }
      }
    }

    // "dec 5", "december 5th"
    if (found == null) {
      final m = RegExp('\\b($_monthPattern)\\s+(\\d{1,2})(?:st|nd|rd|th)?\\b(?:\\s+(\\d{4}))?')
          .firstMatch(text);
      if (m != null) {
        final d = _build(now, int.parse(m.group(2)!), _months[m.group(1)]!, m.group(3));
        if (d != null) {
          found = d.isSameDay(now) ? keepTime(d) : atNoon(d);
          text = cut(m);
        }
      }
    }

    // "on 5th" / "on the 5th" -> this month (or last month if in the future)
    if (found == null) {
      final m = RegExp(r'\bon (?:the )?(\d{1,2})(?:st|nd|rd|th)\b').firstMatch(text);
      if (m != null) {
        final day = int.parse(m.group(1)!);
        if (day >= 1 && day <= 31) {
          var d = DateMath.clampedDate(now.year, now.month, day);
          if (d.isAfter(now)) d = DateMath.clampedDate(now.year, now.month - 1, day);
          found = d.isSameDay(now) ? keepTime(d) : atNoon(d);
          text = cut(m);
        }
      }
    }

    return DateExtraction(found, text.replaceAll(RegExp(r'\s+'), ' ').trim());
  }

  static DateTime? _build(DateTime now, int day, int month, String? yearText) {
    if (month < 1 || month > 12 || day < 1 || day > 31) return null;
    var year = now.year;
    if (yearText != null) {
      year = int.parse(yearText);
      if (year < 100) year += 2000;
    }
    if (day > DateMath.daysInMonth(year, month)) return null;
    var d = DateTime(year, month, day);
    // An entry without a year that lands in the future means last year.
    if (yearText == null && d.isAfter(now.add(const Duration(days: 1)))) {
      d = DateTime(year - 1, month, day);
    }
    return d;
  }
}
