import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// One action of a [PrimaryActionBar]: icon, label and callback. A
/// [destructive] action renders in terracotta (with its label, so colour
/// is never the only signal). A null [onPressed] disables it.
class BarAction {
  const BarAction({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.destructive = false,
    this.key,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final bool destructive;

  /// Key of the rendered button or menu item (lets tests and callers find
  /// one action).
  final Key? key;
}

/// One primary filled button (navy, 48 tall, radius 8, no shadow, from
/// [AppTheme]) plus an optional ⋮ overflow menu of [secondary] actions.
/// [BarAction.destructive] applies to overflow items only.
///
/// The caller passes only the actions the current role allows; with no
/// [secondary] actions the overflow button is not shown.
class PrimaryActionBar extends StatelessWidget {
  const PrimaryActionBar({
    required BarAction this.primary,
    this.secondary = const <BarAction>[],
    this.fillWidth = true,
    this.overflowTooltip = 'More actions',
    this.overflowKey,
    super.key,
  });

  /// Only the ⋮ overflow, end-aligned: a screen whose primary action does
  /// not apply right now (e.g. a closed loan) keeps its secondary actions
  /// in the same place. Renders nothing when [secondary] is empty.
  const PrimaryActionBar.overflowOnly({
    required this.secondary,
    this.overflowTooltip = 'More actions',
    this.overflowKey,
    super.key,
  }) : primary = null,
       fillWidth = false;

  /// Key of the ⋮ overflow button.
  final Key? overflowKey;

  /// Null for [PrimaryActionBar.overflowOnly].
  final BarAction? primary;
  final List<BarAction> secondary;

  /// Stretch the primary button across the bar (compact). False keeps its
  /// natural width (expanded, inline under a header).
  final bool fillWidth;

  /// Tooltip and semantics label of the overflow button.
  final String overflowTooltip;

  @override
  Widget build(BuildContext context) {
    final primary = this.primary;
    if (primary == null) {
      if (secondary.isEmpty) return const SizedBox.shrink();
      return Align(
        alignment: AlignmentDirectional.centerEnd,
        child: _Overflow(
          actions: secondary,
          tooltip: overflowTooltip,
          buttonKey: overflowKey,
        ),
      );
    }
    final button = FilledButton.icon(
      key: primary.key,
      onPressed: primary.onPressed,
      icon: Icon(primary.icon),
      label: Text(primary.label, maxLines: 1, overflow: TextOverflow.ellipsis),
    );
    return Row(
      mainAxisSize: fillWidth ? MainAxisSize.max : MainAxisSize.min,
      children: <Widget>[
        if (fillWidth) Expanded(child: button) else Flexible(child: button),
        if (secondary.isNotEmpty) ...<Widget>[
          const SizedBox(width: AppSpacing.sm),
          _Overflow(
            actions: secondary,
            tooltip: overflowTooltip,
            buttonKey: overflowKey,
          ),
        ],
      ],
    );
  }
}

class _Overflow extends StatefulWidget {
  const _Overflow({
    required this.actions,
    required this.tooltip,
    this.buttonKey,
  });

  final List<BarAction> actions;
  final String tooltip;
  final Key? buttonKey;

  @override
  State<_Overflow> createState() => _OverflowState();
}

class _OverflowState extends State<_Overflow> {
  final MenuController _menu = MenuController();

  /// True while the menu is open: system back then closes only the menu
  /// (MenuAnchor's overlay takes no part in route popping by itself).
  bool _open = false;

  void _setOpen(bool open) {
    if (mounted && _open != open) setState(() => _open = open);
  }

  /// Where the menu opens, relative to the ⋮ button's top-left: under the
  /// button with its right edge on the button's right edge, shifted only as
  /// far as needed to keep [AppInsets.menuReserved] from both screen edges.
  /// MenuAnchor would otherwise push a menu that does not fit flush against
  /// the screen edge (or off the other side), so the panel has a known
  /// width ([AppSizes.menuWidth], or the screen less the reserve) and the
  /// position is computed here. Null (MenuAnchor's default) if the button
  /// or overlay cannot be measured.
  Offset? _menuPosition(BuildContext context) {
    final button = context.findRenderObject();
    final overlay = Overlay.maybeOf(context)?.context.findRenderObject();
    if (button is! RenderBox || overlay is! RenderBox) return null;
    if (!button.hasSize || !overlay.hasSize) return null;
    final rect =
        button.localToGlobal(Offset.zero, ancestor: overlay) & button.size;
    final screen = overlay.size.width;
    const reserve = AppInsets.menuReserved;
    final room = screen - reserve.horizontal;
    final width = room < AppSizes.menuWidth ? room : AppSizes.menuWidth;
    final maxLeft = screen - reserve.right - width;
    var left = rect.right - width;
    if (left > maxLeft) left = maxLeft;
    if (left < reserve.left) left = reserve.left;
    return Offset(left - rect.left, rect.height + AppSpacing.xs);
  }

  @override
  Widget build(BuildContext context) {
    final actions = widget.actions;
    return PopScope(
      canPop: !_open,
      onPopInvokedWithResult: (bool didPop, Object? _) {
        if (!didPop && _open) _menu.close();
      },
      child: _anchor(actions),
    );
  }

  Widget _anchor(List<BarAction> actions) {
    return MenuAnchor(
      controller: _menu,
      onOpen: () => _setOpen(true),
      onClose: () => _setOpen(false),
      // Used only when the menu flips above the button (no room below).
      alignmentOffset: const Offset(0, AppSpacing.xs),
      // Never wider than the screen less 16dp on each side.
      reservedPadding: AppInsets.menuReserved,
      // Honour the fixed width (the default lets the panel grow to its
      // natural width), so long labels ellipsize instead.
      crossAxisUnconstrained: false,
      style: const MenuStyle(
        backgroundColor: WidgetStatePropertyAll<Color>(AppColors.surface),
        surfaceTintColor: WidgetStatePropertyAll<Color>(AppColors.transparent),
        shadowColor: WidgetStatePropertyAll<Color>(AppColors.shadow),
        side: WidgetStatePropertyAll<BorderSide>(
          BorderSide(color: AppColors.border),
        ),
        shape: WidgetStatePropertyAll<OutlinedBorder>(
          RoundedRectangleBorder(borderRadius: AppRadii.mdAll),
        ),
        // A known width lets [_menuPosition] keep the panel on screen; the
        // overlay's reserve shrinks it on a narrow screen.
        fixedSize: WidgetStatePropertyAll<Size>(
          Size.fromWidth(AppSizes.menuWidth),
        ),
      ),
      menuChildren: <Widget>[
        for (final action in actions)
          MenuItemButton(
            key: action.key,
            onPressed: action.onPressed,
            style: MenuItemButton.styleFrom(
              minimumSize: const Size(
                AppSizes.minTouchTarget,
                AppSizes.minTouchTarget,
              ),
              foregroundColor: action.destructive
                  ? AppColors.overdue
                  : AppColors.textPrimary,
              iconColor: action.destructive
                  ? AppColors.overdue
                  : AppColors.textSecondary,
              textStyle: AppTextStyles.bodyMd,
            ),
            leadingIcon: Icon(action.icon, size: AppSizes.iconMd),
            child: Text(
              action.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
      builder:
          (BuildContext context, MenuController controller, Widget? child) {
            return IconButton.outlined(
              key: widget.buttonKey,
              tooltip: widget.tooltip,
              onPressed: () => controller.isOpen
                  ? controller.close()
                  : controller.open(position: _menuPosition(context)),
              style: IconButton.styleFrom(
                foregroundColor: AppColors.textPrimary,
                backgroundColor: AppColors.surface,
                side: const BorderSide(color: AppColors.border),
                shape: const RoundedRectangleBorder(
                  borderRadius: AppRadii.baseAll,
                ),
                fixedSize: const Size(
                  AppSizes.buttonHeight,
                  AppSizes.buttonHeight,
                ),
              ),
              icon: const Icon(Icons.more_vert),
            );
          },
    );
  }
}
