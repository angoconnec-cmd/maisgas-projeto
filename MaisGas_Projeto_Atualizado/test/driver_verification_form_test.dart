import 'dart:ui' as ui;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import '../lib/features/auth/presentation/driver_verification_form.dart';

void main() {
  testWidgets(
    're-encodes a source photo to PNG instead of forwarding its bytes',
    (tester) async {
      await tester.runAsync(() async {
        final recorder = ui.PictureRecorder();
        final canvas = ui.Canvas(recorder);
        canvas.drawColor(const ui.Color(0xff315b7d), ui.BlendMode.src);
        final picture = recorder.endRecording();
        final original = await picture.toImage(132, 100);
        final fixture = (await original.toByteData(
          format: ui.ImageByteFormat.png,
        ))!;
        final prepared = await prepareDriverDocumentImage(
          fixture.buffer.asUint8List(
            fixture.offsetInBytes,
            fixture.lengthInBytes,
          ),
        );
        expect(driverDocumentImageFormat(prepared), 'png');
        expect(
          prepared.lengthInBytes,
          lessThanOrEqualTo(maxDriverDocumentUploadBytes),
        );
        original.dispose();
        picture.dispose();
      });
    },
  );

  test('adult boundary is date-based and supports leap-day birthdays', () {
    final today = DateTime(2026, 12, 9);
    expect(driverIsAdult(DateTime(2008, 12, 10), today), isFalse);
    expect(driverIsAdult(DateTime(2008, 12, 9), today), isTrue);
    expect(driverIsAdult(DateTime(2027), today), isFalse);
    expect(driverIsAdult(DateTime(1880), today), isFalse);
    expect(driverIsAdult(DateTime(2008, 2, 29), DateTime(2026, 2, 28)), isTrue);
    expect(driverBirthDateParam(DateTime(2008, 2, 1)), '2008-02-01');
  });

  test('requires licence for car and van, not tricycle', () {
    expect(driverRequiresLicence('car'), isTrue);
    expect(driverRequiresLicence('van'), isTrue);
    expect(driverRequiresLicence('tricycle'), isFalse);
  });

  test('identifies supported image formats by bytes, not extension', () {
    expect(
      driverDocumentImageFormat(
        Uint8List.fromList([255, 216, 255, 0, 0, 0, 0, 0, 0, 0, 0, 0]),
      ),
      'jpg',
    );
    expect(
      driverDocumentImageFormat(
        Uint8List.fromList('<script></script>'.codeUnits),
      ),
      isNull,
    );
    expect(
      driverDocumentImageFormat(Uint8List(maxDriverDocumentSourceBytes + 1)),
      isNull,
    );
    expect(driverDocumentImageFormat(Uint8List(1)), isNull);
  });
}
