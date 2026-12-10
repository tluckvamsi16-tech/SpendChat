import '../entities/category.dart';
import '../entities/misc_entities.dart';
import '../entities/txn_type.dart';

class CategoryMatch {
  const CategoryMatch(this.categoryKey, {this.keyword, this.learned = false});
  final String categoryKey;
  final String? keyword;
  final bool learned;
}

/// Offline category detection: learned rules first, then built-in keywords.
/// Longest matching phrase wins so "credit card bill" beats "bill".
class CategoryMatcher {
  CategoryMatcher({List<MerchantRule> rules = const []})
      : _rules = [...rules]..sort((a, b) => b.keyword.length.compareTo(a.keyword.length));

  final List<MerchantRule> _rules;

  static const _stopWords = {
    'spent', 'spend', 'paid', 'pay', 'for', 'on', 'at', 'to', 'from', 'received',
    'receive', 'got', 'rs', 'inr', 'rupees', 'rupee', 'the', 'a', 'an', 'my', 'of',
    'bought', 'buy', 'purchased', 'gave', 'credited', 'debited', 'earned', 'via',
    'by', 'using', 'with', 'in', 'and', 'some', 'me', 'i', 'was', 'is', 'it',
    'today', 'yesterday', 'just', 'amount', 'expense', 'income', 'towards',
  };

  CategoryMatch? match(String text, {TxnType? type}) {
    final padded = ' ${normalize(text)} ';
    if (padded.trim().isEmpty) return null;

    for (final rule in _rules) {
      if (!padded.contains(' ${rule.keyword} ')) continue;
      final ruleIsIncome = Categories.isIncome(rule.categoryKey);
      if (type != null && (type == TxnType.income) != ruleIsIncome) continue;
      return CategoryMatch(rule.categoryKey, keyword: rule.keyword, learned: true);
    }

    CategoryDef? best;
    String? bestKeyword;
    for (final cat in Categories.all) {
      if (type != null && cat.type != type) continue;
      for (final kw in cat.keywords) {
        final hit = padded.contains(' $kw ') || padded.contains(' ${kw}s ');
        if (hit && (bestKeyword == null || kw.length > bestKeyword.length)) {
          best = cat;
          bestKeyword = kw;
        }
      }
    }
    if (best == null) return null;
    return CategoryMatch(best.key, keyword: bestKeyword);
  }

  /// Lowercase, strip punctuation, collapse whitespace.
  static String normalize(String s) => s
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9 ]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  /// Derives the keyword to remember for a merchant / note, e.g.
  /// "Paid at SWIGGY BANGALORE" -> "swiggy bangalore". Returns null when
  /// nothing meaningful is left.
  static String? keywordFor(String? text) {
    if (text == null) return null;
    final words = normalize(text)
        .split(' ')
        .where((w) => w.length > 1 && !_stopWords.contains(w) && !RegExp(r'^\d+$').hasMatch(w))
        .take(3)
        .toList();
    if (words.isEmpty) return null;
    final kw = words.join(' ');
    return kw.length < 3 ? null : kw;
  }

  /// Removes filler words for display purposes.
  static String stripFiller(String text) => text
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty && !_stopWords.contains(w.toLowerCase()))
      .join(' ');
}
