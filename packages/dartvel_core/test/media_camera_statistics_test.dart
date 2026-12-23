// The numbers a camera measurement reports, computed from the samples a
// backend hands over.
//
// The silent failures are the ones a light meter cannot see: a CFA read the
// wrong way round swaps red and blue and still looks like a colour; a box
// off by one photosite mixes the colours of a 2x2 cell; a clipped patch
// whose sensor tops out below its documented white level reads as a
// perfectly plausible, wrong, brightness.
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:dartvel_core/dartvel.dart';
import 'package:test/test.dart';

/// A Bayer frame where every red photosite reads [red], every green [green]
/// and every blue [blue], laid out as [cfa].
Uint16List bayer(
  DVCameraCfa cfa,
  int width,
  int height, {
  required int red,
  required int green,
  required int blue,
}) {
  final Uint16List out = Uint16List(width * height);
  for (int y = 0; y < height; y++) {
    for (int x = 0; x < width; x++) {
      out[y * width + x] = switch (cfa.channelAt(x, y)) {
        DVCameraChannel.red => red,
        DVCameraChannel.green => green,
        DVCameraChannel.blue => blue,
      };
    }
  }
  return out;
}

DVCameraRegionSamples rawSamples(
  List<int> samples, {
  int width = 8,
  int height = 8,
  DVCameraCfa cfa = DVCameraCfa.rggb,
  int whiteLevel = 1023,
  List<double> blackLevels = const <double>[64, 64, 64, 64],
}) => DVCameraRegionSamples(
  format: DVCameraSampleFormat.bayer16,
  width: width,
  height: height,
  samples: samples,
  cfa: cfa,
  whiteLevel: whiteLevel,
  blackLevels: blackLevels,
  settings: const DVCameraAppliedSettings(),
  exposureStart: DateTime.utc(2026, 11, 25, 12),
  exposureEnd: DateTime.utc(2026, 11, 25, 12, 0, 0, 10),
);

void main() {
  group('the colour filter array', () {
    test('each pattern names the colour of every photosite in its cell', () {
      String cell(DVCameraCfa cfa) => <String>[
        for (final (int x, int y) in <(int, int)>[(0, 0), (1, 0), (0, 1), (1, 1)])
          cfa.channelAt(x, y).name[0],
      ].join();
      expect(cell(DVCameraCfa.rggb), 'rggb');
      expect(cell(DVCameraCfa.grbg), 'grbg');
      expect(cell(DVCameraCfa.gbrg), 'gbrg');
      expect(cell(DVCameraCfa.bggr), 'bggr');
      // The cell repeats.
      expect(DVCameraCfa.bggr.channelAt(4, 6), DVCameraChannel.blue);
      expect(DVCameraCfa.bggr.channelAt(5, 7), DVCameraChannel.red);
    });

    test('Camera2 and DNG numbering reads into the same patterns', () {
      expect(DVCameraCfa.fromIndex(0), DVCameraCfa.rggb);
      expect(DVCameraCfa.fromIndex(1), DVCameraCfa.grbg);
      expect(DVCameraCfa.fromIndex(2), DVCameraCfa.gbrg);
      expect(DVCameraCfa.fromIndex(3), DVCameraCfa.bggr);
      // RGB, monochrome and near-infrared sensors are not Bayer.
      expect(DVCameraCfa.fromIndex(4), isNull);
      expect(DVCameraCfa.fromIndex(5), isNull);
    });
  });

  group('RAW region statistics', () {
    for (final DVCameraCfa cfa in DVCameraCfa.values) {
      test('${cfa.name}: red, green and blue photosites are averaged apart',
          () {
        final DVCameraMeasurement m = DVCameraMeasurement.fromSamples(
          rawSamples(bayer(cfa, 8, 8, red: 300, green: 500, blue: 200), cfa: cfa),
        );
        expect(m.raw, isTrue);
        expect(m.mean.red, 300);
        expect(m.mean.green, 500);
        expect(m.mean.blue, 200);
        expect(m.cfa, cfa);
        expect(m.maximum, 500);
        expect(m.clipped, isFalse);
        expect(m.clippedFraction, 0);
        expect(m.plateau, isFalse);
        expect(m.sampleCount, 64);
      });
    }

    test('the same frame read with the wrong pattern gives other colours', () {
      final Uint16List frame =
          bayer(DVCameraCfa.rggb, 8, 8, red: 300, green: 500, blue: 200);
      final DVCameraMeasurement wrong = DVCameraMeasurement.fromSamples(
        rawSamples(frame, cfa: DVCameraCfa.bggr),
      );
      expect(wrong.mean.red, 200);
      expect(wrong.mean.blue, 300);
      final DVCameraMeasurement shifted = DVCameraMeasurement.fromSamples(
        rawSamples(frame, cfa: DVCameraCfa.grbg),
      );
      expect(shifted.mean.green, 250, reason: 'red and blue read as green');
    });

    test('black levels are reported per channel through the pattern', () {
      final DVCameraMeasurement m = DVCameraMeasurement.fromSamples(rawSamples(
        bayer(DVCameraCfa.grbg, 4, 4, red: 100, green: 100, blue: 100),
        cfa: DVCameraCfa.grbg,
        // Row-major over the 2x2 cell: G R / B G.
        blackLevels: const <double>[60, 62, 66, 64],
      ));
      expect(m.blackLevel.red, 62);
      expect(m.blackLevel.green, 62);
      expect(m.blackLevel.blue, 66);
      expect(m.whiteLevel, 1023);
    });

    test('a photosite at 98% of the white level is clipped, and counted', () {
      final Uint16List frame =
          bayer(DVCameraCfa.rggb, 20, 20, red: 300, green: 500, blue: 200);
      frame[0] = 1003; // 0.98 * 1023 = 1002.54
      frame[22] = 1002;
      final DVCameraMeasurement m =
          DVCameraMeasurement.fromSamples(rawSamples(frame, width: 20, height: 20));
      expect(m.clipped, isTrue);
      expect(m.clippedFraction, closeTo(1 / 400, 1e-12));
      expect(m.plateau, isFalse, reason: 'two photosites are a tail, not a pile');
      expect(m.maximum, 1003);
    });

    test('a pile-up at a top value below the white level is a plateau', () {
      // A sensor whose real ceiling is 700 while its metadata says 1023:
      // every bright photosite reads 700, which must not pass as a level.
      final Uint16List frame = Uint16List(20 * 20);
      final math.Random noise = math.Random(4);
      for (int i = 0; i < frame.length; i++) {
        frame[i] = i % 10 == 0 ? 700 : 400 + noise.nextInt(50);
      }
      final DVCameraMeasurement m = DVCameraMeasurement.fromSamples(
        rawSamples(frame, width: 20, height: 20),
      );
      expect(m.clippedFraction, 0);
      expect(m.plateau, isTrue);
      expect(m.clipped, isTrue);
    });

    test('a dark frame sitting at the black level is not a plateau', () {
      final DVCameraMeasurement m = DVCameraMeasurement.fromSamples(rawSamples(
        Uint16List(16 * 16)..fillRange(0, 256, 64),
        width: 16,
        height: 16,
      ));
      expect(m.plateau, isFalse);
      expect(m.clipped, isFalse);
    });

    test('a smooth bright patch with a thin tail is not a plateau', () {
      final Uint16List frame = Uint16List(40 * 40);
      for (int i = 0; i < frame.length; i++) {
        frame[i] = 500 + (i * 7919) % 500; // spread 500..999, top value rare
      }
      final DVCameraMeasurement m = DVCameraMeasurement.fromSamples(
        rawSamples(frame, width: 40, height: 40),
      );
      expect(m.plateau, isFalse);
    });

    test('uneven is the spread of the four quarters over their mean', () {
      final Uint16List frame = Uint16List(4 * 4);
      for (int y = 0; y < 4; y++) {
        for (int x = 0; x < 4; x++) {
          frame[y * 4 + x] = x < 2 ? 100 : 300;
        }
      }
      final DVCameraMeasurement m =
          DVCameraMeasurement.fromSamples(rawSamples(frame, width: 4, height: 4));
      expect(m.uneven, closeTo((300 - 100) / 200, 1e-12));
      final DVCameraMeasurement even = DVCameraMeasurement.fromSamples(rawSamples(
        bayer(DVCameraCfa.rggb, 4, 4, red: 10, green: 10, blue: 10),
        width: 4,
        height: 4,
      ));
      expect(even.uneven, 0);
    });

    test('a sample count that does not match the size is refused', () {
      expect(
        () => DVCameraMeasurement.fromSamples(rawSamples(Uint16List(10))),
        throwsArgumentError,
      );
      expect(
        () => DVCameraMeasurement.fromSamples(DVCameraRegionSamples(
          format: DVCameraSampleFormat.bayer16,
          width: 2,
          height: 2,
          samples: Uint16List(4),
          whiteLevel: 1023,
          settings: const DVCameraAppliedSettings(),
          exposureStart: DateTime.utc(2026),
          exposureEnd: DateTime.utc(2026),
        )),
        throwsArgumentError,
        reason: 'RAW without a CFA cannot be split into colours',
      );
    });

    test('carries the settings and the exposure times through', () {
      final DVCameraMeasurement m = DVCameraMeasurement.fromSamples(
        DVCameraRegionSamples(
          format: DVCameraSampleFormat.bayer16,
          width: 2,
          height: 2,
          samples: Uint16List.fromList(<int>[1, 2, 3, 4]),
          cfa: DVCameraCfa.rggb,
          whiteLevel: 4095,
          settings: const DVCameraAppliedSettings(
            exposureTime: Duration(milliseconds: 4),
            sensitivity: 50,
            format: 'raw 4000x3000',
          ),
          exposureStart: DateTime.utc(2026, 1, 1, 0, 0, 0, 0, 100),
          exposureEnd: DateTime.utc(2026, 1, 1, 0, 0, 0, 4, 100),
        ),
      );
      expect(m.settings.sensitivity, 50);
      expect(m.settings.format, 'raw 4000x3000');
      expect(m.exposureEnd.difference(m.exposureStart),
          const Duration(milliseconds: 4));
    });
  });

  group('processed frames', () {
    test('8-bit sRGB is linearised before it is averaged', () {
      // Two pixels: sRGB 0 and sRGB 255. The mean of the light is 0.5, not
      // the linearisation of the mean code value (sRGB 128 = 0.2158).
      final DVCameraMeasurement m = DVCameraMeasurement.fromSamples(
        DVCameraRegionSamples(
          format: DVCameraSampleFormat.rgba8,
          width: 2,
          height: 1,
          samples: Uint8List.fromList(<int>[0, 0, 0, 255, 255, 255, 255, 255]),
          settings: const DVCameraAppliedSettings(),
          exposureStart: DateTime.utc(2026),
          exposureEnd: DateTime.utc(2026),
        ),
      );
      expect(m.raw, isFalse);
      expect(m.cfa, isNull);
      expect(m.mean.red, closeTo(0.5, 1e-9));
      expect(m.whiteLevel, 1);
      expect(m.blackLevel.green, 0);
      expect(m.maximum, closeTo(1, 1e-9));
      expect(m.clippedFraction, 0.5);
    });

    test('the sRGB curve: mid grey and the linear toe', () {
      expect(dvCameraSrgbToLinear(0), 0);
      expect(dvCameraSrgbToLinear(255), closeTo(1, 1e-12));
      expect(dvCameraSrgbToLinear(128), closeTo(0.2158605, 1e-6));
      expect(dvCameraSrgbToLinear(10), closeTo(10 / 255 / 12.92, 1e-12));
    });

    test('YUV 4:2:0 converts with full-range BT.601, as camera JPEGs do', () {
      // A 2x2 block: Y all 128, one chroma sample. V=128+64 pushes red up.
      final DVCameraMeasurement grey = DVCameraMeasurement.fromSamples(
        DVCameraRegionSamples(
          format: DVCameraSampleFormat.yuv420,
          width: 2,
          height: 2,
          samples: Uint8List.fromList(<int>[128, 128, 128, 128, 128, 128]),
          settings: const DVCameraAppliedSettings(),
          exposureStart: DateTime.utc(2026),
          exposureEnd: DateTime.utc(2026),
        ),
      );
      final double mid = dvCameraSrgbToLinear(128);
      expect(grey.mean.red, closeTo(mid, 1e-9));
      expect(grey.mean.green, closeTo(mid, 1e-9));
      expect(grey.mean.blue, closeTo(mid, 1e-9));
      final DVCameraMeasurement reddish = DVCameraMeasurement.fromSamples(
        DVCameraRegionSamples(
          format: DVCameraSampleFormat.yuv420,
          width: 2,
          height: 2,
          samples: Uint8List.fromList(<int>[128, 128, 128, 128, 128, 192]),
          settings: const DVCameraAppliedSettings(),
          exposureStart: DateTime.utc(2026),
          exposureEnd: DateTime.utc(2026),
        ),
      );
      // R = 128 + 1.402 * 64 = 217.7; G = 128 - 0.714136 * 64 = 82.3.
      expect(reddish.mean.red, closeTo(dvCameraSrgbToLinear(218), 2e-3));
      expect(reddish.mean.green, closeTo(dvCameraSrgbToLinear(82), 2e-3));
      expect(reddish.mean.blue, closeTo(mid, 1e-9));
    });
  });

  group('the centre box', () {
    test('a fraction of the width and height, centred, on whole 2x2 cells',
        () {
      // 4032 x 3024 at 10%: the box the iOS meter reads.
      final DVCameraBox box = DVCameraBox.centred(4032, 3024, 0.1);
      expect(box.width, 402);
      expect(box.height, 302);
      expect(box.x, 1814, reason: '(2016 - 201) & ~1, as the iOS meter computes it');
      expect(box.y, 1360);
      for (final int value in <int>[box.x, box.y, box.width, box.height]) {
        expect(value.isEven, isTrue);
      }
    });

    test('an odd frame and a whole frame stay inside and on cells', () {
      final DVCameraBox whole = DVCameraBox.centred(101, 77, 1);
      expect(whole.x, 0);
      expect(whole.y, 0);
      expect(whole.width, 100);
      expect(whole.height, 76);
      final DVCameraBox tiny = DVCameraBox.centred(64, 48, 0.001);
      expect(tiny.width, 2, reason: 'never an empty box');
      expect(tiny.height, 2);
    });

    test('a fraction outside (0, 1] is refused', () {
      expect(() => DVCameraBox.centred(100, 100, 0), throwsArgumentError);
      expect(() => DVCameraBox.centred(100, 100, 1.5), throwsArgumentError);
    });
  });
}
