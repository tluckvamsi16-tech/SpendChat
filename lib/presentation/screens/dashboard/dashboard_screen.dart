import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/monetization/monetization.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/date_utils.dart';
import '../../../core/utils/money.dart';
import '../../../domain/entities/category.dart';
import '../../../domain/entities/planning.dart';
import '../../providers/core_providers.dart';
import '../../providers/data_providers.dart';
import '../../widgets/common.dart';
import '../bills/bills_screen.dart';
import '../budgets/budgets_screen.dart';
import '../cards/cards_screen.dart';
import '../emi/emi_screen.dart';
import '../goals/goals_screen.dart';
import '../recurring/recurring_screen.dart';

void _push(BuildContext context, Widget screen) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(dashboardProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Dashboard')),
      body: RefreshIndicator(
        onRefresh: () async => ref.read(dataVersionProvider.notifier).bump(),
        child: AsyncView(
          value: data,
          onRetry: () => ref.invalidate(dashboardProvider),
          builder: (d) => ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            children: [
              _BalanceCard(d: d),
              const SizedBox(height: 12),
              _BudgetCard(status: d.overallBudget),
              const SizedBox(height: 12),
              if (d.cards.isNotEmpty) ...[_CardsCard(d: d), const SizedBox(height: 12)],
              _UpcomingCard(items: d.upcoming),
              const SizedBox(height: 12),
              if (d.topCategories.isNotEmpty) ...[_TopCategories(d: d), const SizedBox(height: 12)],
              if (d.emiMonthlyMinor > 0) ...[_EmiCard(d: d), const SizedBox(height: 12)],
              if (d.goals.isNotEmpty) ...[_GoalsCard(goals: d.goals), const SizedBox(height: 12)],
              const _Shortcuts(),
              AdBannerSlot(service: ref.read(adServiceProvider), placement: 'dashboard_bottom'),
            ],
          ),
        ),
      ),
    );
  }
}

class _BalanceCard extends StatelessWidget {
  const _BalanceCard({required this.d});
  final DashboardData d;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final f = context.finance;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Current balance', style: t.bodyMedium?.copyWith(color: muted)),
          const SizedBox(height: 4),
          Semantics(
            label: 'Current balance ${Money.format(d.balanceMinor)}',
            excludeSemantics: true,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                Money.format(d.balanceMinor),
                style: t.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: d.balanceMinor < 0 ? f.expense : null,
                ),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text('Spent today: ${Money.format(d.todaySpendMinor)}', style: t.bodySmall?.copyWith(color: muted)),
          const Divider(height: 32),
          Text(Fmt.month(DateTime.now()), style: t.labelLarge),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: StatTile(label: 'Income', amountMinor: d.month.incomeMinor, color: f.income)),
              Expanded(child: StatTile(label: 'Expenses', amountMinor: d.month.expenseMinor)),
              Expanded(
                child: StatTile(
                  label: 'Savings',
                  amountMinor: d.month.netMinor,
                  color: d.month.netMinor < 0 ? f.expense : f.income,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _BudgetCard extends StatelessWidget {
  const _BudgetCard({required this.status});
  final BudgetStatus? status;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final s = status;
    if (s == null) {
      return SectionCard(
        title: 'Monthly budget',
        onTap: () => _push(context, const BudgetsScreen()),
        child: Text('Set a monthly spending limit to get warnings before you overspend.',
            style: t.bodyMedium?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
      );
    }
    final over = s.remainingMinor < 0;
    return SectionCard(
      title: 'Monthly budget',
      onTap: () => _push(context, const BudgetsScreen()),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: StatTile(
                  label: over ? 'Over budget' : 'Remaining',
                  amountMinor: s.remainingMinor.abs(),
                  color: over ? context.finance.expense : null,
                ),
              ),
              Expanded(child: StatTile(label: 'Used', amountMinor: s.spentMinor)),
              Expanded(
                child: MergeSemantics(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Consumed', style: t.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
                      const SizedBox(height: 4),
                      Text('${s.usagePercent}%',
                          style: t.titleMedium?.copyWith(fontWeight: FontWeight.w600, color: usageColor(context, s.usage))),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          UsageBar(ratio: s.usage, semanticLabel: 'Budget used'),
          const SizedBox(height: 6),
          Text('Limit ${Money.format(s.budget.limitMinor)}', style: t.bodySmall),
        ],
      ),
    );
  }
}

class _CardsCard extends StatelessWidget {
  const _CardsCard({required this.d});
  final DashboardData d;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final ratio = d.cardLimitMinor == 0 ? 0.0 : d.cardOutstandingMinor / d.cardLimitMinor;
    return SectionCard(
      title: 'Credit cards',
      onTap: () => _push(context, const CardsScreen()),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: StatTile(label: 'Outstanding', amountMinor: d.cardOutstandingMinor)),
              Expanded(
                child: StatTile(
                  label: 'Available',
                  amountMinor: (d.cardLimitMinor - d.cardOutstandingMinor).clamp(0, d.cardLimitMinor),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          UsageBar(ratio: ratio, semanticLabel: 'Total credit utilization'),
          const SizedBox(height: 12),
          for (final s in d.cards.take(4))
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  Expanded(child: Text(s.card.displayName, style: t.bodyMedium, overflow: TextOverflow.ellipsis)),
                  Text('${s.utilizationPercent}% · ${Money.format(s.outstandingMinor)}',
                      style: t.bodySmall?.copyWith(color: usageColor(context, s.utilization))),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _UpcomingCard extends StatelessWidget {
  const _UpcomingCard({required this.items});
  final List<UpcomingItem> items;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final now = DateTime.now();
    return SectionCard(
      title: 'Upcoming bills',
      onTap: () => _push(context, const BillsScreen()),
      child: items.isEmpty
          ? Text('Nothing due in the next 30 days.',
              style: t.bodyMedium?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant))
          : Column(
              children: [
                for (final i in items)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: MergeSemantics(
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(i.title, style: t.bodyMedium, overflow: TextOverflow.ellipsis),
                                Text(Fmt.dueIn(i.dueDate, now: now),
                                    style: t.bodySmall?.copyWith(
                                      color: i.daysUntil(now) < 0
                                          ? context.finance.expense
                                          : (i.daysUntil(now) <= 3 ? context.finance.warning : null),
                                    )),
                              ],
                            ),
                          ),
                          if (i.amountMinor != null) Text(Money.format(i.amountMinor!), style: t.bodyMedium),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}

class _TopCategories extends StatelessWidget {
  const _TopCategories({required this.d});
  final DashboardData d;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return SectionCard(
      title: 'Top spending this month',
      child: Column(
        children: [
          for (final c in d.topCategories)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  CategoryAvatar(categoryKey: c.categoryKey, size: 32),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(child: Text(Categories.byKey(c.categoryKey).label, style: t.bodyMedium)),
                            Text(Money.format(c.amountMinor), style: t.bodyMedium),
                          ],
                        ),
                        const SizedBox(height: 4),
                        UsageBar(ratio: c.share, height: 4, semanticLabel: 'Share of spending'),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _EmiCard extends StatelessWidget {
  const _EmiCard({required this.d});
  final DashboardData d;

  @override
  Widget build(BuildContext context) {
    return SectionCard(
      title: 'EMIs',
      onTap: () => _push(context, const EmiScreen()),
      child: Row(
        children: [
          Expanded(child: StatTile(label: 'Monthly EMI', amountMinor: d.emiMonthlyMinor)),
          Expanded(child: StatTile(label: 'Total outstanding', amountMinor: d.emiOutstandingMinor)),
        ],
      ),
    );
  }
}

class _GoalsCard extends StatelessWidget {
  const _GoalsCard({required this.goals});
  final List<SavingsGoal> goals;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return SectionCard(
      title: 'Savings goals',
      onTap: () => _push(context, const GoalsScreen()),
      child: Column(
        children: [
          for (final g in goals.take(3))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(child: Text(g.name, style: t.bodyMedium)),
                      Text('${g.progressPercent}%', style: t.bodyMedium),
                    ],
                  ),
                  const SizedBox(height: 4),
                  LinearProgressIndicator(
                    value: g.progress,
                    minHeight: 6,
                    borderRadius: BorderRadius.circular(6),
                    color: context.finance.success,
                    semanticsLabel: '${g.name} progress',
                    semanticsValue: '${g.progressPercent} percent',
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _Shortcuts extends StatelessWidget {
  const _Shortcuts();

  @override
  Widget build(BuildContext context) {
    final items = <(IconData, String, Widget)>[
      (Icons.credit_card, 'Cards', const CardsScreen()),
      (Icons.event_repeat_outlined, 'EMIs', const EmiScreen()),
      (Icons.receipt_outlined, 'Bills', const BillsScreen()),
      (Icons.autorenew, 'Recurring', const RecurringScreen()),
      (Icons.pie_chart_outline, 'Budgets', const BudgetsScreen()),
      (Icons.savings_outlined, 'Goals', const GoalsScreen()),
    ];
    return SectionCard(
      title: 'Manage',
      // Wrap (not a fixed grid) so large accessibility font sizes reflow.
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final (icon, label, screen) in items)
            OutlinedButton.icon(
              onPressed: () => _push(context, screen),
              icon: Icon(icon, size: 18),
              label: Text(label),
            ),
        ],
      ),
    );
  }
}
