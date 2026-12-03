// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'attachment_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The file-system roots (override in tests with temp directories).

@ProviderFor(attachmentDirs)
final attachmentDirsProvider = AttachmentDirsProvider._();

/// The file-system roots (override in tests with temp directories).

final class AttachmentDirsProvider
    extends
        $FunctionalProvider<
          AsyncValue<AttachmentDirs>,
          AttachmentDirs,
          FutureOr<AttachmentDirs>
        >
    with $FutureModifier<AttachmentDirs>, $FutureProvider<AttachmentDirs> {
  /// The file-system roots (override in tests with temp directories).
  AttachmentDirsProvider._()
    : super(
        from: null,
        argument: null,
        retry: noRetry,
        name: r'attachmentDirsProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$attachmentDirsHash();

  @$internal
  @override
  $FutureProviderElement<AttachmentDirs> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<AttachmentDirs> create(Ref ref) {
    return attachmentDirs(ref);
  }
}

String _$attachmentDirsHash() => r'd5c60df8312acfe69994891ed6cf2719bffd59e5';

@ProviderFor(attachmentRepository)
final attachmentRepositoryProvider = AttachmentRepositoryProvider._();

final class AttachmentRepositoryProvider
    extends
        $FunctionalProvider<
          AttachmentRepository,
          AttachmentRepository,
          AttachmentRepository
        >
    with $Provider<AttachmentRepository> {
  AttachmentRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'attachmentRepositoryProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$attachmentRepositoryHash();

  @$internal
  @override
  $ProviderElement<AttachmentRepository> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  AttachmentRepository create(Ref ref) {
    return attachmentRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(AttachmentRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<AttachmentRepository>(value),
    );
  }
}

String _$attachmentRepositoryHash() =>
    r'39ef2ed918bf19c1e63a2ca9bfcc2d4228aca9cb';

/// Cloud side of the outbox and the file cache (override with a fake).

@ProviderFor(storageGateway)
final storageGatewayProvider = StorageGatewayProvider._();

/// Cloud side of the outbox and the file cache (override with a fake).

final class StorageGatewayProvider
    extends $FunctionalProvider<StorageGateway, StorageGateway, StorageGateway>
    with $Provider<StorageGateway> {
  /// Cloud side of the outbox and the file cache (override with a fake).
  StorageGatewayProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'storageGatewayProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$storageGatewayHash();

  @$internal
  @override
  $ProviderElement<StorageGateway> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  StorageGateway create(Ref ref) {
    return storageGateway(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(StorageGateway value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<StorageGateway>(value),
    );
  }
}

String _$storageGatewayHash() => r'39d1db78e1b0cdceb01cda44fa11293dc228d199';

/// Camera / gallery / PDF picking (override with a fake in tests).

@ProviderFor(attachmentSourcePicker)
final attachmentSourcePickerProvider = AttachmentSourcePickerProvider._();

/// Camera / gallery / PDF picking (override with a fake in tests).

final class AttachmentSourcePickerProvider
    extends
        $FunctionalProvider<
          AttachmentSourcePicker,
          AttachmentSourcePicker,
          AttachmentSourcePicker
        >
    with $Provider<AttachmentSourcePicker> {
  /// Camera / gallery / PDF picking (override with a fake in tests).
  AttachmentSourcePickerProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'attachmentSourcePickerProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$attachmentSourcePickerHash();

  @$internal
  @override
  $ProviderElement<AttachmentSourcePicker> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  AttachmentSourcePicker create(Ref ref) {
    return attachmentSourcePicker(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(AttachmentSourcePicker value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<AttachmentSourcePicker>(value),
    );
  }
}

String _$attachmentSourcePickerHash() =>
    r'68ba6e9c25dc5671c914837608691337b334218c';

/// Opening PDFs and sharing files (override with a fake in tests).

@ProviderFor(attachmentLauncher)
final attachmentLauncherProvider = AttachmentLauncherProvider._();

/// Opening PDFs and sharing files (override with a fake in tests).

final class AttachmentLauncherProvider
    extends
        $FunctionalProvider<
          AttachmentLauncher,
          AttachmentLauncher,
          AttachmentLauncher
        >
    with $Provider<AttachmentLauncher> {
  /// Opening PDFs and sharing files (override with a fake in tests).
  AttachmentLauncherProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'attachmentLauncherProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$attachmentLauncherHash();

  @$internal
  @override
  $ProviderElement<AttachmentLauncher> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  AttachmentLauncher create(Ref ref) {
    return attachmentLauncher(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(AttachmentLauncher value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<AttachmentLauncher>(value),
    );
  }
}

String _$attachmentLauncherHash() =>
    r'c1cebc245d7ba77842716517aeb007494384d97c';

/// Photo compression (override with a fake in tests).

@ProviderFor(imageCompressor)
final imageCompressorProvider = ImageCompressorProvider._();

/// Photo compression (override with a fake in tests).

final class ImageCompressorProvider
    extends
        $FunctionalProvider<ImageCompressor, ImageCompressor, ImageCompressor>
    with $Provider<ImageCompressor> {
  /// Photo compression (override with a fake in tests).
  ImageCompressorProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'imageCompressorProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$imageCompressorHash();

  @$internal
  @override
  $ProviderElement<ImageCompressor> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  ImageCompressor create(Ref ref) {
    return imageCompressor(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ImageCompressor value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ImageCompressor>(value),
    );
  }
}

String _$imageCompressorHash() => r'd2ccec779a2ee659eceefd1e33cc83efb06fdd67';

@ProviderFor(attachmentPreparer)
final attachmentPreparerProvider = AttachmentPreparerProvider._();

final class AttachmentPreparerProvider
    extends
        $FunctionalProvider<
          AttachmentPreparer,
          AttachmentPreparer,
          AttachmentPreparer
        >
    with $Provider<AttachmentPreparer> {
  AttachmentPreparerProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'attachmentPreparerProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$attachmentPreparerHash();

  @$internal
  @override
  $ProviderElement<AttachmentPreparer> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  AttachmentPreparer create(Ref ref) {
    return attachmentPreparer(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(AttachmentPreparer value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<AttachmentPreparer>(value),
    );
  }
}

String _$attachmentPreparerHash() =>
    r'30845297979e7a62433b17ac22907932afe34cbb';

/// The signed-in user's upload outbox, manifest loaded; null when signed
/// out. A new uid gets its own outbox (`attachment_outbox/{uid}/`); the
/// previous user's files stay on disk.

@ProviderFor(attachmentOutbox)
final attachmentOutboxProvider = AttachmentOutboxProvider._();

/// The signed-in user's upload outbox, manifest loaded; null when signed
/// out. A new uid gets its own outbox (`attachment_outbox/{uid}/`); the
/// previous user's files stay on disk.

final class AttachmentOutboxProvider
    extends
        $FunctionalProvider<
          AsyncValue<AttachmentOutbox?>,
          AttachmentOutbox?,
          FutureOr<AttachmentOutbox?>
        >
    with
        $FutureModifier<AttachmentOutbox?>,
        $FutureProvider<AttachmentOutbox?> {
  /// The signed-in user's upload outbox, manifest loaded; null when signed
  /// out. A new uid gets its own outbox (`attachment_outbox/{uid}/`); the
  /// previous user's files stay on disk.
  AttachmentOutboxProvider._()
    : super(
        from: null,
        argument: null,
        retry: noRetry,
        name: r'attachmentOutboxProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$attachmentOutboxHash();

  @$internal
  @override
  $FutureProviderElement<AttachmentOutbox?> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<AttachmentOutbox?> create(Ref ref) {
    return attachmentOutbox(ref);
  }
}

String _$attachmentOutboxHash() => r'd6bcbb6f2d52f0c14500c3c0aaf6c04bdff0f35d';

/// Everything queued in this device's outbox (live; empty when signed out
/// or before it loads).

@ProviderFor(outboxItems)
final outboxItemsProvider = OutboxItemsProvider._();

/// Everything queued in this device's outbox (live; empty when signed out
/// or before it loads).

final class OutboxItemsProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<OutboxItemStatus>>,
          List<OutboxItemStatus>,
          Stream<List<OutboxItemStatus>>
        >
    with
        $FutureModifier<List<OutboxItemStatus>>,
        $StreamProvider<List<OutboxItemStatus>> {
  /// Everything queued in this device's outbox (live; empty when signed out
  /// or before it loads).
  OutboxItemsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'outboxItemsProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$outboxItemsHash();

  @$internal
  @override
  $StreamProviderElement<List<OutboxItemStatus>> $createElement(
    $ProviderPointer pointer,
  ) => $StreamProviderElement(pointer);

  @override
  Stream<List<OutboxItemStatus>> create(Ref ref) {
    return outboxItems(ref);
  }
}

String _$outboxItemsHash() => r'c0694acfb88b2c5647461a4fff2f1d38f6d26eec';

/// The outbox state of one attachment on this device: null when it is not
/// queued here (uploaded, or added on another phone).

@ProviderFor(outboxStatus)
final outboxStatusProvider = OutboxStatusFamily._();

/// The outbox state of one attachment on this device: null when it is not
/// queued here (uploaded, or added on another phone).

final class OutboxStatusProvider
    extends
        $FunctionalProvider<
          OutboxItemStatus?,
          OutboxItemStatus?,
          OutboxItemStatus?
        >
    with $Provider<OutboxItemStatus?> {
  /// The outbox state of one attachment on this device: null when it is not
  /// queued here (uploaded, or added on another phone).
  OutboxStatusProvider._({
    required OutboxStatusFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'outboxStatusProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$outboxStatusHash();

  @override
  String toString() {
    return r'outboxStatusProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $ProviderElement<OutboxItemStatus?> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  OutboxItemStatus? create(Ref ref) {
    final argument = this.argument as String;
    return outboxStatus(ref, argument);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(OutboxItemStatus? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<OutboxItemStatus?>(value),
    );
  }

  @override
  bool operator ==(Object other) {
    return other is OutboxStatusProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$outboxStatusHash() => r'16ad496dafa2d6914bc4a6b2e4b46002ec23f5e6';

/// The outbox state of one attachment on this device: null when it is not
/// queued here (uploaded, or added on another phone).

final class OutboxStatusFamily extends $Family
    with $FunctionalFamilyOverride<OutboxItemStatus?, String> {
  OutboxStatusFamily._()
    : super(
        retry: null,
        name: r'outboxStatusProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// The outbox state of one attachment on this device: null when it is not
  /// queued here (uploaded, or added on another phone).

  OutboxStatusProvider call(String attachmentId) =>
      OutboxStatusProvider._(argument: attachmentId, from: this);

  @override
  String toString() => r'outboxStatusProvider';
}

/// Files on this device that have not uploaded yet (all companies; the
/// account-deletion warning).

@ProviderFor(pendingUploadCount)
final pendingUploadCountProvider = PendingUploadCountProvider._();

/// Files on this device that have not uploaded yet (all companies; the
/// account-deletion warning).

final class PendingUploadCountProvider
    extends $FunctionalProvider<int, int, int>
    with $Provider<int> {
  /// Files on this device that have not uploaded yet (all companies; the
  /// account-deletion warning).
  PendingUploadCountProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'pendingUploadCountProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$pendingUploadCountHash();

  @$internal
  @override
  $ProviderElement<int> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  int create(Ref ref) {
    return pendingUploadCount(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(int value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<int>(value),
    );
  }
}

String _$pendingUploadCountHash() =>
    r'c816c3c1b36c870ccd99c9f66d53c29ea0ef5f3d';

/// Attachments of a contract and its payments (live, active only, oldest
/// first). Group them with [attachmentsByParent].

@ProviderFor(attachmentsForContract)
final attachmentsForContractProvider = AttachmentsForContractFamily._();

/// Attachments of a contract and its payments (live, active only, oldest
/// first). Group them with [attachmentsByParent].

final class AttachmentsForContractProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<Attachment>>,
          List<Attachment>,
          Stream<List<Attachment>>
        >
    with $FutureModifier<List<Attachment>>, $StreamProvider<List<Attachment>> {
  /// Attachments of a contract and its payments (live, active only, oldest
  /// first). Group them with [attachmentsByParent].
  AttachmentsForContractProvider._({
    required AttachmentsForContractFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'attachmentsForContractProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$attachmentsForContractHash();

  @override
  String toString() {
    return r'attachmentsForContractProvider'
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
    return attachmentsForContract(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is AttachmentsForContractProvider &&
        other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$attachmentsForContractHash() =>
    r'ae68745332e21b31f3ec0c38a57161277254779b';

/// Attachments of a contract and its payments (live, active only, oldest
/// first). Group them with [attachmentsByParent].

final class AttachmentsForContractFamily extends $Family
    with $FunctionalFamilyOverride<Stream<List<Attachment>>, String> {
  AttachmentsForContractFamily._()
    : super(
        retry: null,
        name: r'attachmentsForContractProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// Attachments of a contract and its payments (live, active only, oldest
  /// first). Group them with [attachmentsByParent].

  AttachmentsForContractProvider call(String contractId) =>
      AttachmentsForContractProvider._(argument: contractId, from: this);

  @override
  String toString() => r'attachmentsForContractProvider';
}

/// Attachments of the borrower itself (live, active only, oldest first).

@ProviderFor(attachmentsForBorrower)
final attachmentsForBorrowerProvider = AttachmentsForBorrowerFamily._();

/// Attachments of the borrower itself (live, active only, oldest first).

final class AttachmentsForBorrowerProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<Attachment>>,
          List<Attachment>,
          Stream<List<Attachment>>
        >
    with $FutureModifier<List<Attachment>>, $StreamProvider<List<Attachment>> {
  /// Attachments of the borrower itself (live, active only, oldest first).
  AttachmentsForBorrowerProvider._({
    required AttachmentsForBorrowerFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'attachmentsForBorrowerProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$attachmentsForBorrowerHash();

  @override
  String toString() {
    return r'attachmentsForBorrowerProvider'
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
    return attachmentsForBorrower(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is AttachmentsForBorrowerProvider &&
        other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$attachmentsForBorrowerHash() =>
    r'9e3ebab65385183d93d6888673cf4ba2e57f8bf8';

/// Attachments of the borrower itself (live, active only, oldest first).

final class AttachmentsForBorrowerFamily extends $Family
    with $FunctionalFamilyOverride<Stream<List<Attachment>>, String> {
  AttachmentsForBorrowerFamily._()
    : super(
        retry: null,
        name: r'attachmentsForBorrowerProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// Attachments of the borrower itself (live, active only, oldest first).

  AttachmentsForBorrowerProvider call(String borrowerId) =>
      AttachmentsForBorrowerProvider._(argument: borrowerId, from: this);

  @override
  String toString() => r'attachmentsForBorrowerProvider';
}

/// Local-first file access for viewing and sharing.

@ProviderFor(attachmentFileCache)
final attachmentFileCacheProvider = AttachmentFileCacheProvider._();

/// Local-first file access for viewing and sharing.

final class AttachmentFileCacheProvider
    extends
        $FunctionalProvider<
          AsyncValue<AttachmentFileCache>,
          AttachmentFileCache,
          FutureOr<AttachmentFileCache>
        >
    with
        $FutureModifier<AttachmentFileCache>,
        $FutureProvider<AttachmentFileCache> {
  /// Local-first file access for viewing and sharing.
  AttachmentFileCacheProvider._()
    : super(
        from: null,
        argument: null,
        retry: noRetry,
        name: r'attachmentFileCacheProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$attachmentFileCacheHash();

  @$internal
  @override
  $FutureProviderElement<AttachmentFileCache> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<AttachmentFileCache> create(Ref ref) {
    return attachmentFileCache(ref);
  }
}

String _$attachmentFileCacheHash() =>
    r'e5193838fdd73db89b450d853302282537239811';

/// The file of [attachment] when it is already on this device, for its
/// thumbnail (null when not here yet, or when the file roots are not
/// available). Re-checked when its outbox state changes (an upload moves
/// the file into the view cache); invalidate it after a download.

@ProviderFor(attachmentThumbFile)
final attachmentThumbFileProvider = AttachmentThumbFileFamily._();

/// The file of [attachment] when it is already on this device, for its
/// thumbnail (null when not here yet, or when the file roots are not
/// available). Re-checked when its outbox state changes (an upload moves
/// the file into the view cache); invalidate it after a download.

final class AttachmentThumbFileProvider
    extends $FunctionalProvider<AsyncValue<File?>, File?, FutureOr<File?>>
    with $FutureModifier<File?>, $FutureProvider<File?> {
  /// The file of [attachment] when it is already on this device, for its
  /// thumbnail (null when not here yet, or when the file roots are not
  /// available). Re-checked when its outbox state changes (an upload moves
  /// the file into the view cache); invalidate it after a download.
  AttachmentThumbFileProvider._({
    required AttachmentThumbFileFamily super.from,
    required Attachment super.argument,
  }) : super(
         retry: null,
         name: r'attachmentThumbFileProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$attachmentThumbFileHash();

  @override
  String toString() {
    return r'attachmentThumbFileProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $FutureProviderElement<File?> $createElement($ProviderPointer pointer) =>
      $FutureProviderElement(pointer);

  @override
  FutureOr<File?> create(Ref ref) {
    final argument = this.argument as Attachment;
    return attachmentThumbFile(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is AttachmentThumbFileProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$attachmentThumbFileHash() =>
    r'8fdae7539a901a9c8c3f538e6822efead4fe36a1';

/// The file of [attachment] when it is already on this device, for its
/// thumbnail (null when not here yet, or when the file roots are not
/// available). Re-checked when its outbox state changes (an upload moves
/// the file into the view cache); invalidate it after a download.

final class AttachmentThumbFileFamily extends $Family
    with $FunctionalFamilyOverride<FutureOr<File?>, Attachment> {
  AttachmentThumbFileFamily._()
    : super(
        retry: null,
        name: r'attachmentThumbFileProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// The file of [attachment] when it is already on this device, for its
  /// thumbnail (null when not here yet, or when the file roots are not
  /// available). Re-checked when its outbox state changes (an upload moves
  /// the file into the view cache); invalidate it after a download.

  AttachmentThumbFileProvider call(Attachment attachment) =>
      AttachmentThumbFileProvider._(argument: attachment, from: this);

  @override
  String toString() => r'attachmentThumbFileProvider';
}

/// Starts the outbox once the user and the active company are resolved,
/// and re-runs it when connectivity comes back and when the app resumes.
/// Watched by the root widget.

@ProviderFor(attachmentOutboxRunner)
final attachmentOutboxRunnerProvider = AttachmentOutboxRunnerProvider._();

/// Starts the outbox once the user and the active company are resolved,
/// and re-runs it when connectivity comes back and when the app resumes.
/// Watched by the root widget.

final class AttachmentOutboxRunnerProvider
    extends
        $FunctionalProvider<
          AttachmentOutboxRunner,
          AttachmentOutboxRunner,
          AttachmentOutboxRunner
        >
    with $Provider<AttachmentOutboxRunner> {
  /// Starts the outbox once the user and the active company are resolved,
  /// and re-runs it when connectivity comes back and when the app resumes.
  /// Watched by the root widget.
  AttachmentOutboxRunnerProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'attachmentOutboxRunnerProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$attachmentOutboxRunnerHash();

  @$internal
  @override
  $ProviderElement<AttachmentOutboxRunner> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  AttachmentOutboxRunner create(Ref ref) {
    return attachmentOutboxRunner(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(AttachmentOutboxRunner value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<AttachmentOutboxRunner>(value),
    );
  }
}

String _$attachmentOutboxRunnerHash() =>
    r'891f4b7321a1ed978c843f90f6bbb5b1f59bb2e5';

/// Attachment use-cases (adding: any member; removing: owner, mirrored in
/// the rules).

@ProviderFor(attachmentActions)
final attachmentActionsProvider = AttachmentActionsProvider._();

/// Attachment use-cases (adding: any member; removing: owner, mirrored in
/// the rules).

final class AttachmentActionsProvider
    extends
        $FunctionalProvider<
          AttachmentActions,
          AttachmentActions,
          AttachmentActions
        >
    with $Provider<AttachmentActions> {
  /// Attachment use-cases (adding: any member; removing: owner, mirrored in
  /// the rules).
  AttachmentActionsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'attachmentActionsProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$attachmentActionsHash();

  @$internal
  @override
  $ProviderElement<AttachmentActions> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  AttachmentActions create(Ref ref) {
    return attachmentActions(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(AttachmentActions value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<AttachmentActions>(value),
    );
  }
}

String _$attachmentActionsHash() => r'43285bc751666c080815eca0b141c72bef00c1c7';
