import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/date_utils.dart';
import '../../../core/utils/money.dart';
import '../../../domain/entities/payment_method.dart';
import '../../../domain/entities/planning.dart';
import '../../providers/controllers.dart';
import '../../providers/data_providers.dart';
import '../../widgets/common.dart';
import '../cards/cards_screen.dart';
import '../emi/emi_screen.dart';
import '../recurring/recurring_screen.dart';

class BillsScreen extends ConsumerWidget {
  const BillsScreen({super.key});

  IconData _icon(UpcomingKind k) => switch (k) {
        UpcomingKind.bill => Icons.receipt_outlined,
        UpcomingKind.creditCard => Icons.credit_card,
        UpcomingKind.emi => Icons.event_repeat_outlined,
        UpcomingKind.recurring => Icons.autorenew,
      };

  Future<void> _onTapItem(BuildContext context, WidgetRef ref, UpcomingItem item) async {
    final nav = Navigator.of(context);
    switch (item.kind) {
      case UpcomingKind.creditCard:
        await nav.push(MaterialPageRoute<void>(builder: (_) => CardDetailScreen(cardId: item.refId)));
      case UpcomingKind.emi:
        final emi = (await ref.read(emisProvider.future)).where((e) => e.id == item.refId).firstOrNull;
        if (emi != null) await nav.push(MaterialPageRoute<void>(builder: (_) => EmiFormScreen(initial: emi)));
      case UpcomingKind.recurring:
        final r = (await ref.read(recurringProvider.future)).where((e) => e.id == item.refId).firstOrNull;
        if (r != null) await nav.push(MaterialPageRoute<void>(builder: (_) => RecurringFormScreen(initial: r)));
      case UpcomingKind.bill:
        final bill = (await ref.read(billsProvider.future)).where((b) => b.id == item.refId).firstOrNull;
        if (bill != null && context.mounted) await _markPaid(context, ref, bill);
    }
  }

  Future<void> _markPaid(BuildContext context, WidgetRef ref, Bill bill) async {
    final result = await showModalBottomSheet<(int, PaymentMethod)>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _PayBillSheet(bill: bill),
    );
    if (result == null) return;
    final saved = await guarded(() => ref.read(planningControllerProvider).markBillPaid(
          bill,
          amountMinor: result.$1,
          method: result.$2,
        ));
    showSnack(saved == null && result.$1 > 0 ? 'Could not record payment' : '${bill.name} marked as paid');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final upcoming = ref.watch(upcomingProvider);
    final bills = ref.watch(billsProvider);
    final now = DateTime.now();
    final t = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Upcoming bills')),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add),
        label: const Text('Add bill'),
        onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const BillFormScreen())),
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 96),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Semantics(header: true, child: Text('Next 30 days', style: t.titleSmall)),
          ),
          AsyncView(
            value: upcoming,
            builder: (items) => items.isEmpty
                ? const Padding(padding: EdgeInsets.all(16), child: Text('Nothing due. Enjoy the calm.'))
                : Column(
                    children: [
                      for (final i in items)
                        ListTile(
                          leading: Icon(_icon(i.kind)),
                          title: Text(i.title),
                          subtitle: Text(
                            '${Fmt.dueIn(i.dueDate, now: now)} · ${Fmt.dateShort(i.dueDate)}'
                            '${i.subtitle == null ? '' : ' · ${i.subtitle}'}',
                            style: TextStyle(
                              color: i.daysUntil(now) < 0
                                  ? context.finance.expense
                                  : (i.daysUntil(now) <= 3 ? context.finance.warning : null),
                            ),
                          ),
                          trailing: i.amountMinor == null ? null : Text(Money.format(i.amountMinor!)),
                          onTap: () => _onTapItem(context, ref, i),
                        ),
                    ],
                  ),
          ),
          const Divider(height: 32),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Semantics(header: true, child: Text('Your bills', style: t.titleSmall)),
          ),
          AsyncView(
            value: bills,
            builder: (list) => list.isEmpty
                ? const Padding(
                    padding: EdgeInsets.all(16),
                    child: Text('Add rent, electricity, water, internet or mobile recharge to get reminders.'),
                  )
                : Column(
                    children: [
                      for (final b in list)
                        ListTile(
                          leading: const Icon(Icons.receipt_outlined),
                          title: Text(b.name),
                          subtitle: Text(
                            b.active
                                ? '${b.kind.label} · ${b.frequency.label} · next ${Fmt.dateShort(b.nextDueDate)}'
                                : '${b.kind.label} · completed',
                          ),
                          trailing: b.active
                              ? TextButton(onPressed: () => _markPaid(context, ref, b), child: const Text('Paid'))
                              : null,
                          onTap: () => Navigator.of(context)
                              .push(MaterialPageRoute<void>(builder: (_) => BillFormScreen(initial: b))),
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _PayBillSheet extends StatefulWidget {
  const _PayBillSheet({required this.bill});
  final Bill bill;

  @override
  State<_PayBillSheet> createState() => _PayBillSheetState();
}

class _PayBillSheetState extends State<_PayBillSheet> {
  final _form = GlobalKey<FormState>();
  late final _amount =
      TextEditingController(text: widget.bill.amountMinor == null ? '' : Money.editable(widget.bill.amountMinor!));
  PaymentMethod _method = PaymentMethod.upi;
  bool _record = true;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Mark ${widget.bill.name} as paid', style: Theme.of(context).textTheme.titleLarge),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Record as expense'),
              value: _record,
              onChanged: (v) => setState(() => _record = v),
            ),
            if (_record) ...[
              MoneyField(controller: _amount, autofocus: widget.bill.amountMinor == null),
              const SizedBox(height: 12),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final m in PaymentMethod.values)
                  ChoiceChip(
                    label: Text(m.label),
                    selected: _method == m,
                    onSelected: (_) => setState(() => _method = m),
                  ),
              ]),
            ],
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () {
                if (_record && !_form.currentState!.validate()) return;
                Navigator.pop(context, (_record ? Money.parse(_amount.text)! : 0, _method));
              },
              child: const Text('Mark paid'),
            ),
          ],
        ),
      ),
    );
  }
}

class BillFormScreen extends ConsumerStatefulWidget {
  const BillFormScreen({super.key, this.initial});
  final Bill? initial;

  @override
  ConsumerState<BillFormScreen> createState() => _BillFormScreenState();
}

class _BillFormScreenState extends ConsumerState<BillFormScreen> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.initial?.name ?? '');
  late final _amount = TextEditingController(
      text: widget.initial?.amountMinor == null ? '' : Money.editable(widget.initial!.amountMinor!));
  late BillKind _kind = widget.initial?.kind ?? BillKind.electricity;
  late RepeatFrequency _frequency = widget.initial?.frequency ?? RepeatFrequency.monthly;
  late DateTime _due = widget.initial?.nextDueDate ?? DateTime.now().add(const Duration(days: 7)).startOfDay;
  late bool _remind = widget.initial?.remind ?? true;

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final due = DateTime(_due.year, _due.month, _due.day, 9);
    final amount = Money.parse(_amount.text);
    final base = widget.initial ??
        Bill(
          name: '',
          kind: _kind,
          nextDueDate: due,
          frequency: _frequency,
          anchorDay: due.day,
          createdAt: DateTime.now(),
        );
    final bill = base.copyWith(
      name: _name.text.trim().isEmpty ? _kind.label : _name.text.trim(),
      kind: _kind,
      amountMinor: amount,
      clearAmount: amount == null,
      nextDueDate: due,
      frequency: _frequency,
      anchorDay: due.day,
      remind: _remind,
      active: true,
    );
    final ok = await guarded(() async {
      await ref.read(planningControllerProvider).saveBill(bill);
      return true;
    });
    if (ok == true && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.initial != null;
    return Scaffold(
      appBar: AppBar(
        title: Text(isEdit ? 'Edit bill' : 'Add bill'),
        actions: [
          if (isEdit)
            IconButton(
              tooltip: 'Delete',
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                if (!await confirmDialog(context, title: 'Delete bill?', message: widget.initial!.name)) return;
                await ref.read(planningControllerProvider).deleteBill(widget.initial!.id!);
                if (context.mounted) Navigator.of(context).pop();
              },
            ),
        ],
      ),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final k in BillKind.values)
                ChoiceChip(label: Text(k.label), selected: _kind == k, onSelected: (_) => setState(() => _kind = k)),
            ]),
            const SizedBox(height: 16),
            TextFormField(
              controller: _name,
              decoration: InputDecoration(labelText: 'Name', hintText: _kind.label),
              textCapitalization: TextCapitalization.words,
            ),
            const SizedBox(height: 16),
            MoneyField(controller: _amount, label: 'Usual amount (optional)', required: false),
            const SizedBox(height: 16),
            DateField(label: 'Next due date', value: _due, onChanged: (d) => setState(() => _due = d)),
            const SizedBox(height: 16),
            Wrap(spacing: 8, children: [
              for (final f in RepeatFrequency.billOptions)
                ChoiceChip(
                  label: Text(f.label),
                  selected: _frequency == f,
                  onSelected: (_) => setState(() => _frequency = f),
                ),
            ]),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Remind me'),
              subtitle: const Text('7, 3 and 1 day before the due date'),
              value: _remind,
              onChanged: (v) => setState(() => _remind = v),
            ),
            const SizedBox(height: 16),
            FilledButton(onPressed: _save, child: Text(isEdit ? 'Save changes' : 'Add bill')),
          ],
        ),
      ),
    );
  }
}
