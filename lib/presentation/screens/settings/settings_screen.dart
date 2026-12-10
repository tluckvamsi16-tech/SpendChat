import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/money.dart';
import '../../../domain/entities/misc_entities.dart';
import '../../../domain/entities/payment_method.dart';
import '../../../domain/entities/transaction_filter.dart';
import '../../../services/auth_service.dart';
import '../../providers/controllers.dart';
import '../../providers/core_providers.dart';
import '../../widgets/common.dart';
import '../bills/bills_screen.dart';
import '../budgets/budgets_screen.dart';
import '../cards/cards_screen.dart';
import '../emi/emi_screen.dart';
import '../goals/goals_screen.dart';
import '../learning/category_rules_screen.dart';
import '../recurring/recurring_screen.dart';
import '../security/pin_setup_screen.dart';
import '../sms/sms_review_screen.dart';

final _biometricKindProvider = FutureProvider<BiometricKind>((ref) => ref.watch(authServiceProvider).biometricKind());

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  void _push(BuildContext context, Widget w) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => w));

  Future<void> _save(WidgetRef ref, AppSettings next) => ref.read(settingsProvider.notifier).save(next);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsProvider);
    final sms = ref.read(smsControllerProvider);
    final bio = ref.watch(_biometricKindProvider).maybeWhen(data: (b) => b, orElse: () => BiometricKind.none);
    final bioLabel = switch (bio) {
      BiometricKind.face => 'Face unlock',
      BiometricKind.fingerprint => 'Fingerprint unlock',
      _ => 'Biometric unlock',
    };

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          const _Header('Appearance'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: SegmentedButton<AppThemeMode>(
              segments: const [
                ButtonSegment(value: AppThemeMode.system, label: Text('System'), icon: Icon(Icons.brightness_auto)),
                ButtonSegment(value: AppThemeMode.light, label: Text('Light'), icon: Icon(Icons.light_mode_outlined)),
                ButtonSegment(value: AppThemeMode.dark, label: Text('Dark'), icon: Icon(Icons.dark_mode_outlined)),
              ],
              selected: {s.themeMode},
              onSelectionChanged: (v) => _save(ref, s.copyWith(themeMode: v.first)),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Text('Theme colour', style: TextStyle(fontSize: 14, color: Theme.of(context).colorScheme.onSurfaceVariant)),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Wrap(
              children: [
                for (final a in AppAccent.values)
                  _AccentDot(
                    accent: a,
                    selected: s.accent == a,
                    onTap: () => _save(ref, s.copyWith(accent: a)),
                  ),
              ],
            ),
          ),

          const _Header('Preferences'),
          ListTile(
            leading: const Icon(Icons.account_balance_wallet_outlined),
            title: const Text('Opening balance'),
            subtitle: Text('${Money.format(s.openingBalanceMinor)} · money you had before using the app'),
            onTap: () async {
              final v = await amountDialog(context, title: 'Opening balance', initialMinor: s.openingBalanceMinor);
              if (v != null) await _save(ref, s.copyWith(openingBalanceMinor: v));
            },
          ),
          ListTile(
            leading: Icon(paymentIcon(s.defaultPaymentMethod)),
            title: const Text('Default payment method'),
            subtitle: Text('${s.defaultPaymentMethod.label} · used for quick entries'),
            onTap: () async {
              final m = await showDialog<PaymentMethod>(
                context: context,
                builder: (ctx) => SimpleDialog(
                  title: const Text('Default payment method'),
                  children: [
                    for (final m in PaymentMethod.values)
                      SimpleDialogOption(
                        onPressed: () => Navigator.pop(ctx, m),
                        child: Row(children: [Icon(paymentIcon(m)), const SizedBox(width: 12), Text(m.label)]),
                      ),
                  ],
                ),
              );
              if (m != null) await _save(ref, s.copyWith(defaultPaymentMethod: m));
            },
          ),
          ListTile(
            leading: const Icon(Icons.currency_rupee),
            title: const Text('Currency symbol'),
            subtitle: Text(s.currencySymbol),
            onTap: () async {
              final symbol = await showDialog<String>(
                context: context,
                builder: (ctx) => SimpleDialog(
                  title: const Text('Currency symbol'),
                  children: [
                    for (final c in const ['₹', r'$', '€', '£', '¥', 'AED ', 'Rs '])
                      SimpleDialogOption(onPressed: () => Navigator.pop(ctx, c), child: Text(c.trim())),
                  ],
                ),
              );
              if (symbol != null) await _save(ref, s.copyWith(currencySymbol: symbol));
            },
          ),
          SwitchListTile(
            secondary: const Icon(Icons.mic_none),
            title: const Text('Prefer offline voice recognition'),
            subtitle: const Text('Uses the on-device speech model when your phone has one installed'),
            value: s.offlineVoice,
            onChanged: (v) => _save(ref, s.copyWith(offlineVoice: v)),
          ),

          const _Header('Money management'),
          _NavTile(Icons.credit_card, 'Credit cards', () => _push(context, const CardsScreen())),
          _NavTile(Icons.event_repeat_outlined, 'EMIs & loans', () => _push(context, const EmiScreen())),
          _NavTile(Icons.autorenew, 'Recurring transactions', () => _push(context, const RecurringScreen())),
          _NavTile(Icons.receipt_outlined, 'Upcoming bills', () => _push(context, const BillsScreen())),
          _NavTile(Icons.pie_chart_outline, 'Monthly budgets', () => _push(context, const BudgetsScreen())),
          _NavTile(Icons.savings_outlined, 'Savings goals', () => _push(context, const GoalsScreen())),
          _NavTile(Icons.auto_fix_high_outlined, 'Learned categories', () => _push(context, const CategoryRulesScreen())),

          if (sms.isSupported) ...[
            const _Header('SMS transaction detection'),
            SwitchListTile(
              secondary: const Icon(Icons.sms_outlined),
              title: const Text('Detect bank & card SMS'),
              subtitle: const Text('Read on-device only. Nothing is saved until you confirm.'),
              value: s.smsDetectionEnabled,
              onChanged: (v) async {
                final ok = await sms.setEnabled(v);
                if (!ok) showSnack('SMS permission is required. You can allow it in system settings.');
              },
            ),
            ListTile(
              leading: const Icon(Icons.manage_search),
              title: const Text('Scan inbox (last 30 days)'),
              enabled: s.smsDetectionEnabled,
              onTap: () async {
                final n = await sms.scanInbox();
                if (n < 0) {
                  showSnack('SMS permission denied.');
                } else {
                  showSnack(n == 0 ? 'No new transactions found.' : 'Found $n transaction${n == 1 ? '' : 's'} to review.');
                  if (n > 0 && context.mounted) _push(context, const SmsReviewScreen());
                }
              },
            ),
            _NavTile(Icons.inbox_outlined, 'Review detected transactions', () => _push(context, const SmsReviewScreen())),
          ],

          const _Header('Reminders'),
          SwitchListTile(
            secondary: const Icon(Icons.notifications_active_outlined),
            title: const Text('Missed expense reminder'),
            subtitle: Text('Evening nudge at ${_time(context, s.missedReminderHour, s.missedReminderMinute)} '
                "if you haven't recorded anything"),
            value: s.missedReminderEnabled,
            onChanged: (v) async {
              await _save(ref, s.copyWith(missedReminderEnabled: v));
              if (v) await ref.read(notificationServiceProvider).requestPermission();
              await ref.read(reminderSchedulerProvider)();
            },
          ),
          ListTile(
            leading: const SizedBox(width: 24),
            title: const Text('Reminder time'),
            enabled: s.missedReminderEnabled,
            trailing: Text(_time(context, s.missedReminderHour, s.missedReminderMinute)),
            onTap: () async {
              final picked = await showTimePicker(
                context: context,
                initialTime: TimeOfDay(hour: s.missedReminderHour, minute: s.missedReminderMinute),
              );
              if (picked == null) return;
              await _save(ref, s.copyWith(missedReminderHour: picked.hour, missedReminderMinute: picked.minute));
              await ref.read(reminderSchedulerProvider)();
            },
          ),
          SwitchListTile(
            secondary: const Icon(Icons.event_note_outlined),
            title: const Text('Bill & due date reminders'),
            subtitle: const Text('7, 3 and 1 day before bills, card dues and EMIs'),
            value: s.billRemindersEnabled,
            onChanged: (v) async {
              await _save(ref, s.copyWith(billRemindersEnabled: v));
              if (v) await ref.read(notificationServiceProvider).requestPermission();
              await ref.read(reminderSchedulerProvider)();
            },
          ),

          const _Header('Security'),
          SwitchListTile(
            secondary: const Icon(Icons.lock_outline),
            title: const Text('App lock (PIN)'),
            subtitle: const Text('Ask for a PIN when opening the app'),
            value: s.lockEnabled,
            onChanged: (v) async {
              if (v) {
                final ok = await Navigator.of(context)
                    .push<bool>(MaterialPageRoute(builder: (_) => const PinSetupScreen()));
                if (ok == true) await _save(ref, ref.read(settingsProvider).copyWith(lockEnabled: true));
              } else {
                await ref.read(authServiceProvider).clearPin();
                await _save(ref, s.copyWith(lockEnabled: false, biometricEnabled: false));
              }
            },
          ),
          if (s.lockEnabled)
            ListTile(
              leading: const SizedBox(width: 24),
              title: const Text('Change PIN'),
              onTap: () => Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => const PinSetupScreen())),
            ),
          if (s.lockEnabled && bio != BiometricKind.none)
            SwitchListTile(
              secondary: Icon(bio == BiometricKind.face ? Icons.face_outlined : Icons.fingerprint),
              title: Text(bioLabel),
              value: s.biometricEnabled,
              onChanged: (v) async {
                if (v && !await ref.read(authServiceProvider).authenticateBiometric()) return;
                await _save(ref, s.copyWith(biometricEnabled: v));
              },
            ),

          const _Header('Data'),
          ListTile(
            leading: const Icon(Icons.backup_outlined),
            title: const Text('Create backup'),
            subtitle: const Text('Saves a file you can keep or share to any location'),
            onTap: () async {
              final file = await guarded(() => ref.read(backupServiceProvider).createBackup());
              if (file == null) return;
              showSnack('Backup saved on this device');
              await SharePlus.instance.share(ShareParams(files: [XFile(file.path)], subject: 'SpendChat backup'));
            },
          ),
          ListTile(
            leading: const Icon(Icons.restore),
            title: const Text('Restore from backup'),
            subtitle: const Text('Replaces all current data'),
            onTap: () => _restore(context, ref),
          ),
          ListTile(
            leading: const Icon(Icons.table_view_outlined),
            title: const Text('Export all transactions'),
            subtitle: const Text('CSV or Excel'),
            onTap: () => _exportAll(context, ref),
          ),

          const _Header('About'),
          const ListTile(
            leading: Icon(Icons.shield_outlined),
            title: Text('Private by design'),
            subtitle: Text('All data stays on this device. No account, no cloud, no tracking.'),
          ),
          const ListTile(
            leading: Icon(Icons.info_outline),
            title: Text('SpendChat'),
            subtitle: Text('Version 1.0.0'),
          ),
        ],
      ),
    );
  }

  static String _time(BuildContext context, int h, int m) =>
      MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay(hour: h, minute: m));

  Future<void> _restore(BuildContext context, WidgetRef ref) async {
    final ok = await confirmDialog(
      context,
      title: 'Restore backup?',
      message: 'All current transactions, cards and settings will be replaced by the backup. '
          'Consider creating a backup first.',
      confirmLabel: 'Choose file',
      destructive: false,
    );
    if (!ok) return;
    final picked = await FilePicker.platform.pickFiles(type: FileType.any, withData: false);
    final path = picked?.files.single.path;
    if (path == null) return;
    try {
      final summary = await ref.read(backupServiceProvider).restoreFromFile(File(path));
      await ref.read(settingsProvider.notifier).reload();
      ref.read(dataVersionProvider.notifier).bump();
      await ref.read(reminderSchedulerProvider)();
      showSnack('Restored ${summary.transactions} transactions');
    } on AppException catch (e) {
      showSnack(e.message);
    } catch (_) {
      showSnack('Restore failed. Your existing data was not changed.');
    }
  }

  Future<void> _exportAll(BuildContext context, WidgetRef ref) async {
    final format = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Export format'),
        children: [
          SimpleDialogOption(onPressed: () => Navigator.pop(ctx, 'csv'), child: const Text('CSV (.csv)')),
          SimpleDialogOption(onPressed: () => Navigator.pop(ctx, 'xls'), child: const Text('Excel (.xls)')),
        ],
      ),
    );
    if (format == null) return;
    final file = await guarded(() async {
      final txns = await ref.read(transactionRepositoryProvider).query(const TransactionFilter(limit: 1000000));
      final cards = {for (final c in await ref.read(cardRepositoryProvider).all(includeArchived: true)) c.id!: c};
      final service = ref.read(exportServiceProvider);
      return format == 'csv' ? service.exportCsv(txns, cards) : service.exportExcel(txns, cards);
    });
    if (file == null) return;
    await SharePlus.instance.share(ShareParams(files: [XFile(file.path)], subject: 'SpendChat export'));
  }
}

class _Header extends StatelessWidget {
  const _Header(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
        header: true,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 24, 16, 4),
          child: Text(text,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: Theme.of(context).colorScheme.primary,
              )),
        ),
      );
}

class _NavTile extends StatelessWidget {
  const _NavTile(this.icon, this.title, this.onTap);
  final IconData icon;
  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) =>
      ListTile(leading: Icon(icon), title: Text(title), trailing: const Icon(Icons.chevron_right), onTap: onTap);
}

class _AccentDot extends StatelessWidget {
  const _AccentDot({required this.accent, required this.selected, required this.onTap});
  final AppAccent accent;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final color = dark ? accent.dark : accent.light;
    return Semantics(
      label: '${accent.label} theme',
      selected: selected,
      button: true,
      child: InkResponse(
        onTap: onTap,
        radius: 28,
        child: SizedBox(
          width: 52,
          height: 52,
          child: Center(
            child: Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
                border: selected
                    ? Border.all(color: Theme.of(context).colorScheme.onSurface, width: 2.5)
                    : null,
              ),
              child: selected
                  ? Icon(Icons.check_rounded, size: 20, color: dark ? const Color(0xFF0B1220) : Colors.white)
                  : null,
            ),
          ),
        ),
      ),
    );
  }
}
