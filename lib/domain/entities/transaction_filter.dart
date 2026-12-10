import 'payment_method.dart';
import 'txn_type.dart';

/// Immutable filter used by the transaction list and exports.
class TransactionFilter {
  const TransactionFilter({
    this.search,
    this.from,
    this.to,
    this.categories = const {},
    this.methods = const {},
    this.cardId,
    this.type,
    this.limit = 300,
  });

  final String? search;
  final DateTime? from;
  final DateTime? to;
  final Set<String> categories;
  final Set<PaymentMethod> methods;
  final int? cardId;
  final TxnType? type;
  final int limit;

  int get activeCount =>
      (from != null || to != null ? 1 : 0) +
      (categories.isNotEmpty ? 1 : 0) +
      (methods.isNotEmpty ? 1 : 0) +
      (cardId != null ? 1 : 0) +
      (type != null ? 1 : 0);

  TransactionFilter copyWith({
    String? search,
    DateTime? from,
    DateTime? to,
    bool clearDates = false,
    Set<String>? categories,
    Set<PaymentMethod>? methods,
    int? cardId,
    bool clearCard = false,
    TxnType? type,
    bool clearType = false,
    int? limit,
  }) {
    return TransactionFilter(
      search: search ?? this.search,
      from: clearDates ? null : (from ?? this.from),
      to: clearDates ? null : (to ?? this.to),
      categories: categories ?? this.categories,
      methods: methods ?? this.methods,
      cardId: clearCard ? null : (cardId ?? this.cardId),
      type: clearType ? null : (type ?? this.type),
      limit: limit ?? this.limit,
    );
  }

  /// Returns a filter with everything cleared except the search text.
  TransactionFilter cleared() => TransactionFilter(search: search);

  @override
  bool operator ==(Object other) =>
      other is TransactionFilter &&
      other.search == search &&
      other.from == from &&
      other.to == to &&
      _setEq(other.categories, categories) &&
      _setEq(other.methods, methods) &&
      other.cardId == cardId &&
      other.type == type &&
      other.limit == limit;

  static bool _setEq<T>(Set<T> a, Set<T> b) =>
      a.length == b.length && a.containsAll(b);

  @override
  int get hashCode => Object.hash(search, from, to, Object.hashAllUnordered(categories),
      Object.hashAllUnordered(methods), cardId, type, limit);
}
