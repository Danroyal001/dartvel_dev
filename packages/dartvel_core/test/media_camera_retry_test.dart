// A camera that is busy for a moment is opened again, not given up on.
//
// Found with Media-Bits' test rig (tool/sim/scenario-camera.sh): going live closes the camera pipeline and builds it
// again, a V4L2 capture device can only be opened by one reader at a time, and when the new open raced the old
// one's release the device said it was busy and the preview, the programme and the projector all read "The camera is
// unavailable" with nothing to bring them back (6 of 8 runs on v4l2loopback devices). A real webcam is as exclusive.
// The controller now tries again, waiting a little longer each time, and says it is still opening while it does.
import 'dart:async';

import 'package:dartvel_core/dartvel.dart';
import 'package:test/test.dart';

Future<void> pump() async {
  for (int i = 0; i < 5; i++) {
    await Future<void>.delayed(.zero);
  }
}

/// A backend whose first opens are refused ("device busy"), as a V4L2 device is while another reader holds it.
final class _BusyCamera implements DVCameraBackend {
  _BusyCamera(this.busyFor);

  /// How many opens are refused before one works.
  final int busyFor;
  int attempts = 0;
  final StreamController<DVCameraEvent> _events = StreamController<DVCameraEvent>.broadcast();

  @override
  DVCameraCapabilities get capabilities => const DVCameraCapabilities(lenses: <DVCameraLens>{DVCameraLens.external}, preview: true);

  @override
  Stream<DVCameraEvent> get events => _events.stream;

  @override
  Future<List<DVCameraDevice>> devices() async => const <DVCameraDevice>[];

  @override
  Future<void> open(DVCameraLens lens, {String? device}) async {
    attempts++;
    if (attempts <= busyFor) {
      _events.add(const DVCameraFailed("Device '/dev/video41' is busy"));
      return;
    }
    _events.add(DVCameraOpened(lens, width: 1280, height: 720));
  }

  @override
  Future<void> close() async => _events.add(const DVCameraClosed());

  @override
  Future<void> takePhoto(String path, {DVFlashMode flash = DVFlashMode.off}) async {}

  @override
  Future<void> startRecording(String path, {DVVideoQuality quality = DVVideoQuality.hd720, bool audio = true}) async {}

  @override
  Future<void> stopRecording() async {}

  @override
  Future<void> setTorch(bool on) async {}

  @override
  Future<void> dispose() async => _events.close();
}

void main() {
  late DVFakeMediaTimers timers;
  late List<String> codes;

  DVCameraController camera(DVCameraBackend backend, {List<Duration>? retryDelays}) {
    final DVCameraController controller = DVCameraController(
      backend,
      lens: DVCameraLens.external,
      environment: DVCameraEnvironment(
        permissions: DVFakeCapturePermissions(const <String>{'camera'}),
        files: _NoFiles(),
        lifecycle: DVMutableLifecycleSignal<DVAppLifecycle>(DVAppLifecycle.ready),
        timers: timers,
        diagnostics: (String code, String message) => codes.add(code),
        openRetryDelays: retryDelays ??
            const <Duration>[
              Duration(milliseconds: 100),
              Duration(milliseconds: 200),
              Duration(milliseconds: 400),
            ],
      ),
    );
    addTearDown(controller.dispose);
    return controller;
  }

  setUp(() {
    timers = DVFakeMediaTimers();
    codes = <String>[];
  });

  test('a device that is busy twice opens on the third try, and is only "opening" until then', () async {
    final _BusyCamera backend = _BusyCamera(2);
    final DVCameraController c = camera(backend);
    final Future<void> opened = c.open();
    await pump();
    expect(backend.attempts, 1);
    expect(c.state.value, DVCameraState.opening, reason: 'a busy device is not a failed one yet');

    timers.elapse(const Duration(milliseconds: 100));
    await pump();
    expect(backend.attempts, 2);
    expect(c.state.value, DVCameraState.opening);

    timers.elapse(const Duration(milliseconds: 200));
    await pump();
    await opened;
    expect(backend.attempts, 3);
    expect(c.state.value, DVCameraState.ready);
    expect(c.error.value, isNull, reason: 'an open that worked leaves nothing to apologise for');
  });

  test('a device that stays busy fails after the last wait, with what the device said', () async {
    final _BusyCamera backend = _BusyCamera(100);
    final DVCameraController c = camera(backend);
    final Future<void> opened = c.open();
    final Future<Object?> outcome = opened.then<Object?>((_) => null, onError: (Object e) => e);
    await pump();
    for (final int wait in <int>[100, 200, 400]) {
      timers.elapse(Duration(milliseconds: wait));
      await pump();
    }

    expect(backend.attempts, 4, reason: 'the first open and one retry per wait');
    expect(c.state.value, DVCameraState.failed);
    expect(c.error.value, contains('busy'));
    expect(await outcome, isA<DVCameraUnavailable>());
  });

  test('a camera that is closed while it waits to try again is not opened behind the page\'s back', () async {
    final _BusyCamera backend = _BusyCamera(100);
    final DVCameraController c = camera(backend);
    unawaited(c.open().then<void>((_) {}, onError: (Object _) {}));
    await pump();

    await c.dispose();
    timers.elapse(const Duration(seconds: 10));
    await pump();

    expect(backend.attempts, 1, reason: 'a disposed camera must not open the device again');
  });

  test('a camera that works the first time is not delayed or opened twice', () async {
    final DVFakeCameraBackend backend = DVFakeCameraBackend();
    final DVCameraController c = camera(backend);
    await c.open();
    expect(backend.opened, hasLength(1));
    expect(timers.pending, 0);
  });
}

final class _NoFiles implements DVCaptureFiles {
  @override
  Future<String> reserve(String extension) async => '/private/x.$extension';

  @override
  Future<int> seal(String path) async => 1;

  @override
  Future<void> discard(String path) async {}
}
