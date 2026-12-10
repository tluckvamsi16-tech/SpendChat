class CreditCard {
  const CreditCard({
    this.id,
    required this.nickname,
    required this.creditLimitMinor,
    required this.statementDay,
    required this.dueDay,
    this.bank,
    this.last4,
    this.openingOutstandingMinor = 0,
    this.minimumDueMinor,
    this.archived = false,
    required this.createdAt,
  });

  final int? id;
  final String nickname;
  final String? bank;
  final String? last4;
  final int creditLimitMinor;

  /// Day of month the statement is generated (1-28 recommended).
  final int statementDay;

  /// Day of month the bill is due.
  final int dueDay;

  /// Outstanding amount at the moment the card was added to the app.
  final int openingOutstandingMinor;

  /// Optional manual override of the minimum due (from the bank statement).
  final int? minimumDueMinor;
  final bool archived;
  final DateTime createdAt;

  String get displayName =>
      last4 == null || last4!.isEmpty ? nickname : '$nickname •• $last4';

  CreditCard copyWith({
    int? id,
    String? nickname,
    String? bank,
    String? last4,
    int? creditLimitMinor,
    int? statementDay,
    int? dueDay,
    int? openingOutstandingMinor,
    int? minimumDueMinor,
    bool clearMinimumDue = false,
    bool? archived,
  }) {
    return CreditCard(
      id: id ?? this.id,
      nickname: nickname ?? this.nickname,
      bank: bank ?? this.bank,
      last4: last4 ?? this.last4,
      creditLimitMinor: creditLimitMinor ?? this.creditLimitMinor,
      statementDay: statementDay ?? this.statementDay,
      dueDay: dueDay ?? this.dueDay,
      openingOutstandingMinor: openingOutstandingMinor ?? this.openingOutstandingMinor,
      minimumDueMinor: clearMinimumDue ? null : (minimumDueMinor ?? this.minimumDueMinor),
      archived: archived ?? this.archived,
      createdAt: createdAt,
    );
  }
}

/// Computed state of a card at a point in time.
class CardStatus {
  const CardStatus({
    required this.card,
    required this.outstandingMinor,
    required this.availableMinor,
    required this.utilization,
    required this.totalSpendMinor,
    required this.cycleSpendMinor,
    required this.lastStatementDate,
    required this.nextStatementDate,
    required this.nextDueDate,
    required this.minimumDueMinor,
  });

  final CreditCard card;
  final int outstandingMinor;
  final int availableMinor;

  /// 0.0 - 1.0+ (can exceed 1 when over limit).
  final double utilization;
  final int totalSpendMinor;
  final int cycleSpendMinor;
  final DateTime lastStatementDate;
  final DateTime nextStatementDate;
  final DateTime nextDueDate;
  final int minimumDueMinor;

  int get utilizationPercent => (utilization * 100).round();
}
