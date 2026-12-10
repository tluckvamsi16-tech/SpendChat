import '../../core/utils/date_utils.dart';
import '../entities/payment_method.dart';
import '../entities/transaction_entry.dart';
import '../entities/txn_type.dart';

class PeriodSummary {
  const PeriodSummary({
    required this.incomeMinor,
    required this.expenseMinor,
    required this.cardPaymentsMinor,
    required this.count,
  });

  final int incomeMinor;
  final int expenseMinor;
  final int cardPaymentsMinor;
  final int count;

  int get netMinor => incomeMinor - expenseMinor;

  /// Share of income saved, or null when there was no income.
  double? get savingsRate => incomeMinor <= 0 ? null : netMinor / incomeMinor;

  static const empty = PeriodSummary(incomeMinor: 0, expenseMinor: 0, cardPaymentsMinor: 0, count: 0);
}

class CategoryTotal {
  const CategoryTotal({
    required this.categoryKey,
    required this.amountMinor,
    required this.count,
    required this.share,
  });
  final String categoryKey;
  final int amountMinor;
  final int count;

  /// 0.0 - 1.0 share of the period total.
  final double share;
}

class MonthTotals {
  const MonthTotals({required this.month, required this.incomeMinor, required this.expenseMinor});
  final DateTime month;
  final int incomeMinor;
  final int expenseMinor;
  int get netMinor => incomeMinor - expenseMinor;
}

/// Pure aggregation functions shared by Dashboard, Reports and Analytics.
/// Credit-card bill payments are excluded from expenses everywhere
/// because the purchases were already counted when made.
abstract final class ReportsEngine {
  static PeriodSummary summarize(Iterable<TransactionEntry> txns) {
    var income = 0, expense = 0, cardPayments = 0, count = 0;
    for (final t in txns) {
      count++;
      if (t.isIncome) {
        income += t.amountMinor;
      } else if (t.isCardBillPayment) {
        cardPayments += t.amountMinor;
      } else {
        expense += t.amountMinor;
      }
    }
    return PeriodSummary(
      incomeMinor: income,
      expenseMinor: expense,
      cardPaymentsMinor: cardPayments,
      count: count,
    );
  }

  static List<CategoryTotal> byCategory(Iterable<TransactionEntry> txns, TxnType type) {
    final totals = <String, int>{};
    final counts = <String, int>{};
    var sum = 0;
    for (final t in txns) {
      if (t.type != type || t.isCardBillPayment) continue;
      totals[t.categoryKey] = (totals[t.categoryKey] ?? 0) + t.amountMinor;
      counts[t.categoryKey] = (counts[t.categoryKey] ?? 0) + 1;
      sum += t.amountMinor;
    }
    final list = totals.entries
        .map((e) => CategoryTotal(
              categoryKey: e.key,
              amountMinor: e.value,
              count: counts[e.key] ?? 0,
              share: sum == 0 ? 0 : e.value / sum,
            ))
        .toList()
      ..sort((a, b) => b.amountMinor.compareTo(a.amountMinor));
    return list;
  }

  static Map<PaymentMethod, int> expenseByPaymentMethod(Iterable<TransactionEntry> txns) {
    final map = <PaymentMethod, int>{};
    for (final t in txns) {
      if (!t.isExpense || t.isCardBillPayment) continue;
      map[t.paymentMethod] = (map[t.paymentMethod] ?? 0) + t.amountMinor;
    }
    return Map.fromEntries(map.entries.toList()..sort((a, b) => b.value.compareTo(a.value)));
  }

  /// One value per day of [month] (index 0 = day 1).
  static List<int> dailyTotals(Iterable<TransactionEntry> txns, DateTime month, TxnType type) {
    final days = DateMath.daysInMonth(month.year, month.month);
    final out = List<int>.filled(days, 0);
    for (final t in txns) {
      if (t.type != type || t.isCardBillPayment) continue;
      if (t.date.year != month.year || t.date.month != month.month) continue;
      out[t.date.day - 1] += t.amountMinor;
    }
    return out;
  }

  /// Twelve months of [year].
  static List<MonthTotals> monthly(Iterable<TransactionEntry> txns, int year) {
    final income = List<int>.filled(12, 0);
    final expense = List<int>.filled(12, 0);
    for (final t in txns) {
      if (t.date.year != year || t.isCardBillPayment) continue;
      if (t.isIncome) {
        income[t.date.month - 1] += t.amountMinor;
      } else {
        expense[t.date.month - 1] += t.amountMinor;
      }
    }
    return List.generate(
      12,
      (i) => MonthTotals(month: DateTime(year, i + 1), incomeMinor: income[i], expenseMinor: expense[i]),
    );
  }

  /// Monthly totals for the [count] months ending with [lastMonth].
  static List<MonthTotals> trailingMonths(
      Iterable<TransactionEntry> txns, DateTime lastMonth, int count) {
    final start = DateTime(lastMonth.year, lastMonth.month - count + 1);
    final buckets = <String, List<int>>{};
    for (var i = 0; i < count; i++) {
      buckets[DateMath.monthKey(DateTime(start.year, start.month + i))] = [0, 0];
    }
    for (final t in txns) {
      if (t.isCardBillPayment) continue;
      final b = buckets[DateMath.monthKey(t.date)];
      if (b == null) continue;
      if (t.isIncome) {
        b[0] += t.amountMinor;
      } else {
        b[1] += t.amountMinor;
      }
    }
    return List.generate(count, (i) {
      final m = DateTime(start.year, start.month + i);
      final b = buckets[DateMath.monthKey(m)]!;
      return MonthTotals(month: m, incomeMinor: b[0], expenseMinor: b[1]);
    });
  }

  /// Credit card spend per card id.
  static Map<int, int> cardSpend(Iterable<TransactionEntry> txns) {
    final map = <int, int>{};
    for (final t in txns) {
      if (!t.isExpense || t.isCardBillPayment) continue;
      if (t.paymentMethod != PaymentMethod.creditCard || t.cardId == null) continue;
      map[t.cardId!] = (map[t.cardId!] ?? 0) + t.amountMinor;
    }
    return map;
  }

  /// Monthly credit-card spend (all cards, or one card) for trailing months.
  static List<MonthTotals> cardTrend(
      Iterable<TransactionEntry> txns, DateTime lastMonth, int count, {int? cardId}) {
    final filtered = txns.where((t) =>
        t.isExpense &&
        !t.isCardBillPayment &&
        t.paymentMethod == PaymentMethod.creditCard &&
        (cardId == null || t.cardId == cardId));
    return trailingMonths(filtered, lastMonth, count);
  }

  /// Percentage change from [previous] to [current]; null if no baseline.
  static double? percentChange(int current, int previous) {
    if (previous == 0) return null;
    return (current - previous) / previous;
  }

  static int averageDaily(int totalMinor, DateTime from, DateTime to) {
    final days = DateMath.daysBetween(from, to) + 1;
    return days <= 0 ? 0 : (totalMinor / days).round();
  }
}
