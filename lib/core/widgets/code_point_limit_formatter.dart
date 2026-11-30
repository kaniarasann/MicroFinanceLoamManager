import 'package:flutter/services.dart';

/// Caps a text field at [maxCodePoints] Unicode code points.
///
/// Firestore rules measure `string.size()` in code points, while Flutter's
/// `maxLength` counts graphemes ("கி" is one grapheme but two code points),
/// so a field whose value a rule limits must be capped by code points.
/// Longer input (typing or paste) is cut to the first [maxCodePoints]
/// code points, never inside a surrogate pair.
class CodePointLimitFormatter extends TextInputFormatter {
  const CodePointLimitFormatter(this.maxCodePoints);

  final int maxCodePoints;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (newValue.text.runes.length <= maxCodePoints) return newValue;
    final cut = String.fromCharCodes(newValue.text.runes.take(maxCodePoints));
    return TextEditingValue(
      text: cut,
      selection: TextSelection.collapsed(offset: cut.length),
    );
  }
}
