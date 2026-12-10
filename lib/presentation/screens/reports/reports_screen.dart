import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/date_utils.dart';
import '../../../core/utils/money.dart';
import '../../../domain/entities/category.dart';
import '../../../domain/entities/txn_type.dart';
import '../../../domain/services/reports_engine.dart';
import '../../providers/core_providers.dart';
import '../../providers/data_providers.dart';
import '../../widgets/charts.dart';
import '../../widgets/common.dart';

final _periodProvider = NotifierProvider<_PeriodController, ReportPeriod>(_PeriodController.new);

class _PeriodController extends Notifier<ReportPeriod> {
  @override
  ReportPeriod build() => ReportPeriod.currentMonth();
  void set(ReportPeriod p) => state = p;
}

/// Monthly / annual, income, expense, category and credit card reports.
class ReportsScreen extends ConsumerWidget {
  const ReportsScreen({super.key});

  Future<void> _export(BuildContext context, WidgetRef ref, ReportData data, {required bool excel}) async {
    final cards = {for (final c in data.cards) c.card.id!: c.card};
    final service = ref.read(exportServiceProvider);
    final file = await guarded(() => excel
        ? service.exportExcel(data.transactions, cards)
        : service.exportCsv(data.transactions, cards));
    if (file == null) return;
    await SharePlus.instance.share(ShareParams(
      files: [XFile(file.path)],
      subject: 'SpendChat report – ${data.period.label}',
    ));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final period = ref.watch(_periodProvider);
    final report = ref.watch(reportProvider(period));

    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Reports'),
          actions: [
            PopupMenuButton<String>(
              tooltip: 'Export',
              icon: const Icon(Icons.ios_share),
              enabled: report.hasValue,
              onSelected: (v) {
                final data = report.requireValue;
                _export(context, ref, data, excel: v == 'xls');
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'csv', child: Text('Export CSV')),
                PopupMenuItem(value: 'xls', child: Text('Export Excel')),
              ],
            ),
          ],
          bottom: const TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [Tab(text: 'Overview'), Tab(text: 'Expenses'), Tab(text: 'Income'), Tab(text: 'Cards')],
          ),
        ),
        body: Column(
          children: [
            _PeriodBar(period: period, onChanged: ref.read(_periodProvider.notifier).set),
            Expanded(
              child: AsyncView(
                value: report,
                onRetry: () => ref.invalidate(reportProvider(period)),
                builder: (data) => TabBarView(
                  children: [
                    _Overview(data: data),
                    _CategoryTab(data: data, type: TxnType.expense),
                    _CategoryTab(data: data, type: TxnType.income),
                    _CardsTab(data: data),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PeriodBar extends StatelessWidget {
  const _PeriodBar({required this.period, required this.onChanged});
  final ReportPeriod period;
  final ValueChanged<ReportPeriod> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: Row(
        children: [
          SegmentedButton<ReportGranularity>(
            segments: const [
              ButtonSegment(value: ReportGranularity.month, label: Text('Month')),
              ButtonSegment(value: ReportGranularity.year, label: Text('Year')),
            ],
            selected: {period.granularity},
            showSelectedIcon: false,
            onSelectionChanged: (s) => onChanged(period.withGranularity(s.first)),
          ),
          const Spacer(),
          IconButton(
            tooltip: 'Previous period',
            icon: const Icon(Icons.chevron_left),
            onPressed: () => onChanged(period.shift(-1)),
          ),
          Flexible(
            child: Text(period.label,
                style: Theme.of(context).textTheme.titleSmall, overflow: TextOverflow.ellipsis),
          ),
          IconButton(
            tooltip: 'Next period',
            icon: const Icon(Icons.chevron_right),
            onPressed: period.isCurrent ? null : () => onChanged(period.shift(1)),
          ),
        ],
      ),
    );
  }
}

String _changeText(int current, int previous, {required bool higherIsGood}) {
  final change = ReportsEngine.percentChange(current, previous);
  if (change == null) return 'No data for previous period';
  final pct = (change.abs() * 100).round();
  if (pct == 0) return 'Same as previous period';
  return '${change > 0 ? '▲' : '▼'} $pct% vs previous period';
}

class _Overview extends StatelessWidget {
  const _Overview({required this.data});
  final ReportData data;

  @override
  Widget build(BuildContext context) {
    final s = data.summary;
    final f = context.finance;
    final t = Theme.of(context).textTheme;
    final isMonth = data.period.granularity == ReportGranularity.month;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;

    if (s.count == 0) {
      return const EmptyState(icon: Icons.bar_chart_outlined, title: 'No transactions in this period');
    }

    final days = DateMath.daysBetween(data.period.from, DateTime.now().isBefore(data.period.to) ? DateTime.now() : data.period.to) + 1;
    final avgDaily = days <= 0 ? 0 : (s.expenseMinor / days).round();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        SectionCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(children: [
                Expanded(child: StatTile(label: 'Income', amountMinor: s.incomeMinor, color: f.income)),
                Expanded(child: StatTile(label: 'Expenses', amountMinor: s.expenseMinor)),
                Expanded(
                  child: StatTile(
                      label: 'Savings', amountMinor: s.netMinor, color: s.netMinor < 0 ? f.expense : f.income),
                ),
              ]),
              const SizedBox(height: 12),
              Text(
                'Spending ${_changeText(s.expenseMinor, data.previous.expenseMinor, higherIsGood: false)}',
                style: t.bodySmall?.copyWith(color: muted),
              ),
              Text(
                [
                  if (s.savingsRate != null) 'Savings rate ${(s.savingsRate! * 100).round()}%',
                  'Avg ${Money.format(avgDaily)}/day',
                  if (s.cardPaymentsMinor > 0) 'Card bills paid ${Money.format(s.cardPaymentsMinor)}',
                ].join(' · '),
                style: t.bodySmall?.copyWith(color: muted),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (isMonth)
          SectionCard(
            title: 'Daily spending',
            child: SimpleBarChart(
              values: data.dailyExpense,
              labels: [for (var i = 1; i <= data.dailyExpense.length; i++) '$i'],
              labelEvery: 5,
              semanticSummary:
                  'Daily spending for ${data.period.label}. Highest day ${Money.format(data.dailyExpense.fold(0, (a, b) => a > b ? a : b))}.',
            ),
          ),
        if (isMonth) const SizedBox(height: 12),
        SectionCard(
          title: isMonth ? 'Last 6 months' : 'Income vs expenses by month',
          child: IncomeExpenseChart(
            income: data.months.map((m) => m.incomeMinor).toList(),
            expense: data.months.map((m) => m.expenseMinor).toList(),
            labels: data.months.map((m) => Fmt.monthShort(m.month)).toList(),
            semanticSummary: data.months
                .map((m) => '${Fmt.monthShort(m.month)}: income ${Money.format(m.incomeMinor)}, expense ${Money.format(m.expenseMinor)}')
                .join('; '),
          ),
        ),
        const SizedBox(height: 12),
        SectionCard(
          title: 'Spending trend',
          child: TrendLineChart(
            values: data.months.map((m) => m.expenseMinor).toList(),
            labels: data.months.map((m) => Fmt.monthShort(m.month)).toList(),
            color: f.expense,
            semanticSummary: 'Monthly spending trend',
          ),
        ),
        const SizedBox(height: 12),
        SectionCard(
          title: 'Top spending categories',
          child: _CategoryList(totals: data.expenseByCategory.take(5).toList()),
        ),
        const SizedBox(height: 12),
        if (data.byPaymentMethod.isNotEmpty)
          SectionCard(
            title: 'By payment method',
            child: Column(
              children: [
                for (final e in data.byPaymentMethod.entries)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      children: [
                        Icon(paymentIcon(e.key), size: 20),
                        const SizedBox(width: 12),
                        Expanded(child: Text(e.key.label)),
                        Text(Money.format(e.value)),
                      ],
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _CategoryTab extends StatelessWidget {
  const _CategoryTab({required this.data, required this.type});
  final ReportData data;
  final TxnType type;

  @override
  Widget build(BuildContext context) {
    final totals = type == TxnType.expense ? data.expenseByCategory : data.incomeByCategory;
    final isIncome = type == TxnType.income;
    if (totals.isEmpty) {
      return EmptyState(
        icon: isIncome ? Icons.south_west : Icons.north_east,
        title: 'No ${isIncome ? 'income' : 'expenses'} in ${data.period.label}',
      );
    }
    final total = totals.fold<int>(0, (s, c) => s + c.amountMinor);
    final prev = isIncome ? data.previous.incomeMinor : data.previous.expenseMinor;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        SectionCard(
          title: isIncome ? 'Income report' : 'Expense report',
          child: Column(
            children: [
              CategoryDonut(
                centerLabel: isIncome ? 'Income' : 'Spent',
                slices: [
                  for (var i = 0; i < totals.length; i++)
                    DonutSlice(
                      label: Categories.byKey(totals[i].categoryKey).label,
                      valueMinor: totals[i].amountMinor,
                      color: chartColor(i),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                'Total ${Money.format(total)} · ${_changeText(total, prev, higherIsGood: isIncome)}',
                style: Theme.of(context).textTheme.bodySmall,
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        SectionCard(title: 'Category report', child: _CategoryList(totals: totals, colored: true)),
        if (isIncome) ...[
          const SizedBox(height: 12),
          SectionCard(
            title: 'Income trend',
            child: TrendLineChart(
              values: data.months.map((m) => m.incomeMinor).toList(),
              labels: data.months.map((m) => Fmt.monthShort(m.month)).toList(),
              color: context.finance.income,
              semanticSummary: 'Monthly income trend',
            ),
          ),
        ],
      ],
    );
  }
}

class _CategoryList extends StatelessWidget {
  const _CategoryList({required this.totals, this.colored = false});
  final List<CategoryTotal> totals;
  final bool colored;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    if (totals.isEmpty) return Text('No data', style: t.bodyMedium);
    return Column(
      children: [
        for (var i = 0; i < totals.length; i++)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: MergeSemantics(
              child: Row(
                children: [
                  if (colored)
                    Container(
                      width: 10,
                      height: 10,
                      margin: const EdgeInsets.only(right: 10),
                      decoration: BoxDecoration(color: chartColor(i), shape: BoxShape.circle),
                    ),
                  CategoryAvatar(categoryKey: totals[i].categoryKey, size: 32),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(Categories.byKey(totals[i].categoryKey).label, style: t.bodyMedium),
                        Text('${totals[i].count} transaction${totals[i].count == 1 ? '' : 's'}',
                            style: t.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(Money.format(totals[i].amountMinor), style: t.bodyMedium),
                      Text('${(totals[i].share * 100).toStringAsFixed(1)}%', style: t.bodySmall),
                    ],
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _CardsTab extends StatelessWidget {
  const _CardsTab({required this.data});
  final ReportData data;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    if (data.cards.isEmpty) {
      return const EmptyState(
        icon: Icons.credit_card,
        title: 'No credit cards',
        message: 'Add cards in Settings › Credit cards to see card spending reports.',
      );
    }
    final totalSpend = data.cardSpend.values.fold<int>(0, (a, b) => a + b);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        SectionCard(
          title: 'Credit card spending · ${data.period.label}',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              StatTile(label: 'Total card spend', amountMinor: totalSpend),
              const SizedBox(height: 12),
              for (final s in data.cards)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(child: Text(s.card.displayName, style: t.bodyMedium)),
                          Text(Money.format(data.cardSpend[s.card.id] ?? 0), style: t.bodyMedium),
                        ],
                      ),
                      const SizedBox(height: 4),
                      UsageBar(ratio: s.utilization, height: 6, semanticLabel: '${s.card.nickname} utilization'),
                      const SizedBox(height: 2),
                      Text('Utilization now ${s.utilizationPercent}% · Outstanding ${Money.format(s.outstandingMinor)}',
                          style: t.bodySmall),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        SectionCard(
          title: 'Card usage trend',
          child: TrendLineChart(
            values: data.cardTrend.map((m) => m.expenseMinor).toList(),
            labels: data.cardTrend.map((m) => Fmt.monthShort(m.month)).toList(),
            semanticSummary: 'Monthly credit card spending',
          ),
        ),
      ],
    );
  }
}
