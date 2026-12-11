// A camera that is a network address: an IP camera over RTSP, an SRT stream,
// an NDI source. ffmpeg plays the camera here: it listens as an RTSP server
// and as an SRT sender and sends a solid green picture, which has to arrive
// in the camera's preview as green pixels at the size sent.
@TestOn('linux')
library;

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:dartvel_flutter/src/platform/linux/linux_media_gst.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> until(bool Function() condition,
    {Duration timeout = const Duration(seconds: 20)}) async {
  final DateTime end = DateTime.now().add(timeout);
  while (!condition()) {
    if (DateTime.now().isAfter(end)) {
      throw TimeoutException('condition not met', timeout);
    }
    await Future<void>.delayed(const Duration(milliseconds: 25));
  }
}

bool has(String program) => Process.runSync('which', <String>[program]).exitCode == 0;

const String green = 'color=c=0x00ff00:s=320x240:r=15';

Future<Process> ffmpeg(List<String> output) async {
  final Process process = await Process.start('ffmpeg', <String>[
    '-loglevel', 'error', '-re', '-f', 'lavfi', '-i', green,
    '-c:v', 'libx264', '-preset', 'ultrafast', '-tune', 'zerolatency',
    '-pix_fmt', 'yuv420p', '-g', '15', ...output,
  ]);
  unawaited(process.stderr.drain<void>());
  unawaited(process.stdout.drain<void>());
  return process;
}

void main() {
  final bool available = DVGStreamer.load();
  const List<String> needed = <String>[
    'rtspsrc', 'decodebin', 'videoconvert', 'videoscale', 'appsink', 'tee', 'queue', 'srtsrc',
  ];
  final String? skip = !available
      ? 'GStreamer is not installed here'
      : !needed.every(DVGStreamer.hasElement)
          ? 'the RTSP and SRT elements are not installed'
          : !has('ffmpeg')
              ? 'ffmpeg plays the camera here and is not installed'
              : null;

  int port = 18550 + math.Random().nextInt(2000);

  group('what an address means', () {
    test('rtsp, rtsps and srt addresses are network cameras; a /dev node and a screen are not', () {
      expect(DVGStreamerCamera.networkSourceFor('rtsp://cam.local/stream1'), contains('rtspsrc'));
      expect(DVGStreamerCamera.networkSourceFor('rtsps://cam.local/stream1'), contains('rtspsrc'));
      expect(DVGStreamerCamera.networkSourceFor('srt://10.0.0.5:9000?mode=caller'), contains('srtsrc'));
      expect(DVGStreamerCamera.networkSourceFor('ndi:STUDIO-PC (Camera 1)'), contains('ndisrc'));
      expect(DVGStreamerCamera.networkSourceFor('/dev/video0'), isNull);
      expect(DVGStreamerCamera.networkSourceFor('screen:0,0,1920,1080'), isNull);
    });

    test('an address with quotes, spaces or credentials stays one argument', () {
      final String source = DVGStreamerCamera.networkSourceFor('rtsp://admin:p"w d@10.0.0.9/live')!;
      expect(source, contains(r'location="rtsp://admin:p\"w d@10.0.0.9/live"'));
      final DVGStreamerPipelineError? error = DVGStreamer.check('$source ! fakesink');
      expect(error?.missingElements ?? const <String>[], isEmpty);
    }, skip: skip);
  });

  group('opening', () {
    test('an RTSP camera draws its picture: green, at the size the camera sends', () async {
      final int p = port += 2;
      final Process camera = await ffmpeg(<String>[
        '-f', 'rtsp', '-rtsp_flags', 'listen', 'rtsp://127.0.0.1:$p/cam',
      ]);
      addTearDown(camera.kill);
      await Future<void>.delayed(const Duration(milliseconds: 1200));
      final DVGStreamerCamera backend = DVGStreamerCamera();
      addTearDown(backend.dispose);
      final List<DVCameraEvent> seen = <DVCameraEvent>[];
      backend.events.listen(seen.add);
      await backend.open(DVCameraLens.external, device: 'rtsp://127.0.0.1:$p/cam');
      await until(() => backend.frame.value != null || seen.any((DVCameraEvent e) => e is DVCameraFailed));
      expect(seen.whereType<DVCameraFailed>(), isEmpty,
          reason: seen.whereType<DVCameraFailed>().map((DVCameraFailed f) => f.message).join());
      final DVVideoFrame frame = backend.frame.value!;
      expect((frame.width, frame.height), (320, 240));
      final int middle = (120 * 320 + 160) * 4;
      expect(frame.rgba[middle], lessThan(40));
      expect(frame.rgba[middle + 1], greaterThan(200));
      expect(frame.rgba[middle + 2], lessThan(40));
      expect(seen.whereType<DVCameraOpened>(), isNotEmpty);
    }, skip: skip, timeout: const Timeout(Duration(minutes: 2)));

    test('an SRT camera draws its picture too', () async {
      final int p = port += 2;
      final Process camera = await ffmpeg(<String>[
        '-f', 'mpegts', 'srt://127.0.0.1:$p?mode=listener',
      ]);
      addTearDown(camera.kill);
      await Future<void>.delayed(const Duration(milliseconds: 1200));
      final DVGStreamerCamera backend = DVGStreamerCamera();
      addTearDown(backend.dispose);
      final List<DVCameraEvent> seen = <DVCameraEvent>[];
      backend.events.listen(seen.add);
      await backend.open(DVCameraLens.external, device: 'srt://127.0.0.1:$p?mode=caller');
      await until(() => backend.frame.value != null || seen.any((DVCameraEvent e) => e is DVCameraFailed));
      expect(seen.whereType<DVCameraFailed>(), isEmpty);
      final DVVideoFrame frame = backend.frame.value!;
      final int middle = (120 * 320 + 160) * 4;
      expect(frame.rgba[middle + 1], greaterThan(200));
    }, skip: skip, timeout: const Timeout(Duration(minutes: 2)));

    test('an address nobody answers is reported as a failure, not a black picture forever', () async {
      final DVGStreamerCamera backend = DVGStreamerCamera();
      addTearDown(backend.dispose);
      final List<DVCameraEvent> seen = <DVCameraEvent>[];
      backend.events.listen(seen.add);
      await backend.open(DVCameraLens.external, device: 'rtsp://127.0.0.1:${port += 2}/nothing');
      await until(() => seen.any((DVCameraEvent e) => e is DVCameraFailed), timeout: const Duration(seconds: 40));
    }, skip: skip, timeout: const Timeout(Duration(minutes: 2)));

    test('NDI without its plugin says what to install', () async {
      if (DVGStreamer.hasElement('ndisrc')) {
        markTestSkipped('the NDI plugin is installed here');
        return;
      }
      final DVGStreamerCamera backend = DVGStreamerCamera();
      addTearDown(backend.dispose);
      final List<DVCameraEvent> seen = <DVCameraEvent>[];
      backend.events.listen(seen.add);
      await backend.open(DVCameraLens.external, device: 'ndi:STUDIO-PC (Camera 1)');
      await until(() => seen.any((DVCameraEvent e) => e is DVCameraFailed));
      final DVCameraFailed failure = seen.whereType<DVCameraFailed>().first;
      expect(failure.message, contains('NDI'));
      expect(failure.message, contains('ndisrc'));
    }, skip: available ? null : 'GStreamer is not installed here');
  });
}
