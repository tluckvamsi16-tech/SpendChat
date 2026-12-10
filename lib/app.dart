import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/theme/app_theme.dart';
import 'core/utils/money.dart';
import 'domain/entities/misc_entities.dart';
import 'presentation/providers/controllers.dart';
import 'presentation/providers/core_providers.dart';
import 'presentation/screens/bills/bills_screen.dart';
import 'presentation/screens/budgets/budgets_screen.dart';
import 'presentation/screens/security/lock_screen.dart';
import 'presentation/screens/shell/home_shell.dart';
import 'presentation/screens/sms/sms_review_screen.dart';
import 'presentation/screens/transactions/transaction_form_screen.dart';
import 'presentation/widgets/common.dart';
import 'services/sms_platform_service.dart';

class SpendChatApp extends ConsumerStatefulWidget {
  const SpendChatApp({super.key});

  @override
  ConsumerState<SpendChatApp> createState() => _SpendChatAppState();
}

class _SpendChatAppState extends ConsumerState<SpendChatApp> with WidgetsBindingObserver {
  static const _relockAfter = Duration(seconds: 30);

  DateTime? _pausedAt;
  StreamSubscription<SmsNotificationAction>? _smsSub;
  SmsNotificationAction? _deferredAction;
  bool _catchingUp = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _startup());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _smsSub?.cancel();
    super.dispose();
  }

  Future<void> _startup() async {
    final notifications = ref.read(notificationServiceProvider);
    notifications.onTap = _handlePayload;

    final settings = ref.read(settingsProvider);
    if (!settings.onboarded) {
      await notifications.requestPermission();
      await ref.read(settingsProvider.notifier).save(settings.copyWith(onboarded: true));
    }

    await _catchUp();

    final payload = await notifications.launchPayload();
    if (payload != null) _handlePayload(payload);

    final sms = ref.read(smsPlatformProvider);
    if (sms.isSupported) {
      await sms.setEnabled(ref.read(settingsProvider).smsDetectionEnabled);
      _smsSub = sms.actions.listen(_handleSmsAction);
      final launch = await sms.takeLaunchAction();
      if (launch != null) _handleSmsAction(launch);
    }
  }

  /// Runs recurring/EMI jobs, imports queued SMS and refreshes reminders.
  Future<void> _catchUp() async {
    if (_catchingUp) return;
    _catchingUp = true;
    try {
      final automation = ref.read(automationServiceProvider);
      final report = await automation.runDueJobs();
      await ref.read(transactionRepositoryProvider).purgeDeleted();
      if (ref.read(settingsProvider).smsDetectionEnabled) {
        final added = await ref.read(smsControllerProvider).syncPending();
        if (added > 0) showSnack('$added new transaction${added == 1 ? '' : 's'} detected from SMS');
      }
      if (report.changedData) {
        final n = report.recurringAdded + report.emiAdded;
        showSnack('Added $n scheduled transaction${n == 1 ? '' : 's'}');
      }
      ref.read(dataVersionProvider.notifier).bump();
      await ref.read(reminderSchedulerProvider)();
    } catch (e) {
      debugPrint('Catch-up failed: $e');
    } finally {
      _catchingUp = false;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
        _pausedAt ??= DateTime.now();
      case AppLifecycleState.resumed:
        final pausedAt = _pausedAt;
        _pausedAt = null;
        if (pausedAt != null && DateTime.now().difference(pausedAt) > _relockAfter) {
          ref.read(appLockProvider.notifier).lock();
        }
        unawaited(_catchUp());
      case AppLifecycleState.inactive:
      case AppLifecycleState.detached:
        break;
    }
  }

  void _handlePayload(String? payload) {
    final nav = navigatorKey.currentState;
    switch (payload) {
      case 'route:quick':
        nav?.popUntil((r) => r.isFirst);
        ref.read(homeTabProvider.notifier).select(HomeTabs.chat);
      case 'route:bills':
        nav?.push(MaterialPageRoute<void>(builder: (_) => const BillsScreen()));
      case 'route:budgets':
        nav?.push(MaterialPageRoute<void>(builder: (_) => const BudgetsScreen()));
    }
  }

  Future<void> _handleSmsAction(SmsNotificationAction action) async {
    if (ref.read(appLockProvider)) {
      _deferredAction = action; // processed after unlock
      return;
    }
    final controller = ref.read(smsControllerProvider);
    final detected = await controller.byHash(action.hash);
    final nav = navigatorKey.currentState;
    if (detected == null || nav == null) {
      nav?.push(MaterialPageRoute<void>(builder: (_) => const SmsReviewScreen()));
      return;
    }
    switch (action.action) {
      case 'save':
        final result = await guarded(() => controller.confirm(detected));
        if (result != null) {
          showSnack('Saved ${Money.format(result.entry.amountMinor)} · ${result.entry.displayTitle}');
          if (result.budgetWarning != null) showSnack(result.budgetWarning!);
        }
      case 'edit':
        final draft = await controller.draftFor(detected);
        await nav.push(MaterialPageRoute<void>(
          builder: (_) => TransactionFormScreen(
            initial: draft,
            title: 'Review transaction',
            onSubmit: (edited) => controller.confirm(detected, edited: edited),
          ),
        ));
      default:
        await nav.push(MaterialPageRoute<void>(builder: (_) => const SmsReviewScreen()));
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final locked = ref.watch(appLockProvider);

    ref.listen<bool>(appLockProvider, (prev, next) {
      if (prev == true && next == false && _deferredAction != null) {
        final a = _deferredAction!;
        _deferredAction = null;
        _handleSmsAction(a);
      }
    });

    return MaterialApp(
      title: 'SpendChat',
      debugShowCheckedModeBanner: false,
      navigatorKey: navigatorKey,
      scaffoldMessengerKey: scaffoldMessengerKey,
      theme: AppTheme.light(settings.accent),
      darkTheme: AppTheme.dark(settings.accent),
      themeMode: switch (settings.themeMode) {
        AppThemeMode.light => ThemeMode.light,
        AppThemeMode.dark => ThemeMode.dark,
        AppThemeMode.system => ThemeMode.system,
      },
      home: const HomeShell(),
      builder: (context, child) => Stack(
        children: [
          child ?? const SizedBox.shrink(),
          // Own Overlay: the lock sits above the Navigator, and tooltips /
          // ink effects need an Overlay ancestor.
          if (locked)
            Positioned.fill(
              child: Overlay(initialEntries: [OverlayEntry(builder: (_) => const LockScreen())]),
            ),
        ],
      ),
    );
  }
}
