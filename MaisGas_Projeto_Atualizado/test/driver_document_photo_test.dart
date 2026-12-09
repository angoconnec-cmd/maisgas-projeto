import 'dart:async';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:mais_gas/core/services/driver_document_photo.dart';
import 'package:mais_gas/core/services/contact_profile_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'normalises a large photo to a PNG below the private bucket limit',
    () async {
      const side = 1800;
      final pixels = Uint8List(side * side * 4);
      final random = Random(451);
      for (var i = 0; i < pixels.length; i += 4) {
        pixels[i] = random.nextInt(256);
        pixels[i + 1] = random.nextInt(256);
        pixels[i + 2] = random.nextInt(256);
        pixels[i + 3] = 255;
      }
      final decoded = Completer<ui.Image>();
      ui.decodeImageFromPixels(
        pixels,
        side,
        side,
        ui.PixelFormat.rgba8888,
        decoded.complete,
      );
      final image = await decoded.future;
      final source = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      final bytes = source!.buffer.asUint8List(
        source.offsetInBytes,
        source.lengthInBytes,
      );
      expect(bytes.length, greaterThan(maxDriverDocumentUploadBytes));
      final converted = await prepareDriverDocumentPhoto(bytes);
      expect(converted.length, lessThanOrEqualTo(maxDriverDocumentUploadBytes));
      expect(converted.take(8), [137, 80, 78, 71, 13, 10, 26, 10]);
      final codec = await ui.instantiateImageCodec(converted);
      final resized = (await codec.getNextFrame()).image;
      expect(resized.width, inInclusiveRange(1080, 1800));
      expect(resized.height, resized.width);
      resized.dispose();
      codec.dispose();
    },
  );

  test(
    'prepares profile and document photos without encoded descriptor getters',
    () async {
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder);
      canvas.drawColor(const ui.Color(0xffe76814), ui.BlendMode.src);
      final picture = recorder.endRecording();
      final original = await picture.toImage(960, 480);
      final data = (await original.toByteData(format: ui.ImageByteFormat.png))!;
      original.dispose();
      picture.dispose();
      final input = data.buffer.asUint8List(
        data.offsetInBytes,
        data.lengthInBytes,
      );

      final avatar = await prepareProfilePhoto(input);
      expect(avatar.take(8), [137, 80, 78, 71, 13, 10, 26, 10]);
      final avatarCodec = await ui.instantiateImageCodec(avatar);
      final avatarFrame = (await avatarCodec.getNextFrame()).image;
      expect(avatarFrame.width, 768);
      expect(avatarFrame.height, 384);
      avatarFrame.dispose();
      avatarCodec.dispose();

      final document = await prepareDriverDocumentPhoto(input);
      expect(document.take(8), [137, 80, 78, 71, 13, 10, 26, 10]);
      final docCodec = await ui.instantiateImageCodec(document);
      final documentFrame = (await docCodec.getNextFrame()).image;
      expect(documentFrame.width, 960);
      expect(documentFrame.height, 480);
      documentFrame.dispose();
      docCodec.dispose();
    },
  );

  test('rejects empty or invalid files before uploading', () async {
    await expectLater(
      prepareDriverDocumentPhoto(Uint8List(0)),
      throwsA(isA<FormatException>()),
    );
    await expectLater(
      prepareDriverDocumentPhoto(Uint8List.fromList([1, 2, 3])),
      throwsA(isA<FormatException>()),
    );
  });

  test(
    'uses the private bucket and the existing account-scoped document path',
    () {
      expect(driverDocumentBucket, 'private-delivery-files');
      expect(driverDocumentMimeType, 'image/png');
      expect(
        driverDocumentPath('account', 159, 'bi'),
        'account/driver-docs/159-bi.png',
      );
    },
  );
}
