import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spendchat/core/theme/app_colors.dart';
import 'package:spendchat/core/theme/app_theme.dart';

// Present so `flutter create` doesn't generate its default counter-app test.
void main() {
  testWidgets('themes build with brand colours', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      home: const Scaffold(body: Text('SpendChat')),
    ));
    expect(find.text('SpendChat'), findsOneWidget);
    expect(AppTheme.light().colorScheme.primary, AppColors.primary);
    expect(AppTheme.light().extension<FinanceColors>(), isNotNull);
  });
}
