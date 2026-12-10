import 'dart:io';

import 'package:spendchat/data/database/app_database.dart';
import 'package:spendchat/data/repositories/simple_repositories_impl.dart';
import 'package:spendchat/data/repositories/transaction_repository_impl.dart';
import 'package:spendchat/domain/entities/category.dart';
import 'package:spendchat/domain/entities/credit_card.dart';
import 'package:spendchat/domain/entities/misc_entities.dart';
import 'package:spendchat/domain/entities/payment_method.dart';
import 'package:spendchat/domain/entities/transaction_entry.dart';
import 'package:spendchat/domain/entities/transaction_filter.dart';
import 'package:spendchat/domain/entities/txn_type.dart';
import 'package:spendchat/services/backup_service.dart';
import 'package:spendchat/services/export_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Directory tmp;
  late AppDatabase db;
  late TransactionRepositoryImpl txns;

  setUpAll(sqfliteFfiInit);

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('ep_test_');
    db = await AppDatabase.open(path: p.join(tmp.path, 'test.db'), factory: databaseFactoryFfi);
    txns = TransactionRepositoryImpl(db.db);
  });

  tearDown(() async {
    await db.close();
    await tmp.delete(recursive: true);
  });

  TransactionEntry entry(int rupees, String cat,
          {TxnType type = TxnType.expense, PaymentMethod m = PaymentMethod.cash, String? note, int? cardId}) =>
      TransactionEntry.draft(
        type: type,
        amountMinor: rupees * 100,
        categoryKey: cat,
        paymentMethod: m,
        note: note,
        cardId: cardId,
      );

  test('add, filter, search, soft delete and restore', () async {
    final id = await txns.add(entry(250, Categories.food, note: 'Lunch'));
    await txns.add(entry(1200, Categories.fuel, note: 'Petrol', m: PaymentMethod.upi));
    await txns.add(entry(50000, Categories.salary, type: TxnType.income, m: PaymentMethod.bank));

    expect((await txns.query(const TransactionFilter())).length, 3);
    expect((await txns.query(const TransactionFilter(search: 'lun'))).single.id, id);
    expect((await txns.query(const TransactionFilter(search: '1200'))).single.categoryKey, Categories.fuel);
    expect((await txns.query(const TransactionFilter(type: TxnType.income))).length, 1);
    expect((await txns.query(const TransactionFilter(methods: {PaymentMethod.upi}))).length, 1);

    await txns.softDelete(id);
    expect((await txns.query(const TransactionFilter())).length, 2);
    expect((await txns.byId(id))!.deletedAt, isNotNull);
    await txns.restore(id);
    expect((await txns.query(const TransactionFilter())).length, 3);
  });

  test('balance sums skip credit card purchases when asked', () async {
    final cardId = await CardRepositoryImpl(db.db).add(CreditCard(
      nickname: 'HDFC',
      creditLimitMinor: 10000000,
      statementDay: 15,
      dueDay: 5,
      createdAt: DateTime.now(),
    ));
    await txns.add(entry(1000, Categories.shopping, m: PaymentMethod.creditCard, cardId: cardId));
    await txns.add(entry(300, Categories.food));
    expect(await txns.sum(type: TxnType.expense), 130000);
    expect(await txns.sum(type: TxnType.expense, excludeCreditCard: true), 30000);
    expect((await txns.forCard(cardId)).length, 1);
  });

  test('learning repository upserts and overrides', () async {
    final repo = LearningRepositoryImpl(db.db);
    await repo.learn('swiggy', Categories.food);
    await repo.learn('swiggy', Categories.food);
    expect((await repo.all()).single.hits, 2);
    await repo.learn('swiggy', Categories.shopping);
    final rule = (await repo.all()).single;
    expect(rule.categoryKey, Categories.shopping);
    expect(rule.hits, 1);
  });

  test('detected sms are de-duplicated by hash', () async {
    final repo = DetectedSmsRepositoryImpl(db.db);
    final sms = DetectedSms(
      hash: 'abc',
      sender: 'HDFCBK',
      body: 'Rs.450 spent on card ending 1234 at Swiggy',
      receivedAt: DateTime.now(),
      transactionDate: DateTime.now(),
      type: TxnType.expense,
      amountMinor: 45000,
    );
    expect(await repo.insertIfNew(sms), isTrue);
    expect(await repo.insertIfNew(sms), isFalse);
    expect(await repo.pendingCount(), 1);
  });

  test('backup round trip restores data and keeps device-only settings', () async {
    final settings = SettingsRepositoryImpl(db.db);
    await settings.set('currency_symbol', r'$');
    await settings.set('lock_enabled', '1');
    await txns.add(entry(250, Categories.food, note: 'Lunch'));

    final backup = BackupService(db.db, baseDir: () async => tmp);
    final file = await backup.createBackup();

    await txns.add(entry(999, Categories.travel));
    await settings.set('currency_symbol', '€');
    await settings.set('lock_enabled', '0');

    final summary = await backup.restoreFromFile(file);
    expect(summary.transactions, 1);
    expect((await txns.all()).single.note, 'Lunch');
    expect(await settings.get('currency_symbol'), r'$');
    // Security flags belong to the device, not the backup.
    expect(await settings.get('lock_enabled'), '0');
  });

  test('restore rejects foreign files without touching data', () async {
    await txns.add(entry(250, Categories.food));
    final backup = BackupService(db.db, baseDir: () async => tmp);
    expect(() => backup.restoreFromJson('{"hello": 1}'), throwsA(isA<Exception>()));
    expect((await txns.all()).length, 1);
  });

  test('csv export escapes cells and neutralises formulas', () {
    final csv = ExportService().buildCsv([
      entry(250, Categories.food, note: 'Lunch, with "team"'),
      entry(100, Categories.otherExpense, note: '=HYPERLINK("x")'),
    ], const {});
    final lines = csv.trim().split('\n');
    expect(lines.first, startsWith('Date,Type,Category,Amount'));
    expect(lines[1], contains('"Lunch, with ""team"""'));
    expect(lines[1], contains('250.00'));
    expect(lines[2], contains("'=HYPERLINK"));
  });
}
