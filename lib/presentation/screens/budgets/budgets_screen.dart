import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/date_utils.dart';
import '../../../core/utils/money.dart';
import '../../../domain/entities/category.dart';
import '../../../domain/entities/planning.dart';
import '../../providers/controllers.dart';
import '../../providers/data_providers.dart';
import '../../widgets/common.dart';

class BudgetsScreen extends ConsumerWidget {
  const BudgetsScreen({super.key});

  Future<void> _editOverall(BuildContext context, WidgetRef ref, BudgetStatus? current) async {
    final v = await amountDialog(context, title: 'Monthly spending limit', initialMinor: current?.budget.limitMinor);
    if (v != null) await guarded(() => ref.read(planningControllerProvider).setBudget(Budget.overallKey, v));
  }

  Future<void> _addCategory(BuildContext context, WidgetRef ref, Set<String> existing) async {
    final options = Categories.expense
        .where((c) => c.key != Categories.creditCardBill && !existing.contains(c.key))
        .toList();
    final picked = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Budget for category'),
        children: [
          for (final c in options)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, c.key),
              child: Row(children: [Icon(categoryIcon(c.key), size: 20), const SizedBox(width: 12), Text(c.label)]),
            ),
        ],
      ),
    );
    if (picked == null || !context.mounted) return;
    final v = await amountDialog(context, title: '${Categories.byKey(picked).label} budget');
    if (v != null) await guarded(() => ref.read(planningControllerProvider).setBudget(picked, v));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final statuses = ref.watch(budgetStatusesProvider);
    return Scaffold(
      appBar: AppBar(title: Text('Budgets · ${Fmt.month(DateTime.now())}')),
      body: AsyncView(
        value: statuses,
        builder: (list) {
          final overall = list.where((s) => s.budget.isOverall).firstOrNull;
          final categories = list.where((s) => !s.budget.isOverall).toList();
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              SectionCard(
                title: 'Monthly spending limit',
                trailing: TextButton(
                  onPressed: () => _editOverall(context, ref, overall),
                  child: Text(overall == null ? 'Set' : 'Edit'),
                ),
                child: overall == null
                    ? const Text('No overall limit yet. You will be warned at 80% and 100%.')
                    : _BudgetBody(status: overall),
              ),
              const SizedBox(height: 16),
              Row(children: [
                Expanded(child: Text('Category budgets', style: Theme.of(context).textTheme.titleSmall)),
                TextButton.icon(
                  onPressed: () => _addCategory(context, ref, categories.map((c) => c.budget.categoryKey).toSet()),
                  icon: const Icon(Icons.add),
                  label: const Text('Add'),
                ),
              ]),
              const SizedBox(height: 8),
              if (categories.isEmpty)
                const Text('Optional: set limits for Food, Shopping and other categories.')
              else
                for (final s in categories) ...[
                  SectionCard(
                    title: Categories.byKey(s.budget.categoryKey).label,
                    trailing: PopupMenuButton<String>(
                      tooltip: 'Budget options',
                      onSelected: (v) async {
                        if (v == 'edit') {
                          final amount = await amountDialog(context,
                              title: '${Categories.byKey(s.budget.categoryKey).label} budget',
                              initialMinor: s.budget.limitMinor);
                          if (amount != null) {
                            await guarded(() => ref.read(planningControllerProvider).setBudget(s.budget.categoryKey, amount));
                          }
                        } else {
                          await ref.read(planningControllerProvider).deleteBudget(s.budget.id!);
                        }
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 'edit', child: Text('Edit limit')),
                        PopupMenuItem(value: 'delete', child: Text('Remove')),
                      ],
                    ),
                    child: _BudgetBody(status: s),
                  ),
                  const SizedBox(height: 12),
                ],
            ],
          );
        },
      ),
    );
  }
}

class _BudgetBody extends StatelessWidget {
  const _BudgetBody({required this.status});
  final BudgetStatus status;

  @override
  Widget build(BuildContext context) {
    final s = status;
    final over = s.remainingMinor < 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(children: [
          Expanded(
            child: StatTile(
              label: over ? 'Over by' : 'Remaining',
              amountMinor: s.remainingMinor.abs(),
              color: over ? context.finance.expense : null,
            ),
          ),
          Expanded(child: StatTile(label: 'Used', amountMinor: s.spentMinor)),
          Expanded(child: StatTile(label: 'Limit', amountMinor: s.budget.limitMinor)),
        ]),
        const SizedBox(height: 12),
        UsageBar(ratio: s.usage, semanticLabel: 'Budget consumed'),
        const SizedBox(height: 6),
        Text('${s.usagePercent}% consumed', style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}

/// Re-exported for convenience in other screens.
String budgetSummary(BudgetStatus s) =>
    '${Money.format(s.spentMinor)} of ${Money.format(s.budget.limitMinor)} (${s.usagePercent}%)';
