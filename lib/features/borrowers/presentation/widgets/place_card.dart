import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../domain/models/models.dart';
import 'primary_place_pill.dart';

/// The icon of a place kind: briefcase (office), house (home), pin (other).
IconData placeIcon(PlaceKind kind) => switch (kind) {
  PlaceKind.office => Icons.work_outline,
  PlaceKind.home => Icons.home_outlined,
  PlaceKind.other => Icons.place_outlined,
};

/// One place in the borrower form: icon and title, then the "Primary"
/// pill ([isPrimary]) or a "Make primary" button ([onMakePrimary], shown
/// only when the place exists and is not primary), then [body].
class PlaceCard extends StatelessWidget {
  const PlaceCard({
    required this.kind,
    required this.exists,
    required this.isPrimary,
    required this.body,
    this.onMakePrimary,
    super.key,
  });

  final PlaceKind kind;
  final bool exists;
  final bool isPrimary;
  final VoidCallback? onMakePrimary;
  final Widget body;

  @override
  Widget build(BuildContext context) => AppCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Row(
          children: <Widget>[
            Icon(placeIcon(kind), color: AppColors.primary),
            const SizedBox(width: AppSpacing.sm),
            Expanded(child: Text(kind.label, style: AppTextStyles.titleMd)),
            if (exists && isPrimary)
              PrimaryPlacePill(
                key: ValueKey<String>('place_primary_${kind.name}'),
              )
            else if (exists)
              TextButton(
                key: ValueKey<String>('place_make_primary_${kind.name}'),
                onPressed: onMakePrimary,
                child: const Text('Make primary'),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        body,
      ],
    ),
  );
}
