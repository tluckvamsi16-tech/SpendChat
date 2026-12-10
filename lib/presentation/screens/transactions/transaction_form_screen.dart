import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/money.dart';
import '../../../domain/entities/category.dart';
import '../../../domain/entities/payment_method.dart';
import '../../../domain/entities/transaction_entry.dart';
import '../../../domain/entities/txn_type.dart';
import '../../providers/controllers.dart';
import '../../providers/data_providers.dart';
import '../../widgets/common.dart';

/// Traditional form entry. Also used to edit any transaction and to review
/// a detected SMS before saving.
class TransactionFormScreen extends ConsumerStatefulWidget {
  const TransactionFormScreen({super.key, this.initial, this.title, this.onSubmit});

  /// Existing transaction (has id) or prefilled draft (no id).
  final TransactionEntry? initial;
  final String? title;

  /// Custom save handler (e.g. confirm a detected SMS). Defaults to a normal save.
  final Future<SaveResult> Function(TransactionEntry entry)? onSubmit;

  @override
  ConsumerState<TransactionFormScreen> createState() => _TransactionFormScreenState();
}

class _TransactionFormScreenState extends ConsumerState<TransactionFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _amount;
  late final TextEditingController _note;
  late TxnType _type;
  late String _category;
  late DateTime _date;
  late PaymentMethod _method;
  int? _cardId;
  bool _saving = false;

  bool get _isEdit => widget.initial?.id != null;

  @override
  void initState() {
    super.initState();
    final i = widget.initial;
    _amount = TextEditingController(text: i == null ? '' : Money.editable(i.amountMinor));
    _note = TextEditingController(text: i?.note ?? '');
    _type = i?.type ?? TxnType.expense;
    _category = i?.categoryKey ?? Categories.food;
    _date = i?.date ?? DateTime.now();
    _method = i?.paymentMethod ?? PaymentMethod.cash;
    _cardId = i?.cardId;
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  void _setType(TxnType t) {
    setState(() {
      _type = t;
      if (Categories.isIncome(_category) != (t == TxnType.income)) {
        _category = t == TxnType.income ? Categories.salary : Categories.food;
      }
      if (t == TxnType.income && _method == PaymentMethod.creditCard) _method = PaymentMethod.bank;
    });
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final isBillPayment = _category == Categories.creditCardBill;
    if ((_method == PaymentMethod.creditCard || isBillPayment) && _cardId == null) {
      final cards = ref.read(cardsProvider).maybeWhen(data: (c) => c, orElse: () => null) ?? const [];
      if (cards.isNotEmpty) {
        showSnack(isBillPayment ? 'Choose which card this bill payment is for.' : 'Choose the credit card used.');
        return;
      }
    }
    setState(() => _saving = true);
    final base = widget.initial ?? TransactionEntry.draft(type: _type, amountMinor: 1, categoryKey: _category);
    final keepCard = _method == PaymentMethod.creditCard || isBillPayment;
    final entry = base.copyWith(
      type: _type,
      amountMinor: Money.parse(_amount.text),
      categoryKey: _category,
      note: _note.text.trim(),
      date: _date,
      paymentMethod: _method,
      cardId: keepCard ? _cardId : null,
      clearCard: !keepCard || _cardId == null,
    );

    final result = await guarded(() => widget.onSubmit != null
        ? widget.onSubmit!(entry)
        : ref.read(transactionControllerProvider).save(entry));
    if (!mounted) return;
    setState(() => _saving = false);
    if (result != null) {
      if (result.budgetWarning != null) showSnack(result.budgetWarning!);
      Navigator.of(context).pop(result.entry);
    }
  }

  Future<void> _delete() async {
    final id = widget.initial?.id;
    if (id == null) return;
    final ok = await confirmDialog(context, title: 'Delete transaction?', message: 'You can undo right after.');
    if (!ok || !mounted) return;
    final controller = ref.read(transactionControllerProvider);
    await controller.delete(id);
    if (!mounted) return;
    Navigator.of(context).pop();
    showSnack('Transaction deleted',
        action: SnackBarAction(label: 'Undo', onPressed: () => controller.undoDelete(id)));
  }

  @override
  Widget build(BuildContext context) {
    final cards = ref.watch(cardsProvider).maybeWhen(data: (c) => c, orElse: () => null) ?? const [];
    final categories = Categories.forType(_type);
    final needsCard = _method == PaymentMethod.creditCard || _category == Categories.creditCardBill;
    final t = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title ?? (_isEdit ? 'Edit transaction' : 'New transaction')),
        actions: [
          if (_isEdit)
            IconButton(tooltip: 'Delete', icon: const Icon(Icons.delete_outline), onPressed: _delete),
        ],
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            SegmentedButton<TxnType>(
              segments: const [
                ButtonSegment(value: TxnType.expense, label: Text('Expense'), icon: Icon(Icons.north_east)),
                ButtonSegment(value: TxnType.income, label: Text('Income'), icon: Icon(Icons.south_west)),
              ],
              selected: {_type},
              onSelectionChanged: (s) => _setType(s.first),
            ),
            const SizedBox(height: 16),
            MoneyField(controller: _amount, autofocus: widget.initial == null),
            const SizedBox(height: 20),
            Text('Category', style: t.titleSmall),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final c in categories)
                  ChoiceChip(
                    avatar: Icon(categoryIcon(c.key), size: 18),
                    label: Text(c.label),
                    selected: _category == c.key,
                    showCheckmark: false,
                    onSelected: (_) => setState(() => _category = c.key),
                  ),
              ],
            ),
            const SizedBox(height: 20),
            TextFormField(
              controller: _note,
              textCapitalization: TextCapitalization.sentences,
              maxLength: 120,
              decoration: const InputDecoration(labelText: 'Notes (optional)', counterText: ''),
            ),
            const SizedBox(height: 16),
            DateField(
              label: 'Date',
              value: _date,
              lastDate: DateTime.now().add(const Duration(days: 365)),
              onChanged: (d) => setState(() => _date = d),
            ),
            const SizedBox(height: 20),
            Text(_category == Categories.creditCardBill ? 'Paid from' : 'Payment method', style: t.titleSmall),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final m in PaymentMethod.values)
                  if (!(_category == Categories.creditCardBill && m == PaymentMethod.creditCard))
                    ChoiceChip(
                      avatar: Icon(paymentIcon(m), size: 18),
                      label: Text(m.label),
                      selected: _method == m,
                      showCheckmark: false,
                      onSelected: (_) => setState(() => _method = m),
                    ),
              ],
            ),
            if (needsCard) ...[
              const SizedBox(height: 16),
              if (cards.isEmpty)
                Text('Add a credit card in Settings › Credit cards to track card spending.',
                    style: t.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant))
              else
                DropdownButtonFormField<int>(
                  initialValue: cards.any((c) => c.id == _cardId) ? _cardId : null,
                  decoration: InputDecoration(
                    labelText: _category == Categories.creditCardBill ? 'Card being paid' : 'Credit card',
                  ),
                  items: [for (final c in cards) DropdownMenuItem(value: c.id, child: Text(c.displayName))],
                  onChanged: (v) => setState(() => _cardId = v),
                ),
            ],
            const SizedBox(height: 28),
            FilledButton.icon(
              onPressed: _saving ? null : _save,
              icon: _saving
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.check),
              label: Text(_isEdit ? 'Save changes' : 'Save'),
            ),
          ],
        ),
      ),
    );
  }
}
