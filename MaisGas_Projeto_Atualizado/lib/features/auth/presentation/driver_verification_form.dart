import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';

const maxDriverDocumentSourceBytes = 15 * 1024 * 1024;
const maxDriverDocumentUploadBytes = 5 * 1024 * 1024;

bool driverRequiresLicence(String vehicle) =>
    vehicle == 'car' || vehicle == 'van';

/// Matches Postgres date + interval '18 years'; e.g. Feb 29 becomes Feb 28
/// when the birthday's year does not have a leap day.
bool driverIsAdult(DateTime birth, DateTime today) {
  if (birth.year < 1900) return false;
  final birthdayYear = birth.year + 18;
  final maxDay = DateTime(birthdayYear, birth.month + 1, 0).day;
  final birthday = DateTime(
    birthdayYear,
    birth.month,
    birth.day.clamp(1, maxDay),
  );
  final todayDate = DateTime(today.year, today.month, today.day);
  return !birthday.isAfter(todayDate);
}

String driverBirthDateParam(DateTime value) =>
    '${value.year.toString().padLeft(4, '0')}-'
    '${value.month.toString().padLeft(2, '0')}-'
    '${value.day.toString().padLeft(2, '0')}';

String? driverDocumentImageFormat(Uint8List bytes) {
  if (bytes.length < 12 || bytes.length > maxDriverDocumentSourceBytes)
    return null;
  bool matches(int offset, List<int> prefix) =>
      listEquals(bytes.sublist(offset, offset + prefix.length), prefix);
  if (matches(0, [0xff, 0xd8, 0xff])) return 'jpg';
  if (matches(0, [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]))
    return 'png';
  if (matches(0, [0x52, 0x49, 0x46, 0x46]) &&
      matches(8, [0x57, 0x45, 0x42, 0x50])) {
    return 'webp';
  }
  return null;
}

/// Re-encode a photograph rather than forwarding original EXIF/GPS tags.
Future<Uint8List> prepareDriverDocumentImage(Uint8List bytes) async {
  if (driverDocumentImageFormat(bytes) == null) {
    throw const FormatException('unsupported_image');
  }
  final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
  ui.ImageDescriptor? descriptor;
  try {
    descriptor = await ui.ImageDescriptor.encoded(buffer);
    final width = descriptor.width;
    final height = descriptor.height;
    if (min(width, height) < 64 || width * height > 42000000) {
      throw const FormatException('image_dimensions');
    }
    for (final longEdge in [1800, 1400]) {
      final scale = min(1.0, longEdge / max(width, height));
      final codec = await descriptor.instantiateCodec(
        targetWidth: max(1, (width * scale).round()),
        targetHeight: max(1, (height * scale).round()),
      );
      ui.Image? image;
      try {
        image = (await codec.getNextFrame()).image;
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        if (png != null && png.lengthInBytes <= maxDriverDocumentUploadBytes) {
          return png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes);
        }
      } finally {
        image?.dispose();
        codec.dispose();
      }
    }
    throw const FormatException('image_size');
  } finally {
    descriptor?.dispose();
    buffer.dispose();
  }
}
