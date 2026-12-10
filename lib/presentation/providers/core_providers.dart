import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite/sqflite.dart';

import '../../core/monetization/monetization.dart';
import '../../core/utils/money.dart';
import '../../data/database/app_database.dart';
import '../../data/repositories/simple_repositories_impl.dart';
import '../../data/repositories/transaction_repository_impl.dart';
import '../../domain/entities/misc_entities.dart';
import '../../domain/repositories/repositories.dart';
import '../../services/auth_service.dart';
import '../../services/automation_service.dart';
import '../../services/backup_service.dart';
import '../../services/export_service.dart';
import '../../services/notification_service.dart';
import '../../services/sms_platform_service.dart';
import '../../services/voice_service.dart';

// ------------------------------------------------- overridden in main()

final databaseProvider = Provider<AppDatabase>(
  (ref) => throw UnimplementedError('databaseProvider must be overridden in main()'),
);

final notificationServiceProvider = Provider<NotificationService>(
  (ref) => throw UnimplementedError('notificationServiceProvider must be overridden in main()'),
);

final initialSettingsProvider = Provider<AppSettings>(
  (ref) => throw UnimplementedError('initialSettingsProvider must be overridden in main()'),
);

// -------------------------------------------------------- repositories

final _sqlProvider = Provider<Database>((ref) => ref.watch(databaseProvider).db);

final transactionRepositoryProvider =
    Provider<TransactionRepository>((ref) => TransactionRepositoryImpl(ref.watch(_sqlProvider)));
final cardRepositoryProvider = Provider<CardRepository>((ref) => CardRepositoryImpl(ref.watch(_sqlProvider)));
final emiRepositoryProvider = Provider<EmiRepository>((ref) => EmiRepositoryImpl(ref.watch(_sqlProvider)));
final recurringRepositoryProvider =
    Provider<RecurringRepository>((ref) => RecurringRepositoryImpl(ref.watch(_sqlProvider)));
final billRepositoryProvider = Provider<BillRepository>((ref) => BillRepositoryImpl(ref.watch(_sqlProvider)));
final budgetRepositoryProvider = Provider<BudgetRepository>((ref) => BudgetRepositoryImpl(ref.watch(_sqlProvider)));
final goalRepositoryProvider = Provider<GoalRepository>((ref) => GoalRepositoryImpl(ref.watch(_sqlProvider)));
final learningRepositoryProvider =
    Provider<LearningRepository>((ref) => LearningRepositoryImpl(ref.watch(_sqlProvider)));
final detectedSmsRepositoryProvider =
    Provider<DetectedSmsRepository>((ref) => DetectedSmsRepositoryImpl(ref.watch(_sqlProvider)));
final chatRepositoryProvider = Provider<ChatRepository>((ref) => ChatRepositoryImpl(ref.watch(_sqlProvider)));
final settingsRepositoryProvider =
    Provider<SettingsRepository>((ref) => SettingsRepositoryImpl(ref.watch(_sqlProvider)));

// ------------------------------------------------------------ services

final smsPlatformProvider = Provider<SmsPlatformService>((ref) {
  final service = SmsPlatformService();
  ref.onDispose(service.dispose);
  return service;
});

final voiceServiceProvider = Provider<VoiceService>((ref) => VoiceService());
final authServiceProvider = Provider<AuthService>((ref) => AuthService());
final backupServiceProvider = Provider<BackupService>((ref) => BackupService(ref.watch(_sqlProvider)));
final exportServiceProvider = Provider<ExportService>((ref) => ExportService());

/// Monetization hooks; disabled implementations by default.
final adServiceProvider = Provider<AdService>((ref) => const DisabledAdService());
final premiumServiceProvider = Provider<PremiumService>((ref) => const FreePremiumService());

final automationServiceProvider = Provider<AutomationService>((ref) => AutomationService(
      transactions: ref.watch(transactionRepositoryProvider),
      cards: ref.watch(cardRepositoryProvider),
      emis: ref.watch(emiRepositoryProvider),
      recurring: ref.watch(recurringRepositoryProvider),
      bills: ref.watch(billRepositoryProvider),
      budgets: ref.watch(budgetRepositoryProvider),
      settings: ref.watch(settingsRepositoryProvider),
      notifications: ref.watch(notificationServiceProvider),
    ));

// ------------------------------------------------------- invalidation

/// Bumped after every write. Read-side providers watch it, so one call
/// refreshes every list, total and chart in the app.
final dataVersionProvider = NotifierProvider<DataVersion, int>(DataVersion.new);

class DataVersion extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state = state + 1;
}

// ------------------------------------------------------------ settings

final settingsProvider = NotifierProvider<SettingsController, AppSettings>(SettingsController.new);

class SettingsController extends Notifier<AppSettings> {
  @override
  AppSettings build() => ref.watch(initialSettingsProvider);

  Future<void> save(AppSettings next) async {
    state = next;
    Money.symbol = next.currencySymbol;
    await ref.read(settingsRepositoryProvider).setAll(next.toMap());
  }

  /// Reloads from the database (used after restoring a backup).
  Future<void> reload() async {
    final map = await ref.read(settingsRepositoryProvider).all();
    final loaded = AppSettings.fromMap(map);
    // Device-only security flags are kept from the current state.
    state = loaded.copyWith(lockEnabled: state.lockEnabled, biometricEnabled: state.biometricEnabled);
    Money.symbol = state.currencySymbol;
  }
}

// ---------------------------------------------------------- navigation

/// Bottom tab order. Overview opens first.
abstract final class HomeTabs {
  static const overview = 0;
  static const chat = 1;
  static const history = 2;
  static const reports = 3;
  static const settings = 4;
}

/// Selected bottom navigation tab.
final homeTabProvider = NotifierProvider<HomeTab, int>(HomeTab.new);

class HomeTab extends Notifier<int> {
  @override
  int build() => 0;

  void select(int index) => state = index;
}

/// App lock state.
final appLockProvider = NotifierProvider<AppLock, bool>(AppLock.new);

class AppLock extends Notifier<bool> {
  @override
  bool build() => ref.read(initialSettingsProvider).lockEnabled;

  void lock() {
    if (ref.read(settingsProvider).lockEnabled) state = true;
  }

  void unlock() => state = false;
}
