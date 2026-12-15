import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/models/models.dart';

/// An open-able promise doc for consumer tests (Sprint 4 Task 7).
Promise promiseDoc(
  String id, {
  required String contractId,
  required Money amount,
  required CivilDate recordedOn,
  CivilDate? promisedOn,
  bool noDate = false,
  int loanNo = 1,
  PromiseReason reason = PromiseReason.notHome,
  String? reasonText,
}) => Promise(
  id: id,
  type: PromiseType.promise,
  contractId: contractId,
  borrowerId: 'b-$contractId',
  loanNo: loanNo,
  promisedOn: noDate ? null : promisedOn ?? recordedOn.addDays(2),
  amount: amount,
  reasonCode: reason,
  reasonText: reasonText,
  recordedOnDate: recordedOn,
  activityId: 'a-$id',
  recordedBy: 'uid-col',
  recordedByName: 'Suresh',
  clientRecordedAt: DateTime.utc(
    recordedOn.year,
    recordedOn.month,
    recordedOn.day,
    6,
  ),
);
