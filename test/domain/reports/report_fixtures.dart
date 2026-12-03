import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/domain/reports/report_model.dart';
import 'package:nordic_ledger/domain/reports/report_range.dart';

/// Shared fixtures for the Sprint 9d report tests.
final ReportMeta testMeta = ReportMeta(
  companyName: 'Sri Lakshmi Finance',
  generatedBy: 'Kani',
  generatedAt: DateTime(2026, 11, 30, 18, 20),
);

/// November 2026 (whole month).
final ReportRange november = ReportRange.custom(
  const CivilDate(2026, 11, 1),
  const CivilDate(2026, 11, 30),
);

/// 12:00 IST on [d], as UTC.
DateTime noonIst(CivilDate d) => DateTime.utc(d.year, d.month, d.day, 6, 30);

Contract contract(
  String id, {
  int loanNo = 1,
  String borrower = 'Meena S.',
  ContractStatus status = ContractStatus.active,
  ContractOrigin origin = ContractOrigin.standard,
  int sanctioned = 5000000,
  int upfront = 500000,
  CivilDate disbursedOn = const CivilDate(2026, 11, 3),
  DateTime? createdAt,
  String createdBy = 'u-kani',
  String? rolledOverFrom,
  DateTime? closedAt,
  String? cancelledByName,
  String? cancelledReason,
}) {
  final created = createdAt ?? noonIst(disbursedOn);
  return Contract(
    id: id,
    borrowerId: 'b-$id',
    borrowerName: borrower,
    borrowerPhoneE164: '+919845012890',
    loanNo: loanNo,
    status: status,
    origin: origin,
    sanctioned: Money(sanctioned),
    upfrontMode: UpfrontMode.flat,
    upfrontInput: upfront,
    upfront: Money(upfront),
    netDisbursed: Money(sanctioned - upfront),
    frequency: Frequency.weekly,
    installmentAmount: const Money(500000),
    baseInstallmentCount: 10,
    firstDueDate: disbursedOn.addDays(7),
    disbursedOn: disbursedOn,
    rolledOverFromContractId: rolledOverFrom,
    closedAt: closedAt,
    cancelledBy: cancelledByName == null ? null : 'u-cancel',
    cancelledByName: cancelledByName,
    cancelledReason: cancelledReason,
    createdBy: createdBy,
    createdAt: created,
    updatedAt: closedAt ?? created,
  );
}

LedgerTransaction tx(
  String id, {
  required TxType type,
  required int amount,
  required CivilDate on,
  String contractId = 'c1',
  int loanNo = 1,
  String borrower = 'Meena S.',
  PaymentMode? mode,
  String? reverses,
  String? related,
  TxOrigin origin = TxOrigin.live,
  String by = 'Kani',
}) => LedgerTransaction(
  id: id,
  contractId: contractId,
  borrowerId: 'b-$contractId',
  borrowerName: borrower,
  loanNo: loanNo,
  type: type,
  amount: Money(amount),
  paidOn: on,
  mode: mode,
  reversesTxId: reverses,
  relatedContractId: related,
  origin: origin,
  recordedBy: 'u-$by',
  recordedByName: by,
  clientRecordedAt: noonIst(on),
  deviceId: 'd1',
);

/// A transaction attachment row (Q4) hanging off [txId].
Attachment txAttachment(
  String id, {
  required String txId,
  bool removed = false,
  AttachmentParentKind parentKind = AttachmentParentKind.transaction,
}) => Attachment(
  id: id,
  parentKind: parentKind,
  parentId: txId,
  contractId: 'c1',
  borrowerId: 'b1',
  txId: parentKind == AttachmentParentKind.transaction ? txId : null,
  kind: AttachmentKind.image,
  contentType: 'image/jpeg',
  fileName: '$id.jpg',
  sizeBytes: 1000,
  storagePath: 'companies/co1/attachments/$id',
  removed: removed,
  createdBy: 'u-kani',
  createdByName: 'Kani',
  clientCreatedAt: DateTime.utc(2026, 11, 5),
  deviceId: 'dev1',
);
