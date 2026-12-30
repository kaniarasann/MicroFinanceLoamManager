import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/theme/app_theme.dart';
import 'package:nordic_ledger/core/widgets/form_gate.dart';
import 'package:nordic_ledger/core/widgets/step_flow.dart';

/// Hosts a 4-page fake flow: `a` {x}, `b` hidden, `c` optional {y},
/// `review`.
class _Host extends StatefulWidget {
  const _Host({
    required this.flowKey,
    required this.gate,
    required this.errors,
    this.label = 'Save',
    this.cEmpty,
    this.onSubmit,
  });

  final GlobalKey<StepFlowState> flowKey;
  final FormGate gate;
  final ValueNotifier<List<FieldError>> errors;
  final String label;
  final ValueNotifier<bool>? cEmpty;
  final VoidCallback? onSubmit;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  @override
  Widget build(BuildContext context) =>
      ValueListenableBuilder<List<FieldError>>(
        valueListenable: widget.errors,
        builder: (BuildContext context, List<FieldError> errors, _) => StepFlow(
          key: widget.flowKey,
          flowKey: 'f',
          appBarTitle: 'Fake',
          gate: widget.gate,
          errors: errors,
          submitLabel: widget.label,
          submitKey: const ValueKey<String>('f_submit'),
          onSubmit: widget.onSubmit ?? () {},
          pages: <StepFlowPage>[
            StepFlowPage(
              id: 'a',
              title: 'Page A',
              fields: const <String>{'x'},
              builder: (BuildContext c, bool show) =>
                  Text(show ? 'a errors shown' : 'a'),
            ),
            StepFlowPage(
              id: 'b',
              title: 'Page B',
              visible: false,
              builder: (BuildContext c, bool show) => const Text('b'),
            ),
            StepFlowPage(
              id: 'c',
              title: 'Page C',
              fields: const <String>{'y', 'p.*'},
              optional: true,
              isEmpty: () => widget.cEmpty?.value ?? false,
              builder: (BuildContext c, bool show) => const Text('c'),
            ),
            StepFlowPage(
              id: 'review',
              title: 'Review',
              builder: (BuildContext c, bool show) => const Text('review'),
            ),
          ],
        ),
      );
}

void main() {
  late GlobalKey<StepFlowState> key;
  late FormGate gate;
  late ValueNotifier<List<FieldError>> errors;

  setUp(() {
    key = GlobalKey<StepFlowState>();
    gate = FormGate();
    errors = ValueNotifier<List<FieldError>>(const <FieldError>[]);
  });

  Finder page(String id) => find.byKey(ValueKey<String>('f_page_$id'));
  final next = find.byKey(const ValueKey<String>('step_flow_next'));
  final back = find.byKey(const ValueKey<String>('step_flow_back'));
  final skip = find.byKey(const ValueKey<String>('step_flow_skip'));
  final counter = find.byKey(const ValueKey<String>('step_flow_counter'));

  /// Pushes the flow over a launcher page, so system back can pop it.
  Future<void> pump(
    WidgetTester tester, {
    String label = 'Save',
    ValueNotifier<bool>? cEmpty,
    double? width,
    double textScale = 1,
    VoidCallback? onSubmit,
  }) async {
    if (width != null) {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 800);
      addTearDown(tester.view.reset);
    }
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        builder: (BuildContext context, Widget? child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Builder(
          builder: (BuildContext context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => _Host(
                      flowKey: key,
                      gate: gate,
                      errors: errors,
                      label: label,
                      cEmpty: cEmpty,
                      onSubmit: onSubmit,
                    ),
                  ),
                ),
                child: const Text('launcher'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('launcher'));
    await tester.pumpAndSettle();
  }

  testWidgets('next skips invisible pages', (WidgetTester tester) async {
    await pump(tester);
    expect(page('a'), findsOneWidget);
    expect(tester.widget<Text>(counter).data, 'Step 1 of 3');
    await tester.tap(next);
    await tester.pumpAndSettle();
    expect(page('c'), findsOneWidget);
    expect(tester.widget<Text>(counter).data, 'Step 2 of 3');
    await tester.tap(next);
    await tester.pumpAndSettle();
    expect(page('review'), findsOneWidget);
    expect(tester.widget<Text>(counter).data, 'Review');
    expect(find.byKey(const ValueKey<String>('f_submit')), findsOneWidget);
  });

  testWidgets('next with a page error reveals it and stays', (
    WidgetTester tester,
  ) async {
    errors.value = const <FieldError>[FieldError('x', 'Enter x.')];
    await pump(tester);
    expect(find.text('a'), findsOneWidget);
    await tester.tap(next);
    await tester.pumpAndSettle();
    expect(page('a'), findsOneWidget);
    expect(gate.isTouched('x'), isTrue);
    expect(find.text('a errors shown'), findsOneWidget);
  });

  testWidgets('errors of other pages never block', (WidgetTester tester) async {
    errors.value = const <FieldError>[FieldError('y', 'Enter y.')];
    await pump(tester);
    await tester.tap(next);
    await tester.pumpAndSettle();
    expect(page('c'), findsOneWidget);
    // …but they block their own page (prefix ids included).
    errors.value = const <FieldError>[FieldError('p.2', 'Bad row.')];
    await tester.pump();
    await tester.tap(next);
    await tester.pumpAndSettle();
    expect(page('c'), findsOneWidget);
  });

  testWidgets('edit from review returns to review', (
    WidgetTester tester,
  ) async {
    await pump(tester);
    key.currentState!.goTo('review');
    await tester.pumpAndSettle();
    key.currentState!.goTo('a', returnToReview: true);
    await tester.pumpAndSettle();
    expect(page('a'), findsOneWidget);
    await tester.tap(next);
    await tester.pumpAndSettle();
    expect(page('review'), findsOneWidget);
  });

  testWidgets('edit walks to a page that became invalid', (
    WidgetTester tester,
  ) async {
    await pump(tester);
    key.currentState!.goTo('review');
    await tester.pumpAndSettle();
    key.currentState!.goTo('a', returnToReview: true);
    await tester.pumpAndSettle();
    errors.value = const <FieldError>[FieldError('y', 'Enter y.')];
    await tester.pump();
    await tester.tap(next);
    await tester.pumpAndSettle();
    expect(page('c'), findsOneWidget);
    errors.value = const <FieldError>[];
    await tester.pump();
    await tester.tap(next);
    await tester.pumpAndSettle();
    expect(page('review'), findsOneWidget);
  });

  testWidgets('system back goes to the previous page; on page 1 it pops', (
    WidgetTester tester,
  ) async {
    await pump(tester);
    expect(back, findsNothing);
    await tester.tap(next);
    await tester.pumpAndSettle();
    expect(page('c'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(page('a'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(page('a'), findsNothing);
    expect(find.text('launcher'), findsOneWidget);
  });

  testWidgets('the footer back button goes to the previous page', (
    WidgetTester tester,
  ) async {
    await pump(tester);
    await tester.tap(next);
    await tester.pumpAndSettle();
    await tester.tap(back);
    await tester.pumpAndSettle();
    expect(page('a'), findsOneWidget);
  });

  testWidgets('skip shows only while the optional page is empty', (
    WidgetTester tester,
  ) async {
    final empty = ValueNotifier<bool>(true);
    await pump(tester, cEmpty: empty);
    expect(skip, findsNothing);
    await tester.tap(next);
    await tester.pumpAndSettle();
    expect(skip, findsOneWidget);
    expect(next, findsNothing);
    empty.value = false;
    errors.value = <FieldError>[]; // any rebuild
    await tester.pump();
    expect(skip, findsNothing);
    expect(next, findsOneWidget);
    empty.value = true;
    errors.value = <FieldError>[];
    await tester.pump();
    await tester.tap(skip);
    await tester.pumpAndSettle();
    expect(page('review'), findsOneWidget);
  });

  testWidgets('saving disables back and next', (WidgetTester tester) async {
    await pump(tester);
    await tester.tap(next);
    await tester.pumpAndSettle();
    gate.trySubmit(const <FieldError>[], freeze: 1);
    errors.value = <FieldError>[];
    await tester.pump();
    expect(tester.widget<OutlinedButton>(back).onPressed, isNull);
    expect(tester.widget<FilledButton>(next).onPressed, isNull);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(page('c'), findsOneWidget);
  });

  testWidgets('submit on review with a failing page jumps there', (
    WidgetTester tester,
  ) async {
    var submits = 0;
    await pump(tester, onSubmit: () => submits++);
    key.currentState!.goTo('review');
    await tester.pumpAndSettle();
    errors.value = const <FieldError>[FieldError('x', 'Enter x.')];
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey<String>('f_submit')));
    await tester.pumpAndSettle();
    expect(page('a'), findsOneWidget);
    expect(submits, 1);
  });

  testWidgets('footer survives 1.3x at 360 wide', (WidgetTester tester) async {
    await pump(
      tester,
      label: 'Create & disburse ₹1,00,000',
      width: 360,
      textScale: 1.3,
    );
    await tester.tap(next);
    await tester.pumpAndSettle();
    key.currentState!.goTo('review');
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(tester.getSize(back).height, greaterThanOrEqualTo(48));
    expect(find.text('Create & disburse ₹1,00,000'), findsOneWidget);
  });
}
