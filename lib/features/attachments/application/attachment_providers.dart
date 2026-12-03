import 'dart:async';
import 'dart:io';

import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/firebase/firebase_providers.dart';
import '../../../core/sync/attachment_outbox.dart';
import '../../../core/time/clock_provider.dart';
import '../../../domain/attachments/attachment_rules.dart';
import '../../../domain/attachments/prepared_attachment.dart';
import '../../../domain/models/models.dart';
import '../../company/application/company_providers.dart';
import '../../contracts/application/contract_providers.dart'
    show readActivityActor, requireActiveCid;
import '../../settings/application/settings_providers.dart'
    show noRetry, syncSignalsProvider;
import '../data/attachment_file_cache.dart';
import '../data/attachment_launcher.dart';
import '../data/attachment_preparer.dart';
import '../data/attachment_repository.dart';
import '../data/attachment_source_picker.dart';
import '../data/firebase_storage_gateway.dart';
import '../data/image_compressor.dart';
import 'attachment_commit.dart';

export '../../../core/sync/attachment_outbox.dart'
    show OutboxItemStatus, OutboxPhase;
export '../../../domain/attachments/prepared_attachment.dart';
export '../data/attachment_file_cache.dart';
export '../data/attachment_launcher.dart'
    show AttachmentLauncher, shareFileName;
export '../data/attachment_source_picker.dart' show AttachmentSourcePicker;
export '../data/attachment_repository.dart'
    show AttachmentParent, WriteOutcome, attachmentsField;

part 'attachment_providers.g.dart';

/// App-private directories of the attachment files.
final class AttachmentDirs {
  const AttachmentDirs({required this.support, required this.temp});

  /// `getApplicationSupportDirectory()`: the outbox and the view cache.
  final Directory support;

  /// `getTemporaryDirectory()`: compressed photos before they are added.
  final Directory temp;

  Directory get staging => Directory('${temp.path}/attachment_staging');
}

/// The file-system roots (override in tests with temp directories).
@Riverpod(keepAlive: true, retry: noRetry)
Future<AttachmentDirs> attachmentDirs(Ref ref) async => AttachmentDirs(
  support: await getApplicationSupportDirectory(),
  temp: await getTemporaryDirectory(),
);

@Riverpod(keepAlive: true)
AttachmentRepository attachmentRepository(Ref ref) => AttachmentRepository(
  firestore: ref.watch(firestoreProvider),
  clock: ref.watch(clockProvider),
);

/// Cloud side of the outbox and the file cache (override with a fake).
@Riverpod(keepAlive: true)
StorageGateway storageGateway(Ref ref) => FirebaseStorageGateway(
  storage: FirebaseStorage.instance,
  repository: ref.watch(attachmentRepositoryProvider),
);

/// Camera / gallery / PDF picking (override with a fake in tests).
@Riverpod(keepAlive: true)
AttachmentSourcePicker attachmentSourcePicker(Ref ref) =>
    SystemAttachmentSourcePicker(tempDir: getTemporaryDirectory);

/// Opening PDFs and sharing files (override with a fake in tests).
@Riverpod(keepAlive: true)
AttachmentLauncher attachmentLauncher(Ref ref) =>
    SystemAttachmentLauncher(tempDir: getTemporaryDirectory);

/// Photo compression (override with a fake in tests).
@Riverpod(keepAlive: true)
ImageCompressor imageCompressor(Ref ref) => const FlutterImageCompressor();

@Riverpod(keepAlive: true)
AttachmentPreparer attachmentPreparer(Ref ref) => AttachmentPreparer(
  compressor: ref.watch(imageCompressorProvider),
  stagingDir: () async =>
      (await ref.read(attachmentDirsProvider.future)).staging,
  clock: ref.watch(clockProvider),
);

/// The signed-in user's upload outbox, manifest loaded; null when signed
/// out. A new uid gets its own outbox (`attachment_outbox/{uid}/`); the
/// previous user's files stay on disk.
@Riverpod(keepAlive: true, retry: noRetry)
Future<AttachmentOutbox?> attachmentOutbox(Ref ref) async {
  final uid = ref.watch(currentUidProvider);
  if (uid == null) return null;
  final dirs = await ref.watch(attachmentDirsProvider.future);
  final outbox = AttachmentOutbox(
    root: dirs.support,
    uid: uid,
    gateway: ref.watch(storageGatewayProvider),
    clock: ref.watch(clockProvider),
  );
  ref.onDispose(() => unawaited(outbox.dispose()));
  await outbox.load();
  return outbox;
}

/// Everything queued in this device's outbox (live; empty when signed out
/// or before it loads).
@Riverpod(keepAlive: true)
Stream<List<OutboxItemStatus>> outboxItems(Ref ref) async* {
  final outbox = await ref.watch(attachmentOutboxProvider.future);
  if (outbox == null) {
    yield const <OutboxItemStatus>[];
    return;
  }
  yield outbox.items;
  yield* outbox.changes;
}

/// The outbox state of one attachment on this device: null when it is not
/// queued here (uploaded, or added on another phone).
@riverpod
OutboxItemStatus? outboxStatus(Ref ref, String attachmentId) {
  final items = ref.watch(outboxItemsProvider).value;
  if (items == null) return null;
  for (final i in items) {
    if (i.attachmentId == attachmentId) return i;
  }
  return null;
}

/// Files on this device that have not uploaded yet (all companies; the
/// account-deletion warning).
@riverpod
int pendingUploadCount(Ref ref) =>
    ref.watch(outboxItemsProvider).value?.length ?? 0;

/// The account-deletion warning for [n] files not uploaded yet.
String pendingUploadsWarning(int n) =>
    '${n == 1 ? '1 file has' : '$n files have'} not uploaded yet. If you '
    "delete your account now, ${n == 1 ? "it won't" : "they won't"} reach "
    'your company. Connect to the internet and wait for them first.';

/// Attachments of a contract and its payments (live, active only, oldest
/// first). Group them with [attachmentsByParent].
@riverpod
Stream<List<Attachment>> attachmentsForContract(Ref ref, String contractId) {
  final repo = ref.watch(attachmentRepositoryProvider);
  return watchCompanyScoped<List<Attachment>>(
    ref,
    label: 'contract attachments',
    none: const <Attachment>[],
    attach: (String cid) => repo.watchForContract(cid, contractId),
  );
}

/// Attachments of the borrower itself (live, active only, oldest first).
@riverpod
Stream<List<Attachment>> attachmentsForBorrower(Ref ref, String borrowerId) {
  final repo = ref.watch(attachmentRepositoryProvider);
  return watchCompanyScoped<List<Attachment>>(
    ref,
    label: 'borrower attachments',
    none: const <Attachment>[],
    attach: (String cid) => repo.watchForBorrower(cid, borrowerId),
  );
}

/// [items] grouped by `parentId` (a payment's id, the contract id or the
/// borrower id), each group in input order.
Map<String, List<Attachment>> attachmentsByParent(Iterable<Attachment> items) {
  final out = <String, List<Attachment>>{};
  for (final a in items) {
    (out[a.parentId] ??= <Attachment>[]).add(a);
  }
  return out;
}

/// Local-first file access for viewing and sharing.
@Riverpod(keepAlive: true, retry: noRetry)
Future<AttachmentFileCache> attachmentFileCache(Ref ref) async {
  final dirs = await ref.watch(attachmentDirsProvider.future);
  return AttachmentFileCache(
    root: dirs.support,
    gateway: ref.watch(storageGatewayProvider),
    outbox: await ref.watch(attachmentOutboxProvider.future),
  );
}

/// The file of [attachment] when it is already on this device, for its
/// thumbnail (null when not here yet, or when the file roots are not
/// available). Re-checked when its outbox state changes (an upload moves
/// the file into the view cache); invalidate it after a download.
@riverpod
Future<File?> attachmentThumbFile(Ref ref, Attachment attachment) async {
  ref.watch(outboxStatusProvider(attachment.id));
  try {
    return await ref.read(attachmentActionsProvider).localFile(attachment);
  } on Object {
    return null;
  }
}

/// Starts the outbox once the user and the active company are resolved,
/// and re-runs it when connectivity comes back and when the app resumes.
/// Watched by the root widget.
@Riverpod(keepAlive: true)
AttachmentOutboxRunner attachmentOutboxRunner(Ref ref) {
  final runner = AttachmentOutboxRunner();
  ref.onDispose(runner.dispose);
  final cid = ref.watch(activeCompanyIdProvider).value;
  final outbox = ref.watch(attachmentOutboxProvider).value;
  if (cid != null && outbox != null) {
    runner.start(outbox, ref.watch(syncSignalsProvider).online());
  }
  return runner;
}

/// The outbox triggers: start, connectivity regained, app resumed (the
/// fourth, "right after enqueue", is in [commitWithAttachments]).
class AttachmentOutboxRunner {
  StreamSubscription<bool>? _online;
  AppLifecycleListener? _lifecycle;
  bool _wasOnline = true;

  bool get isRunning => _online != null;

  void start(
    AttachmentOutbox outbox,
    Stream<bool> online, {
    bool listenLifecycle = true,
  }) {
    dispose();
    // Failed entries get one automatic retry per session (F5); the reset
    // is synchronous, so this kick already processes them.
    unawaited(outbox.retryFailedOnce());
    outbox.kick();
    _online = online.listen((bool on) {
      if (on && !_wasOnline) unawaited(outbox.wake());
      _wasOnline = on;
    }, onError: (Object _) {});
    if (listenLifecycle) {
      _lifecycle = AppLifecycleListener(onResume: outbox.kick);
    }
  }

  void dispose() {
    unawaited(_online?.cancel());
    _online = null;
    _lifecycle?.dispose();
    _lifecycle = null;
    _wasOnline = true;
  }
}

/// Runs [commit] with [files] enqueued first (see [commitWithAttachments]).
Future<T> runWithAttachments<T>(
  Ref ref, {
  required String cid,
  required List<PreparedAttachment> files,
  required Future<T> Function() commit,
}) async {
  if (files.isEmpty) return commit();
  return commitWithAttachments<T>(
    outbox: await ref.read(attachmentOutboxProvider.future),
    cid: cid,
    files: files,
    commit: commit,
    discardStaging: ref.read(attachmentPreparerProvider).discard,
  );
}

/// Attachment use-cases (adding: any member; removing: owner, mirrored in
/// the rules).
@Riverpod(keepAlive: true)
AttachmentActions attachmentActions(Ref ref) => AttachmentActions(ref);

class AttachmentActions {
  AttachmentActions(this._ref);

  final Ref _ref;

  /// Validates and processes one picked file (photos are compressed).
  /// [activeCount] counts the item's active attachments plus those already
  /// picked in this flow. Throws [ValidationFailure] with the inline copy.
  Future<PreparedAttachment> prepare(
    PickedAttachmentFile file, {
    String? caption,
    int activeCount = 0,
  }) => _ref
      .read(attachmentPreparerProvider)
      .prepare(file, caption: caption, activeCount: activeCount);

  /// The user abandoned picked files: delete their staging copies.
  Future<void> discardPrepared(Iterable<PreparedAttachment> files) =>
      _ref.read(attachmentPreparerProvider).discard(files);

  /// Adds [files] to [parent] later: n docs + one `attachmentAdded` entry
  /// in one batch, after the files are in the outbox. [activeCount] is the
  /// parent's current active count (the 10 cap).
  Future<WriteOutcome> add({
    required AttachmentParent parent,
    required List<PreparedAttachment> files,
    required int activeCount,
  }) async {
    final cid = requireActiveCid(_ref);
    final actor = await readActivityActor(_ref);
    AttachmentRepository.validateFiles(files, activeCount: activeCount);
    return runWithAttachments<WriteOutcome>(
      _ref,
      cid: cid,
      files: files,
      commit: () => _ref
          .read(attachmentRepositoryProvider)
          .addAttachments(
            cid: cid,
            parent: parent,
            files: files,
            activeCount: activeCount,
            actor: actor,
          ),
    );
  }

  /// Owner only: soft-removes [attachment]. Pass [contract] for a payment
  /// or contract attachment, [borrower] for a borrower's.
  Future<WriteOutcome> remove({
    required Attachment attachment,
    Contract? contract,
    Borrower? borrower,
    String? reason,
  }) async => _ref
      .read(attachmentRepositoryProvider)
      .remove(
        cid: requireActiveCid(_ref),
        attachment: attachment,
        actor: await readActivityActor(_ref),
        contract: contract,
        borrower: borrower,
        reason: reason,
      );

  /// "Upload failed · Retry".
  Future<void> retry(String attachmentId) async {
    final outbox = await _ref.read(attachmentOutboxProvider.future);
    await outbox?.retry(attachmentId);
  }

  /// The file to view or share: outbox → cache → download.
  Future<AttachmentFileResult> open(Attachment attachment) async =>
      (await _ref.read(attachmentFileCacheProvider.future)).open(attachment);

  /// The file when it is already on this device (thumbnails), else null.
  Future<File?> localFile(Attachment attachment) async => (await _ref.read(
    attachmentFileCacheProvider.future,
  )).localFile(attachment);

  /// How many more files [items] (one parent's attachments) can take.
  static int remainingSlots(Iterable<Attachment> items) =>
      remainingAttachmentSlots(activeAttachmentCount(items));
}
