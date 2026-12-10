import '../../core/utils/date_utils.dart';
import '../entities/txn_type.dart';

class SmsParseResult {
  const SmsParseResult({
    required this.type,
    required this.amountMinor,
    required this.date,
    this.merchant,
    this.cardLast4,
    this.accountLast4,
    this.isCard = false,
    this.isDebitCard = false,
    this.isUpi = false,
  });

  final TxnType type;
  final int amountMinor;
  final DateTime date;
  final String? merchant;
  final String? cardLast4;
  final String? accountLast4;
  final bool isCard;
  final bool isDebitCard;
  final bool isUpi;
}

/// Regex based parser for Indian bank / card transaction SMS. 100% offline.
///
/// Designed to be conservative: anything that looks like an OTP, a promo,
/// a payment reminder or a failed transaction returns null.
abstract final class SmsParser {
  static final _reject = RegExp(
    r'\botp\b|one[\s-]time password|verification code|\bis your code\b|'
    r'will be debited|is due|due on|due by|due date|minimum (amount )?due|'
    r'statement (is )?generated|requested money|collect request|has requested|'
    r'pre-?approved|\boffer\b|\beligible\b|\bdeclined\b|\bfailed\b|unsuccessful|'
    r'insufficient|\bloan of up to\b|apply now|click here to claim',
    caseSensitive: false,
  );

  static final _debit = RegExp(
    r'\b(debited|spent|paid|withdrawn|withdrawal|purchase|purchased|sent|'
    r'transferred|deducted|charged|used at|used for|dr)\b',
    caseSensitive: false,
  );

  static final _credit = RegExp(
    r'\b(credited|received|deposited|refund(?:ed)?|reversed|reversal|cashback|cr)\b',
    caseSensitive: false,
  );

  static final _amount = RegExp(
    r'(?:rs\.?|inr|₹)\s*([0-9]+(?:,[0-9]+)*(?:\.[0-9]{1,2})?)',
    caseSensitive: false,
  );

  static final _excludedAmountContext = RegExp(
    r'(bal|balance|avl|available|limit|outstanding|total due|min(imum)?\.? due)[^0-9]{0,12}$',
    caseSensitive: false,
  );

  static final _card = RegExp(
    r'\b(credit|debit)?\s*card\b[^0-9]{0,25}?(?:[x*]+)?\s*(\d{4})\b',
    caseSensitive: false,
  );

  static final _account = RegExp(
    r'\b(?:a/c|ac|acct|account)\b\.?\s*(?:no\.?|number)?\s*[x*.\s]*(\d{3,6})\b',
    caseSensitive: false,
  );

  static final _merchantPatterns = <(RegExp, TxnType?)>[
    (
      RegExp(
          r'\bat\s+([a-z0-9][a-z0-9 &._\-*/]{1,40}?)(?=\s+(?:on|via|using|for|ref|txn|avl|available|dated|at|from)\b|[.,;:()]|\s*$)',
          caseSensitive: false),
      null
    ),
    (
      RegExp(
          r'\b(?:to|towards)\s+(?:vpa\s+)?([a-z0-9][a-z0-9 &._\-@]{1,40}?)(?=\s+(?:on|via|ref|upi|for|avl|from|by|is)\b|[,;:()]|\.\s|\s*$)',
          caseSensitive: false),
      TxnType.expense
    ),
    (
      RegExp(
          r'\b(?:from|by)\s+(?:vpa\s+)?([a-z0-9][a-z0-9 &._\-@]{1,40}?)(?=\s+(?:on|via|ref|upi|avl|to|from|by|is)\b|[,;:()]|\.\s|\s*$)',
          caseSensitive: false),
      TxnType.income
    ),
    (
      RegExp(r'\binfo[:\s]+([a-z0-9][a-z0-9 &._\-/*]{1,40}?)(?=[.,;]|\s*$)', caseSensitive: false),
      null
    ),
  ];

  static const _monthMap = {
    'jan': 1, 'feb': 2, 'mar': 3, 'apr': 4, 'may': 5, 'jun': 6,
    'jul': 7, 'aug': 8, 'sep': 9, 'oct': 10, 'nov': 11, 'dec': 12,
  };

  /// Fast pre-check used before full parsing.
  static bool looksLikeTransaction(String body) {
    if (_reject.hasMatch(body)) return false;
    return _amount.hasMatch(body) && (_debit.hasMatch(body) || _credit.hasMatch(body));
  }

  static SmsParseResult? parse(String body, {required DateTime receivedAt}) {
    final text = body.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (text.isEmpty || _reject.hasMatch(text)) return null;

    final debitMatch = _debit.firstMatch(text);
    final creditMatch = _credit.firstMatch(text);
    if (debitMatch == null && creditMatch == null) return null;
    final TxnType type;
    if (debitMatch != null && creditMatch != null) {
      type = debitMatch.start <= creditMatch.start ? TxnType.expense : TxnType.income;
    } else {
      type = debitMatch != null ? TxnType.expense : TxnType.income;
    }

    int? amountMinor;
    for (final m in _amount.allMatches(text)) {
      final before = text.substring(m.start < 30 ? 0 : m.start - 30, m.start);
      if (_excludedAmountContext.hasMatch(before)) continue;
      final value = double.tryParse(m.group(1)!.replaceAll(',', ''));
      if (value == null || value <= 0) continue;
      amountMinor = (value * 100).round();
      break;
    }
    if (amountMinor == null) return null;

    final lower = text.toLowerCase();
    final cardMatch = _card.firstMatch(text);
    final accountMatch = _account.firstMatch(text);
    final isUpi = lower.contains('upi') || lower.contains('vpa');

    return SmsParseResult(
      type: type,
      amountMinor: amountMinor,
      date: _extractDate(text, receivedAt) ?? receivedAt,
      merchant: _extractMerchant(text, type),
      cardLast4: cardMatch?.group(2),
      accountLast4: accountMatch?.group(1),
      isCard: cardMatch != null || lower.contains('credit card') || lower.contains('debit card'),
      isDebitCard: (cardMatch?.group(1)?.toLowerCase() == 'debit') || lower.contains('debit card'),
      isUpi: isUpi,
    );
  }

  static String? _extractMerchant(String text, TxnType type) {
    for (final (re, forType) in _merchantPatterns) {
      if (forType != null && forType != type) continue;
      for (final m in re.allMatches(text)) {
        final cleaned = _cleanMerchant(m.group(1)!);
        if (cleaned != null) return cleaned;
      }
    }
    return null;
  }

  static const _channelWords = {'upi', 'neft', 'imps', 'rtgs', 'net banking', 'netbanking', 'atm', 'pos'};

  static String? _cleanMerchant(String raw) {
    var s = raw.trim();
    // VPA: swiggy.upi@axis -> swiggy
    if (s.contains('@')) s = s.split('@').first.replaceAll(RegExp(r'[._\-]?(upi|pay|payu|rzp|razorpay)$', caseSensitive: false), '');
    s = s.replaceAll(RegExp(r'[._*\-/]+'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
    final lower = s.toLowerCase();
    if (s.length < 2) return null;
    if (RegExp(r'^\d+$').hasMatch(s)) return null;
    if (RegExp(r'^(your|a/?c|ac|acct|account|card|beneficiary|mobile|the|you)\b').hasMatch(lower)) {
      return null;
    }
    if (RegExp(r'x{2,}\d*').hasMatch(lower)) return null;
    if (_channelWords.contains(lower)) return null;
    // Keep short vowel-less acronyms (KFC, HP); title-case everything else.
    return s
        .split(' ')
        .take(4)
        .map((w) => w.length <= 3 && w == w.toUpperCase() && !RegExp('[AEIOU]').hasMatch(w)
            ? w
            : '${w[0].toUpperCase()}${w.substring(1).toLowerCase()}')
        .join(' ');
  }

  static DateTime? _extractDate(String text, DateTime receivedAt) {
    DateTime? candidate;

    // dd-mm-yy(yy) / dd/mm/yy(yy)
    var m = RegExp(r'\b(\d{1,2})[/\-.](\d{1,2})[/\-.](\d{2,4})\b').firstMatch(text);
    if (m != null) {
      candidate = _safe(int.parse(m.group(3)!), int.parse(m.group(2)!), int.parse(m.group(1)!));
    }

    // yyyy-mm-dd
    if (candidate == null) {
      m = RegExp(r'\b(\d{4})-(\d{2})-(\d{2})\b').firstMatch(text);
      if (m != null) {
        candidate = _safe(int.parse(m.group(1)!), int.parse(m.group(2)!), int.parse(m.group(3)!));
      }
    }

    // 05-Dec-24, 05 Dec 2024, 05Dec24
    if (candidate == null) {
      m = RegExp(r'\b(\d{1,2})[\s\-]?(jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]*[\s\-,]?(\d{2,4})?\b',
              caseSensitive: false)
          .firstMatch(text);
      if (m != null) {
        final month = _monthMap[m.group(2)!.toLowerCase()]!;
        final year = m.group(3) == null ? receivedAt.year : int.parse(m.group(3)!);
        candidate = _safe(year, month, int.parse(m.group(1)!));
      }
    }

    if (candidate == null) return null;
    // Sanity window: within 60 days before and 1 day after receipt.
    final diff = DateMath.daysBetween(candidate, receivedAt);
    if (diff < -1 || diff > 60) return null;
    if (candidate.isSameDay(receivedAt)) return receivedAt;
    return DateTime(candidate.year, candidate.month, candidate.day, 12);
  }

  static DateTime? _safe(int year, int month, int day) {
    if (year < 100) year += 2000;
    if (month < 1 || month > 12 || day < 1) return null;
    if (day > DateMath.daysInMonth(year, month)) return null;
    return DateTime(year, month, day);
  }
}
