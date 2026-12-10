import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/monetization/monetization.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/date_utils.dart';
import '../../../core/utils/money.dart';
import '../../../domain/entities/credit_card.dart';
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

/// Overview, styled like a WhatsApp chat list: a short balance header and
/// one row per money area with a single status line. Details are one tap away.
class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(dashboardProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('SpendChat')),
      floatingActionButton: FloatingActionButton.extended(
        tooltip: 'Add an expense in Chat',
        onPressed: () => ref.read(homeTabProvider.notifier).select(HomeTabs.chat),
        icon: const Icon(Icons.chat_rounded),
        label: const Text('Add', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
      ),
      body: RefreshIndicator(
        onRefresh: () async => ref.read(dataVersionProvider.notifier).bump(),
        child: AsyncView(
          value: data,
          onRetry: () => ref.invalidate(dashboardProvider),
          builder: (d) => ListView(
            padding: const EdgeInsets.only(bottom: 96),
            children: [
              _MonthHeader(d: d),
              const Divider(),
              ..._rows(context, d),
              AdBannerSlot(service: ref.read(adServiceProvider), placement: 'overview_bottom'),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _rows(BuildContext context, DashboardData d) {
    final f = context.finance;
    final now = DateTime.now();

    // Credit cards: the next card with money due.
    final dueCards = d.cards.where((c) => c.outstandingMinor > 0).toList()
      ..sort((a, b) => a.nextDueDate.compareTo(b.nextDueDate));
    final CardStatus? nextCard = dueCards.isEmpty ? null : dueCards.first;

    // Bills: the next upcoming item of any kind.
    final nextBill = d.upcoming.isEmpty ? null : d.upcoming.first;

    final budget = d.overallBudget;
    final goal = d.goals.isEmpty ? null : d.goals.first;

    return [
      OverviewRow(
        icon: Icons.credit_card_rounded,
        title: 'Credit cards',
        subtitle: d.cards.isEmpty
            ? 'Track limits and due dates'
            : nextCard == null
                ? 'Nothing due'
                : '${nextCard.card.nickname} · ${Fmt.dueIn(nextCard.nextDueDate, now: now).toLowerCase()}',
        trailing: d.cards.isEmpty ? null : Money.format(d.cardOutstandingMinor),
        trailingColor: nextCard != null && nextCard.nextDueDate.difference(now).inDays <= 3 ? f.warning : null,
        onTap: () => _push(context, const CardsScreen()),
      ),
      OverviewRow(
        icon: Icons.receipt_outlined,
        title: 'Bills',
        subtitle: nextBill == null
            ? 'Nothing due in the next 30 days'
            : '${nextBill.title} · ${Fmt.dueIn(nextBill.dueDate, now: now).toLowerCase()}',
        trailing: nextBill?.amountMinor == null ? null : Money.format(nextBill!.amountMinor!),
        trailingColor: nextBill != null && nextBill.daysUntil(now) < 0 ? f.expense : null,
        onTap: () => _push(context, const BillsScreen()),
      ),
      OverviewRow(
        icon: Icons.event_repeat_rounded,
        title: 'EMIs',
        subtitle: d.emiActiveCount == 0
            ? 'Loans and card EMIs'
            : '${d.emiActiveCount} active · ${Money.format(d.emiOutstandingMinor)} left',
        trailing: d.emiActiveCount == 0 ? null : '${Money.format(d.emiMonthlyMinor)}/mo',
        onTap: () => _push(context, const EmiScreen()),
      ),
      OverviewRow(
        icon: Icons.pie_chart_outline_rounded,
        title: 'Budgets',
        subtitle: budget == null
            ? 'Set a monthly spending limit'
            : budget.remainingMinor >= 0
                ? '${Money.format(budget.remainingMinor)} left this month'
                : 'Over by ${Money.format(-budget.remainingMinor)}',
        trailing: budget == null ? null : '${budget.usagePercent}%',
        trailingColor: budget == null ? null : (budget.usage >= 1 ? f.expense : (budget.usage >= 0.8 ? f.warning : null)),
        onTap: () => _push(context, const BudgetsScreen()),
      ),
      OverviewRow(
        icon: Icons.savings_outlined,
        title: 'Goals',
        subtitle: goal == null
            ? 'Save toward something'
            : d.goals.length == 1
                ? goal.name
                : '${goal.name} and ${d.goals.length - 1} more',
        trailing: goal == null ? null : '${goal.progressPercent}%',
        onTap: () => _push(context, const GoalsScreen()),
      ),
      OverviewRow(
        icon: Icons.autorenew_rounded,
        title: 'Recurring',
        subtitle: 'Salary, rent, SIPs and other repeats',
        onTap: () => _push(context, const RecurringScreen()),
      ),
    ];
  }
}

/// Budget-first header: how much you've spent this month and how much of
/// the budget is left. Works even before any income is entered.
class _MonthHeader extends StatelessWidget {
  const _MonthHeader({required this.d});
  final DashboardData d;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final f = context.finance;
    final muted = scheme.onSurfaceVariant;
    final budget = d.overallBudget;
    final month = Fmt.month(DateTime.now()).split(' ').first;
    final spent = d.month.expenseMinor;

    final String budgetLine;
    if (budget == null) {
      budgetLine = 'No monthly budget set';
    } else if (budget.remainingMinor >= 0) {
      budgetLine = 'of ${Money.format(budget.budget.limitMinor)} · ${Money.format(budget.remainingMinor)} left';
    } else {
      budgetLine = 'of ${Money.format(budget.budget.limitMinor)} · over by ${Money.format(-budget.remainingMinor)}';
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            container: true,
            label: 'Spent in $month ${Money.format(spent)}. $budgetLine.',
            excludeSemantics: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Spent in $month', style: TextStyle(fontSize: 14, color: muted)),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    Money.format(spent),
                    style: TextStyle(fontSize: 34, fontWeight: FontWeight.w600, letterSpacing: -0.6, color: scheme.onSurface),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  budgetLine,
                  style: TextStyle(
                    fontSize: 14,
                    color: budget != null && budget.remainingMinor < 0 ? f.expense : muted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (budget != null)
            UsageBar(ratio: budget.usage, height: 6, semanticLabel: 'Monthly budget used')
          else
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                style: TextButton.styleFrom(padding: EdgeInsets.zero, visualDensity: VisualDensity.compact),
                onPressed: () => _push(context, const BudgetsScreen()),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Set a monthly budget'),
              ),
            ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(child: _MiniStat(label: 'Today', value: Money.format(d.todaySpendMinor))),
              Expanded(
                child: _MiniStat(label: 'Income', value: Money.format(d.month.incomeMinor), color: f.income),
              ),
              Expanded(
                child: _MiniStat(
                  label: 'Balance',
                  value: Money.format(d.balanceMinor),
                  color: d.balanceMinor < 0 ? f.expense : null,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({required this.label, required this.value, this.color});
  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant)),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(value,
                style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600, color: color ?? scheme.onSurface)),
          ),
        ],
      ),
    );
  }
}

/// A WhatsApp chat-list style row: round icon, title, one status line,
/// optional value on the right.
class OverviewRow extends StatelessWidget {
  const OverviewRow({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.trailing,
    this.trailingColor,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String? trailing;
  final Color? trailingColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return MergeSemantics(
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
          child: Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: scheme.primary.withValues(alpha: 0.10),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: scheme.primary, size: 22),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w500)),
                    const SizedBox(height: 2),
                    Text(subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 14, color: scheme.onSurfaceVariant)),
                  ],
                ),
              ),
              if (trailing != null) ...[
                const SizedBox(width: 8),
                Text(trailing!,
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w500,
                      color: trailingColor ?? scheme.onSurface,
                    )),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
