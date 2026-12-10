import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/date_utils.dart';
import '../../../core/utils/money.dart';
import '../../../domain/entities/category.dart';
import '../../../domain/entities/credit_card.dart';
import '../../../domain/entities/payment_method.dart';
import '../../../domain/entities/transaction_entry.dart';
import '../../../domain/entities/txn_type.dart';
import '../../providers/controllers.dart';
import '../../providers/core_providers.dart';
import '../../providers/data_providers.dart';
import '../../widgets/common.dart';
import '../transactions/transaction_form_screen.dart';

class CardsScreen extends ConsumerWidget {
  const CardsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final statuses = ref.watch(cardStatusesProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Credit cards')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const CardFormScreen())),
        icon: const Icon(Icons.add),
        label: const Text('Add card'),
      ),
      body: AsyncView(
        value: statuses,
        builder: (list) {
          if (list.isEmpty) {
            return const EmptyState(
              icon: Icons.credit_card,
              title: 'No cards yet',
              message: 'Add your credit cards to track limits, utilization, due dates and card SMS.',
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
            itemCount: list.length,
            separatorBuilder: (_, _) => const SizedBox(height: 12),
            itemBuilder: (_, i) => CardStatusCard(
              status: list[i],
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => CardDetailScreen(cardId: list[i].card.id!)),
              ),
            ),
          );
        },
      ),
    );
  }
}

class CardStatusCard extends StatelessWidget {
  const CardStatusCard({super.key, required this.status, this.onTap});
  final CardStatus status;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final s = status;
    final t = Theme.of(context).textTheme;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return SectionCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.credit_card, color: Theme.of(context).colorScheme.primary),
              const SizedBox(width: 10),
              Expanded(child: Text(s.card.nickname, style: t.titleMedium?.copyWith(fontWeight: FontWeight.w600))),
              if (s.card.last4 != null && s.card.last4!.isNotEmpty)
                Text('•••• ${s.card.last4}', style: t.bodyMedium?.copyWith(color: muted)),
            ],
          ),
          const SizedBox(height: 16),
          Row(children: [
            Expanded(child: StatTile(label: 'Limit', amountMinor: s.card.creditLimitMinor)),
            Expanded(child: StatTile(label: 'Used', amountMinor: s.outstandingMinor)),
            Expanded(child: StatTile(label: 'Available', amountMinor: s.availableMinor)),
          ]),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: UsageBar(ratio: s.utilization, semanticLabel: '${s.card.nickname} utilization')),
              const SizedBox(width: 12),
              Text('${s.utilizationPercent}%',
                  style: t.titleSmall?.copyWith(color: usageColor(context, s.utilization), fontWeight: FontWeight.w600)),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            s.outstandingMinor > 0
                ? '${Fmt.dueIn(s.nextDueDate)} (${Fmt.dateShort(s.nextDueDate)}) · Min due ${Money.format(s.minimumDueMinor)}'
                : 'No outstanding balance · Next statement ${Fmt.dateShort(s.nextStatementDate)}',
            style: t.bodySmall?.copyWith(color: muted),
          ),
        ],
      ),
    );
  }
}

class CardDetailScreen extends ConsumerWidget {
  const CardDetailScreen({super.key, required this.cardId});
  final int cardId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final statuses = ref.watch(cardStatusesProvider);
    return Material(
      child: AsyncView(
      value: statuses,
      builder: (list) {
        final s = list.where((x) => x.card.id == cardId).firstOrNull;
        if (s == null) {
          return Scaffold(appBar: AppBar(), body: const EmptyState(icon: Icons.credit_card_off, title: 'Card not found'));
        }
        return Scaffold(
          appBar: AppBar(
            title: Text(s.card.nickname),
            actions: [
              IconButton(
                tooltip: 'Edit card',
                icon: const Icon(Icons.edit_outlined),
                onPressed: () => Navigator.of(context)
                    .push(MaterialPageRoute<void>(builder: (_) => CardFormScreen(initial: s.card))),
              ),
              IconButton(
                tooltip: 'Remove card',
                icon: const Icon(Icons.delete_outline),
                onPressed: () async {
                  final ok = await confirmDialog(context,
                      title: 'Remove ${s.card.nickname}?',
                      message: 'Past transactions are kept. The card will no longer appear in lists.',
                      confirmLabel: 'Remove');
                  if (!ok || !context.mounted) return;
                  await ref.read(planningControllerProvider).archiveCard(cardId);
                  if (context.mounted) Navigator.of(context).pop();
                },
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              CardStatusCard(status: s),
              const SizedBox(height: 12),
              SectionCard(
                title: 'Billing',
                child: Column(
                  children: [
                    _kv(context, 'Last statement', Fmt.date(s.lastStatementDate)),
                    _kv(context, 'Next statement', Fmt.date(s.nextStatementDate)),
                    _kv(context, 'Payment due', Fmt.date(s.nextDueDate)),
                    _kv(context, 'Outstanding balance', Money.format(s.outstandingMinor)),
                    _kv(context, 'Minimum due', Money.format(s.minimumDueMinor)),
                    _kv(context, 'Spent this cycle', Money.format(s.cycleSpendMinor)),
                    _kv(context, 'Total tracked spending', Money.format(s.totalSpendMinor)),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                icon: const Icon(Icons.credit_score_outlined),
                label: const Text('Record bill payment'),
                onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => TransactionFormScreen(
                    title: 'Card bill payment',
                    initial: TransactionEntry.draft(
                      type: TxnType.expense,
                      amountMinor: s.outstandingMinor > 0 ? s.outstandingMinor : 100,
                      categoryKey: Categories.creditCardBill,
                      paymentMethod: PaymentMethod.bank,
                      cardId: s.card.id,
                      note: '${s.card.nickname} bill',
                    ),
                  ),
                )),
              ),
              const SizedBox(height: 12),
              _CardTransactions(cardId: cardId),
            ],
          ),
        );
      },
      ),
    );
  }

  Widget _kv(BuildContext context, String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: MergeSemantics(
          child: Row(children: [
            Expanded(child: Text(k, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant))),
            Text(v, style: const TextStyle(fontWeight: FontWeight.w600)),
          ]),
        ),
      );
}

final _cardTxnsProvider = FutureProvider.family<List<TransactionEntry>, int>((ref, cardId) async {
  ref.watch(dataVersionProvider);
  return ref.watch(transactionRepositoryProvider).forCard(cardId);
});

class _CardTransactions extends ConsumerWidget {
  const _CardTransactions({required this.cardId});
  final int cardId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final txns = ref.watch(_cardTxnsProvider(cardId));
    return SectionCard(
      title: 'Recent card activity',
      padding: const EdgeInsets.fromLTRB(0, 16, 0, 8),
      child: AsyncView(
        value: txns,
        builder: (list) {
          if (list.isEmpty) {
            return const Padding(padding: EdgeInsets.all(16), child: Text('No transactions on this card yet.'));
          }
          return Column(
            children: [
              for (final t in list.take(20))
                ListTile(
                  leading: CategoryAvatar(categoryKey: t.categoryKey, type: t.type, size: 36),
                  title: Text(t.displayTitle),
                  subtitle: Text(t.isCardBillPayment ? 'Payment · ${Fmt.dateShort(t.date)}' : Fmt.dateShort(t.date)),
                  trailing: AmountText(t.amountMinor, type: t.isCardBillPayment ? TxnType.income : t.type),
                  onTap: () => Navigator.of(context)
                      .push(MaterialPageRoute<void>(builder: (_) => TransactionFormScreen(initial: t))),
                ),
            ],
          );
        },
      ),
    );
  }
}

class CardFormScreen extends ConsumerStatefulWidget {
  const CardFormScreen({super.key, this.initial});
  final CreditCard? initial;

  @override
  ConsumerState<CardFormScreen> createState() => _CardFormScreenState();
}

class _CardFormScreenState extends ConsumerState<CardFormScreen> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.initial?.nickname ?? '');
  late final _bank = TextEditingController(text: widget.initial?.bank ?? '');
  late final _last4 = TextEditingController(text: widget.initial?.last4 ?? '');
  late final _limit = TextEditingController(
      text: widget.initial == null ? '' : Money.editable(widget.initial!.creditLimitMinor));
  late final _outstanding = TextEditingController(
      text: widget.initial == null ? '' : Money.editable(widget.initial!.openingOutstandingMinor));
  late final _minDue = TextEditingController(
      text: widget.initial?.minimumDueMinor == null ? '' : Money.editable(widget.initial!.minimumDueMinor!));
  late int _statementDay = widget.initial?.statementDay ?? 15;
  late int _dueDay = widget.initial?.dueDay ?? 5;

  static const _banks = ['HDFC', 'SBI', 'ICICI', 'Axis', 'Kotak', 'American Express', 'IDFC First', 'AU', 'RBL', 'Yes'];

  @override
  void dispose() {
    for (final c in [_name, _bank, _last4, _limit, _outstanding, _minDue]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final base = widget.initial ??
        CreditCard(nickname: '', creditLimitMinor: 0, statementDay: 1, dueDay: 1, createdAt: DateTime.now());
    final minDue = Money.parse(_minDue.text);
    final card = base.copyWith(
      nickname: _name.text.trim(),
      bank: _bank.text.trim(),
      last4: _last4.text.trim(),
      creditLimitMinor: Money.parse(_limit.text) ?? 0,
      statementDay: _statementDay,
      dueDay: _dueDay,
      openingOutstandingMinor: Money.parse(_outstanding.text) ?? 0,
      minimumDueMinor: minDue,
      clearMinimumDue: minDue == null,
    );
    final ok = await guarded(() async {
      await ref.read(planningControllerProvider).saveCard(card);
      return true;
    });
    if (ok == true && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.initial != null;
    return Scaffold(
      appBar: AppBar(title: Text(isEdit ? 'Edit card' : 'Add credit card')),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextFormField(
              controller: _name,
              decoration: const InputDecoration(labelText: 'Card nickname', hintText: 'e.g. HDFC Credit Card'),
              textCapitalization: TextCapitalization.words,
              validator: (v) => (v?.trim().isEmpty ?? true) ? 'Enter a name' : null,
            ),
            const SizedBox(height: 8),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final b in _banks)
                ActionChip(
                  label: Text(b),
                  onPressed: () => setState(() {
                    _bank.text = b;
                    if (_name.text.trim().isEmpty) _name.text = '$b Credit Card';
                  }),
                ),
            ]),
            const SizedBox(height: 16),
            Row(children: [
              Expanded(
                child: TextFormField(
                  controller: _bank,
                  decoration: const InputDecoration(labelText: 'Bank (for SMS matching)'),
                  textCapitalization: TextCapitalization.characters,
                ),
              ),
              const SizedBox(width: 12),
              SizedBox(
                width: 120,
                child: TextFormField(
                  controller: _last4,
                  decoration: const InputDecoration(labelText: 'Last 4 digits'),
                  keyboardType: TextInputType.number,
                  maxLength: 4,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  validator: (v) => (v == null || v.isEmpty || v.length == 4) ? null : '4 digits',
                ),
              ),
            ]),
            const SizedBox(height: 8),
            MoneyField(controller: _limit, label: 'Credit limit'),
            const SizedBox(height: 16),
            Row(children: [
              Expanded(
                child: DayOfMonthField(
                    label: 'Statement day', value: _statementDay, onChanged: (v) => setState(() => _statementDay = v)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: DayOfMonthField(label: 'Due day', value: _dueDay, onChanged: (v) => setState(() => _dueDay = v)),
              ),
            ]),
            const SizedBox(height: 16),
            MoneyField(
              controller: _outstanding,
              label: isEdit ? 'Opening outstanding' : 'Current outstanding (optional)',
              required: false,
              allowZero: true,
            ),
            const SizedBox(height: 4),
            Text(
              'Amount already owed on this card before you started tracking it here.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 16),
            MoneyField(controller: _minDue, label: 'Minimum due from statement (optional)', required: false),
            const SizedBox(height: 4),
            Text('Leave empty to estimate 5% of the outstanding balance.', style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 24),
            FilledButton(onPressed: _save, child: Text(isEdit ? 'Save changes' : 'Add card')),
          ],
        ),
      ),
    );
  }
}
