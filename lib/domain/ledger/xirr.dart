import 'dart:math' as math;

import '../../core/money/money.dart';
import '../../core/time/civil_date.dart';

/// One dated cash flow for [xirr]: − money out of the business, + money in.
final class DatedFlow {
  const DatedFlow(this.date, this.amount);

  final CivilDate date;
  final Money amount;

  @override
  bool operator ==(Object other) =>
      other is DatedFlow && other.date == date && other.amount == amount;

  @override
  int get hashCode => Object.hash(date, amount);

  @override
  String toString() => 'DatedFlow($date, $amount)';
}

/// Whether [xirr] produced a rate. The UI shows both non-ok statuses as
/// "Not enough data" (G-5), never 0% and never an error.
enum XirrStatus {
  ok,

  /// The flows (summed per date) have no outflow or no inflow.
  notEnoughData,

  /// Neither Newton nor bisection found a root.
  noConvergence,
}

/// The annualised rate (0.141 = 14.1%), or a non-ok [status] with no rate.
final class XirrResult {
  const XirrResult.ok(double this.rate) : status = XirrStatus.ok;

  const XirrResult.notEnoughData()
    : rate = null,
      status = XirrStatus.notEnoughData;

  const XirrResult.noConvergence()
    : rate = null,
      status = XirrStatus.noConvergence;

  final double? rate;
  final XirrStatus status;

  bool get isOk => status == XirrStatus.ok;

  @override
  bool operator ==(Object other) =>
      other is XirrResult && other.rate == rate && other.status == status;

  @override
  int get hashCode => Object.hash(rate, status);

  @override
  String toString() => 'XirrResult($status, $rate)';
}

/// Newton's first guess.
const double xirrInitialGuess = 0.1;

/// Newton iterations before falling back to bisection.
const int xirrMaxNewtonIterations = 50;

/// Bisection iterations (the bracket shrinks below the tolerance long
/// before this).
const int xirrMaxBisectionIterations = 200;

/// Convergence tolerance on the rate (|Δr| for Newton, bracket width for
/// bisection).
const double xirrTolerance = 1e-9;

/// The lower end of the bisection bracket (just above −100%).
const double xirrLowerBound = -0.999999;

/// The bisection upper end doubles from 1 while it is at most this.
const double xirrUpperLimit = 1e6;

/// The annualised internal rate of return of [flows] (G-1):
/// Σ aᵢ · (1 + r)^(−tᵢ) = 0, with tᵢ = (dᵢ − d₀) / 365 (actual/365) and d₀
/// the earliest date.
///
/// - Flows are summed per date first; money stays int paise until the
///   solver, and only the rate is a `double`.
/// - At least one summed flow < 0 and one > 0, else
///   [XirrStatus.notEnoughData].
/// - Newton from [xirrInitialGuess], at most [xirrMaxNewtonIterations]
///   steps, accepted when |Δr| < [xirrTolerance] with r > −1.
/// - Otherwise bisection on [[xirrLowerBound], hi], hi doubling from 1 up
///   to [xirrUpperLimit] until the sign changes; no bracket →
///   [XirrStatus.noConvergence].
XirrResult xirr(List<DatedFlow> flows) {
  final byDate = <CivilDate, int>{};
  for (final f in flows) {
    byDate[f.date] = (byDate[f.date] ?? 0) + f.amount.paise;
  }
  final dates = byDate.keys.toList()..sort();
  final amounts = <double>[];
  final years = <double>[];
  var hasOut = false;
  var hasIn = false;
  for (final date in dates) {
    final paise = byDate[date]!;
    if (paise == 0) continue;
    if (paise < 0) hasOut = true;
    if (paise > 0) hasIn = true;
    amounts.add(paise.toDouble());
    years.add(dates.first.daysBetween(date) / 365);
  }
  if (!hasOut || !hasIn) return const XirrResult.notEnoughData();
  return _solve(amounts, years);
}

XirrResult _solve(List<double> a, List<double> t) {
  double npv(double r) {
    var sum = 0.0;
    for (var i = 0; i < a.length; i++) {
      sum += a[i] * math.pow(1 + r, -t[i]);
    }
    return sum;
  }

  // ---- Newton ----
  var r = xirrInitialGuess;
  for (var i = 0; i < xirrMaxNewtonIterations; i++) {
    var f = 0.0;
    var df = 0.0;
    for (var k = 0; k < a.length; k++) {
      final v = a[k] * math.pow(1 + r, -t[k]);
      f += v;
      df -= t[k] * v / (1 + r);
    }
    final next = r - f / df;
    // `!(next > -1)` also catches NaN (a zero or non-finite derivative).
    if (!(next > -1)) break;
    if ((next - r).abs() < xirrTolerance) return XirrResult.ok(next);
    r = next;
  }

  // ---- Bisection ----
  var lo = xirrLowerBound;
  final fLo = npv(lo);
  var hi = 1.0;
  var fHi = npv(hi);
  while (fLo.sign == fHi.sign && hi <= xirrUpperLimit) {
    hi *= 2;
    fHi = npv(hi);
  }
  if (fLo.sign == fHi.sign) return const XirrResult.noConvergence();
  for (
    var i = 0;
    i < xirrMaxBisectionIterations && hi - lo >= xirrTolerance;
    i++
  ) {
    final mid = (lo + hi) / 2;
    final fMid = npv(mid);
    if (fMid.sign == fLo.sign) {
      lo = mid;
    } else {
      hi = mid;
    }
  }
  return XirrResult.ok((lo + hi) / 2);
}
