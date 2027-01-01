import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/location/location_service.dart';
import '../../../../core/platform/maps_launcher.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../domain/models/models.dart';
import '../../../company/application/company_providers.dart';
import '../../application/borrower_providers.dart';
import '../location_copy.dart';
import 'borrower_form.dart' show BorrowerCopy, showBorrowerForm;
import 'location_notice.dart';
import 'place_card.dart' show placeIcon;
import 'primary_place_pill.dart';

/// The profile's Places card (borrower places, 2026-12-30): the primary
/// place first (Directions for GPS, Copy address for an address), the
/// other places as slim rows, and a GPS capture for Home and Office that
/// every member may use (collectors included: their one borrower write).
/// The owner gets Edit, which opens the borrower form.
class BorrowerPlacesCard extends ConsumerStatefulWidget {
  const BorrowerPlacesCard({required this.borrower, super.key});

  final Borrower borrower;

  @override
  ConsumerState<BorrowerPlacesCard> createState() => _BorrowerPlacesCardState();
}

class _BorrowerPlacesCardState extends ConsumerState<BorrowerPlacesCard> {
  /// The places whose GPS capture is in flight.
  final Set<PlaceKind> _busy = <PlaceKind>{};

  Future<void> _directions(BorrowerLocation location) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final ok = await ref
        .read(mapsLauncherProvider)
        .directions(location.lat, location.lng);
    if (!ok) {
      messenger?.showSnackBar(
        const SnackBar(content: Text(LocationCopy.mapsUnavailable)),
      );
    }
  }

  Future<void> _copy(String address) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    await Clipboard.setData(ClipboardData(text: address));
    messenger?.showSnackBar(
      const SnackBar(content: Text(LocationCopy.addressCopied)),
    );
  }

  Future<void> _capture(PlaceKind kind) async {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    final actions = ref.read(borrowerActionsProvider);
    setState(() => _busy.add(kind));
    try {
      final capture = await actions.captureLocation();
      final location = capture.location;
      if (location == null) {
        messenger?.showSnackBar(_failureSnack(capture.result, actions, kind));
        return;
      }
      final outcome = await actions.setLocation(
        widget.borrower,
        location,
        place: kind,
      );
      final saved = BorrowerCopy.saved(outcome, LocationCopy.saved);
      messenger?.showSnackBar(
        SnackBar(
          content: Text(
            location.isPoorAccuracy
                ? '$saved. ${LocationCopy.lowAccuracy(location)}'
                : saved,
          ),
        ),
      );
    } on Object {
      messenger?.showSnackBar(
        const SnackBar(content: Text(LocationCopy.saveFailed)),
      );
    } finally {
      if (mounted) setState(() => _busy.remove(kind));
    }
  }

  SnackBar _failureSnack(
    LocationResult result,
    BorrowerActions actions,
    PlaceKind kind,
  ) {
    final SnackBarAction action = switch (result) {
      LocationDeniedForever() => SnackBarAction(
        label: LocationCopy.openSettings,
        onPressed: () => unawaited(actions.openAppSettings()),
      ),
      LocationServicesOff() => SnackBarAction(
        label: LocationCopy.openLocationSettings,
        onPressed: () => unawaited(actions.openLocationSettings()),
      ),
      _ => SnackBarAction(
        label: LocationCopy.tryAgain,
        onPressed: () => unawaited(_capture(kind)),
      ),
    };
    return SnackBar(
      content: Text(LocationCopy.failure(result) ?? LocationCopy.timeout),
      action: action,
    );
  }

  static bool _hasGps(PlaceKind k) => k != PlaceKind.other;

  /// The capture button of [kind] (text style for the primary block).
  Widget _captureButton(PlaceKind kind, BorrowerLocation? current) {
    final busy = _busy.contains(kind);
    return TextButton.icon(
      key: ValueKey<String>('place_capture_${kind.name}'),
      onPressed: busy ? null : () => unawaited(_capture(kind)),
      icon: busy
          ? const SizedBox.square(
              dimension: AppSizes.iconSm,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.my_location),
      label: Text(
        current == null
            ? LocationCopy.setLocation
            : LocationCopy.updateLocation,
      ),
    );
  }

  Widget _captureIcon(PlaceKind kind, BorrowerLocation? current) {
    final busy = _busy.contains(kind);
    return IconButton(
      key: ValueKey<String>('place_capture_${kind.name}'),
      tooltip: current == null
          ? LocationCopy.setLocation
          : LocationCopy.updateLocation,
      constraints: const BoxConstraints(
        minWidth: AppSizes.minTouchTarget,
        minHeight: AppSizes.minTouchTarget,
      ),
      onPressed: busy ? null : () => unawaited(_capture(kind)),
      icon: busy
          ? const SizedBox.square(
              dimension: AppSizes.iconSm,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.my_location),
    );
  }

  Widget _primaryBlock(Place p, {required bool isMember}) {
    final loc = p.location;
    final address = p.address;
    return Column(
      key: ValueKey<String>('place_row_${p.kind.name}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.xs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[
            Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(placeIcon(p.kind), color: AppColors.primary),
                const SizedBox(width: AppSpacing.sm),
                Text(p.kind.label, style: AppTextStyles.titleMd),
              ],
            ),
            const PrimaryPlacePill(label: LocationCopy.primaryUsual),
          ],
        ),
        if (address != null) ...<Widget>[
          const SizedBox(height: AppSpacing.sm),
          Text(address, style: AppTextStyles.bodyMd),
        ],
        if (loc != null) ...<Widget>[
          const SizedBox(height: AppSpacing.xs),
          Text(
            LocationCopy.placeGps(loc),
            style: AppTextStyles.bodySmTabular.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
          if (loc.isPoorAccuracy) ...<Widget>[
            const SizedBox(height: AppSpacing.sm),
            LocationNotice(
              key: ValueKey<String>('place_low_accuracy_${p.kind.name}'),
              icon: Icons.warning_amber_rounded,
              color: AppColors.upcoming,
              textColor: AppColors.textPrimary,
              text: LocationCopy.lowAccuracy(loc),
            ),
          ],
        ],
        const SizedBox(height: AppSpacing.sm),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[
            if (loc != null)
              OutlinedButton.icon(
                key: ValueKey<String>('place_directions_${p.kind.name}'),
                onPressed: () => unawaited(_directions(loc)),
                icon: const Icon(Icons.directions_outlined),
                label: const Text(LocationCopy.directions),
              ),
            if (address != null)
              TextButton.icon(
                key: ValueKey<String>('place_copy_${p.kind.name}'),
                onPressed: () => unawaited(_copy(address)),
                icon: const Icon(Icons.copy_outlined),
                label: const Text(LocationCopy.copyAddress),
              ),
            if (isMember && _hasGps(p.kind)) _captureButton(p.kind, loc),
          ],
        ),
      ],
    );
  }

  /// A slim row: icon, name, subtitle, and the trailing actions.
  Widget _row({
    required PlaceKind kind,
    required String subtitle,
    required List<Widget> trailing,
    bool muted = false,
  }) => Padding(
    key: ValueKey<String>('place_row_${kind.name}'),
    padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
    child: Row(
      children: <Widget>[
        Icon(
          placeIcon(kind),
          color: muted ? AppColors.textSecondary : AppColors.primary,
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(kind.label, style: AppTextStyles.titleMd),
              Text(
                subtitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.bodySmTabular.copyWith(
                  color: muted
                      ? AppColors.textTertiary
                      : AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
        ...trailing,
      ],
    ),
  );

  Widget _placeRow(Place p, {required bool isMember}) {
    final loc = p.location;
    final address = p.address;
    const iconConstraints = BoxConstraints(
      minWidth: AppSizes.minTouchTarget,
      minHeight: AppSizes.minTouchTarget,
    );
    return _row(
      kind: p.kind,
      subtitle: address ?? LocationCopy.placeAccuracy(loc!),
      trailing: <Widget>[
        if (loc != null)
          IconButton(
            key: ValueKey<String>('place_directions_${p.kind.name}'),
            tooltip: LocationCopy.directions,
            constraints: iconConstraints,
            onPressed: () => unawaited(_directions(loc)),
            icon: const Icon(Icons.directions_outlined),
          )
        else if (address != null)
          IconButton(
            key: ValueKey<String>('place_copy_${p.kind.name}'),
            tooltip: LocationCopy.copyAddress,
            constraints: iconConstraints,
            onPressed: () => unawaited(_copy(address)),
            icon: const Icon(Icons.copy_outlined),
          ),
        if (isMember && _hasGps(p.kind)) _captureIcon(p.kind, loc),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.borrower;
    final role = ref.watch(currentRoleProvider);
    final isMember = role != null;
    final isOwner = role == Role.owner;
    final places = placesOf(b);
    final present = <PlaceKind>{for (final p in places) p.kind};
    final emptyGps = <PlaceKind>[
      for (final k in const <PlaceKind>[PlaceKind.office, PlaceKind.home])
        if (!present.contains(k)) k,
    ];
    return AppCard(
      key: const ValueKey<String>('places_card'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Row(
            children: <Widget>[
              const Expanded(
                child: Text(
                  LocationCopy.placesTitle,
                  style: AppTextStyles.titleMd,
                ),
              ),
              if (isOwner && places.isNotEmpty)
                TextButton(
                  key: const ValueKey<String>('places_edit'),
                  onPressed: () =>
                      unawaited(showBorrowerForm(context, existing: b)),
                  child: const Text(LocationCopy.edit),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          if (places.isEmpty) ...<Widget>[
            Text(
              LocationCopy.noPlaces,
              style: AppTextStyles.bodyMd.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            // Office and Home rows so a collector on site saves the point
            // as the right place (a shop is not a home).
            if (isMember) ...<Widget>[
              const SizedBox(height: AppSpacing.sm),
              for (final k in emptyGps)
                _row(
                  kind: k,
                  subtitle: LocationCopy.noLocationYet,
                  muted: true,
                  trailing: <Widget>[_captureIcon(k, null)],
                ),
            ],
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: <Widget>[
                if (isOwner)
                  TextButton.icon(
                    key: const ValueKey<String>('places_add'),
                    onPressed: () =>
                        unawaited(showBorrowerForm(context, existing: b)),
                    icon: const Icon(Icons.add_location_alt_outlined),
                    label: const Text(LocationCopy.addPlaces),
                  ),
              ],
            ),
          ] else ...<Widget>[
            _primaryBlock(places.first, isMember: isMember),
            if (places.length > 1 || (isMember && emptyGps.isNotEmpty))
              const Divider(height: AppSpacing.lg),
            for (final p in places.skip(1)) _placeRow(p, isMember: isMember),
            if (isMember)
              for (final k in emptyGps)
                _row(
                  kind: k,
                  subtitle: LocationCopy.noLocationYet,
                  muted: true,
                  trailing: <Widget>[_captureIcon(k, null)],
                ),
          ],
        ],
      ),
    );
  }
}
