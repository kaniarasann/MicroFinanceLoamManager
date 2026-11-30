import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/theme/app_theme.dart';
import 'package:nordic_ledger/core/widgets/code_point_limit_formatter.dart';

TextEditingValue _v(String s) => TextEditingValue(
  text: s,
  selection: TextSelection.collapsed(offset: s.length),
);

void main() {
  group('CodePointLimitFormatter (Task 17b attempt 2)', () {
    const f = CodePointLimitFormatter(4);

    test('within the limit: unchanged', () {
      expect(f.formatEditUpdate(_v(''), _v('abcd')).text, 'abcd');
      // 2 × "கி" = 2 graphemes, 4 code points.
      expect(f.formatEditUpdate(_v(''), _v('கிகி')).text, 'கிகி');
    });

    test('over the limit: cut by code points, caret at the end', () {
      final out = f.formatEditUpdate(_v(''), _v('கிகிகி'));
      expect(out.text.runes.length, 4);
      expect(out.text, 'கிகி');
      expect(out.selection, TextSelection.collapsed(offset: out.text.length));
    });

    test('never splits a surrogate pair', () {
      // Each emoji is 1 code point but 2 UTF-16 units.
      final out = f.formatEditUpdate(_v(''), _v('😀😀😀😀😀'));
      expect(out.text, '😀😀😀😀');
      expect(out.text.length, 8);
    });
  });

  for (final w in <double>[400, 1024]) {
    testWidgets('every themed AlertDialog is at most '
        '${AppSizes.dialogMaxWidth} wide @$w', (WidgetTester tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(w, 800);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Builder(
            builder: (BuildContext context) => TextButton(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (BuildContext _) => AlertDialog(
                  title: const Text('Reverse payment?'),
                  content: Text('Long copy ' * 60),
                  actions: const <Widget>[Text('OK')],
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      final surface = tester.getRect(
        find
            .descendant(
              of: find.byType(AlertDialog),
              matching: find.byType(Material),
            )
            .first,
      );
      expect(surface.width, lessThanOrEqualTo(AppSizes.dialogMaxWidth));
      expect(surface.width, greaterThanOrEqualTo(AppSizes.dialogMinWidth));
    });
  }
}
