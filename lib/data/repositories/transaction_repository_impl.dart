import 'package:sqflite/sqflite.dart';

import '../../core/utils/date_utils.dart';
import '../../domain/entities/misc_entities.dart';
import '../../domain/entities/payment_method.dart';
import '../../domain/entities/transaction_entry.dart';
import '../../domain/entities/transaction_filter.dart';
import '../../domain/entities/txn_type.dart';
import '../../domain/repositories/repositories.dart';
import '../database/app_database.dart';
import '../database/schema.dart';
import '../models/mappers.dart';

class TransactionRepositoryImpl implements TransactionRepository {
  TransactionRepositoryImpl(this._db);

  final Database _db;
  static const _t = Schema.tTxns;
  static const _alive = 'deleted_at IS NULL';

  @override
  Future<int> add(TransactionEntry t) {
    final row = Mappers.txnRow(t)..remove('id');
    return _db.insert(_t, row);
  }

  @override
  Future<void> update(TransactionEntry t) async {
    if (t.id == null) throw ArgumentError('Cannot update a transaction without id');
    final row = Mappers.txnRow(t.copyWith(updatedAt: DateTime.now()))..remove('id');
    await _db.update(_t, row, where: 'id = ?', whereArgs: [t.id]);
  }

  @override
  Future<void> softDelete(int id) async {
    await _db.update(_t, {'deleted_at': ms(DateTime.now())}, where: 'id = ?', whereArgs: [id]);
  }

  @override
  Future<void> restore(int id) async {
    await _db.update(_t, {'deleted_at': null}, where: 'id = ?', whereArgs: [id]);
  }

  @override
  Future<int> purgeDeleted({Duration olderThan = const Duration(days: 7)}) {
    final cutoff = ms(DateTime.now().subtract(olderThan));
    return _db.delete(_t, where: 'deleted_at IS NOT NULL AND deleted_at < ?', whereArgs: [cutoff]);
  }

  @override
  Future<TransactionEntry?> byId(int id) async {
    final rows = await _db.query(_t, where: 'id = ?', whereArgs: [id], limit: 1);
    return rows.isEmpty ? null : Mappers.txn(rows.first);
  }

  @override
  Future<List<TransactionEntry>> byIds(Iterable<int> ids) async {
    final list = ids.toSet().toList();
    if (list.isEmpty) return const [];
    final placeholders = List.filled(list.length, '?').join(',');
    final rows = await _db.query(_t, where: 'id IN ($placeholders)', whereArgs: list);
    return rows.map(Mappers.txn).toList();
  }

  @override
  Future<List<TransactionEntry>> query(TransactionFilter f) async {
    final where = <String>[_alive];
    final args = <Object?>[];
    final search = f.search?.trim();
    if (search != null && search.isNotEmpty) {
      final like = '%${search.replaceAll(r'\', r'\\').replaceAll('%', r'\%').replaceAll('_', r'\_')}%';
      const esc = r"ESCAPE '\'";
      final clauses = ['note LIKE ? $esc', 'merchant LIKE ? $esc', 'category LIKE ? $esc'];
      args.addAll([like, like, like]);
      // Allow searching by amount, e.g. "250".
      final amount = int.tryParse(search.replaceAll(',', ''));
      if (amount != null) {
        clauses.add('amount_minor = ?');
        args.add(amount * 100);
      }
      where.add('(${clauses.join(' OR ')})');
    }
    if (f.from != null) {
      where.add('date >= ?');
      args.add(ms(f.from!.startOfDay));
    }
    if (f.to != null) {
      where.add('date <= ?');
      args.add(ms(f.to!.endOfDay));
    }
    if (f.type != null) {
      where.add('type = ?');
      args.add(f.type!.name);
    }
    if (f.categories.isNotEmpty) {
      where.add('category IN (${List.filled(f.categories.length, '?').join(',')})');
      args.addAll(f.categories);
    }
    if (f.methods.isNotEmpty) {
      where.add('payment_method IN (${List.filled(f.methods.length, '?').join(',')})');
      args.addAll(f.methods.map((m) => m.key));
    }
    if (f.cardId != null) {
      where.add('card_id = ?');
      args.add(f.cardId);
    }
    final rows = await _db.query(
      _t,
      where: where.join(' AND '),
      whereArgs: args,
      orderBy: 'date DESC, id DESC',
      limit: f.limit,
    );
    return rows.map(Mappers.txn).toList();
  }

  @override
  Future<List<TransactionEntry>> inRange(DateTime from, DateTime to) async {
    final rows = await _db.query(
      _t,
      where: '$_alive AND date >= ? AND date <= ?',
      whereArgs: [ms(from), ms(to)],
      orderBy: 'date DESC, id DESC',
    );
    return rows.map(Mappers.txn).toList();
  }

  @override
  Future<List<TransactionEntry>> forCard(int cardId) async {
    final rows = await _db.query(_t,
        where: '$_alive AND card_id = ?', whereArgs: [cardId], orderBy: 'date DESC, id DESC');
    return rows.map(Mappers.txn).toList();
  }

  @override
  Future<List<TransactionEntry>> all() async {
    final rows = await _db.query(_t, where: _alive, orderBy: 'date DESC, id DESC');
    return rows.map(Mappers.txn).toList();
  }

  @override
  Future<int> sum({
    required TxnType type,
    bool excludeCreditCard = false,
    DateTime? from,
    DateTime? to,
  }) async {
    final where = <String>[_alive, 'type = ?'];
    final args = <Object?>[type.name];
    if (excludeCreditCard) {
      where.add('payment_method != ?');
      args.add(PaymentMethod.creditCard.key);
    }
    if (from != null) {
      where.add('date >= ?');
      args.add(ms(from));
    }
    if (to != null) {
      where.add('date <= ?');
      args.add(ms(to));
    }
    final rows = await _db.rawQuery(
        'SELECT COALESCE(SUM(amount_minor), 0) AS s FROM $_t WHERE ${where.join(' AND ')}', args);
    return (rows.first['s'] as num? ?? 0).toInt();
  }

  @override
  Future<int> expenseSumForCategory(String? categoryKey, DateTime from, DateTime to) async {
    final where = StringBuffer("$_alive AND type = 'expense' AND date >= ? AND date <= ? AND category != 'credit_card_bill'");
    final args = <Object?>[ms(from), ms(to)];
    if (categoryKey != null) {
      where.write(' AND category = ?');
      args.add(categoryKey);
    }
    final rows = await _db.rawQuery(
        'SELECT COALESCE(SUM(amount_minor), 0) AS s FROM $_t WHERE $where', args);
    return (rows.first['s'] as num? ?? 0).toInt();
  }

  @override
  Future<bool> hasExpenseOn(DateTime day) async {
    final rows = await _db.rawQuery(
      "SELECT 1 FROM $_t WHERE $_alive AND type = 'expense' AND date >= ? AND date <= ? LIMIT 1",
      [ms(day.startOfDay), ms(day.endOfDay)],
    );
    return rows.isNotEmpty;
  }

  @override
  Future<List<FrequentEntry>> frequentEntries({int limit = 8, int days = 60}) async {
    final since = ms(DateTime.now().subtract(Duration(days: days)));
    final rows = await _db.rawQuery('''
      SELECT note, category, amount_minor, COUNT(*) AS c
      FROM $_t
      WHERE $_alive AND type = 'expense' AND note IS NOT NULL AND note != '' AND date >= ?
      GROUP BY LOWER(note), amount_minor
      ORDER BY c DESC, MAX(date) DESC
      LIMIT ?
    ''', [since, limit]);
    return rows
        .map((r) => FrequentEntry(
              title: r['note']! as String,
              categoryKey: r['category']! as String,
              amountMinor: (r['amount_minor']! as num).toInt(),
              count: (r['c']! as num).toInt(),
            ))
        .toList();
  }
}
