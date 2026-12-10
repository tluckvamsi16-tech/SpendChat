import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/date_utils.dart';
import '../../../core/utils/money.dart';
import '../../../domain/entities/credit_card.dart';
import '../../../domain/entities/misc_entities.dart';
import '../../../domain/entities/txn_type.dart';
import '../../providers/controllers.dart';
import '../../providers/data_providers.dart';
import '../../widgets/common.dart';
import '../transactions/transaction_form_screen.dart';

/// Inbox of transactions detected from bank / card SMS.
/// Every item needs an explicit Save, Edit or Ignore.
class SmsReviewScreen extends ConsumerWidget {
  const SmsReviewScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pending = ref.watch(pendingSmsProvider);
    final controller = ref.read(smsControllerProvider);
    final cards = ref.watch(cardsProvider).maybeWhen(data: (c) => c, orElse: () => null) ?? const <CreditCard>[];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Detected transactions'),
        actions: [
          if (controller.isSupported)
            IconButton(
              tooltip: 'Scan inbox',
              icon: const Icon(Icons.manage_search),
              onPressed: () async {
                final n = await controller.scanInbox();
                showSnack(n < 0
                    ? 'SMS permission denied'
                    : (n == 0 ? 'No new transactions found' : 'Found $n new transaction${n == 1 ? '' : 's'}'));
              },
            ),
        ],
      ),
      body: AsyncView(
        value: pending,
        builder: (list) {
          if (!controller.isSupported) {
            return const EmptyState(
              icon: Icons.sms_failed_outlined,
              title: 'Not available on this device',
              message: 'iPhone does not allow apps to read SMS. Use Quick Entry or voice instead.',
            );
          }
          if (list.isEmpty) {
            return const EmptyState(
              icon: Icons.inbox_outlined,
              title: 'All caught up',
              message: 'New bank and card SMS will appear here for you to confirm.',
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: list.length,
            separatorBuilder: (_, _) => const SizedBox(height: 12),
            itemBuilder: (_, i) => _DetectedCard(sms: list[i], cards: cards),
          );
        },
      ),
    );
  }
}

class _DetectedCard extends ConsumerStatefulWidget {
  const _DetectedCard({required this.sms, required this.cards});
  final DetectedSms sms;
  final List<CreditCard> cards;

  @override
  ConsumerState<_DetectedCard> createState() => _DetectedCardState();
}

class _DetectedCardState extends ConsumerState<_DetectedCard> {
  bool _expanded = false;
  bool _busy = false;

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    await guarded(action);
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.sms;
    final t = Theme.of(context).textTheme;
    final controller = ref.read(smsControllerProvider);
    final card = s.cardLast4 == null ? null : widget.cards.where((c) => c.last4 == s.cardLast4).firstOrNull;
    final isIncome = s.type == TxnType.income;
    final details = [
      if (card != null) card.displayName else if (s.cardLast4 != null) 'Card •• ${s.cardLast4}',
      if (s.accountLast4 != null && s.cardLast4 == null) 'A/c •• ${s.accountLast4}',
      Fmt.relativeDay(s.transactionDate),
    ].join(' · ');

    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MergeSemantics(
            child: Row(
              children: [
                Icon(isIncome ? Icons.south_west : Icons.north_east,
                    color: isIncome ? context.finance.income : context.finance.expense),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(s.merchant ?? (isIncome ? 'Money received' : 'Payment'),
                          style: t.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
                      Text(details, style: t.bodySmall),
                    ],
                  ),
                ),
                AmountText(s.amountMinor, type: s.type),
              ],
            ),
          ),
          const SizedBox(height: 8),
          InkWell(
            onTap: () => setState(() => _expanded = !_expanded),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Text(
                s.body,
                maxLines: _expanded ? null : 2,
                overflow: _expanded ? TextOverflow.visible : TextOverflow.ellipsis,
                style: t.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
              ),
            ),
          ),
          Text('From ${s.sender} · ${Fmt.time(s.receivedAt)}', style: t.labelSmall),
          const SizedBox(height: 8),
          Row(
            children: [
              TextButton(
                onPressed: _busy ? null : () => _run(() => controller.ignore(s)),
                child: const Text('Ignore'),
              ),
              const Spacer(),
              OutlinedButton(
                onPressed: _busy
                    ? null
                    : () async {
                        final draft = await controller.draftFor(s);
                        if (!context.mounted) return;
                        await Navigator.of(context).push(MaterialPageRoute<void>(
                          builder: (_) => TransactionFormScreen(
                            initial: draft,
                            title: 'Review transaction',
                            onSubmit: (edited) => controller.confirm(s, edited: edited),
                          ),
                        ));
                      },
                child: const Text('Edit'),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: _busy
                    ? null
                    : () => _run(() async {
                          final r = await controller.confirm(s);
                          showSnack('Saved ${Money.format(r.entry.amountMinor)} · ${r.entry.displayTitle}');
                          if (r.budgetWarning != null) showSnack(r.budgetWarning!);
                        }),
                child: const Text('Save'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
