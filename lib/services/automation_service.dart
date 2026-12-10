import 'package:flutter/foundation.dart';

import '../core/utils/date_utils.dart';
import '../core/utils/money.dart';
import '../domain/entities/category.dart';
import '../domain/entities/credit_card.dart';
import '../domain/entities/misc_entities.dart';
import '../domain/entities/payment_method.dart';
import '../domain/entities/planning.dart';
import '../domain/entities/transaction_entry.dart';
import '../domain/entities/txn_type.dart';
import '../domain/repositories/repositories.dart';
import '../domain/services/finance_math.dart';
import 'notification_service.dart';

class AutomationReport {
  const AutomationReport({this.recurringAdded = 0, this.emiAdded = 0});
  final int recurringAdded;
  final int emiAdded;
  bool get changedData => recurringAdded + emiAdded > 0;
}

/// Work that runs on app start / resume (the app has no backend and no
/// background service, so catch-up processing happens when it opens):
///  * creates due recurring transactions,
///  * records due EMIs and decrements remaining months,
///  * (re)schedules missed-expense and bill reminders,
///  * raises budget warnings.
class AutomationService {
  AutomationService({
    required this.transactions,
    required this.cards,
    required this.emis,
    required this.recurring,
    required this.bills,
    required this.budgets,
    required this.settings,
    required this.notifications,
  });

  final TransactionRepository transactions;
  final CardRepository cards;
  final EmiRepository emis;
  final RecurringRepository recurring;
  final BillRepository bills;
  final BudgetRepository budgets;
  final SettingsRepository settings;
  final NotificationService notifications;

  static const _maxCatchUp = 400; // safety cap per rule

  Future<AutomationReport> runDueJobs({DateTime? now}) async {
    final clock = now ?? DateTime.now();
    var recurringAdded = 0;
    var emiAdded = 0;

    try {
      for (final rule in await recurring.all()) {
        if (!rule.active || !rule.autoAdd || rule.id == null) continue;
        var next = rule.nextRun;
        var guard = 0;
        while (!next.isAfter(clock) && guard++ < _maxCatchUp) {
          await transactions.add(TransactionEntry.draft(
            type: rule.type,
            amountMinor: rule.amountMinor,
            categoryKey: rule.categoryKey,
            date: next,
            paymentMethod: rule.paymentMethod,
            cardId: rule.paymentMethod == PaymentMethod.creditCard ? rule.cardId : null,
            source: TxnSource.recurring,
            note: rule.title,
            recurringId: rule.id,
          ));
          recurringAdded++;
          final n = ScheduleMath.next(next, rule.frequency, anchorDay: rule.anchorDay);
          if (n == null) break;
          next = n;
        }
        if (next != rule.nextRun) await recurring.update(rule.copyWith(nextRun: next));
      }

      for (final emi in await emis.all()) {
        if (!emi.active || emi.id == null || emi.remainingMonths <= 0) continue;
        var current = emi;
        var guard = 0;
        while (current.remainingMonths > 0 && !current.nextDueDate.isAfter(clock) && guard++ < 600) {
          if (current.autoRecord) {
            final onCard = current.kind == EmiKind.creditCard && current.cardId != null;
            await transactions.add(TransactionEntry.draft(
              type: TxnType.expense,
              amountMinor: current.monthlyMinor,
              categoryKey: Categories.emi,
              date: current.nextDueDate,
              paymentMethod: onCard ? PaymentMethod.creditCard : PaymentMethod.bank,
              cardId: onCard ? current.cardId : null,
              source: TxnSource.emi,
              note: '${current.name} EMI',
              emiId: current.id,
            ));
            emiAdded++;
          }
          final remaining = current.remainingMonths - 1;
          current = current.copyWith(
            remainingMonths: remaining,
            nextDueDate: DateMath.addMonths(current.nextDueDate, 1, anchorDay: current.anchorDay),
            active: remaining > 0,
          );
        }
        if (current.remainingMonths != emi.remainingMonths) await emis.update(current);
      }
    } catch (e, st) {
      debugPrint('Automation failed: $e\n$st');
    }
    return AutomationReport(recurringAdded: recurringAdded, emiAdded: emiAdded);
  }

  /// Schedules evening reminders for the next 14 days, skipping today if an
  /// expense was already recorded. Re-run after every save and on resume.
  Future<void> scheduleMissedExpenseReminders(AppSettings s, {DateTime? now}) async {
    final clock = now ?? DateTime.now();
    await notifications.cancelRange(NotificationIds.missedStart, NotificationIds.missedEnd);
    if (!s.missedReminderEnabled) return;
    final recordedToday = await transactions.hasExpenseOn(clock);
    for (var i = 0; i < 14; i++) {
      if (i == 0 && recordedToday) continue;
      final day = clock.add(Duration(days: i));
      final when = DateTime(day.year, day.month, day.day, s.missedReminderHour, s.missedReminderMinute);
      await notifications.scheduleAt(
        id: NotificationIds.missedStart + i,
        when: when,
        title: 'Any expenses today?',
        body: "You haven't recorded any expenses today. Did you spend anything?",
        payload: 'route:quick',
      );
    }
  }

  /// Reminders 7, 3 and 1 day(s) before each bill, card due date and EMI.
  Future<void> scheduleBillReminders(AppSettings s, List<CardStatus> cardStatuses, {DateTime? now}) async {
    final clock = now ?? DateTime.now();
    await notifications.cancelRange(NotificationIds.remindersStart, NotificationIds.remindersEnd);
    if (!s.billRemindersEnabled) return;

    final items = UpcomingCalculator.compute(
      bills: (await bills.all()).where((b) => b.remind).toList(),
      cards: cardStatuses,
      emis: await emis.all(),
      recurring: const [],
      now: clock,
      horizonDays: 45,
    );

    var id = NotificationIds.remindersStart;
    for (final item in items) {
      for (final daysBefore in const [7, 3, 1]) {
        if (id > NotificationIds.remindersEnd) return;
        final d = item.dueDate.subtract(Duration(days: daysBefore));
        final when = DateTime(d.year, d.month, d.day, 10);
        final amount = item.amountMinor == null ? '' : ' of ${Money.format(item.amountMinor!)}';
        final dayText = daysBefore == 1 ? 'tomorrow' : 'in $daysBefore days';
        await notifications.scheduleAt(
          id: id++,
          when: when,
          title: '${item.title} due $dayText',
          body: 'Payment$amount is due on ${Fmt.date(item.dueDate)}.',
          payload: 'route:bills',
        );
      }
    }
  }

  /// Checks the overall and category budget after an expense is saved.
  /// Returns a user-facing warning when a threshold (80% / 100%) is crossed
  /// for the first time this month.
  Future<String?> checkBudgets(TransactionEntry saved, {DateTime? now}) async {
    if (!saved.isExpense || saved.isCardBillPayment) return null;
    final clock = now ?? DateTime.now();
    if (!saved.date.isSameMonth(clock)) return null;
    final from = clock.startOfMonth;
    final to = clock.endOfMonth;
    final monthKey = DateMath.monthKey(clock);

    String? message;
    for (final b in await budgets.all()) {
      if (!b.isOverall && b.categoryKey != saved.categoryKey) continue;
      final spent = await transactions.expenseSumForCategory(b.isOverall ? null : b.categoryKey, from, to);
      final ratio = spent / b.limitMinor;
      final level = ratio >= 1 ? 100 : (ratio >= 0.8 ? 80 : 0);
      if (level == 0) continue;
      final key = 'budget_warned_${b.categoryKey}_$monthKey';
      final previous = int.tryParse(await settings.get(key) ?? '') ?? 0;
      if (previous >= level) continue;
      await settings.set(key, '$level');

      final name = b.isOverall ? 'monthly budget' : '${Categories.byKey(b.categoryKey).label} budget';
      final text = level >= 100
          ? "You've exceeded your $name (${Money.format(spent)} of ${Money.format(b.limitMinor)})."
          : "You've used ${(ratio * 100).round()}% of your $name. ${Money.format(b.limitMinor - spent)} left.";
      message ??= text;
      await notifications.showNow(
        id: NotificationIds.budgetStart + (b.id ?? 0) % 999,
        title: level >= 100 ? 'Budget exceeded' : 'Budget warning',
        body: text,
        payload: 'route:budgets',
        alert: true,
      );
    }
    return message;
  }
}
