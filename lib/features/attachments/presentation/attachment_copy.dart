import '../../../core/firebase/write_outcome.dart';
import '../../../core/time/civil_date.dart';
import '../../../domain/activity/activity_feed.dart'
    show activityTimeLabel, istDayOf;
import '../../../domain/attachments/attachment_rules.dart';
import '../../../domain/models/models.dart';

/// User-facing copy for attachments: the picker sheet, the strip and its
/// tiles, the status pills, the viewer, open / share and remove.
abstract final class AttachmentCopy {
  static const String sectionTitle = 'Attachments';
  static const String add = 'Add';
  static const String addAttachment = 'Add attachment';
  static const String pickerTitle = 'Add attachment';
  static const String takePhoto = 'Take photo';
  static const String chooseGallery = 'Choose from gallery';
  static const String choosePdf = 'Choose PDF';
  static const String captionLabel = 'Caption (optional)';
  static const String captionHint = 'e.g. UPI screenshot';
  static const String attach = 'Attach';
  static const String cancel = 'Cancel';
  static const String preparing = 'Preparing the file…';
  static const String pickFailed =
      "Couldn't open that file. Try again or choose another one.";

  /// Borrower attachments only (exact copy, Section 1 addendum 2026-12-02).
  static const String aadhaarHint =
      'For Aadhaar, upload only the masked Aadhaar (first 8 digits hidden).';

  static const String none = 'No attachments yet.';
  static const String recordHelper =
      'Receipts or screenshots. They upload when you are online.';

  /// The 10-per-item cap is reached.
  static const String limitReached =
      'Limit reached: $maxActiveAttachments files here.';

  /// "3 of 10".
  static String count(int n) => '$n of $maxActiveAttachments';

  static const String added = 'Attachment added';
  static const String queued = 'Saved · will sync';

  /// [syncedText] once the server has it, else "Saved · will sync".
  static String saved(WriteOutcome outcome, String syncedText) =>
      outcome == WriteOutcome.queued ? queued : syncedText;
  static const String addFailed = "Couldn't add the attachment. Try again.";

  // Status.
  static const String waitingToUpload = 'Waiting to upload';
  static const String retrying = 'Waiting to upload · retrying';
  static const String uploading = 'Uploading';
  static const String uploadFailed = 'Upload failed · Retry';
  static const String retryQueued = 'Retrying the upload';

  /// Someone else's file that has not reached the cloud yet.
  static String othersPending(String name) {
    final n = name.trim();
    return n.isEmpty
        ? "Waiting for upload from another member's phone"
        : "Waiting for upload from $n's phone";
  }

  // Viewing and sharing.
  static const String open = 'Open';
  static const String share = 'Share';
  static const String availableWhenOnline = 'Available when online';
  static const String noPdfViewer =
      'No app on this phone can open PDFs. Share it instead.';
  static const String shareFailed = "Couldn't share the file.";
  static const String openFailed = "Couldn't open the file.";
  static const String close = 'Close';

  // Removing (owner only).
  static const String remove = 'Remove';
  static const String removeTitle = 'Remove attachment?';
  static String removeBody(Attachment a) =>
      '"${a.fileName}" will be hidden for everyone in the company. The '
      'removal is recorded in Recent activity.';
  static const String reasonLabel = 'Reason (optional)';
  static const String reasonHint = 'e.g. Wrong photo';
  static const String removed = 'Attachment removed';
  static const String removeFailed =
      "Couldn't remove the attachment. Try again.";

  /// Payment row menu / sheet.
  static const String paymentAttachments = 'Payment attachments';
  static const String reversalAttachments = 'Reversal attachments';

  /// "1 attachment" / "3 attachments" (semantics of the count badge).
  static String countSemantics(int n) =>
      '$n ${n == 1 ? 'attachment' : 'attachments'}';

  /// "240 KB · Ravi · 2 Dec 2026, 14:05" (IST).
  static String meta(Attachment a) {
    final by = a.createdByName.trim();
    final at = a.createdAt ?? a.clientCreatedAt;
    return <String>[
      formatFileSize(a.sizeBytes),
      if (by.isNotEmpty) by,
      '${formatCivilDate(istDayOf(at))}, ${activityTimeLabel(at)}',
    ].join(' · ');
  }
}

/// "850 B", "240 KB", "1.2 MB" (1 KB = 1024 bytes).
String formatFileSize(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).round()} KB';
  final mb = bytes / (1024 * 1024);
  return '${mb.toStringAsFixed(mb >= 10 ? 0 : 1)} MB';
}
