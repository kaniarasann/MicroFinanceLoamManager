import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/models/models.dart';

final DateTime vt0 = DateTime.utc(2026, 4, 1, 4);

const String hdfc = 'hdfc';

VaultSettings vaultSettings(CivilDate startOn) => VaultSettings(
  startOn: startOn,
  activityId: 'act-setup',
  recordedBy: 'uid-owner',
  recordedByName: 'Kani',
  clientRecordedAt: vt0,
  deviceId: 'dev',
);

VaultAccount vaultAccount(
  String id, {
  VaultAccountKind? kind,
  String? name,
  bool archived = false,
}) {
  final n = name ?? (id == 'cash' ? 'Cash' : id.toUpperCase());
  return VaultAccount(
    id: id,
    kind:
        kind ?? (id == 'cash' ? VaultAccountKind.cash : VaultAccountKind.bank),
    name: n,
    nameLower: n.toLowerCase(),
    archived: archived,
    activityId: 'act-$id',
    recordedBy: 'uid-owner',
    recordedByName: 'Kani',
    clientRecordedAt: vt0,
    deviceId: 'dev',
  );
}

int _seq = 0;

VaultEntry entry(
  VaultEntryType type,
  Money amount,
  CivilDate on, {
  String accountId = 'cash',
  String? id,
  String? toAccountId,
  String? lenderId,
  String? categoryId,
  String? note,
  String? reversesEntryId,
  String? reason,
  DateTime? clientRecordedAt,
}) => VaultEntry(
  id: id ?? 'e-${_seq++}',
  type: type,
  amount: amount,
  on: on,
  accountId: accountId,
  toAccountId: toAccountId,
  lenderId: lenderId,
  categoryId: categoryId,
  note: note,
  reversesEntryId: reversesEntryId,
  reason: reason,
  activityId: 'act-${_seq++}',
  recordedBy: 'uid-owner',
  recordedByName: 'Kani',
  clientRecordedAt: clientRecordedAt ?? vt0,
  deviceId: 'dev',
);

/// A reversal of [original] dated [on], with the deterministic id.
VaultEntry reversalOf(VaultEntry original, CivilDate on) => entry(
  VaultEntryType.reversal,
  original.amount,
  on,
  id: reversalIdFor(original.id),
  accountId: original.accountId,
  toAccountId: original.toAccountId,
  reversesEntryId: original.id,
  reason: 'Entered twice',
);
