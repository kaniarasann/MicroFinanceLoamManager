import 'dart:io';

import 'package:firebase_storage/firebase_storage.dart';

import '../../../core/sync/attachment_outbox.dart';
import 'attachment_repository.dart';

/// [StorageGateway] over Firebase Cloud Storage plus the attachment
/// metadata docs. Firebase errors become [StorageGatewayException] with the
/// Firebase code (`unauthorized`, `permission-denied`, `unavailable`, ...).
final class FirebaseStorageGateway implements StorageGateway {
  FirebaseStorageGateway({
    required FirebaseStorage storage,
    required AttachmentRepository repository,
  }) : _storage = storage,
       _repo = repository;

  final FirebaseStorage _storage;
  final AttachmentRepository _repo;

  static Future<T> _guard<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on FirebaseException catch (e) {
      throw StorageGatewayException(e.code, e.message);
    }
  }

  @override
  Future<RemoteAttachmentState> remoteState(String cid, String attachmentId) =>
      _guard(() => _repo.remoteState(cid, attachmentId));

  @override
  Future<void> upload({
    required String storagePath,
    required File file,
    required String contentType,
    required Map<String, String> customMetadata,
  }) => _guard(() async {
    await _storage
        .ref(storagePath)
        .putFile(
          file,
          SettableMetadata(
            contentType: contentType,
            customMetadata: customMetadata,
          ),
        );
  });

  @override
  Future<bool> objectExists(String storagePath) async {
    try {
      await _storage.ref(storagePath).getMetadata();
      return true;
    } on FirebaseException catch (e) {
      if (e.code == 'object-not-found') return false;
      throw StorageGatewayException(e.code, e.message);
    }
  }

  @override
  Future<void> markUploaded(String cid, String attachmentId) =>
      _guard(() => _repo.markUploaded(cid, attachmentId));

  @override
  Future<void> download(String storagePath, File destination) =>
      _guard(() async {
        await _storage.ref(storagePath).writeToFile(destination);
      });
}
