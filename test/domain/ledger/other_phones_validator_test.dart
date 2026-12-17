// Extra phone numbers (2026-12-15, Sprint 2 Task 3): validation and
// normalisation of a borrower's `otherPhones`.
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/phone/indian_phone.dart';
import 'package:nordic_ledger/domain/ledger/validators.dart';
import 'package:nordic_ledger/domain/models/models.dart';

const String _main = '+919845012890';

BorrowerPhone _p(String e164, [String? label]) =>
    BorrowerPhone(e164: e164, label: label);

void main() {
  group('validateOtherPhones', () {
    test('0 to 3 valid numbers are OK', () {
      expect(validateOtherPhones(_main, const <BorrowerPhone>[]), isEmpty);
      expect(
        validateOtherPhones(_main, <BorrowerPhone>[_p('+919000000001')]),
        isEmpty,
      );
      expect(
        validateOtherPhones(_main, <BorrowerPhone>[
          _p('+919000000001', 'Shop'),
          _p('+918000000002', 'Wife'),
        ]),
        isEmpty,
      );
      expect(
        validateOtherPhones(_main, <BorrowerPhone>[
          _p('+919000000001'),
          _p('+918000000002'),
          _p('+917000000003', ' ${'x' * 30} '),
        ]),
        isEmpty,
      );
    });

    test('4 numbers are rejected on otherPhones', () {
      final errors = validateOtherPhones(_main, <BorrowerPhone>[
        _p('+919000000001'),
        _p('+918000000002'),
        _p('+917000000003'),
        _p('+916000000004'),
      ]);
      expect(errors, const <ValidationError>[
        ValidationError('otherPhones', 'Add at most 3 other numbers.'),
      ]);
    });

    test('an invalid format is reported on its row', () {
      final errors = validateOtherPhones(_main, <BorrowerPhone>[
        _p('+919000000001'),
        _p('+915000000002'),
        _p('12345'),
      ]);
      expect(errors, const <ValidationError>[
        ValidationError('otherPhone.1', invalidIndianMobileMessage),
        ValidationError('otherPhone.2', invalidIndianMobileMessage),
      ]);
      expect(invalidIndianMobileMessage, IndianPhone.invalidMessage);
    });

    test('the main number is rejected', () {
      expect(
        validateOtherPhones(_main, <BorrowerPhone>[_p(_main)]),
        const <ValidationError>[
          ValidationError('otherPhone.0', 'Same as the main number'),
        ],
      );
    });

    test('a number repeated in the list is rejected on the later row', () {
      expect(
        validateOtherPhones(_main, <BorrowerPhone>[
          _p('+919000000001'),
          _p('+918000000002'),
          _p('+919000000001'),
        ]),
        const <ValidationError>[
          ValidationError('otherPhone.2', 'Already added'),
        ],
      );
    });

    test('a 31-character label is rejected', () {
      expect(
        validateOtherPhones(_main, <BorrowerPhone>[
          _p('+919000000001', 'x' * 31),
        ]),
        const <ValidationError>[
          ValidationError(
            'otherPhone.0',
            'Keep the label within 30 characters.',
          ),
        ],
      );
    });

    test('field helpers', () {
      expect(LedgerFields.otherPhone(0), 'otherPhone.0');
      expect(LedgerFields.otherPhones, 'otherPhones');
    });
  });

  group('normaliseOtherPhones', () {
    test('null and empty normalise to null', () {
      expect(normaliseOtherPhones(null), isNull);
      expect(normaliseOtherPhones(const <BorrowerPhone>[]), isNull);
    });

    test('labels are trimmed and blank labels become null', () {
      expect(
        normaliseOtherPhones(<BorrowerPhone>[
          _p(' +919000000001 ', '  Shop '),
          _p('+918000000002', '   '),
          _p('+917000000003'),
        ]),
        <BorrowerPhone>[
          _p('+919000000001', 'Shop'),
          _p('+918000000002'),
          _p('+917000000003'),
        ],
      );
    });
  });
}
