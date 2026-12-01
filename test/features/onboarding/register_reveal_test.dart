import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:nordic_ledger/core/routing/app_router.dart';
import 'package:nordic_ledger/core/theme/app_theme.dart';
import 'package:nordic_ledger/core/widgets/form_reveal.dart';
import 'package:nordic_ledger/features/auth/application/session_controller.dart';
import 'package:nordic_ledger/features/onboarding/presentation/screens/register_company_screen.dart';

import '../auth/auth_fakes.dart';

/// Register company on a short tablet window, where the mobile field sits
/// below the fold (device finding 2026-12-01).
Future<void> pumpRegister(WidgetTester tester) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(1200, 560);
  addTearDown(tester.view.reset);
  final h = AuthHarness(signedIn: kAsha);
  final router = GoRouter(
    initialLocation: AppRoutes.onboardingRegister,
    routes: <RouteBase>[
      GoRoute(
        path: AppRoutes.onboardingRegister,
        builder: (_, _) => const RegisterCompanyScreen(),
      ),
      GoRoute(
        path: AppRoutes.home,
        builder: (_, _) => const Scaffold(body: Text('HOME')),
      ),
    ],
  );
  addTearDown(router.dispose);
  final container = h.container()..listen(sessionControllerProvider, (_, _) {});
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(theme: AppTheme.light, routerConfig: router),
    ),
  );
  await tester.pump();
  await tester.pump();
}

EditableText input(WidgetTester tester, String key) =>
    tester.widget<EditableText>(
      find.descendant(
        of: find.byKey(ValueKey<String>(key)),
        matching: find.byType(EditableText),
      ),
    );

bool onScreen(WidgetTester tester, String key) {
  final rect = tester.getRect(find.byKey(ValueKey<String>(key)));
  final size = tester.view.physicalSize / tester.view.devicePixelRatio;
  return rect.top >= 0 && rect.bottom <= size.height;
}

Future<void> submit(WidgetTester tester) async {
  await tester.ensureVisible(
    find.byKey(const ValueKey<String>('register_submit')),
  );
  await tester.tap(find.byKey(const ValueKey<String>('register_submit')));
  await tester.pump();
  await tester.pump();
  await tester.pump(formRevealDuration);
  await tester.pump();
}

void main() {
  testWidgets('submit scrolls to and focuses the off-screen mobile error', (
    WidgetTester tester,
  ) async {
    await pumpRegister(tester);
    await tester.enterText(
      find.byKey(const ValueKey<String>('register_name')),
      'Sri Lakshmi Finance',
    );
    await submit(tester);
    expect(find.text('Enter a mobile number.'), findsOneWidget);
    expect(input(tester, 'register_mobile').focusNode.hasFocus, isTrue);
    expect(onScreen(tester, 'register_mobile'), isTrue);
  });

  testWidgets('the topmost invalid field wins', (WidgetTester tester) async {
    await pumpRegister(tester);
    await submit(tester);
    expect(find.text('Enter your company name.'), findsOneWidget);
    expect(find.text('Enter a mobile number.'), findsOneWidget);
    expect(input(tester, 'register_name').focusNode.hasFocus, isTrue);
    expect(input(tester, 'register_mobile').focusNode.hasFocus, isFalse);
    expect(onScreen(tester, 'register_name'), isTrue);
  });

  testWidgets('validateAndRevealFirstError: null form and valid form', (
    WidgetTester tester,
  ) async {
    expect(validateAndRevealFirstError(null), isFalse);
    final key = GlobalKey<FormState>();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Form(
            key: key,
            child: TextFormField(initialValue: 'ok', validator: (_) => null),
          ),
        ),
      ),
    );
    expect(validateAndRevealFirstError(key.currentState), isTrue);
    expect(firstOnScreen(const <FormFieldState<Object?>>[]), isNull);
  });
}
