import 'package:flutter/services.dart';

/// Indian mobile numbers: stored as E.164 (`+919845012890`), displayed as
/// `+91 98450 12890`.
abstract final class IndianPhone {
  static const String countryCode = '+91';

  static final RegExp _e164 = RegExp(r'^\+91[6-9]\d{9}$');

  /// Copy for an invalid number.
  static const String invalidMessage =
      'Enter a 10-digit Indian mobile number (starts with 6–9).';

  /// Separators allowed in typed or contact-book numbers: whitespace
  /// (including non-breaking spaces), dashes, brackets and dots.
  static final RegExp _separators = RegExp(r'[\s\-().]');

  /// 10 national digits after an optional `+91`, `0091`, `91` or `0`.
  static final RegExp _national = RegExp(r'^(?:\+91|0091|91|0)?(\d{10})$');

  /// Normalises user input or a picked contact number to E.164.
  ///
  /// Spaces, dashes, brackets and dots are stripped; then `+91`, `0091`,
  /// `91` + 10 digits, `0` + 10 digits or plain 10 digits are accepted.
  /// Anything else (letters, other country codes, wrong length, a number
  /// not starting 6–9) returns null, and the UI shows [invalidMessage].
  static String? toE164(String input) {
    final match = _national.firstMatch(input.replaceAll(_separators, ''));
    if (match == null) return null;
    final e164 = '$countryCode${match.group(1)}';
    return _e164.hasMatch(e164) ? e164 : null;
  }

  static bool isValidE164(String value) => _e164.hasMatch(value);

  /// `+919845012890` → `+91 98450 12890`. Anything that is not a valid
  /// Indian E.164 number is returned unchanged.
  static String format(String e164) {
    if (!isValidE164(e164)) return e164;
    final n = e164.substring(3);
    return '$countryCode ${n.substring(0, 5)} ${n.substring(5)}';
  }

  /// The 10 national digits grouped `98450 12890` (for a field with a
  /// `+91` prefix). Returns '' for an invalid number.
  static String nationalDisplay(String? e164) {
    if (e164 == null || !isValidE164(e164)) return '';
    final n = e164.substring(3);
    return '${n.substring(0, 5)} ${n.substring(5)}';
  }

  /// Field text for a number picked from contacts: the national display
  /// (`98450 12890`) when it is a valid Indian mobile, otherwise the raw
  /// text so the field's validation error shows. Set it on the controller
  /// directly: [IndianMobileInputFormatter] would mangle a raw contact
  /// number (`098450 12890` → `09845 01289`).
  static String pickedFieldText(String raw) {
    final e164 = toE164(raw);
    return e164 == null ? raw.trim() : nationalDisplay(e164);
  }
}

/// Input formatter for the national part of a +91 mobile: digits only, max
/// 10, grouped as `98450 12890`.
class IndianMobileInputFormatter extends TextInputFormatter {
  const IndianMobileInputFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    var digits = newValue.text.replaceAll(RegExp(r'\D'), '');
    // A pasted "+91 98450 12890" / "919845012890".
    if (digits.length > 10 && digits.startsWith('91')) {
      digits = digits.substring(2);
    }
    if (digits.length > 10) digits = digits.substring(0, 10);
    final text = digits.length > 5
        ? '${digits.substring(0, 5)} ${digits.substring(5)}'
        : digits;
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}
