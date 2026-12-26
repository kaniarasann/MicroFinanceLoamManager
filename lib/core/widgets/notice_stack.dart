import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Shows the most important of several notices (e.g. `LedgerBanner`s)
/// inline, plus an "n more notices" row (>= 48dp) that reveals the rest in
/// place. [notices] are in priority order, most important first.
///
/// One notice renders just that notice; none renders nothing. With more
/// than one, the stack is announced as "3 notices. Most important: …"
/// using [semanticsLabel] (the first notice's text) when given.
class NoticeStack extends StatefulWidget {
  const NoticeStack({
    required this.notices,
    this.semanticsLabel,
    this.initiallyExpanded = false,
    super.key,
  });

  final List<Widget> notices;

  /// Plain-text summary of the first notice for screen readers.
  final String? semanticsLabel;

  /// Start with every notice shown.
  final bool initiallyExpanded;

  /// "1 more notice" / "2 more notices".
  static String moreLabel(int hidden) =>
      hidden == 1 ? '1 more notice' : '$hidden more notices';

  /// Collapse row label once the rest is shown.
  static const String fewerLabel = 'Show fewer notices';

  @override
  State<NoticeStack> createState() => _NoticeStackState();
}

class _NoticeStackState extends State<NoticeStack> {
  late bool _expanded = widget.initiallyExpanded;

  @override
  Widget build(BuildContext context) {
    final notices = widget.notices;
    if (notices.isEmpty) return const SizedBox.shrink();
    if (notices.length == 1) return notices.first;

    final count = notices.length;
    final label = widget.semanticsLabel == null
        ? '$count notices'
        : '$count notices. Most important: ${widget.semanticsLabel}';
    final rest = notices.sublist(1);
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: label,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          notices.first,
          AnimatedSize(
            duration: AppMotion.expand,
            curve: Curves.easeInOut,
            alignment: Alignment.topCenter,
            child: _expanded
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      for (final notice in rest) ...<Widget>[
                        const SizedBox(height: AppSpacing.sm),
                        notice,
                      ],
                    ],
                  )
                : const SizedBox(width: double.infinity),
          ),
          _ToggleRow(
            label: _expanded
                ? NoticeStack.fewerLabel
                : NoticeStack.moreLabel(rest.length),
            expanded: _expanded,
            onTap: () => setState(() => _expanded = !_expanded),
          ),
        ],
      ),
    );
  }
}

class _ToggleRow extends StatelessWidget {
  const _ToggleRow({
    required this.label,
    required this.expanded,
    required this.onTap,
  });

  final String label;
  final bool expanded;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: Semantics(
        button: true,
        expanded: expanded,
        child: InkWell(
          onTap: onTap,
          borderRadius: AppRadii.baseAll,
          highlightColor: AppColors.pressed,
          splashColor: AppColors.track,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: AppSizes.expandableHeader,
            ),
            child: Row(
              children: <Widget>[
                Icon(
                  expanded ? Icons.expand_less : Icons.expand_more,
                  size: AppSizes.iconMd,
                  color: AppColors.primary,
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    label,
                    style: AppTextStyles.labelLgTabular.copyWith(
                      color: AppColors.primary,
                    ),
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
