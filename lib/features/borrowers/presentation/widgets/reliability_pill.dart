import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_theme.dart';
import '../../application/reliability_providers.dart';
import '../reliability_visuals.dart';

/// The borrower list's compact score badge (D-3, Stitch P4c): band icon +
/// "86%", or "New" for a new borrower. Exactly one `bodySm` line tall, so
/// the row height does not change.
///
/// Computed lazily: only a row that is built (visible in the lazy list)
/// watches its `borrowerReliabilityProvider`, and the provider is
/// auto-disposed when the row scrolls away. While it loads, or when the
/// score is unavailable, nothing is shown (the list never waits for it).
class ReliabilityPill extends ConsumerWidget {
  const ReliabilityPill({required this.borrowerId, super.key});

  final String borrowerId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(borrowerReliabilityProvider(borrowerId)).value?.score;
    if (s == null) return const SizedBox.shrink();
    final kind = ReliabilityCopy.bandKind(s.band);
    final percent = s.percent;
    final text = percent == null
        ? ReliabilityCopy.newBorrowerShort
        : '$percent%';
    final semantics = percent == null
        ? 'Reliability: new borrower'
        : 'Reliability $percent%, ${ReliabilityCopy.bandLabel(s.band)}';
    return Semantics(
      key: ValueKey<String>('reliability_pill_$borrowerId'),
      label: semantics,
      child: ExcludeSemantics(
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: kind.tint,
            borderRadius: AppRadii.fullAll,
          ),
          child: Padding(
            padding: AppInsets.scoreBadge,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(
                  ReliabilityCopy.bandIcon(s.band),
                  size: AppSizes.scoreBadgeIcon,
                  color: kind.foreground,
                ),
                const SizedBox(width: AppSpacing.xs),
                Text(
                  text,
                  maxLines: 1,
                  style: AppTextStyles.labelMdStrongTabular.copyWith(
                    color: kind.foreground,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
