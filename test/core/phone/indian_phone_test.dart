import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/phone/indian_phone.dart';

void main() {
  group('IndianPhone.toE164', () {
    test('accepts common input forms', () {
      for (final input in <String>[
        '9845012890',
        '98450 12890',
        '+91 98450 12890',
        '+919845012890',
        '919845012890',
        '09845012890',
        '98450-12890',
      ]) {
        expect(IndianPhone.toE164(input), '+919845012890', reason: input);
      }
    });

    test('rejects bad numbers', () {
      for (final input in <String>[
        '',
        '12345',
        '984501289',
        '98450128901',
        '5845012890', // must start 6-9
        '+1 415 555 0100',
        'abcdefghij',
      ]) {
        expect(IndianPhone.toE164(input), isNull, reason: input);
      }
    });
  });

  group('IndianPhone.toE164 for contact-book numbers', () {
    test('accepts prefixes and separators', () {
      for (final input in <String>[
        '0091 98450 12890',
        '00919845012890',
        '+91-98450-12890',
        '+91 (98450) 12890',
        '(0) 98450.12890',
        '98450.12890',
        '+91 98450 12890', // non-breaking spaces
        ' 9845012890 ',
        '91 9845012890',
      ]) {
        expect(IndianPhone.toE164(input), '+919845012890', reason: input);
      }
      // 10 digits that happen to start with 91 are a plain national number.
      expect(IndianPhone.toE164('9198765432'), '+919198765432');
    });

    test('anything else stays invalid', () {
      for (final input in <String>[
        '+1 (415) 555-0100',
        '+44 7700 900123',
        '+0091 98450 12890',
        '98450/12890',
        '98450 12890 ext 2',
        '#9845012890',
        '009198450128',
        '0919845012890',
        '+9845012890',
        '0 5845012890',
      ]) {
        expect(IndianPhone.toE164(input), isNull, reason: input);
      }
    });
  });

  group('IndianPhone.toE164 (Sprint 10 tester: picked-contact forms)', () {
    test('acceptance-criteria forms normalise to +91 E.164', () {
      for (final input in <String>[
        '+91 98450 12890',
        '098450 12890',
        '9845012890',
        '0091 98450 12890',
        '0091-98450-12890',
        '(984) 501-2890',
        '984-501-2890',
        '+91 (984) 501 2890',
        '\t98450 12890\n',
      ]) {
        expect(IndianPhone.toE164(input), '+919845012890', reason: input);
        expect(
          IndianPhone.nationalDisplay(IndianPhone.toE164(input)),
          '98450 12890',
          reason: input,
        );
      }
    });

    test('landlines and foreign numbers are rejected', () {
      for (final input in <String>[
        '022 2345 6789', // Mumbai landline
        '+91 22 2345 6789',
        '044-2434 5678', // Chennai landline
        '+44 20 7946 0958',
        '+971 50 123 4567',
        '0044 7700 900123',
        '1800 425 1234', // toll-free
        '00918450128', // too short after 0091
        '+91 98450 12890 98450', // two numbers in one string
      ]) {
        expect(IndianPhone.toE164(input), isNull, reason: input);
      }
    });
  });

  test('format renders +91 98450 12890', () {
    expect(IndianPhone.format('+919845012890'), '+91 98450 12890');
    expect(IndianPhone.format('not a phone'), 'not a phone');
    expect(IndianPhone.nationalDisplay('+919845012890'), '98450 12890');
    expect(IndianPhone.nationalDisplay(null), '');
  });

  test('isValidE164', () {
    expect(IndianPhone.isValidE164('+919845012890'), isTrue);
    expect(IndianPhone.isValidE164('9845012890'), isFalse);
    expect(IndianPhone.isValidE164('+91984501289'), isFalse);
  });

  group('IndianMobileInputFormatter', () {
    const f = IndianMobileInputFormatter();
    String fmt(String text) => f
        .formatEditUpdate(TextEditingValue.empty, TextEditingValue(text: text))
        .text;

    test('groups 5+5 and caps at 10 digits', () {
      expect(fmt('98450'), '98450');
      expect(fmt('984501'), '98450 1');
      expect(fmt('9845012890'), '98450 12890');
      expect(fmt('984501289012'), '98450 12890');
    });

    test('strips non-digits and a pasted +91', () {
      expect(fmt('+91 98450 12890'), '98450 12890');
      expect(fmt('98a45-0'), '98450');
    });
  });
}
