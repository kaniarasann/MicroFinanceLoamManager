// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'report_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(reportRepository)
final reportRepositoryProvider = ReportRepositoryProvider._();

final class ReportRepositoryProvider
    extends
        $FunctionalProvider<
          ReportRepository,
          ReportRepository,
          ReportRepository
        >
    with $Provider<ReportRepository> {
  ReportRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'reportRepositoryProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$reportRepositoryHash();

  @$internal
  @override
  $ProviderElement<ReportRepository> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  ReportRepository create(Ref ref) {
    return reportRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ReportRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ReportRepository>(value),
    );
  }
}

String _$reportRepositoryHash() => r'865a9252b5dd81659308f53c1224764b3b94565f';

@ProviderFor(reportExporter)
final reportExporterProvider = ReportExporterProvider._();

final class ReportExporterProvider
    extends $FunctionalProvider<ReportExporter, ReportExporter, ReportExporter>
    with $Provider<ReportExporter> {
  ReportExporterProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'reportExporterProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$reportExporterHash();

  @$internal
  @override
  $ProviderElement<ReportExporter> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  ReportExporter create(Ref ref) {
    return reportExporter(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ReportExporter value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ReportExporter>(value),
    );
  }
}

String _$reportExporterHash() => r'0e0eea67cd0a51713508a8f01a0fe2cc12f8fa9c';

/// This month / Last month / Custom (IST, at most 366 days). Reset when the
/// Reports screen closes.

@ProviderFor(ReportRangeController)
final reportRangeControllerProvider = ReportRangeControllerProvider._();

/// This month / Last month / Custom (IST, at most 366 days). Reset when the
/// Reports screen closes.
final class ReportRangeControllerProvider
    extends $NotifierProvider<ReportRangeController, ReportRangeState> {
  /// This month / Last month / Custom (IST, at most 366 days). Reset when the
  /// Reports screen closes.
  ReportRangeControllerProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'reportRangeControllerProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$reportRangeControllerHash();

  @$internal
  @override
  ReportRangeController create() => ReportRangeController();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ReportRangeState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ReportRangeState>(value),
    );
  }
}

String _$reportRangeControllerHash() =>
    r'db345a1d211060c3f1ae3b083b6f5bcf93599a46';

/// This month / Last month / Custom (IST, at most 366 days). Reset when the
/// Reports screen closes.

abstract class _$ReportRangeController extends $Notifier<ReportRangeState> {
  ReportRangeState build();
  @$mustCallSuper
  @override
  void runBuild() {
    final ref = this.ref as $Ref<ReportRangeState, ReportRangeState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<ReportRangeState, ReportRangeState>,
              ReportRangeState,
              Object?,
              Object?
            >;
    element.handleCreate(ref, build);
  }
}

/// The sections to include; Summary is always on.

@ProviderFor(ReportSectionsController)
final reportSectionsControllerProvider = ReportSectionsControllerProvider._();

/// The sections to include; Summary is always on.
final class ReportSectionsControllerProvider
    extends $NotifierProvider<ReportSectionsController, Set<ReportSection>> {
  /// The sections to include; Summary is always on.
  ReportSectionsControllerProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'reportSectionsControllerProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$reportSectionsControllerHash();

  @$internal
  @override
  ReportSectionsController create() => ReportSectionsController();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(Set<ReportSection> value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<Set<ReportSection>>(value),
    );
  }
}

String _$reportSectionsControllerHash() =>
    r'9109be886042023de9e052605e6ab816e4d18c64';

/// The sections to include; Summary is always on.

abstract class _$ReportSectionsController
    extends $Notifier<Set<ReportSection>> {
  Set<ReportSection> build();
  @$mustCallSuper
  @override
  void runBuild() {
    final ref = this.ref as $Ref<Set<ReportSection>, Set<ReportSection>>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<Set<ReportSection>, Set<ReportSection>>,
              Set<ReportSection>,
              Object?,
              Object?
            >;
    element.handleCreate(ref, build);
  }
}

/// The rows of [range] for the active company, read once per range (server
/// first, cache when offline).

@ProviderFor(reportData)
final reportDataProvider = ReportDataFamily._();

/// The rows of [range] for the active company, read once per range (server
/// first, cache when offline).

final class ReportDataProvider
    extends
        $FunctionalProvider<
          AsyncValue<ReportData>,
          ReportData,
          FutureOr<ReportData>
        >
    with $FutureModifier<ReportData>, $FutureProvider<ReportData> {
  /// The rows of [range] for the active company, read once per range (server
  /// first, cache when offline).
  ReportDataProvider._({
    required ReportDataFamily super.from,
    required ReportRange super.argument,
  }) : super(
         retry: null,
         name: r'reportDataProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$reportDataHash();

  @override
  String toString() {
    return r'reportDataProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $FutureProviderElement<ReportData> $createElement($ProviderPointer pointer) =>
      $FutureProviderElement(pointer);

  @override
  FutureOr<ReportData> create(Ref ref) {
    final argument = this.argument as ReportRange;
    return reportData(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is ReportDataProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$reportDataHash() => r'aa1a132eb7aa8d969c60d466602b465615a028dd';

/// The rows of [range] for the active company, read once per range (server
/// first, cache when offline).

final class ReportDataFamily extends $Family
    with $FunctionalFamilyOverride<FutureOr<ReportData>, ReportRange> {
  ReportDataFamily._()
    : super(
        retry: null,
        name: r'reportDataProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// The rows of [range] for the active company, read once per range (server
  /// first, cache when offline).

  ReportDataProvider call(ReportRange range) =>
      ReportDataProvider._(argument: range, from: this);

  @override
  String toString() => r'reportDataProvider';
}

/// The report for the chosen range and sections, or null while the custom
/// dates are invalid. The preview and both exports render this model.

@ProviderFor(reportPreview)
final reportPreviewProvider = ReportPreviewProvider._();

/// The report for the chosen range and sections, or null while the custom
/// dates are invalid. The preview and both exports render this model.

final class ReportPreviewProvider
    extends
        $FunctionalProvider<
          AsyncValue<ReportModel>?,
          AsyncValue<ReportModel>?,
          AsyncValue<ReportModel>?
        >
    with $Provider<AsyncValue<ReportModel>?> {
  /// The report for the chosen range and sections, or null while the custom
  /// dates are invalid. The preview and both exports render this model.
  ReportPreviewProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'reportPreviewProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$reportPreviewHash();

  @$internal
  @override
  $ProviderElement<AsyncValue<ReportModel>?> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  AsyncValue<ReportModel>? create(Ref ref) {
    return reportPreview(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(AsyncValue<ReportModel>? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<AsyncValue<ReportModel>?>(value),
    );
  }
}

String _$reportPreviewHash() => r'26b14db1571de6f9628fd2f00202442cf0fa9772';
