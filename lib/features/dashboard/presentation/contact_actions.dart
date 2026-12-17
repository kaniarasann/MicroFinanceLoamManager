import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/time/today_provider.dart';
import '../../../domain/ledger/ledger.dart';
import '../../../domain/models/models.dart';
import '../../borrowers/application/borrower_providers.dart';
import '../../borrowers/application/reminder_message.dart';
import '../../borrowers/presentation/widgets/borrower_number_picker.dart';
import '../../borrowers/presentation/widgets/borrower_profile_view.dart'
    show ContactCopy;
import '../../company/application/company_providers.dart';
import '../../contracts/application/ledger_providers.dart';

/// The extra numbers of [borrowerId] from the (cached, live) borrower list,
/// for a row that only carries the denormalised main number. Call from
/// `build` so the row rebuilds once the list loads. Null while it loads,
/// when it failed, or when the borrower is not in it (archived): the
/// actions then use the main number only.
List<BorrowerPhone>? watchOtherPhones(WidgetRef ref, String borrowerId) {
  final all = ref.watch(borrowersProvider).value;
  if (all == null) return null;
  for (final b in all) {
    if (b.id == borrowerId) return b.otherPhones;
  }
  return null;
}

/// Opens the dialer for [phoneE164], or (when the borrower has [others])
/// for the number picked in [pickBorrowerNumber]; a snackbar explains a
/// failure.
Future<void> callBorrower(
  BuildContext context,
  WidgetRef ref,
  String phoneE164, {
  List<BorrowerPhone>? others,
}) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final launcher = ref.read(contactLauncherProvider);
  final number = await pickBorrowerNumber(
    context,
    primaryE164: phoneE164,
    others: others,
    actionLabel: 'Call',
  );
  if (number == null) return;
  if (!await launcher.call(number)) {
    messenger?.showSnackBar(
      const SnackBar(content: Text(ContactCopy.callUnavailable)),
    );
  }
}

/// Opens WhatsApp with the polite reminder for [contractId]'s earliest
/// open installment (see [ReminderMessage.build]), to [phoneE164] or the
/// number picked from [others].
Future<void> whatsAppBorrower(
  BuildContext context,
  WidgetRef ref, {
  required String phoneE164,
  required String borrowerName,
  required String contractId,
  List<BorrowerPhone>? others,
}) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final launcher = ref.read(contactLauncherProvider);
  final projection = ref.read(activeProjectionsProvider).value?[contractId];
  final text = ReminderMessage.build(
    borrowerName: borrowerName,
    companyName: ref.read(activeCompanyNameProvider) ?? '',
    active: <ContractProjection>[?projection],
    today: ref.read(todayProvider),
  );
  final number = await pickBorrowerNumber(
    context,
    primaryE164: phoneE164,
    others: others,
    actionLabel: 'WhatsApp',
  );
  if (number == null) return;
  if (!await launcher.whatsApp(number, text)) {
    messenger?.showSnackBar(
      const SnackBar(content: Text(ContactCopy.whatsAppUnavailable)),
    );
  }
}
