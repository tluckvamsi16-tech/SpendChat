import 'dart:math' as math;

import '../../core/utils/date_utils.dart';
import '../entities/credit_card.dart';
import '../entities/payment_method.dart';
import '../entities/planning.dart';
import '../entities/transaction_entry.dart';

/// Credit card cycle and balance calculations.
abstract final class CardCalculator {
  /// Most recent statement date on or before [now].
  static DateTime lastStatementDate(CreditCard card, DateTime now) {
    final thisMonth = DateMath.clampedDate(now.year, now.month, card.statementDay);
    return thisMonth.isAfter(now.startOfDay)
        ? DateMath.clampedDate(now.year, now.month - 1, card.statementDay)
        : thisMonth;
  }

  static DateTime nextStatementDate(CreditCard card, DateTime now) {
    final last = lastStatementDate(card, now);
    return DateMath.clampedDate(last.year, last.month + 1, card.statementDay);
  }

  /// Due date belonging to the statement generated on [statement].
  static DateTime dueDateForStatement(CreditCard card, DateTime statement) {
    return card.dueDay > card.statementDay
        ? DateMath.clampedDate(statement.year, statement.month, card.dueDay)
        : DateMath.clampedDate(statement.year, statement.month + 1, card.dueDay);
  }

  /// The next due date that has not passed yet.
  static DateTime nextDueDate(CreditCard card, DateTime now) {
    final last = lastStatementDate(card, now);
    final due = dueDateForStatement(card, last);
    if (!due.isBefore(now.startOfDay)) return due;
    return dueDateForStatement(card, nextStatementDate(card, now));
  }

  /// [cardTxns] must contain every transaction linked to this card.
  static CardStatus status(CreditCard card, Iterable<TransactionEntry> cardTxns, DateTime now) {
    var spend = 0;
    var refunds = 0;
    var payments = 0;
    var cycleSpend = 0;
    final lastStatement = lastStatementDate(card, now);

    for (final t in cardTxns) {
      if (t.cardId != card.id) continue;
      if (t.isCardBillPayment) {
        payments += t.amountMinor;
      } else if (t.paymentMethod == PaymentMethod.creditCard) {
        if (t.isExpense) {
          spend += t.amountMinor;
          if (!t.date.isBefore(lastStatement)) cycleSpend += t.amountMinor;
        } else {
          refunds += t.amountMinor;
        }
      }
    }

    final outstanding = card.openingOutstandingMinor + spend - refunds - payments;
    final limit = card.creditLimitMinor;
    final available = math.max(0, limit - outstanding);
    final utilization = limit <= 0 ? 0.0 : math.max(0, outstanding) / limit;
    final minDue = outstanding <= 0
        ? 0
        : card.minimumDueMinor ??
            math.min(outstanding, math.max((outstanding * 0.05).round(), 20000));

    return CardStatus(
      card: card,
      outstandingMinor: outstanding,
      availableMinor: available,
      utilization: utilization,
      totalSpendMinor: spend,
      cycleSpendMinor: cycleSpend,
      lastStatementDate: lastStatement,
      nextStatementDate: nextStatementDate(card, now),
      nextDueDate: nextDueDate(card, now),
      minimumDueMinor: minDue,
    );
  }
}

/// Date arithmetic for recurring rules, bills and EMIs.
abstract final class ScheduleMath {
  /// Next occurrence after [from]. Returns null for one-time schedules.
  static DateTime? next(DateTime from, RepeatFrequency f, {required int anchorDay}) {
    switch (f) {
      case RepeatFrequency.once:
        return null;
      case RepeatFrequency.daily:
        return DateTime(from.year, from.month, from.day + 1, from.hour, from.minute);
      case RepeatFrequency.weekly:
        return DateTime(from.year, from.month, from.day + 7, from.hour, from.minute);
      case RepeatFrequency.monthly:
        return DateMath.addMonths(from, 1, anchorDay: anchorDay);
      case RepeatFrequency.quarterly:
        return DateMath.addMonths(from, 3, anchorDay: anchorDay);
      case RepeatFrequency.yearly:
        return DateMath.clampedDate(from.year + 1, from.month, anchorDay, from.hour, from.minute);
    }
  }
}

/// Merges bills, card dues, EMIs and recurring payments into one timeline.
abstract final class UpcomingCalculator {
  static List<UpcomingItem> compute({
    required List<Bill> bills,
    required List<CardStatus> cards,
    required List<Emi> emis,
    required List<RecurringRule> recurring,
    required DateTime now,
    int horizonDays = 30,
  }) {
    final limit = now.startOfDay.add(Duration(days: horizonDays + 1));
    final items = <UpcomingItem>[];
    bool inWindow(DateTime d) => d.isBefore(limit);

    for (final b in bills) {
      if (!b.active || b.id == null || !inWindow(b.nextDueDate)) continue;
      items.add(UpcomingItem(
        kind: UpcomingKind.bill,
        refId: b.id!,
        title: b.name,
        subtitle: b.kind.label,
        dueDate: b.nextDueDate,
        amountMinor: b.amountMinor,
      ));
    }
    for (final s in cards) {
      if (s.card.id == null || s.outstandingMinor <= 0 || !inWindow(s.nextDueDate)) continue;
      items.add(UpcomingItem(
        kind: UpcomingKind.creditCard,
        refId: s.card.id!,
        title: '${s.card.nickname} bill',
        subtitle: 'Credit card',
        dueDate: s.nextDueDate,
        amountMinor: s.outstandingMinor,
      ));
    }
    for (final e in emis) {
      if (!e.active || e.id == null || e.remainingMonths <= 0 || !inWindow(e.nextDueDate)) continue;
      items.add(UpcomingItem(
        kind: UpcomingKind.emi,
        refId: e.id!,
        title: e.name,
        subtitle: '${e.kind.label} · ${e.remainingMonths} left',
        dueDate: e.nextDueDate,
        amountMinor: e.monthlyMinor,
      ));
    }
    for (final r in recurring) {
      if (!r.active || r.id == null || r.type.name != 'expense' || !inWindow(r.nextRun)) continue;
      items.add(UpcomingItem(
        kind: UpcomingKind.recurring,
        refId: r.id!,
        title: r.title,
        subtitle: r.autoAdd ? '${r.frequency.label} · added automatically' : r.frequency.label,
        dueDate: r.nextRun,
        amountMinor: r.amountMinor,
      ));
    }
    items.sort((a, b) => a.dueDate.compareTo(b.dueDate));
    return items;
  }
}
