import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/domain/models/models.dart';

final DateTime _t0 = DateTime.utc(2026, 12, 2, 8, 35, 10, 250);
final DateTime _t1 = DateTime.utc(2026, 12, 2, 9);

Map<String, dynamic> _throughJson(Map<String, dynamic> json, String id) =>
    <String, dynamic>{
      ...(jsonDecode(jsonEncode(json)) as Map<String, dynamic>),
      'id': id,
    };

BorrowerLocation _loc({int accuracyM = 12}) => BorrowerLocation(
  lat: 12.971599,
  lng: 77.594566,
  accuracyM: accuracyM,
  capturedAt: _t0,
  capturedBy: 'uid-col',
  capturedByName: 'Suresh',
);

Borrower _borrower({BorrowerLocation? location}) => Borrower(
  id: 'bor-1',
  name: 'Anita Sharma',
  nameLower: 'anita sharma',
  phoneE164: '+919812345678',
  location: location,
  createdBy: 'uid-owner',
  createdAt: _t0,
  updatedAt: _t1,
);

Attachment _attachment({
  AttachmentParentKind parentKind = AttachmentParentKind.transaction,
}) => Attachment(
  id: 'att-1',
  parentKind: parentKind,
  parentId: 'tx-1',
  contractId: 'con-1',
  borrowerId: 'bor-1',
  txId: 'tx-1',
  kind: AttachmentKind.image,
  contentType: 'image/jpeg',
  fileName: 'Photo 2026-12-02 14:05.jpg',
  sizeBytes: 482113,
  caption: 'Receipt',
  storagePath: 'companies/co-1/attachments/att-1',
  createdBy: 'uid-col',
  createdByName: 'Suresh',
  clientCreatedAt: _t0,
  deviceId: 'dev-2',
);

void main() {
  group('BorrowerLocation', () {
    test('round-trips through JSON', () {
      final v = _loc();
      expect(BorrowerLocation.fromJson(_throughJson(v.toJson(), '')), v);
      expect(v.toJson().keys, <String>[
        'lat',
        'lng',
        'accuracyM',
        'capturedAt',
        'capturedBy',
        'capturedByName',
      ]);
    });

    test('captured rounds coordinates to 6 dp and accuracy up to metres', () {
      final v = BorrowerLocation.captured(
        lat: 12.97159949,
        lng: -77.5945665,
        accuracyM: 11.2,
        capturedAt: _t0,
        capturedBy: 'u',
        capturedByName: 'Ravi',
      );
      expect(v.lat, 12.971599);
      expect(v.lng, -77.594567);
      expect(v.accuracyM, 12);
      expect(
        BorrowerLocation.captured(
          lat: 0,
          lng: 0,
          accuracyM: -3,
          capturedAt: _t0,
          capturedBy: 'u',
          capturedByName: 'R',
        ).accuracyM,
        0,
      );
      expect(BorrowerLocation.roundCoordinate(1.0000004), 1.0);
      expect(BorrowerLocation.roundCoordinate(1.0000006), 1.000001);
    });

    test('accuracy label and poor-accuracy flag', () {
      expect(_loc().accuracyLabel, '±12 m');
      expect(_loc().isPoorAccuracy, isFalse);
      expect(_loc(accuracyM: 100).isPoorAccuracy, isFalse);
      expect(_loc(accuracyM: 101).isPoorAccuracy, isTrue);
    });
  });

  group('Borrower.location', () {
    test('without location: key omitted, reads back null', () {
      final v = _borrower();
      final json = v.toJson();
      expect(json.containsKey('location'), isFalse);
      expect(json['schemaVersion'], 1);
      final read = Borrower.fromJson(_throughJson(json, v.id));
      expect(read, v);
      expect(read.location, isNull);
    });

    test('with location: nested map round-trips', () {
      final v = _borrower(location: _loc());
      final json = _throughJson(v.toJson(), v.id);
      expect(json['location'], isA<Map<String, dynamic>>());
      expect(
        (json['location'] as Map<String, dynamic>)['capturedAt'],
        _t0.toIso8601String(),
      );
      expect(Borrower.fromJson(json), v);
      expect(json['schemaVersion'], 1);
    });

    test('an older doc with no location key reads as null', () {
      final read = Borrower.fromJson(<String, dynamic>{
        'id': 'b',
        'name': 'A',
        'nameLower': 'a',
        'phoneE164': '+919812345678',
        'createdBy': 'u',
        'createdAt': _t0.toIso8601String(),
        'updatedAt': _t0.toIso8601String(),
      });
      expect(read.location, isNull);
      expect(read.schemaVersion, 1);
    });
  });

  group('Attachment', () {
    test('round-trips through JSON with enums as lowercase strings', () {
      final v = _attachment();
      final json = v.toJson();
      expect(json['parentKind'], 'transaction');
      expect(json['kind'], 'image');
      expect(json['status'], 'pending');
      expect(json['removed'], false);
      expect(json['schemaVersion'], 1);
      expect(json.containsKey('id'), isFalse);
      expect(Attachment.fromJson(_throughJson(json, v.id)), v);
    });

    test('unset optional fields are omitted, not null', () {
      final v = _attachment().copyWith(
        contractId: null,
        txId: null,
        caption: null,
        parentKind: AttachmentParentKind.borrower,
        parentId: 'bor-1',
      );
      final json = v.toJson();
      expect(json.keys.toSet(), <String>{
        'parentKind',
        'parentId',
        'borrowerId',
        'kind',
        'contentType',
        'fileName',
        'sizeBytes',
        'storagePath',
        'status',
        'removed',
        'createdBy',
        'createdByName',
        'clientCreatedAt',
        'deviceId',
        'schemaVersion',
      });
      expect(Attachment.fromJson(_throughJson(json, v.id)), v);
    });

    test('a removed, uploaded PDF round-trips every field', () {
      final v = _attachment(parentKind: AttachmentParentKind.contract).copyWith(
        kind: AttachmentKind.pdf,
        contentType: 'application/pdf',
        status: AttachmentStatus.uploaded,
        uploadedAt: _t1,
        removed: true,
        removedBy: 'uid-owner',
        removedByName: 'Ravi',
        removedAt: _t1,
        removeReason: 'Wrong file',
        createdAt: _t0,
      );
      final json = v.toJson();
      expect(json['parentKind'], 'contract');
      expect(json['kind'], 'pdf');
      expect(json['status'], 'uploaded');
      expect(Attachment.fromJson(_throughJson(json, v.id)), v);
      expect(v.isActive, isFalse);
      expect(v.isImage, isFalse);
      expect(v.isUploaded, isTrue);
    });

    test('defaults: pending, not removed, schemaVersion 1', () {
      final json = _throughJson(_attachment().toJson(), 'x')
        ..remove('status')
        ..remove('removed')
        ..remove('schemaVersion');
      final read = Attachment.fromJson(json);
      expect(read.status, AttachmentStatus.pending);
      expect(read.removed, isFalse);
      expect(read.schemaVersion, 1);
      expect(read.isActive, isTrue);
      expect(read.isImage, isTrue);
      expect(read.isUploaded, isFalse);
    });

    test('enum names are the stored strings', () {
      expect(AttachmentParentKind.values.map((e) => e.name), <String>[
        'transaction',
        'contract',
        'borrower',
      ]);
      expect(AttachmentKind.values.map((e) => e.name), <String>[
        'image',
        'pdf',
      ]);
      expect(AttachmentStatus.values.map((e) => e.name), <String>[
        'pending',
        'uploaded',
      ]);
    });
  });
}
