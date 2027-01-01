import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/firebase/firebase_providers.dart';
import '../../../core/location/location_service.dart';
import '../../../core/time/clock_provider.dart';
import '../../../core/time/today_provider.dart';
import '../../../domain/activity/activity_feed.dart' show istInstantFromWall;
import '../../../domain/ledger/ledger.dart';
import '../../../domain/models/models.dart';
import '../../company/application/company_providers.dart';
import '../../contracts/application/contract_providers.dart'
    show ledgerActorNameProvider, readActivityActor;
import '../../contracts/application/ledger_providers.dart';
import '../../promises/application/promise_providers.dart';
import '../data/borrower_repository.dart';
import '../data/contact_launcher.dart';

part 'borrower_providers.g.dart';

@Riverpod(keepAlive: true)
BorrowerRepository borrowerRepository(Ref ref) => BorrowerRepository(
  firestore: ref.watch(firestoreProvider),
  clock: ref.watch(clockProvider),
);

/// The active company's non-archived borrowers, by name (live).
@Riverpod(keepAlive: true)
Stream<List<Borrower>> borrowers(Ref ref) {
  final repo = ref.watch(borrowerRepositoryProvider);
  return watchCompanyScoped<List<Borrower>>(
    ref,
    label: 'borrowers',
    none: const <Borrower>[],
    attach: repo.watchBorrowers,
  );
}

/// One borrower of the active company (live; null when missing).
@riverpod
Stream<Borrower?> borrower(Ref ref, String borrowerId) {
  final repo = ref.watch(borrowerRepositoryProvider);
  return watchCompanyScoped<Borrower?>(
    ref,
    label: 'borrower',
    none: null,
    attach: (String cid) => repo.watchBorrower(cid, borrowerId),
  );
}

/// List filter chips.
enum BorrowerFilter {
  all('All'),
  active('Active only'),
  dueThisWeek('Due this week'),
  overdue('Overdue');

  const BorrowerFilter(this.label);

  final String label;
}

/// The search field text and the selected filter chip.
final class BorrowerQuery {
  const BorrowerQuery({this.text = '', this.filter = BorrowerFilter.all});

  final String text;
  final BorrowerFilter filter;
}

@Riverpod(keepAlive: true)
class BorrowerQueryState extends _$BorrowerQueryState {
  @override
  BorrowerQuery build() {
    ref.watch(
      activeCompanyIdProvider.select((AsyncValue<String?> v) => v.value),
    );
    return const BorrowerQuery();
  }

  void setText(String text) =>
      state = BorrowerQuery(text: text, filter: state.filter);

  void setFilter(BorrowerFilter filter) =>
      state = BorrowerQuery(text: state.text, filter: filter);
}

/// One row of the borrower list.
final class BorrowerListItem {
  const BorrowerListItem(this.borrower, this.stats);

  final Borrower borrower;
  final BorrowerListStats stats;
}

final RegExp _phoneQuery = RegExp(r'^[\d\s+\-()]+$');
final RegExp _nonDigit = RegExp(r'\D');

/// Whether [b] matches the search [text]: name (case-insensitive substring)
/// or, when the text looks like a phone number, the digits of the primary
/// phone or of any other phone.
bool matchesBorrowerQuery(Borrower b, String text) {
  final q = text.trim();
  if (q.isEmpty) return true;
  if (_phoneQuery.hasMatch(q)) {
    final digits = q.replaceAll(_nonDigit, '');
    if (digits.isNotEmpty) {
      bool has(String e164) => e164.replaceAll(_nonDigit, '').contains(digits);
      if (has(b.phoneE164)) return true;
      for (final p in b.otherPhones ?? const <BorrowerPhone>[]) {
        if (has(p.e164)) return true;
      }
    }
  }
  return b.nameLower.contains(q.toLowerCase());
}

/// Whether [stats] passes [filter].
bool matchesBorrowerFilter(BorrowerListStats stats, BorrowerFilter filter) =>
    switch (filter) {
      BorrowerFilter.all => true,
      BorrowerFilter.active => stats.activeCount > 0,
      BorrowerFilter.dueThisWeek => stats.dueThisWeek,
      BorrowerFilter.overdue => stats.standing == Standing.overdue,
    };

/// Every borrower with their list figures (no search applied).
@Riverpod(keepAlive: true)
AsyncValue<List<BorrowerListItem>> borrowerItems(Ref ref) {
  final list = ref.watch(borrowersProvider);
  final byBorrower = ref.watch(projectionsByBorrowerProvider);
  // No promises while the views load: the pre-promise standings.
  final views = ref.watch(activePromiseViewsProvider).value;
  final today = ref.watch(todayProvider);
  return list.whenData(
    (List<Borrower> bs) => <BorrowerListItem>[
      for (final b in bs)
        BorrowerListItem(
          b,
          borrowerListStats(
            byBorrower[b.id] ?? const <ContractProjection>[],
            today,
            views: views,
          ),
        ),
    ],
  );
}

/// The borrower list after search text and filter chip.
@Riverpod(keepAlive: true)
AsyncValue<List<BorrowerListItem>> borrowerSearch(Ref ref) {
  final query = ref.watch(borrowerQueryStateProvider);
  return ref
      .watch(borrowerItemsProvider)
      .whenData(
        (List<BorrowerListItem> items) => <BorrowerListItem>[
          for (final i in items)
            if (matchesBorrowerQuery(i.borrower, query.text) &&
                matchesBorrowerFilter(i.stats, query.filter))
              i,
        ],
      );
}

/// A borrower's closed / rolled-over contracts (on demand).
@riverpod
Stream<List<Contract>> borrowerHistoryContracts(Ref ref, String borrowerId) {
  final repo = ref.watch(ledgerSnapshotRepositoryProvider);
  return watchCompanyScoped<List<Contract>>(
    ref,
    label: 'borrower history contracts',
    none: const <Contract>[],
    attach: (String cid) => repo.watchBorrowerHistoryContracts(cid, borrowerId),
  );
}

/// Transactions of a borrower's inactive contracts (on demand).
@riverpod
Stream<List<LedgerTransaction>> borrowerHistoryTransactions(
  Ref ref,
  String borrowerId,
) {
  final repo = ref.watch(ledgerSnapshotRepositoryProvider);
  return watchCompanyScoped<List<LedgerTransaction>>(
    ref,
    label: 'borrower history transactions',
    none: const <LedgerTransaction>[],
    attach: (String cid) =>
        repo.watchBorrowerHistoryTransactions(cid, borrowerId),
  );
}

/// Profile aggregates for one borrower. Loading until the active
/// projections are ready; history (closed contracts and their transactions)
/// joins in when its on-demand queries deliver.
@riverpod
AsyncValue<BorrowerSummary> borrowerSummary(Ref ref, String borrowerId) {
  final projections = ref.watch(activeProjectionsProvider);
  final activeTx = ref.watch(activeTransactionsProvider);
  final history = ref.watch(borrowerHistoryContractsProvider(borrowerId));
  final historyTx = ref.watch(borrowerHistoryTransactionsProvider(borrowerId));
  final today = ref.watch(todayProvider);
  if (projections.hasError) {
    return AsyncError<BorrowerSummary>(
      projections.error!,
      projections.stackTrace ?? StackTrace.current,
    );
  }
  final map = projections.value;
  if (map == null || projections.isLoading) {
    return const AsyncLoading<BorrowerSummary>();
  }
  final active = <ContractProjection>[
    for (final p in map.values)
      if (p.contract.borrowerId == borrowerId) p,
  ];
  return AsyncData<BorrowerSummary>(
    summarizeBorrower(
      active: active,
      contracts: history.value ?? const <Contract>[],
      transactions: <LedgerTransaction>[
        for (final t in activeTx.value ?? const <LedgerTransaction>[])
          if (t.borrowerId == borrowerId) t,
        ...?historyTx.value,
      ],
      today: today,
      views: ref.watch(activePromiseViewsProvider).value,
    ),
  );
}

/// The outcome of [BorrowerActions.captureLocation]: [location] is set
/// exactly when [result] is a [LocationFix].
final class LocationCapture {
  const LocationCapture(this.result, this.location);

  final LocationResult result;
  final BorrowerLocation? location;
}

/// Borrower use-cases. Create, edit and archive are owner only; setting
/// the location is open to any member (the rules enforce both).
@Riverpod(keepAlive: true)
BorrowerActions borrowerActions(Ref ref) => BorrowerActions(ref);

class BorrowerActions {
  BorrowerActions(this._ref);

  final Ref _ref;

  String get _cid {
    final cid = _ref.read(activeCompanyIdProvider).value;
    if (cid == null) throw StateError('No active company');
    return cid;
  }

  /// A fresh id for a borrower the add form is about to create.
  String newBorrowerId() =>
      _ref.read(borrowerRepositoryProvider).newBorrowerId();

  /// [id]: the form's pre-generated id ([newBorrowerId]); new when null.
  Future<BorrowerCreated> create({
    String? id,
    required String name,
    required String phone,
    String? locality,
    String? notes,
    BorrowerLocation? location,
    List<BorrowerPhone>? otherPhones,
    PlacesEdit? places,
  }) async {
    final cid = _cid;
    final actor = await readActivityActor(_ref);
    return _ref
        .read(borrowerRepositoryProvider)
        .createBorrower(
          cid: cid,
          id: id,
          name: name,
          phone: phone,
          locality: locality,
          notes: notes,
          location: location,
          otherPhones: otherPhones,
          places: places,
          actor: actor,
        );
  }

  /// [before] is the borrower as the form loaded it (for the activity
  /// entry's before → after). Nothing is written when nothing changed.
  /// [otherPhones]: null keeps the stored extra numbers; an empty list
  /// removes them all.
  Future<WriteOutcome> update({
    required Borrower before,
    required String name,
    required String phone,
    String? locality,
    String? notes,
    BorrowerLocation? location,
    bool clearLocation = false,
    List<BorrowerPhone>? otherPhones,
    PlacesEdit? places,
  }) async {
    final cid = _cid;
    final actor = await readActivityActor(_ref);
    return _ref
        .read(borrowerRepositoryProvider)
        .updateBorrower(
          cid: cid,
          before: before,
          name: name,
          phone: phone,
          locality: locality,
          notes: notes,
          location: location,
          clearLocation: clearLocation,
          otherPhones: otherPhones,
          places: places,
          actor: actor,
        );
  }

  /// One GPS capture. On a fix, the location is stamped with the current
  /// user (`capturedBy` must be the writer's uid) and the clock's time.
  Future<LocationCapture> captureLocation() async {
    final result = await _ref.read(locationServiceProvider).currentLocation();
    if (result is! LocationFix) return LocationCapture(result, null);
    final uid = _ref.read(currentUidProvider);
    if (uid == null) throw StateError('Not signed in');
    final location = BorrowerLocation.captured(
      lat: result.lat,
      lng: result.lng,
      accuracyM: result.accuracyM,
      capturedAt: istInstantFromWall(_ref.read(clockProvider).nowIst()),
      capturedBy: uid,
      capturedByName: _ref.read(ledgerActorNameProvider),
    );
    return LocationCapture(result, location);
  }

  /// Sets, replaces or clears the GPS point of [place] (home or office)
  /// from the profile (any member).
  Future<WriteOutcome> setLocation(
    Borrower borrower,
    BorrowerLocation? location, {
    PlaceKind place = PlaceKind.home,
  }) async {
    final cid = _cid;
    final actor = await readActivityActor(_ref);
    return _ref
        .read(borrowerRepositoryProvider)
        .setBorrowerLocation(
          cid: cid,
          borrower: borrower,
          location: location,
          place: place,
          actor: actor,
        );
  }

  Future<bool> openAppSettings() =>
      _ref.read(locationServiceProvider).openAppSettings();

  Future<bool> openLocationSettings() =>
      _ref.read(locationServiceProvider).openLocationSettings();

  Future<WriteOutcome> archive(Borrower borrower) async {
    final cid = _cid;
    final actor = await readActivityActor(_ref);
    return _ref
        .read(borrowerRepositoryProvider)
        .archiveBorrower(cid, borrower, actor: actor);
  }
}

/// Dialer / WhatsApp launcher (overridden in tests).
@Riverpod(keepAlive: true)
ContactLauncher contactLauncher(Ref ref) => ContactLauncher();
