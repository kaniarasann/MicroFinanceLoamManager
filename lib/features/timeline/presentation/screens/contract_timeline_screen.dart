import 'package:flutter/material.dart';

import '../../../../core/theme/app_breakpoints.dart';
import '../../../../core/theme/app_theme.dart';
import '../widgets/loan_timeline_view.dart';

/// `/contracts/{id}/timeline` (C-4): the loan's timeline full screen on
/// compact and medium windows. Expanded windows show the same view in the
/// loan detail's right pane instead. Owners and collectors.
class ContractTimelineScreen extends StatelessWidget {
  const ContractTimelineScreen({required this.contractId, super.key});

  final String contractId;

  @override
  Widget build(BuildContext context) {
    final margin = WindowSize.of(context).margin;
    return Scaffold(
      appBar: AppBar(title: const Text('Loan timeline')),
      body: SafeArea(
        top: false,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: AppSizes.formMaxWidth),
            child: LoanTimelineView(
              contractId: contractId,
              padding: EdgeInsets.fromLTRB(
                margin,
                AppSpacing.md,
                margin,
                AppSpacing.xl,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
