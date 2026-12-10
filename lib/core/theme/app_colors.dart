import 'package:flutter/material.dart';

import '../../domain/entities/misc_entities.dart';

/// Brand palette from the product spec.
abstract final class AppColors {
  static const primary = Color(0xFF2563EB);
  static const success = Color(0xFF16A34A);
  static const warning = Color(0xFFD97706);
  static const danger = Color(0xFFDC2626);
  static const background = Color(0xFFF8FAFC);
  static const surface = Color(0xFFFFFFFF);
  static const text = Color(0xFF111827);

  // Dark theme counterparts (lightened for contrast on dark surfaces).
  static const primaryDark = Color(0xFF60A5FA);
  static const successDark = Color(0xFF4ADE80);
  static const warningDark = Color(0xFFFBBF24);
  static const dangerDark = Color(0xFFF87171);
  static const backgroundDark = Color(0xFF0B1220);
  static const surfaceDark = Color(0xFF111827);
  static const textDark = Color(0xFFF3F4F6);

  /// Muted, colour-blind friendly palette for charts.
  static const chart = <Color>[
    Color(0xFF2563EB),
    Color(0xFF16A34A),
    Color(0xFFD97706),
    Color(0xFF7C3AED),
    Color(0xFF0891B2),
    Color(0xFFDB2777),
    Color(0xFF65A30D),
    Color(0xFF64748B),
  ];
}

/// Light / dark accent pairs for each selectable theme colour.
extension AppAccentColors on AppAccent {
  Color get light => switch (this) {
        AppAccent.blue => const Color(0xFF2563EB),
        AppAccent.green => const Color(0xFF059669),
        AppAccent.teal => const Color(0xFF0D9488),
        AppAccent.purple => const Color(0xFF7C3AED),
        AppAccent.orange => const Color(0xFFEA580C),
        AppAccent.rose => const Color(0xFFE11D48),
        AppAccent.graphite => const Color(0xFF374151),
      };

  Color get dark => switch (this) {
        AppAccent.blue => const Color(0xFF60A5FA),
        AppAccent.green => const Color(0xFF34D399),
        AppAccent.teal => const Color(0xFF2DD4BF),
        AppAccent.purple => const Color(0xFFA78BFA),
        AppAccent.orange => const Color(0xFFFB923C),
        AppAccent.rose => const Color(0xFFFB7185),
        AppAccent.graphite => const Color(0xFFD1D5DB),
      };
}

/// Semantic colours not covered by [ColorScheme].
@immutable
class FinanceColors extends ThemeExtension<FinanceColors> {
  const FinanceColors({
    required this.income,
    required this.expense,
    required this.warning,
    required this.success,
  });

  final Color income;
  final Color expense;
  final Color warning;
  final Color success;

  static const light = FinanceColors(
    income: AppColors.success,
    expense: AppColors.danger,
    warning: AppColors.warning,
    success: AppColors.success,
  );

  static const dark = FinanceColors(
    income: AppColors.successDark,
    expense: AppColors.dangerDark,
    warning: AppColors.warningDark,
    success: AppColors.successDark,
  );

  @override
  FinanceColors copyWith({Color? income, Color? expense, Color? warning, Color? success}) =>
      FinanceColors(
        income: income ?? this.income,
        expense: expense ?? this.expense,
        warning: warning ?? this.warning,
        success: success ?? this.success,
      );

  @override
  FinanceColors lerp(ThemeExtension<FinanceColors>? other, double t) {
    if (other is! FinanceColors) return this;
    return FinanceColors(
      income: Color.lerp(income, other.income, t)!,
      expense: Color.lerp(expense, other.expense, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      success: Color.lerp(success, other.success, t)!,
    );
  }
}

/// WhatsApp-style chat surfaces.
@immutable
class ChatColors extends ThemeExtension<ChatColors> {
  const ChatColors({
    required this.background,
    required this.outgoing,
    required this.incoming,
    required this.meta,
    required this.tick,
    required this.chip,
  });

  final Color background;
  final Color outgoing;
  final Color incoming;
  final Color meta;
  final Color tick;
  final Color chip;

  /// Outgoing bubbles and ticks follow the chosen accent colour.
  factory ChatColors.forAccent(Color accent, Brightness brightness) {
    final base = brightness == Brightness.light ? light : dark;
    final bubble = brightness == Brightness.light
        ? Color.alphaBlend(accent.withValues(alpha: 0.16), Colors.white)
        : Color.alphaBlend(accent.withValues(alpha: 0.32), const Color(0xFF111827));
    return base.copyWith(outgoing: bubble, tick: accent);
  }

  static const light = ChatColors(
    background: Color(0xFFEFF2F6),
    outgoing: Color(0xFFDBE7FE),
    incoming: Color(0xFFFFFFFF),
    meta: Color(0xFF6B7280),
    tick: AppColors.primary,
    chip: Color(0xFFFFFFFF),
  );

  static const dark = ChatColors(
    background: Color(0xFF0B1220),
    outgoing: Color(0xFF1E3A8A),
    incoming: Color(0xFF1F2937),
    meta: Color(0xFF9CA3AF),
    tick: AppColors.primaryDark,
    chip: Color(0xFF1F2937),
  );

  @override
  ChatColors copyWith({Color? background, Color? outgoing, Color? incoming, Color? meta, Color? tick, Color? chip}) =>
      ChatColors(
        background: background ?? this.background,
        outgoing: outgoing ?? this.outgoing,
        incoming: incoming ?? this.incoming,
        meta: meta ?? this.meta,
        tick: tick ?? this.tick,
        chip: chip ?? this.chip,
      );

  @override
  ChatColors lerp(ThemeExtension<ChatColors>? other, double t) {
    if (other is! ChatColors) return this;
    return ChatColors(
      background: Color.lerp(background, other.background, t)!,
      outgoing: Color.lerp(outgoing, other.outgoing, t)!,
      incoming: Color.lerp(incoming, other.incoming, t)!,
      meta: Color.lerp(meta, other.meta, t)!,
      tick: Color.lerp(tick, other.tick, t)!,
      chip: Color.lerp(chip, other.chip, t)!,
    );
  }
}

extension FinanceColorsX on BuildContext {
  FinanceColors get finance =>
      Theme.of(this).extension<FinanceColors>() ?? FinanceColors.light;
  ChatColors get chat => Theme.of(this).extension<ChatColors>() ?? ChatColors.light;
}

/// Colour for a utilisation / budget-usage ratio.
Color usageColor(BuildContext context, double ratio) {
  final f = context.finance;
  if (ratio >= 1) return f.expense;
  if (ratio >= 0.8) return f.warning;
  return Theme.of(context).colorScheme.primary;
}
