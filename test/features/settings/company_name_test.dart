import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/features/settings/presentation/widgets/company_name_dialog.dart';

import '../onboarding/onboarding_test_support.dart';
import 'settings_test_support.dart';

const Key _save = ValueKey<String>('company_name_save');
const Key _field = ValueKey<String>('company_name_field');

bool saveEnabled(WidgetTester tester) =>
    tester.widget<FilledButton>(find.byKey(_save)).onPressed != null;

void main() {
  for (final width in <double>[400, 1280]) {
    final label = width < 600 ? 'compact' : 'expanded';

    testWidgets('owner renames the company @$label', (
      WidgetTester tester,
    ) async {
      final h = await pumpSettingsApp(tester, openMore: true, width: width);
      await tapCompanySetting(tester, 'more_company_rename');
      expect(find.byType(CompanyNameDialog), findsOneWidget);

      // Unchanged (also after trimming): Save disabled.
      expect(saveEnabled(tester), isFalse);
      await tester.enterText(find.byKey(_field), '  A Co ');
      await tester.pump();
      expect(saveEnabled(tester), isFalse);

      // Too short: rejected with the validator message, nothing written.
      await tester.enterText(find.byKey(_field), 'A');
      await tester.pump();
      expect(saveEnabled(tester), isTrue);
      await tester.tap(find.byKey(_save));
      await settle(tester);
      expect(
        find.text('Company name must be at least 2 characters.'),
        findsOneWidget,
      );
      expect(find.byType(CompanyNameDialog), findsOneWidget);

      // 81 characters are cut to 80 by the field.
      await tester.enterText(find.byKey(_field), 'x' * 81);
      await tester.pump();
      expect(
        tester
            .widget<EditableText>(find.byType(EditableText).last)
            .controller
            .text
            .length,
        80,
      );

      await tester.enterText(find.byKey(_field), ' Sri Lakshmi Finance ');
      await tester.pump();
      await tester.tap(find.byKey(_save));
      await settle(tester);
      expect(find.byType(CompanyNameDialog), findsNothing);
      expect(find.text('Company renamed'), findsOneWidget);

      final company = await tester.runAsync(
        () => h.db.doc('companies/a').get(),
      );
      expect(company!.data()!['name'], 'Sri Lakshmi Finance');
      final activity = await tester.runAsync(
        () => h.db.collection('companies/a/activity').get(),
      );
      final entry = activity!.docs.single.data();
      expect(entry['type'], 'companySettingsChanged');
      expect(entry['changes'], <Object?>[
        <String, Object?>{
          'field': 'Company name',
          'before': 'A Co',
          'after': 'Sri Lakshmi Finance',
        },
      ]);
      // The header and the Settings row read the company doc.
      expect(find.text('Sri Lakshmi Finance'), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('cancel writes nothing', (WidgetTester tester) async {
    final h = await pumpSettingsApp(tester, openMore: true);
    await tapCompanySetting(tester, 'more_company_rename');
    await tester.enterText(find.byKey(_field), 'Other Co');
    await tester.tap(find.byKey(const ValueKey<String>('company_name_cancel')));
    await settle(tester);
    final company = await tester.runAsync(() => h.db.doc('companies/a').get());
    expect(company!.data()!['name'], 'A Co');
  });

  testWidgets('a collector has no Company name row', (
    WidgetTester tester,
  ) async {
    await pumpSettingsApp(tester, openMore: true, role: 'collector');
    expect(
      find.byKey(const ValueKey<String>('more_company_settings')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey<String>('more_switch_company')),
      findsOneWidget,
    );
  });

  testWidgets('the switcher shows the live company doc names', (
    WidgetTester tester,
  ) async {
    final h = await pumpSettingsApp(tester, openMore: true);
    await tester.runAsync(() async {
      // Another owner renamed "A Co"; this user's membership copy is stale.
      await h.db.doc('companies/a').update(<String, Object?>{
        'name': 'A Renamed',
      });
      await OnboardingFixtures.company(
        h.db,
        cid: 'b',
        name: 'B Live',
        owners: const <String>[kAshaUid],
      );
      await OnboardingFixtures.membership(
        h.db,
        uid: kAshaUid,
        cid: 'b',
        name: 'B Old',
        joinedAt: DateTime.utc(2026, 11, 2),
      );
    });
    await settle(tester);
    await tapSetting(tester, 'more_switch_company');
    final sheet = find.byKey(const ValueKey<String>('company_switcher'));
    expect(sheet, findsOneWidget);
    expect(
      find.descendant(of: sheet, matching: find.text('A Renamed')),
      findsOne,
    );
    expect(find.descendant(of: sheet, matching: find.text('B Live')), findsOne);
    expect(
      find.descendant(of: sheet, matching: find.text('A Co')),
      findsNothing,
    );
    expect(
      find.descendant(of: sheet, matching: find.text('B Old')),
      findsNothing,
    );
  });
}
