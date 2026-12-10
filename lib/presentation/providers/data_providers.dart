import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/date_utils.dart';
import '../../domain/entities/credit_card.dart';
import '../../domain/entities/misc_entities.dart';
import '../../domain/entities/payment_method.dart';
import '../../domain/entities/planning.dart';
import '../../domain/entities/transaction_entry.dart';
import '../../domain/entities/transaction_filter.dart';
import '../../domain/entities/txn_type.dart';
import '../../domain/services/finance_math.dart';
import '../../domain/services/quick_entry_parser.dart';
import '../../domain/services/reports_engine.dart';
import 'core_providers.dart';

// ------------------------------------------------------------- simple lists

final cardsProvider = FutureProvider<List<CreditCard>>((ref) async {
  ref.watch(dataVersionProvider);
  return ref.watch(cardRepositoryProvider).all();
});

// Riverpod 3: every ref.watch happens before the first await.

final cardStatusesProvider = FutureProvider<List<CardStatus>>((ref) async {
  ref.watch(dataVersionProvider);
  final cardsFuture = ref.watch(cardsProvider.future);
  final repo = ref.watch(transactionRepositoryProvider);
  final cards = await cardsFuture;
  final now = DateTime.now();
  final out = <CardStatus>[];
  for (final c in cards) {
    out.add(CardCalculator.status(c, await repo.forCard(c.id!), now));
  }
  return out;
});

final emisProvider = FutureProvider<List<Emi>>((ref) async {
  ref.watch(dataVersionProvider);
  return ref.watch(emiRepositoryProvider).all();
});

final recurringProvider = FutureProvider<List<RecurringRule>>((ref) async {
  ref.watch(dataVersionProvider);
  return ref.watch(recurringRepositoryProvider).all();
});

final billsProvider = FutureProvider<List<Bill>>((ref) async {
  ref.watch(dataVersionProvider);
  return ref.watch(billRepositoryProvider).all();
});

final goalsProvider = FutureProvider<List<SavingsGoal>>((ref) async {
  ref.watch(dataVersionProvider);
  return ref.watch(goalRepositoryProvider).all();
});

final rulesProvider = FutureProvider<List<MerchantRule>>((ref) async {
  ref.watch(dataVersionProvider);
  return ref.watch(learningRepositoryProvider).all();
});

final pendingSmsProvider = FutureProvider<List<DetectedSms>>((ref) async {
  ref.watch(dataVersionProvider);
  return ref.watch(detectedSmsRepositoryProvider).pending();
});

final frequentEntriesProvider = FutureProvider<List<FrequentEntry>>((ref) async {
  ref.watch(dataVersionProvider);
  return ref.watch(transactionRepositoryProvider).frequentEntries();
});

/// Parser with the latest learned rules and cards, for live previews.
final quickParserProvider = FutureProvider<QuickEntryParser>((ref) async {
  final rulesFuture = ref.watch(rulesProvider.future);
  final cardsFuture = ref.watch(cardsProvider.future);
  return QuickEntryParser(rules: await rulesFuture, cards: await cardsFuture);
});

// ------------------------------------------------------------- budgets

final budgetStatusesProvider = FutureProvider<List<BudgetStatus>>((ref) async {
  ref.watch(dataVersionProvider);
  final now = DateTime.now();
  final budgetRepo = ref.watch(budgetRepositoryProvider);
  final repo = ref.watch(transactionRepositoryProvider);
  final budgets = await budgetRepo.all();
  final out = <BudgetStatus>[];
  for (final b in budgets) {
    final spent = await repo.expenseSumForCategory(
        b.isOverall ? null : b.categoryKey, now.startOfMonth, now.endOfMonth);
    out.add(BudgetStatus(budget: b, spentMinor: spent));
  }
  out.sort((a, b) {
    if (a.budget.isOverall != b.budget.isOverall) return a.budget.isOverall ? -1 : 1;
    return b.usage.compareTo(a.usage);
  });
  return out;
});

// ------------------------------------------------------------ upcoming

final upcomingProvider = FutureProvider<List<UpcomingItem>>((ref) async {
  final billsF = ref.watch(billsProvider.future);
  final cardsF = ref.watch(cardStatusesProvider.future);
  final emisF = ref.watch(emisProvider.future);
  final recurringF = ref.watch(recurringProvider.future);
  return UpcomingCalculator.compute(
    bills: await billsF,
    cards: await cardsF,
    emis: await emisF,
    recurring: await recurringF,
    now: DateTime.now(),
    horizonDays: 30,
  );
});

// -------------------------------------------------------- transactions

final transactionFilterProvider =
    NotifierProvider<TransactionFilterController, TransactionFilter>(TransactionFilterController.new);

class TransactionFilterController extends Notifier<TransactionFilter> {
  @override
  TransactionFilter build() => const TransactionFilter();

  void set(TransactionFilter f) => state = f;
  void search(String text) => state = state.copyWith(search: text);
  void clear() => state = state.cleared();
  void loadMore() => state = state.copyWith(limit: state.limit + 300);
}

final filteredTransactionsProvider = FutureProvider<List<TransactionEntry>>((ref) async {
  ref.watch(dataVersionProvider);
  final filter = ref.watch(transactionFilterProvider);
  return ref.watch(transactionRepositoryProvider).query(filter);
});

// ----------------------------------------------------------- dashboard

class DashboardData {
  const DashboardData({
    required this.balanceMinor,
    required this.month,
    required this.todaySpendMinor,
    required this.overallBudget,
    required this.cards,
    required this.upcoming,
    required this.goals,
    required this.emiMonthlyMinor,
    required this.emiOutstandingMinor,
    required this.emiActiveCount,
    required this.topCategories,
  });

  final int balanceMinor;
  final PeriodSummary month;
  final int todaySpendMinor;
  final BudgetStatus? overallBudget;
  final List<CardStatus> cards;
  final List<UpcomingItem> upcoming;
  final List<SavingsGoal> goals;
  final int emiMonthlyMinor;
  final int emiOutstandingMinor;
  final int emiActiveCount;
  final List<CategoryTotal> topCategories;

  int get cardOutstandingMinor =>
      cards.fold(0, (sum, c) => sum + (c.outstandingMinor > 0 ? c.outstandingMinor : 0));
  int get cardLimitMinor => cards.fold(0, (sum, c) => sum + c.card.creditLimitMinor);
}

final dashboardProvider = FutureProvider<DashboardData>((ref) async {
  ref.watch(dataVersionProvider);
  final settings = ref.watch(settingsProvider);
  final repo = ref.watch(transactionRepositoryProvider);
  final budgetsF = ref.watch(budgetStatusesProvider.future);
  final emisF = ref.watch(emisProvider.future);
  final cardsF = ref.watch(cardStatusesProvider.future);
  final upcomingF = ref.watch(upcomingProvider.future);
  final goalsF = ref.watch(goalsProvider.future);
  final now = DateTime.now();

  // Balance = opening + all income - everything not paid by credit card.
  // Card purchases hit the balance later, when the card bill is paid.
  final income = await repo.sum(type: TxnType.income);
  final spentFromAccounts = await repo.sum(type: TxnType.expense, excludeCreditCard: true);
  final balance = settings.openingBalanceMinor + income - spentFromAccounts;

  final monthTxns = await repo.inRange(now.startOfMonth, now.endOfMonth);
  final month = ReportsEngine.summarize(monthTxns);
  final today = monthTxns
      .where((t) => t.isExpense && !t.isCardBillPayment && t.date.isSameDay(now))
      .fold<int>(0, (s, t) => s + t.amountMinor);

  final budgets = await budgetsF;
  BudgetStatus? overall;
  for (final b in budgets) {
    if (b.budget.isOverall) overall = b;
  }

  final emis = await emisF;
  final activeEmis = emis.where((e) => e.active && e.remainingMonths > 0);

  return DashboardData(
    balanceMinor: balance,
    month: month,
    todaySpendMinor: today,
    overallBudget: overall,
    cards: await cardsF,
    upcoming: (await upcomingF).take(5).toList(),
    goals: await goalsF,
    emiMonthlyMinor: activeEmis.fold(0, (s, e) => s + e.monthlyMinor),
    emiOutstandingMinor: activeEmis.fold(0, (s, e) => s + e.outstandingMinor),
    emiActiveCount: activeEmis.length,
    topCategories: ReportsEngine.byCategory(monthTxns, TxnType.expense).take(3).toList(),
  );
});

// ------------------------------------------------------------- reports

enum ReportGranularity { month, year }

class ReportPeriod {
  const ReportPeriod(this.granularity, this.anchor);

  final ReportGranularity granularity;
  final DateTime anchor;

  factory ReportPeriod.currentMonth() => ReportPeriod(ReportGranularity.month, DateTime.now().startOfMonth);

  DateTime get from => granularity == ReportGranularity.month ? anchor.startOfMonth : anchor.startOfYear;
  DateTime get to => granularity == ReportGranularity.month ? anchor.endOfMonth : anchor.endOfYear;

  ReportPeriod shift(int delta) => granularity == ReportGranularity.month
      ? ReportPeriod(granularity, DateTime(anchor.year, anchor.month + delta))
      : ReportPeriod(granularity, DateTime(anchor.year + delta));

  ReportPeriod withGranularity(ReportGranularity g) => ReportPeriod(g, g == ReportGranularity.month ? anchor.startOfMonth : anchor.startOfYear);

  String get label => granularity == ReportGranularity.month ? Fmt.month(anchor) : '${anchor.year}';

  bool get isCurrent {
    final now = DateTime.now();
    return granularity == ReportGranularity.month ? anchor.isSameMonth(now) : anchor.year == now.year;
  }

  @override
  bool operator ==(Object other) =>
      other is ReportPeriod && other.granularity == granularity && other.from == from;

  @override
  int get hashCode => Object.hash(granularity, from);
}

class ReportData {
  const ReportData({
    required this.period,
    required this.transactions,
    required this.summary,
    required this.previous,
    required this.expenseByCategory,
    required this.incomeByCategory,
    required this.byPaymentMethod,
    required this.dailyExpense,
    required this.months,
    required this.cardSpend,
    required this.cardTrend,
    required this.cards,
  });

  final ReportPeriod period;
  final List<TransactionEntry> transactions;
  final PeriodSummary summary;
  final PeriodSummary previous;
  final List<CategoryTotal> expenseByCategory;
  final List<CategoryTotal> incomeByCategory;
  final Map<PaymentMethod, int> byPaymentMethod;

  /// Daily expense for month reports; empty for year reports.
  final List<int> dailyExpense;

  /// Monthly totals: the 12 months of a year report, or the trailing 6
  /// months for a month report.
  final List<MonthTotals> months;
  final Map<int, int> cardSpend;
  final List<MonthTotals> cardTrend;
  final List<CardStatus> cards;
}

final reportProvider = FutureProvider.family<ReportData, ReportPeriod>((ref, period) async {
  ref.watch(dataVersionProvider);
  final repo = ref.watch(transactionRepositoryProvider);
  final cardsF = ref.watch(cardStatusesProvider.future);
  final txns = await repo.inRange(period.from, period.to);
  final prev = period.shift(-1);
  final prevTxns = await repo.inRange(prev.from, prev.to);

  final isMonth = period.granularity == ReportGranularity.month;
  final lastMonth = isMonth ? period.anchor : DateTime(period.anchor.year, 12);
  final trendCount = isMonth ? 6 : 12;
  final trendFrom = DateTime(lastMonth.year, lastMonth.month - trendCount + 1);
  final trendTxns = isMonth ? await repo.inRange(trendFrom, period.to) : txns;

  return ReportData(
    period: period,
    transactions: txns,
    summary: ReportsEngine.summarize(txns),
    previous: ReportsEngine.summarize(prevTxns),
    expenseByCategory: ReportsEngine.byCategory(txns, TxnType.expense),
    incomeByCategory: ReportsEngine.byCategory(txns, TxnType.income),
    byPaymentMethod: ReportsEngine.expenseByPaymentMethod(txns),
    dailyExpense: isMonth ? ReportsEngine.dailyTotals(txns, period.anchor, TxnType.expense) : const [],
    months: isMonth
        ? ReportsEngine.trailingMonths(trendTxns, lastMonth, trendCount)
        : ReportsEngine.monthly(txns, period.anchor.year),
    cardSpend: ReportsEngine.cardSpend(txns),
    cardTrend: ReportsEngine.cardTrend(trendTxns, lastMonth, trendCount),
    cards: await cardsF,
  );
});

// ---------------------------------------------------------------- chat

class ChatFeedItem {
  const ChatFeedItem({required this.message, this.transaction});
  final ChatMessage message;

  /// The saved transaction; null when parsing failed. A transaction with a
  /// non-null deletedAt was removed later.
  final TransactionEntry? transaction;
}

final chatFeedProvider = FutureProvider<List<ChatFeedItem>>((ref) async {
  ref.watch(dataVersionProvider);
  final chatRepo = ref.watch(chatRepositoryProvider);
  final txnRepo = ref.watch(transactionRepositoryProvider);
  final messages = await chatRepo.recent(limit: 200);
  final ids = messages.map((m) => m.transactionId).whereType<int>();
  final txns = await txnRepo.byIds(ids);
  final byId = {for (final t in txns) t.id!: t};
  // Oldest first for display.
  return messages.reversed
      .map((m) => ChatFeedItem(message: m, transaction: m.transactionId == null ? null : byId[m.transactionId]))
      .toList();
});
