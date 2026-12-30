// Sprint 10e Task 42: the Attachments field on the New loan and Existing
// loan forms (compact + expanded, 1.3× text), the 10-file cap, discarding
// picked files when the form is left, and a New loan saved with a file.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/widgets/step_flow.dart';
import 'package:go_router/go_router.dart';
import 'package:nordic_ledger/core/firebase/converters.dart';
import 'package:nordic_ledger/core/sync/attachment_outbox.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/attachments/application/attachment_providers.dart';
import 'package:nordic_ledger/features/contracts/presentation/screens/create_contract_screen.dart'
    show loanAttachmentsHelper;

import '../../core/sync/outbox_test_support.dart';
import '../../helpers/step_flow_driver.dart';
import 'contract_test_support.dart';
import 'contract_widget_harness.dart';

/// [AttachmentActions] with scripted prepare / discard (no file I/O).
final class _FakeActions extends AttachmentActions {
  _FakeActions(super.ref, this.discarded);

  final List<PreparedAttachment> discarded;
  int _n = 0;

  @override
  Future<PreparedAttachment> prepare(
    PickedAttachmentFile file, {
    String? caption,
    int activeCount = 0,
  }) async {
    _n++;
    return PreparedAttachment(
      id: 'prep-$_n',
      localPath: file.path,
      kind: AttachmentKind.pdf,
      fileName: 'agreement-$_n.pdf',
      sizeBytes: 2048,
      caption: caption,
    );
  }

  @override
  Future<void> discardPrepared(Iterable<PreparedAttachment> files) async =>
      discarded.addAll(files);
}

final class _Picker implements AttachmentSourcePicker {
  _Picker(this.path);

  final String path;

  @override
  Future<PickedAttachmentFile?> pick(AttachmentSource source) async =>
      PickedAttachmentFile(
        path: path,
        source: source,
        name: 'agreement.pdf',
        mimeType: 'application/pdf',
      );
}

LedgerSeed _seed() => LedgerSeed()..borrowers.add(anita());

const String _newLoan = '/contracts/new?borrowerId=b1';
const String _onboard = '/contracts/onboard?borrowerId=b1';

Future<void> _tapKey(WidgetTester t, String key) async {
  final f = find.byKey(k(key));
  await t.ensureVisible(f);
  await t.pumpAndSettle();
  await t.tap(f);
  await t.pumpAndSettle();
}

Future<void> _addPdf(WidgetTester t) async {
  await _tapKey(t, 'pending_attachment_add');
  await _tapKey(t, 'attachment_source_pdf');
  await _tapKey(t, 'attachment_confirm');
}

/// Shows the step flow's optional details page (where the field lives).
Future<void> _toDetails(WidgetTester t) async {
  if (find.byType(StepFlow).evaluate().isNotEmpty) await showStep(t, 'details');
}

String _count(WidgetTester t) =>
    t.widget<Text>(find.byKey(k('pending_attachment_count'))).data!;

void main() {
  late List<PreparedAttachment> discarded;

  setUp(() => discarded = <PreparedAttachment>[]);

  List<Override> fakes({String path = '/tmp/agreement.pdf'}) => <Override>[
    attachmentActionsProvider.overrideWith(
      (Ref ref) => _FakeActions(ref, discarded),
    ),
    attachmentSourcePickerProvider.overrideWithValue(_Picker(path)),
  ];

  for (final route in <String>[_newLoan, _onboard]) {
    final name = route == _newLoan ? 'New loan' : 'Existing loan';
    for (final width in <double>[400, 1200]) {
      for (final scale in <double>[1, 1.3]) {
        testWidgets('$name: Attachments field in the agreement area '
            '@${width.toInt()} ×$scale', (WidgetTester t) async {
          await pumpContracts(
            t,
            initial: route,
            width: width,
            textScale: scale,
            seed: _seed(),
            extraOverrides: fakes(),
          );
          await _toDetails(t);
          final field = find.byKey(k('pending_attachments'));
          // The form is a lazy list: scroll until the field is built.
          await t.scrollUntilVisible(
            field,
            200,
            scrollable: find.byType(Scrollable).first,
          );
          await t.ensureVisible(field);
          await t.pumpAndSettle();
          expect(field, findsOneWidget);
          expect(find.text('Attachments (optional)'), findsOneWidget);
          expect(find.text(loanAttachmentsHelper), findsOneWidget);
          expect(_count(t), '0 of 10');
          // Placed after the notes, in the optional agreement section.
          expect(
            t.getTopLeft(field).dy,
            greaterThan(t.getTopLeft(find.byKey(k('notes_field'))).dy),
          );

          await _addPdf(t);
          expect(_count(t), '1 of 10');
          expect(find.text('agreement-1.pdf'), findsOneWidget);
          expect(t.takeException(), isNull);
        });
      }
    }

    testWidgets('$name: at 10 files Add is disabled and the limit shows', (
      WidgetTester t,
    ) async {
      await pumpContracts(
        t,
        initial: route,
        seed: _seed(),
        extraOverrides: fakes(),
      );
      await _toDetails(t);
      for (var i = 0; i < 10; i++) {
        await _addPdf(t);
      }
      expect(_count(t), '10 of 10');
      expect(find.byKey(k('pending_attachment_full')), findsOneWidget);
      final add = t.widget<ButtonStyleButton>(
        find.byKey(k('pending_attachment_add')),
      );
      expect(add.onPressed, isNull);
      expect(t.takeException(), isNull);
    });

    testWidgets('$name: removing a file and leaving the form discard them', (
      WidgetTester t,
    ) async {
      await pumpContracts(
        t,
        initial: route,
        seed: _seed(),
        extraOverrides: fakes(),
      );
      await _toDetails(t);
      await _addPdf(t);
      await _addPdf(t);
      await _addPdf(t);
      await _tapKey(t, 'pending_attachment_remove_prep-2');
      expect(discarded.map((PreparedAttachment f) => f.id), <String>['prep-2']);
      expect(_count(t), '2 of 10');
      // Leave without saving: the rest are discarded.
      GoRouter.of(t.element(find.byKey(k('pending_attachments')))).go('/home');
      await t.pumpAndSettle();
      expect(find.text('Home'), findsOneWidget);
      expect(
        discarded.map((PreparedAttachment f) => f.id),
        unorderedEquals(<String>['prep-2', 'prep-1', 'prep-3']),
      );
    });
  }

  testWidgets('New loan saved with a file: the contract attachment doc is '
      'written and the file is not discarded', (WidgetTester t) async {
    final tmp = Directory.systemTemp.createTempSync('loan_att_widget');
    addTearDown(() {
      if (tmp.existsSync()) tmp.deleteSync(recursive: true);
    });
    final src = sourceFile(tmp, 'agreement.pdf');
    final outbox = AttachmentOutbox(
      root: Directory('${tmp.path}/support'),
      uid: kOwnerUid,
      gateway: FakeStorageGateway(),
      clock: fixtureClock(),
      timer: TimerRecorder().call,
    );
    await t.runAsync(outbox.load);
    addTearDown(() => t.runAsync(outbox.dispose));
    final db = await pumpContracts(
      t,
      initial: _newLoan,
      seed: _seed(),
      extraOverrides: <Override>[
        ...fakes(path: src),
        attachmentDirsProvider.overrideWith(
          (Ref ref) async => AttachmentDirs(
            support: Directory('${tmp.path}/support'),
            temp: Directory('${tmp.path}/temp'),
          ),
        ),
        storageGatewayProvider.overrideWithValue(FakeStorageGateway()),
        attachmentOutboxProvider.overrideWith((Ref ref) async => outbox),
      ],
    );
    await showStep(t, 'amount');
    await typeInto(t, 'sanctioned_field', '30000');
    await showStep(t, 'schedule');
    await typeInto(t, 'installment_field', '10000');
    await showStep(t, 'details');
    await _addPdf(t);
    await showStep(t, 'review');
    await t.ensureVisible(find.byKey(k('create_contract_submit')));
    await t.tap(find.byKey(k('create_contract_submit')));
    for (var i = 0; i < 30; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await t.pump(const Duration(milliseconds: 200));
    }
    final err = find.byKey(k('step_flow_error'));
    if (err.evaluate().isNotEmpty) fail(t.widget<Text>(err).data!);
    final docs = await t.runAsync(() => TypedRefs(db).attachments(kCid).get());
    expect(docs!.docs, hasLength(1));
    final a = docs.docs.single.data();
    expect(a.parentKind, AttachmentParentKind.contract);
    expect(a.parentId, a.contractId);
    expect(a.txId, isNull);
    expect(a.borrowerId, 'b1');
    expect(discarded, isEmpty, reason: 'saved files are not discarded');
  });
}
