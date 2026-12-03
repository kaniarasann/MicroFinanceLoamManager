import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/location/location_service.dart';
import '../../../../core/platform/maps_launcher.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../domain/models/models.dart';
import '../../../company/application/company_providers.dart';
import '../../application/borrower_providers.dart';
import '../location_copy.dart';
import 'borrower_form.dart' show BorrowerCopy;
import 'location_notice.dart';

/// The profile's Location row: when it was saved, its accuracy and who
/// saved it, Directions (Google Maps, any maps app as fallback), and
/// Set / Update location for every member (collectors included: it is
/// the one borrower write they may make).
class BorrowerLocationRow extends ConsumerStatefulWidget {
  const BorrowerLocationRow({required this.borrower, super.key});

  final Borrower borrower;

  @override
  ConsumerState<BorrowerLocationRow> createState() =>
      _BorrowerLocationRowState();
}

class _BorrowerLocationRowState extends ConsumerState<BorrowerLocationRow> {
  bool _busy = false;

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

  Future<void> _set() async {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    final actions = ref.read(borrowerActionsProvider);
    setState(() => _busy = true);
    try {
      final capture = await actions.captureLocation();
      final location = capture.location;
      if (location == null) {
        messenger?.showSnackBar(_failureSnack(capture.result, actions));
        return;
      }
      final outcome = await actions.setLocation(widget.borrower, location);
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
      if (mounted) setState(() => _busy = false);
    }
  }

  SnackBar _failureSnack(LocationResult result, BorrowerActions actions) {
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
        onPressed: () => unawaited(_set()),
      ),
    };
    return SnackBar(
      content: Text(LocationCopy.failure(result) ?? LocationCopy.timeout),
      action: action,
    );
  }

  @override
  Widget build(BuildContext context) {
    final location = widget.borrower.location;
    final isMember = ref.watch(currentRoleProvider) != null;
    return AppCard(
      key: const ValueKey<String>('borrower_location_row'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Icon(
                location == null
                    ? Icons.location_off_outlined
                    : Icons.location_on_outlined,
                size: AppSizes.iconMd,
                color: location == null
                    ? AppColors.textSecondary
                    : AppColors.primary,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    const Text(
                      LocationCopy.rowTitle,
                      style: AppTextStyles.titleMd,
                    ),
                    Text(
                      location == null
                          ? LocationCopy.noLocation
                          : LocationCopy.savedSummary(location),
                      key: const ValueKey<String>('borrower_location_summary'),
                      style: AppTextStyles.bodyMdTabular.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (location != null && location.isPoorAccuracy) ...<Widget>[
            const SizedBox(height: AppSpacing.sm),
            LocationNotice(
              key: const ValueKey<String>('borrower_location_low_accuracy'),
              icon: Icons.warning_amber_rounded,
              color: AppColors.upcoming,
              textColor: AppColors.textPrimary,
              text: LocationCopy.lowAccuracy(location),
            ),
          ],
          if (location != null || isMember) ...<Widget>[
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                if (location != null)
                  FilledButton.icon(
                    key: const ValueKey<String>('borrower_directions'),
                    onPressed: () => unawaited(_directions(location)),
                    icon: const Icon(Icons.directions_outlined),
                    label: const Text(LocationCopy.directions),
                  ),
                if (isMember)
                  OutlinedButton.icon(
                    key: const ValueKey<String>('borrower_set_location'),
                    onPressed: _busy ? null : () => unawaited(_set()),
                    icon: _busy
                        ? const SizedBox.square(
                            dimension: AppSizes.iconSm,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.my_location),
                    label: Text(
                      location == null
                          ? LocationCopy.setLocation
                          : LocationCopy.updateLocation,
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
