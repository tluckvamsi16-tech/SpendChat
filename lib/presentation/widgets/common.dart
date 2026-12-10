import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/errors/app_exception.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/money.dart';
import '../../domain/entities/category.dart';
import '../../domain/entities/payment_method.dart';
import '../../domain/entities/txn_type.dart';

// ------------------------------------------------------------------ icons

IconData categoryIcon(String key) => switch (key) {
      Categories.food => Icons.restaurant_outlined,
      Categories.groceries => Icons.local_grocery_store_outlined,
      Categories.fuel => Icons.local_gas_station_outlined,
      Categories.transport => Icons.directions_car_outlined,
      Categories.rent => Icons.home_outlined,
      Categories.emi => Icons.event_repeat_outlined,
      Categories.utilities => Icons.bolt_outlined,
      Categories.shopping => Icons.shopping_bag_outlined,
      Categories.entertainment => Icons.movie_outlined,
      Categories.health => Icons.medical_services_outlined,
      Categories.education => Icons.school_outlined,
      Categories.travel => Icons.flight_outlined,
      Categories.creditCardBill => Icons.credit_score_outlined,
      Categories.salary => Icons.work_outline,
      Categories.freelance => Icons.laptop_mac_outlined,
      Categories.business => Icons.storefront_outlined,
      Categories.investment => Icons.trending_up,
      Categories.gifts => Icons.card_giftcard_outlined,
      _ => Icons.category_outlined,
    };

IconData paymentIcon(PaymentMethod m) => switch (m) {
      PaymentMethod.cash => Icons.payments_outlined,
      PaymentMethod.bank => Icons.account_balance_outlined,
      PaymentMethod.upi => Icons.qr_code_2,
      PaymentMethod.creditCard => Icons.credit_card,
      PaymentMethod.debitCard => Icons.credit_card_outlined,
    };

class CategoryAvatar extends StatelessWidget {
  const CategoryAvatar({super.key, required this.categoryKey, this.type, this.size = 40});

  final String categoryKey;
  final TxnType? type;
  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final income = (type ?? (Categories.isIncome(categoryKey) ? TxnType.income : TxnType.expense)) == TxnType.income;
    final fg = income ? context.finance.income : scheme.primary;
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: fg.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(size / 3.2),
        ),
        child: Icon(categoryIcon(categoryKey), color: fg, size: size * 0.5),
      ),
    );
  }
}

// ----------------------------------------------------------------- amounts

class AmountText extends StatelessWidget {
  const AmountText(this.amountMinor, {super.key, this.type, this.style, this.signed = true});

  final int amountMinor;
  final TxnType? type;
  final TextStyle? style;
  final bool signed;

  @override
  Widget build(BuildContext context) {
    final f = context.finance;
    final isIncome = type == TxnType.income;
    final color = type == null ? null : (isIncome ? f.income : Theme.of(context).colorScheme.onSurface);
    final prefix = signed && type != null ? (isIncome ? '+' : '−') : '';
    final text = '$prefix${Money.format(amountMinor)}';
    return Text(
      text,
      semanticsLabel: '${type == null ? '' : '${type!.label} '}${Money.format(amountMinor)}',
      style: (style ?? Theme.of(context).textTheme.titleMedium)?.copyWith(
        color: color,
        fontWeight: FontWeight.w600,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
  }
}

// ------------------------------------------------------------------ layout

class SectionCard extends StatelessWidget {
  const SectionCard({
    super.key,
    this.title,
    this.trailing,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(16),
  });

  final String? title;
  final Widget? trailing;
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final content = Padding(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title != null) ...[
            Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(title!, style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
                  ),
                ),
                if (trailing != null) trailing!,
                if (trailing == null && onTap != null) const Icon(Icons.chevron_right, size: 20),
              ],
            ),
            const SizedBox(height: 12),
          ],
          child,
        ],
      ),
    );
    return Card(
      clipBehavior: Clip.antiAlias,
      child: onTap == null ? content : InkWell(onTap: onTap, child: content),
    );
  }
}

class StatTile extends StatelessWidget {
  const StatTile({super.key, required this.label, required this.amountMinor, this.color});

  final String label;
  final int amountMinor;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: t.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              Money.format(amountMinor),
              style: t.titleMedium?.copyWith(fontWeight: FontWeight.w600, color: color),
            ),
          ),
        ],
      ),
    );
  }
}

class UsageBar extends StatelessWidget {
  const UsageBar({super.key, required this.ratio, this.semanticLabel, this.height = 8});

  final double ratio;
  final String? semanticLabel;
  final double height;

  @override
  Widget build(BuildContext context) {
    final clamped = ratio.isNaN ? 0.0 : ratio.clamp(0.0, 1.0);
    return Semantics(
      label: semanticLabel,
      value: '${(ratio * 100).round()} percent',
      child: ClipRRect(
        borderRadius: BorderRadius.circular(height),
        child: LinearProgressIndicator(
          value: clamped,
          minHeight: height,
          color: usageColor(context, ratio),
          backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
        ),
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.title, this.message, this.action});

  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 48, color: muted),
            const SizedBox(height: 16),
            Text(title, style: t.titleMedium, textAlign: TextAlign.center),
            if (message != null) ...[
              const SizedBox(height: 8),
              Text(message!, style: t.bodyMedium?.copyWith(color: muted), textAlign: TextAlign.center),
            ],
            if (action != null) ...[const SizedBox(height: 20), action!],
          ],
        ),
      ),
    );
  }
}

/// Standard loading / error / data switch for FutureProviders.
class AsyncView<T> extends StatelessWidget {
  const AsyncView({super.key, required this.value, required this.builder, this.onRetry});

  final AsyncValue<T> value;
  final Widget Function(T data) builder;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return value.when(
      skipLoadingOnRefresh: true,
      skipLoadingOnReload: true,
      data: builder,
      loading: () => const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator())),
      error: (e, _) => EmptyState(
        icon: Icons.error_outline,
        title: 'Could not load data',
        message: friendlyError(e),
        action: onRetry == null ? null : OutlinedButton(onPressed: onRetry, child: const Text('Retry')),
      ),
    );
  }
}

// ------------------------------------------------------------------- forms

class MoneyField extends StatelessWidget {
  const MoneyField({
    super.key,
    required this.controller,
    this.label = 'Amount',
    this.required = true,
    this.autofocus = false,
    this.allowZero = false,
    this.onChanged,
  });

  final TextEditingController controller;
  final String label;
  final bool required;
  final bool autofocus;
  final bool allowZero;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      autofocus: autofocus,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
      decoration: InputDecoration(labelText: label, prefixText: '${Money.symbol} '),
      onChanged: onChanged,
      validator: (v) {
        final text = v?.trim() ?? '';
        if (text.isEmpty) return required ? 'Enter an amount' : null;
        final minor = Money.parse(text);
        if (minor == null) return 'Enter a valid amount';
        if (!allowZero && minor <= 0) return 'Amount must be greater than zero';
        if (minor > Money.maxMinor) return 'Amount is too large';
        return null;
      },
    );
  }
}

/// Day-of-month picker (1-28 keeps every month valid; 29-31 are clamped).
class DayOfMonthField extends StatelessWidget {
  const DayOfMonthField({super.key, required this.label, required this.value, required this.onChanged});

  final String label;
  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<int>(
      initialValue: value,
      decoration: InputDecoration(labelText: label),
      items: [for (var d = 1; d <= 31; d++) DropdownMenuItem(value: d, child: Text('$d'))],
      onChanged: (v) {
        if (v != null) onChanged(v);
      },
    );
  }
}

class DateField extends StatelessWidget {
  const DateField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.firstDate,
    this.lastDate,
    this.formatter,
  });

  final String label;
  final DateTime value;
  final ValueChanged<DateTime> onChanged;
  final DateTime? firstDate;
  final DateTime? lastDate;
  final String Function(DateTime)? formatter;

  @override
  Widget build(BuildContext context) {
    final text = formatter?.call(value) ?? MaterialLocalizations.of(context).formatMediumDate(value);
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () async {
        final picked = await showDatePicker(
          context: context,
          initialDate: value,
          firstDate: firstDate ?? DateTime(2000),
          lastDate: lastDate ?? DateTime(2100),
        );
        if (picked != null) {
          onChanged(DateTime(picked.year, picked.month, picked.day, value.hour, value.minute));
        }
      },
      child: InputDecorator(
        decoration: InputDecoration(labelText: label, suffixIcon: const Icon(Icons.calendar_today_outlined, size: 20)),
        child: Text(text),
      ),
    );
  }
}

// ----------------------------------------------------------------- dialogs

Future<bool> confirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Delete',
  bool destructive = true,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        FilledButton(
          style: destructive ? FilledButton.styleFrom(backgroundColor: Theme.of(ctx).colorScheme.error) : null,
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return result ?? false;
}

/// Prompts for an amount. Returns minor units or null if cancelled.
Future<int?> amountDialog(BuildContext context, {required String title, int? initialMinor, String label = 'Amount'}) {
  final controller = TextEditingController(text: initialMinor == null ? '' : Money.editable(initialMinor));
  final formKey = GlobalKey<FormState>();
  return showDialog<int>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Form(key: formKey, child: MoneyField(controller: controller, label: label, autofocus: true)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        FilledButton(
          onPressed: () {
            if (formKey.currentState!.validate()) Navigator.pop(ctx, Money.parse(controller.text));
          },
          child: const Text('Save'),
        ),
      ],
    ),
  ).whenComplete(controller.dispose);
}

/// Global messenger so controllers and lifecycle code can show snackbars.
final scaffoldMessengerKey = GlobalKey<ScaffoldMessengerState>();
final navigatorKey = GlobalKey<NavigatorState>();

void showSnack(String message, {SnackBarAction? action, Duration duration = const Duration(seconds: 4)}) {
  final m = scaffoldMessengerKey.currentState;
  if (m == null) return;
  m
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message), action: action, duration: duration));
}

/// Runs [action] and shows a friendly snackbar if it throws.
Future<T?> guarded<T>(Future<T> Function() action) async {
  try {
    return await action();
  } catch (e) {
    showSnack(friendlyError(e));
    return null;
  }
}
