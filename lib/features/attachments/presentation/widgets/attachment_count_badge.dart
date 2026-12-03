import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../attachment_copy.dart';

/// A paperclip and a tabular count ("📎 3") on a payment row. Nothing when
/// [count] is 0.
class AttachmentCountBadge extends StatelessWidget {
  const AttachmentCountBadge({required this.count, super.key});

  final int count;

  @override
  Widget build(BuildContext context) {
    if (count <= 0) return const SizedBox.shrink();
    return Semantics(
      label: AttachmentCopy.countSemantics(count),
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const Icon(
            Icons.attach_file,
            size: AppSizes.iconSm,
            color: AppColors.textSecondary,
          ),
          const SizedBox(width: AppSpacing.xxs),
          Text(
            '$count',
            style: AppTextStyles.labelMdTabular.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}
