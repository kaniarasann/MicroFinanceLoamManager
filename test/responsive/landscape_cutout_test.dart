import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/routing/app_router.dart';
import 'package:nordic_ledger/core/theme/app_theme.dart';
import 'package:nordic_ledger/core/widgets/adaptive_scaffold.dart';
import 'package:nordic_ledger/features/borrowers/presentation/screens/borrowers_screen.dart';
import 'package:nordic_ledger/features/dashboard/presentation/screens/dashboard_screen.dart';

import 'sprint8_responsive_test.dart' show pumpShell;

/// Task 40, landscape camera cutout: with a 48dp side inset (the notch /
/// punch-hole of a phone in landscape) the shell keeps content clear of the
/// cutout while the scaffold / rail backgrounds still paint from x = 0 to
/// the far edge.
const double inset = 48;

const ValueKey<String> header = ValueKey<String>('company_header');

/// Landscape sizes: a compact window (bottom bar) and a phone in landscape
/// (expanded, short height: compact rail).
const Size compactLandscape = Size(560, 360);
const Size expandedLandscape = Size(915, 412);

/// Tablet landscape for the borrower list-detail. (The phone-landscape
/// 915x412 case is covered too, now that the list pane scrolls as one.)
const Size tabletLandscape = Size(1280, 800);

Future<void> pumpWithCutout(
  WidgetTester tester, {
  required String tab,
  required Size size,
  required bool left,
}) async {
  final padding = left
      ? const FakeViewPadding(left: inset)
      : const FakeViewPadding(right: inset);
  // Set before pumping; pumpShell's tearDown resets the whole view.
  tester.view.padding = padding;
  tester.view.viewPadding = padding;
  await pumpShell(
    tester,
    initial: AppRoutes.homeTab(tab),
    width: size.width,
    height: size.height,
  );
  // Sanity: the shell sees the inset.
  final ctx = tester.element(find.byType(AdaptiveScaffold));
  expect(
    left ? MediaQuery.paddingOf(ctx).left : MediaQuery.paddingOf(ctx).right,
    inset,
  );
}

/// The shell's own Scaffold (the first one under AdaptiveScaffold).
Finder shellScaffold() => find
    .descendant(
      of: find.byType(AdaptiveScaffold),
      matching: find.byType(Scaffold),
    )
    .first;

void expectScaffoldFillsWidth(WidgetTester tester, Size size) {
  final rect = tester.getRect(shellScaffold());
  expect(rect.left, 0);
  expect(rect.right, size.width);
  final scaffold = tester.widget<Scaffold>(shellScaffold());
  // Default background = the theme canvas token.
  expect(scaffold.backgroundColor, isNull);
  expect(AppTheme.light.scaffoldBackgroundColor, AppColors.background);
}

/// The coloured box that paints the rail surface into the cutout strip.
Finder railSurface() => find
    .ancestor(
      of: find.byType(NavigationRail),
      matching: find.byWidgetPredicate(
        (Widget w) => w is ColoredBox && w.color == AppColors.surface,
      ),
    )
    .first;

void main() {
  final cases = <String, (String, Size, Type)>{
    'dashboard compact': ('dashboard', compactLandscape, DashboardScreen),
    'dashboard expanded': ('dashboard', expandedLandscape, DashboardScreen),
    'borrowers list-detail expanded': (
      'borrowers',
      tabletLandscape,
      BorrowersScreen,
    ),
    'borrowers phone landscape': (
      'borrowers',
      expandedLandscape,
      BorrowersScreen,
    ),
  };

  for (final MapEntry(:key, value: (tab, size, screen)) in cases.entries) {
    final rail = size.width >= 600;

    testWidgets('$key: left cutout keeps content clear', (
      WidgetTester tester,
    ) async {
      await pumpWithCutout(tester, tab: tab, size: size, left: true);
      expect(tester.takeException(), isNull);
      expectScaffoldFillsWidth(tester, size);

      if (rail) {
        // Rail (and its icons) clear of the cutout; its surface fills x = 0.
        expect(
          tester.getTopLeft(find.byType(NavigationRail)).dx,
          greaterThanOrEqualTo(inset),
        );
        expect(tester.getTopLeft(railSurface()).dx, 0);
        // The app bar is not padded a second time by the consumed inset.
        final railRight = tester.getTopRight(find.byType(NavigationRail)).dx;
        expect(
          tester.getTopLeft(find.byKey(header)).dx,
          lessThan(railRight + inset),
        );
      } else {
        expect(find.byType(NavigationBar), findsOneWidget);
        expect(
          tester.getTopLeft(find.byKey(header)).dx,
          greaterThanOrEqualTo(inset),
        );
        // Bottom bar background still spans the full width.
        expect(tester.getTopLeft(find.byType(NavigationBar)).dx, 0);
      }
      expect(
        tester.getTopLeft(find.byType(screen)).dx,
        greaterThanOrEqualTo(inset),
      );
    });

    testWidgets('$key: right cutout keeps content clear', (
      WidgetTester tester,
    ) async {
      await pumpWithCutout(tester, tab: tab, size: size, left: false);
      expect(tester.takeException(), isNull);
      expectScaffoldFillsWidth(tester, size);

      if (rail) {
        // No left inset: rail sits at the edge as before.
        expect(tester.getTopLeft(find.byType(NavigationRail)).dx, 0);
        // The app bar background reaches the far edge ...
        expect(tester.getTopRight(find.byType(AppBar).first).dx, size.width);
      } else {
        expect(tester.getTopRight(find.byType(NavigationBar)).dx, size.width);
      }
      // ... while the content stops short of the cutout.
      expect(
        tester.getTopRight(find.byType(screen)).dx,
        lessThanOrEqualTo(size.width - inset),
      );
      expect(
        tester.getTopRight(find.byKey(header)).dx,
        lessThanOrEqualTo(size.width - inset),
      );
    });
  }

  testWidgets('borrowers at phone landscape survive 1.3x text', (
    WidgetTester tester,
  ) async {
    await pumpShell(
      tester,
      initial: AppRoutes.homeTab('borrowers'),
      width: expandedLandscape.width,
      height: expandedLandscape.height,
      textScale: 1.3,
    );
    expect(find.byType(BorrowersScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('portrait without insets is unchanged', (
    WidgetTester tester,
  ) async {
    await pumpShell(
      tester,
      initial: AppRoutes.homeTab('dashboard'),
      width: 400,
      height: 800,
    );
    expect(tester.takeException(), isNull);
    expect(tester.getTopLeft(find.byType(DashboardScreen)).dx, 16);
  });
}
