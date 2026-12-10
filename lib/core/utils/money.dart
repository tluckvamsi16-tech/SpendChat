import 'package:intl/intl.dart';

/// Money helpers. All amounts are integers in minor units (1 rupee = 100).
abstract final class Money {
  /// Display symbol, configurable from settings.
  static String symbol = '₹';

  static final NumberFormat _whole = NumberFormat('#,##,##0', 'en_IN');
  static final NumberFormat _fraction = NumberFormat('#,##,##0.00', 'en_IN');

  /// ₹1,00,000 / ₹1,234.50
  static String format(int minor, {bool signed = false, bool withSymbol = true}) {
    final negative = minor < 0;
    final abs = minor.abs();
    final value = abs / 100;
    final body = abs % 100 == 0 ? _whole.format(value) : _fraction.format(value);
    final sign = negative ? '-' : (signed && minor > 0 ? '+' : '');
    return '$sign${withSymbol ? symbol : ''}$body';
  }

  /// Short form for charts: ₹1.2L, ₹45K, ₹950.
  static String compact(int minor) {
    final negative = minor < 0;
    final v = minor.abs() / 100;
    String body;
    if (v >= 10000000) {
      body = '${_trim(v / 10000000)}Cr';
    } else if (v >= 100000) {
      body = '${_trim(v / 100000)}L';
    } else if (v >= 1000) {
      body = '${_trim(v / 1000)}K';
    } else {
      body = v.toStringAsFixed(0);
    }
    return '${negative ? '-' : ''}$symbol$body';
  }

  static String _trim(double v) {
    final s = v.toStringAsFixed(1);
    return s.endsWith('.0') ? s.substring(0, s.length - 2) : s;
  }

  /// Plain decimal used for CSV export and form fields: 1234.5 -> "1234.50".
  static String plain(int minor) {
    final abs = minor.abs();
    final s = '${abs ~/ 100}.${(abs % 100).toString().padLeft(2, '0')}';
    return minor < 0 ? '-$s' : s;
  }

  /// Text for editing fields: drops ".00".
  static String editable(int minor) {
    if (minor % 100 == 0) return '${minor ~/ 100}';
    return plain(minor);
  }

  /// Parses user input like "1,200", "₹ 450.5", "1200.75" into minor units.
  static int? parse(String input) {
    final cleaned = input.replaceAll(RegExp(r'[^0-9.]'), '');
    if (cleaned.isEmpty) return null;
    if ('.'.allMatches(cleaned).length > 1) return null;
    final value = double.tryParse(cleaned);
    if (value == null || value.isNaN || value.isInfinite) return null;
    return (value * 100).round();
  }

  static int fromDouble(double value) => (value * 100).round();

  /// Maximum single amount accepted: ₹100 crore. Guards against typos.
  static const int maxMinor = 100000000000;
}
