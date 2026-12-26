import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/theme/app_theme.dart';

/// Sprint 7 Task 16: every filled (navy) button renders a white label.
///
/// `AppTextStyles.labelLg` carries `textPrimary`; the theme's
/// `foregroundColor: onPrimary` must win over it for the label, the icon and
/// the `.icon` variant, or the label turns dark on navy (the old
/// "+ New loan" FAB bug).
void main() {
  Color? labelColor(WidgetTester tester, String text) {
    final rich = tester.widget<RichText>(
      find.descendant(of: find.text(text), matching: find.byType(RichText)),
    );
    return rich.text.style?.color;
  }

  Future<void> pump(WidgetTester tester, Widget child) => tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(body: Center(child: child)),
    ),
  );

  testWidgets('FilledButton label is onPrimary', (tester) async {
    await pump(
      tester,
      FilledButton(onPressed: () {}, child: const Text('Save')),
    );
    expect(labelColor(tester, 'Save'), AppColors.onPrimary);
  });

  testWidgets('FilledButton.icon label and icon are onPrimary', (tester) async {
    await pump(
      tester,
      FilledButton.icon(
        onPressed: () {},
        icon: const Icon(Icons.add),
        label: const Text('Add entry'),
      ),
    );
    expect(labelColor(tester, 'Add entry'), AppColors.onPrimary);
    final icon = tester.widget<IconTheme>(
      find
          .ancestor(
            of: find.byIcon(Icons.add),
            matching: find.byType(IconTheme),
          )
          .first,
    );
    expect(icon.data.color, AppColors.onPrimary);
  });

  test('labelLg is dark, so the theme foreground must override it', () {
    expect(AppTextStyles.labelLg.color, isNot(AppColors.onPrimary));
    final fg = AppTheme.light.filledButtonTheme.style?.foregroundColor?.resolve(
      <WidgetState>{},
    );
    expect(fg, AppColors.onPrimary);
  });
}
