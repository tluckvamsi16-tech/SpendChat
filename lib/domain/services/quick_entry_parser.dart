import '../entities/category.dart';
import '../entities/credit_card.dart';
import '../entities/misc_entities.dart';
import '../entities/payment_method.dart';
import '../entities/txn_type.dart';
import 'category_matcher.dart';
import 'date_extractor.dart';
import 'number_words.dart';

/// Result of parsing a free-text entry such as "Fuel 1200" or
/// "spent 300 on lunch yesterday via upi".
class ParsedEntry {
  const ParsedEntry({
    required this.type,
    required this.amountMinor,
    required this.categoryKey,
    required this.note,
    required this.date,
    this.paymentMethod,
    this.cardId,
    this.learnedCategory = false,
    this.learnKeyword,
    this.dateWasExplicit = false,
  });

  final TxnType type;
  final int amountMinor;
  final String categoryKey;
  final String note;
  final DateTime date;

  /// Null when the text did not mention a payment method.
  final PaymentMethod? paymentMethod;
  final int? cardId;
  final bool learnedCategory;
  final String? learnKeyword;
  final bool dateWasExplicit;
}

/// Pure, synchronous and fully offline. Runs on every keystroke for the
/// live preview, so it must stay cheap.
class QuickEntryParser {
  QuickEntryParser({List<MerchantRule> rules = const [], this.cards = const []})
      : _matcher = CategoryMatcher(rules: rules);

  final CategoryMatcher _matcher;
  final List<CreditCard> cards;

  static const _incomeWords = {
    'received', 'receive', 'got', 'credited', 'earned', 'income', 'refund',
    'refunded', 'cashback', 'reimbursement', 'reimbursed', 'sold', 'deposit',
    'deposited', 'won',
  };
  static const _expenseWords = {
    'spent', 'spend', 'paid', 'pay', 'bought', 'buy', 'purchased', 'gave',
    'debited', 'lent', 'donated',
  };

  // Ordered longest-first so "credit card" wins over "card".
  static const _methodPhrases = <String, PaymentMethod>{
    'credit card': PaymentMethod.creditCard,
    'debit card': PaymentMethod.debitCard,
    'net banking': PaymentMethod.bank,
    'netbanking': PaymentMethod.bank,
    'bank transfer': PaymentMethod.bank,
    'google pay': PaymentMethod.upi,
    'phone pe': PaymentMethod.upi,
    'phonepe': PaymentMethod.upi,
    'paytm': PaymentMethod.upi,
    'gpay': PaymentMethod.upi,
    'bhim': PaymentMethod.upi,
    'upi': PaymentMethod.upi,
    'neft': PaymentMethod.bank,
    'imps': PaymentMethod.bank,
    'rtgs': PaymentMethod.bank,
    'cash': PaymentMethod.cash,
    'bank': PaymentMethod.bank,
    'card': PaymentMethod.creditCard,
  };

  static final _amountRe = RegExp(
    r'(?<![\w.])(₹|rs\.?|inr)?\s*(\d+(?:,\d+)*(?:\.\d{1,2})?)\s*(k|lakhs?|lacs?)?(?![a-z0-9])',
    caseSensitive: false,
  );

  ParsedEntry? parse(String input, {DateTime? now}) {
    final clock = now ?? DateTime.now();
    final trimmed = input.trim();
    if (trimmed.isEmpty) return null;

    var text = NumberWords.replaceInText(trimmed.toLowerCase());
    text = text.replaceAll('rupees', ' ').replaceAll('rupee', ' ');

    // 1. Date
    final dateResult = DateExtractor.extract(text, clock);
    text = ' ${dateResult.remaining} ';

    // 2. Payment method & card
    PaymentMethod? method;
    int? cardId;
    final cardHit = _matchCard(text);
    if (cardHit != null) {
      method = PaymentMethod.creditCard;
      cardId = cardHit.$1.id;
      text = text.replaceFirst(RegExp('\\b${RegExp.escape(cardHit.$2)}\\b'), ' ');
    }
    for (final entry in _methodPhrases.entries) {
      final re = RegExp('\\b(?:via |by |using |with |through |on )?${RegExp.escape(entry.key)}\\b');
      if (re.hasMatch(text)) {
        final candidate = entry.value;
        // "debit card" with a matched credit card name: trust explicit words.
        if (method == null || candidate == PaymentMethod.debitCard) {
          method = candidate;
          if (candidate != PaymentMethod.creditCard) cardId = null;
        }
        text = text.replaceFirst(re, ' ');
        break;
      }
    }
    if (method == PaymentMethod.creditCard && cardId == null && cards.length == 1) {
      cardId = cards.first.id;
    }

    // 3. Amount
    final candidates = <_Amount>[];
    for (final m in _amountRe.allMatches(text)) {
      final raw = m.group(2)!.replaceAll(',', '');
      final value = double.tryParse(raw);
      if (value == null || value <= 0) continue;
      final suffix = m.group(3)?.toLowerCase();
      final multiplier = suffix == null
          ? 1
          : suffix.startsWith('k')
              ? 1000
              : 100000;
      candidates.add(_Amount(
        minor: (value * multiplier * 100).round(),
        hasCurrency: m.group(1) != null || suffix != null,
        start: m.start,
        end: m.end,
      ));
    }
    if (candidates.isEmpty) return null;
    candidates.sort((a, b) {
      if (a.hasCurrency != b.hasCurrency) return a.hasCurrency ? -1 : 1;
      return b.minor.compareTo(a.minor);
    });
    final amount = candidates.first;
    if (amount.minor <= 0) return null;
    text = text.replaceRange(amount.start, amount.end, ' ');
    text = text.replaceAll(RegExp(r'(₹|\brs\.?|\binr\b)'), ' ');

    // 4. Direction hints
    final words = CategoryMatcher.normalize(text).split(' ').where((w) => w.isNotEmpty).toList();
    final incomeHint = words.any(_incomeWords.contains);
    final expenseHint = words.any(_expenseWords.contains);
    TxnType? typeHint;
    if (incomeHint && !expenseHint) typeHint = TxnType.income;
    if (expenseHint && !incomeHint) typeHint = TxnType.expense;

    // 5. Description & category
    final description = CategoryMatcher.stripFiller(
      text.replaceAll(RegExp(r'[^\w\s&\-]'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim(),
    );
    final match = _matcher.match(description, type: typeHint) ??
        (typeHint == null ? null : _matcher.match(description));
    TxnType type;
    String category;
    if (match != null) {
      final matchedIncome = Categories.isIncome(match.categoryKey);
      type = typeHint ?? (matchedIncome ? TxnType.income : TxnType.expense);
      category = (type == TxnType.income) == matchedIncome
          ? match.categoryKey
          : Categories.fallback(type);
    } else {
      type = typeHint ?? TxnType.expense;
      category = Categories.fallback(type);
    }

    final note = description.isEmpty ? Categories.byKey(category).label : _titleCase(description);

    return ParsedEntry(
      type: type,
      amountMinor: amount.minor,
      categoryKey: category,
      note: note,
      date: dateResult.date ?? clock,
      dateWasExplicit: dateResult.date != null,
      paymentMethod: method,
      cardId: cardId,
      learnedCategory: match?.learned ?? false,
      learnKeyword: CategoryMatcher.keywordFor(description),
    );
  }

  /// Finds a card by last 4 digits, nickname or bank name.
  (CreditCard, String)? _matchCard(String text) {
    for (final card in cards) {
      final tokens = <String>{
        if (card.last4 != null && card.last4!.length == 4) card.last4!,
        if (card.bank != null && card.bank!.trim().length >= 2) card.bank!.trim().toLowerCase(),
        ...card.nickname
            .toLowerCase()
            .split(RegExp(r'\s+'))
            .where((w) => w.length >= 3 && !{'card', 'credit', 'bank', 'my'}.contains(w)),
      };
      for (final token in tokens) {
        if (RegExp('\\b${RegExp.escape(token)}\\b').hasMatch(text)) {
          // Last-4 must be accompanied by the word "card" to avoid amounts.
          if (token == card.last4 && !text.contains('card')) continue;
          return (card, token);
        }
      }
    }
    return null;
  }

  static String _titleCase(String s) => s
      .split(' ')
      .where((w) => w.isNotEmpty)
      .map((w) => '${w[0].toUpperCase()}${w.substring(1)}')
      .join(' ');
}

class _Amount {
  const _Amount({required this.minor, required this.hasCurrency, required this.start, required this.end});
  final int minor;
  final bool hasCurrency;
  final int start;
  final int end;
}
