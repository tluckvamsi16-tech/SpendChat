import 'package:flutter/material.dart';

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

extension FinanceColorsX on BuildContext {
  FinanceColors get finance =>
      Theme.of(this).extension<FinanceColors>() ?? FinanceColors.light;
}

/// Colour for a utilisation / budget-usage ratio.
Color usageColor(BuildContext context, double ratio) {
  final f = context.finance;
  if (ratio >= 1) return f.expense;
  if (ratio >= 0.8) return f.warning;
  return Theme.of(context).colorScheme.primary;
}
