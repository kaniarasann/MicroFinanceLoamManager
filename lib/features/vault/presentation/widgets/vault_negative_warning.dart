import 'package:flutter/material.dart';

import '../../../../core/money/inr_format.dart';
import '../../../../core/time/civil_date.dart';
import '../../../../core/widgets/status_pill.dart';
import '../../../../domain/ledger/vault_ledger.dart';
import '../../../contracts/presentation/widgets/ledger_banner.dart';

/// B-3: an outflow would take an account below ₹0 on its date. A warning
/// (amber, icon + text), never a blocking error: Save stays enabled.
class VaultNegativeWarning extends StatelessWidget {
  const VaultNegativeWarning({
    required this.warning,
    required this.accountName,
    required this.on,
    super.key,
  });

  final NegativeBalanceWarning warning;
  final String accountName;
  final CivilDate on;

  @override
  Widget build(BuildContext context) => LedgerBanner(
    text:
        '$accountName has ${formatInr(warning.balance)} on '
        '${formatCivilDate(on)}. This takes it below ₹0, to '
        '${formatInr(warning.balanceAfter)}. You can still save.',
    kind: StatusKind.upcoming,
    icon: Icons.warning_amber_outlined,
  );
}
