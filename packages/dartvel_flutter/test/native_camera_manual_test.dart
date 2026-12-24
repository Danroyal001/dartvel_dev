// Manual camera control through the polled native bridge (Android's
// generated Java today): what crosses the boundary, and what is read back.
//
// The silent failures: RAW photosites above 32767 read back negative from
// Java's signed short[]; a box computed against the wrong frame size, so
// the meter reads off-centre; a measurement reply delivered to the wrong
// caller; a photo taken while the device is still held by the meter.
import 'dart:convert';
import 'dart:typed_data';

import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_flutter/src/media/native_backend.dart';
import 'package:dartvel_flutter/src/media/native_events.dart';
import 'package:flutter_test/flutter_test.dart';

final class FakeBridge implements DVNativeMediaBridge {
  final List<(String, List<Object?>)> calls = <(String, List<Object?>)>[];
  final List<String> queue = <String>[];
  Object? samples;

  void reply(Object event) => queue.add(jsonEncode(<Object>[event]));

  @override
  Object? call(String method, List<Object?> arguments) {
    calls.add((method, arguments));
    return switch (method) {
      'createCamera' => 7,
      'pollCamera' => queue.isEmpty ? null : queue.removeAt(0),
      'measuredSamples' => samples,
      _ => null,
    };
  }

  List<Object?> argumentsOf(String method) =>
      calls.lastWhere((c) => c.$1 == method).$2;
}

const DVCameraCapabilities caps = DVCameraCapabilities(
  lenses: <DVCameraLens>{.back},
  preview: true,
  manualExposure: true,
  manualSensitivity: true,
  manualFocus: true,
  whiteBalanceLock: true,
  rawCapture: true,
  regionStatistics: true,
);

const Map<String, Object?> applied = <String, Object?>{
  'lens': 'back 0',
  'exposureNs': 4000000,
  'iso': 50,
  'focusMetres': 0.1,
  'aperture': 1.8,
  'whiteBalanceLocked': true,
  'rawSize': <int>[4000, 3000],
  'processedSize': <int>[1920, 1080],
  'format': 'raw 4000x3000 rggb',
};

Future<void> settle() async {
  for (int i = 0; i < 10; i++) {
    await Future<void>.delayed(const Duration(milliseconds: 60));
  }
}

void main() {
  group('the camera report', () {
    test('reads the manual capabilities of the main back camera', () {
      final DVCameraCapabilities can = dvParseCameraCapabilities(jsonEncode(
        <String, Object?>{
          'lenses': <String>['back'],
          'manual': <String, Object?>{
            'manualExposure': true,
            'manualSensitivity': true,
            'manualFocus': true,
            'whiteBalanceLock': true,
            'raw': true,
            'regionStatistics': true,
            'apertures': <double>[1.8],
            'exposureNs': <int>[13000, 250000000],
            'iso': <int>[50, 3200],
            'closestFocusMetres': 0.1,
          },
        },
      ));
      expect(can.manualExposure, isTrue);
      expect(can.manualSensitivity, isTrue);
      expect(can.manualFocus, isTrue);
      expect(can.whiteBalanceLock, isTrue);
      expect(can.rawCapture, isTrue);
      expect(can.regionStatistics, isTrue);
      expect(can.apertures, <double>[1.8]);
      expect(can.adjustableAperture, isFalse);
      expect(can.minExposureTime, const Duration(microseconds: 13));
      expect(can.maxExposureTime, const Duration(milliseconds: 250));
      expect(can.minSensitivity, 50);
      expect(can.maxSensitivity, 3200);
      expect(can.closestFocusDistance, 0.1);
    });

    test('a report without them claims none', () {
      final DVCameraCapabilities can =
          dvParseCameraCapabilities('{"lenses":["back"]}');
      expect(can.manualExposure, isFalse);
      expect(can.rawCapture, isFalse);
      expect(can.regionStatistics, isFalse);
    });
  });

  test('settings cross as JSON the Java reads, infinity and lowest included',
      () {
    final Map<String, Object?> json = jsonDecode(dvEncodeCameraManualSettings(
      const DVCameraManualSettings(
        exposureTime: Duration(milliseconds: 4),
        sensitivity: .lowest,
        focus: .infinity,
        lockWhiteBalance: true,
        aperture: 2.8,
      ),
    )) as Map<String, Object?>;
    expect(json['exposureNs'], 4000000);
    expect(json['iso'], 0);
    expect(json['focusMetres'], -1, reason: 'JSON has no Infinity');
    expect(json['lockWhiteBalance'], isTrue);
    expect(json['aperture'], 2.8);
    final Map<String, Object?> empty = jsonDecode(
        dvEncodeCameraManualSettings(const DVCameraManualSettings()))
        as Map<String, Object?>;
    expect(empty.keys, <String>['lockWhiteBalance']);
  });

  group('the native backend', () {
    late FakeBridge bridge;
    late DVNativeCameraBackend camera;

    setUp(() async {
      bridge = FakeBridge();
      camera = DVNativeCameraBackend(bridge, engineId: 1, capabilities: caps);
      camera.events.listen((_) {});
      await camera.open(.back);
    });

    tearDown(() => camera.dispose());

    test('lock answers with what the device applied', () async {
      final Future<DVCameraAppliedSettings> locked = camera.lock(
          const DVCameraManualSettings(sensitivity: .lowest, focus: .closest));
      await settle();
      final Map<String, Object?> sent =
          jsonDecode(bridge.argumentsOf('lockCamera')[1]! as String)
              as Map<String, Object?>;
      expect(sent['iso'], 0);
      expect(sent['focusMetres'], 0);
      bridge.reply(<String, Object?>{'type': 'locked', 'settings': applied});
      final DVCameraAppliedSettings result = await locked;
      expect(result.sensitivity, 50);
      expect(result.exposureTime, const Duration(milliseconds: 4));
      expect(result.focusDistance, 0.1);
      expect(result.rawSize, (4000, 3000));
      expect(result.processedSize, (1920, 1080));
      expect(result.format, 'raw 4000x3000 rggb');
    });

    test('a refused lock is an error, not a silent automatic camera',
        () async {
      final Future<DVCameraAppliedSettings> locked =
          camera.lock(const DVCameraManualSettings(sensitivity: .lowest));
      await settle();
      bridge.reply(<String, Object?>{
        'type': 'lockFailed',
        'message': 'the camera refused the preview and reader streams',
      });
      await expectLater(locked, throwsA(isA<DVCameraUnavailable>()));
    });

    test('measure sends the centre box of the stream it reads, and reads '
        'RAW photosites unsigned', () async {
      final Future<DVCameraAppliedSettings> locked =
          camera.lock(const DVCameraManualSettings(sensitivity: .lowest));
      await settle();
      bridge.reply(<String, Object?>{'type': 'locked', 'settings': applied});
      await locked;

      final Future<DVCameraRegionSamples> measured = camera.measure(
        const DVCameraMeasureRequest(
            region: 0.1, exposureTime: Duration(milliseconds: 8)),
      );
      await settle();
      final List<Object?> args = bridge.argumentsOf('measureCamera');
      final int id = args[1]! as int;
      final Map<String, Object?> request =
          jsonDecode(args[2]! as String) as Map<String, Object?>;
      expect(request['exposureNs'], 8000000);
      expect(request['raw'], 'preferred');
      expect(request['rawBox'], DVCameraBox.centred(4000, 3000, 0.1).toList());
      expect(request['processedBox'],
          DVCameraBox.centred(1920, 1080, 0.1).toList());

      // 65535 and 40000 come back from Java's short[] as -1 and -25536.
      bridge.samples = Int16List.fromList(<int>[-1, -25536, 1000, 64]);
      bridge.reply(<String, Object?>{
        'type': 'measured',
        'id': id,
        'format': 'bayer16',
        'width': 2,
        'height': 2,
        'cfa': 3,
        'white': 65535,
        'black': <double>[64, 64, 64, 64],
        'startUs': 1764072000000000,
        'endUs': 1764072000008000,
        'settings': applied,
      });
      final DVCameraRegionSamples box = await measured;
      expect(bridge.argumentsOf('measuredSamples'), <Object?>[7, id]);
      expect(box.samples, <int>[65535, 40000, 1000, 64]);
      expect(box.cfa, DVCameraCfa.bggr);
      expect(box.whiteLevel, 65535);
      expect(box.exposureEnd.difference(box.exposureStart),
          const Duration(milliseconds: 8));
      expect(box.settings.sensitivity, 50);
    });

    test('a failed measurement fails its own call', () async {
      final Future<DVCameraAppliedSettings> locked =
          camera.lock(const DVCameraManualSettings());
      await settle();
      bridge.reply(<String, Object?>{'type': 'locked', 'settings': applied});
      await locked;
      final Future<DVCameraRegionSamples> measured =
          camera.measure(const DVCameraMeasureRequest());
      await settle();
      final int id = bridge.argumentsOf('measureCamera')[1]! as int;
      bridge.reply(<String, Object?>{
        'type': 'measureFailed',
        'id': id,
        'message': 'the camera did not answer in time',
      });
      await expectLater(measured, throwsA(isA<DVCaptureFailure>()));
    });

    test('measuring an unlocked camera holds it automatically, and a photo '
        'hands it back to the preview first', () async {
      final Future<DVCameraRegionSamples> measured =
          camera.measure(const DVCameraMeasureRequest(raw: .off));
      await settle();
      expect(bridge.calls.map((c) => c.$1), contains('lockCamera'));
      expect(bridge.calls.map((c) => c.$1), isNot(contains('measureCamera')),
          reason: 'not before the device is held');
      bridge.reply(<String, Object?>{'type': 'locked', 'settings': applied});
      await settle();
      final int id = bridge.argumentsOf('measureCamera')[1]! as int;
      bridge.samples = Int16List.fromList(<int>[128, 128, 128, 128, 128, 128]);
      bridge.reply(<String, Object?>{
        'type': 'measured',
        'id': id,
        'format': 'yuv420',
        'width': 2,
        'height': 2,
        'startUs': 1764072000000000,
        'endUs': 1764072000008000,
        'settings': applied,
      });
      expect((await measured).format, DVCameraSampleFormat.yuv420);

      final Future<void> photo = camera.takePhoto('/private/p.jpg');
      await settle();
      expect(bridge.calls.map((c) => c.$1), contains('unlockCamera'));
      expect(bridge.calls.map((c) => c.$1), isNot(contains('takePhoto')));
      bridge.reply(<String, Object?>{'type': 'unlocked'});
      await photo;
      final List<String> names = <String>[for (final c in bridge.calls) c.$1];
      expect(names.indexOf('takePhoto'), greaterThan(names.indexOf('unlockCamera')));
    });

    test('unlock waits for the preview to be back', () async {
      final Future<DVCameraAppliedSettings> locked =
          camera.lock(const DVCameraManualSettings());
      await settle();
      bridge.reply(<String, Object?>{'type': 'locked', 'settings': applied});
      await locked;
      bool done = false;
      final Future<void> unlocked = camera.unlock().then((_) => done = true);
      await settle();
      expect(done, isFalse);
      bridge.reply(<String, Object?>{'type': 'unlocked'});
      await unlocked;
      expect(done, isTrue);
    });
  });
}
