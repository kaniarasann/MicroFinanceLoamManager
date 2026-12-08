import 'package:json_annotation/json_annotation.dart';

// Every enum serialises as its Dart name, which is exactly the string stored
// in Firestore (e.g. 'rolledOver', 'rolloverSettlement'). Repositories may
// use `value.name` in queries. The one exception is
// `Frequency.semiMonthly`, stored as 'semimonthly'.

/// A member's role inside one company.
@JsonEnum()
enum Role { owner, collector }

/// Repayment schedule frequency.
///
/// Stored as the Dart name, except [semiMonthly], which is stored as
/// `'semimonthly'` (all lowercase, per the Sprint 11 data model). Use
/// [storedName] for the stored string.
@JsonEnum()
enum Frequency {
  daily,
  weekly,
  monthly,

  /// Two fixed days of the month (`Contract.scheduleMonthDays`), each
  /// clamped to the month length.
  @JsonValue('semimonthly')
  semiMonthly,

  /// Every `Contract.everyNWeeks` weeks on `Contract.preferredWeekday`.
  custom;

  /// The string stored in Firestore.
  String get storedName => this == semiMonthly ? 'semimonthly' : name;
}

/// Which ledger engine a contract uses. A missing field reads as
/// [upfront] (every contract created before Sprint 11).
@JsonEnum()
enum ContractKind {
  /// Interest taken up front, fixed installments (the original model).
  upfront,

  /// Interest charged per period on the outstanding principal.
  interest,
}

/// How an interest loan's principal is repaid (interest loans only).
@JsonEnum()
enum RepaymentStyle {
  /// Each period's due is the interest only; principal is repaid any time.
  openEnded,

  /// Each period's due is a fixed principal part plus the interest.
  fixedPrincipal,
}

/// How `Contract.upfrontInput` is interpreted: paise (flat) or basis points
/// (percent, 700 = 7.00%).
@JsonEnum()
enum UpfrontMode { flat, percent }

@JsonEnum()
enum ContractStatus { active, closed, rolledOver, cancelled }

@JsonEnum()
enum InstallmentKind { base, rescheduled }

@JsonEnum()
enum TxType {
  disbursement,
  payment,
  rolloverSettlement,
  reversal,
  reschedule,

  /// Owner-only early-closure discount: settles installments like a
  /// payment but moves no cash.
  waiver,
}

@JsonEnum()
enum PaymentMode { upi, cash, bank }

/// How a contract entered the ledger: `standard` = created in the app
/// (`new` is a reserved word), `onboarded` = an existing, in-progress loan
/// entered with its original dates. A missing field reads as `standard`.
@JsonEnum()
enum ContractOrigin { standard, onboarded }

/// Whether a transaction was recorded live or written by loan onboarding
/// (its disbursement and past payments, and reversals of those). A
/// missing field reads as `live`.
@JsonEnum()
enum TxOrigin { live, onboarding }

@JsonEnum()
enum InviteStatus { pending, accepted, revoked }
