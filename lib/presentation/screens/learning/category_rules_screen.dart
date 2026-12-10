import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/entities/category.dart';
import '../../../domain/entities/misc_entities.dart';
import '../../../domain/services/category_matcher.dart';
import '../../providers/controllers.dart';
import '../../providers/data_providers.dart';
import '../../widgets/common.dart';

/// Shows what SpendChat has learned locally (e.g. "swiggy" -> Food).
class CategoryRulesScreen extends ConsumerWidget {
  const CategoryRulesScreen({super.key});

  Future<void> _edit(BuildContext context, WidgetRef ref, {MerchantRule? rule}) async {
    final result = await showDialog<(String, String)>(
      context: context,
      builder: (_) => _RuleDialog(rule: rule),
    );
    if (result == null) return;
    await guarded(() => ref.read(planningControllerProvider).learnRule(result.$1, result.$2));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rules = ref.watch(rulesProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Learned categories')),
      floatingActionButton: FloatingActionButton(
        tooltip: 'Add rule',
        onPressed: () => _edit(context, ref),
        child: const Icon(Icons.add),
      ),
      body: AsyncView(
        value: rules,
        builder: (list) {
          if (list.isEmpty) {
            return const EmptyState(
              icon: Icons.auto_fix_high_outlined,
              title: 'Nothing learned yet',
              message: 'As you save and correct entries, SpendChat remembers merchants '
                  '(Swiggy → Food, Uber → Transport) right on your device.',
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.only(bottom: 96),
            itemCount: list.length,
            separatorBuilder: (_, _) => const Divider(indent: 72),
            itemBuilder: (_, i) {
              final r = list[i];
              return ListTile(
                leading: CategoryAvatar(categoryKey: r.categoryKey),
                title: Text(r.keyword),
                subtitle: Text('${Categories.byKey(r.categoryKey).label} · used ${r.hits}×'),
                onTap: () => _edit(context, ref, rule: r),
                trailing: IconButton(
                  tooltip: 'Forget',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => ref.read(planningControllerProvider).deleteRule(r.id!),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _RuleDialog extends StatefulWidget {
  const _RuleDialog({this.rule});
  final MerchantRule? rule;

  @override
  State<_RuleDialog> createState() => _RuleDialogState();
}

class _RuleDialogState extends State<_RuleDialog> {
  late final _keyword = TextEditingController(text: widget.rule?.keyword ?? '');
  late String _category = widget.rule?.categoryKey ?? Categories.food;

  @override
  void dispose() {
    _keyword.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.rule == null ? 'New rule' : 'Edit rule'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _keyword,
            enabled: widget.rule == null,
            decoration: const InputDecoration(labelText: 'Keyword or merchant', hintText: 'e.g. swiggy'),
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            initialValue: _category,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Category'),
            items: [
              for (final c in Categories.all)
                DropdownMenuItem(
                  value: c.key,
                  child: Text('${c.label}${c.type.name == 'income' ? ' (income)' : ''}'),
                ),
            ],
            onChanged: (v) => setState(() => _category = v ?? _category),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          onPressed: () {
            final kw = CategoryMatcher.normalize(_keyword.text);
            if (kw.length < 3) return;
            Navigator.pop(context, (kw, _category));
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}
