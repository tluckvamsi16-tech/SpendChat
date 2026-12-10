import 'txn_type.dart';

/// A built-in category. Keys are persisted; labels are presentation only.
class CategoryDef {
  const CategoryDef(this.key, this.label, this.type, this.keywords);

  final String key;
  final String label;
  final TxnType type;

  /// Lowercase words/phrases used by the offline category matcher.
  final List<String> keywords;
}

abstract final class Categories {
  // Expense keys
  static const food = 'food';
  static const groceries = 'groceries';
  static const fuel = 'fuel';
  static const transport = 'transport';
  static const rent = 'rent';
  static const emi = 'emi';
  static const utilities = 'utilities';
  static const shopping = 'shopping';
  static const entertainment = 'entertainment';
  static const health = 'health';
  static const education = 'education';
  static const travel = 'travel';
  static const creditCardBill = 'credit_card_bill';
  static const otherExpense = 'other';

  // Income keys
  static const salary = 'salary';
  static const freelance = 'freelance';
  static const business = 'business';
  static const investment = 'investment';
  static const gifts = 'gifts';
  static const otherIncome = 'other_income';

  static const List<CategoryDef> expense = [
    CategoryDef(food, 'Food', TxnType.expense, [
      'lunch', 'dinner', 'breakfast', 'brunch', 'snack', 'snacks', 'coffee',
      'tea', 'chai', 'food', 'meal', 'restaurant', 'swiggy', 'zomato',
      'pizza', 'burger', 'biryani', 'cafe', 'dominos', 'mcdonalds', 'kfc',
      'starbucks', 'juice', 'bakery', 'eat', 'eating', 'dine', 'dining',
      'tiffin', 'canteen', 'icecream', 'ice cream', 'sweets', 'dessert',
    ]),
    CategoryDef(groceries, 'Groceries', TxnType.expense, [
      'grocery', 'groceries', 'vegetables', 'veggies', 'vegetable', 'fruits',
      'fruit', 'milk', 'bigbasket', 'big basket', 'blinkit', 'zepto',
      'instamart', 'dmart', 'd mart', 'kirana', 'supermarket', 'provisions',
      'ration', 'eggs', 'bread', 'jiomart', 'more supermarket', 'reliance fresh',
    ]),
    CategoryDef(fuel, 'Fuel', TxnType.expense, [
      'fuel', 'petrol', 'diesel', 'cng', 'gas station', 'petrol pump',
      'fuel station', 'indian oil', 'iocl', 'hpcl', 'bpcl', 'bharat petroleum',
      'hindustan petroleum', 'shell', 'nayara',
    ]),
    CategoryDef(transport, 'Transport', TxnType.expense, [
      'uber', 'ola', 'rapido', 'auto', 'cab', 'taxi', 'bus', 'metro', 'train',
      'parking', 'toll', 'fastag', 'transport', 'rickshaw', 'commute', 'namma yatri',
    ]),
    CategoryDef(rent, 'Rent', TxnType.expense, [
      'rent', 'house rent', 'maintenance', 'pg', 'hostel', 'society',
    ]),
    CategoryDef(emi, 'EMI', TxnType.expense, ['emi', 'loan', 'installment', 'instalment']),
    CategoryDef(utilities, 'Utilities', TxnType.expense, [
      'electricity', 'power bill', 'current bill', 'water', 'water bill',
      'internet', 'wifi', 'broadband', 'mobile', 'recharge', 'phone bill',
      'gas bill', 'cylinder', 'lpg', 'dth', 'jio', 'airtel', 'bsnl', 'bescom',
      'utility', 'utilities', 'postpaid', 'prepaid',
    ]),
    CategoryDef(shopping, 'Shopping', TxnType.expense, [
      'amazon', 'flipkart', 'myntra', 'ajio', 'meesho', 'shopping', 'clothes',
      'shoes', 'shirt', 'dress', 'electronics', 'gadget', 'nykaa', 'decathlon',
      'ikea', 'croma', 'mall', 'tata cliq',
    ]),
    CategoryDef(entertainment, 'Entertainment', TxnType.expense, [
      'movie', 'movies', 'netflix', 'prime video', 'hotstar', 'spotify',
      'bookmyshow', 'pvr', 'inox', 'concert', 'game', 'games', 'party', 'pub',
      'bar', 'beer', 'outing', 'youtube premium', 'subscription',
    ]),
    CategoryDef(health, 'Health', TxnType.expense, [
      'medicine', 'medicines', 'medical', 'pharmacy', 'doctor', 'hospital',
      'clinic', 'apollo', 'pharmeasy', '1mg', 'gym', 'health', 'dental',
      'lab test', 'checkup', 'netmeds', 'insurance',
    ]),
    CategoryDef(education, 'Education', TxnType.expense, [
      'course', 'books', 'book', 'tuition', 'school', 'college', 'fees',
      'udemy', 'coursera', 'exam', 'stationery', 'education', 'class',
    ]),
    CategoryDef(travel, 'Travel', TxnType.expense, [
      'flight', 'hotel', 'makemytrip', 'goibibo', 'irctc', 'travel', 'trip',
      'vacation', 'holiday', 'airbnb', 'oyo', 'cleartrip', 'visa', 'indigo',
      'air india', 'redbus',
    ]),
    CategoryDef(creditCardBill, 'Credit Card Bill', TxnType.expense, [
      'credit card bill', 'card bill', 'cc bill', 'card payment', 'credit card payment',
    ]),
    CategoryDef(otherExpense, 'Other', TxnType.expense, []),
  ];

  static const List<CategoryDef> income = [
    CategoryDef(salary, 'Salary', TxnType.income,
        ['salary', 'payroll', 'stipend', 'wages', 'bonus', 'incentive']),
    CategoryDef(freelance, 'Freelance', TxnType.income,
        ['freelance', 'client', 'consulting', 'gig', 'project payment']),
    CategoryDef(business, 'Business', TxnType.income,
        ['business', 'sales', 'revenue', 'shop income', 'profit']),
    CategoryDef(investment, 'Investment', TxnType.income, [
      'dividend', 'interest', 'mutual fund', 'stock', 'stocks', 'shares',
      'fd interest', 'returns', 'investment', 'redemption',
    ]),
    CategoryDef(gifts, 'Gifts', TxnType.income, ['gift', 'gifted', 'birthday money', 'shagun']),
    CategoryDef(otherIncome, 'Other', TxnType.income,
        ['refund', 'cashback', 'reimbursement', 'rent received']),
  ];

  static final List<CategoryDef> all = [...expense, ...income];

  static List<CategoryDef> forType(TxnType type) =>
      type == TxnType.income ? income : expense;

  static CategoryDef byKey(String key) => all.firstWhere(
        (c) => c.key == key,
        orElse: () => expense.last,
      );

  static bool isIncome(String key) => income.any((c) => c.key == key);

  /// Default category when nothing matches.
  static String fallback(TxnType type) =>
      type == TxnType.income ? otherIncome : otherExpense;
}
