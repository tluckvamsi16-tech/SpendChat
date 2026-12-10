/// Direction of money movement.
enum TxnType {
  income,
  expense;

  static TxnType parse(String? value) =>
      value == 'income' ? TxnType.income : TxnType.expense;

  String get label => this == TxnType.income ? 'Income' : 'Expense';
}

/// Where a transaction came from. Useful for analytics and debugging.
enum TxnSource {
  chat,
  voice,
  manual,
  sms,
  recurring,
  emi,
  bill,
  restore;

  static TxnSource parse(String? value) => TxnSource.values.firstWhere(
        (e) => e.name == value,
        orElse: () => TxnSource.manual,
      );
}
