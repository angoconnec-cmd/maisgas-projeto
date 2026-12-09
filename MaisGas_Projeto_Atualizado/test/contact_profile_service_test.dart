import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:mais_gas/core/services/contact_profile_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('normalizes Angola mobile numbers without accepting extra text', () {
    expect(normalizeContactPhone('923 456 789'), '+244923456789');
    expect(normalizeContactPhone('+244 (923) 456-789'), '+244923456789');
    expect(normalizeContactPhone('244923456789'), '+244923456789');
    expect(normalizeContactPhone('call 923456789'), isNull);
    expect(normalizeContactPhone('92345678'), isNull);
    expect(normalizeContactPhone('+351923456789'), isNull);
  });

  test('requires a usable name', () {
    expect(validateContactName('  Maria Silva  '), isNull);
    expect(validateContactName('  A  '), isNotNull);
    expect(validateContactName(List.filled(81, 'a').join()), isNotNull);
  });

  test('normalizes a selected image to bounded PNG dimensions', () async {
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    canvas.drawRect(
      const ui.Rect.fromLTWH(0, 0, 1200, 600),
      ui.Paint()..color = const ui.Color(0xFFFF6A13),
    );
    final picture = recorder.endRecording();
    final image = await picture.toImage(1200, 600);
    final encoded = await image.toByteData(format: ui.ImageByteFormat.png);
    final normalized = await prepareProfilePhoto(encoded!.buffer.asUint8List());
    expect(normalized.length, lessThan(maxProfileAvatarBytes));
    expect(normalized.take(8), [137, 80, 78, 71, 13, 10, 26, 10]);
    final pngHeader = ByteData.sublistView(normalized);
    expect(pngHeader.getUint32(16), 768);
    expect(pngHeader.getUint32(20), 384);
    image.dispose();
    picture.dispose();
  });

  test('rejects empty or unrecognized image bytes', () async {
    await expectLater(prepareProfilePhoto(Uint8List(0)), throwsFormatException);
    await expectLater(
      prepareProfilePhoto(Uint8List.fromList([1, 2, 3])),
      throwsA(isA<Exception>()),
    );
  });
}
