import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';

/// The frame of Record payment (IA §7.3): [body] scrolls, [footer] (the
/// Save bar) stays pinned at the bottom of the sheet or dialog under a 1px
/// border, so Save is visible without scrolling on a 360×640 phone and at
/// 1.3× text.
///
/// Needs bounded height (an `AdaptiveSheetPage(selfScrolling: true)`);
/// with unbounded height it falls back to one plain column.
class PaymentSheetFrame extends StatelessWidget {
  const PaymentSheetFrame({
    required this.body,
    required this.footer,
    super.key,
  });

  final Widget body;
  final Widget footer;

  @override
  Widget build(BuildContext context) {
    final bar = DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: Padding(padding: AppInsets.sheetFooter, child: footer),
    );
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final scroll = SingleChildScrollView(
          key: const ValueKey<String>('record_payment_body'),
          padding: AppInsets.sheetBody,
          child: body,
        );
        if (!constraints.hasBoundedHeight) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Padding(padding: AppInsets.sheetBody, child: body),
              bar,
            ],
          );
        }
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Flexible(child: scroll),
            bar,
          ],
        );
      },
    );
  }
}
