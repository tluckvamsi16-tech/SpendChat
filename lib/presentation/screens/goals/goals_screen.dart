import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/date_utils.dart';
import '../../../core/utils/money.dart';
import '../../../domain/entities/planning.dart';
import '../../providers/controllers.dart';
import '../../providers/data_providers.dart';
import '../../widgets/common.dart';

class GoalsScreen extends ConsumerWidget {
  const GoalsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final goals = ref.watch(goalsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Savings goals')),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add),
        label: const Text('New goal'),
        onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const GoalFormScreen())),
      ),
      body: AsyncView(
        value: goals,
        builder: (list) {
          if (list.isEmpty) {
            return const EmptyState(
              icon: Icons.savings_outlined,
              title: 'No savings goals',
              message: 'Emergency fund, vacation, new phone… set a target and track progress.',
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
            itemCount: list.length,
            separatorBuilder: (_, _) => const SizedBox(height: 12),
            itemBuilder: (_, i) => _GoalCard(goal: list[i]),
          );
        },
      ),
    );
  }
}

class _GoalCard extends ConsumerWidget {
  const _GoalCard({required this.goal});
  final SavingsGoal goal;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final g = goal;
    String? pace;
    if (g.targetDate != null && !g.isComplete) {
      final months = ((g.targetDate!.year - DateTime.now().year) * 12 + g.targetDate!.month - DateTime.now().month);
      pace = months > 0
          ? 'Save ${Money.format((g.remainingMinor / months).ceil())}/month to reach it by ${Fmt.date(g.targetDate!)}'
          : 'Target date ${Fmt.date(g.targetDate!)}';
    }
    return SectionCard(
      onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => GoalFormScreen(initial: g))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            Expanded(child: Text(g.name, style: t.titleMedium?.copyWith(fontWeight: FontWeight.w600))),
            if (g.isComplete)
              Chip(
                label: const Text('Completed'),
                avatar: Icon(Icons.check_circle, color: context.finance.success, size: 18),
                visualDensity: VisualDensity.compact,
              )
            else
              Text('${g.progressPercent}%', style: t.titleMedium),
          ]),
          const SizedBox(height: 12),
          LinearProgressIndicator(
            value: g.progress,
            minHeight: 10,
            borderRadius: BorderRadius.circular(10),
            color: context.finance.success,
            semanticsLabel: '${g.name} progress',
            semanticsValue: '${g.progressPercent} percent',
          ),
          const SizedBox(height: 8),
          Text('${Money.format(g.savedMinor)} of ${Money.format(g.targetMinor)}', style: t.bodyMedium),
          if (pace != null) Text(pace, style: t.bodySmall),
          const SizedBox(height: 8),
          Row(children: [
            OutlinedButton.icon(
              icon: const Icon(Icons.add),
              label: const Text('Add money'),
              onPressed: () async {
                final v = await amountDialog(context, title: 'Add to ${g.name}');
                if (v != null) await ref.read(planningControllerProvider).contributeToGoal(g.id!, v);
              },
            ),
            const SizedBox(width: 8),
            TextButton(
              onPressed: g.savedMinor == 0
                  ? null
                  : () async {
                      final v = await amountDialog(context, title: 'Withdraw from ${g.name}');
                      if (v != null) await ref.read(planningControllerProvider).contributeToGoal(g.id!, -v);
                    },
              child: const Text('Withdraw'),
            ),
          ]),
        ],
      ),
    );
  }
}

class GoalFormScreen extends ConsumerStatefulWidget {
  const GoalFormScreen({super.key, this.initial});
  final SavingsGoal? initial;

  @override
  ConsumerState<GoalFormScreen> createState() => _GoalFormScreenState();
}

class _GoalFormScreenState extends ConsumerState<GoalFormScreen> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.initial?.name ?? '');
  late final _target =
      TextEditingController(text: widget.initial == null ? '' : Money.editable(widget.initial!.targetMinor));
  late final _saved =
      TextEditingController(text: widget.initial == null ? '' : Money.editable(widget.initial!.savedMinor));
  late DateTime? _date = widget.initial?.targetDate;

  @override
  void dispose() {
    _name.dispose();
    _target.dispose();
    _saved.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final base = widget.initial ?? SavingsGoal(name: '', targetMinor: 1, createdAt: DateTime.now());
    final goal = base.copyWith(
      name: _name.text.trim(),
      targetMinor: Money.parse(_target.text),
      savedMinor: Money.parse(_saved.text) ?? 0,
      targetDate: _date,
      clearDate: _date == null,
    );
    final ok = await guarded(() async {
      await ref.read(planningControllerProvider).saveGoal(goal);
      return true;
    });
    if (ok == true && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.initial != null;
    return Scaffold(
      appBar: AppBar(
        title: Text(isEdit ? 'Edit goal' : 'New goal'),
        actions: [
          if (isEdit)
            IconButton(
              tooltip: 'Delete',
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                if (!await confirmDialog(context, title: 'Delete goal?', message: widget.initial!.name)) return;
                await ref.read(planningControllerProvider).deleteGoal(widget.initial!.id!);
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
              decoration: const InputDecoration(labelText: 'Goal name', hintText: 'e.g. Emergency fund'),
              textCapitalization: TextCapitalization.sentences,
              validator: (v) => (v?.trim().isEmpty ?? true) ? 'Enter a name' : null,
            ),
            const SizedBox(height: 16),
            MoneyField(controller: _target, label: 'Target amount'),
            const SizedBox(height: 16),
            MoneyField(controller: _saved, label: 'Already saved', required: false, allowZero: true),
            const SizedBox(height: 16),
            if (_date == null)
              OutlinedButton.icon(
                icon: const Icon(Icons.event_outlined),
                label: const Text('Add target date (optional)'),
                onPressed: () async {
                  final d = await showDatePicker(
                    context: context,
                    initialDate: DateTime.now().add(const Duration(days: 180)),
                    firstDate: DateTime.now(),
                    lastDate: DateTime(2100),
                  );
                  if (d != null) setState(() => _date = d);
                },
              )
            else
              Row(children: [
                Expanded(child: DateField(label: 'Target date', value: _date!, onChanged: (d) => setState(() => _date = d))),
                IconButton(tooltip: 'Remove date', icon: const Icon(Icons.close), onPressed: () => setState(() => _date = null)),
              ]),
            const SizedBox(height: 24),
            FilledButton(onPressed: _save, child: Text(isEdit ? 'Save changes' : 'Create goal')),
          ],
        ),
      ),
    );
  }
}
