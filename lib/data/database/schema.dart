/// SQLite schema. Money columns are INTEGER minor units; dates are INTEGER
/// milliseconds since epoch (local time is reconstructed on read).
abstract final class Schema {
  static const int version = 1;

  static const tCards = 'credit_cards';
  static const tTxns = 'transactions';
  static const tEmis = 'emis';
  static const tRecurring = 'recurring_rules';
  static const tBills = 'bills';
  static const tBudgets = 'budgets';
  static const tGoals = 'savings_goals';
  static const tGoalContrib = 'goal_contributions';
  static const tRules = 'merchant_rules';
  static const tSms = 'detected_sms';
  static const tChat = 'chat_messages';
  static const tSettings = 'settings';

  /// Parent tables first. Used for create, backup and restore ordering.
  static const tablesInOrder = [
    tCards, tTxns, tEmis, tRecurring, tBills, tBudgets, tGoals, tGoalContrib,
    tRules, tSms, tChat, tSettings,
  ];

  static const List<String> create = [
    '''
CREATE TABLE $tCards (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  nickname TEXT NOT NULL,
  bank TEXT,
  last4 TEXT,
  credit_limit_minor INTEGER NOT NULL CHECK (credit_limit_minor >= 0),
  statement_day INTEGER NOT NULL CHECK (statement_day BETWEEN 1 AND 31),
  due_day INTEGER NOT NULL CHECK (due_day BETWEEN 1 AND 31),
  opening_outstanding_minor INTEGER NOT NULL DEFAULT 0,
  minimum_due_minor INTEGER,
  archived INTEGER NOT NULL DEFAULT 0,
  created_at INTEGER NOT NULL
)''',
    '''
CREATE TABLE $tTxns (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  type TEXT NOT NULL CHECK (type IN ('income','expense')),
  amount_minor INTEGER NOT NULL CHECK (amount_minor > 0),
  category TEXT NOT NULL,
  note TEXT,
  merchant TEXT,
  date INTEGER NOT NULL,
  payment_method TEXT NOT NULL,
  card_id INTEGER REFERENCES $tCards(id) ON DELETE SET NULL,
  source TEXT NOT NULL,
  recurring_id INTEGER,
  emi_id INTEGER,
  created_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL,
  deleted_at INTEGER
)''',
    'CREATE INDEX idx_txn_date ON $tTxns(date)',
    'CREATE INDEX idx_txn_card ON $tTxns(card_id)',
    'CREATE INDEX idx_txn_category ON $tTxns(category)',
    'CREATE INDEX idx_txn_deleted ON $tTxns(deleted_at)',
    '''
CREATE TABLE $tEmis (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT NOT NULL,
  kind TEXT NOT NULL,
  monthly_minor INTEGER NOT NULL CHECK (monthly_minor > 0),
  total_months INTEGER NOT NULL CHECK (total_months > 0),
  remaining_months INTEGER NOT NULL CHECK (remaining_months >= 0),
  next_due_date INTEGER NOT NULL,
  anchor_day INTEGER NOT NULL,
  card_id INTEGER REFERENCES $tCards(id) ON DELETE SET NULL,
  auto_record INTEGER NOT NULL DEFAULT 1,
  active INTEGER NOT NULL DEFAULT 1,
  created_at INTEGER NOT NULL
)''',
    '''
CREATE TABLE $tRecurring (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  title TEXT NOT NULL,
  type TEXT NOT NULL,
  amount_minor INTEGER NOT NULL CHECK (amount_minor > 0),
  category TEXT NOT NULL,
  payment_method TEXT NOT NULL,
  card_id INTEGER REFERENCES $tCards(id) ON DELETE SET NULL,
  frequency TEXT NOT NULL,
  next_run INTEGER NOT NULL,
  anchor_day INTEGER NOT NULL,
  auto_add INTEGER NOT NULL DEFAULT 1,
  active INTEGER NOT NULL DEFAULT 1,
  note TEXT,
  created_at INTEGER NOT NULL
)''',
    '''
CREATE TABLE $tBills (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT NOT NULL,
  kind TEXT NOT NULL,
  amount_minor INTEGER,
  next_due_date INTEGER NOT NULL,
  frequency TEXT NOT NULL,
  anchor_day INTEGER NOT NULL,
  remind INTEGER NOT NULL DEFAULT 1,
  active INTEGER NOT NULL DEFAULT 1,
  created_at INTEGER NOT NULL
)''',
    '''
CREATE TABLE $tBudgets (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  category TEXT NOT NULL UNIQUE,
  limit_minor INTEGER NOT NULL CHECK (limit_minor > 0)
)''',
    '''
CREATE TABLE $tGoals (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT NOT NULL,
  target_minor INTEGER NOT NULL CHECK (target_minor > 0),
  saved_minor INTEGER NOT NULL DEFAULT 0,
  target_date INTEGER,
  created_at INTEGER NOT NULL
)''',
    '''
CREATE TABLE $tGoalContrib (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  goal_id INTEGER NOT NULL REFERENCES $tGoals(id) ON DELETE CASCADE,
  amount_minor INTEGER NOT NULL,
  date INTEGER NOT NULL,
  note TEXT
)''',
    '''
CREATE TABLE $tRules (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  keyword TEXT NOT NULL UNIQUE,
  category TEXT NOT NULL,
  hits INTEGER NOT NULL DEFAULT 1,
  updated_at INTEGER NOT NULL
)''',
    '''
CREATE TABLE $tSms (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  hash TEXT NOT NULL UNIQUE,
  sender TEXT NOT NULL,
  body TEXT NOT NULL,
  received_at INTEGER NOT NULL,
  txn_date INTEGER NOT NULL,
  type TEXT NOT NULL,
  amount_minor INTEGER NOT NULL,
  merchant TEXT,
  card_last4 TEXT,
  account_last4 TEXT,
  is_card INTEGER NOT NULL DEFAULT 0,
  status TEXT NOT NULL DEFAULT 'pending',
  transaction_id INTEGER
)''',
    'CREATE INDEX idx_sms_status ON $tSms(status)',
    '''
CREATE TABLE $tChat (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  text TEXT NOT NULL,
  transaction_id INTEGER,
  is_error INTEGER NOT NULL DEFAULT 0,
  source TEXT NOT NULL DEFAULT 'chat',
  created_at INTEGER NOT NULL
)''',
    '''
CREATE TABLE $tSettings (
  key TEXT PRIMARY KEY,
  value TEXT NOT NULL
)''',
  ];

  /// Incremental migrations keyed by the version they upgrade TO.
  /// Example for a future v2:
  ///   2: ['ALTER TABLE transactions ADD COLUMN tags TEXT'],
  static const Map<int, List<String>> migrations = {};
}
