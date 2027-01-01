import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/location/location_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../domain/models/models.dart';
import '../../application/borrower_providers.dart';
import '../location_copy.dart';
import 'location_notice.dart';

/// The borrower form's optional location: "Use my current location",
/// the captured state ("Location captured · ±N m" + IST time), a low
/// accuracy warning (still savable), each failure with its action, and
/// Recapture / Clear. The borrower can always be saved without one.
class LocationCaptureField extends ConsumerStatefulWidget {
  const LocationCaptureField({
    required this.initial,
    required this.onChanged,
    this.enabled = true,
    this.keyPrefix = '',
    this.label = LocationCopy.fieldLabel,
    this.framed = true,
    super.key,
  });

  /// The stored location when editing (null for none).
  final BorrowerLocation? initial;

  /// The new value after a capture or Clear (null = no location).
  final ValueChanged<BorrowerLocation?> onChanged;

  /// False while the form saves.
  final bool enabled;

  /// Prefix of every key inside (`office_` → `office_location_use_current`),
  /// so two fields can sit in one form. Empty keeps the original keys.
  final String keyPrefix;

  /// The label above the field; null shows none (a place card titles it).
  final String? label;

  /// False inside a card that already frames it (a borrower place card).
  final bool framed;

  @override
  ConsumerState<LocationCaptureField> createState() =>
      _LocationCaptureFieldState();
}

class _LocationCaptureFieldState extends ConsumerState<LocationCaptureField> {
  BorrowerLocation? _value;
  LocationResult? _failure;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _value = widget.initial;
  }

  Future<void> _capture() async {
    setState(() {
      _busy = true;
      _failure = null;
    });
    LocationCapture? capture;
    try {
      capture = await ref.read(borrowerActionsProvider).captureLocation();
    } on Object {
      capture = null;
    }
    if (!mounted) return;
    final location = capture?.location;
    setState(() {
      _busy = false;
      if (location != null) {
        _value = location;
      } else {
        _failure = capture?.result ?? const LocationTimeout();
      }
    });
    if (location != null) widget.onChanged(location);
  }

  void _clear() {
    setState(() {
      _value = null;
      _failure = null;
    });
    widget.onChanged(null);
  }

  @override
  Widget build(BuildContext context) {
    final value = _value;
    final failure = _failure;
    final failureText = failure == null ? null : LocationCopy.failure(failure);
    final enabled = widget.enabled && !_busy;
    final actions = ref.read(borrowerActionsProvider);

    final buttons = <Widget>[
      if (value == null && failure == null)
        OutlinedButton.icon(
          key: ValueKey<String>('${widget.keyPrefix}location_use_current'),
          onPressed: enabled ? () => unawaited(_capture()) : null,
          icon: const Icon(Icons.my_location),
          label: const Text(LocationCopy.useCurrent),
        ),
      if (failure != null)
        OutlinedButton.icon(
          key: ValueKey<String>('${widget.keyPrefix}location_try_again'),
          onPressed: enabled ? () => unawaited(_capture()) : null,
          icon: const Icon(Icons.refresh),
          label: const Text(LocationCopy.tryAgain),
        ),
      if (failure is LocationDeniedForever)
        TextButton(
          key: ValueKey<String>('${widget.keyPrefix}location_open_settings'),
          onPressed: enabled
              ? () => unawaited(actions.openAppSettings())
              : null,
          child: const Text(LocationCopy.openSettings),
        ),
      if (failure is LocationServicesOff)
        TextButton(
          key: ValueKey<String>(
            '${widget.keyPrefix}location_open_location_settings',
          ),
          onPressed: enabled
              ? () => unawaited(actions.openLocationSettings())
              : null,
          child: const Text(LocationCopy.openLocationSettings),
        ),
      if (value != null && failure == null)
        OutlinedButton.icon(
          key: ValueKey<String>('${widget.keyPrefix}location_recapture'),
          onPressed: enabled ? () => unawaited(_capture()) : null,
          icon: const Icon(Icons.refresh),
          label: Text(
            value.isPoorAccuracy
                ? LocationCopy.tryAgain
                : LocationCopy.recapture,
          ),
        ),
      if (value != null)
        TextButton(
          key: ValueKey<String>('${widget.keyPrefix}location_clear'),
          onPressed: enabled ? _clear : null,
          child: const Text(LocationCopy.clear),
        ),
    ];

    Widget frame(Widget child) =>
        widget.framed ? AppCard(child: child) : child;

    return Column(
      key: ValueKey<String>('${widget.keyPrefix}location_capture_field'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (widget.label != null) ...<Widget>[
          Text(
            widget.label!,
            style: AppTextStyles.labelMd.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
        ],
        frame(
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (value != null) ...<Widget>[
                Row(
                  key: ValueKey<String>('${widget.keyPrefix}location_status'),
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    const Icon(
                      Icons.location_on,
                      size: AppSizes.iconMd,
                      color: AppColors.collected,
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            LocationCopy.captured(value),
                            style: AppTextStyles.bodyMdTabular.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            LocationCopy.capturedAt(value.capturedAt),
                            style: AppTextStyles.bodySmTabular.copyWith(
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (value.isPoorAccuracy) ...<Widget>[
                  const SizedBox(height: AppSpacing.sm),
                  LocationNotice(
                    key: ValueKey<String>(
                      '${widget.keyPrefix}location_low_accuracy',
                    ),
                    icon: Icons.warning_amber_rounded,
                    color: AppColors.upcoming,
                    textColor: AppColors.textPrimary,
                    text: LocationCopy.lowAccuracy(value),
                  ),
                ],
              ],
              if (_busy) ...<Widget>[
                if (value != null) const SizedBox(height: AppSpacing.sm),
                Row(
                  key: ValueKey<String>('${widget.keyPrefix}location_busy'),
                  children: const <Widget>[
                    SizedBox.square(
                      dimension: AppSizes.iconSm,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        LocationCopy.capturing,
                        style: AppTextStyles.bodyMd,
                      ),
                    ),
                  ],
                ),
              ],
              if (failureText != null) ...<Widget>[
                if (value != null) const SizedBox(height: AppSpacing.sm),
                LocationNotice(
                  key: ValueKey<String>('${widget.keyPrefix}location_error'),
                  icon: Icons.location_off_outlined,
                  color: AppColors.overdue,
                  text: failureText,
                ),
              ],
              if (value != null || _busy || failureText != null)
                const SizedBox(height: AppSpacing.sm),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: buttons,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
