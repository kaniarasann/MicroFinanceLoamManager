import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'app_card.dart';

/// Collapsible card section: an [AppCard] whose header (a
/// [SectionHeader]-style title, an optional tabular [summary] or
/// [trailing] widget and a chevron) opens and closes the [child] with an
/// animated size. The header is at least 48dp tall and is announced as a
/// button with an expanded / collapsed state.
///
/// Uncontrolled by default ([initiallyExpanded]). Pass [expanded] to
/// control it from outside (e.g. Record payment opens the section that
/// holds an invalid field); taps then only call [onExpandedChanged].
/// A collapsed body stays mounted (offstage), so its fields keep their
/// state.
class DetailSection extends StatefulWidget {
  const DetailSection({
    required this.title,
    required this.child,
    this.summary,
    this.trailing,
    this.initiallyExpanded = false,
    this.expanded,
    this.onExpandedChanged,
    this.padding = AppCardPadding.compact,
    this.onAnimationEnd,
    this.bordered = true,
    super.key,
  });

  /// False renders a slim row with no card of its own (a `titleMd` title and
  /// the `AppInsets.settingsRow` inset), for several sections stacked in
  /// one card with dividers. True (the default) is the [AppCard] section.
  final bool bordered;

  final String title;
  final Widget child;

  /// Short count or summary beside the title (e.g. "3", "₹12,000"),
  /// rendered with tabular figures.
  final String? summary;

  /// Custom trailing widget; takes precedence over [summary].
  final Widget? trailing;

  /// Initial state when uncontrolled ([expanded] is null).
  final bool initiallyExpanded;

  /// Controlled mode: the current state. Null = uncontrolled.
  final bool? expanded;

  /// Called with the requested state on every header tap.
  final ValueChanged<bool>? onExpandedChanged;

  final AppCardPadding padding;

  /// Called when an open / close size animation finishes (e.g. to scroll
  /// to a field inside the section once it has its final position).
  final VoidCallback? onAnimationEnd;

  @override
  State<DetailSection> createState() => _DetailSectionState();
}

class _DetailSectionState extends State<DetailSection> {
  late bool _expanded = widget.initiallyExpanded;

  bool get _isExpanded => widget.expanded ?? _expanded;

  void _toggle() {
    final next = !_isExpanded;
    if (widget.expanded == null) setState(() => _expanded = next);
    widget.onExpandedChanged?.call(next);
  }

  @override
  Widget build(BuildContext context) {
    final expanded = _isExpanded;
    final trailing =
        widget.trailing ??
        (widget.summary == null
            ? null
            : Text(
                widget.summary!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.bodyMdTabular.copyWith(
                  color: AppColors.textSecondary,
                ),
              ));
    final header = Semantics(
      button: true,
      expanded: expanded,
      child: InkWell(
        onTap: _toggle,
        borderRadius: AppRadii.baseAll,
        highlightColor: AppColors.pressed,
        splashColor: AppColors.track,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: AppSizes.expandableHeader,
          ),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    widget.title,
                    style: widget.bordered
                        ? AppTextStyles.headlineSm
                        : AppTextStyles.titleMd,
                  ),
                ),
              ),
              if (trailing != null) ...<Widget>[
                const SizedBox(width: AppSpacing.sm),
                Flexible(child: trailing),
              ],
              const SizedBox(width: AppSpacing.xs),
              AnimatedRotation(
                turns: expanded ? 0.5 : 0,
                duration: AppMotion.expand,
                child: const ExcludeSemantics(
                  child: Icon(
                    Icons.expand_more,
                    size: AppSizes.iconMd,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        MergeSemantics(child: header),
        AnimatedSize(
          duration: AppMotion.expand,
          curve: Curves.easeInOut,
          onEnd: widget.onAnimationEnd,
          alignment: Alignment.topCenter,
          child: Visibility(
            visible: expanded,
            maintainState: true,
            child: Padding(
              padding: const EdgeInsets.only(top: AppSpacing.sm),
              child: widget.child,
            ),
          ),
        ),
      ],
    );
    if (!widget.bordered) {
      return Padding(padding: AppInsets.settingsRow, child: body);
    }
    return AppCard(padding: widget.padding, child: body);
  }
}
