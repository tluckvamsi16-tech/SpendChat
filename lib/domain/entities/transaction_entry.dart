import 'category.dart';
import 'payment_method.dart';
import 'txn_type.dart';

/// A single income or expense record. Amounts are stored in minor units
/// (paise / cents) to avoid floating point errors.
class TransactionEntry {
  const TransactionEntry({
    this.id,
    required this.type,
    required this.amountMinor,
    required this.categoryKey,
    required this.date,
    required this.paymentMethod,
    required this.source,
    required this.createdAt,
    required this.updatedAt,
    this.note,
    this.merchant,
    this.cardId,
    this.recurringId,
    this.emiId,
    this.deletedAt,
  });

  factory TransactionEntry.draft({
    required TxnType type,
    required int amountMinor,
    required String categoryKey,
    DateTime? date,
    PaymentMethod paymentMethod = PaymentMethod.cash,
    TxnSource source = TxnSource.manual,
    String? note,
    String? merchant,
    int? cardId,
    int? recurringId,
    int? emiId,
  }) {
    final now = DateTime.now();
    return TransactionEntry(
      type: type,
      amountMinor: amountMinor,
      categoryKey: categoryKey,
      date: date ?? now,
      paymentMethod: paymentMethod,
      source: source,
      note: note,
      merchant: merchant,
      cardId: cardId,
      recurringId: recurringId,
      emiId: emiId,
      createdAt: now,
      updatedAt: now,
    );
  }

  final int? id;
  final TxnType type;
  final int amountMinor;
  final String categoryKey;
  final String? note;
  final String? merchant;
  final DateTime date;
  final PaymentMethod paymentMethod;
  final int? cardId;
  final TxnSource source;
  final int? recurringId;
  final int? emiId;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;

  bool get isIncome => type == TxnType.income;
  bool get isExpense => type == TxnType.expense;

  /// Credit-card bill payments move money between your bank and your card.
  /// They reduce balance & card outstanding but are not new spending, so
  /// reports exclude them from expense totals to avoid double counting.
  bool get isCardBillPayment =>
      isExpense && categoryKey == Categories.creditCardBill;

  /// Signed amount from the perspective of the user's spendable balance.
  int get signedMinor => isIncome ? amountMinor : -amountMinor;

  String get displayTitle {
    final n = note?.trim();
    if (n != null && n.isNotEmpty) return n;
    final m = merchant?.trim();
    if (m != null && m.isNotEmpty) return m;
    return Categories.byKey(categoryKey).label;
  }

  TransactionEntry copyWith({
    int? id,
    TxnType? type,
    int? amountMinor,
    String? categoryKey,
    String? note,
    String? merchant,
    DateTime? date,
    PaymentMethod? paymentMethod,
    int? cardId,
    bool clearCard = false,
    TxnSource? source,
    int? recurringId,
    int? emiId,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return TransactionEntry(
      id: id ?? this.id,
      type: type ?? this.type,
      amountMinor: amountMinor ?? this.amountMinor,
      categoryKey: categoryKey ?? this.categoryKey,
      note: note ?? this.note,
      merchant: merchant ?? this.merchant,
      date: date ?? this.date,
      paymentMethod: paymentMethod ?? this.paymentMethod,
      cardId: clearCard ? null : (cardId ?? this.cardId),
      source: source ?? this.source,
      recurringId: recurringId ?? this.recurringId,
      emiId: emiId ?? this.emiId,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is TransactionEntry &&
      other.id == id &&
      other.updatedAt == updatedAt &&
      other.amountMinor == amountMinor &&
      other.categoryKey == categoryKey;

  @override
  int get hashCode => Object.hash(id, updatedAt, amountMinor, categoryKey);
}
