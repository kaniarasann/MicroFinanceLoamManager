import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/money/inr_format.dart';
import '../../../core/money/money.dart';
import '../../../core/time/civil_date.dart';
import '../../../core/time/today_provider.dart';
import '../../../domain/activity/activity_builder.dart'
    show activityRatePercent;
import '../../../domain/ledger/financial_year.dart';
import '../../../domain/ledger/lender_interest.dart';
import '../../../domain/ledger/lender_validation.dart';
import '../../../domain/ledger/vault_ledger.dart';
import '../../../domain/models/models.dart';
import 'vault_home_view.dart';
import 'vault_providers.dart';

part 'lender_view.g.dart';

// What the lender screens show (2026-12-17 run, Task 11): labels over the
// `lenderStates` figures (D-2) and the lender's rows of `vaultFlows`. No
// maths here: the replay is `replayLender`.

/// "Monthly on outstanding" / "Flat on original".
String lenderInterestTypeLabel(LenderInterestType t) => switch (t) {
  LenderInterestType.monthlyOnOutstanding => 'Monthly on outstanding',
  LenderInterestType.flatOnOriginal => 'Flat on original',
};

/// "1.5% a month".
String lenderRateLabel(int rateBps) =>
    '${activityRatePercent(rateBps)} a month';

/// "1st", "2nd", "3rd", "20th", "31st".
String ordinalDay(int day) {
  final teen = day % 100 >= 11 && day % 100 <= 13;
  final suffix = teen
      ? 'th'
      : switch (day % 10) {
          1 => 'st',
          2 => 'nd',
          3 => 'rd',
          _ => 'th',
        };
  return '$day$suffix';
}

/// "Monthly on outstanding · 1.5% a month · due on the 20th", with the
/// rate in force [today].
String lenderTermsLine(VaultLender lender, CivilDate today) {
  final rate = lenderRateOn(lender, today);
  return <String>[
    lenderInterestTypeLabel(lender.interestType),
    if (rate != null) lenderRateLabel(rate.rateBps),
    'due on the ${ordinalDay(lender.dueDay)}',
  ].join(' · ');
}

/// "2% a month from 1 Jan 2027" for a saved rate change that has not
/// started yet, else null.
String? lenderScheduledRateLine(VaultLender lender, CivilDate today) {
  final r = lenderScheduledRate(lender, today);
  return r == null
      ? null
      : '${lenderRateLabel(r.rateBps)} from ${formatCivilDate(r.from)}';
}

/// What a lender's status pill says. [kind] is one of the status kinds:
/// overdue, upcoming, collected or neutral (`StatusKind` by name, so this
/// file stays free of Flutter).
enum LenderBadgeKind { overdue, upcoming, collected, neutral }

final class LenderBadge {
  const LenderBadge(this.label, this.kind);

  final String label;
  final LenderBadgeKind kind;
}

/// The one-line status of a lender (list tile, detail header):
/// - unpaid interest from an earlier due date: "Interest overdue · ₹X";
/// - only today's interest unpaid: "Interest due today · ₹X";
/// - interest overpaid: "Paid in advance ₹X" (D-2);
/// - otherwise the next due: "Interest due 20 Dec · ₹X";
/// - nothing at work: "No principal outstanding".
LenderBadge lenderBadge(LenderState s) {
  if (s.interestDue.isPositive) {
    final oldest = s.oldestUnpaidDueOn;
    final amount = formatInr(s.interestDue);
    return oldest == s.asOf
        ? LenderBadge('Interest due today · $amount', LenderBadgeKind.upcoming)
        : LenderBadge('Interest overdue · $amount', LenderBadgeKind.overdue);
  }
  if (s.paidInAdvance.isPositive) {
    return LenderBadge(
      'Paid in advance ${formatInr(s.paidInAdvance)}',
      LenderBadgeKind.collected,
    );
  }
  final next = s.nextDue;
  if (next != null) {
    return LenderBadge(
      'Interest due ${formatCivilDateDayMonth(next.dueOn)} · '
      '${formatInr(next.payable)}',
      LenderBadgeKind.upcoming,
    );
  }
  return const LenderBadge('No principal outstanding', LenderBadgeKind.neutral);
}

/// "Paid", "Part paid · ₹X left", "Due", "Accruing".
String lenderPeriodStatusLabel(LenderPeriodRow r) => switch (r.status) {
  LenderPeriodStatus.paid => 'Paid',
  LenderPeriodStatus.partPaid => 'Part paid · ${formatInr(r.unpaid)} left',
  LenderPeriodStatus.due => 'Due',
  LenderPeriodStatus.accruing => 'Accruing',
};

/// The lender totals on the Lenders list and the Vault home.
final class LenderTotals {
  const LenderTotals({
    required this.count,
    required this.outstanding,
    required this.interestDue,
    required this.interestPaidInFy,
  });

  final int count;
  final Money outstanding;
  final Money interestDue;
  final Money interestPaidInFy;
}

/// Σ over [states]: outstanding principal, interest due and interest paid
/// in [fy].
LenderTotals lenderTotals(List<LenderState> states, FinancialYear fy) =>
    LenderTotals(
      count: states.length,
      outstanding: Money.sum(<Money>[
        for (final s in states) s.outstandingPrincipal,
      ]),
      interestDue: Money.sum(<Money>[for (final s in states) s.interestDue]),
      interestPaidInFy: Money.sum(<Money>[
        for (final s in states) s.paidInFy(fy),
      ]),
    );

/// The lender's rows of the Vault (received, principal repaid, interest
/// paid, and their reversals), newest first, from the Vault start to
/// [today]. Built by [vaultItems] over the lender's flows only.
List<VaultItem> lenderItems({
  required String lenderId,
  required List<VaultFlow> flows,
  required List<VaultAccount> accounts,
  required CivilDate startOn,
  required CivilDate today,
}) {
  final ids = <String>{
    for (final f in flows)
      if (f.entry?.lenderId == lenderId) f.sourceId,
  };
  return vaultItems(
    allFlows: <VaultFlow>[
      for (final f in flows)
        if (ids.contains(f.sourceId) || ids.contains(f.reverses)) f,
    ],
    window: DateWindow(startOn, today),
    accounts: accounts,
    categories: const <VaultCategory>[],
  );
}

/// [lenderId]'s history ([lenderItems]). Loading / error follow
/// `vaultFlowsProvider`; empty for non-owners and before set-up.
@riverpod
AsyncValue<List<VaultItem>> lenderHistory(Ref ref, String lenderId) {
  final flows = ref.watch(vaultFlowsProvider);
  final settings = ref.watch(vaultSettingsProvider).value;
  final accounts =
      ref.watch(vaultAccountsProvider).value ?? const <VaultAccount>[];
  final today = ref.watch(todayProvider);
  if (flows.hasError) {
    return AsyncError<List<VaultItem>>(flows.error!, flows.stackTrace!);
  }
  if (!flows.hasValue || flows.isLoading) {
    return const AsyncLoading<List<VaultItem>>();
  }
  if (settings == null) return const AsyncData<List<VaultItem>>(<VaultItem>[]);
  return AsyncData<List<VaultItem>>(
    lenderItems(
      lenderId: lenderId,
      flows: flows.requireValue,
      accounts: accounts,
      startOn: settings.startOn,
      today: today,
    ),
  );
}
