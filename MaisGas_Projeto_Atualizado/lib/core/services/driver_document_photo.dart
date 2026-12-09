import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

const driverDocumentBucket = 'private-delivery-files';
const driverDocumentMimeType = 'image/png';
const maxDriverDocumentUploadBytes = 5 * 1024 * 1024;
const maxDriverDocumentSelectionBytes = 25 * 1024 * 1024;

String driverDocumentPath(String userId, int timestamp, String kind) =>
    '$userId/driver-docs/$timestamp-$kind.png';

/// Encode one readable frame in an accepted format within Storage's limit.
Future<Uint8List> prepareDriverDocumentPhoto(Uint8List input) async {
  if (input.isEmpty || input.length > maxDriverDocumentSelectionBytes) {
    throw const FormatException('driver_photo_size');
  }
  final buffer = await ui.ImmutableBuffer.fromUint8List(input);
  ui.ImageDescriptor? descriptor;
  try {
    try {
      descriptor = await ui.ImageDescriptor.encoded(buffer);
    } catch (_) {
      throw const FormatException('driver_photo_format');
    }
    final width = descriptor.width;
    final height = descriptor.height;
    if (width < 32 || height < 32 || width * height > 64000000) {
      throw const FormatException('driver_photo_dimensions');
    }
    for (final longSide in [1800, 1400, 1080]) {
      final scale = min(1.0, longSide / max(width, height));
      final codec = await descriptor.instantiateCodec(
        targetWidth: max(1, (width * scale).round()),
        targetHeight: max(1, (height * scale).round()),
      );
      try {
        final frame = await codec.getNextFrame();
        try {
          final data = await frame.image.toByteData(
            format: ui.ImageByteFormat.png,
          );
          if (data != null &&
              data.lengthInBytes <= maxDriverDocumentUploadBytes) {
            return data.buffer.asUint8List(
              data.offsetInBytes,
              data.lengthInBytes,
            );
          }
        } finally {
          frame.image.dispose();
        }
      } finally {
        codec.dispose();
      }
      if (scale == 1.0 && max(width, height) <= 1080) break;
    }
    throw const FormatException('driver_photo_size');
  } finally {
    descriptor?.dispose();
    buffer.dispose();
  }
}
