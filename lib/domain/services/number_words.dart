/// Converts spoken number words to digits so voice input like
/// "spent two hundred fifty on lunch" or "salary fifty thousand" parses.
abstract final class NumberWords {
  static const _small = <String, int>{
    'zero': 0, 'one': 1, 'two': 2, 'three': 3, 'four': 4, 'five': 5, 'six': 6,
    'seven': 7, 'eight': 8, 'nine': 9, 'ten': 10, 'eleven': 11, 'twelve': 12,
    'thirteen': 13, 'fourteen': 14, 'fifteen': 15, 'sixteen': 16,
    'seventeen': 17, 'eighteen': 18, 'nineteen': 19, 'twenty': 20,
    'thirty': 30, 'forty': 40, 'fifty': 50, 'sixty': 60, 'seventy': 70,
    'eighty': 80, 'ninety': 90,
  };

  static const _scales = <String, int>{
    'thousand': 1000,
    'k': 1000,
    'lakh': 100000,
    'lakhs': 100000,
    'lac': 100000,
    'lacs': 100000,
    'crore': 10000000,
    'crores': 10000000,
  };

  static bool _isNumberWord(String w) =>
      _small.containsKey(w) || w == 'hundred' || _scales.containsKey(w);

  /// Replaces number-word sequences inside [input] with their digit value.
  /// Also handles "5 thousand" and "1.5 lakh". Input should be lowercase.
  static String replaceInText(String input) {
    final tokens = input.split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();
    final out = <String>[];
    var i = 0;
    while (i < tokens.length) {
      final t = tokens[i];

      // "5 thousand", "1.5 lakh", "2 crore"
      final numeric = double.tryParse(t.replaceAll(',', ''));
      if (numeric != null && i + 1 < tokens.length && _scales.containsKey(tokens[i + 1])) {
        out.add(_fmt(numeric * _scales[tokens[i + 1]]!));
        i += 2;
        continue;
      }

      if (!_small.containsKey(t) && t != 'hundred') {
        out.add(t);
        i++;
        continue;
      }

      var total = 0;
      var current = 0;
      var consumed = 0;
      var j = i;
      while (j < tokens.length) {
        final w = tokens[j];
        if (w == 'and' && j + 1 < tokens.length && _isNumberWord(tokens[j + 1]) && consumed > 0) {
          j++;
          continue;
        }
        if (_small.containsKey(w)) {
          current += _small[w]!;
        } else if (w == 'hundred') {
          current = (current == 0 ? 1 : current) * 100;
        } else if (_scales.containsKey(w) && consumed > 0) {
          total += (current == 0 ? 1 : current) * _scales[w]!;
          current = 0;
        } else {
          break;
        }
        consumed++;
        j++;
      }
      // "one coffee 50" becomes "1 coffee 50"; the amount picker prefers
      // the larger / currency-marked number, so articles are harmless.
      out.add('${total + current}');
      i = j;
    }
    return out.join(' ');
  }

  static String _fmt(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(2);
}
