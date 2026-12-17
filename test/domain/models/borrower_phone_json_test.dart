// Extra phone numbers (2026-12-15, Sprint 2 Task 3): `otherPhones` JSON.
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/domain/models/models.dart';

Map<String, dynamic> _doc() => <String, dynamic>{
  'id': 'b1',
  'name': 'Meena',
  'nameLower': 'meena',
  'phoneE164': '+919845012890',
  'createdBy': 'u1',
  'createdAt': '2026-12-01T00:00:00.000Z',
  'updatedAt': '2026-12-01T00:00:00.000Z',
};

void main() {
  test('an older doc without otherPhones reads as null', () {
    final b = Borrower.fromJson(_doc());
    expect(b.otherPhones, isNull);
    expect(b.schemaVersion, 1);
  });

  test('null otherPhones is omitted on write', () {
    final json = Borrower.fromJson(_doc()).toJson();
    expect(json.containsKey('otherPhones'), isFalse);
    expect(json['schemaVersion'], 1);
  });

  test('round-trips a list of {e164, label?} maps', () {
    final b = Borrower.fromJson(_doc()).copyWith(
      otherPhones: const <BorrowerPhone>[
        BorrowerPhone(e164: '+919000000001', label: 'Shop'),
        BorrowerPhone(e164: '+918000000002'),
      ],
    );
    final json = b.toJson();
    expect(json['otherPhones'], <Map<String, dynamic>>[
      <String, dynamic>{'e164': '+919000000001', 'label': 'Shop'},
      <String, dynamic>{'e164': '+918000000002'},
    ]);
    final back = Borrower.fromJson(<String, dynamic>{...json, 'id': 'b1'});
    expect(back, b);
  });

  test('a null label is omitted', () {
    expect(
      const BorrowerPhone(e164: '+919000000001').toJson(),
      <String, dynamic>{'e164': '+919000000001'},
    );
  });
}
