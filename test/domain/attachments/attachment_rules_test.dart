import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/domain/attachments/attachment_rules.dart';
import 'package:nordic_ledger/domain/models/models.dart';

Attachment _att({bool removed = false}) => Attachment(
  id: 'a',
  parentKind: AttachmentParentKind.contract,
  parentId: 'c',
  contractId: 'c',
  borrowerId: 'b',
  kind: AttachmentKind.image,
  contentType: attachmentImageContentType,
  fileName: 'x.jpg',
  sizeBytes: 10,
  storagePath: 'companies/co/attachments/a',
  removed: removed,
  createdBy: 'u',
  createdByName: 'R',
  clientCreatedAt: DateTime.utc(2026, 12, 2),
  deviceId: 'd',
);

void main() {
  group('constants mirror the rules', () {
    test('caps', () {
      expect(maxAttachmentImageBytes, 3145728);
      expect(maxAttachmentPdfBytes, 10485760);
      expect(maxActiveAttachments, 10);
      expect(maxAttachmentCaption, 80);
      expect(maxAttachmentFileName, 120);
    });

    test('stored content types and caps per kind', () {
      expect(attachmentContentType(AttachmentKind.image), 'image/jpeg');
      expect(attachmentContentType(AttachmentKind.pdf), 'application/pdf');
      expect(maxAttachmentBytes(AttachmentKind.image), 3145728);
      expect(maxAttachmentBytes(AttachmentKind.pdf), 10485760);
    });
  });

  group('attachmentKindOf', () {
    test('by MIME type (case-insensitive)', () {
      for (final m in <String>[
        'image/jpeg',
        'image/jpg',
        'image/pjpeg',
        'IMAGE/PNG',
        'image/heic',
        'image/heif',
        ' image/webp ',
      ]) {
        expect(attachmentKindOf(mimeType: m), AttachmentKind.image, reason: m);
      }
      expect(attachmentKindOf(mimeType: 'application/pdf'), AttachmentKind.pdf);
    });

    test('by extension when the MIME type is missing or unknown', () {
      for (final n in <String>[
        'a.jpg',
        'a.JPEG',
        'scan.png',
        'IMG_1.HEIC',
        'b.heif',
        'c.webp',
      ]) {
        expect(attachmentKindOf(fileName: n), AttachmentKind.image, reason: n);
      }
      expect(attachmentKindOf(fileName: 'Deed.PDF'), AttachmentKind.pdf);
      expect(
        attachmentKindOf(mimeType: '', fileName: 'x.pdf'),
        AttachmentKind.pdf,
      );
      expect(
        attachmentKindOf(
          mimeType: 'application/octet-stream',
          fileName: 'x.png',
        ),
        AttachmentKind.image,
      );
    });

    test('anything else is not allowed', () {
      expect(attachmentKindOf(), isNull);
      expect(attachmentKindOf(mimeType: 'image/gif'), isNull);
      expect(attachmentKindOf(fileName: 'noext'), isNull);
      expect(attachmentKindOf(fileName: 'a.gif'), isNull);
      expect(attachmentKindOf(fileName: 'a.docx'), isNull);
      expect(
        attachmentKindOf(mimeType: 'text/plain', fileName: 'a.txt'),
        isNull,
      );
    });
  });

  test('validateAttachmentType', () {
    expect(validateAttachmentType(mimeType: 'image/png'), isNull);
    expect(
      validateAttachmentType(fileName: 'a.gif'),
      AttachmentError.unsupportedType,
    );
  });

  group('validateAttachmentSize', () {
    test('empty', () {
      expect(
        validateAttachmentSize(AttachmentKind.image, 0),
        AttachmentError.emptyFile,
      );
      expect(
        validateAttachmentSize(AttachmentKind.pdf, -1),
        AttachmentError.emptyFile,
      );
    });

    test('at and over the caps', () {
      expect(validateAttachmentSize(AttachmentKind.image, 3145728), isNull);
      expect(
        validateAttachmentSize(AttachmentKind.image, 3145729),
        AttachmentError.imageTooLarge,
      );
      expect(validateAttachmentSize(AttachmentKind.pdf, 10485760), isNull);
      expect(
        validateAttachmentSize(AttachmentKind.pdf, 10485761),
        AttachmentError.pdfTooLarge,
      );
    });
  });

  group('count', () {
    test('validateAttachmentCount', () {
      expect(validateAttachmentCount(9), isNull);
      expect(validateAttachmentCount(10), AttachmentError.tooMany);
      expect(validateAttachmentCount(7, adding: 3), isNull);
      expect(validateAttachmentCount(7, adding: 4), AttachmentError.tooMany);
    });

    test('remainingAttachmentSlots', () {
      expect(remainingAttachmentSlots(0), 10);
      expect(remainingAttachmentSlots(7), 3);
      expect(remainingAttachmentSlots(10), 0);
      expect(remainingAttachmentSlots(12), 0);
    });

    test('activeAttachmentCount ignores removed', () {
      expect(
        activeAttachmentCount(<Attachment>[
          _att(),
          _att(removed: true),
          _att(),
        ]),
        2,
      );
    });
  });

  group('caption', () {
    test('validateAttachmentCaption', () {
      expect(validateAttachmentCaption(null), isNull);
      expect(validateAttachmentCaption('   '), isNull);
      expect(validateAttachmentCaption('a' * 80), isNull);
      expect(validateAttachmentCaption('  ${'a' * 80}  '), isNull);
      expect(
        validateAttachmentCaption('a' * 81),
        AttachmentError.captionTooLong,
      );
      // Code points, not UTF-16 units.
      expect(validateAttachmentCaption('😀' * 80), isNull);
    });

    test('normalizeAttachmentCaption', () {
      expect(normalizeAttachmentCaption(null), isNull);
      expect(normalizeAttachmentCaption('  '), isNull);
      expect(normalizeAttachmentCaption(' Receipt '), 'Receipt');
    });
  });

  group('file name', () {
    test('validateAttachmentFileName', () {
      expect(validateAttachmentFileName('a.pdf'), isNull);
      expect(validateAttachmentFileName('a' * 120), isNull);
      expect(validateAttachmentFileName(''), AttachmentError.fileNameInvalid);
      expect(
        validateAttachmentFileName('a' * 121),
        AttachmentError.fileNameInvalid,
      );
    });

    test('clipAttachmentFileName', () {
      expect(clipAttachmentFileName('  Deed.pdf '), 'Deed.pdf');
      expect(clipAttachmentFileName('   '), 'File');
      expect(
        clipAttachmentFileName('', fallback: 'Document.pdf'),
        'Document.pdf',
      );
      final long = '${'a' * 200}.pdf';
      final clipped = clipAttachmentFileName(long);
      expect(clipped.runes.length, 120);
      expect(clipped.endsWith('.pdf'), isTrue);
      // No extension: plain cut.
      expect(clipAttachmentFileName('b' * 130), 'b' * 120);
      // An "extension" too long to keep: plain cut.
      final weird = 'x.${'y' * 150}';
      expect(clipAttachmentFileName(weird).runes.length, 120);
      expect(clipAttachmentFileName(weird).startsWith('x.y'), isTrue);
      // A leading dot is not an extension.
      expect(clipAttachmentFileName('.${'z' * 130}').runes.length, 120);
    });

    test('photoFileName uses the IST wall time passed in', () {
      expect(
        photoFileName(DateTime(2026, 12, 2, 14, 5)),
        'Photo 2026-12-02 14:05.jpg',
      );
      expect(
        photoFileName(DateTime.utc(2027, 1, 9, 7, 30, 59)),
        'Photo 2027-01-09 07:30.jpg',
      );
    });
  });

  group('validateNewAttachment', () {
    AttachmentError? v({
      String fileName = 'a.jpg',
      int sizeBytes = 100,
      int activeCount = 0,
      String? mimeType,
      String? caption,
    }) => validateNewAttachment(
      fileName: fileName,
      sizeBytes: sizeBytes,
      activeCount: activeCount,
      mimeType: mimeType,
      caption: caption,
    );

    test('ok', () {
      expect(v(), isNull);
      expect(v(fileName: 'x.pdf', sizeBytes: 9000000, caption: 'Deed'), isNull);
    });

    test('first failure wins, in order', () {
      expect(v(fileName: 'a.gif'), AttachmentError.unsupportedType);
      expect(
        v(fileName: 'a.gif', mimeType: 'image/png'),
        isNull,
        reason: 'the MIME type decides when it is known',
      );
      expect(v(sizeBytes: 0), AttachmentError.emptyFile);
      expect(v(sizeBytes: 4000000), AttachmentError.imageTooLarge);
      expect(v(activeCount: 10), AttachmentError.tooMany);
      expect(v(caption: 'c' * 81), AttachmentError.captionTooLong);
      expect(v(fileName: '${'n' * 130}.jpg'), AttachmentError.fileNameInvalid);
    });
  });

  test('every error has a user-facing message', () {
    for (final e in AttachmentError.values) {
      expect(e.message, isNotEmpty, reason: e.name);
      expect(e.message.endsWith('.'), isTrue, reason: e.name);
    }
    expect(AttachmentError.tooMany.message, contains('10'));
    expect(AttachmentError.imageTooLarge.message, contains('3 MB'));
    expect(AttachmentError.pdfTooLarge.message, contains('10 MB'));
  });
}
