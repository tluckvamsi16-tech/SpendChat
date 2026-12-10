import 'package:spendchat/domain/entities/category.dart';
import 'package:spendchat/domain/entities/credit_card.dart';
import 'package:spendchat/domain/entities/payment_method.dart';
import 'package:spendchat/domain/entities/planning.dart';
import 'package:spendchat/domain/entities/transaction_entry.dart';
import 'package:spendchat/domain/entities/txn_type.dart';
import 'package:spendchat/domain/services/finance_math.dart';
import 'package:flutter_test/flutter_test.dart';

CreditCard card({int statement = 15, int due = 5, int limit = 10000000, int opening = 0}) => CreditCard(
      id: 1,
      nickname: 'HDFC',
      creditLimitMinor: limit,
      statementDay: statement,
      dueDay: due,
      openingOutstandingMinor: opening,
      createdAt: DateTime(2026),
    );

TransactionEntry txn(int amount,
        {TxnType type = TxnType.expense,
        PaymentMethod method = PaymentMethod.creditCard,
        String category = Categories.shopping,
        DateTime? date}) =>
    TransactionEntry.draft(
      type: type,
      amountMinor: amount,
      categoryKey: category,
      paymentMethod: method,
      cardId: 1,
      date: date ?? DateTime(2026, 12, 1),
    );

void main() {
  group('CardCalculator dates', () {
    test('due date after statement day falls in next month', () {
      final c = card(statement: 15, due: 5);
      expect(CardCalculator.lastStatementDate(c, DateTime(2026, 12, 9)), DateTime(2026, 11, 15));
      expect(CardCalculator.nextDueDate(c, DateTime(2026, 12, 3)), DateTime(2026, 12, 5));
      // After 5 Dec the next due date belongs to the 15 Dec statement.
      expect(CardCalculator.nextDueDate(c, DateTime(2026, 12, 9)), DateTime(2027, 1, 5));
    });

    test('due day later than statement day is same month', () {
      final c = card(statement: 1, due: 20);
      expect(CardCalculator.nextDueDate(c, DateTime(2026, 12, 9)), DateTime(2026, 12, 20));
    });

    test('day 31 is clamped in short months', () {
      final c = card(statement: 31, due: 20);
      expect(CardCalculator.lastStatementDate(c, DateTime(2027, 2, 28)), DateTime(2027, 2, 28));
    });
  });

  group('CardCalculator status', () {
    test('spec example: limit 1,00,000 used 35,000', () {
      final s = CardCalculator.status(card(), [txn(3500000)], DateTime(2026, 12, 9));
      expect(s.outstandingMinor, 3500000);
      expect(s.availableMinor, 6500000);
      expect(s.utilizationPercent, 35);
    });

    test('bill payments and refunds reduce outstanding', () {
      final s = CardCalculator.status(
        card(opening: 100000),
        [
          txn(3500000),
          txn(1000000, method: PaymentMethod.bank, category: Categories.creditCardBill),
          txn(50000, type: TxnType.income),
        ],
        DateTime(2026, 12, 9),
      );
      expect(s.outstandingMinor, 100000 + 3500000 - 1000000 - 50000);
      expect(s.totalSpendMinor, 3500000);
    });

    test('minimum due is 5% with a floor, or the manual override', () {
      final s = CardCalculator.status(card(), [txn(1000000)], DateTime(2026, 12, 9));
      expect(s.minimumDueMinor, 50000);
      final small = CardCalculator.status(card(), [txn(10000)], DateTime(2026, 12, 9));
      expect(small.minimumDueMinor, 10000); // never more than outstanding
      final manual = CardCalculator.status(card().copyWith(minimumDueMinor: 77700), [txn(1000000)], DateTime(2026, 12, 9));
      expect(manual.minimumDueMinor, 77700);
    });

    test('cycle spend counts only since last statement', () {
      final s = CardCalculator.status(
        card(statement: 15),
        [txn(10000, date: DateTime(2026, 11, 10)), txn(20000, date: DateTime(2026, 11, 20))],
        DateTime(2026, 12, 9),
      );
      expect(s.cycleSpendMinor, 20000);
    });
  });

  group('ScheduleMath', () {
    test('monthly keeps the anchor day', () {
      final feb = ScheduleMath.next(DateTime(2027, 1, 31), RepeatFrequency.monthly, anchorDay: 31)!;
      expect(feb, DateTime(2027, 2, 28));
      expect(ScheduleMath.next(feb, RepeatFrequency.monthly, anchorDay: 31), DateTime(2027, 3, 31));
    });
    test('weekly, daily, yearly, once', () {
      final d = DateTime(2026, 12, 30);
      expect(ScheduleMath.next(d, RepeatFrequency.daily, anchorDay: 30), DateTime(2026, 12, 31));
      expect(ScheduleMath.next(d, RepeatFrequency.weekly, anchorDay: 30), DateTime(2027, 1, 6));
      expect(ScheduleMath.next(DateTime(2028, 2, 29), RepeatFrequency.yearly, anchorDay: 29), DateTime(2029, 2, 28));
      expect(ScheduleMath.next(d, RepeatFrequency.once, anchorDay: 30), isNull);
    });
  });

  group('UpcomingCalculator', () {
    test('merges and sorts items within the horizon', () {
      final now = DateTime(2026, 12, 9);
      final items = UpcomingCalculator.compute(
        bills: [
          Bill(id: 1, name: 'Electricity', kind: BillKind.electricity, nextDueDate: DateTime(2026, 12, 20),
              frequency: RepeatFrequency.monthly, anchorDay: 20, createdAt: now),
          Bill(id: 2, name: 'Far away', kind: BillKind.water, nextDueDate: DateTime(2027, 3, 1),
              frequency: RepeatFrequency.monthly, anchorDay: 1, createdAt: now),
        ],
        cards: [CardCalculator.status(card(statement: 1, due: 12), [txn(500000)], now)],
        emis: [
          Emi(id: 3, name: 'Phone', kind: EmiKind.creditCard, monthlyMinor: 300000, totalMonths: 12,
              remainingMonths: 4, nextDueDate: DateTime(2026, 12, 15), anchorDay: 15, createdAt: now),
        ],
        recurring: const [],
        now: now,
      );
      expect(items.map((i) => i.title).toList(), ['HDFC bill', 'Phone', 'Electricity']);
      expect(items.first.daysUntil(now), 3);
    });
  });
}
