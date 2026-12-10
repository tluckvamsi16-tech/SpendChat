import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/money.dart';

/// Simple, flat charts. Each chart carries a Semantics summary so screen
/// reader users get the same information.

double _niceMax(Iterable<double> values) {
  final m = values.fold<double>(0, math.max);
  if (m <= 0) return 1;
  final magnitude = math.pow(10, (math.log(m) / math.ln10).floor()).toDouble();
  const steps = <double>[1, 2, 2.5, 5, 10];
  for (final s in steps) {
    if (m <= s * magnitude) return s * magnitude;
  }
  return 10 * magnitude;
}

Widget _axisLabel(BuildContext context, String text) => Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Text(text, style: Theme.of(context).textTheme.labelSmall),
    );

/// Single-series bar chart (e.g. daily spending).
class SimpleBarChart extends StatelessWidget {
  const SimpleBarChart({
    super.key,
    required this.values,
    required this.labels,
    required this.semanticSummary,
    this.color,
    this.labelEvery = 1,
    this.height = 180,
  });

  final List<int> values;
  final List<String> labels;
  final String semanticSummary;
  final Color? color;
  final int labelEvery;
  final double height;

  @override
  Widget build(BuildContext context) {
    final c = color ?? Theme.of(context).colorScheme.primary;
    final maxY = _niceMax(values.map((v) => v / 100));
    final width = values.length > 20 ? 5.0 : 14.0;
    return Semantics(
      label: semanticSummary,
      child: ExcludeSemantics(
        child: SizedBox(
          height: height,
          child: BarChart(
            BarChartData(
              maxY: maxY,
              alignment: BarChartAlignment.spaceAround,
              borderData: FlBorderData(show: false),
              gridData: FlGridData(
                show: true,
                drawVerticalLine: false,
                horizontalInterval: maxY / 4,
                getDrawingHorizontalLine: (_) =>
                    FlLine(color: Theme.of(context).colorScheme.outlineVariant, strokeWidth: 0.6),
              ),
              titlesData: FlTitlesData(
                topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                leftTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 44,
                    interval: maxY / 4,
                    getTitlesWidget: (v, meta) => Text(
                      Money.compact((v * 100).round()),
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                  ),
                ),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 24,
                    getTitlesWidget: (v, meta) {
                      final i = v.toInt();
                      if (i < 0 || i >= labels.length || i % labelEvery != 0) return const SizedBox.shrink();
                      return _axisLabel(context, labels[i]);
                    },
                  ),
                ),
              ),
              barTouchData: BarTouchData(
                touchTooltipData: BarTouchTooltipData(
                  getTooltipColor: (_) => Theme.of(context).colorScheme.inverseSurface,
                  getTooltipItem: (group, groupIndex, rod, rodIndex) => BarTooltipItem(
                    '${labels[group.x]}\n${Money.format(values[group.x])}',
                    TextStyle(color: Theme.of(context).colorScheme.onInverseSurface, fontSize: 12),
                  ),
                ),
              ),
              barGroups: [
                for (var i = 0; i < values.length; i++)
                  BarChartGroupData(x: i, barRods: [
                    BarChartRodData(
                      toY: values[i] / 100,
                      color: c,
                      width: width,
                      borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
                    ),
                  ]),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Income vs expense grouped bars per month.
class IncomeExpenseChart extends StatelessWidget {
  const IncomeExpenseChart({
    super.key,
    required this.income,
    required this.expense,
    required this.labels,
    required this.semanticSummary,
    this.height = 200,
  });

  final List<int> income;
  final List<int> expense;
  final List<String> labels;
  final String semanticSummary;
  final double height;

  @override
  Widget build(BuildContext context) {
    final f = context.finance;
    final maxY = _niceMax([...income, ...expense].map((v) => v / 100));
    final rodWidth = labels.length > 8 ? 6.0 : 10.0;
    return Semantics(
      label: semanticSummary,
      child: ExcludeSemantics(
        child: Column(
          children: [
            SizedBox(
              height: height,
              child: BarChart(
                BarChartData(
                  maxY: maxY,
                  borderData: FlBorderData(show: false),
                  gridData: FlGridData(
                    show: true,
                    drawVerticalLine: false,
                    horizontalInterval: maxY / 4,
                    getDrawingHorizontalLine: (_) =>
                        FlLine(color: Theme.of(context).colorScheme.outlineVariant, strokeWidth: 0.6),
                  ),
                  titlesData: FlTitlesData(
                    topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                    rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 44,
                        interval: maxY / 4,
                        getTitlesWidget: (v, meta) =>
                            Text(Money.compact((v * 100).round()), style: Theme.of(context).textTheme.labelSmall),
                      ),
                    ),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 24,
                        getTitlesWidget: (v, meta) {
                          final i = v.toInt();
                          if (i < 0 || i >= labels.length) return const SizedBox.shrink();
                          return _axisLabel(context, labels[i]);
                        },
                      ),
                    ),
                  ),
                  barTouchData: BarTouchData(
                    touchTooltipData: BarTouchTooltipData(
                      getTooltipColor: (_) => Theme.of(context).colorScheme.inverseSurface,
                      getTooltipItem: (group, groupIndex, rod, rodIndex) => BarTooltipItem(
                        '${rodIndex == 0 ? 'Income' : 'Expense'}\n${Money.format(rodIndex == 0 ? income[group.x] : expense[group.x])}',
                        TextStyle(color: Theme.of(context).colorScheme.onInverseSurface, fontSize: 12),
                      ),
                    ),
                  ),
                  barGroups: [
                    for (var i = 0; i < labels.length; i++)
                      BarChartGroupData(x: i, barsSpace: 3, barRods: [
                        BarChartRodData(toY: income[i] / 100, color: f.income, width: rodWidth,
                            borderRadius: const BorderRadius.vertical(top: Radius.circular(3))),
                        BarChartRodData(toY: expense[i] / 100, color: f.expense, width: rodWidth,
                            borderRadius: const BorderRadius.vertical(top: Radius.circular(3))),
                      ]),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _LegendDot(color: f.income, label: 'Income'),
                const SizedBox(width: 16),
                _LegendDot(color: f.expense, label: 'Expense'),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Line trend (e.g. credit card usage over months).
class TrendLineChart extends StatelessWidget {
  const TrendLineChart({
    super.key,
    required this.values,
    required this.labels,
    required this.semanticSummary,
    this.color,
    this.height = 160,
  });

  final List<int> values;
  final List<String> labels;
  final String semanticSummary;
  final Color? color;
  final double height;

  @override
  Widget build(BuildContext context) {
    final c = color ?? Theme.of(context).colorScheme.primary;
    final maxY = _niceMax(values.map((v) => v / 100));
    return Semantics(
      label: semanticSummary,
      child: ExcludeSemantics(
        child: SizedBox(
          height: height,
          child: LineChart(
            LineChartData(
              minY: 0,
              maxY: maxY,
              borderData: FlBorderData(show: false),
              gridData: FlGridData(
                show: true,
                drawVerticalLine: false,
                horizontalInterval: maxY / 4,
                getDrawingHorizontalLine: (_) =>
                    FlLine(color: Theme.of(context).colorScheme.outlineVariant, strokeWidth: 0.6),
              ),
              titlesData: FlTitlesData(
                topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                leftTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 44,
                    interval: maxY / 4,
                    getTitlesWidget: (v, meta) =>
                        Text(Money.compact((v * 100).round()), style: Theme.of(context).textTheme.labelSmall),
                  ),
                ),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    interval: 1,
                    reservedSize: 24,
                    getTitlesWidget: (v, meta) {
                      final i = v.toInt();
                      if (v != i.toDouble() || i < 0 || i >= labels.length) return const SizedBox.shrink();
                      return _axisLabel(context, labels[i]);
                    },
                  ),
                ),
              ),
              lineTouchData: LineTouchData(
                touchTooltipData: LineTouchTooltipData(
                  getTooltipColor: (_) => Theme.of(context).colorScheme.inverseSurface,
                  getTooltipItems: (spots) => spots
                      .map((s) => LineTooltipItem(
                            '${labels[s.x.toInt()]}\n${Money.format(values[s.x.toInt()])}',
                            TextStyle(color: Theme.of(context).colorScheme.onInverseSurface, fontSize: 12),
                          ))
                      .toList(),
                ),
              ),
              lineBarsData: [
                LineChartBarData(
                  spots: [for (var i = 0; i < values.length; i++) FlSpot(i.toDouble(), values[i] / 100)],
                  isCurved: false,
                  color: c,
                  barWidth: 2.5,
                  dotData: const FlDotData(show: true),
                  belowBarData: BarAreaData(show: true, color: c.withValues(alpha: 0.08)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class DonutSlice {
  const DonutSlice({required this.label, required this.valueMinor, required this.color});
  final String label;
  final int valueMinor;
  final Color color;
}

/// Category breakdown donut with the total in the middle.
class CategoryDonut extends StatelessWidget {
  const CategoryDonut({super.key, required this.slices, required this.centerLabel, this.size = 180});

  final List<DonutSlice> slices;
  final String centerLabel;
  final double size;

  @override
  Widget build(BuildContext context) {
    final total = slices.fold<int>(0, (s, e) => s + e.valueMinor);
    final summary = slices.map((s) => '${s.label} ${Money.format(s.valueMinor)}').join(', ');
    return Semantics(
      label: 'Breakdown: $summary',
      child: ExcludeSemantics(
        child: SizedBox(
          height: size,
          child: Stack(
            alignment: Alignment.center,
            children: [
              PieChart(
                PieChartData(
                  sectionsSpace: 2,
                  centerSpaceRadius: size * 0.32,
                  startDegreeOffset: -90,
                  sections: [
                    for (final s in slices)
                      PieChartSectionData(
                        value: total == 0 ? 1 : s.valueMinor.toDouble(),
                        color: s.color,
                        radius: size * 0.16,
                        showTitle: false,
                      ),
                  ],
                ),
              ),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(centerLabel, style: Theme.of(context).textTheme.labelMedium),
                  Text(Money.compact(total),
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(width: 10, height: 10, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
          const SizedBox(width: 6),
          Text(label, style: Theme.of(context).textTheme.labelMedium),
        ],
      );
}

Color chartColor(int index) => AppColors.chart[index % AppColors.chart.length];
