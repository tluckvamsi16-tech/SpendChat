import '../entities/credit_card.dart';
import '../entities/misc_entities.dart';
import '../entities/planning.dart';
import '../entities/transaction_entry.dart';
import '../entities/transaction_filter.dart';
import '../entities/txn_type.dart';

/// Repository contracts. The presentation layer depends only on these;
/// SQLite implementations live in lib/data/repositories.

abstract interface class TransactionRepository {
  Future<int> add(TransactionEntry t);
  Future<void> update(TransactionEntry t);

  /// Soft delete so the action can be undone.
  Future<void> softDelete(int id);
  Future<void> restore(int id);

  /// Permanently removes soft-deleted rows older than [olderThan].
  Future<int> purgeDeleted({Duration olderThan = const Duration(days: 7)});

  Future<TransactionEntry?> byId(int id);
  Future<List<TransactionEntry>> byIds(Iterable<int> ids);
  Future<List<TransactionEntry>> query(TransactionFilter filter);
  Future<List<TransactionEntry>> inRange(DateTime from, DateTime to);
  Future<List<TransactionEntry>> forCard(int cardId);
  Future<List<TransactionEntry>> all();

  /// Sum of non-deleted transactions of [type]. When [excludeCreditCard] is
  /// true, card purchases are skipped (they don't touch your bank balance).
  Future<int> sum({required TxnType type, bool excludeCreditCard = false, DateTime? from, DateTime? to});
  Future<int> expenseSumForCategory(String? categoryKey, DateTime from, DateTime to);
  Future<bool> hasExpenseOn(DateTime day);
  Future<List<FrequentEntry>> frequentEntries({int limit = 8, int days = 60});
}

abstract interface class CardRepository {
  Future<List<CreditCard>> all({bool includeArchived = false});
  Future<CreditCard?> byId(int id);
  Future<int> add(CreditCard c);
  Future<void> update(CreditCard c);
  Future<void> archive(int id);
}

abstract interface class EmiRepository {
  Future<List<Emi>> all();
  Future<int> add(Emi e);
  Future<void> update(Emi e);
  Future<void> delete(int id);
}

abstract interface class RecurringRepository {
  Future<List<RecurringRule>> all();
  Future<int> add(RecurringRule r);
  Future<void> update(RecurringRule r);
  Future<void> delete(int id);
}

abstract interface class BillRepository {
  Future<List<Bill>> all();
  Future<int> add(Bill b);
  Future<void> update(Bill b);
  Future<void> delete(int id);
}

abstract interface class BudgetRepository {
  Future<List<Budget>> all();
  Future<void> upsert(String categoryKey, int limitMinor);
  Future<void> delete(int id);
}

abstract interface class GoalRepository {
  Future<List<SavingsGoal>> all();
  Future<int> add(SavingsGoal g);
  Future<void> update(SavingsGoal g);
  Future<void> delete(int id);
  Future<void> contribute(int goalId, int amountMinor, {DateTime? date, String? note});
}

abstract interface class LearningRepository {
  Future<List<MerchantRule>> all();
  Future<void> learn(String keyword, String categoryKey);
  Future<void> delete(int id);
}

abstract interface class DetectedSmsRepository {
  Future<List<DetectedSms>> pending();
  Future<DetectedSms?> byHash(String hash);
  Future<DetectedSms?> byId(int id);

  /// Returns false if a message with the same hash already exists.
  Future<bool> insertIfNew(DetectedSms s);
  Future<void> setStatus(int id, DetectedStatus status, {int? transactionId});
  Future<void> setStatusByHash(String hash, DetectedStatus status);
  Future<int> pendingCount();
}

abstract interface class ChatRepository {
  Future<List<ChatMessage>> recent({int limit = 200});
  Future<int> add(ChatMessage m);
  Future<void> clear();
}

abstract interface class SettingsRepository {
  Future<Map<String, String>> all();
  Future<String?> get(String key);
  Future<void> set(String key, String value);
  Future<void> setAll(Map<String, String> values);
  Future<void> remove(String key);
}
