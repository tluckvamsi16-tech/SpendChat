import 'package:spendchat/domain/entities/category.dart';
import 'package:spendchat/domain/entities/credit_card.dart';
import 'package:spendchat/domain/entities/misc_entities.dart';
import 'package:spendchat/domain/entities/payment_method.dart';
import 'package:spendchat/domain/entities/txn_type.dart';
import 'package:spendchat/domain/services/quick_entry_parser.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Wednesday 9 Dec 2026, 14:30
  final now = DateTime(2026, 12, 9, 14, 30);
  final parser = QuickEntryParser();

  ParsedEntry parse(String s, [QuickEntryParser? p]) {
    final r = (p ?? parser).parse(s, now: now);
    expect(r, isNotNull, reason: 'Expected "$s" to parse');
    return r!;
  }

  group('spec examples', () {
    final cases = <String, (TxnType, int, String)>{
      'Lunch 250': (TxnType.expense, 25000, Categories.food),
      'Fuel 1200': (TxnType.expense, 120000, Categories.fuel),
      'Rent 15000': (TxnType.expense, 1500000, Categories.rent),
      'Salary 50000': (TxnType.income, 5000000, Categories.salary),
      'Groceries 2200': (TxnType.expense, 220000, Categories.groceries),
      'Movie 400': (TxnType.expense, 40000, Categories.entertainment),
    };
    cases.forEach((input, expected) {
      test(input, () {
        final r = parse(input);
        expect(r.type, expected.$1);
        expect(r.amountMinor, expected.$2);
        expect(r.categoryKey, expected.$3);
        expect(r.date, now);
        expect(r.dateWasExplicit, isFalse);
      });
    });

    test('note is title cased description', () {
      expect(parse('Fuel 1200').note, 'Fuel');
      expect(parse('lunch 250').note, 'Lunch');
    });
  });

  group('voice style sentences', () {
    test('Spent 300 on lunch', () {
      final r = parse('Spent 300 on lunch');
      expect(r.type, TxnType.expense);
      expect(r.amountMinor, 30000);
      expect(r.categoryKey, Categories.food);
      expect(r.note, 'Lunch');
    });

    test('Paid 1200 for fuel', () {
      final r = parse('Paid 1200 for fuel');
      expect(r.categoryKey, Categories.fuel);
      expect(r.amountMinor, 120000);
    });

    test('Received salary 50000', () {
      final r = parse('Received salary 50000');
      expect(r.type, TxnType.income);
      expect(r.categoryKey, Categories.salary);
    });

    test('number words', () {
      expect(parse('spent two hundred fifty on lunch').amountMinor, 25000);
      expect(parse('salary fifty thousand').amountMinor, 5000000);
      expect(parse('rent 1.5 lakh').amountMinor, 15000000);
    });
  });

  group('amounts', () {
    test('k suffix', () => expect(parse('groceries 1.5k').amountMinor, 150000));
    test('currency prefix', () {
      final r = parse('rs 450 swiggy');
      expect(r.amountMinor, 45000);
      expect(r.categoryKey, Categories.food);
    });
    test('commas', () => expect(parse('laptop 1,25,000').amountMinor, 12500000));
    test('decimals are not dates', () {
      final r = parse('lunch 12.50');
      expect(r.amountMinor, 1250);
      expect(r.dateWasExplicit, isFalse);
    });
    test('largest number wins without currency marker', () {
      final r = parse('2 coffees 300');
      expect(r.amountMinor, 30000);
      expect(r.categoryKey, Categories.food);
    });
    test('no amount returns null', () {
      expect(parser.parse('hello there', now: now), isNull);
      expect(parser.parse('   ', now: now), isNull);
    });
  });

  group('dates', () {
    test('yesterday', () {
      final r = parse('uber 230 yesterday');
      expect(r.date, DateTime(2026, 12, 8, 12));
      expect(r.categoryKey, Categories.transport);
      expect(r.dateWasExplicit, isTrue);
    });
    test('day before yesterday', () => expect(parse('dinner 600 day before yesterday').date, DateTime(2026, 12, 7, 12)));
    test('on 5th', () => expect(parse('zomato 350 on 5th').date, DateTime(2026, 12, 5, 12)));
    test('dd/mm', () {
      final r = parse('lunch 250 12/11');
      expect(r.date, DateTime(2026, 11, 12, 12));
      expect(r.amountMinor, 25000);
    });
    test('month name', () => expect(parse('movie 400 3 dec').date, DateTime(2026, 12, 3, 12)));
    test('weekday means most recent', () => expect(parse('petrol 900 monday').date, DateTime(2026, 12, 7, 12)));
    test('future date without year means last year', () {
      expect(parse('gift 500 25 dec').date, DateTime(2025, 12, 25, 12));
    });
  });

  group('payment method and cards', () {
    test('upi', () {
      final r = parse('coffee 120 via upi');
      expect(r.paymentMethod, PaymentMethod.upi);
      expect(r.categoryKey, Categories.food);
    });
    test('cash', () => expect(parse('auto 60 cash').paymentMethod, PaymentMethod.cash));
    test('cashback is not cash', () {
      final r = parse('cashback 50');
      expect(r.paymentMethod, isNull);
      expect(r.type, TxnType.income);
    });
    test('unspecified method is null', () => expect(parse('lunch 250').paymentMethod, isNull));

    test('card matched by bank name', () {
      final card = CreditCard(
        id: 1,
        nickname: 'HDFC Credit Card',
        bank: 'HDFC',
        last4: '1234',
        creditLimitMinor: 10000000,
        statementDay: 15,
        dueDay: 5,
        createdAt: DateTime(2026),
      );
      final p = QuickEntryParser(cards: [card]);
      final r = parse('fuel 1500 hdfc card', p);
      expect(r.paymentMethod, PaymentMethod.creditCard);
      expect(r.cardId, 1);
      expect(r.amountMinor, 150000);
      expect(r.categoryKey, Categories.fuel);
    });
  });

  group('income detection', () {
    test('refund is income', () {
      final r = parse('refund 200 amazon');
      expect(r.type, TxnType.income);
      expect(r.categoryKey, Categories.otherIncome);
    });
    test('received from person', () {
      final r = parse('received 500 from rahul');
      expect(r.type, TxnType.income);
    });
  });

  group('learning', () {
    test('learned rule beats keywords and unknown words', () {
      final p = QuickEntryParser(rules: [
        MerchantRule(keyword: 'chaayos', categoryKey: Categories.food, updatedAt: DateTime(2026)),
      ]);
      final r = parse('chaayos 180', p);
      expect(r.categoryKey, Categories.food);
      expect(r.learnedCategory, isTrue);
    });
    test('unknown text falls back to Other', () {
      final r = parse('xyz 99');
      expect(r.categoryKey, Categories.otherExpense);
      expect(r.learnKeyword, 'xyz');
    });
  });
}
