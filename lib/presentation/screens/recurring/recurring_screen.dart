import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/date_utils.dart';
import '../../../core/utils/money.dart';
import '../../../domain/entities/category.dart';
import '../../../domain/entities/credit_card.dart';
import '../../../domain/entities/payment_method.dart';
import '../../../domain/entities/planning.dart';
import '../../../domain/entities/txn_type.dart';
import '../../providers/controllers.dart';
import '../../providers/data_providers.dart';
import '../../widgets/common.dart';

class RecurringScreen extends ConsumerWidget {
  const RecurringScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rules = ref.watch(recurringProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Recurring transactions')),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add),
        label: const Text('Add'),
        onPressed: () =>
            Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const RecurringFormScreen())),
      ),
      body: AsyncView(
        value: rules,
        builder: (list) {
          if (list.isEmpty) {
            return const EmptyState(
              icon: Icons.autorenew,
              title: 'No recurring transactions',
              message: 'Salary, rent, internet, SIPs… add them once and they are recorded on schedule.',
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.only(bottom: 96),
            itemCount: list.length,
            separatorBuilder: (_, _) => const Divider(indent: 72),
            itemBuilder: (_, i) {
              final r = list[i];
              return ListTile(
                leading: CategoryAvatar(categoryKey: r.categoryKey, type: r.type),
                title: Text(r.title),
                subtitle: Text(
                  '${r.frequency.label} · next ${Fmt.dateShort(r.nextRun)}'
                  '${r.autoAdd ? '' : ' · manual'}${r.active ? '' : ' · paused'}',
                ),
                trailing: AmountText(r.amountMinor, type: r.type),
                onTap: () => Navigator.of(context)
                    .push(MaterialPageRoute<void>(builder: (_) => RecurringFormScreen(initial: r))),
              );
            },
          );
        },
      ),
    );
  }
}

class RecurringFormScreen extends ConsumerStatefulWidget {
  const RecurringFormScreen({super.key, this.initial});
  final RecurringRule? initial;

  @override
  ConsumerState<RecurringFormScreen> createState() => _RecurringFormScreenState();
}

class _RecurringFormScreenState extends ConsumerState<RecurringFormScreen> {
  final _form = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.initial?.title ?? '');
  late final _amount =
      TextEditingController(text: widget.initial == null ? '' : Money.editable(widget.initial!.amountMinor));
  late TxnType _type = widget.initial?.type ?? TxnType.expense;
  late String _category = widget.initial?.categoryKey ?? Categories.rent;
  late PaymentMethod _method = widget.initial?.paymentMethod ?? PaymentMethod.bank;
  late int? _cardId = widget.initial?.cardId;
  late RepeatFrequency _frequency = widget.initial?.frequency ?? RepeatFrequency.monthly;
  late DateTime _next = widget.initial?.nextRun ?? DateTime.now().add(const Duration(days: 1)).startOfDay;
  late bool _autoAdd = widget.initial?.autoAdd ?? true;
  late bool _active = widget.initial?.active ?? true;

  @override
  void dispose() {
    _title.dispose();
    _amount.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final nextRun = DateTime(_next.year, _next.month, _next.day, 9);
    final base = widget.initial ??
        RecurringRule(
          title: '',
          type: _type,
          amountMinor: 1,
          categoryKey: _category,
          paymentMethod: _method,
          frequency: _frequency,
          nextRun: nextRun,
          anchorDay: nextRun.day,
          createdAt: DateTime.now(),
        );
    final rule = base.copyWith(
      title: _title.text.trim(),
      type: _type,
      amountMinor: Money.parse(_amount.text),
      categoryKey: _category,
      paymentMethod: _method,
      cardId: _method == PaymentMethod.creditCard ? _cardId : null,
      clearCard: _method != PaymentMethod.creditCard,
      frequency: _frequency,
      nextRun: nextRun,
      anchorDay: nextRun.day,
      autoAdd: _autoAdd,
      active: _active,
    );
    final ok = await guarded(() async {
      await ref.read(planningControllerProvider).saveRecurring(rule);
      return true;
    });
    if (ok == true && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.initial != null;
    final cards = ref.watch(cardsProvider).maybeWhen(data: (c) => c, orElse: () => null) ?? const <CreditCard>[];
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(isEdit ? 'Edit recurring' : 'New recurring'),
        actions: [
          if (isEdit && !widget.initial!.autoAdd)
            IconButton(
              tooltip: 'Record now',
              icon: const Icon(Icons.playlist_add_check),
              onPressed: () async {
                final r = await guarded(() => ref.read(planningControllerProvider).recordRecurring(widget.initial!));
                if (r != null) showSnack('Recorded ${widget.initial!.title}');
                if (r != null && context.mounted) Navigator.of(context).pop();
              },
            ),
          if (isEdit)
            IconButton(
              tooltip: 'Delete',
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                if (!await confirmDialog(context,
                    title: 'Delete recurring item?', message: 'Already recorded transactions are kept.')) {
                  return;
                }
                await ref.read(planningControllerProvider).deleteRecurring(widget.initial!.id!);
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
            SegmentedButton<TxnType>(
              segments: const [
                ButtonSegment(value: TxnType.expense, label: Text('Expense')),
                ButtonSegment(value: TxnType.income, label: Text('Income')),
              ],
              selected: {_type},
              onSelectionChanged: (s) => setState(() {
                _type = s.first;
                if (Categories.isIncome(_category) != (_type == TxnType.income)) {
                  _category = _type == TxnType.income ? Categories.salary : Categories.rent;
                }
              }),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _title,
              decoration: const InputDecoration(labelText: 'Title', hintText: 'e.g. Rent, Salary, Internet'),
              textCapitalization: TextCapitalization.words,
              validator: (v) => (v?.trim().isEmpty ?? true) ? 'Enter a title' : null,
            ),
            const SizedBox(height: 16),
            MoneyField(controller: _amount),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              initialValue: _category,
              decoration: const InputDecoration(labelText: 'Category'),
              items: [
                for (final c in Categories.forType(_type)) DropdownMenuItem(value: c.key, child: Text(c.label)),
              ],
              onChanged: (v) => setState(() => _category = v ?? _category),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<PaymentMethod>(
              initialValue: _method,
              decoration: const InputDecoration(labelText: 'Payment method'),
              items: [for (final m in PaymentMethod.values) DropdownMenuItem(value: m, child: Text(m.label))],
              onChanged: (v) => setState(() => _method = v ?? _method),
            ),
            if (_method == PaymentMethod.creditCard && cards.isNotEmpty) ...[
              const SizedBox(height: 16),
              DropdownButtonFormField<int>(
                initialValue: cards.any((c) => c.id == _cardId) ? _cardId : null,
                decoration: const InputDecoration(labelText: 'Card'),
                items: [for (final c in cards) DropdownMenuItem(value: c.id, child: Text(c.displayName))],
                onChanged: (v) => setState(() => _cardId = v),
              ),
            ],
            const SizedBox(height: 16),
            Text('Repeats', style: t.titleSmall),
            const SizedBox(height: 8),
            Wrap(spacing: 8, children: [
              for (final f in RepeatFrequency.recurringOptions)
                ChoiceChip(
                  label: Text(f.label),
                  selected: _frequency == f,
                  onSelected: (_) => setState(() => _frequency = f),
                ),
            ]),
            const SizedBox(height: 16),
            DateField(label: 'Next date', value: _next, onChanged: (d) => setState(() => _next = d)),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Add automatically'),
              subtitle: const Text('Off: shows in Upcoming bills so you can record it yourself'),
              value: _autoAdd,
              onChanged: (v) => setState(() => _autoAdd = v),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Active'),
              value: _active,
              onChanged: (v) => setState(() => _active = v),
            ),
            const SizedBox(height: 16),
            FilledButton(onPressed: _save, child: Text(isEdit ? 'Save changes' : 'Save')),
          ],
        ),
      ),
    );
  }
}
