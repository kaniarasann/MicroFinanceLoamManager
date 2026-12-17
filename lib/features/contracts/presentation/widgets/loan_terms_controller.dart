import 'package:flutter/widgets.dart';

import '../../../../core/money/inr_format.dart';
import '../../../../core/money/money.dart';
import '../../../../core/time/civil_date.dart';
import '../../../../domain/ledger/ledger.dart'
    show defaultScheduleMonthDays, maxEveryNWeeks;
import '../../../../domain/models/enums.dart';
import '../../application/contract_draft.dart';
import '../../application/interest_loan_draft.dart';

/// Custom frequency's default step: every 2 weeks (every 1 week is the
/// same as weekly).
const int defaultEveryNWeeks = 2;

/// Holds the loan-terms inputs shared by the create-contract and rollover
/// screens (sanctioned, upfront, frequency, installment, collection day,
/// semi-monthly day pair, every-N-weeks, first due date) and builds the
/// live [ContractDraft]. The New loan screen's interest-per-period inputs
/// (rate, repayment style, principal per period) live here too and build
/// the [InterestLoanDraft]; the processing fee reuses the upfront Flat / %
/// inputs. The screen listens and rebuilds; [LoanAmountFields] and
/// [LoanScheduleFields] edit it.
class LoanTermsController extends ChangeNotifier {
  LoanTermsController({
    Money? sanctioned,
    Money? installment,
    Frequency frequency = Frequency.weekly,
    int? weekday,
    int? monthDay,
    List<int>? monthDays,
    int? everyNWeeks,
  }) : _frequency = frequency,
       _weekday = weekday,
       _monthDay = monthDay,
       _monthDays = monthDays != null && monthDays.length == 2
           ? List<int>.unmodifiable(monthDays)
           : defaultScheduleMonthDays,
       _everyNWeeks = everyNWeeks ?? defaultEveryNWeeks {
    if (sanctioned != null) setSanctioned(sanctioned, notify: false);
    if (installment != null) {
      this.installment.text = formatInrPlain(installment);
      _installmentValue = installment;
    }
  }

  final TextEditingController sanctioned = TextEditingController();
  final TextEditingController upfrontFlat = TextEditingController();
  final TextEditingController upfrontPct = TextEditingController();
  final TextEditingController installment = TextEditingController();
  final TextEditingController rate = TextEditingController();
  final TextEditingController principalPerPeriod = TextEditingController();

  /// Optional "Number of instalments" (New loan, upfront kind only).
  final TextEditingController tenure = TextEditingController();

  Money? _sanctionedValue;
  Money? _flatValue;
  int? _pctBps;
  Money? _installmentValue;
  UpfrontMode _mode = UpfrontMode.flat;
  Frequency _frequency;
  int? _weekday;
  int? _monthDay;
  CivilDate? _firstDuePicked;
  List<int> _monthDays;
  int _everyNWeeks;
  int? _rateBps;
  RepaymentStyle _style = RepaymentStyle.openEnded;
  Money? _pppValue;
  int? _tenure;

  Money? get sanctionedValue => _sanctionedValue;
  Money? get flatValue => _flatValue;
  int? get pctBps => _pctBps;
  Money? get installmentValue => _installmentValue;
  UpfrontMode get mode => _mode;
  Frequency get frequency => _frequency;

  /// Semi-monthly: the two collection days, ascending.
  List<int> get monthDays => _monthDays;

  /// Custom: every N weeks (1–8).
  int get everyNWeeks => _everyNWeeks;

  /// Interest loans: the rate per period in basis points (null while empty
  /// or malformed), the repayment style and the principal per period.
  int? get rateBps => _rateBps;
  RepaymentStyle get repaymentStyle => _style;
  Money? get principalPerPeriodValue => _pppValue;

  /// The typed number of instalments; null while blank or not a whole
  /// number. Range is checked by `validateContractTerms`.
  int? get tenureValue => _tenure;

  /// Sets the sanctioned field's text and value (quick chips, prefill).
  void setSanctioned(Money m, {bool notify = true}) {
    sanctioned.text = formatInrPlain(m);
    _sanctionedValue = m;
    if (notify) notifyListeners();
  }

  void sanctionedChanged(Money? m) => _set(() => _sanctionedValue = m);
  void flatChanged(Money? m) => _set(() => _flatValue = m);
  void pctChanged(String text) => _set(() => _pctBps = parsePercentBps(text));
  void installmentChanged(Money? m) => _set(() => _installmentValue = m);
  void modeChanged(UpfrontMode m) => _set(() => _mode = m);

  void frequencyChanged(Frequency f) => _set(() {
    _frequency = f;
    _firstDuePicked = null;
  });

  void weekdayChanged(int d) => _set(() {
    _weekday = d;
    _firstDuePicked = null;
  });

  void monthDayChanged(int d) => _set(() {
    _monthDay = d;
    _firstDuePicked = null;
  });

  /// Semi-monthly: sets day [index] (0 or 1) to [day]; the pair is kept
  /// ascending.
  void monthDayPairChanged(int index, int day) => _set(() {
    final next = <int>[..._monthDays]..[index] = day;
    next.sort();
    _monthDays = List<int>.unmodifiable(next);
    _firstDuePicked = null;
  });

  void everyNWeeksChanged(int n) => _set(() {
    _everyNWeeks = n.clamp(1, maxEveryNWeeks);
    _firstDuePicked = null;
  });

  void rateChanged(String text) => _set(() => _rateBps = parsePercentBps(text));
  void repaymentStyleChanged(RepaymentStyle s) => _set(() => _style = s);
  void principalPerPeriodChanged(Money? m) => _set(() => _pppValue = m);
  void tenureChanged(String text) =>
      _set(() => _tenure = int.tryParse(text.trim()));

  void firstDuePicked(CivilDate d) => _set(() => _firstDuePicked = d);

  CivilDate? _disbursedOn;

  /// The picked "Disbursed on" (onboarding only); null = today.
  CivilDate? get disbursedOn => _disbursedOn;

  /// Onboarding an existing loan: the original disbursement date. The
  /// default first collection date and collection day then follow it. A
  /// picked first date is kept only while it is still within
  /// [d, d + 366].
  void disbursedOnChanged(CivilDate d) => _set(() {
    _disbursedOn = d;
    final first = _firstDuePicked;
    if (first != null && (first.isBefore(d) || first.isAfter(d.addDays(366)))) {
      _firstDuePicked = null;
    }
  });

  void _set(VoidCallback change) {
    change();
    notifyListeners();
  }

  /// The live draft, disbursed on [today] (or the picked [disbursedOn]);
  /// weekday / month day default to that day's.
  ContractDraft draft(CivilDate today) {
    final base = _disbursedOn ?? today;
    final weekday = _weekday ?? base.weekday;
    final monthDay = _monthDay ?? base.day;
    return ContractDraft(
      sanctioned: _sanctionedValue,
      upfrontMode: _mode,
      upfrontInput: _mode == UpfrontMode.flat ? _flatValue?.paise : _pctBps,
      installmentAmount: _installmentValue,
      frequency: _frequency,
      weekday: weekday,
      monthDay: monthDay,
      monthDays: _monthDays,
      everyNWeeks: _everyNWeeks,
      tenure: _tenure,
      firstDueDate:
          _firstDuePicked ??
          defaultFirstDue(
            base,
            _frequency,
            weekday: weekday,
            monthDay: monthDay,
            monthDays: _monthDays,
            everyNWeeks: _everyNWeeks,
          ),
      disbursedOn: base,
    );
  }

  /// The live interest-per-period draft, disbursed on [today], with the
  /// same frequency, anchors and first due date as [draft] and the upfront
  /// Flat / % inputs as the processing fee.
  InterestLoanDraft interestDraft(CivilDate today) {
    final d = draft(today);
    return InterestLoanDraft(
      sanctioned: d.sanctioned,
      feeMode: d.upfrontMode,
      feeInput: d.upfrontInput,
      interestRateBps: _rateBps,
      repaymentStyle: _style,
      principalPerPeriod: _pppValue,
      frequency: d.frequency,
      weekday: d.weekday,
      monthDay: d.monthDay,
      monthDays: d.monthDays,
      everyNWeeks: d.everyNWeeks,
      firstDueDate: d.firstDueDate,
      disbursedOn: d.disbursedOn,
    );
  }

  @override
  void dispose() {
    sanctioned.dispose();
    upfrontFlat.dispose();
    upfrontPct.dispose();
    installment.dispose();
    rate.dispose();
    principalPerPeriod.dispose();
    tenure.dispose();
    super.dispose();
  }
}
