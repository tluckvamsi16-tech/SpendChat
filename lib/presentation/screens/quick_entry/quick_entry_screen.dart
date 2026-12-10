import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/date_utils.dart';
import '../../../core/utils/money.dart';
import '../../../domain/entities/category.dart';
import '../../../domain/entities/misc_entities.dart';
import '../../../domain/entities/payment_method.dart';
import '../../../domain/entities/transaction_entry.dart';
import '../../../domain/entities/txn_type.dart';
import '../../../domain/services/quick_entry_parser.dart';
import '../../providers/controllers.dart';
import '../../providers/data_providers.dart';
import '../../widgets/common.dart';
import '../sms/sms_review_screen.dart';
import '../transactions/transaction_form_screen.dart';
import 'voice_sheet.dart';

/// Home: a WhatsApp-style conversation where "Fuel 1200" becomes a saved
/// expense. One compact reply per entry; tap to edit, long-press for more.
class QuickEntryScreen extends ConsumerStatefulWidget {
  const QuickEntryScreen({super.key});

  @override
  ConsumerState<QuickEntryScreen> createState() => _QuickEntryScreenState();
}

class _QuickEntryScreenState extends ConsumerState<QuickEntryScreen> {
  final _controller = TextEditingController();
  final _focus = FocusNode();
  bool _sending = false;

  static const _examples = ['Lunch 250', 'Fuel 1200', 'Salary 50000', 'Groceries 2200'];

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
      showSnack(result.error!);
    }
  }

  Future<void> _voice() async {
    _focus.unfocus();
    final text = await showVoiceSheet(context);
    if (text != null && text.isNotEmpty) await _submit(text: text, source: TxnSource.voice);
  }

  void _fill(String text) {
    _controller.text = text;
    _controller.selection = TextSelection.collapsed(offset: text.length);
    _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final feed = ref.watch(chatFeedProvider);
    final pending = ref.watch(pendingSmsProvider).maybeWhen(data: (l) => l.length, orElse: () => 0);
    final parser = ref.watch(quickParserProvider).maybeWhen(data: (p) => p, orElse: () => null);
    final hasText = _controller.text.trim().isNotEmpty;
    final preview = hasText ? parser?.parse(_controller.text) : null;
    final chat = context.chat;

    return Scaffold(
      appBar: AppBar(
        title: const Text('SpendChat'),
        actions: [
          IconButton(
            tooltip: 'Add manually',
            iconSize: 26,
            color: Theme.of(context).colorScheme.primary,
            icon: const Icon(Icons.edit_square),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const TransactionFormScreen()),
            ),
          ),
          PopupMenuButton<String>(
            tooltip: 'More options',
            icon: const Icon(Icons.more_vert),
            onSelected: (v) async {
              switch (v) {
                case 'sms':
                  await Navigator.of(context)
                      .push(MaterialPageRoute<void>(builder: (_) => const SmsReviewScreen()));
                case 'clear':
                  if (await confirmDialog(context,
                      title: 'Clear chat?',
                      message: 'Your transactions stay saved. Only the messages are removed.',
                      confirmLabel: 'Clear')) {
                    await ref.read(chatControllerProvider).clearHistory();
                  }
              }
            },
            itemBuilder: (_) => [
              if (ref.read(smsControllerProvider).isSupported)
                const PopupMenuItem(value: 'sms', child: Text('Detected from SMS')),
              const PopupMenuItem(value: 'clear', child: Text('Clear chat')),
            ],
          ),
        ],
      ),
      backgroundColor: chat.background,
      body: Column(
        children: [
          if (pending > 0) _SmsStrip(count: pending),
          Expanded(
            child: AsyncView(
              value: feed,
              builder: (items) => items.isEmpty ? _Welcome(onExample: _fill) : _ChatList(items: items),
            ),
          ),
          if (!hasText) _Suggestions(onPick: _fill),
          if (preview != null) _PreviewLine(entry: preview),
          _Composer(
            controller: _controller,
            focusNode: _focus,
            hasText: hasText,
            sending: _sending,
            onSend: () => _submit(),
            onMic: _voice,
          ),
        ],
      ),
    );
  }
}

// ----------------------------------------------------------------- pieces

class _SmsStrip extends StatelessWidget {
  const _SmsStrip({required this.count});
  final int count;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surface,
      child: InkWell(
        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const SmsReviewScreen())),
        child: Container(
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: scheme.outlineVariant, width: 0.6))),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: [
              Icon(Icons.sms_outlined, size: 20, color: scheme.primary),
              const SizedBox(width: 12),
              Expanded(
                child: Text('$count transaction${count == 1 ? '' : 's'} detected from SMS',
                    style: const TextStyle(fontWeight: FontWeight.w500)),
              ),
              Text('Review', style: TextStyle(color: scheme.primary, fontWeight: FontWeight.w600)),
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
    final chat = context.chat;
    final t = Theme.of(context).textTheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 32, 24, 16),
      children: [
        Center(
          child: Container(
            constraints: const BoxConstraints(maxWidth: 300),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: chat.incoming, borderRadius: BorderRadius.circular(12)),
            child: Column(
              children: [
                Text('Type what you spent', style: t.titleMedium, textAlign: TextAlign.center),
                const SizedBox(height: 6),
                Text(
                  'Write it like a message, for example "Lunch 250". The category, date and income or expense are worked out for you.',
                  style: t.bodyMedium?.copyWith(color: chat.meta),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 14),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final e in _QuickEntryScreenState._examples)
                      ActionChip(label: Text(e), onPressed: () => onExample(e)),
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

class _ChatList extends StatelessWidget {
  const _ChatList({required this.items});
  final List<ChatFeedItem> items;

  @override
  Widget build(BuildContext context) {
    final reversed = items.reversed.toList();
    return ListView.builder(
      reverse: true,
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      itemCount: reversed.length,
      itemBuilder: (context, i) {
        final item = reversed[i];
        final older = i + 1 < reversed.length ? reversed[i + 1] : null;
        final showDate = older == null || !older.message.createdAt.isSameDay(item.message.createdAt);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (showDate) _DateChip(date: item.message.createdAt),
            _OutgoingBubble(item: item),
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
    final chat = context.chat;
    return Center(
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 10),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(color: chat.chip, borderRadius: BorderRadius.circular(8)),
        child: Text(Fmt.relativeDay(date), style: TextStyle(fontSize: 12.5, color: chat.meta)),
      ),
    );
  }
}

/// Bubble shell with WhatsApp-like corners and the time in the corner.
class _Bubble extends StatelessWidget {
  const _Bubble({
    required this.outgoing,
    required this.child,
    required this.time,
    this.tick = false,
    this.onTap,
    this.onLongPress,
    this.semanticLabel,
  });

  final bool outgoing;
  final Widget child;
  final DateTime time;
  final bool tick;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final chat = context.chat;
    final radius = BorderRadius.only(
      topLeft: const Radius.circular(10),
      topRight: const Radius.circular(10),
      bottomLeft: Radius.circular(outgoing ? 10 : 2),
      bottomRight: Radius.circular(outgoing ? 2 : 10),
    );
    return Align(
      alignment: outgoing ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.78),
        child: Padding(
          padding: EdgeInsets.only(top: 3, bottom: outgoing ? 1 : 5, left: outgoing ? 48 : 0, right: outgoing ? 0 : 48),
          child: Semantics(
            label: semanticLabel,
            button: onTap != null,
            child: Material(
              color: outgoing ? chat.outgoing : chat.incoming,
              borderRadius: radius,
              child: InkWell(
                borderRadius: radius,
                onTap: onTap,
                onLongPress: onLongPress,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(10, 7, 8, 5),
                  // IntrinsicWidth: bubble hugs its content, text stays left,
                  // time sits bottom-right like WhatsApp.
                  child: IntrinsicWidth(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        child,
                        const SizedBox(height: 2),
                        Align(
                          alignment: Alignment.centerRight,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(Fmt.time(time), style: TextStyle(fontSize: 11, color: chat.meta)),
                              if (tick) ...[
                                const SizedBox(width: 3),
                                Icon(Icons.done_all_rounded, size: 15, color: chat.tick),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _OutgoingBubble extends StatelessWidget {
  const _OutgoingBubble({required this.item});
  final ChatFeedItem item;

  @override
  Widget build(BuildContext context) {
    final m = item.message;
    final saved = item.transaction != null && !m.isError;
    return _Bubble(
      outgoing: true,
      time: m.createdAt,
      tick: saved,
      semanticLabel: 'You${m.source == 'voice' ? ' said' : ' wrote'}: ${m.text}',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (m.source == 'voice') ...[
            Icon(Icons.mic_rounded, size: 16, color: context.chat.meta),
            const SizedBox(width: 4),
          ],
          Flexible(child: Text(m.text, style: const TextStyle(fontSize: 15.5))),
        ],
      ),
    );
  }
}

class _ReplyBubble extends ConsumerWidget {
  const _ReplyBubble({required this.item});
  final ChatFeedItem item;

  Future<void> _actions(BuildContext context, WidgetRef ref, TransactionEntry txn) async {
    final controller = ref.read(transactionControllerProvider);
    final removed = txn.deletedAt != null;
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!removed)
              ListTile(
                leading: const Icon(Icons.edit_outlined),
                title: const Text('Edit'),
                onTap: () => Navigator.pop(ctx, 'edit'),
              ),
            if (!removed)
              ListTile(
                leading: Icon(Icons.undo_rounded, color: Theme.of(ctx).colorScheme.error),
                title: Text('Undo entry', style: TextStyle(color: Theme.of(ctx).colorScheme.error)),
                onTap: () => Navigator.pop(ctx, 'undo'),
              ),
            if (removed)
              ListTile(
                leading: const Icon(Icons.restore_rounded),
                title: const Text('Restore'),
                onTap: () => Navigator.pop(ctx, 'restore'),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (!context.mounted) return;
    switch (choice) {
      case 'edit':
        await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => TransactionFormScreen(initial: txn)));
      case 'undo':
        await controller.delete(txn.id!);
        showSnack('Entry removed',
            action: SnackBarAction(label: 'Restore', onPressed: () => controller.undoDelete(txn.id!)));
      case 'restore':
        await controller.undoDelete(txn.id!);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final chat = context.chat;
    final f = context.finance;
    final txn = item.transaction;
    final m = item.message;
    final scheme = Theme.of(context).colorScheme;

    if (m.isError || txn == null) {
      return _Bubble(
        outgoing: false,
        time: m.createdAt,
        child: Text(
          m.isError ? 'No amount found. Try "Lunch 250".' : 'This entry is no longer available.',
          style: TextStyle(fontSize: 15, color: chat.meta),
        ),
      );
    }

    final removed = txn.deletedAt != null;
    final category = Categories.byKey(txn.categoryKey).label;
    String? cardName;
    if (txn.paymentMethod == PaymentMethod.creditCard && txn.cardId != null) {
      cardName = ref.watch(cardsProvider).maybeWhen(
            data: (cards) => cards.where((c) => c.id == txn.cardId).map((c) => c.nickname).firstOrNull,
            orElse: () => null,
          );
    }
    final details = [
      removed ? 'Removed' : '${txn.isIncome ? 'Income' : 'Expense'} saved',
      cardName ?? txn.paymentMethod.label,
      if (!txn.date.isSameDay(m.createdAt)) Fmt.relativeDay(txn.date),
    ].join(' · ');
    final amount = '${txn.isIncome ? '+' : ''}${Money.format(txn.amountMinor)}';

    return _Bubble(
      outgoing: false,
      time: m.createdAt,
      semanticLabel: '$amount, $category. $details. Tap to edit, long press for more options.',
      onTap: removed
          ? () => _actions(context, ref, txn)
          : () => Navigator.of(context)
              .push(MaterialPageRoute<void>(builder: (_) => TransactionFormScreen(initial: txn))),
      onLongPress: () => _actions(context, ref, txn),
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text.rich(
              TextSpan(children: [
                TextSpan(
                  text: amount,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: removed ? chat.meta : (txn.isIncome ? f.income : scheme.onSurface),
                    decoration: removed ? TextDecoration.lineThrough : null,
                  ),
                ),
                TextSpan(text: '  ·  $category', style: TextStyle(color: removed ? chat.meta : scheme.onSurface)),
              ]),
              style: const TextStyle(fontSize: 15.5),
            ),
            const SizedBox(height: 2),
            Text(details, style: TextStyle(fontSize: 12.5, color: chat.meta)),
          ],
        ),
      ),
    );
  }
}

class _Suggestions extends ConsumerWidget {
  const _Suggestions({required this.onPick});
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref
        .watch(frequentEntriesProvider)
        .maybeWhen<List<FrequentEntry>>(data: (l) => l, orElse: () => const []);
    if (list.isEmpty) return const SizedBox.shrink();
    final chat = context.chat;
    return SizedBox(
      height: 44,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        itemCount: list.length > 5 ? 5 : list.length,
        separatorBuilder: (_, _) => const SizedBox(width: 6),
        itemBuilder: (_, i) {
          final text = '${list[i].title} ${Money.editable(list[i].amountMinor)}';
          return Material(
            color: chat.chip,
            shape: const StadiumBorder(),
            child: InkWell(
              customBorder: const StadiumBorder(),
              onTap: () => onPick(text),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Center(child: Text(text, style: const TextStyle(fontSize: 13.5))),
              ),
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
    final chat = context.chat;
    final parts = [
      Money.format(entry.amountMinor),
      Categories.byKey(entry.categoryKey).label,
      entry.type.label,
      if (entry.dateWasExplicit) Fmt.relativeDay(entry.date),
      if (entry.paymentMethod != null) entry.paymentMethod!.label,
    ];
    return Semantics(
      liveRegion: true,
      label: 'Will save: ${parts.join(', ')}',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 2, 20, 2),
        child: Row(
          children: [
            Icon(Icons.auto_awesome_outlined, size: 14, color: chat.meta),
            const SizedBox(width: 6),
            Expanded(
              child: Text(parts.join(' · '),
                  style: TextStyle(fontSize: 12.5, color: chat.meta), overflow: TextOverflow.ellipsis),
            ),
          ],
        ),
      ),
    );
  }
}

/// WhatsApp-style composer: rounded field and one round button that is a
/// mic when empty and a send arrow when there's text.
class _Composer extends StatelessWidget {
  const _Composer({
    required this.controller,
    required this.focusNode,
    required this.hasText,
    required this.sending,
    required this.onSend,
    required this.onMic,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final bool hasText;
  final bool sending;
  final VoidCallback onSend;
  final VoidCallback onMic;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final chat = context.chat;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: Container(
                constraints: const BoxConstraints(minHeight: 48),
                decoration: BoxDecoration(color: chat.incoming, borderRadius: BorderRadius.circular(24)),
                padding: const EdgeInsets.symmetric(horizontal: 16),
                alignment: Alignment.centerLeft,
                child: TextField(
                  controller: controller,
                  focusNode: focusNode,
                  textInputAction: TextInputAction.send,
                  textCapitalization: TextCapitalization.sentences,
                  minLines: 1,
                  maxLines: 4,
                  style: const TextStyle(fontSize: 16),
                  onSubmitted: (_) => onSend(),
                  decoration: const InputDecoration(
                    hintText: 'Lunch 250',
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    filled: false,
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 6),
            SizedBox(
              width: 48,
              height: 48,
              child: Material(
                color: scheme.primary,
                shape: const CircleBorder(),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: sending ? null : (hasText ? onSend : onMic),
                  child: Tooltip(
                    message: hasText ? 'Save' : 'Voice entry',
                    child: Center(
                      child: sending
                          ? SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2, color: scheme.onPrimary),
                            )
                          : Icon(hasText ? Icons.send_rounded : Icons.mic_rounded, color: scheme.onPrimary, size: 24),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
