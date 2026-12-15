import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/features/contracts/presentation/widgets/borrower_card.dart';
import 'package:nordic_ledger/features/contracts/presentation/widgets/collection_day_picker.dart';

/// Every field error currently painted: `InputDecorator` error texts
/// (TextField, TextFormField, CurrencyField, DateField, dropdowns) plus the
/// custom error slots of [BorrowerCard] and [CollectionDayPicker].
List<String> visibleFieldErrors(WidgetTester tester) => <String>[
  for (final d in tester.widgetList<InputDecorator>(
    find.byType(InputDecorator, skipOffstage: false),
  ))
    if (d.decoration.errorText != null) d.decoration.errorText!,
  for (final b in tester.widgetList<BorrowerCard>(
    find.byType(BorrowerCard, skipOffstage: false),
  ))
    if (b.errorText != null) b.errorText!,
  for (final p in tester.widgetList<CollectionDayPicker>(
    find.byType(CollectionDayPicker, skipOffstage: false),
  ))
    if (p.errorText != null) p.errorText!,
  // Inline error lines keyed `..._error...` / `..._fix_fields` (row
  // errors, form-level banners).
  for (final e
      in find
          .byWidgetPredicate(
            (Widget w) =>
                w.key is ValueKey<String> &&
                _errorKey.hasMatch((w.key! as ValueKey<String>).value),
            skipOffstage: false,
          )
          .evaluate())
    'key:${(e.widget.key! as ValueKey<String>).value}',
];

final RegExp _errorKey = RegExp(
  r'(^|_)(error|fix_fields|duplicate|invalid|not_active)(_\d+)?$',
);

/// Pumps [frames] frames of [step] each (letting fake Firestore's real
/// async work run between them) and returns every field error painted in
/// any of them, de-duplicated, in order. The default covers 3 s, past the
/// repositories' 2 s server-ack grace.
Future<List<String>> errorsPaintedWhilePumping(
  WidgetTester tester, {
  int frames = 30,
  Duration step = const Duration(milliseconds: 100),
}) async {
  final seen = <String>{...visibleFieldErrors(tester)};
  for (var i = 0; i < frames; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    await tester.pump(step);
    seen.addAll(visibleFieldErrors(tester));
  }
  return seen.toList();
}
