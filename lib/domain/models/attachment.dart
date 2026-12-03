import 'package:freezed_annotation/freezed_annotation.dart';

part 'attachment.freezed.dart';
part 'attachment.g.dart';

/// What an attachment hangs off.
@JsonEnum()
enum AttachmentParentKind { transaction, contract, borrower }

/// The stored file kind.
@JsonEnum()
enum AttachmentKind { image, pdf }

/// Upload state as stored. The outbox-local `failed` state is never stored.
@JsonEnum()
enum AttachmentStatus { pending, uploaded }

/// `companies/{cid}/attachments/{attachmentId}` (Section 2 addendum
/// 2026-12-02, Data Models). Metadata only; the file itself is the Storage
/// object at [storagePath]. Separate from transactions, which stay
/// immutable.
///
/// Unset optional fields are omitted from the written doc (not stored as
/// null), so the create doc carries only what the rules expect and the
/// later updates add `uploadedAt` / `removed*` keys.
@freezed
abstract class Attachment with _$Attachment {
  // Freezed copies this onto the generated class.
  // ignore: invalid_annotation_target
  @JsonSerializable(includeIfNull: false)
  const factory Attachment({
    @JsonKey(includeToJson: false) required String id,
    required AttachmentParentKind parentKind,

    /// The transaction, contract or borrower id.
    required String parentId,

    /// Set for `transaction` and `contract` parents.
    String? contractId,

    /// Always set.
    required String borrowerId,

    /// `transaction` parent only; mirrors [parentId].
    String? txId,
    required AttachmentKind kind,

    /// `image/jpeg` or `application/pdf` (see `attachment_rules.dart`).
    required String contentType,

    /// ≤ 120 code points.
    required String fileName,

    /// After compression.
    required int sizeBytes,

    /// ≤ 80 code points.
    String? caption,

    /// `companies/{cid}/attachments/{id}`.
    required String storagePath,
    @Default(AttachmentStatus.pending) AttachmentStatus status,

    /// Server time of the upload-done update.
    DateTime? uploadedAt,
    @Default(false) bool removed,
    String? removedBy,
    String? removedByName,

    /// Server time of the owner's remove.
    DateTime? removedAt,
    String? removeReason,
    required String createdBy,
    required String createdByName,

    /// Server timestamp; null while the write is pending (offline).
    DateTime? createdAt,

    /// Client time of the action (ordering, works offline).
    required DateTime clientCreatedAt,
    required String deviceId,
    @Default(1) int schemaVersion,
  }) = _Attachment;

  const Attachment._();

  factory Attachment.fromJson(Map<String, dynamic> json) =>
      _$AttachmentFromJson(json);

  /// Not soft-removed (counts towards the per-item cap).
  bool get isActive => !removed;

  bool get isImage => kind == AttachmentKind.image;

  bool get isUploaded => status == AttachmentStatus.uploaded;
}
