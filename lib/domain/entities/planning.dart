import 'payment_method.dart';
import 'txn_type.dart';

enum RepeatFrequency {
  once('once', 'One time'),
  daily('daily', 'Daily'),
  weekly('weekly', 'Weekly'),
  monthly('monthly', 'Monthly'),
  quarterly('quarterly', 'Quarterly'),
  yearly('yearly', 'Yearly');

  const RepeatFrequency(this.key, this.label);
  final String key;
  final String label;

  static RepeatFrequency parse(String? k) => RepeatFrequency.values
      .firstWhere((e) => e.key == k, orElse: () => RepeatFrequency.monthly);

  static const recurringOptions = [daily, weekly, monthly, yearly];
  static const billOptions = [once, monthly, quarterly, yearly];
}

// ---------------------------------------------------------------- EMI

enum EmiKind {
  creditCard('credit_card', 'Credit card EMI'),
  personalLoan('personal_loan', 'Personal loan EMI'),
  other('other', 'Other recurring payment');

  const EmiKind(this.key, this.label);
  final String key;
  final String label;

  static EmiKind parse(String? k) =>
      EmiKind.values.firstWhere((e) => e.key == k, orElse: () => EmiKind.other);
}

class Emi {
  const Emi({
    this.id,
    required this.name,
    required this.kind,
    required this.monthlyMinor,
    required this.totalMonths,
    required this.remainingMonths,
    required this.nextDueDate,
    required this.anchorDay,
    this.cardId,
    this.autoRecord = true,
    this.active = true,
    required this.createdAt,
  });

  final int? id;
  final String name;
  final EmiKind kind;
  final int monthlyMinor;
  final int totalMonths;
  final int remainingMonths;
  final DateTime nextDueDate;

  /// Original day-of-month so short months don't permanently shift the date.
  final int anchorDay;
  final int? cardId;

  /// When true an expense is recorded automatically on each due date.
  final bool autoRecord;
  final bool active;
  final DateTime createdAt;

  int get outstandingMinor => monthlyMinor * remainingMonths;
  int get paidMonths => totalMonths - remainingMonths;
  double get progress => totalMonths == 0 ? 0 : paidMonths / totalMonths;

  Emi copyWith({
    int? id,
    String? name,
    EmiKind? kind,
    int? monthlyMinor,
    int? totalMonths,
    int? remainingMonths,
    DateTime? nextDueDate,
    int? anchorDay,
    int? cardId,
    bool clearCard = false,
    bool? autoRecord,
    bool? active,
  }) =>
      Emi(
        id: id ?? this.id,
        name: name ?? this.name,
        kind: kind ?? this.kind,
        monthlyMinor: monthlyMinor ?? this.monthlyMinor,
        totalMonths: totalMonths ?? this.totalMonths,
        remainingMonths: remainingMonths ?? this.remainingMonths,
        nextDueDate: nextDueDate ?? this.nextDueDate,
        anchorDay: anchorDay ?? this.anchorDay,
        cardId: clearCard ? null : (cardId ?? this.cardId),
        autoRecord: autoRecord ?? this.autoRecord,
        active: active ?? this.active,
        createdAt: createdAt,
      );
}

// ---------------------------------------------------------- Recurring

class RecurringRule {
  const RecurringRule({
    this.id,
    required this.title,
    required this.type,
    required this.amountMinor,
    required this.categoryKey,
    required this.paymentMethod,
    required this.frequency,
    required this.nextRun,
    required this.anchorDay,
    this.cardId,
    this.autoAdd = true,
    this.active = true,
    this.note,
    required this.createdAt,
  });

  final int? id;
  final String title;
  final TxnType type;
  final int amountMinor;
  final String categoryKey;
  final PaymentMethod paymentMethod;
  final int? cardId;
  final RepeatFrequency frequency;
  final DateTime nextRun;
  final int anchorDay;

  /// When false the rule only shows as an upcoming item to confirm manually.
  final bool autoAdd;
  final bool active;
  final String? note;
  final DateTime createdAt;

  RecurringRule copyWith({
    int? id,
    String? title,
    TxnType? type,
    int? amountMinor,
    String? categoryKey,
    PaymentMethod? paymentMethod,
    int? cardId,
    bool clearCard = false,
    RepeatFrequency? frequency,
    DateTime? nextRun,
    int? anchorDay,
    bool? autoAdd,
    bool? active,
    String? note,
  }) =>
      RecurringRule(
        id: id ?? this.id,
        title: title ?? this.title,
        type: type ?? this.type,
        amountMinor: amountMinor ?? this.amountMinor,
        categoryKey: categoryKey ?? this.categoryKey,
        paymentMethod: paymentMethod ?? this.paymentMethod,
        cardId: clearCard ? null : (cardId ?? this.cardId),
        frequency: frequency ?? this.frequency,
        nextRun: nextRun ?? this.nextRun,
        anchorDay: anchorDay ?? this.anchorDay,
        autoAdd: autoAdd ?? this.autoAdd,
        active: active ?? this.active,
        note: note ?? this.note,
        createdAt: createdAt,
      );
}

// --------------------------------------------------------------- Bills

enum BillKind {
  rent('rent', 'Rent', 'rent'),
  electricity('electricity', 'Electricity', 'utilities'),
  water('water', 'Water', 'utilities'),
  internet('internet', 'Internet', 'utilities'),
  mobile('mobile', 'Mobile Recharge', 'utilities'),
  insurance('insurance', 'Insurance', 'health'),
  subscription('subscription', 'Subscription', 'entertainment'),
  other('other', 'Other', 'other');

  const BillKind(this.key, this.label, this.categoryKey);
  final String key;
  final String label;
  final String categoryKey;

  static BillKind parse(String? k) =>
      BillKind.values.firstWhere((e) => e.key == k, orElse: () => BillKind.other);
}

class Bill {
  const Bill({
    this.id,
    required this.name,
    required this.kind,
    required this.nextDueDate,
    required this.frequency,
    required this.anchorDay,
    this.amountMinor,
    this.remind = true,
    this.active = true,
    required this.createdAt,
  });

  final int? id;
  final String name;
  final BillKind kind;
  final int? amountMinor;
  final DateTime nextDueDate;
  final RepeatFrequency frequency;
  final int anchorDay;
  final bool remind;
  final bool active;
  final DateTime createdAt;

  Bill copyWith({
    int? id,
    String? name,
    BillKind? kind,
    int? amountMinor,
    bool clearAmount = false,
    DateTime? nextDueDate,
    RepeatFrequency? frequency,
    int? anchorDay,
    bool? remind,
    bool? active,
  }) =>
      Bill(
        id: id ?? this.id,
        name: name ?? this.name,
        kind: kind ?? this.kind,
        amountMinor: clearAmount ? null : (amountMinor ?? this.amountMinor),
        nextDueDate: nextDueDate ?? this.nextDueDate,
        frequency: frequency ?? this.frequency,
        anchorDay: anchorDay ?? this.anchorDay,
        remind: remind ?? this.remind,
        active: active ?? this.active,
        createdAt: createdAt,
      );
}

// ------------------------------------------------------------- Budgets

class Budget {
  const Budget({this.id, required this.categoryKey, required this.limitMinor});

  /// Sentinel key for the overall monthly limit.
  static const overallKey = '__overall__';

  final int? id;
  final String categoryKey;
  final int limitMinor;

  bool get isOverall => categoryKey == overallKey;
}

class BudgetStatus {
  const BudgetStatus({required this.budget, required this.spentMinor});
  final Budget budget;
  final int spentMinor;

  int get remainingMinor => budget.limitMinor - spentMinor;
  double get usage => budget.limitMinor == 0 ? 0 : spentMinor / budget.limitMinor;
  int get usagePercent => (usage * 100).round();
}

// ------------------------------------------------------- Savings goals

class SavingsGoal {
  const SavingsGoal({
    this.id,
    required this.name,
    required this.targetMinor,
    this.savedMinor = 0,
    this.targetDate,
    required this.createdAt,
  });

  final int? id;
  final String name;
  final int targetMinor;
  final int savedMinor;
  final DateTime? targetDate;
  final DateTime createdAt;

  double get progress =>
      targetMinor == 0 ? 0 : (savedMinor / targetMinor).clamp(0.0, 1.0);
  int get progressPercent => (progress * 100).round();
  bool get isComplete => savedMinor >= targetMinor;
  int get remainingMinor => (targetMinor - savedMinor).clamp(0, targetMinor);

  SavingsGoal copyWith({
    int? id,
    String? name,
    int? targetMinor,
    int? savedMinor,
    DateTime? targetDate,
    bool clearDate = false,
  }) =>
      SavingsGoal(
        id: id ?? this.id,
        name: name ?? this.name,
        targetMinor: targetMinor ?? this.targetMinor,
        savedMinor: savedMinor ?? this.savedMinor,
        targetDate: clearDate ? null : (targetDate ?? this.targetDate),
        createdAt: createdAt,
      );
}

// ------------------------------------------------------ Upcoming items

enum UpcomingKind { bill, creditCard, emi, recurring }

class UpcomingItem {
  const UpcomingItem({
    required this.kind,
    required this.refId,
    required this.title,
    required this.dueDate,
    this.amountMinor,
    this.subtitle,
  });

  final UpcomingKind kind;
  final int refId;
  final String title;
  final String? subtitle;
  final DateTime dueDate;
  final int? amountMinor;

  int daysUntil(DateTime now) {
    final a = DateTime(now.year, now.month, now.day);
    final b = DateTime(dueDate.year, dueDate.month, dueDate.day);
    return b.difference(a).inDays;
  }
}
