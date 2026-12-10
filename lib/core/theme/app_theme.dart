import 'package:flutter/material.dart';

import '../../domain/entities/misc_entities.dart';
import 'app_colors.dart';

/// WhatsApp-inspired theme: white bars with hairline dividers, compact
/// list rows, round avatars, flat surfaces and one accent colour.
abstract final class AppTheme {
  static ThemeData light([AppAccent accent = AppAccent.blue]) {
    final scheme = ColorScheme.fromSeed(
      seedColor: accent.light,
      brightness: Brightness.light,
    ).copyWith(
      primary: accent.light,
      onPrimary: Colors.white,
      error: AppColors.danger,
      surface: AppColors.surface,
      onSurface: AppColors.text,
      onSurfaceVariant: const Color(0xFF6B7280),
      outlineVariant: const Color(0xFFE5E7EB),
    );
    return _build(scheme, AppColors.surface, FinanceColors.light, ChatColors.forAccent(accent.light, Brightness.light));
  }

  static ThemeData dark([AppAccent accent = AppAccent.blue]) {
    final scheme = ColorScheme.fromSeed(
      seedColor: accent.dark,
      brightness: Brightness.dark,
    ).copyWith(
      primary: accent.dark,
      onPrimary: const Color(0xFF0B1220),
      error: AppColors.dangerDark,
      surface: AppColors.surfaceDark,
      onSurface: AppColors.textDark,
      onSurfaceVariant: const Color(0xFF9CA3AF),
      outlineVariant: const Color(0xFF273244),
    );
    return _build(scheme, AppColors.surfaceDark, FinanceColors.dark, ChatColors.forAccent(accent.dark, Brightness.dark));
  }

  static ThemeData _build(ColorScheme scheme, Color background, FinanceColors finance, ChatColors chat) {
    final base = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: background,
      visualDensity: VisualDensity.standard,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      splashFactory: InkRipple.splashFactory,
    );
    final line = scheme.outlineVariant;
    final muted = scheme.onSurfaceVariant;
    final text = base.textTheme;

    return base.copyWith(
      extensions: [finance, chat],
      textTheme: text.copyWith(
        titleLarge: text.titleLarge?.copyWith(fontWeight: FontWeight.w600, letterSpacing: -0.2),
        titleMedium: text.titleMedium?.copyWith(fontWeight: FontWeight.w500),
        bodyMedium: text.bodyMedium?.copyWith(height: 1.35),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: background,
        foregroundColor: scheme.onSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        toolbarHeight: 60,
        titleSpacing: 16,
        shape: Border(bottom: BorderSide(color: line, width: 0.6)),
        iconTheme: IconThemeData(color: muted, size: 24),
        actionsIconTheme: IconThemeData(color: muted, size: 24),
        titleTextStyle: TextStyle(
          fontSize: 22,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.3,
          color: scheme.onSurface,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 70,
        backgroundColor: background,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        indicatorColor: scheme.primary.withValues(alpha: 0.14),
        indicatorShape: const StadiumBorder(),
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        iconTheme: WidgetStateProperty.resolveWith((states) => IconThemeData(
              size: 24,
              color: states.contains(WidgetState.selected) ? scheme.primary : muted,
            )),
        labelTextStyle: WidgetStateProperty.resolveWith((states) => TextStyle(
              fontSize: 12,
              fontWeight: states.contains(WidgetState.selected) ? FontWeight.w600 : FontWeight.w500,
              color: states.contains(WidgetState.selected) ? scheme.onSurface : muted,
            )),
      ),
      cardTheme: CardThemeData(
        color: scheme.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: line, width: 0.8),
        ),
      ),
      listTileTheme: ListTileThemeData(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16),
        minVerticalPadding: 10,
        iconColor: muted,
        titleTextStyle: TextStyle(fontSize: 16, fontWeight: FontWeight.w500, color: scheme.onSurface),
        subtitleTextStyle: TextStyle(fontSize: 13.5, color: muted),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surface,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: line)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: line)),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: scheme.primary, width: 1.4),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      ),
      chipTheme: base.chipTheme.copyWith(
        shape: const StadiumBorder(),
        side: BorderSide.none,
        backgroundColor: scheme.brightness == Brightness.light ? const Color(0xFFF1F3F5) : const Color(0xFF1F2937),
        selectedColor: scheme.primary.withValues(alpha: 0.14),
        labelStyle: TextStyle(fontSize: 13.5, color: scheme.onSurface),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        showCheckmark: false,
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: scheme.primary,
        foregroundColor: scheme.onPrimary,
        elevation: 2,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(64, 48),
          shape: const StadiumBorder(),
          textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(64, 48),
          shape: const StadiumBorder(),
          side: BorderSide(color: line),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(textStyle: const TextStyle(fontWeight: FontWeight.w600)),
      ),
      dividerTheme: DividerThemeData(color: line, space: 1, thickness: 0.6),
      snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: scheme.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    );
  }
}
