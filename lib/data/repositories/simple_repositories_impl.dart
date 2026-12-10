import 'package:sqflite/sqflite.dart';

import '../../domain/entities/credit_card.dart';
import '../../domain/entities/misc_entities.dart';
import '../../domain/entities/planning.dart';
import '../../domain/repositories/repositories.dart';
import '../database/app_database.dart';
import '../database/schema.dart';
import '../models/mappers.dart';

class CardRepositoryImpl implements CardRepository {
  CardRepositoryImpl(this._db);
  final Database _db;

  @override
  Future<List<CreditCard>> all({bool includeArchived = false}) async {
    final rows = await _db.query(Schema.tCards,
        where: includeArchived ? null : 'archived = 0', orderBy: 'nickname COLLATE NOCASE');
    return rows.map(Mappers.card).toList();
  }

  @override
  Future<CreditCard?> byId(int id) async {
    final rows = await _db.query(Schema.tCards, where: 'id = ?', whereArgs: [id], limit: 1);
    return rows.isEmpty ? null : Mappers.card(rows.first);
  }

  @override
  Future<int> add(CreditCard c) => _db.insert(Schema.tCards, Mappers.cardRow(c)..remove('id'));

  @override
  Future<void> update(CreditCard c) async {
    await _db.update(Schema.tCards, Mappers.cardRow(c)..remove('id'), where: 'id = ?', whereArgs: [c.id]);
  }

  /// Cards are archived rather than deleted so history keeps its card link.
  @override
  Future<void> archive(int id) async {
    await _db.update(Schema.tCards, {'archived': 1}, where: 'id = ?', whereArgs: [id]);
  }
}

class EmiRepositoryImpl implements EmiRepository {
  EmiRepositoryImpl(this._db);
  final Database _db;

  @override
  Future<List<Emi>> all() async {
    final rows = await _db.query(Schema.tEmis, orderBy: 'active DESC, next_due_date ASC');
    return rows.map(Mappers.emi).toList();
  }

  @override
  Future<int> add(Emi e) => _db.insert(Schema.tEmis, Mappers.emiRow(e)..remove('id'));

  @override
  Future<void> update(Emi e) async {
    await _db.update(Schema.tEmis, Mappers.emiRow(e)..remove('id'), where: 'id = ?', whereArgs: [e.id]);
  }

  @override
  Future<void> delete(int id) async {
    await _db.delete(Schema.tEmis, where: 'id = ?', whereArgs: [id]);
  }
}

class RecurringRepositoryImpl implements RecurringRepository {
  RecurringRepositoryImpl(this._db);
  final Database _db;

  @override
  Future<List<RecurringRule>> all() async {
    final rows = await _db.query(Schema.tRecurring, orderBy: 'active DESC, next_run ASC');
    return rows.map(Mappers.recurring).toList();
  }

  @override
  Future<int> add(RecurringRule r) =>
      _db.insert(Schema.tRecurring, Mappers.recurringRow(r)..remove('id'));

  @override
  Future<void> update(RecurringRule r) async {
    await _db.update(Schema.tRecurring, Mappers.recurringRow(r)..remove('id'),
        where: 'id = ?', whereArgs: [r.id]);
  }

  @override
  Future<void> delete(int id) async {
    await _db.delete(Schema.tRecurring, where: 'id = ?', whereArgs: [id]);
  }
}

class BillRepositoryImpl implements BillRepository {
  BillRepositoryImpl(this._db);
  final Database _db;

  @override
  Future<List<Bill>> all() async {
    final rows = await _db.query(Schema.tBills, orderBy: 'active DESC, next_due_date ASC');
    return rows.map(Mappers.bill).toList();
  }

  @override
  Future<int> add(Bill b) => _db.insert(Schema.tBills, Mappers.billRow(b)..remove('id'));

  @override
  Future<void> update(Bill b) async {
    await _db.update(Schema.tBills, Mappers.billRow(b)..remove('id'), where: 'id = ?', whereArgs: [b.id]);
  }

  @override
  Future<void> delete(int id) async {
    await _db.delete(Schema.tBills, where: 'id = ?', whereArgs: [id]);
  }
}

class BudgetRepositoryImpl implements BudgetRepository {
  BudgetRepositoryImpl(this._db);
  final Database _db;

  @override
  Future<List<Budget>> all() async {
    final rows = await _db.query(Schema.tBudgets);
    return rows.map(Mappers.budget).toList();
  }

  @override
  Future<void> upsert(String categoryKey, int limitMinor) async {
    await _db.insert(
      Schema.tBudgets,
      {'category': categoryKey, 'limit_minor': limitMinor},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<void> delete(int id) async {
    await _db.delete(Schema.tBudgets, where: 'id = ?', whereArgs: [id]);
  }
}

class GoalRepositoryImpl implements GoalRepository {
  GoalRepositoryImpl(this._db);
  final Database _db;

  @override
  Future<List<SavingsGoal>> all() async {
    final rows = await _db.query(Schema.tGoals, orderBy: 'created_at DESC');
    return rows.map(Mappers.goal).toList();
  }

  @override
  Future<int> add(SavingsGoal g) => _db.insert(Schema.tGoals, Mappers.goalRow(g)..remove('id'));

  @override
  Future<void> update(SavingsGoal g) async {
    await _db.update(Schema.tGoals, Mappers.goalRow(g)..remove('id'), where: 'id = ?', whereArgs: [g.id]);
  }

  @override
  Future<void> delete(int id) async {
    await _db.delete(Schema.tGoals, where: 'id = ?', whereArgs: [id]);
  }

  @override
  Future<void> contribute(int goalId, int amountMinor, {DateTime? date, String? note}) async {
    await _db.transaction((txn) async {
      await txn.insert(Schema.tGoalContrib, {
        'goal_id': goalId,
        'amount_minor': amountMinor,
        'date': ms(date ?? DateTime.now()),
        'note': note,
      });
      await txn.rawUpdate(
        'UPDATE ${Schema.tGoals} SET saved_minor = MAX(0, saved_minor + ?) WHERE id = ?',
        [amountMinor, goalId],
      );
    });
  }
}

class LearningRepositoryImpl implements LearningRepository {
  LearningRepositoryImpl(this._db);
  final Database _db;

  @override
  Future<List<MerchantRule>> all() async {
    final rows = await _db.query(Schema.tRules, orderBy: 'hits DESC, updated_at DESC');
    return rows.map(Mappers.rule).toList();
  }

  /// Upserts the rule. A different category overrides the old one
  /// (the user corrected it), the same category increments hit count.
  @override
  Future<void> learn(String keyword, String categoryKey) async {
    final kw = keyword.trim().toLowerCase();
    if (kw.length < 3) return;
    final now = ms(DateTime.now());
    await _db.transaction((txn) async {
      final existing = await txn.query(Schema.tRules, where: 'keyword = ?', whereArgs: [kw], limit: 1);
      if (existing.isEmpty) {
        await txn.insert(Schema.tRules, {'keyword': kw, 'category': categoryKey, 'hits': 1, 'updated_at': now});
      } else if (existing.first['category'] == categoryKey) {
        await txn.rawUpdate(
            'UPDATE ${Schema.tRules} SET hits = hits + 1, updated_at = ? WHERE keyword = ?', [now, kw]);
      } else {
        await txn.update(Schema.tRules, {'category': categoryKey, 'hits': 1, 'updated_at': now},
            where: 'keyword = ?', whereArgs: [kw]);
      }
    });
  }

  @override
  Future<void> delete(int id) async {
    await _db.delete(Schema.tRules, where: 'id = ?', whereArgs: [id]);
  }
}

class DetectedSmsRepositoryImpl implements DetectedSmsRepository {
  DetectedSmsRepositoryImpl(this._db);
  final Database _db;

  @override
  Future<List<DetectedSms>> pending() async {
    final rows = await _db.query(Schema.tSms,
        where: 'status = ?', whereArgs: [DetectedStatus.pending.name], orderBy: 'received_at DESC');
    return rows.map(Mappers.sms).toList();
  }

  @override
  Future<DetectedSms?> byHash(String hash) async {
    final rows = await _db.query(Schema.tSms, where: 'hash = ?', whereArgs: [hash], limit: 1);
    return rows.isEmpty ? null : Mappers.sms(rows.first);
  }

  @override
  Future<DetectedSms?> byId(int id) async {
    final rows = await _db.query(Schema.tSms, where: 'id = ?', whereArgs: [id], limit: 1);
    return rows.isEmpty ? null : Mappers.sms(rows.first);
  }

  @override
  Future<bool> insertIfNew(DetectedSms s) async {
    // The returned rowid is unreliable with ConflictAlgorithm.ignore, so
    // check existence explicitly inside a transaction.
    return _db.transaction((txn) async {
      final existing = await txn.query(Schema.tSms,
          columns: ['id'], where: 'hash = ?', whereArgs: [s.hash], limit: 1);
      if (existing.isNotEmpty) return false;
      await txn.insert(Schema.tSms, Mappers.smsRow(s)..remove('id'));
      return true;
    });
  }

  @override
  Future<void> setStatus(int id, DetectedStatus status, {int? transactionId}) async {
    await _db.update(
      Schema.tSms,
      {'status': status.name, if (transactionId != null) 'transaction_id': transactionId},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  @override
  Future<void> setStatusByHash(String hash, DetectedStatus status) async {
    await _db.update(Schema.tSms, {'status': status.name},
        where: 'hash = ? AND status = ?', whereArgs: [hash, DetectedStatus.pending.name]);
  }

  @override
  Future<int> pendingCount() async {
    final rows = await _db.rawQuery(
        'SELECT COUNT(*) AS c FROM ${Schema.tSms} WHERE status = ?', [DetectedStatus.pending.name]);
    return (rows.first['c'] as num? ?? 0).toInt();
  }
}

class ChatRepositoryImpl implements ChatRepository {
  ChatRepositoryImpl(this._db);
  final Database _db;

  @override
  Future<List<ChatMessage>> recent({int limit = 200}) async {
    final rows = await _db.query(Schema.tChat, orderBy: 'id DESC', limit: limit);
    return rows.map(Mappers.chat).toList();
  }

  @override
  Future<int> add(ChatMessage m) => _db.insert(Schema.tChat, {
        'text': m.text,
        'transaction_id': m.transactionId,
        'is_error': boolToInt(m.isError),
        'source': m.source,
        'created_at': ms(m.createdAt),
      });

  @override
  Future<void> clear() async {
    await _db.delete(Schema.tChat);
  }
}

class SettingsRepositoryImpl implements SettingsRepository {
  SettingsRepositoryImpl(this._db);
  final Database _db;

  @override
  Future<Map<String, String>> all() async {
    final rows = await _db.query(Schema.tSettings);
    return {for (final r in rows) r['key']! as String: r['value']! as String};
  }

  @override
  Future<String?> get(String key) async {
    final rows = await _db.query(Schema.tSettings, where: 'key = ?', whereArgs: [key], limit: 1);
    return rows.isEmpty ? null : rows.first['value'] as String?;
  }

  @override
  Future<void> set(String key, String value) async {
    await _db.insert(Schema.tSettings, {'key': key, 'value': value},
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  @override
  Future<void> setAll(Map<String, String> values) async {
    final batch = _db.batch();
    values.forEach((k, v) {
      batch.insert(Schema.tSettings, {'key': k, 'value': v}, conflictAlgorithm: ConflictAlgorithm.replace);
    });
    await batch.commit(noResult: true);
  }

  @override
  Future<void> remove(String key) async {
    await _db.delete(Schema.tSettings, where: 'key = ?', whereArgs: [key]);
  }
}
