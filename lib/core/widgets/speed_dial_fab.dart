import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// One labelled mini-action of a [SpeedDialFab].
class SpeedDialAction {
  const SpeedDialAction({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.key,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  /// Key of the rendered mini-action row (lets tests and callers find it).
  final Key? key;
}

/// Navy 56dp FAB that opens a column of labelled mini-actions (a white
/// label chip plus a white, bordered 48dp button, the whole row tappable)
/// over a scrim.
///
/// The caller passes only the actions the role allows: none shows no FAB;
/// one shows a plain extended FAB with that action's icon and label. The
/// dial closes on a scrim tap, the back button or an action tap. It is
/// announced as "Actions" with a collapsed / expanded state.
class SpeedDialFab extends StatefulWidget {
  const SpeedDialFab({
    required this.actions,
    this.semanticsLabel = 'Actions',
    this.heroTag,
    this.scrimClearOf,
    super.key,
  });

  final List<SpeedDialAction> actions;

  /// A widget the scrim must leave uncovered, such as a sticky
  /// PrimaryActionBar under the FAB: the scrim stops at that widget's top
  /// edge, so it stays visible and tappable. Null (the default) covers the
  /// whole overlay.
  final GlobalKey? scrimClearOf;

  /// Label of the main button (its state is announced separately).
  final String semanticsLabel;

  /// Hero tag of the main button (see [FloatingActionButton.heroTag]).
  final Object? heroTag;

  @override
  State<SpeedDialFab> createState() => _SpeedDialFabState();
}

class _SpeedDialFabState extends State<SpeedDialFab>
    with SingleTickerProviderStateMixin {
  final OverlayPortalController _portal = OverlayPortalController();
  final LayerLink _link = LayerLink();
  late final AnimationController _anim;
  bool _open = false;

  /// Bottom gap of the scrim (see [SpeedDialFab.scrimClearOf]).
  double _scrimInset = 0;

  @override
  void initState() {
    super.initState();
    _anim = AnimationController(vsync: this, duration: AppMotion.speedDial);
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  /// Distance from the overlay's bottom edge up to the top of
  /// [SpeedDialFab.scrimClearOf], measured when the dial opens.
  double _clearInset() {
    final target = widget.scrimClearOf?.currentContext?.findRenderObject();
    final overlay = Overlay.maybeOf(context)?.context.findRenderObject();
    if (target is! RenderBox ||
        overlay is! RenderBox ||
        !target.hasSize ||
        !overlay.hasSize) {
      return 0;
    }
    final top = target.localToGlobal(Offset.zero, ancestor: overlay).dy;
    final height = overlay.size.height;
    return (height - top).clamp(0.0, height);
  }

  void _show() {
    setState(() {
      _open = true;
      _scrimInset = _clearInset();
    });
    _portal.show();
    _anim.forward();
  }

  Future<void> _hide() async {
    if (!_open) return;
    setState(() => _open = false);
    await _anim.reverse();
    if (mounted && !_open) _portal.hide();
  }

  void _run(SpeedDialAction action) {
    _hide();
    action.onPressed();
  }

  @override
  Widget build(BuildContext context) {
    final actions = widget.actions;
    if (actions.isEmpty) return const SizedBox.shrink();
    if (actions.length == 1) {
      final only = actions.single;
      return FloatingActionButton.extended(
        key: only.key,
        heroTag: widget.heroTag,
        onPressed: only.onPressed,
        icon: Icon(only.icon),
        label: Text(
          only.label,
          // labelLg carries textPrimary; the FAB label must stay white on navy.
          style: AppTextStyles.labelLg.copyWith(color: AppColors.onPrimary),
        ),
      );
    }
    return PopScope(
      canPop: !_open,
      onPopInvokedWithResult: (bool didPop, Object? _) {
        if (!didPop) _hide();
      },
      child: OverlayPortal(
        controller: _portal,
        overlayChildBuilder: _overlay,
        child: CompositedTransformTarget(
          link: _link,
          // While open, the copy above the scrim is the one announced.
          child: ExcludeSemantics(
            excluding: _open,
            child: _MainButton(
              open: _open,
              label: widget.semanticsLabel,
              heroTag: widget.heroTag,
              onPressed: _open ? _hide : _show,
            ),
          ),
        ),
      ),
    );
  }

  Widget _overlay(BuildContext context) {
    final fade = CurvedAnimation(parent: _anim, curve: Curves.easeOut);
    return Stack(
      children: <Widget>[
        Positioned(
          left: 0,
          top: 0,
          right: 0,
          bottom: _scrimInset,
          child: FadeTransition(
            opacity: fade,
            child: Semantics(
              label: 'Close actions',
              button: true,
              child: GestureDetector(
                key: const ValueKey<String>('speed_dial_scrim'),
                behavior: HitTestBehavior.opaque,
                onTap: _hide,
                child: const ColoredBox(color: AppColors.scrim),
              ),
            ),
          ),
        ),
        CompositedTransformFollower(
          link: _link,
          showWhenUnlinked: false,
          targetAnchor: Alignment.bottomRight,
          followerAnchor: Alignment.bottomRight,
          child: FadeTransition(
            opacity: fade,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: <Widget>[
                for (final action in widget.actions) ...<Widget>[
                  _MiniAction(action: action, onTap: () => _run(action)),
                  const SizedBox(height: AppSpacing.sm),
                ],
                const SizedBox(height: AppSpacing.xs),
                // Same button above the scrim, so it closes the dial.
                _MainButton(
                  open: _open,
                  label: widget.semanticsLabel,
                  onPressed: _hide,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _MainButton extends StatelessWidget {
  const _MainButton({
    required this.open,
    required this.label,
    required this.onPressed,
    this.heroTag,
  });

  final bool open;
  final String label;
  final VoidCallback onPressed;
  final Object? heroTag;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      expanded: open,
      label: label,
      excludeSemantics: true,
      onTap: onPressed,
      child: SizedBox.square(
        dimension: AppSizes.fab,
        child: FloatingActionButton(
          heroTag: heroTag,
          onPressed: onPressed,
          child: AnimatedRotation(
            turns: open ? 0.125 : 0,
            duration: AppMotion.speedDial,
            child: const Icon(Icons.add),
          ),
        ),
      ),
    );
  }
}

class _MiniAction extends StatelessWidget {
  const _MiniAction({required this.action, required this.onTap});

  final SpeedDialAction action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      key: action.key,
      button: true,
      label: action.label,
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: AppColors.transparent,
        child: InkWell(
          onTap: onTap,
          customBorder: const StadiumBorder(),
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: AppSizes.speedDialAction,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: AppRadii.fullAll,
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Padding(
                    padding: AppInsets.speedDialLabel,
                    child: Text(action.label, style: AppTextStyles.labelLg),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm + AppSpacing.xs),
                // Centred under the 56dp main button.
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: (AppSizes.fab - AppSizes.speedDialAction) / 2,
                  ),
                  child: Container(
                    width: AppSizes.speedDialAction,
                    height: AppSizes.speedDialAction,
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      shape: BoxShape.circle,
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Icon(
                      action.icon,
                      size: AppSizes.iconMd,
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
