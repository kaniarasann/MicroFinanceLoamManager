import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_image_compress/flutter_image_compress.dart';

/// Longest edge of a stored photo, in pixels.
const int maxPhotoLongEdge = 1600;

/// JPEG quality of a stored photo.
const int photoJpegQuality = 80;

/// Re-encodes a picked photo (JPEG, PNG, HEIC or WebP) as a JPEG of at most
/// [maxPhotoLongEdge] px on the long edge, quality [photoJpegQuality], with
/// EXIF (including the photo's GPS) stripped. Injectable so tests and the
/// picker flow never need the native plugin.
abstract interface class ImageCompressor {
  /// Writes the JPEG to [targetPath] (must end in `.jpg`) and returns its
  /// size in bytes. Throws when the image cannot be decoded.
  Future<int> compressToJpeg({
    required String sourcePath,
    required String targetPath,
  });
}

/// The short edge to pass as `minWidth`/`minHeight` so that the plugin's
/// scaling (`scale = max(1, min(w / m, h / m))`) brings the long edge of a
/// [width] × [height] image down to [maxLongEdge]. Null when the image
/// already fits.
int? shortEdgeTarget(
  int width,
  int height, {
  int maxLongEdge = maxPhotoLongEdge,
}) {
  final long = width > height ? width : height;
  final short = width > height ? height : width;
  if (long <= maxLongEdge) return null;
  final target = short * maxLongEdge ~/ long;
  return target < 1 ? 1 : target;
}

/// [ImageCompressor] over `flutter_image_compress` (runs on the plugin's
/// native thread). The first pass caps the **short** edge at 1600 (the
/// plugin's semantics) and bakes in the EXIF rotation; when the long edge
/// is still over 1600 a second pass from that JPEG scales it exactly.
final class FlutterImageCompressor implements ImageCompressor {
  const FlutterImageCompressor();

  @override
  Future<int> compressToJpeg({
    required String sourcePath,
    required String targetPath,
  }) async {
    final first = await FlutterImageCompress.compressAndGetFile(
      sourcePath,
      targetPath,
      minWidth: maxPhotoLongEdge,
      minHeight: maxPhotoLongEdge,
      quality: photoJpegQuality,
    );
    if (first == null) {
      throw const FileSystemException('The photo could not be compressed.');
    }
    final size = await _dimensions(targetPath);
    final short = size == null
        ? null
        : shortEdgeTarget(size.width, size.height);
    if (short != null) {
      final second =
          '${targetPath.substring(0, targetPath.length - 4)}'
          '_2.jpg';
      final again = await FlutterImageCompress.compressAndGetFile(
        targetPath,
        second,
        minWidth: short,
        minHeight: short,
        quality: photoJpegQuality,
      );
      if (again != null) {
        await File(second).rename(targetPath);
      }
    }
    return File(targetPath).length();
  }

  /// The encoded image's size without decoding it (null when unreadable).
  static Future<({int width, int height})?> _dimensions(String path) async {
    try {
      final buffer = await ui.ImmutableBuffer.fromFilePath(path);
      final descriptor = await ui.ImageDescriptor.encoded(buffer);
      final size = (width: descriptor.width, height: descriptor.height);
      descriptor.dispose();
      buffer.dispose();
      return size;
    } on Object {
      return null;
    }
  }
}
