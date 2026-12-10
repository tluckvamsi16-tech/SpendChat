import 'package:spendchat/domain/entities/txn_type.dart';
import 'package:spendchat/domain/services/sms_parser.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('SmsParser', () {
    test('card spend at merchant (spec example)', () {
      final at = DateTime(2026, 12, 9, 13, 5);
      final r = SmsParser.parse('Rs.450 spent on card ending 1234 at Swiggy', receivedAt: at)!;
      expect(r.type, TxnType.expense);
      expect(r.amountMinor, 45000);
      expect(r.merchant, 'Swiggy');
      expect(r.cardLast4, '1234');
      expect(r.isCard, isTrue);
      expect(r.date, at);
    });

    test('plain account debit (spec example)', () {
      final r = SmsParser.parse('Rs.2500 debited from your account', receivedAt: DateTime(2026, 12, 9))!;
      expect(r.type, TxnType.expense);
      expect(r.amountMinor, 250000);
      expect(r.merchant, isNull);
      expect(r.cardLast4, isNull);
    });

    test('UPI credit with sender, ignores available balance', () {
      final at = DateTime(2026, 12, 5, 18);
      final r = SmsParser.parse(
        'INR 5,000.00 credited to your A/c XX4321 on 05-12-26 by UPI from RAHUL SHARMA. Avl Bal INR 20,000.00',
        receivedAt: at,
      )!;
      expect(r.type, TxnType.income);
      expect(r.amountMinor, 500000);
      expect(r.accountLast4, '4321');
      expect(r.merchant, 'Rahul Sharma');
      expect(r.isUpi, isTrue);
    });

    test('credit card usage with avl limit and textual date', () {
      final at = DateTime(2026, 12, 8, 20);
      final r = SmsParser.parse(
        'Your ICICI Bank Credit Card XX9876 has been used for a transaction of INR 1,299.00 on 08-Dec-26 '
        'at AMAZON PAY. Avl Limit: INR 98,701.00',
        receivedAt: at,
      )!;
      expect(r.type, TxnType.expense);
      expect(r.amountMinor, 129900);
      expect(r.cardLast4, '9876');
      expect(r.merchant, 'Amazon Pay');
      expect(r.date, at);
    });

    test('UPI debit to VPA', () {
      final r = SmsParser.parse(
        'Rs 120.00 debited from A/c XX1111 on 07-12-26 to VPA swiggy.upi@axisbank (UPI Ref 1234)',
        receivedAt: DateTime(2026, 12, 7, 10),
      )!;
      expect(r.amountMinor, 12000);
      expect(r.merchant, 'Swiggy');
      expect(r.accountLast4, '1111');
    });

    test('older transaction date in SMS is used', () {
      final r = SmsParser.parse('Rs 999 debited from a/c XX22 on 02-12-2026 at DMART',
          receivedAt: DateTime(2026, 12, 4, 9))!;
      expect(r.date, DateTime(2026, 12, 2, 12));
    });

    test('first debit/credit keyword decides direction', () {
      final r = SmsParser.parse('Rs 300 debited from A/c XX12 and credited to VPA abc@okaxis',
          receivedAt: DateTime(2026, 12, 9))!;
      expect(r.type, TxnType.expense);
    });

    test('rejects OTPs, promos, reminders and failures', () {
      final at = DateTime(2026, 12, 9);
      for (final body in [
        '123456 is your OTP for txn of Rs 500 at Amazon. Do not share.',
        'Get a pre-approved loan of Rs 5,00,000. Apply now!',
        'Your card bill of Rs 12,000 is due on 15-12-26.',
        'Txn of Rs 500 at Amazon failed due to insufficient balance.',
        'Rs 2,000 will be debited on 10-12-26 for your SIP.',
        'Hello! How are you?',
      ]) {
        expect(SmsParser.parse(body, receivedAt: at), isNull, reason: body);
        expect(SmsParser.looksLikeTransaction(body), isFalse, reason: body);
      }
    });

    test('pre-check accepts real transactions', () {
      expect(SmsParser.looksLikeTransaction('Rs.450 spent on card ending 1234 at Swiggy'), isTrue);
    });
  });
}
