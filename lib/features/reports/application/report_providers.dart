import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/firebase/firebase_providers.dart';
import '../../../core/money/money.dart';
import '../../../core/time/clock_provider.dart';
import '../../../core/time/civil_date.dart';
import '../../../core/time/today_provider.dart';
import '../../../domain/ledger/overdue_tracker.dart';
import '../../../domain/ledger/portfolio_metrics.dart';
import '../../../domain/models/models.dart';
import '../../../domain/reports/report_builder.dart';
import '../../../domain/reports/report_charts.dart';
import '../../../domain/reports/report_model.dart';
import '../../../domain/reports/report_range.dart';
import '../../company/application/company_providers.dart';
import '../../company/application/members_providers.dart';
import '../../contracts/application/contract_providers.dart';
import '../../dashboard/application/portfolio_providers.dart';
import '../data/report_repository.dart';
import 'report_exporter.dart';

part 'report_providers.g.dart';

@riverpod
ReportRepository reportRepository(Ref ref) =>
    ReportRepository(firestore: ref.watch(firestoreProvider));

@riverpod
ReportExporter reportExporter(Ref ref) => ReportExporter.platform();

/// The range picker's state: the chosen preset or custom dates, the valid
/// [range] (null while the custom dates are invalid) and the [error].
final class ReportRangeState {
  const ReportRangeState({
    required this.kind,
    required this.from,
    required this.to,
    required this.range,
    this.error,
  });

  final ReportRangeKind kind;

  /// The dates shown in the From / To fields.
  final CivilDate from;
  final CivilDate to;

  /// Null while [error] is set.
  final ReportRange? range;
  final String? error;
}

/// Today / This month / Last month / Custom (IST, at most 366 days). Reset when the
/// Reports screen closes.
@riverpod
class ReportRangeController extends _$ReportRangeController {
  @override
  ReportRangeState build() =>
      _of(ReportRange.thisMonth(ref.read(todayProvider)));

  static ReportRangeState _of(ReportRange r) =>
      ReportRangeState(kind: r.kind, from: r.from, to: r.to, range: r);

  void select(ReportRangeKind kind) {
    final today = ref.read(todayProvider);
    switch (kind) {
      case ReportRangeKind.today:
        state = _of(ReportRange.today(today));
      case ReportRangeKind.thisMonth:
        state = _of(ReportRange.thisMonth(today));
      case ReportRangeKind.lastMonth:
        state = _of(ReportRange.lastMonth(today));
      case ReportRangeKind.custom:
        _custom(state.from, state.to);
    }
  }

  void setFrom(CivilDate from) => _custom(from, state.to);

  void setTo(CivilDate to) => _custom(state.from, to);

  void _custom(CivilDate from, CivilDate to) {
    final error = ReportRange.validateCustom(from, to);
    state = ReportRangeState(
      kind: ReportRangeKind.custom,
      from: from,
      to: to,
      range: error == null ? ReportRange.custom(from, to) : null,
      error: error,
    );
  }
}

/// The sections to include; Summary is always on.
@riverpod
class ReportSectionsController extends _$ReportSectionsController {
  @override
  Set<ReportSection> build() => ReportSection.recommended;

  void set(ReportSection section, {required bool on}) {
    if (section == ReportSection.summary) return;
    state = <ReportSection>{
      for (final s in state)
        if (s != section) s,
      if (on) section,
    };
  }
}

/// The rows of [range] for the active company, read once per range (server
/// first, cache when offline).
@riverpod
Future<ReportData> reportData(Ref ref, ReportRange range) async {
  final cid = ref.watch(activeCompanyIdProvider).value;
  if (cid == null) throw StateError('No active company');
  return ref.watch(reportRepositoryProvider).load(cid, range);
}

/// The report for the chosen range and sections, or null while the custom
/// dates are invalid. The preview and both exports render this model.
///
/// Promise outcomes are derived as of today. The overdue snapshot's
/// Promised group ([reportPromisedLoansProvider]) is read only with the
/// overdue section, and the daily chart's due per day
/// ([reportDueByDayProvider]) only with the itemised section (both watch
/// the whole ledger). Due is reliable from the dashboard's history window
/// start (`chartWindowStart`), which the chart and its caption respect.
@riverpod
AsyncValue<ReportModel>? reportPreview(Ref ref) {
  final range = ref.watch(reportRangeControllerProvider).range;
  if (range == null) return null;
  final sections = ref.watch(reportSectionsControllerProvider);
  final data = ref.watch(reportDataProvider(range));
  final members = ref.watch(companyMembersProvider).value ?? const <Member>[];
  final withOverdue = sections.contains(ReportSection.overdue);
  final overdueLoans = withOverdue ? ref.watch(overdueLoansProvider) : null;
  final promised = withOverdue
      ? ref.watch(reportPromisedLoansProvider)
      : const <PromisedLoan>[];
  final dueByDay = sections.contains(ReportSection.collectionsItemised)
      ? ref.watch(reportDueByDayProvider(range))
      : const <CivilDate, Money>{};
  final today = ref.watch(todayProvider);
  final company = ref.watch(activeCompanyNameProvider) ?? '';
  final author = ref.watch(ledgerActorNameProvider);
  return data.whenData(
    (ReportData d) => buildReport(
      data: d,
      range: range,
      sections: sections,
      meta: ReportMeta(
        companyName: company,
        generatedBy: author,
        generatedAt: ref.read(clockProvider).nowIst(),
      ),
      namesByUid: <String, String>{
        for (final m in members) m.uid: m.displayName,
      },
      overdue: overdueLoans == null
          ? null
          : OverdueSnapshot(
              asOf: today,
              loans: overdueLoans,
              promised: promised,
            ),
      today: today,
      dueByDay: dueByDay,
      dueReliableFrom: chartWindowStart(today),
    ),
  );
}

/// The overdue tracker's Promised group (loans whose open promise holds
/// overdue money), for `OverdueSnapshot.promised` (E-3).
@riverpod
List<PromisedLoan> reportPromisedLoans(Ref ref) {
  final m = ref.watch(portfolioProvider).value;
  return m == null
      ? const <PromisedLoan>[]
      : PromisedGroup.of(m.promisedLoans).loans;
}

/// Σ effective due per day of [range] (`dueByDayFrom`), for
/// `buildReport(dueByDay:)` and the daily due-vs-collected chart.
@riverpod
Map<CivilDate, Money> reportDueByDay(Ref ref, ReportRange range) {
  final m = ref.watch(portfolioProvider).value;
  return m == null ? const <CivilDate, Money>{} : dueByDayFrom(m, range);
}
