import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/widgets/form_gate.dart';

const FieldError _amountErr = FieldError('amount', 'Too much');

void main() {
  group('FormGate (unit)', () {
    test('errors are hidden until the field is touched or Save pressed', () {
      final gate = FormGate();
      const errors = <FieldError>[_amountErr];
      expect(gate.errorFor(errors, 'amount'), isNull);
      gate.touch('amount');
      expect(gate.isTouched('amount'), isTrue);
      expect(gate.errorFor(errors, 'amount'), 'Too much');
      expect(gate.errorFor(errors, 'other'), isNull);
    });

    test('immediate gate shows every error at once', () {
      final gate = FormGate.immediate();
      expect(
        gate.errorFor(const <FieldError>[_amountErr], 'amount'),
        'Too much',
      );
    });

    test('error ⇔ blocked: canSave and trySubmit read the same list', () {
      final gate = FormGate();
      expect(gate.canSave(const <FieldError>[_amountErr]), isFalse);
      expect(gate.trySubmit(const <FieldError>[_amountErr]), isFalse);
      expect(gate.submitted, isTrue);
      expect(gate.saving, isFalse);
      // Submitted: the blocking error is now shown.
      expect(
        gate.errorFor(const <FieldError>[_amountErr], 'amount'),
        isNotNull,
      );
      expect(gate.canSave(const <FieldError>[]), isTrue);
    });

    test('a passed submit freezes the context until failed', () {
      final gate = FormGate();
      expect(gate.frozenOr(10), 10);
      expect(gate.trySubmit(const <FieldError>[], freeze: 10), isTrue);
      expect(gate.saving, isTrue);
      expect(gate.frozen, isTrue);
      expect(gate.frozenOr(4), 10, reason: 'live value ignored while saving');
      expect(gate.canSave(const <FieldError>[]), isFalse);
      expect(
        gate.trySubmit(const <FieldError>[]),
        isFalse,
        reason: 'a second tap while saving is a no-op',
      );
      gate.failed();
      expect(gate.saving, isFalse);
      expect(gate.frozen, isFalse);
      expect(gate.frozenOr(4), 4);
      expect(gate.submitted, isTrue, reason: 'the form keeps its state');
    });

    test('succeeded keeps the context frozen while the form leaves', () {
      final gate = FormGate()..trySubmit(const <FieldError>[], freeze: 'a');
      gate.succeeded();
      expect(gate.saving, isFalse);
      expect(gate.frozenOr('b'), 'a');
      gate.reset();
      expect(gate.frozenOr('b'), 'b');
      expect(gate.submitted, isFalse);
      expect(gate.errorFor(const <FieldError>[_amountErr], 'amount'), isNull);
    });

    test('a snapshot of another type falls back to the live value', () {
      final gate = FormGate()..trySubmit(const <FieldError>[], freeze: 'a');
      expect(gate.frozenOr<int>(3), 3);
    });
  });

  group('FormGate (widget)', () {
    testWidgets('error visible ⇔ save blocked; the write never runs', (
      WidgetTester t,
    ) async {
      final h = _Harness();
      await t.pumpWidget(h.app());
      await t.enterText(find.byKey(const ValueKey<String>('amount')), '150');
      await t.pump();
      expect(find.text('Max 100'), findsOneWidget);
      await t.tap(find.byKey(const ValueKey<String>('save')));
      await t.pump();
      expect(h.writes, 0);
      expect(find.text('Max 100'), findsOneWidget);

      await t.enterText(find.byKey(const ValueKey<String>('amount')), '80');
      await t.pump();
      expect(find.text('Max 100'), findsNothing);
      await t.tap(find.byKey(const ValueKey<String>('save')));
      await t.pump();
      expect(h.writes, 1);
      h.write!.complete();
      await t.pump();
    });

    testWidgets('frozen while saving: a live change paints no error', (
      WidgetTester t,
    ) async {
      final h = _Harness();
      await t.pumpWidget(h.app());
      await t.enterText(find.byKey(const ValueKey<String>('amount')), '80');
      await t.pump();
      await t.tap(find.byKey(const ValueKey<String>('save')));
      await t.pump();
      // The write lands locally: the live limit now excludes it.
      h.limit.value = 20;
      await t.pump();
      expect(find.text('Max 20'), findsNothing);
      expect(find.text('Max 100'), findsNothing);
      h.write!.complete();
      await t.pump();
      expect(find.text('Saved'), findsOneWidget);
      expect(find.text('Max 20'), findsNothing);
    });

    testWidgets('unfreezes on failure, keeps the form and shows it', (
      WidgetTester t,
    ) async {
      final h = _Harness();
      await t.pumpWidget(h.app());
      await t.enterText(find.byKey(const ValueKey<String>('amount')), '80');
      await t.pump();
      await t.tap(find.byKey(const ValueKey<String>('save')));
      await t.pump();
      h.limit.value = 50;
      await t.pump();
      expect(find.text('Max 50'), findsNothing);
      h.write!.completeError(StateError('offline'));
      await t.pump();
      expect(find.text('Failed'), findsOneWidget);
      // Back on live data: the typed 80 now exceeds the live 50.
      expect(find.text('Max 50'), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('amount')), findsOneWidget);
    });

    testWidgets('a blocked save reveals and focuses the first error', (
      WidgetTester t,
    ) async {
      final h = _Harness(spacer: 1600);
      await t.pumpWidget(h.app());
      final note = find.byKey(const ValueKey<String>('note'));
      // The amount (below the fold) is invalid only once submitted (empty).
      expect(
        t.getTopLeft(find.byKey(const ValueKey<String>('amount'))).dy,
        greaterThan(600),
      );
      await t.tap(find.byKey(const ValueKey<String>('save')));
      await t.pumpAndSettle();
      expect(h.writes, 0);
      expect(find.text('Enter an amount'), findsOneWidget);
      final amount = find.byKey(const ValueKey<String>('amount'));
      expect(t.getTopLeft(amount).dy, lessThan(600), reason: 'scrolled');
      final editable = t.widget<EditableText>(
        find.descendant(of: amount, matching: find.byType(EditableText)),
      );
      expect(editable.focusNode.hasFocus, isTrue);
      expect(
        t
            .widget<EditableText>(
              find.descendant(of: note, matching: find.byType(EditableText)),
            )
            .focusNode
            .hasFocus,
        isFalse,
      );
    });

    testWidgets('anchors reveal custom (non-input) fields', (
      WidgetTester t,
    ) async {
      final gate = FormGate();
      late BuildContext scope;
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (BuildContext c) {
                scope = c;
                return SingleChildScrollView(
                  child: Column(
                    children: <Widget>[
                      const SizedBox(height: 1600),
                      KeyedSubtree(
                        key: gate.anchor('borrower'),
                        child: const SizedBox(
                          key: ValueKey<String>('card'),
                          height: 48,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      );
      expect(gate.anchor('borrower'), same(gate.anchor('borrower')));
      expect(
        gate.trySubmit(const <FieldError>[
          FieldError('borrower', 'Choose a borrower.'),
        ], revealIn: scope),
        isFalse,
      );
      await t.pumpAndSettle();
      expect(
        t.getTopLeft(find.byKey(const ValueKey<String>('card'))).dy,
        lessThan(600),
      );
    });

    testWidgets('Form validators also block (Form-based forms)', (
      WidgetTester t,
    ) async {
      final gate = FormGate();
      final form = GlobalKey<FormState>();
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Form(
              key: form,
              child: TextFormField(
                validator: (String? v) =>
                    (v ?? '').isEmpty ? 'Enter a name' : null,
              ),
            ),
          ),
        ),
      );
      expect(
        gate.trySubmit(const <FieldError>[], form: form.currentState),
        isFalse,
      );
      await t.pump();
      expect(find.text('Enter a name'), findsOneWidget);
      expect(gate.saving, isFalse);
    });
  });
}

/// A minimal form: amount ≤ the live [limit], a note, Save. The write is a
/// completer the test resolves.
class _Harness {
  _Harness({this.spacer = 0});

  final double spacer;
  final ValueNotifier<int> limit = ValueNotifier<int>(100);
  int writes = 0;
  Completer<void>? write;

  Widget app() => MaterialApp(
    home: Scaffold(body: _GateForm(harness: this)),
  );
}

class _GateForm extends StatefulWidget {
  const _GateForm({required this.harness});

  final _Harness harness;

  @override
  State<_GateForm> createState() => _GateFormState();
}

class _GateFormState extends State<_GateForm> {
  final FormGate _gate = FormGate();
  int? _amount;
  String? _status;

  List<FieldError> _errors(int limit) => <FieldError>[
    if (_amount == null) const FieldError('amount', 'Enter an amount'),
    if ((_amount ?? 0) > limit) FieldError('amount', 'Max $limit'),
  ];

  Future<void> _save(int limit) async {
    final ok = _gate.trySubmit(
      _errors(limit),
      freeze: limit,
      revealIn: context,
    );
    setState(() {});
    if (!ok) return;
    final h = widget.harness;
    h.writes++;
    h.write = Completer<void>();
    try {
      await h.write!.future;
      setState(() {
        _gate.succeeded();
        _status = 'Saved';
      });
    } on Object {
      setState(() {
        _gate.failed();
        _status = 'Failed';
      });
    }
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
    valueListenable: widget.harness.limit,
    builder: (BuildContext context, int live, Widget? _) {
      final limit = _gate.frozenOr(live);
      final errors = _errors(limit);
      return SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            FilledButton(
              key: const ValueKey<String>('save'),
              onPressed: _gate.saving ? null : () => unawaited(_save(limit)),
              child: const Text('Save'),
            ),
            if (_status != null) Text(_status!),
            const TextField(
              key: ValueKey<String>('note'),
              decoration: InputDecoration(labelText: 'Note'),
            ),
            SizedBox(height: widget.harness.spacer),
            TextField(
              key: const ValueKey<String>('amount'),
              onChanged: (String v) => setState(() {
                _amount = int.tryParse(v);
                _gate.touch('amount');
              }),
              decoration: InputDecoration(
                labelText: 'Amount',
                errorText: _gate.errorFor(errors, 'amount'),
              ),
            ),
          ],
        ),
      );
    },
  );
}
