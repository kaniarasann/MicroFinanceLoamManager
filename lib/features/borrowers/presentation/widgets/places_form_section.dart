import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/validation/borrower_validators.dart';
import '../../../../domain/models/models.dart';
import 'location_capture_field.dart';
import 'place_card.dart';

/// The borrower form's Places section: Office (address + GPS), Home (GPS)
/// and Other place (address), one card each, with the primary marked.
/// The form owns the values; this widget only lays them out.
class PlacesFormSection extends StatelessWidget {
  const PlacesFormSection({
    required this.firstName,
    required this.officeAddress,
    required this.otherAddress,
    required this.initialOfficeLocation,
    required this.initialHomeLocation,
    required this.onOfficeLocation,
    required this.onHomeLocation,
    required this.existing,
    required this.primary,
    required this.onMakePrimary,
    this.officeError,
    this.otherError,
    this.officeAnchor,
    this.otherAnchor,
    this.enabled = true,
    super.key,
  });

  /// The first word of the name field ('' when empty).
  final String firstName;
  final TextEditingController officeAddress;
  final TextEditingController otherAddress;
  final BorrowerLocation? initialOfficeLocation;
  final BorrowerLocation? initialHomeLocation;
  final ValueChanged<BorrowerLocation?> onOfficeLocation;
  final ValueChanged<BorrowerLocation?> onHomeLocation;

  /// The places that currently hold something.
  final Set<PlaceKind> existing;
  final PlaceKind? primary;
  final ValueChanged<PlaceKind> onMakePrimary;
  final String? officeError;
  final String? otherError;

  /// FormGate anchors, so Save can scroll to an address error.
  final Key? officeAnchor;
  final Key? otherAnchor;
  final bool enabled;

  /// The helper line under the title.
  static String helper(String firstName) => firstName.isEmpty
      ? 'Where to find this borrower. Mark the one where you usually meet '
            'as primary.'
      : 'Where to find $firstName. Mark the one where you usually meet as '
            'primary.';

  Widget _address(
    PlaceKind kind,
    TextEditingController controller,
    String? error,
    Key? anchor, {
    String? hint,
  }) => KeyedSubtree(
    key: anchor,
    child: TextFormField(
      key: ValueKey<String>('place_address_${kind.name}'),
      controller: controller,
      enabled: enabled,
      minLines: 1,
      maxLines: 3,
      maxLength: BorrowerValidators.addressMax,
      textCapitalization: TextCapitalization.sentences,
      decoration: InputDecoration(
        labelText: 'Address',
        hintText: hint,
        counterText: '',
        errorText: error,
      ),
    ),
  );

  PlaceCard _card(PlaceKind kind, Widget body) => PlaceCard(
    key: ValueKey<String>('place_card_${kind.name}'),
    kind: kind,
    exists: existing.contains(kind),
    isPrimary: primary == kind,
    onMakePrimary: enabled ? () => onMakePrimary(kind) : null,
    body: body,
  );

  @override
  Widget build(BuildContext context) => Column(
    key: const ValueKey<String>('places_form_section'),
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: <Widget>[
      const Text('Places', style: AppTextStyles.headlineSm),
      const SizedBox(height: AppSpacing.xs),
      Text(
        helper(firstName),
        style: AppTextStyles.bodyMd.copyWith(color: AppColors.textSecondary),
      ),
      const SizedBox(height: AppSpacing.md),
      _card(
        PlaceKind.office,
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            _address(
              PlaceKind.office,
              officeAddress,
              officeError,
              officeAnchor,
            ),
            const SizedBox(height: AppSpacing.md),
            LocationCaptureField(
              key: const ValueKey<String>('place_gps_office'),
              keyPrefix: 'office_',
              label: null,
              framed: false,
              initial: initialOfficeLocation,
              enabled: enabled,
              onChanged: onOfficeLocation,
            ),
          ],
        ),
      ),
      const SizedBox(height: AppSpacing.md),
      _card(
        PlaceKind.home,
        LocationCaptureField(
          key: const ValueKey<String>('place_gps_home'),
          label: null,
          framed: false,
          initial: initialHomeLocation,
          enabled: enabled,
          onChanged: onHomeLocation,
        ),
      ),
      const SizedBox(height: AppSpacing.md),
      _card(
        PlaceKind.other,
        _address(
          PlaceKind.other,
          otherAddress,
          otherError,
          otherAnchor,
          hint: 'e.g. Shop at the weekly market',
        ),
      ),
    ],
  );
}
