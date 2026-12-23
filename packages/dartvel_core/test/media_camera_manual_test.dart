// Locking a camera's settings and measuring the light in a box of its frame.
//
// The failures that matter are silent ones: a lock the device never took
// reported as taken, so readings drift with automatic exposure; a reading
// taken while another one is still exposing, so the two shutter times are
// swapped; a lock lost when the application went to the background and not
// put back, so the next reading after a phone call is a different
// instrument.
import 'dart:async';
import 'dart:typed_data';

import 'package:dartvel_core/dartvel.dart';
import 'package:test/test.dart';

Future<void> pump() async {
  for (int i = 0; i < 5; i++) {
    await Future<void>.delayed(.zero);
  }
}

final class _MemoryFiles implements DVCaptureFiles {
  int _next = 0;

  @override
  Future<String> reserve(String extension) async =>
      '/private/capture-${_next++}.$extension';

  @override
  Future<int> seal(String path) async => 2048;

  @override
  Future<void> discard(String path) async {}
}

const DVCameraCapabilities manual = DVCameraCapabilities(
  lenses: <DVCameraLens>{.back},
  photo: true,
  preview: true,
  manualExposure: true,
  manualSensitivity: true,
  manualFocus: true,
  whiteBalanceLock: true,
  apertures: <double>[1.8],
  rawCapture: true,
  regionStatistics: true,
  minExposureTime: Duration(microseconds: 100),
  maxExposureTime: Duration(milliseconds: 250),
  minSensitivity: 50,
  maxSensitivity: 3200,
  closestFocusDistance: 0.1,
);

void main() {
  late DVMutableLifecycleSignal<DVAppLifecycle> app;

  DVCameraController camera(DVCameraBackend backend) {
    final DVCameraController c = DVCameraController(
      backend,
      environment: DVCameraEnvironment(
        permissions: DVFakeCapturePermissions(const <String>{'camera'}),
        files: _MemoryFiles(),
        lifecycle: app,
        timers: DVFakeMediaTimers(),
        diagnostics: (String code, String message) {},
      ),
    );
    addTearDown(c.dispose);
    return c;
  }

  setUp(() {
    app = DVMutableLifecycleSignal<DVAppLifecycle>(DVAppLifecycle.ready);
  });

  group('lock', () {
    test('applies the settings and reports what the device used', () async {
      final DVFakeCameraBackend backend =
          DVFakeCameraBackend(capabilities: manual);
      final DVCameraController c = camera(backend);
      await c.open();
      expect(c.manualSettings.value, isNull);

      final DVCameraAppliedSettings applied = await c.lock(
        const DVCameraManualSettings(
          exposureTime: Duration(seconds: 1), // beyond the sensor's longest
          sensitivity: .lowest,
          focus: .closest,
          lockWhiteBalance: true,
        ),
      );
      expect(backend.calls, contains('lock'));
      expect(applied.exposureTime, const Duration(milliseconds: 250),
          reason: 'clamped to the range the device reported');
      expect(applied.sensitivity, 50);
      expect(applied.focusDistance, 0.1);
      expect(applied.whiteBalanceLocked, isTrue);
      expect(c.manualSettings.value, same(applied));

      await c.unlock();
      expect(backend.calls.last, 'unlock');
      expect(c.manualSettings.value, isNull);
    });

    test('is refused, before the device is asked, for what it cannot do',
        () async {
      final DVFakeCameraBackend backend = DVFakeCameraBackend(
        capabilities: const DVCameraCapabilities(
          lenses: <DVCameraLens>{.back},
          photo: true,
          preview: true,
          manualSensitivity: true,
          regionStatistics: true,
        ),
      );
      final DVCameraController c = camera(backend);
      await c.open();
      for (final DVCameraManualSettings settings in <DVCameraManualSettings>[
        const DVCameraManualSettings(exposureTime: Duration(milliseconds: 4)),
        const DVCameraManualSettings(focus: .infinity),
        const DVCameraManualSettings(lockWhiteBalance: true),
        const DVCameraManualSettings(aperture: 2.8),
      ]) {
        await expectLater(
            c.lock(settings), throwsA(isA<DVCameraUnavailable>()));
      }
      expect(backend.calls, isNot(contains('lock')));
      // What it can do still locks.
      await c.lock(const DVCameraManualSettings(sensitivity: .iso(100)));
      expect(c.manualSettings.value?.sensitivity, 100);
    });

    test('a backend with no manual control refuses every lock and measure',
        () async {
      final DVCameraController c = camera(_PreviewOnlyBackend());
      await c.open();
      await expectLater(c.lock(const DVCameraManualSettings()),
          throwsA(isA<DVCameraUnavailable>()));
      await expectLater(c.measure(), throwsA(isA<DVCameraUnavailable>()));
    });

    test('needs an open camera', () async {
      final DVCameraController c =
          camera(DVFakeCameraBackend(capabilities: manual));
      await expectLater(
        c.lock(const DVCameraManualSettings(sensitivity: .lowest)),
        throwsA(isA<DVCameraUnavailable>()),
      );
    });

    test('photos and video wait for unlock, so they never use the lock',
        () async {
      final DVFakeCameraBackend backend =
          DVFakeCameraBackend(capabilities: manual);
      final DVCameraController c = camera(backend);
      await c.open();
      await c.lock(const DVCameraManualSettings(sensitivity: .lowest));
      await expectLater(c.takePhoto(), throwsA(isA<DVCameraUnavailable>()));
      expect(backend.calls, isNot(contains('photo')));
      await c.unlock();
      await c.takePhoto();
      expect(backend.calls, contains('photo'));
    });

    test('is put back after the application returns from the background',
        () async {
      final DVFakeCameraBackend backend =
          DVFakeCameraBackend(capabilities: manual);
      final DVCameraController c = camera(backend);
      await c.open();
      await c.lock(const DVCameraManualSettings(
          sensitivity: .lowest, exposureTime: Duration(milliseconds: 4)));
      expect(backend.locks, hasLength(1));

      app.set(DVAppLifecycle.backgrounded);
      await pump();
      expect(c.state.value, DVCameraState.paused);
      expect(c.manualSettings.value, isNull,
          reason: 'a closed camera holds no settings');

      app.set(DVAppLifecycle.ready);
      await pump();
      expect(c.state.value, DVCameraState.ready);
      expect(backend.locks, hasLength(2));
      expect(backend.locks.last.exposureTime,
          const Duration(milliseconds: 4));
      expect(c.manualSettings.value?.exposureTime,
          const Duration(milliseconds: 4));
    });

    test('after unlock, a return from the background locks nothing', () async {
      final DVFakeCameraBackend backend =
          DVFakeCameraBackend(capabilities: manual);
      final DVCameraController c = camera(backend);
      await c.open();
      await c.lock(const DVCameraManualSettings(sensitivity: .lowest));
      await c.unlock();
      app.set(DVAppLifecycle.backgrounded);
      await pump();
      app.set(DVAppLifecycle.ready);
      await pump();
      expect(backend.locks, hasLength(1));
      expect(c.manualSettings.value, isNull);
    });
  });

  group('measure', () {
    test('passes the request and reads the box the device handed over',
        () async {
      final DVFakeCameraBackend backend = DVFakeCameraBackend(
        capabilities: manual,
        frames: (DVCameraMeasureRequest request) => DVCameraRegionSamples(
          format: .bayer16,
          width: 2,
          height: 2,
          samples: Uint16List.fromList(<int>[400, 600, 600, 200]),
          cfa: .rggb,
          whiteLevel: 1023,
          blackLevels: const <double>[64, 64, 64, 64],
          settings: DVCameraAppliedSettings(
              exposureTime: request.exposureTime, sensitivity: 50),
          exposureStart: DateTime.utc(2026, 11, 25),
          exposureEnd: DateTime.utc(2026, 11, 25)
              .add(request.exposureTime ?? .zero),
        ),
      );
      final DVCameraController c = camera(backend);
      await c.open();
      await c.lock(const DVCameraManualSettings(
          sensitivity: .lowest, focus: .closest, lockWhiteBalance: true));
      final DVCameraMeasurement m = await c.measure(const DVCameraMeasureRequest(
        region: 0.1,
        exposureTime: Duration(milliseconds: 8),
        raw: .required,
      ));
      expect(backend.measures.single.region, 0.1);
      expect(backend.measures.single.raw, DVCameraRawMode.required);
      expect(m.raw, isTrue);
      expect(m.mean, const DVCameraRgb(400, 600, 200));
      expect(m.blackLevel.green, 64);
      expect(m.settings.exposureTime, const Duration(milliseconds: 8));
      expect(m.exposureEnd.difference(m.exposureStart),
          const Duration(milliseconds: 8));
    });

    test('refuses what the device cannot measure, before asking it', () async {
      final DVFakeCameraBackend backend = DVFakeCameraBackend(
        capabilities: const DVCameraCapabilities(
          lenses: <DVCameraLens>{.back},
          preview: true,
          regionStatistics: true,
        ),
      );
      final DVCameraController c = camera(backend);
      await c.open();
      await expectLater(c.measure(const DVCameraMeasureRequest(raw: .required)),
          throwsA(isA<DVCameraUnavailable>()));
      await expectLater(
          c.measure(const DVCameraMeasureRequest(
              exposureTime: Duration(milliseconds: 4))),
          throwsA(isA<DVCameraUnavailable>()));
      await expectLater(c.measure(const DVCameraMeasureRequest(region: 0)),
          throwsArgumentError);
      await expectLater(c.measure(const DVCameraMeasureRequest(region: 1.2)),
          throwsArgumentError);
      expect(backend.measures, isEmpty);
      // Processed frames it can.
      final DVCameraMeasurement m = await c.measure();
      expect(m.raw, isFalse);
    });

    test('a camera with no region statistics refuses to measure', () async {
      final DVFakeCameraBackend backend = DVFakeCameraBackend(
        capabilities: const DVCameraCapabilities(
          lenses: <DVCameraLens>{.back},
          preview: true,
          manualSensitivity: true,
        ),
      );
      final DVCameraController c = camera(backend);
      await c.open();
      await expectLater(c.measure(), throwsA(isA<DVCameraUnavailable>()));
      expect(backend.measures, isEmpty);
    });

    test('one exposure at a time: a second waits for the first', () async {
      final List<Completer<void>> gates = <Completer<void>>[];
      final DVFakeCameraBackend backend = DVFakeCameraBackend(
        capabilities: manual,
        gate: () {
          final Completer<void> gate = Completer<void>();
          gates.add(gate);
          return gate.future;
        },
      );
      final DVCameraController c = camera(backend);
      await c.open();
      final Future<DVCameraMeasurement> short = c.measure(
          const DVCameraMeasureRequest(exposureTime: Duration(milliseconds: 1)));
      final Future<DVCameraMeasurement> long = c.measure(
          const DVCameraMeasureRequest(exposureTime: Duration(milliseconds: 9)));
      await pump();
      expect(backend.measures, hasLength(1),
          reason: 'the second exposure must not start during the first');
      gates.single.complete();
      expect((await short).settings.exposureTime,
          const Duration(milliseconds: 1));
      await pump();
      expect(backend.measures, hasLength(2));
      gates.last.complete();
      expect((await long).settings.exposureTime,
          const Duration(milliseconds: 9));
    });

    test('a failed exposure fails its own call and frees the camera',
        () async {
      int calls = 0;
      final DVFakeCameraBackend backend = DVFakeCameraBackend(
        capabilities: manual,
        frames: (DVCameraMeasureRequest request) {
          if (calls++ == 0) throw const DVCaptureFailure('the sensor timed out');
          return DVFakeCameraBackend.uniformFrame(request);
        },
      );
      final DVCameraController c = camera(backend);
      await c.open();
      await expectLater(c.measure(), throwsA(isA<DVCaptureFailure>()));
      expect((await c.measure()).raw, isTrue);
    });

    test('measuring needs an open camera', () async {
      final DVCameraController c =
          camera(DVFakeCameraBackend(capabilities: manual));
      await expectLater(c.measure(), throwsA(isA<DVCameraUnavailable>()));
    });
  });
}

/// A camera with a preview and nothing manual: the shape every backend had
/// before manual control, which must keep working.
final class _PreviewOnlyBackend implements DVCameraBackend {
  final StreamController<DVCameraEvent> _events =
      StreamController<DVCameraEvent>.broadcast();

  @override
  DVCameraCapabilities get capabilities => const DVCameraCapabilities(
    lenses: <DVCameraLens>{.back},
    preview: true,
    manualSensitivity: true,
    regionStatistics: true,
  );

  @override
  Stream<DVCameraEvent> get events => _events.stream;

  @override
  Future<List<DVCameraDevice>> devices() async => const <DVCameraDevice>[];

  @override
  Future<void> open(DVCameraLens lens, {String? device}) async =>
      scheduleMicrotask(() => _events.add(DVCameraOpened(lens)));

  @override
  Future<void> close() async {}

  @override
  Future<void> takePhoto(String path, {DVFlashMode flash = .off}) async {}

  @override
  Future<void> startRecording(String path,
      {DVVideoQuality quality = .hd720, bool audio = true}) async {}

  @override
  Future<void> stopRecording() async {}

  @override
  Future<void> setTorch(bool on) async {}

  @override
  Future<void> dispose() => _events.close();
}
