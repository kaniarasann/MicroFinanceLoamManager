import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../phone/indian_phone.dart';
import '../theme/app_theme.dart';

/// +91 mobile input: fixed `+91` prefix, digits grouped `98450 12890`,
/// tabular figures. Validates to a 10-digit Indian mobile; empty is allowed
/// unless [required].
///
/// With [onPickContact], a trailing contacts button (48 dp, tooltip
/// "Pick from contacts") opens the system contact picker; the caller fills
/// [controller] with the result.
class PhoneField extends StatelessWidget {
  const PhoneField({
    required this.controller,
    required this.label,
    this.required = false,
    this.textInputAction = TextInputAction.next,
    this.fieldKey,
    this.onPickContact,
    this.autovalidateMode,
    this.pickKey,
    super.key,
  });

  final TextEditingController controller;
  final String label;
  final bool required;
  final TextInputAction textInputAction;
  final Key? fieldKey;

  /// Shows the contacts button when non-null.
  final VoidCallback? onPickContact;

  /// Overrides the form's mode (e.g. to show the error of a picked number
  /// straight away).
  final AutovalidateMode? autovalidateMode;

  /// Key of the contacts button; [pickContactKey] when null. Give each
  /// field its own when a form has several.
  final Key? pickKey;

  /// Tooltip and semantics label of the contacts button.
  static const String pickContactLabel = 'Pick from contacts';

  /// Key of the contacts button.
  static const Key pickContactKey = ValueKey<String>('phone_pick_contact');

  /// Validator used by the field (exposed for tests).
  static String? validate(String? value, {required bool required}) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return required ? 'Enter a mobile number.' : null;
    return IndianPhone.toE164(v) == null ? IndianPhone.invalidMessage : null;
  }

  @override
  Widget build(BuildContext context) {
    final pick = onPickContact;
    return TextFormField(
      key: fieldKey,
      controller: controller,
      keyboardType: TextInputType.phone,
      textInputAction: textInputAction,
      autovalidateMode: autovalidateMode,
      autofillHints: const <String>[AutofillHints.telephoneNumberNational],
      style: AppTextStyles.bodyLgTabular,
      inputFormatters: const <TextInputFormatter>[IndianMobileInputFormatter()],
      decoration: InputDecoration(
        labelText: label,
        hintText: '98450 12890',
        prefixText: '${IndianPhone.countryCode} ',
        prefixStyle: AppTextStyles.bodyLgTabular.copyWith(
          color: AppColors.textSecondary,
        ),
        suffixIcon: pick == null
            ? null
            : IconButton(
                key: pickKey ?? pickContactKey,
                tooltip: pickContactLabel,
                onPressed: pick,
                constraints: const BoxConstraints(
                  minWidth: AppSizes.minTouchTarget,
                  minHeight: AppSizes.minTouchTarget,
                ),
                icon: const Icon(
                  Icons.contacts_outlined,
                  color: AppColors.primary,
                ),
              ),
      ),
      validator: (String? v) => validate(v, required: required),
    );
  }
}
