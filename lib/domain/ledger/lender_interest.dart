import '../../core/money/money.dart';
import '../../core/time/civil_date.dart';
import '../models/vault_entry.dart';
import '../models/vault_lender.dart';
import 'financial_year.dart';

/// One interest period of a capital lender: the days [from]..[to]
/// (inclusive), payable on [dueOn] (= the day after [to]).
final class LenderPeriod {
  const LenderPeriod({
    required this.from,
    required this.to,
    required this.dueOn,
    required this.rateBps,
    required this.accrued,
    CivilDate? accruesFrom,
  }) : accruesFrom = accruesFrom ?? from;

  /// The previous due date (or the first due date on or before the accrual
  /// start).
  final CivilDate from;

  /// The first day of the period that bears interest (money owed), e.g.
  /// the Vault start or a mid-period receipt; [from] when the whole period
  /// does. Shown as the period's start (post-run F-2); [accrued] and [days]
  /// are unchanged by it.
  final CivilDate accruesFrom;

  /// The last day of the period (the day before [dueOn]).
  final CivilDate to;
  final CivilDate dueOn;

  /// Hundredths of a percent per month in force for this period.
  final int rateBps;

  /// Interest for the period, prorated by day and rounded half-up to the
  /// paisa once.
  final Money accrued;

  int get days => from.daysBetween(dueOn);

  @override
  String toString() =>
      'LenderPeriod($from..$to due $dueOn @$rateBps: '
      '${accrued.paise})';
}

/// The next interest due date after `asOf` and what falls due on it.
final class LenderDue {
  const LenderDue({
    required this.dueOn,
    required this.accrued,
    required this.payable,
  });

  final CivilDate dueOn;

  /// The projected interest of the current period, assuming nothing more
  /// is received or repaid before [dueOn].
  final Money accrued;

  /// What will be owed on [dueOn]: arrears + [accrued] − any advance,
  /// floored at zero.
  final Money payable;
}

/// How much of a period's interest the payments cover (oldest period
/// first). [accruing] is the current period (its due date after `asOf`).
enum LenderPeriodStatus { paid, partPaid, due, accruing }

/// A period with the interest paid toward it (payments are applied to the
/// oldest period first) and its status. Derived for display, never stored.
final class LenderPeriodRow {
  const LenderPeriodRow({
    required this.period,
    required this.paid,
    required this.status,
  });

  final LenderPeriod period;
  final Money paid;
  final LenderPeriodStatus status;

  /// What is still unpaid of the period.
  Money get unpaid => period.accrued - paid;
}

/// A lender's derived figures as of a date (D-2). Never stored.
final class LenderState {
  const LenderState._({
    required this.lender,
    required this.asOf,
    required this.periods,
    required this.outstandingPrincipal,
    required this.originalAmount,
    required this.totalReceived,
    required this.totalPrincipalRepaid,
    required this.accruedDue,
    required this.interestPaid,
    required this.nextDue,
    required List<VaultEntry> interestPayments,
    required List<({CivilDate on, int delta})> principalEvents,
  }) : _interestPayments = interestPayments,
       _principalEvents = principalEvents;

  final VaultLender lender;
  final CivilDate asOf;

  /// Every period with any principal at work, oldest first. The last one
  /// may be the current period (its [LenderPeriod.dueOn] after [asOf]),
  /// whose [LenderPeriod.accrued] is a projection.
  final List<LenderPeriod> periods;

  /// Opening principal + received − principal repaid, as of [asOf].
  final Money outstandingPrincipal;

  /// Flat lenders' base: opening original + all money received to [asOf].
  /// (Also filled for monthly lenders, where it is informational.)
  final Money originalAmount;

  /// Money received from the lender (excluding the opening principal).
  final Money totalReceived;
  final Money totalPrincipalRepaid;

  /// Σ accrued over the periods with `dueOn <= asOf`.
  final Money accruedDue;

  /// All interest paid to [asOf].
  final Money interestPaid;

  /// The next due date after [asOf]; `null` when nothing will accrue.
  final LenderDue? nextDue;

  final List<VaultEntry> _interestPayments;

  /// Every live principal movement (any date), sorted by date.
  final List<({CivilDate on, int delta})> _principalEvents;

  /// `max(0, accruedDue − interestPaid)`.
  Money get interestDue => Money.max(Money.zero, accruedDue - interestPaid);

  /// "Paid in advance ₹X": `max(0, interestPaid − accruedDue)`.
  Money get paidInAdvance => Money.max(Money.zero, interestPaid - accruedDue);

  /// [periods] with the interest paid applied oldest first: a past period
  /// is [LenderPeriodStatus.paid], [LenderPeriodStatus.partPaid] or
  /// [LenderPeriodStatus.due]; the current one is
  /// [LenderPeriodStatus.accruing] (with any advance applied to it).
  List<LenderPeriodRow> get periodRows {
    var left = interestPaid.paise;
    return <LenderPeriodRow>[
      for (final p in periods)
        () {
          final take = left < p.accrued.paise ? left : p.accrued.paise;
          left -= take;
          final status = p.dueOn.isAfter(asOf)
              ? LenderPeriodStatus.accruing
              : take == p.accrued.paise
              ? LenderPeriodStatus.paid
              : take == 0
              ? LenderPeriodStatus.due
              : LenderPeriodStatus.partPaid;
          return LenderPeriodRow(period: p, paid: Money(take), status: status);
        }(),
    ];
  }

  /// The due date of the oldest period not fully paid ([interestDue] > 0),
  /// else null. Equal to [asOf] when only today's interest is unpaid.
  CivilDate? get oldestUnpaidDueOn {
    for (final r in periodRows) {
      if (r.status == LenderPeriodStatus.due ||
          r.status == LenderPeriodStatus.partPaid) {
        return r.period.dueOn;
      }
    }
    return null;
  }

  /// Interest paid inside [fy] (to [asOf]).
  Money paidInFy(FinancialYear fy) => Money.sum(<Money>[
    for (final e in _interestPayments)
      if (fy.contains(e.on)) e.amount,
  ]);

  /// The largest principal repayment that may be recorded on [on] (D-2):
  /// the outstanding at the end of [on], lowered by any later repayment so
  /// that no later day goes negative. Never below zero.
  Money maxRepayable(CivilDate on) {
    var running = 0;
    var i = 0;
    while (i < _principalEvents.length && !_principalEvents[i].on.isAfter(on)) {
      running += _principalEvents[i].delta;
      i++;
    }
    var lowest = running;
    for (; i < _principalEvents.length; i++) {
      running += _principalEvents[i].delta;
      if (running < lowest) lowest = running;
    }
    return Money(lowest < 0 ? 0 : lowest);
  }

  /// True when, on some date, more principal has been repaid than was
  /// borrowed, at the end of that date (all live entries, including ones
  /// after `asOf`).
  bool get overRepaid {
    var running = 0;
    for (var i = 0; i < _principalEvents.length; i++) {
      running += _principalEvents[i].delta;
      final last =
          i + 1 == _principalEvents.length ||
          _principalEvents[i + 1].on != _principalEvents[i].on;
      if (last && running < 0) return true;
    }
    return false;
  }
}

/// Replays [lender]'s interest from [entries] (any Vault entries; those of
/// other lenders and other types are ignored) as of [asOf].
///
/// - Periods are `[due(k−1), due(k))`, with due dates on
///   [VaultLender.dueDay] clamped to the month length. The first period is
///   the one containing the accrual start: [startOn] for the opening
///   principal, else the first receipt.
/// - Interest of a period = roundHalfUp(Σ base(d) × rateBps ÷ (10000 ×
///   periodDays)) in integer paise, rounded once per period.
/// - base(d), monthly on outstanding: the outstanding principal at the end
///   of day d. Flat on original: opening original + Σ received to day d,
///   while the outstanding principal is > 0, else 0.
/// - The rate of a period is the last [VaultLender.rates] step with
///   `from <= period.from` (so a change applies from the next period); the
///   first step if none is.
/// - A reversed lender entry is treated as if it never happened: both it
///   and its reversal are dropped, whatever the reversal's date. (Cash in
///   the Vault ledger books the reversal on its own date instead; the
///   difference is intentional.)
/// - Entries dated after [asOf] are ignored, except by
///   [LenderState.maxRepayable], which guards later repayments too.
LenderState replayLender(
  VaultLender lender,
  List<VaultEntry> entries, {
  required CivilDate asOf,
  required CivilDate startOn,
}) {
  final reversed = <String>{
    for (final e in entries)
      if (e.isReversal && e.reversesEntryId != null) e.reversesEntryId!,
  };
  final live = <VaultEntry>[
    for (final e in entries)
      if (e.type.isLender &&
          e.lenderId == lender.id &&
          !reversed.contains(e.id))
        e,
  ]..sort((a, b) => a.on.compareTo(b.on));

  // Principal movements on every date (for maxRepayable), opening first.
  final principalEvents = <({CivilDate on, int delta})>[
    if (lender.openingPrincipal.isPositive)
      (on: startOn, delta: lender.openingPrincipal.paise),
    for (final e in live)
      if (e.type == VaultEntryType.lenderReceived)
        (on: e.on, delta: e.amount.paise)
      else if (e.type == VaultEntryType.lenderPrincipalRepaid)
        (on: e.on, delta: -e.amount.paise),
  ]..sort((a, b) => a.on.compareTo(b.on));

  final upToAsOf = <VaultEntry>[
    for (final e in live)
      if (!e.on.isAfter(asOf)) e,
  ];

  // Day-keyed deltas up to asOf: principal in, flat base in, principal out.
  final principalDelta = <CivilDate, int>{};
  final originalDelta = <CivilDate, int>{};
  final repaidDelta = <CivilDate, int>{};
  void add(Map<CivilDate, int> map, CivilDate on, int paise) =>
      map[on] = (map[on] ?? 0) + paise;

  final flat = lender.interestType == LenderInterestType.flatOnOriginal;
  var received = 0;
  var repaid = 0;
  final payments = <VaultEntry>[];
  CivilDate? accrualStart;
  if (!startOn.isAfter(asOf)) {
    if (lender.openingPrincipal.isPositive) {
      add(principalDelta, startOn, lender.openingPrincipal.paise);
      accrualStart = startOn;
    }
    add(originalDelta, startOn, _openingOriginal(lender).paise);
  }
  for (final e in upToAsOf) {
    if (e.type == VaultEntryType.lenderReceived) {
      add(principalDelta, e.on, e.amount.paise);
      add(originalDelta, e.on, e.amount.paise);
      received += e.amount.paise;
      if (accrualStart == null || e.on.isBefore(accrualStart)) {
        accrualStart = e.on;
      }
    } else if (e.type == VaultEntryType.lenderPrincipalRepaid) {
      add(repaidDelta, e.on, e.amount.paise);
      repaid += e.amount.paise;
    } else {
      // lenderInterestPaid: `live` holds the three lender types only.
      payments.add(e);
    }
  }

  final periods = <LenderPeriod>[];
  var principal = 0;
  var original = 0;
  if (accrualStart != null) {
    final dueDay = lender.dueDay;
    var from = _dueIn(accrualStart.year, accrualStart.month, dueDay);
    if (from.isAfter(accrualStart)) {
      from = from.addMonthsClamped(-1, preferredDay: dueDay);
    }
    // A repayment dated before the first period (only invalid data) still
    // counts toward the running principal. Receipts and the opening never
    // fall before it (the first period holds the earliest of them), so the
    // flat base starts at 0.
    for (final MapEntry(:key, :value) in repaidDelta.entries) {
      if (key.isBefore(from)) principal -= value;
    }
    while (!from.isAfter(asOf)) {
      final dueOn = from.addMonthsClamped(1, preferredDay: dueDay);
      final rateBps = _rateFor(lender.rates, from);
      var baseSum = 0;
      var active = false;
      CivilDate? firstActive;
      for (var d = from; d.isBefore(dueOn); d = d.addDays(1)) {
        (principal, original) = _applyDay(
          principal,
          original,
          principalDelta[d] ?? 0,
          originalDelta[d] ?? 0,
          repaidDelta[d] ?? 0,
        );
        final base = principal <= 0
            ? 0
            : flat
            ? original
            : principal;
        if (base > 0) {
          active = true;
          firstActive ??= d;
        }
        baseSum += base;
      }
      if (active) {
        final days = from.daysBetween(dueOn);
        periods.add(
          LenderPeriod(
            from: from,
            accruesFrom: firstActive,
            to: dueOn.addDays(-1),
            dueOn: dueOn,
            rateBps: rateBps,
            accrued: Money(_roundHalfUp(baseSum * rateBps, 10000 * days)),
          ),
        );
      }
      from = dueOn;
    }
  }

  final accruedDue = Money.sum(<Money>[
    for (final p in periods)
      if (!p.dueOn.isAfter(asOf)) p.accrued,
  ]);
  final interestPaid = Money.sum(<Money>[for (final e in payments) e.amount]);

  LenderDue? nextDue;
  if (periods.isNotEmpty && periods.last.dueOn.isAfter(asOf)) {
    final current = periods.last;
    final payable = accruedDue + current.accrued - interestPaid;
    nextDue = LenderDue(
      dueOn: current.dueOn,
      accrued: current.accrued,
      payable: Money.max(Money.zero, payable),
    );
  }

  final openingOn = !startOn.isAfter(asOf);
  return LenderState._(
    lender: lender,
    asOf: asOf,
    periods: List<LenderPeriod>.unmodifiable(periods),
    outstandingPrincipal: Money(
      (openingOn ? lender.openingPrincipal.paise : 0) + received - repaid,
    ),
    originalAmount: Money(
      _flatBaseAt(principalDelta, originalDelta, repaidDelta),
    ),
    totalReceived: Money(received),
    totalPrincipalRepaid: Money(repaid),
    accruedDue: accruedDue,
    interestPaid: interestPaid,
    nextDue: nextDue,
    interestPayments: List<VaultEntry>.unmodifiable(payments),
    principalEvents: List<({CivilDate on, int delta})>.unmodifiable(
      principalEvents,
    ),
  );
}

/// [dueDay] in [year]-[month], clamped to the month length.
CivilDate _dueIn(int year, int month, int dueDay) {
  final last = CivilDate.daysInMonth(year, month);
  return CivilDate(year, month, dueDay > last ? last : dueDay);
}

/// The last step with `from <= periodFrom`, else the first; 0 for an empty
/// schedule (never valid in storage).
int _rateFor(List<LenderRate> rates, CivilDate periodFrom) {
  if (rates.isEmpty) return 0;
  var rate = rates.first.rateBps;
  for (final r in rates) {
    if (!r.from.isAfter(periodFrom)) rate = r.rateBps;
  }
  return rate;
}

/// Non-negative [numerator] ÷ positive [denominator], rounded half-up.
int _roundHalfUp(int numerator, int denominator) =>
    (2 * numerator + denominator) ~/ (2 * denominator);

/// A flat lender's opening original: never below the opening principal,
/// and nothing when no opening principal is outstanding (the flat base
/// restarts once nothing is owed).
Money _openingOriginal(VaultLender lender) => lender.openingPrincipal.isPositive
    ? Money.max(lender.openingOriginal, lender.openingPrincipal)
    : Money.zero;

/// One day's end-of-day principal and flat base. Repayments land first:
/// when they clear what was owed, the flat base restarts, so money
/// received again is charged on the new amount only.
(int, int) _applyDay(
  int principal,
  int original,
  int inPrincipal,
  int inOriginal,
  int repaid,
) {
  var p = principal - repaid;
  var o = original;
  if (p <= 0) o = 0;
  p += inPrincipal;
  o += inOriginal;
  return (p, o);
}

/// The flat base after every delta (all dated on or before `asOf`).
int _flatBaseAt(
  Map<CivilDate, int> inPrincipal,
  Map<CivilDate, int> inOriginal,
  Map<CivilDate, int> repaid,
) {
  final days = <CivilDate>{
    ...inPrincipal.keys,
    ...inOriginal.keys,
    ...repaid.keys,
  }.toList()..sort();
  var p = 0;
  var o = 0;
  for (final d in days) {
    (p, o) = _applyDay(
      p,
      o,
      inPrincipal[d] ?? 0,
      inOriginal[d] ?? 0,
      repaid[d] ?? 0,
    );
  }
  return o;
}
