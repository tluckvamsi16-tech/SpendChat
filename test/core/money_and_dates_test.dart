import 'package:spendchat/core/utils/date_utils.dart';
import 'package:spendchat/core/utils/money.dart';
import 'package:spendchat/domain/services/category_matcher.dart';
import 'package:spendchat/domain/services/number_words.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Money', () {
    test('indian grouping', () {
      Money.symbol = '₹';
      expect(Money.format(10000000), '₹1,00,000');
      expect(Money.format(123450), '₹1,234.50');
      expect(Money.format(-50000), '-₹500');
      expect(Money.format(25000, signed: true), '+₹250');
    });
    test('compact', () {
      expect(Money.compact(15000000), '₹1.5L');
      expect(Money.compact(4500000), '₹45K');
      expect(Money.compact(95000), '₹950');
      expect(Money.compact(250000000), '₹25L');
      expect(Money.compact(3000000000), '₹3Cr');
    });
    test('parse', () {
      expect(Money.parse('1,200'), 120000);
      expect(Money.parse('₹ 450.5'), 45050);
      expect(Money.parse('abc'), isNull);
      expect(Money.parse('1.2.3'), isNull);
      expect(Money.plain(123405), '1234.05');
      expect(Money.editable(120000), '1200');
    });
  });

  group('DateMath', () {
    test('clamps and adds months', () {
      expect(DateMath.clampedDate(2027, 2, 31), DateTime(2027, 2, 28));
      expect(DateMath.clampedDate(2026, 13, 5), DateTime(2027, 1, 5));
      expect(DateMath.addMonths(DateTime(2026, 1, 31), 1), DateTime(2026, 2, 28));
      expect(DateMath.monthKey(DateTime(2026, 3, 9)), '2026-03');
    });
    test('relative labels', () {
      final now = DateTime(2026, 12, 9, 10);
      expect(Fmt.relativeDay(DateTime(2026, 12, 9, 23), now: now), 'Today');
      expect(Fmt.relativeDay(DateTime(2026, 12, 8), now: now), 'Yesterday');
      expect(Fmt.dueIn(DateTime(2026, 12, 12), now: now), 'Due in 3 days');
      expect(Fmt.dueIn(DateTime(2026, 12, 7), now: now), 'Overdue by 2 days');
    });
  });

  group('NumberWords', () {
    test('converts sequences', () {
      expect(NumberWords.replaceInText('spent two hundred and fifty on lunch'), 'spent 250 on lunch');
      expect(NumberWords.replaceInText('salary fifty thousand'), 'salary 50000');
      expect(NumberWords.replaceInText('rent 1.5 lakh'), 'rent 150000');
      expect(NumberWords.replaceInText('one lakh twenty thousand'), '120000');
      expect(NumberWords.replaceInText('no numbers here'), 'no numbers here');
    });
  });

  group('CategoryMatcher.keywordFor', () {
    test('keeps meaningful words only', () {
      expect(CategoryMatcher.keywordFor('Paid at SWIGGY Bangalore'), 'swiggy bangalore');
      expect(CategoryMatcher.keywordFor('for 250'), isNull);
      expect(CategoryMatcher.keywordFor(null), isNull);
    });
  });
}
