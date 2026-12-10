import 'package:spendchat/domain/entities/category.dart';
import 'package:spendchat/domain/entities/payment_method.dart';
import 'package:spendchat/domain/entities/transaction_entry.dart';
import 'package:spendchat/domain/entities/txn_type.dart';
import 'package:spendchat/domain/services/reports_engine.dart';
import 'package:flutter_test/flutter_test.dart';

TransactionEntry t(int rupees, String cat, DateTime d,
        {TxnType type = TxnType.expense, PaymentMethod m = PaymentMethod.upi, int? cardId}) =>
    TransactionEntry.draft(
      type: type,
      amountMinor: rupees * 100,
      categoryKey: cat,
      date: d,
      paymentMethod: m,
      cardId: cardId,
    );

void main() {
  final dec = DateTime(2026, 12);
  final txns = [
    t(50000, Categories.salary, DateTime(2026, 12, 1), type: TxnType.income, m: PaymentMethod.bank),
    t(15000, Categories.rent, DateTime(2026, 12, 2), m: PaymentMethod.bank),
    t(250, Categories.food, DateTime(2026, 12, 2)),
    t(750, Categories.food, DateTime(2026, 12, 3)),
    t(2000, Categories.shopping, DateTime(2026, 12, 3), m: PaymentMethod.creditCard, cardId: 7),
    // Paying the card bill must not count as spending again.
    t(2000, Categories.creditCardBill, DateTime(2026, 12, 4), m: PaymentMethod.bank, cardId: 7),
    t(1200, Categories.fuel, DateTime(2026, 11, 28)),
  ];

  test('summarize excludes card bill payments from expenses', () {
    final s = ReportsEngine.summarize(txns.where((x) => x.date.month == 12));
    expect(s.incomeMinor, 5000000);
    expect(s.expenseMinor, (15000 + 250 + 750 + 2000) * 100);
    expect(s.cardPaymentsMinor, 200000);
    expect(s.netMinor, (50000 - 18000) * 100);
    expect(s.savingsRate, closeTo(0.64, 0.0001));
  });

  test('byCategory sorted with shares', () {
    final list = ReportsEngine.byCategory(txns.where((x) => x.date.month == 12), TxnType.expense);
    expect(list.map((c) => c.categoryKey).toList(),
        [Categories.rent, Categories.shopping, Categories.food]);
    expect(list[2].count, 2);
    expect(list.fold<double>(0, (s, c) => s + c.share), closeTo(1, 1e-9));
  });

  test('daily totals for a month', () {
    final daily = ReportsEngine.dailyTotals(txns, dec, TxnType.expense);
    expect(daily.length, 31);
    expect(daily[1], (15000 + 250) * 100);
    expect(daily[3], 0); // card bill payment day
  });

  test('monthly and trailing months', () {
    final months = ReportsEngine.monthly(txns, 2026);
    expect(months[10].expenseMinor, 120000);
    expect(months[11].incomeMinor, 5000000);
    final trailing = ReportsEngine.trailingMonths(txns, dec, 3);
    expect(trailing.map((m) => m.month.month).toList(), [10, 11, 12]);
    expect(trailing[1].expenseMinor, 120000);
  });

  test('card spend and payment method breakdown', () {
    expect(ReportsEngine.cardSpend(txns), {7: 200000});
    final byMethod = ReportsEngine.expenseByPaymentMethod(txns.where((x) => x.date.month == 12));
    expect(byMethod.keys.first, PaymentMethod.bank);
    expect(byMethod[PaymentMethod.creditCard], 200000);
  });

  test('percent change', () {
    expect(ReportsEngine.percentChange(150, 100), closeTo(0.5, 1e-9));
    expect(ReportsEngine.percentChange(100, 0), isNull);
  });
}
