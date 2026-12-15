import 'dart:developer' as developer;

import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/time/today_provider.dart';
import '../../../domain/ledger/ledger.dart';
import '../../../domain/models/models.dart';
import '../../attachments/application/attachment_providers.dart'
    show attachmentRepositoryProvider;
import '../../company/application/company_providers.dart';
import '../../contracts/application/contract_providers.dart';
import '../../promises/application/promise_providers.dart'
    show promiseRepositoryProvider;

part 'timeline_providers.g.dart';

/// Every attachment of one loan and its payments, removed ones included
/// (live; the timeline's "added" / "removed" entries).
@riverpod
Stream<List<Attachment>> timelineAttachments(Ref ref, String contractId) {
  final repo = ref.watch(attachmentRepositoryProvider);
  return watchCompanyScoped<List<Attachment>>(
    ref,
    label: 'timeline attachments',
    none: const <Attachment>[],
    attach: (String cid) => repo.watchHistoryForContract(cid, contractId),
  );
}

/// One loan's promise and withdrawal docs, any age (live). Per loan, not
/// the company listener, so a closed loan older than its 400-day window
/// still shows its promises.
@riverpod
Stream<List<Promise>> timelinePromises(Ref ref, String contractId) {
  final repo = ref.watch(promiseRepositoryProvider);
  return watchCompanyScoped<List<Promise>>(
    ref,
    label: 'timeline promises',
    none: const <Promise>[],
    attach: (String cid) => repo.watchPromisesOf(cid, contractId),
  );
}

/// [value]'s list, or empty (logged) while it loads or after it failed:
/// attachments and promises never block the timeline.
List<T> _orEmpty<T>(AsyncValue<List<T>> value, String what) {
  if (value.hasError) {
    developer.log(
      '$what unavailable; timeline shown without them',
      name: 'ledger.timeline',
      error: value.error,
    );
  }
  return value.value ?? <T>[];
}

/// One loan's timeline and balance series (C-1 to C-3, G-1), built from
/// its own ledger records by [buildLoanTimeline] with the loan detail's
/// projection, so both read the same figures. Loading / error follow the
/// loan itself ([contractViewProvider]); Data(null) when it does not
/// exist. Attachments, promises and the rollover partner loans are
/// optional inputs: empty / unknown until they arrive.
@riverpod
AsyncValue<LoanTimeline?> contractTimeline(Ref ref, String contractId) {
  final async = ref.watch(contractViewProvider(contractId));
  if (async.hasError && !async.hasValue) {
    return AsyncError<LoanTimeline?>(
      async.error!,
      async.stackTrace ?? StackTrace.current,
    );
  }
  if (!async.hasValue) return const AsyncLoading<LoanTimeline?>();
  final view = async.requireValue;
  if (view == null) return const AsyncData<LoanTimeline?>(null);
  final c = view.contract;
  final attachments = _orEmpty(
    ref.watch(timelineAttachmentsProvider(contractId)),
    'attachments',
  );
  final promises = _orEmpty(
    ref.watch(timelinePromisesProvider(contractId)),
    'promises',
  );
  final related = <Contract>[
    for (final id in <String?>[
      c.rolledOverFromContractId,
      c.rolledOverToContractId,
    ])
      if (id != null) ?ref.watch(contractDocProvider(id)).value,
  ];
  return AsyncData<LoanTimeline?>(
    buildLoanTimeline(
      contract: c,
      installments: view.installments.values.toList(growable: false),
      transactions: view.transactions,
      events: view.events,
      promises: promises,
      attachments: attachments,
      projection: view.projection,
      today: ref.watch(todayProvider),
      relatedContracts: related,
    ),
  );
}
