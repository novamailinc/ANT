/// Host side driver for the emulator proof.
///
/// Writes every screenshot the integration test takes into the
/// folder named by ANT_EMULATOR_SHOTS, or ../emulator_screenshots
/// when that is not set, and refuses any image that is not a real
/// PNG of a plausible size. A failure screenshot is never written
/// here. The workflow captures one into CI artifacts only, and the
/// publish job keeps it out of the release.
library;

import 'dart:io';

import 'package:integration_test/integration_test_driver_extended.dart';

Future<void> main() async {
  final outPath =
      Platform.environment['ANT_EMULATOR_SHOTS'] ?? '../emulator_screenshots';
  final out = Directory(outPath);
  await out.create(recursive: true);

  await integrationDriver(
    onScreenshot: (name, image, [args]) async {
      final isPng = image.length > 10000 &&
          image[0] == 0x89 &&
          image[1] == 0x50 &&
          image[2] == 0x4E &&
          image[3] == 0x47;
      if (!isPng) {
        // ignore: avoid_print
        print('screenshot $name refused, bytes ${image.length}');
        return false;
      }
      final file = File('${out.path}/$name.png');
      await file.writeAsBytes(image, flush: true);
      // ignore: avoid_print
      print('screenshot ${file.path} ${image.length} bytes');
      return true;
    },
  );
}
