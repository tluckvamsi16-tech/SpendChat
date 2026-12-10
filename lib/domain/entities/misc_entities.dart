import 'payment_method.dart';
import 'txn_type.dart';

/// A locally learned keyword -> category mapping (e.g. "swiggy" -> food).
class MerchantRule {
  const MerchantRule({
    this.id,
    required this.keyword,
    required this.categoryKey,
    this.hits = 1,
    required this.updatedAt,
  });

  final int? id;
  final String keyword;
  final String categoryKey;
  final int hits;
  final DateTime updatedAt;
}

enum DetectedStatus {
  pending,
  saved,
  ignored;

  static DetectedStatus parse(String? v) => DetectedStatus.values
      .firstWhere((e) => e.name == v, orElse: () => DetectedStatus.pending);
}

/// A bank / card SMS that was parsed into a candidate transaction.
/// It is never saved as a transaction without explicit user confirmation.
class DetectedSms {
  const DetectedSms({
    this.id,
    required this.hash,
    required this.sender,
    required this.body,
    required this.receivedAt,
    required this.type,
    required this.amountMinor,
    required this.transactionDate,
    this.merchant,
    this.cardLast4,
    this.accountLast4,
    this.isCardTxn = false,
    this.status = DetectedStatus.pending,
    this.transactionId,
  });

  final int? id;
  final String hash;
  final String sender;
  final String body;
  final DateTime receivedAt;
  final DateTime transactionDate;
  final TxnType type;
  final int amountMinor;
  final String? merchant;
  final String? cardLast4;
  final String? accountLast4;
  final bool isCardTxn;
  final DetectedStatus status;
  final int? transactionId;
}

/// One exchange in the chat-style quick entry screen.
class ChatMessage {
  const ChatMessage({
    this.id,
    required this.text,
    required this.createdAt,
    this.transactionId,
    this.isError = false,
    this.source = 'chat',
  });

  final int? id;
  final String text;
  final int? transactionId;
  final bool isError;
  final String source;
  final DateTime createdAt;
}

/// A frequently used entry, surfaced as a one-tap suggestion chip.
class FrequentEntry {
  const FrequentEntry({
    required this.title,
    required this.amountMinor,
    required this.categoryKey,
    required this.count,
  });
  final String title;
  final int amountMinor;
  final String categoryKey;
  final int count;
}

enum AppThemeMode { system, light, dark }

/// Accent colour chosen by the user. Hex values live in core/theme.
enum AppAccent {
  blue('Blue'),
  green('Green'),
  teal('Teal'),
  purple('Purple'),
  orange('Orange'),
  rose('Rose'),
  graphite('Graphite');

  const AppAccent(this.label);
  final String label;

  static AppAccent parse(String? v) =>
      AppAccent.values.firstWhere((e) => e.name == v, orElse: () => AppAccent.blue);
}

/// User preferences persisted in the `settings` table.
class AppSettings {
  const AppSettings({
    this.themeMode = AppThemeMode.system,
    this.accent = AppAccent.blue,
    this.currencySymbol = '₹',
    this.openingBalanceMinor = 0,
    this.defaultPaymentMethod = PaymentMethod.cash,
    this.smsDetectionEnabled = false,
    this.missedReminderEnabled = true,
    this.missedReminderHour = 21,
    this.missedReminderMinute = 0,
    this.billRemindersEnabled = true,
    this.lockEnabled = false,
    this.biometricEnabled = false,
    this.offlineVoice = false,
    this.onboarded = false,
  });

  final AppThemeMode themeMode;
  final AppAccent accent;
  final String currencySymbol;
  final int openingBalanceMinor;
  final PaymentMethod defaultPaymentMethod;
  final bool smsDetectionEnabled;
  final bool missedReminderEnabled;
  final int missedReminderHour;
  final int missedReminderMinute;
  final bool billRemindersEnabled;
  final bool lockEnabled;
  final bool biometricEnabled;
  final bool offlineVoice;
  final bool onboarded;

  /// Keys that must never be restored from a backup (device-specific).
  static const deviceOnlyKeys = {'lock_enabled', 'biometric_enabled'};

  factory AppSettings.fromMap(Map<String, String> m) {
    bool b(String k, bool d) => m[k] == null ? d : m[k] == '1';
    int i(String k, int d) => int.tryParse(m[k] ?? '') ?? d;
    return AppSettings(
      themeMode: AppThemeMode.values.firstWhere(
          (e) => e.name == m['theme_mode'],
          orElse: () => AppThemeMode.system),
      accent: AppAccent.parse(m['accent']),
      currencySymbol: m['currency_symbol'] ?? '₹',
      openingBalanceMinor: i('opening_balance', 0),
      defaultPaymentMethod: PaymentMethod.parse(m['default_payment_method']),
      smsDetectionEnabled: b('sms_enabled', false),
      missedReminderEnabled: b('missed_reminder', true),
      missedReminderHour: i('missed_reminder_hour', 21),
      missedReminderMinute: i('missed_reminder_minute', 0),
      billRemindersEnabled: b('bill_reminders', true),
      lockEnabled: b('lock_enabled', false),
      biometricEnabled: b('biometric_enabled', false),
      offlineVoice: b('offline_voice', false),
      onboarded: b('onboarded', false),
    );
  }

  Map<String, String> toMap() => {
        'theme_mode': themeMode.name,
        'accent': accent.name,
        'currency_symbol': currencySymbol,
        'opening_balance': '$openingBalanceMinor',
        'default_payment_method': defaultPaymentMethod.key,
        'sms_enabled': smsDetectionEnabled ? '1' : '0',
        'missed_reminder': missedReminderEnabled ? '1' : '0',
        'missed_reminder_hour': '$missedReminderHour',
        'missed_reminder_minute': '$missedReminderMinute',
        'bill_reminders': billRemindersEnabled ? '1' : '0',
        'lock_enabled': lockEnabled ? '1' : '0',
        'biometric_enabled': biometricEnabled ? '1' : '0',
        'offline_voice': offlineVoice ? '1' : '0',
        'onboarded': onboarded ? '1' : '0',
      };

  AppSettings copyWith({
    AppThemeMode? themeMode,
    AppAccent? accent,
    String? currencySymbol,
    int? openingBalanceMinor,
    PaymentMethod? defaultPaymentMethod,
    bool? smsDetectionEnabled,
    bool? missedReminderEnabled,
    int? missedReminderHour,
    int? missedReminderMinute,
    bool? billRemindersEnabled,
    bool? lockEnabled,
    bool? biometricEnabled,
    bool? offlineVoice,
    bool? onboarded,
  }) =>
      AppSettings(
        themeMode: themeMode ?? this.themeMode,
        accent: accent ?? this.accent,
        currencySymbol: currencySymbol ?? this.currencySymbol,
        openingBalanceMinor: openingBalanceMinor ?? this.openingBalanceMinor,
        defaultPaymentMethod: defaultPaymentMethod ?? this.defaultPaymentMethod,
        smsDetectionEnabled: smsDetectionEnabled ?? this.smsDetectionEnabled,
        missedReminderEnabled: missedReminderEnabled ?? this.missedReminderEnabled,
        missedReminderHour: missedReminderHour ?? this.missedReminderHour,
        missedReminderMinute: missedReminderMinute ?? this.missedReminderMinute,
        billRemindersEnabled: billRemindersEnabled ?? this.billRemindersEnabled,
        lockEnabled: lockEnabled ?? this.lockEnabled,
        biometricEnabled: biometricEnabled ?? this.biometricEnabled,
        offlineVoice: offlineVoice ?? this.offlineVoice,
        onboarded: onboarded ?? this.onboarded,
      );
}
