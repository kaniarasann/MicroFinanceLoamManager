import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/time/today_provider.dart';
import '../../../../domain/models/models.dart';
import '../../../company/application/company_providers.dart';
import '../../../promises/application/promise_providers.dart';
import '../../application/contract_notices.dart';
import '../../application/contract_providers.dart';
import '../../application/onboarding_resumer.dart';
import 'contract_notice_list.dart';

/// Loan detail's single status area: reads the providers the legacy
/// banners read, ranks them with [contractNoticesFor] and renders them as a
/// [ContractNoticeList]. Compact windows show the top notice and "n more";
/// [expanded] shows them all.
class ContractNoticeStack extends ConsumerWidget {
  const ContractNoticeStack({
    required this.view,
    this.expanded = false,
    super.key,
  });

  final ContractView view;

  /// Start with every notice shown (expanded windows).
  final bool expanded;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = view.contract;
    final role = ref.watch(currentRoleProvider) ?? Role.collector;
    final promise = ref.watch(contractPromiseViewProvider(c.id));
    final to = c.rolledOverToContractId;
    final from = c.rolledOverFromContractId;
    final queuePending =
        ref.watch(onboardingQueueProvider(c.id)).value?.isPending ?? false;
    List<ContractNotice> notices({required bool confirmed}) =>
        contractNoticesFor(
          view,
          role: role,
          today: ref.watch(todayProvider),
          promise: promise,
          uid: ref.watch(currentUidProvider),
          rolledOverTo: to == null
              ? null
              : ref.watch(contractDocProvider(to)).value,
          rolledOverFrom: from == null
              ? null
              : ref.watch(contractDocProvider(from)).value,
          onboardingQueuePending: queuePending,
          transactionsConfirmed: confirmed,
        );
    var list = notices(confirmed: false);
    // Only a repairable onboarding gap listens for the server ack (as the
    // legacy banner did).
    if (list.any(
      (ContractNotice n) =>
          n.action?.type == NoticeActionType.addMissingOnboardingPayment,
    )) {
      final confirmed =
          ref.watch(contractTransactionsConfirmedProvider(c.id)).value ?? false;
      if (confirmed) list = notices(confirmed: true);
    }
    return ContractNoticeList(
      view: view,
      notices: list,
      promise: promise,
      expanded: expanded,
    );
  }
}
