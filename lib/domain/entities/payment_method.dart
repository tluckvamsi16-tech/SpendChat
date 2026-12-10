enum PaymentMethod {
  cash('cash', 'Cash'),
  bank('bank', 'Bank Account'),
  upi('upi', 'UPI'),
  creditCard('credit_card', 'Credit Card'),
  debitCard('debit_card', 'Debit Card');

  const PaymentMethod(this.key, this.label);

  /// Stable value persisted in SQLite. Never change existing keys.
  final String key;
  final String label;

  static PaymentMethod parse(String? key) => PaymentMethod.values.firstWhere(
        (e) => e.key == key,
        orElse: () => PaymentMethod.cash,
      );
}
