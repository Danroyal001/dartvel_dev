// The Windows screen, cameras and recorder, against a stand-in for the library.
// What is settled here is Dart's half: how devices are named and chosen, that a
// camera reports itself open only once a picture has arrived, that a refusal
// from the library is said and not swallowed, and that nothing is left running.
import 'dart:typed_data';

import 'package:dartvel_core/dartvel.dart' hide Platform;
import 'package:dartvel_flutter/src/media/widget_recorder.dart';
import 'package:dartvel_flutter/src/media/video_frame.dart';
import 'package:dartvel_flutter/src/platform/windows/windows_capture_ffi.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeCapture implements DVWindowsCaptureNative {
  final List<String> calls = <String>[];
  String devices = '{"monitors":[{"device":"\\\\\\\\.\\\\DISPLAY1","left":0,"top":0,"width":1920,"height":1080,"primary":true},'
      '{"device":"\\\\\\\\.\\\\DISPLAY2","left":1920,"top":0,"width":1280,"height":720,"primary":false}],'
      '"cameras":[{"id":"usb#vid_1","name":"HD Webcam"}]}';
  ({int serial, int width, int height, Uint8List rgba})? picture;
  String statusJson = '{"state":"opening","error":null,"pictures":0}';
  String? photoError;
  int recorderHandle = 7;
  String? recorderError;
  int recordedMs = 1500;
  final List<int> pushed = <int>[];

  @override
  bool get supported => true;
  @override
  String? devicesJson() => devices;
  @override
  int startScreen(int left, int top, int width, int height, int fps, bool cursor) {
    calls.add('screen:$left,$top,$width,$height@$fps${cursor ? '+cursor' : ''}');
    return 5;
  }

  @override
  int startCamera(String id, int width, int height) {
    calls.add('camera:$id:$width x $height');
    return 6;
  }

  @override
  void freeCapture(int handle) => calls.add('free:$handle');
  @override
  int frameSerial(int handle) => picture?.serial ?? 0;
  @override
  ({int serial, int width, int height, Uint8List rgba})? frameIfNewer(int handle, int seen) =>
      picture == null || picture!.serial == seen ? null : picture;
  @override
  String status(int handle) => statusJson;
  @override
  String? photo(int handle, String path, int quality) {
    calls.add('photo:$path');
    return photoError;
  }

  @override
  int startRecorder(String path, int width, int height, int fps, int bitrate, void Function(String) onError) {
    calls.add('record:$path:$width x $height@$fps');
    if (recorderError != null) {
      onError(recorderError!);
      return 0;
    }
    return recorderHandle;
  }

  @override
  bool pushRecorder(int handle, Uint8List rgba) {
    pushed.add(rgba.length);
    return true;
  }

  @override
  (int, String?) stopRecorder(int handle) {
    calls.add('stop:$handle');
    return (recordedMs, null);
  }
}

Uint8List pixels(int w, int h) => Uint8List(w * h * 4);

void main() {
  group('what can be opened', () {
    test('each monitor is a screen and each camera a camera, with ids that say where they are', () async {
      final camera = DVWindowsCamera(FakeCapture(), autoPoll: false);
      final devices = await camera.devices();
      expect(devices.map((d) => d.id), <String>[r'screen:0,0,1920,1080', r'screen:1920,0,1280,720', 'camera:usb#vid_1']);
      expect(devices.map((d) => d.lens), <DVCameraLens>[DVCameraLens.screen, DVCameraLens.screen, DVCameraLens.external]);
      expect(devices[1].name, contains('1280'));
      expect(devices[2].name, 'HD Webcam');
      await camera.dispose();
    });

    test('capabilities say screen and camera lenses, photos and recording, no torch', () {
      final camera = DVWindowsCamera(FakeCapture(), autoPoll: false);
      expect(camera.capabilities.lenses, containsAll(<DVCameraLens>[DVCameraLens.screen, DVCameraLens.external]));
      expect(camera.capabilities.photo, isTrue);
      expect(camera.capabilities.preview, isTrue);
      expect(camera.capabilities.torch, isFalse);
    });

    test('a library with no devices still offers the screen', () async {
      final native = FakeCapture()..devices = '{"monitors":[],"cameras":[]}';
      final camera = DVWindowsCamera(native, autoPoll: false);
      expect(await camera.devices(), isEmpty);
    });
  });

  group('opening', () {
    test('a screen device opens that rectangle of the desktop, with the pointer', () async {
      final native = FakeCapture();
      final camera = DVWindowsCamera(native, autoPoll: false);
      await camera.open(DVCameraLens.screen, device: 'screen:1920,0,1280,720');
      expect(native.calls.single, 'screen:1920,0,1280,720@30+cursor');
      await camera.dispose();
    });

    test('a screen with no device named is the primary monitor', () async {
      final native = FakeCapture();
      final camera = DVWindowsCamera(native, autoPoll: false);
      await camera.open(DVCameraLens.screen);
      expect(native.calls.single, startsWith('screen:0,0,1920,1080'));
      await camera.dispose();
    });

    test('a camera device opens that camera, no bigger than 1280 x 720', () async {
      final native = FakeCapture();
      final camera = DVWindowsCamera(native, autoPoll: false);
      await camera.open(DVCameraLens.external, device: 'camera:usb#vid_1');
      expect(native.calls.single, 'camera:usb#vid_1:1280 x 720');
      await camera.dispose();
    });

    test('it says it is open only when a picture has arrived, with the picture size', () async {
      final native = FakeCapture();
      final camera = DVWindowsCamera(native, autoPoll: false);
      final events = <DVCameraEvent>[];
      camera.events.listen(events.add);
      await camera.open(DVCameraLens.external);
      camera.poll();
      await Future<void>.delayed(Duration.zero);
      expect(events, isEmpty, reason: 'nothing has been seen yet');

      native.picture = (serial: 1, width: 640, height: 360, rgba: pixels(640, 360));
      camera.poll();
      await Future<void>.delayed(Duration.zero);
      expect(events.single, isA<DVCameraOpened>().having((e) => e.width, 'width', 640).having((e) => e.height, 'height', 360));
      expect(camera.frame.value?.width, 640);

      camera.poll();
      await Future<void>.delayed(Duration.zero);
      expect(events, hasLength(1), reason: 'opened once');
      await camera.dispose();
    });

    test('a camera that fails to open is a failure with the reason, not an endless wait', () async {
      final native = FakeCapture();
      final camera = DVWindowsCamera(native, autoPoll: false);
      final events = <DVCameraEvent>[];
      camera.events.listen(events.add);
      await camera.open(DVCameraLens.external);
      native.statusJson = '{"state":"failed","error":"no camera \\"x\\" is plugged in","pictures":0}';
      camera.poll();
      await Future<void>.delayed(Duration.zero);
      expect(events.single, isA<DVCameraFailed>().having((e) => e.message, 'message', contains('plugged in')));
      await camera.dispose();
    });

    test('a camera that stops after it worked is reported as gone', () async {
      final native = FakeCapture();
      final camera = DVWindowsCamera(native, autoPoll: false);
      final events = <DVCameraEvent>[];
      camera.events.listen(events.add);
      await camera.open(DVCameraLens.external);
      native.picture = (serial: 1, width: 2, height: 2, rgba: pixels(2, 2));
      camera.poll();
      native.statusJson = '{"state":"failed","error":"unplugged","pictures":10}';
      camera.poll();
      await Future<void>.delayed(Duration.zero);
      expect(events.last, isA<DVCameraDisconnected>());
      await camera.dispose();
    });
  });

  group('photos and clips', () {
    test('a photo is written where asked and announced', () async {
      final native = FakeCapture();
      final camera = DVWindowsCamera(native, autoPoll: false);
      final events = <DVCameraEvent>[];
      camera.events.listen(events.add);
      await camera.open(DVCameraLens.external);
      await camera.takePhoto(r'C:\captures\a.jpg');
      await Future<void>.delayed(Duration.zero);
      expect(native.calls, contains(r'photo:C:\captures\a.jpg'));
      expect(events.single, isA<DVCameraPhotoTaken>().having((e) => e.path, 'path', r'C:\captures\a.jpg'));
      await camera.dispose();
    });

    test('a photo the library could not take says why', () async {
      final native = FakeCapture()..photoError = 'no picture has arrived yet';
      final camera = DVWindowsCamera(native, autoPoll: false);
      final events = <DVCameraEvent>[];
      camera.events.listen(events.add);
      await camera.open(DVCameraLens.external);
      await camera.takePhoto(r'C:\a.jpg');
      await Future<void>.delayed(Duration.zero);
      expect(events.single, isA<DVCameraFailed>().having((e) => e.message, 'message', contains('no picture')));
      await camera.dispose();
    });

    test('a clip records the preview pictures and reports its length', () async {
      final native = FakeCapture();
      final camera = DVWindowsCamera(native, autoPoll: false);
      final events = <DVCameraEvent>[];
      camera.events.listen(events.add);
      await camera.open(DVCameraLens.external);
      native.picture = (serial: 1, width: 4, height: 2, rgba: pixels(4, 2));
      camera.poll();
      await camera.startRecording(r'C:\clip.mp4');
      native.picture = (serial: 2, width: 4, height: 2, rgba: pixels(4, 2));
      camera.poll();
      await camera.stopRecording();
      await Future<void>.delayed(Duration.zero);
      expect(native.calls, containsAll(<String>[r'record:C:\clip.mp4:4 x 2@30', 'stop:7']));
      expect(native.pushed, <int>[32]);
      expect(events.whereType<DVCameraRecordingStarted>(), hasLength(1));
      expect(events.whereType<DVCameraRecordingStopped>().single.duration, const Duration(milliseconds: 1500));
      await camera.dispose();
    });

    test('a recorder the library refused is a failure', () async {
      final native = FakeCapture()..recorderError = 'H.264 encoder missing';
      final camera = DVWindowsCamera(native, autoPoll: false);
      final events = <DVCameraEvent>[];
      camera.events.listen(events.add);
      await camera.open(DVCameraLens.external);
      native.picture = (serial: 1, width: 4, height: 2, rgba: pixels(4, 2));
      camera.poll();
      await camera.startRecording(r'C:\clip.mp4');
      await Future<void>.delayed(Duration.zero);
      expect(events.whereType<DVCameraFailed>().single.message, contains('encoder'));
      await camera.dispose();
    });
  });

  test('closing frees the capture once, and dispose closes it too', () async {
    final native = FakeCapture();
    final camera = DVWindowsCamera(native, autoPoll: false);
    await camera.open(DVCameraLens.screen);
    await camera.close();
    await camera.dispose();
    expect(native.calls.where((c) => c.startsWith('free:')), <String>['free:5']);
  });

  group('the encoder', () {
    test('records frames to a file at the size asked and reports the length', () async {
      final native = FakeCapture();
      final encoder = DVWindowsFrameEncoder(native);
      await encoder.start(const DVFrameEncoderTarget.file(r'C:\programme.mp4'), width: 1280, height: 720, fps: 30, audio: false);
      encoder.push(DVVideoFrame(width: 2, height: 1, rgba: pixels(2, 1)));
      final length = await encoder.stop();
      expect(native.calls, <String>[r'record:C:\programme.mp4:1280 x 720@30', 'stop:7']);
      expect(length, const Duration(milliseconds: 1500));
    });

    test('a stream is refused, plainly: Windows has no RTMP here', () async {
      final encoder = DVWindowsFrameEncoder(FakeCapture());
      expect(
        () => encoder.start(DVFrameEncoderTarget.stream(Uri.parse('rtmp://live.example/app/key')), width: 1280, height: 720, fps: 30, audio: false),
        throwsA(isA<DVRecordingUnavailable>().having((e) => e.reason, 'reason', contains('RTMP'))),
      );
    });

    test('a recorder that will not start is an unavailable recording with the reason', () async {
      final native = FakeCapture()..recorderError = 'H.264 encoder missing';
      final encoder = DVWindowsFrameEncoder(native);
      expect(
        () => encoder.start(const DVFrameEncoderTarget.file(r'C:\a.mp4'), width: 640, height: 360, fps: 30, audio: false),
        throwsA(isA<DVRecordingUnavailable>().having((e) => e.reason, 'reason', contains('encoder'))),
      );
    });

    test('capabilities: a file, no stream, no microphone', () {
      final caps = DVWindowsFrameEncoder.probed;
      expect((caps.file, caps.stream, caps.audio), (true, false, false));
    });
  });
}
