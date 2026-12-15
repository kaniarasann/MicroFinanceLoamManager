// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'timeline_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Every attachment of one loan and its payments, removed ones included
/// (live; the timeline's "added" / "removed" entries).

@ProviderFor(timelineAttachments)
final timelineAttachmentsProvider = TimelineAttachmentsFamily._();

/// Every attachment of one loan and its payments, removed ones included
/// (live; the timeline's "added" / "removed" entries).

final class TimelineAttachmentsProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<Attachment>>,
          List<Attachment>,
          Stream<List<Attachment>>
        >
    with $FutureModifier<List<Attachment>>, $StreamProvider<List<Attachment>> {
  /// Every attachment of one loan and its payments, removed ones included
  /// (live; the timeline's "added" / "removed" entries).
  TimelineAttachmentsProvider._({
    required TimelineAttachmentsFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'timelineAttachmentsProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$timelineAttachmentsHash();

  @override
  String toString() {
    return r'timelineAttachmentsProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $StreamProviderElement<List<Attachment>> $createElement(
    $ProviderPointer pointer,
  ) => $StreamProviderElement(pointer);

  @override
  Stream<List<Attachment>> create(Ref ref) {
    final argument = this.argument as String;
    return timelineAttachments(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is TimelineAttachmentsProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$timelineAttachmentsHash() =>
    r'2cd4265ed3a664c8f18f5dd58508f9200d2fb4cd';

/// Every attachment of one loan and its payments, removed ones included
/// (live; the timeline's "added" / "removed" entries).

final class TimelineAttachmentsFamily extends $Family
    with $FunctionalFamilyOverride<Stream<List<Attachment>>, String> {
  TimelineAttachmentsFamily._()
    : super(
        retry: null,
        name: r'timelineAttachmentsProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// Every attachment of one loan and its payments, removed ones included
  /// (live; the timeline's "added" / "removed" entries).

  TimelineAttachmentsProvider call(String contractId) =>
      TimelineAttachmentsProvider._(argument: contractId, from: this);

  @override
  String toString() => r'timelineAttachmentsProvider';
}

/// One loan's promise and withdrawal docs, any age (live). Per loan, not
/// the company listener, so a closed loan older than its 400-day window
/// still shows its promises.

@ProviderFor(timelinePromises)
final timelinePromisesProvider = TimelinePromisesFamily._();

/// One loan's promise and withdrawal docs, any age (live). Per loan, not
/// the company listener, so a closed loan older than its 400-day window
/// still shows its promises.

final class TimelinePromisesProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<Promise>>,
          List<Promise>,
          Stream<List<Promise>>
        >
    with $FutureModifier<List<Promise>>, $StreamProvider<List<Promise>> {
  /// One loan's promise and withdrawal docs, any age (live). Per loan, not
  /// the company listener, so a closed loan older than its 400-day window
  /// still shows its promises.
  TimelinePromisesProvider._({
    required TimelinePromisesFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'timelinePromisesProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$timelinePromisesHash();

  @override
  String toString() {
    return r'timelinePromisesProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $StreamProviderElement<List<Promise>> $createElement(
    $ProviderPointer pointer,
  ) => $StreamProviderElement(pointer);

  @override
  Stream<List<Promise>> create(Ref ref) {
    final argument = this.argument as String;
    return timelinePromises(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is TimelinePromisesProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$timelinePromisesHash() => r'2872914536a0ee2308a31eab2f4d9ce60c4735fb';

/// One loan's promise and withdrawal docs, any age (live). Per loan, not
/// the company listener, so a closed loan older than its 400-day window
/// still shows its promises.

final class TimelinePromisesFamily extends $Family
    with $FunctionalFamilyOverride<Stream<List<Promise>>, String> {
  TimelinePromisesFamily._()
    : super(
        retry: null,
        name: r'timelinePromisesProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// One loan's promise and withdrawal docs, any age (live). Per loan, not
  /// the company listener, so a closed loan older than its 400-day window
  /// still shows its promises.

  TimelinePromisesProvider call(String contractId) =>
      TimelinePromisesProvider._(argument: contractId, from: this);

  @override
  String toString() => r'timelinePromisesProvider';
}

/// One loan's timeline and balance series (C-1 to C-3, G-1), built from
/// its own ledger records by [buildLoanTimeline] with the loan detail's
/// projection, so both read the same figures. Loading / error follow the
/// loan itself ([contractViewProvider]); Data(null) when it does not
/// exist. Attachments, promises and the rollover partner loans are
/// optional inputs: empty / unknown until they arrive.

@ProviderFor(contractTimeline)
final contractTimelineProvider = ContractTimelineFamily._();

/// One loan's timeline and balance series (C-1 to C-3, G-1), built from
/// its own ledger records by [buildLoanTimeline] with the loan detail's
/// projection, so both read the same figures. Loading / error follow the
/// loan itself ([contractViewProvider]); Data(null) when it does not
/// exist. Attachments, promises and the rollover partner loans are
/// optional inputs: empty / unknown until they arrive.

final class ContractTimelineProvider
    extends
        $FunctionalProvider<
          AsyncValue<LoanTimeline?>,
          AsyncValue<LoanTimeline?>,
          AsyncValue<LoanTimeline?>
        >
    with $Provider<AsyncValue<LoanTimeline?>> {
  /// One loan's timeline and balance series (C-1 to C-3, G-1), built from
  /// its own ledger records by [buildLoanTimeline] with the loan detail's
  /// projection, so both read the same figures. Loading / error follow the
  /// loan itself ([contractViewProvider]); Data(null) when it does not
  /// exist. Attachments, promises and the rollover partner loans are
  /// optional inputs: empty / unknown until they arrive.
  ContractTimelineProvider._({
    required ContractTimelineFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'contractTimelineProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$contractTimelineHash();

  @override
  String toString() {
    return r'contractTimelineProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $ProviderElement<AsyncValue<LoanTimeline?>> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  AsyncValue<LoanTimeline?> create(Ref ref) {
    final argument = this.argument as String;
    return contractTimeline(ref, argument);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(AsyncValue<LoanTimeline?> value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<AsyncValue<LoanTimeline?>>(value),
    );
  }

  @override
  bool operator ==(Object other) {
    return other is ContractTimelineProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$contractTimelineHash() => r'a898cd6a86c7cc04900ab18615586eeda52437a0';

/// One loan's timeline and balance series (C-1 to C-3, G-1), built from
/// its own ledger records by [buildLoanTimeline] with the loan detail's
/// projection, so both read the same figures. Loading / error follow the
/// loan itself ([contractViewProvider]); Data(null) when it does not
/// exist. Attachments, promises and the rollover partner loans are
/// optional inputs: empty / unknown until they arrive.

final class ContractTimelineFamily extends $Family
    with $FunctionalFamilyOverride<AsyncValue<LoanTimeline?>, String> {
  ContractTimelineFamily._()
    : super(
        retry: null,
        name: r'contractTimelineProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// One loan's timeline and balance series (C-1 to C-3, G-1), built from
  /// its own ledger records by [buildLoanTimeline] with the loan detail's
  /// projection, so both read the same figures. Loading / error follow the
  /// loan itself ([contractViewProvider]); Data(null) when it does not
  /// exist. Attachments, promises and the rollover partner loans are
  /// optional inputs: empty / unknown until they arrive.

  ContractTimelineProvider call(String contractId) =>
      ContractTimelineProvider._(argument: contractId, from: this);

  @override
  String toString() => r'contractTimelineProvider';
}
