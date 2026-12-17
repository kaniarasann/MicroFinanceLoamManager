import '../../../domain/ledger/ledger.dart';
import '../../../domain/models/models.dart';

/// "Pay all N loans" on a list of due rows (dashboard Due today, calendar
/// day): for each borrower with open rows on 2 or more active loans, the
/// number of those loans, keyed by the first open row of that borrower in
/// [shown] (`'<contractId>_<seq>'`), so the action appears once per
/// borrower. Counts come from [all] (the unfiltered day), placement from
/// [shown] (what is on screen).
Map<String, int> payAllPlacements(
  Iterable<DueRowItem> all, {
  Iterable<DueRowItem>? shown,
}) {
  final loans = <String, Set<String>>{};
  for (final i in all) {
    if (!_open(i)) continue;
    (loans[i.borrowerId] ??= <String>{}).add(i.contractId);
  }
  final out = <String, int>{};
  final placed = <String>{};
  for (final i in shown ?? all) {
    if (!_open(i)) continue;
    final n = loans[i.borrowerId]?.length ?? 0;
    if (n < 2 || !placed.add(i.borrowerId)) continue;
    out[dueRowId(i)] = n;
  }
  return out;
}

/// The row id used in the due-row keys: `'<contractId>_<seq>'`.
String dueRowId(DueRowItem i) => '${i.contractId}_${i.seq}';

bool _open(DueRowItem i) =>
    !i.isPaid && i.contractStatus == ContractStatus.active;
