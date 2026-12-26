import 'package:flutter/material.dart';

import '../theme/app_breakpoints.dart';

/// List-detail pattern.
///
/// compact / medium: single pane ([detail] when selected, else [list]).
/// expanded: a [listFlex] / [detailFlex] split (40/60 by default) with a
/// 1px divider; [emptyDetail] fills the right pane when nothing is
/// selected.
class ListDetailLayout extends StatelessWidget {
  const ListDetailLayout({
    required this.list,
    required this.emptyDetail,
    this.detail,
    this.listFlex = 2,
    this.detailFlex = 3,
    super.key,
  });

  final Widget list;
  final Widget? detail;
  final Widget emptyDetail;

  /// Flex of the list pane on expanded windows (default 2 of 5 = 40%).
  final int listFlex;

  /// Flex of the detail pane on expanded windows (default 3 of 5 = 60%).
  final int detailFlex;

  @override
  Widget build(BuildContext context) {
    if (WindowSize.of(context) != WindowSize.expanded) {
      return detail ?? list;
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Expanded(flex: listFlex, child: list),
        const VerticalDivider(),
        Expanded(flex: detailFlex, child: detail ?? emptyDetail),
      ],
    );
  }
}
