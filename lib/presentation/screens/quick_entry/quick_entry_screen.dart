import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/date_utils.dart';
import '../../../core/utils/money.dart';
import '../../../domain/entities/category.dart';
import '../../../domain/entities/misc_entities.dart';
import '../../../domain/entities/payment_method.dart';
import '../../../domain/entities/txn_type.dart';
import '../../../domain/services/quick_entry_parser.dart';
import '../../providers/controllers.dart';
import '../../providers/core_providers.dart';
import '../../providers/data_providers.dart';
import '../../widgets/common.dart';
import '../sms/sms_review_screen.dart';
import '../transactions/transaction_form_screen.dart';
import 'voice_sheet.dart';

/// Home: WhatsApp-style chat where "Fuel 1200" becomes a saved expense.
class QuickEntryScreen extends ConsumerStatefulWidget {
  const QuickEntryScreen({super.key});

  @override
  ConsumerState<QuickEntryScreen> createState() => _QuickEntryScreenState();
}

class _QuickEntryScreenState extends ConsumerState<QuickEntryScreen> {
  final _controller = TextEditingController();
  final _focus = FocusNode();
  bool _sending = false;

  static const _examples = ['Lunch 250', 'Fuel 1200', 'Salary 50000', 'Groceries 2200', 'Movie 400'];

  @override
  void initState() {
    super.initState();
    _controller.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _submit({String? text, TxnSource source = TxnSource.chat}) async {
    final input = (text ?? _controller.text).trim();
    if (input.isEmpty || _sending) return;
    setState(() => _sending = true);
    final result = await ref.read(chatControllerProvider).submit(input, source: source);
    if (!mounted) return;
    setState(() => _sending = false);
    if (result.ok) {
      HapticFeedback.lightImpact();
      _controller.clear();
      if (result.warning != null) showSnack(result.warning!);
    } else if (result.error != null) {
      // The error bubble is in the chat; keep the text so it can be fixed.
      // SnackBars are also announced by screen readers.
      showSnack(result.error!);
    }
  }

  Future<void> _voice() async {
    _focus.unfocus();
    final text = await showVoiceSheet(context);
    if (text != null && text.isNotEmpty) await _submit(text: text, source: TxnSource.voice);
  }

  @override
  Widget build(BuildContext context) {
    final feed = ref.watch(chatFeedProvider);
    final pending = ref.watch(pendingSmsProvider).maybeWhen(data: (l) => l.length, orElse: () => 0);
    final parser = ref.watch(quickParserProvider).maybeWhen(data: (p) => p, orElse: () => null);
    final preview = _controller.text.trim().isEmpty ? null : parser?.parse(_controller.text);

    return Scaffold(
      appBar: AppBar(
        title: const Text('SpendChat'),
        actions: [
          IconButton(
            tooltip: 'Manual entry',
            icon: const Icon(Icons.edit_note),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const TransactionFormScreen()),
            ),
          ),
          PopupMenuButton<String>(
            tooltip: 'More',
            onSelected: (v) async {
              if (v == 'clear' &&
                  await confirmDialog(context,
                      title: 'Clear chat history?',
                      message: 'Transactions stay saved. Only the chat bubbles are removed.',
                      confirmLabel: 'Clear')) {
                await ref.read(chatControllerProvider).clearHistory();
              }
            },
            itemBuilder: (_) => const [PopupMenuItem(value: 'clear', child: Text('Clear chat history'))],
          ),
        ],
      ),
      body: Column(
        children: [
          if (pending > 0) _SmsBanner(count: pending),
          Expanded(
            child: AsyncView(
              value: feed,
              builder: (items) {
                if (items.isEmpty) {
                  return _Welcome(onExample: (e) {
                    _controller.text = e;
                    _focus.requestFocus();
                  });
                }
                return _ChatList(items: items);
              },
            ),
          ),
          _SuggestionRow(onPick: (text) {
            _controller.text = text;
            _controller.selection = TextSelection.collapsed(offset: text.length);
            _focus.requestFocus();
          }),
          if (preview != null) _PreviewLine(entry: preview),
          _InputBar(
            controller: _controller,
            focusNode: _focus,
            sending: _sending,
            onSend: () => _submit(),
            onMic: _voice,
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------- widgets

class _SmsBanner extends StatelessWidget {
  const _SmsBanner({required this.count});
  final int count;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.primaryContainer,
      child: InkWell(
        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const SmsReviewScreen())),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              Icon(Icons.sms_outlined, color: scheme.onPrimaryContainer),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  '$count detected transaction${count == 1 ? '' : 's'} to review',
                  style: TextStyle(color: scheme.onPrimaryContainer, fontWeight: FontWeight.w600),
                ),
              ),
              Icon(Icons.chevron_right, color: scheme.onPrimaryContainer),
            ],
          ),
        ),
      ),
    );
  }
}

class _Welcome extends StatelessWidget {
  const _Welcome({required this.onExample});
  final ValueChanged<String> onExample;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        const SizedBox(height: 24),
        Icon(Icons.chat_bubble_outline, size: 48, color: Theme.of(context).colorScheme.primary),
        const SizedBox(height: 16),
        Text('Record an expense in seconds', style: t.titleLarge, textAlign: TextAlign.center),
        const SizedBox(height: 8),
        Text(
          'Type what you spent and the amount. Category, date and income vs expense are detected automatically. '
          'Tap the mic to say it instead.',
          style: t.bodyMedium?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 24),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final e in _QuickEntryScreenState._examples)
              ActionChip(label: Text(e), onPressed: () => onExample(e)),
          ],
        ),
        const SizedBox(height: 24),
        Text(
          'Tips: "Uber 230 yesterday", "Paid 1200 for fuel by card", "Received salary 50000".',
          style: t.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}

class _ChatList extends ConsumerWidget {
  const _ChatList({required this.items});
  final List<ChatFeedItem> items;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Reverse list so the newest message sits above the input bar.
    final reversed = items.reversed.toList();
    return ListView.builder(
      reverse: true,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      itemCount: reversed.length,
      itemBuilder: (context, i) {
        final item = reversed[i];
        final older = i + 1 < reversed.length ? reversed[i + 1] : null;
        final showDate = older == null || !older.message.createdAt.isSameDay(item.message.createdAt);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (showDate) _DateChip(date: item.message.createdAt),
            _UserBubble(text: item.message.text, time: item.message.createdAt, voice: item.message.source == 'voice'),
            _ReplyBubble(item: item),
          ],
        );
      },
    );
  }
}

class _DateChip extends StatelessWidget {
  const _DateChip({required this.date});
  final DateTime date;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 12),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(Fmt.relativeDay(date), style: Theme.of(context).textTheme.labelSmall),
      ),
    );
  }
}

class _UserBubble extends StatelessWidget {
  const _UserBubble({required this.text, required this.time, required this.voice});
  final String text;
  final DateTime time;
  final bool voice;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Align(
      alignment: Alignment.centerRight,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.78),
        child: Container(
          margin: const EdgeInsets.only(top: 6, left: 48),
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
          decoration: BoxDecoration(
            color: scheme.primary,
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(16),
              topRight: Radius.circular(16),
              bottomLeft: Radius.circular(16),
              bottomRight: Radius.circular(4),
            ),
          ),
          child: Semantics(
            label: 'You${voice ? ' said' : ' wrote'}: $text',
            excludeSemantics: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(text, style: TextStyle(color: scheme.onPrimary, fontSize: 16)),
                const SizedBox(height: 2),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (voice) Icon(Icons.mic, size: 12, color: scheme.onPrimary.withValues(alpha: 0.8)),
                    if (voice) const SizedBox(width: 4),
                    Text(Fmt.time(time),
                        style: TextStyle(color: scheme.onPrimary.withValues(alpha: 0.8), fontSize: 11)),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ReplyBubble extends ConsumerWidget {
  const _ReplyBubble({required this.item});
  final ChatFeedItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final txn = item.transaction;
    final lines = <String>[];
    String headline;
    Color? headColor;

    if (item.message.isError || txn == null) {
      headline = '⚠️ Not saved';
      lines.add(txn == null && !item.message.isError
          ? 'This entry is no longer available.'
          : 'I couldn\'t find an amount. Try "Lunch 250" or "Salary 50000".');
      headColor = context.finance.warning;
    } else if (txn.deletedAt != null) {
      headline = 'Removed';
      lines.add('${Categories.byKey(txn.categoryKey).label} · ${Money.format(txn.amountMinor)}');
      headColor = scheme.onSurfaceVariant;
    } else {
      headline = '✅ ${txn.isIncome ? 'Income' : 'Expense'} Saved';
      lines.add('Category: ${Categories.byKey(txn.categoryKey).label}');
      lines.add('Amount: ${Money.format(txn.amountMinor)}');
      if (!txn.date.isSameDay(item.message.createdAt)) lines.add('Date: ${Fmt.relativeDay(txn.date)}');
      final card = txn.paymentMethod == PaymentMethod.creditCard && txn.cardId != null
          ? ref.watch(cardsProvider).maybeWhen(
              data: (cards) => cards.where((c) => c.id == txn.cardId).map((c) => c.nickname).firstOrNull,
              orElse: () => null)
          : null;
      lines.add('Paid via: ${txn.paymentMethod.label}${card == null ? '' : ' ($card)'}');
      headColor = txn.isIncome ? context.finance.income : null;
    }

    return Align(
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.82),
        child: Container(
          margin: const EdgeInsets.only(top: 6, bottom: 6, right: 48),
          padding: const EdgeInsets.fromLTRB(14, 10, 8, 4),
          decoration: BoxDecoration(
            color: scheme.surface,
            border: Border.all(color: scheme.outlineVariant),
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(4),
              topRight: Radius.circular(16),
              bottomLeft: Radius.circular(16),
              bottomRight: Radius.circular(16),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              MergeSemantics(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(headline, style: t.titleSmall?.copyWith(fontWeight: FontWeight.w600, color: headColor)),
                    const SizedBox(height: 4),
                    for (final l in lines) Text(l, style: t.bodyMedium),
                  ],
                ),
              ),
              if (txn != null)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (txn.deletedAt == null) ...[
                      TextButton(
                        onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                          builder: (_) => TransactionFormScreen(initial: txn),
                        )),
                        child: const Text('Edit'),
                      ),
                      TextButton(
                        onPressed: () async {
                          await ref.read(transactionControllerProvider).delete(txn.id!);
                          showSnack('Entry removed');
                        },
                        child: const Text('Undo'),
                      ),
                    ] else
                      TextButton(
                        onPressed: () => ref.read(transactionControllerProvider).undoDelete(txn.id!),
                        child: const Text('Restore'),
                      ),
                  ],
                )
              else
                const SizedBox(height: 6),
            ],
          ),
        ),
      ),
    );
  }
}

class _SuggestionRow extends ConsumerWidget {
  const _SuggestionRow({required this.onPick});
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(frequentEntriesProvider).maybeWhen<List<FrequentEntry>>(data: (l) => l, orElse: () => const []);
    if (list.isEmpty) return const SizedBox.shrink();
    return SizedBox(
      height: 48,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        itemCount: list.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (_, i) {
          final e = list[i];
          final text = '${e.title} ${Money.editable(e.amountMinor)}';
          return Center(
            child: ActionChip(
              avatar: Icon(categoryIcon(e.categoryKey), size: 16),
              label: Text(text),
              tooltip: 'Use "$text"',
              onPressed: () => onPick(text),
            ),
          );
        },
      ),
    );
  }
}

class _PreviewLine extends StatelessWidget {
  const _PreviewLine({required this.entry});
  final ParsedEntry entry;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final parts = [
      entry.type.label,
      Categories.byKey(entry.categoryKey).label,
      Money.format(entry.amountMinor),
      Fmt.relativeDay(entry.date),
      if (entry.paymentMethod != null) entry.paymentMethod!.label,
    ];
    return Semantics(
      liveRegion: true,
      label: 'Will save: ${parts.join(', ')}',
      excludeSemantics: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        color: scheme.surfaceContainerLow,
        child: Row(
          children: [
            Icon(categoryIcon(entry.categoryKey), size: 16, color: scheme.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                parts.join('  ·  '),
                style: Theme.of(context).textTheme.labelMedium,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InputBar extends StatelessWidget {
  const _InputBar({
    required this.controller,
    required this.focusNode,
    required this.sending,
    required this.onSend,
    required this.onMic,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final bool sending;
  final VoidCallback onSend;
  final VoidCallback onMic;

  @override
  Widget build(BuildContext context) {
    final hasText = controller.text.trim().isNotEmpty;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: controller,
                focusNode: focusNode,
                textInputAction: TextInputAction.send,
                textCapitalization: TextCapitalization.sentences,
                minLines: 1,
                maxLines: 3,
                onSubmitted: (_) => onSend(),
                decoration: InputDecoration(
                  hintText: 'e.g. Lunch 250',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(24)),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                    borderSide: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
                  ),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                ),
              ),
            ),
            const SizedBox(width: 6),
            IconButton.filledTonal(
              tooltip: 'Voice entry',
              onPressed: sending ? null : onMic,
              icon: const Icon(Icons.mic_none),
              iconSize: 24,
              constraints: const BoxConstraints.tightFor(width: 48, height: 48),
            ),
            const SizedBox(width: 4),
            IconButton.filled(
              tooltip: 'Save entry',
              onPressed: hasText && !sending ? onSend : null,
              icon: sending
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.send),
              constraints: const BoxConstraints.tightFor(width: 48, height: 48),
            ),
          ],
        ),
      ),
    );
  }
}
