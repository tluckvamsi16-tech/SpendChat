import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/date_utils.dart';
import '../../../core/utils/money.dart';
import '../../../domain/entities/category.dart';
import '../../../domain/entities/credit_card.dart';
import '../../../domain/entities/payment_method.dart';
import '../../../domain/entities/transaction_entry.dart';
import '../../../domain/entities/transaction_filter.dart';
import '../../../domain/entities/txn_type.dart';
import '../../providers/controllers.dart';
import '../../providers/data_providers.dart';
import '../../widgets/common.dart';
import 'transaction_form_screen.dart';

class TransactionsScreen extends ConsumerStatefulWidget {
  const TransactionsScreen({super.key});

  @override
  ConsumerState<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends ConsumerState<TransactionsScreen> {
  final _search = TextEditingController();
  Timer? _debounce;

  /// Rows swiped away but not yet removed by the provider refresh.
  /// Dismissible requires the row to leave the tree synchronously.
  final _hidden = <int>{};

  Future<void> _deleteWithUndo(TransactionEntry txn) async {
    final id = txn.id!;
    setState(() => _hidden.add(id));
    final controller = ref.read(transactionControllerProvider);
    await controller.delete(id);
    showSnack('Deleted ${txn.displayTitle}',
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () async {
            await controller.undoDelete(id);
            if (mounted) setState(() => _hidden.remove(id));
          },
        ));
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _onSearch(String text) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () {
      ref.read(transactionFilterProvider.notifier).search(text);
    });
  }

  Future<void> _openFilters() async {
    final current = ref.read(transactionFilterProvider);
    final result = await showModalBottomSheet<TransactionFilter>(
      context: context,
      isScrollControlled: true,
      builder: (_) => TransactionFilterSheet(initial: current),
    );
    if (result != null) ref.read(transactionFilterProvider.notifier).set(result);
  }

  bool _searching = false;

  void _closeSearch() {
    _search.clear();
    _onSearch('');
    setState(() => _searching = false);
  }

  @override
  Widget build(BuildContext context) {
    final filter = ref.watch(transactionFilterProvider);
    final txns = ref.watch(filteredTransactionsProvider);
    final cards = ref.watch(cardsProvider).maybeWhen(data: (c) => c, orElse: () => null) ?? const <CreditCard>[];
    final cardsById = {for (final c in cards) c.id!: c};
    // Type is handled by the quick chips, so it doesn't count as "more filters".
    final advanced = filter.activeCount - (filter.type != null ? 1 : 0);
    final notifier = ref.read(transactionFilterProvider.notifier);

    return Scaffold(
      appBar: AppBar(
        leading: _searching
            ? IconButton(tooltip: 'Close search', icon: const Icon(Icons.arrow_back), onPressed: _closeSearch)
            : null,
        title: _searching
            ? TextField(
                controller: _search,
                autofocus: true,
                style: const TextStyle(fontSize: 17),
                decoration: const InputDecoration(
                  hintText: 'Search notes, shops or amounts',
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  filled: false,
                ),
                onChanged: _onSearch,
              )
            : const Text('History'),
        actions: [
          if (!_searching)
            IconButton(
              tooltip: 'Search',
              icon: const Icon(Icons.search),
              onPressed: () => setState(() => _searching = true),
            ),
          IconButton(
            tooltip: advanced == 0 ? 'Filters' : 'Filters, $advanced active',
            onPressed: _openFilters,
            icon: Badge(
              isLabelVisible: advanced > 0,
              label: Text('$advanced'),
              child: const Icon(Icons.filter_list_rounded),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        tooltip: 'Add transaction',
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const TransactionFormScreen()),
        ),
        child: const Icon(Icons.add_rounded),
      ),
      body: Column(
        children: [
          SizedBox(
            height: 52,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
              children: [
                _QuickChip(label: 'All', selected: filter.type == null, onTap: () => notifier.set(filter.copyWith(clearType: true))),
                const SizedBox(width: 8),
                _QuickChip(
                  label: 'Expenses',
                  selected: filter.type == TxnType.expense,
                  onTap: () => notifier.set(filter.copyWith(type: TxnType.expense)),
                ),
                const SizedBox(width: 8),
                _QuickChip(
                  label: 'Income',
                  selected: filter.type == TxnType.income,
                  onTap: () => notifier.set(filter.copyWith(type: TxnType.income)),
                ),
              ],
            ),
          ),
          if (advanced > 0) _ActiveFilters(filter: filter, cards: cardsById),
          Expanded(
            child: AsyncView(
              value: txns,
              onRetry: () => ref.invalidate(filteredTransactionsProvider),
              builder: (list) {
                if (list.isEmpty) {
                  return EmptyState(
                    icon: Icons.receipt_long_outlined,
                    title: filter.activeCount > 0 || (filter.search?.isNotEmpty ?? false)
                        ? 'No matching transactions'
                        : 'No transactions yet',
                    message: 'Add one from Chat or tap +.',
                  );
                }
                return _GroupedList(
                  items: list.where((t) => !_hidden.contains(t.id)).toList(),
                  onDelete: _deleteWithUndo,
                  cards: cardsById,
                  canLoadMore: list.length >= filter.limit,
                  onLoadMore: notifier.loadMore,
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickChip extends StatelessWidget {
  const _QuickChip({required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final bg = selected
        ? scheme.primary.withValues(alpha: 0.14)
        : (scheme.brightness == Brightness.light ? const Color(0xFFF1F3F5) : const Color(0xFF1F2937));
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: bg,
        shape: const StadiumBorder(),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Center(
              child: Text(label,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: selected ? scheme.primary : scheme.onSurfaceVariant,
                  )),
            ),
          ),
        ),
      ),
    );
  }
}

class _ActiveFilters extends ConsumerWidget {
  const _ActiveFilters({required this.filter, required this.cards});
  final TransactionFilter filter;
  final Map<int, CreditCard> cards;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final n = ref.read(transactionFilterProvider.notifier);
    final chips = <Widget>[
      if (filter.from != null || filter.to != null)
        InputChip(
          label: Text('${filter.from == null ? '…' : Fmt.dateShort(filter.from!)} – ${filter.to == null ? '…' : Fmt.dateShort(filter.to!)}'),
          onDeleted: () => n.set(filter.copyWith(clearDates: true)),
        ),
      for (final c in filter.categories)
        InputChip(
          label: Text(Categories.byKey(c).label),
          onDeleted: () => n.set(filter.copyWith(categories: {...filter.categories}..remove(c))),
        ),
      for (final m in filter.methods)
        InputChip(
          label: Text(m.label),
          onDeleted: () => n.set(filter.copyWith(methods: {...filter.methods}..remove(m))),
        ),
      if (filter.cardId != null)
        InputChip(
          label: Text(cards[filter.cardId]?.nickname ?? 'Card'),
          onDeleted: () => n.set(filter.copyWith(clearCard: true)),
        ),
      ActionChip(label: const Text('Clear'), onPressed: () => n.set(filter.cleared().copyWith(type: filter.type))),
    ];
    return SizedBox(
      height: 48,
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        scrollDirection: Axis.horizontal,
        itemCount: chips.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (_, i) => Center(child: chips[i]),
      ),
    );
  }
}

class _GroupedList extends ConsumerWidget {
  const _GroupedList({
    required this.items,
    required this.cards,
    required this.canLoadMore,
    required this.onLoadMore,
    required this.onDelete,
  });

  final List<TransactionEntry> items;
  final Future<void> Function(TransactionEntry) onDelete;
  final Map<int, CreditCard> cards;
  final bool canLoadMore;
  final VoidCallback onLoadMore;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Flatten into headers + rows.
    final rows = <Object>[];
    DateTime? currentDay;
    for (final t in items) {
      if (currentDay == null || !t.date.isSameDay(currentDay)) {
        currentDay = t.date;
        rows.add(t.date.startOfDay);
      }
      rows.add(t);
    }
    final dayTotals = <DateTime, int>{};
    for (final t in items) {
      if (t.isExpense && !t.isCardBillPayment) {
        final d = t.date.startOfDay;
        dayTotals[d] = (dayTotals[d] ?? 0) + t.amountMinor;
      }
    }

    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 96),
      itemCount: rows.length + (canLoadMore ? 1 : 0),
      itemBuilder: (context, i) {
        if (i == rows.length) {
          return Padding(
            padding: const EdgeInsets.all(16),
            child: OutlinedButton(onPressed: onLoadMore, child: const Text('Load more')),
          );
        }
        final row = rows[i];
        if (row is DateTime) {
          final spent = dayTotals[row] ?? 0;
          return Semantics(
            header: true,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 2),
              child: Row(
                children: [
                  Expanded(
                    child: Text(Fmt.relativeDay(row),
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Theme.of(context).colorScheme.onSurfaceVariant)),
                  ),
                  if (spent > 0)
                    Text(Money.format(spent),
                        style: TextStyle(fontSize: 13, color: Theme.of(context).colorScheme.onSurfaceVariant)),
                ],
              ),
            ),
          );
        }
        final t = row as TransactionEntry;
        return _TxnTile(txn: t, card: t.cardId == null ? null : cards[t.cardId], onDelete: onDelete);
      },
    );
  }
}

class _TxnTile extends StatelessWidget {
  const _TxnTile({required this.txn, this.card, required this.onDelete});
  final TransactionEntry txn;
  final CreditCard? card;
  final Future<void> Function(TransactionEntry) onDelete;

  @override
  Widget build(BuildContext context) {
    final category = Categories.byKey(txn.categoryKey).label;
    final subtitleParts = [
      if (txn.displayTitle != category) category,
      txn.paymentMethod == PaymentMethod.creditCard && card != null ? card!.nickname : txn.paymentMethod.label,
      Fmt.time(txn.date),
    ];
    final f = context.finance;
    return Dismissible(
      key: ValueKey('txn-${txn.id}'),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.symmetric(horizontal: 24),
        color: Theme.of(context).colorScheme.errorContainer,
        child: Icon(Icons.delete_outline, color: Theme.of(context).colorScheme.onErrorContainer),
      ),
      onDismissed: (_) => onDelete(txn),
      child: ListTile(
        leading: CategoryAvatar(categoryKey: txn.categoryKey, type: txn.type, size: 44),
        title: Text(txn.displayTitle, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(subtitleParts.join(' · '), maxLines: 1, overflow: TextOverflow.ellipsis),
        trailing: Text(
          '${txn.isIncome ? '+' : ''}${Money.format(txn.amountMinor)}',
          semanticsLabel: '${txn.type.label} ${Money.format(txn.amountMinor)}',
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: txn.isIncome ? f.income : Theme.of(context).colorScheme.onSurface,
          ),
        ),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => TransactionFormScreen(initial: txn)),
        ),
        onLongPress: () async {
          if (await confirmDialog(context, title: 'Delete transaction?', message: txn.displayTitle)) {
            await onDelete(txn);
          }
        },
      ),
    );
  }
}

// --------------------------------------------------------------- filters

class TransactionFilterSheet extends ConsumerStatefulWidget {
  const TransactionFilterSheet({super.key, required this.initial});
  final TransactionFilter initial;

  @override
  ConsumerState<TransactionFilterSheet> createState() => _TransactionFilterSheetState();
}

enum _DatePreset { all, thisMonth, lastMonth, last30, thisYear, custom }

class _TransactionFilterSheetState extends ConsumerState<TransactionFilterSheet> {
  late TransactionFilter _f;
  _DatePreset _preset = _DatePreset.all;

  @override
  void initState() {
    super.initState();
    _f = widget.initial;
    if (_f.from != null || _f.to != null) _preset = _DatePreset.custom;
  }

  void _applyPreset(_DatePreset p) {
    final now = DateTime.now();
    setState(() {
      _preset = p;
      switch (p) {
        case _DatePreset.all:
          _f = _f.copyWith(clearDates: true);
        case _DatePreset.thisMonth:
          _f = _f.copyWith(from: now.startOfMonth, to: now.endOfMonth);
        case _DatePreset.lastMonth:
          final lm = DateTime(now.year, now.month - 1);
          _f = _f.copyWith(from: lm.startOfMonth, to: lm.endOfMonth);
        case _DatePreset.last30:
          _f = _f.copyWith(from: now.subtract(const Duration(days: 29)).startOfDay, to: now.endOfDay);
        case _DatePreset.thisYear:
          _f = _f.copyWith(from: now.startOfYear, to: now.endOfYear);
        case _DatePreset.custom:
          break;
      }
    });
  }

  Future<void> _pickRange() async {
    final now = DateTime.now();
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime(now.year + 1),
      initialDateRange: _f.from != null && _f.to != null ? DateTimeRange(start: _f.from!, end: _f.to!) : null,
    );
    if (range != null) {
      setState(() {
        _preset = _DatePreset.custom;
        _f = _f.copyWith(from: range.start, to: range.end);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cards = ref.watch(cardsProvider).maybeWhen(data: (c) => c, orElse: () => null) ?? const <CreditCard>[];
    final categories = _f.type == null
        ? Categories.all
        : Categories.forType(_f.type!);

    String presetLabel(_DatePreset p) => switch (p) {
          _DatePreset.all => 'All time',
          _DatePreset.thisMonth => 'This month',
          _DatePreset.lastMonth => 'Last month',
          _DatePreset.last30 => 'Last 30 days',
          _DatePreset.thisYear => 'This year',
          _DatePreset.custom => _f.from == null ? 'Custom…' : '${Fmt.dateShort(_f.from!)} – ${Fmt.dateShort(_f.to ?? _f.from!)}',
        };

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.85,
      maxChildSize: 0.95,
      builder: (context, scroll) => Column(
        children: [
          Expanded(
            child: ListView(
              controller: scroll,
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              children: [
                Text('Filters', style: t.titleLarge),
                const SizedBox(height: 16),
                Text('Date', style: t.titleSmall),
                const SizedBox(height: 8),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final p in _DatePreset.values)
                    ChoiceChip(
                      label: Text(presetLabel(p)),
                      selected: _preset == p,
                      onSelected: (_) => p == _DatePreset.custom ? _pickRange() : _applyPreset(p),
                    ),
                ]),
                const SizedBox(height: 20),
                Text('Type', style: t.titleSmall),
                const SizedBox(height: 8),
                SegmentedButton<TxnType?>(
                  segments: const [
                    ButtonSegment(value: null, label: Text('All')),
                    ButtonSegment(value: TxnType.expense, label: Text('Expense')),
                    ButtonSegment(value: TxnType.income, label: Text('Income')),
                  ],
                  selected: {_f.type},
                  onSelectionChanged: (s) => setState(() {
                    final type = s.first;
                    final valid = type == null
                        ? _f.categories
                        : _f.categories.where((c) => Categories.isIncome(c) == (type == TxnType.income)).toSet();
                    _f = type == null
                        ? _f.copyWith(clearType: true, categories: valid)
                        : _f.copyWith(type: type, categories: valid);
                  }),
                ),
                const SizedBox(height: 20),
                Text('Category', style: t.titleSmall),
                const SizedBox(height: 8),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final c in categories)
                    FilterChip(
                      label: Text(c.type == TxnType.income && c.key == Categories.otherIncome ? 'Other income' : c.label),
                      selected: _f.categories.contains(c.key),
                      onSelected: (v) => setState(() {
                        final next = {..._f.categories};
                        v ? next.add(c.key) : next.remove(c.key);
                        _f = _f.copyWith(categories: next);
                      }),
                    ),
                ]),
                const SizedBox(height: 20),
                Text('Payment type', style: t.titleSmall),
                const SizedBox(height: 8),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final m in PaymentMethod.values)
                    FilterChip(
                      avatar: Icon(paymentIcon(m), size: 18),
                      label: Text(m.label),
                      selected: _f.methods.contains(m),
                      onSelected: (v) => setState(() {
                        final next = {..._f.methods};
                        v ? next.add(m) : next.remove(m);
                        _f = _f.copyWith(methods: next);
                      }),
                    ),
                ]),
                if (cards.isNotEmpty) ...[
                  const SizedBox(height: 20),
                  DropdownButtonFormField<int?>(
                    initialValue: _f.cardId,
                    decoration: const InputDecoration(labelText: 'Credit card'),
                    items: [
                      const DropdownMenuItem<int?>(value: null, child: Text('Any card')),
                      for (final c in cards) DropdownMenuItem<int?>(value: c.id, child: Text(c.displayName)),
                    ],
                    onChanged: (v) => setState(() => _f = v == null ? _f.copyWith(clearCard: true) : _f.copyWith(cardId: v)),
                  ),
                ],
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(context, _f.cleared()),
                      child: const Text('Reset'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      onPressed: () => Navigator.pop(context, _f),
                      child: const Text('Apply'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
