import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/errors/app_exception.dart';
import '../../core/utils/money.dart';
import '../../domain/entities/category.dart';
import '../../domain/entities/credit_card.dart';
import '../../domain/entities/misc_entities.dart';
import '../../domain/entities/payment_method.dart';
import '../../domain/entities/planning.dart';
import '../../domain/entities/transaction_entry.dart';
import '../../domain/entities/txn_type.dart';
import '../../domain/services/category_matcher.dart';
import '../../domain/services/finance_math.dart';
import '../../domain/services/quick_entry_parser.dart';
import '../../domain/services/sms_parser.dart';
import '../../services/sms_platform_service.dart';
import 'core_providers.dart';
import 'data_providers.dart';

class SaveResult {
  const SaveResult(this.entry, {this.budgetWarning});
  final TransactionEntry entry;
  final String? budgetWarning;
}

// ------------------------------------------------------- transactions

final transactionControllerProvider = Provider<TransactionController>((ref) => TransactionController(ref));

class TransactionController {
  TransactionController(this._ref);
  final Ref _ref;

  static void validate(TransactionEntry t) {
    if (t.amountMinor <= 0) throw const ValidationException('Amount must be greater than zero.');
    if (t.amountMinor > Money.maxMinor) throw const ValidationException('That amount looks too large.');
    if (t.paymentMethod != PaymentMethod.creditCard && t.cardId != null && !t.isCardBillPayment) {
      throw const ValidationException('Card can only be set for credit card payments.');
    }
  }

  Future<SaveResult> save(TransactionEntry entry, {bool learn = true}) async {
    validate(entry);
    final repo = _ref.read(transactionRepositoryProvider);
    TransactionEntry saved;
    if (entry.id == null) {
      final id = await repo.add(entry);
      saved = entry.copyWith(id: id);
    } else {
      await repo.update(entry);
      saved = entry;
    }

    if (learn) await _learn(saved);

    final automation = _ref.read(automationServiceProvider);
    String? warning;
    try {
      warning = await automation.checkBudgets(saved);
      await automation.scheduleMissedExpenseReminders(_ref.read(settingsProvider));
    } catch (e) {
      debugPrint('Post-save automation failed: $e');
    }
    _bump();
    return SaveResult(saved, budgetWarning: warning);
  }

  Future<void> _learn(TransactionEntry t) async {
    if (t.categoryKey == Categories.otherExpense || t.categoryKey == Categories.otherIncome) return;
    final keyword = CategoryMatcher.keywordFor(t.merchant) ?? CategoryMatcher.keywordFor(t.note);
    if (keyword == null) return;
    // Don't store a rule that just repeats the category name.
    if (keyword == Categories.byKey(t.categoryKey).label.toLowerCase()) return;
    await _ref.read(learningRepositoryProvider).learn(keyword, t.categoryKey);
  }

  Future<void> delete(int id) async {
    await _ref.read(transactionRepositoryProvider).softDelete(id);
    await _afterChange();
  }

  Future<void> undoDelete(int id) async {
    await _ref.read(transactionRepositoryProvider).restore(id);
    await _afterChange();
  }

  Future<void> _afterChange() async {
    try {
      await _ref.read(automationServiceProvider).scheduleMissedExpenseReminders(_ref.read(settingsProvider));
    } catch (_) {}
    _bump();
  }

  void _bump() => _ref.read(dataVersionProvider.notifier).bump();
}

// ---------------------------------------------------------------- chat

class ChatSubmitResult {
  const ChatSubmitResult({this.saved, this.warning, this.error});
  final TransactionEntry? saved;
  final String? warning;
  final String? error;
  bool get ok => saved != null;
}

final chatControllerProvider = Provider<ChatController>((ref) => ChatController(ref));

class ChatController {
  ChatController(this._ref);
  final Ref _ref;

  Future<ChatSubmitResult> submit(String text, {TxnSource source = TxnSource.chat}) async {
    final input = text.trim();
    if (input.isEmpty) return const ChatSubmitResult(error: 'Type something like "Lunch 250".');
    final chat = _ref.read(chatRepositoryProvider);

    final rules = await _ref.read(learningRepositoryProvider).all();
    final cards = await _ref.read(cardRepositoryProvider).all();
    final parsed = QuickEntryParser(rules: rules, cards: cards).parse(input);

    if (parsed == null) {
      await chat.add(ChatMessage(text: input, isError: true, source: source.name, createdAt: DateTime.now()));
      _ref.read(dataVersionProvider.notifier).bump();
      return const ChatSubmitResult(error: 'I couldn\'t find an amount. Try "Lunch 250".');
    }

    final settings = _ref.read(settingsProvider);
    final method = parsed.paymentMethod ??
        (parsed.type == TxnType.income && settings.defaultPaymentMethod == PaymentMethod.creditCard
            ? PaymentMethod.bank
            : settings.defaultPaymentMethod);
    final entry = TransactionEntry.draft(
      type: parsed.type,
      amountMinor: parsed.amountMinor,
      categoryKey: parsed.categoryKey,
      date: parsed.date,
      paymentMethod: method,
      cardId: method == PaymentMethod.creditCard ? (parsed.cardId ?? (cards.length == 1 ? cards.first.id : null)) : null,
      source: source,
      note: parsed.note,
    );

    try {
      final result = await _ref.read(transactionControllerProvider).save(entry);
      await chat.add(ChatMessage(
        text: input,
        transactionId: result.entry.id,
        source: source.name,
        createdAt: DateTime.now(),
      ));
      _ref.read(dataVersionProvider.notifier).bump();
      return ChatSubmitResult(saved: result.entry, warning: result.budgetWarning);
    } on AppException catch (e) {
      return ChatSubmitResult(error: e.message);
    }
  }

  Future<void> clearHistory() async {
    await _ref.read(chatRepositoryProvider).clear();
    _ref.read(dataVersionProvider.notifier).bump();
  }
}

// ----------------------------------------------------------------- SMS

final smsControllerProvider = Provider<SmsController>((ref) => SmsController(ref));

class SmsController {
  SmsController(this._ref);
  final Ref _ref;

  SmsPlatformService get _platform => _ref.read(smsPlatformProvider);

  bool get isSupported => _platform.isSupported;

  /// Enables / disables detection. Requests permission when enabling.
  Future<bool> setEnabled(bool enabled) async {
    if (enabled) {
      final granted = await _platform.requestPermission();
      if (!granted) return false;
      await _ref.read(notificationServiceProvider).requestPermission();
    }
    await _platform.setEnabled(enabled);
    final s = _ref.read(settingsProvider);
    await _ref.read(settingsProvider.notifier).save(s.copyWith(smsDetectionEnabled: enabled));
    return true;
  }

  /// Pulls SMS captured in the background into the review inbox.
  Future<int> syncPending() async {
    if (!isSupported) return 0;
    final batch = await _platform.takePending();
    final repo = _ref.read(detectedSmsRepositoryProvider);
    var added = 0;
    for (final raw in batch.messages) {
      if (await _ingest(raw)) added++;
    }
    for (final hash in batch.ignoredHashes) {
      await repo.setStatusByHash(hash, DetectedStatus.ignored);
    }
    if (added > 0 || batch.ignoredHashes.isNotEmpty) _bump();
    return added;
  }

  /// Scans the inbox for the last [days] days. Returns -1 without permission.
  Future<int> scanInbox({int days = 30}) async {
    if (!isSupported) return 0;
    if (!await _platform.hasPermission() && !await _platform.requestPermission()) return -1;
    final list = await _platform.readInbox(since: DateTime.now().subtract(Duration(days: days)));
    var added = 0;
    for (final raw in list) {
      if (await _ingest(raw)) added++;
    }
    if (added > 0) _bump();
    return added;
  }

  Future<bool> _ingest(RawSms raw) async {
    final parsed = SmsParser.parse(raw.body, receivedAt: raw.receivedAt);
    if (parsed == null) return false;
    return _ref.read(detectedSmsRepositoryProvider).insertIfNew(DetectedSms(
          hash: raw.hash,
          sender: raw.sender,
          body: raw.body,
          receivedAt: raw.receivedAt,
          transactionDate: parsed.date,
          type: parsed.type,
          amountMinor: parsed.amountMinor,
          merchant: parsed.merchant,
          cardLast4: parsed.cardLast4,
          accountLast4: parsed.accountLast4,
          isCardTxn: parsed.isCard,
        ));
  }

  /// Builds the suggested transaction for a detected SMS (not saved).
  Future<TransactionEntry> draftFor(DetectedSms s) async {
    final cards = await _ref.read(cardRepositoryProvider).all();
    final rules = await _ref.read(learningRepositoryProvider).all();
    CreditCard? card;
    if (s.cardLast4 != null) {
      for (final c in cards) {
        if (c.last4 == s.cardLast4) card = c;
      }
    }
    final lower = s.body.toLowerCase();
    PaymentMethod method;
    if (card != null) {
      method = PaymentMethod.creditCard;
    } else if (s.isCardTxn) {
      method = lower.contains('debit card') ? PaymentMethod.debitCard : (lower.contains('credit') ? PaymentMethod.creditCard : PaymentMethod.debitCard);
    } else if (lower.contains('upi') || lower.contains('vpa')) {
      method = PaymentMethod.upi;
    } else {
      method = PaymentMethod.bank;
    }

    final match = CategoryMatcher(rules: rules).match(s.merchant ?? '', type: s.type) ??
        CategoryMatcher(rules: rules).match(s.body, type: s.type);
    return TransactionEntry.draft(
      type: s.type,
      amountMinor: s.amountMinor,
      categoryKey: match?.categoryKey ?? Categories.fallback(s.type),
      date: s.transactionDate,
      paymentMethod: method,
      cardId: method == PaymentMethod.creditCard ? card?.id : null,
      source: TxnSource.sms,
      merchant: s.merchant,
      note: s.merchant,
    );
  }

  /// Saves after explicit user confirmation.
  Future<SaveResult> confirm(DetectedSms s, {TransactionEntry? edited}) async {
    final entry = edited ?? await draftFor(s);
    final result = await _ref.read(transactionControllerProvider).save(entry);
    await _ref.read(detectedSmsRepositoryProvider).setStatus(s.id!, DetectedStatus.saved, transactionId: result.entry.id);
    await _platform.cancelNotification(s.hash);
    _bump();
    return result;
  }

  Future<void> ignore(DetectedSms s) async {
    await _ref.read(detectedSmsRepositoryProvider).setStatus(s.id!, DetectedStatus.ignored);
    await _platform.cancelNotification(s.hash);
    _bump();
  }

  Future<DetectedSms?> byHash(String hash) async {
    await syncPending();
    return _ref.read(detectedSmsRepositoryProvider).byHash(hash);
  }

  void _bump() => _ref.read(dataVersionProvider.notifier).bump();
}

// ----------------------------------------------------------- planning

final planningControllerProvider = Provider<PlanningController>((ref) => PlanningController(ref));

/// CRUD for cards, EMIs, recurring rules, bills, budgets and goals.
class PlanningController {
  PlanningController(this._ref);
  final Ref _ref;

  Future<void> saveCard(CreditCard c) async {
    if (c.nickname.trim().isEmpty) throw const ValidationException('Give the card a name.');
    if (c.last4 != null && c.last4!.isNotEmpty && !RegExp(r'^\d{4}$').hasMatch(c.last4!)) {
      throw const ValidationException('Last 4 digits must be exactly 4 numbers.');
    }
    final repo = _ref.read(cardRepositoryProvider);
    if (c.id == null) {
      await repo.add(c);
    } else {
      await repo.update(c);
    }
    await _changed();
  }

  Future<void> archiveCard(int id) async {
    await _ref.read(cardRepositoryProvider).archive(id);
    await _changed();
  }

  Future<void> saveEmi(Emi e) async {
    if (e.remainingMonths > e.totalMonths) {
      throw const ValidationException('Remaining months cannot exceed total months.');
    }
    final repo = _ref.read(emiRepositoryProvider);
    if (e.id == null) {
      await repo.add(e);
    } else {
      await repo.update(e);
    }
    await _changed(runJobs: true);
  }

  Future<void> deleteEmi(int id) async {
    await _ref.read(emiRepositoryProvider).delete(id);
    await _changed();
  }

  Future<void> saveRecurring(RecurringRule r) async {
    final repo = _ref.read(recurringRepositoryProvider);
    if (r.id == null) {
      await repo.add(r);
    } else {
      await repo.update(r);
    }
    await _changed(runJobs: true);
  }

  Future<void> deleteRecurring(int id) async {
    await _ref.read(recurringRepositoryProvider).delete(id);
    await _changed();
  }

  Future<void> saveBill(Bill b) async {
    final repo = _ref.read(billRepositoryProvider);
    if (b.id == null) {
      await repo.add(b);
    } else {
      await repo.update(b);
    }
    await _changed();
  }

  Future<void> deleteBill(int id) async {
    await _ref.read(billRepositoryProvider).delete(id);
    await _changed();
  }

  /// Records the payment as an expense and moves the bill to its next date.
  Future<SaveResult?> markBillPaid(Bill b, {required int amountMinor, required PaymentMethod method, int? cardId}) async {
    SaveResult? result;
    if (amountMinor > 0) {
      result = await _ref.read(transactionControllerProvider).save(TransactionEntry.draft(
            type: TxnType.expense,
            amountMinor: amountMinor,
            categoryKey: b.kind.categoryKey,
            paymentMethod: method,
            cardId: method == PaymentMethod.creditCard ? cardId : null,
            source: TxnSource.bill,
            note: b.name,
          ), learn: false);
    }
    final next = ScheduleMath.next(b.nextDueDate, b.frequency, anchorDay: b.anchorDay);
    await _ref.read(billRepositoryProvider).update(
          next == null ? b.copyWith(active: false) : b.copyWith(nextDueDate: next),
        );
    await _changed();
    return result;
  }

  /// Records a manual (non auto-add) recurring item and advances it.
  Future<SaveResult> recordRecurring(RecurringRule r) async {
    final result = await _ref.read(transactionControllerProvider).save(TransactionEntry.draft(
          type: r.type,
          amountMinor: r.amountMinor,
          categoryKey: r.categoryKey,
          paymentMethod: r.paymentMethod,
          cardId: r.paymentMethod == PaymentMethod.creditCard ? r.cardId : null,
          source: TxnSource.recurring,
          note: r.title,
          recurringId: r.id,
        ), learn: false);
    final next = ScheduleMath.next(r.nextRun, r.frequency, anchorDay: r.anchorDay);
    if (next != null) await _ref.read(recurringRepositoryProvider).update(r.copyWith(nextRun: next));
    await _changed();
    return result;
  }

  Future<void> setBudget(String categoryKey, int limitMinor) async {
    if (limitMinor <= 0) throw const ValidationException('Budget must be greater than zero.');
    await _ref.read(budgetRepositoryProvider).upsert(categoryKey, limitMinor);
    await _changed();
  }

  Future<void> deleteBudget(int id) async {
    await _ref.read(budgetRepositoryProvider).delete(id);
    await _changed();
  }

  Future<void> saveGoal(SavingsGoal g) async {
    if (g.name.trim().isEmpty) throw const ValidationException('Give the goal a name.');
    final repo = _ref.read(goalRepositoryProvider);
    if (g.id == null) {
      await repo.add(g);
    } else {
      await repo.update(g);
    }
    await _changed();
  }

  Future<void> contributeToGoal(int goalId, int amountMinor) async {
    await _ref.read(goalRepositoryProvider).contribute(goalId, amountMinor);
    await _changed();
  }

  Future<void> deleteGoal(int id) async {
    await _ref.read(goalRepositoryProvider).delete(id);
    await _changed();
  }

  Future<void> learnRule(String keyword, String categoryKey) async {
    await _ref.read(learningRepositoryProvider).learn(keyword, categoryKey);
    await _changed();
  }

  Future<void> deleteRule(int id) async {
    await _ref.read(learningRepositoryProvider).delete(id);
    await _changed();
  }

  Future<void> _changed({bool runJobs = false}) async {
    if (runJobs) await _ref.read(automationServiceProvider).runDueJobs();
    _ref.read(dataVersionProvider.notifier).bump();
    await rescheduleReminders(_ref);
  }
}

/// Re-plans every local notification. Called on start, resume and after
/// planning changes.
Future<void> rescheduleReminders(Ref ref) async {
  try {
    final automation = ref.read(automationServiceProvider);
    final settings = ref.read(settingsProvider);
    await automation.scheduleMissedExpenseReminders(settings);
    final statuses = await ref.read(cardStatusesProvider.future);
    await automation.scheduleBillReminders(settings, statuses);
  } catch (e) {
    debugPrint('Reminder scheduling failed: $e');
  }
}

/// Lets widgets (which hold a WidgetRef) trigger [rescheduleReminders].
final reminderSchedulerProvider = Provider<Future<void> Function()>((ref) => () => rescheduleReminders(ref));
