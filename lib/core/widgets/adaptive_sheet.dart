import 'package:flutter/material.dart';

import '../theme/app_breakpoints.dart';
import '../theme/app_theme.dart';

/// [selfScrolling]: the content scrolls itself (e.g. a body that scrolls
/// over a sticky footer) and gets bounded height, with no padding added.
Widget _sheetBody(
  BuildContext sheetContext,
  WidgetBuilder builder, {
  bool selfScrolling = false,
}) => Padding(
  padding: EdgeInsets.only(
    bottom: MediaQuery.viewInsetsOf(sheetContext).bottom,
  ),
  child: selfScrolling
      ? builder(sheetContext)
      : SingleChildScrollView(
          padding: AppInsets.sheet,
          child: builder(sheetContext),
        ),
);

Widget _dialogBody(
  BuildContext dialogContext,
  WidgetBuilder builder, {
  bool selfScrolling = false,
}) => Dialog(
  child: ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: AppSizes.dialogMaxWidth),
    child: selfScrolling
        ? builder(dialogContext)
        : SingleChildScrollView(
            padding: AppInsets.cardSpacious,
            child: builder(dialogContext),
          ),
  ),
);

/// Opens [builder]'s content as a modal bottom sheet (top radius 24) on
/// compact windows, or as a centred dialog (max width 560) on medium and
/// expanded windows. Used for Record Payment, Rollover, etc.
Future<T?> showAdaptiveSheet<T>(BuildContext context, WidgetBuilder builder) {
  if (WindowSize.of(context) == WindowSize.compact) {
    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (BuildContext c) => _sheetBody(c, builder),
    );
  }
  return showDialog<T>(
    context: context,
    builder: (BuildContext c) => _dialogBody(c, builder),
  );
}

/// The same adaptive presentation as [showAdaptiveSheet], as a router
/// [Page] (go_router `pageBuilder`), so a deep link such as
/// `/contracts/{id}/pay` opens as a sheet / dialog over the previous page.
class AdaptiveSheetPage<T> extends Page<T> {
  const AdaptiveSheetPage({
    required this.builder,
    this.selfScrolling = false,
    super.key,
    super.name,
  });

  final WidgetBuilder builder;

  /// The content brings its own scroll view and padding (it gets the
  /// sheet's bounded height), e.g. a form with a sticky Save footer.
  /// False (default): the content is wrapped in a padded scroll view.
  final bool selfScrolling;

  @override
  Route<T> createRoute(BuildContext context) {
    if (WindowSize.of(context) == WindowSize.compact) {
      return ModalBottomSheetRoute<T>(
        settings: this,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (BuildContext c) =>
            _sheetBody(c, builder, selfScrolling: selfScrolling),
      );
    }
    return DialogRoute<T>(
      context: context,
      settings: this,
      builder: (BuildContext c) =>
          _dialogBody(c, builder, selfScrolling: selfScrolling),
    );
  }
}
