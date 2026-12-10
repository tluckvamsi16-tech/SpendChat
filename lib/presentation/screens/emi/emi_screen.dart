import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/date_utils.dart';
import '../../../core/utils/money.dart';
import '../../../domain/entities/credit_card.dart';
import '../../../domain/entities/planning.dart';
import '../../providers/controllers.dart';
import '../../providers/data_providers.dart';
import '../../widgets/common.dart';

class EmiScreen extends ConsumerWidget {
  const EmiScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final emis = ref.watch(emisProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('EMIs & loans')),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add),
        label: const Text('Add EMI'),
        onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const EmiFormScreen())),
      ),
      body: AsyncView(
        value: emis,
        builder: (list) {
          if (list.isEmpty) {
            return const EmptyState(
              icon: Icons.event_repeat_outlined,
              title: 'No EMIs',
              message: 'Track credit-card EMIs, personal loans and other fixed monthly payments. '
                  'Remaining months reduce automatically each month.',
            );
          }
          final active = list.where((e) => e.active && e.remainingMonths > 0).toList();
          final monthly = active.fold<int>(0, (s, e) => s + e.monthlyMinor);
          final outstanding = active.fold<int>(0, (s, e) => s + e.outstandingMinor);
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
            children: [
              SectionCard(
                child: Row(children: [
                  Expanded(child: StatTile(label: 'Monthly total', amountMinor: monthly)),
                  Expanded(child: StatTile(label: 'Total outstanding', amountMinor: outstanding)),
                ]),
              ),
              const SizedBox(height: 12),
              for (final e in list) ...[_EmiTile(emi: e), const SizedBox(height: 12)],
            ],
          );
        },
      ),
    );
  }
}

class _EmiTile extends StatelessWidget {
  const _EmiTile({required this.emi});
  final Emi emi;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final done = !emi.active || emi.remainingMonths == 0;
    return SectionCard(
      onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => EmiFormScreen(initial: emi))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            Expanded(child: Text(emi.name, style: t.titleMedium?.copyWith(fontWeight: FontWeight.w600))),
            Text('${Money.format(emi.monthlyMinor)}/mo', style: t.titleSmall),
          ]),
          const SizedBox(height: 4),
          Text(emi.kind.label, style: t.bodySmall),
          const SizedBox(height: 12),
          LinearProgressIndicator(
            value: emi.progress,
            minHeight: 8,
            borderRadius: BorderRadius.circular(8),
            color: context.finance.success,
            semanticsLabel: '${emi.name} repaid',
            semanticsValue: '${emi.paidMonths} of ${emi.totalMonths} months',
          ),
          const SizedBox(height: 8),
          Text(
            done
                ? 'Completed · ${emi.totalMonths} months paid'
                : '${emi.paidMonths}/${emi.totalMonths} paid · ${emi.remainingMonths} left · '
                    'Outstanding ${Money.format(emi.outstandingMinor)} · Next ${Fmt.dateShort(emi.nextDueDate)}',
            style: t.bodySmall,
          ),
        ],
      ),
    );
  }
}

class EmiFormScreen extends ConsumerStatefulWidget {
  const EmiFormScreen({super.key, this.initial});
  final Emi? initial;

  @override
  ConsumerState<EmiFormScreen> createState() => _EmiFormScreenState();
}

class _EmiFormScreenState extends ConsumerState<EmiFormScreen> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.initial?.name ?? '');
  late final _amount =
      TextEditingController(text: widget.initial == null ? '' : Money.editable(widget.initial!.monthlyMinor));
  late final _total = TextEditingController(text: widget.initial?.totalMonths.toString() ?? '');
  late final _remaining = TextEditingController(text: widget.initial?.remainingMonths.toString() ?? '');
  late EmiKind _kind = widget.initial?.kind ?? EmiKind.personalLoan;
  late DateTime _next = widget.initial?.nextDueDate ?? DateMath.addMonths(DateTime.now().startOfDay, 1);
  late int? _cardId = widget.initial?.cardId;
  late bool _autoRecord = widget.initial?.autoRecord ?? true;

  @override
  void dispose() {
    for (final c in [_name, _amount, _total, _remaining]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _months(String? v) {
    final n = int.tryParse(v ?? '');
    if (n == null || n < 0 || n > 600) return 'Enter 0-600';
    return null;
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final remaining = int.parse(_remaining.text);
    final base = widget.initial ??
        Emi(
          name: '',
          kind: _kind,
          monthlyMinor: 1,
          totalMonths: 1,
          remainingMonths: 1,
          nextDueDate: _next,
          anchorDay: _next.day,
          createdAt: DateTime.now(),
        );
    final emi = base.copyWith(
      name: _name.text.trim(),
      kind: _kind,
      monthlyMinor: Money.parse(_amount.text),
      totalMonths: int.parse(_total.text),
      remainingMonths: remaining,
      nextDueDate: DateTime(_next.year, _next.month, _next.day, 9),
      anchorDay: _next.day,
      cardId: _kind == EmiKind.creditCard ? _cardId : null,
      clearCard: _kind != EmiKind.creditCard,
      autoRecord: _autoRecord,
      active: remaining > 0,
    );
    final ok = await guarded(() async {
      await ref.read(planningControllerProvider).saveEmi(emi);
      return true;
    });
    if (ok == true && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final cards = ref.watch(cardsProvider).maybeWhen(data: (c) => c, orElse: () => null) ?? const <CreditCard>[];
    final isEdit = widget.initial != null;
    return Scaffold(
      appBar: AppBar(
        title: Text(isEdit ? 'Edit EMI' : 'Add EMI'),
        actions: [
          if (isEdit)
            IconButton(
              tooltip: 'Delete',
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                if (!await confirmDialog(context, title: 'Delete EMI?', message: 'Recorded payments are kept.')) return;
                await ref.read(planningControllerProvider).deleteEmi(widget.initial!.id!);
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
            TextFormField(
              controller: _name,
              decoration: const InputDecoration(labelText: 'Name', hintText: 'e.g. iPhone EMI, Car loan'),
              textCapitalization: TextCapitalization.words,
              validator: (v) => (v?.trim().isEmpty ?? true) ? 'Enter a name' : null,
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<EmiKind>(
              initialValue: _kind,
              decoration: const InputDecoration(labelText: 'Type'),
              items: [for (final k in EmiKind.values) DropdownMenuItem(value: k, child: Text(k.label))],
              onChanged: (v) => setState(() => _kind = v ?? _kind),
            ),
            if (_kind == EmiKind.creditCard && cards.isNotEmpty) ...[
              const SizedBox(height: 16),
              DropdownButtonFormField<int>(
                initialValue: cards.any((c) => c.id == _cardId) ? _cardId : null,
                decoration: const InputDecoration(labelText: 'Card'),
                items: [for (final c in cards) DropdownMenuItem(value: c.id, child: Text(c.displayName))],
                onChanged: (v) => setState(() => _cardId = v),
              ),
            ],
            const SizedBox(height: 16),
            MoneyField(controller: _amount, label: 'Monthly payment'),
            const SizedBox(height: 16),
            Row(children: [
              Expanded(
                child: TextFormField(
                  controller: _total,
                  decoration: const InputDecoration(labelText: 'Total months'),
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  validator: (v) => (int.tryParse(v ?? '') ?? 0) <= 0 ? 'Required' : _months(v),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextFormField(
                  controller: _remaining,
                  decoration: const InputDecoration(labelText: 'Remaining months'),
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  validator: (v) {
                    final err = _months(v);
                    if (err != null) return err;
                    if (int.parse(v!) > (int.tryParse(_total.text) ?? 0)) return 'More than total';
                    return null;
                  },
                ),
              ),
            ]),
            const SizedBox(height: 16),
            DateField(label: 'Next due date', value: _next, onChanged: (d) => setState(() => _next = d)),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Record payment automatically'),
              subtitle: const Text('Adds an EMI expense on each due date and reduces remaining months'),
              value: _autoRecord,
              onChanged: (v) => setState(() => _autoRecord = v),
            ),
            const SizedBox(height: 16),
            FilledButton(onPressed: _save, child: Text(isEdit ? 'Save changes' : 'Add EMI')),
          ],
        ),
      ),
    );
  }
}
