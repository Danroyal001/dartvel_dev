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

/// The camera for the RTSP test below is a small server in this file, because
/// ffmpeg cannot serve RTSP to a player (its RTSP muxer only pushes to a server).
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
          : !(has('ffmpeg') && has('gst-launch-1.0'))
              ? 'ffmpeg (the SRT camera) and gst-launch-1.0 (the RTSP camera) play the cameras here and are not installed'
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
      final FakeRtspCamera camera = await FakeRtspCamera.start(p);
      addTearDown(camera.stop);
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
/// A small RTSP server: it answers OPTIONS, DESCRIBE, SETUP and PLAY the way
/// a camera does and sends a solid green H.264 picture as RTP over the
/// connection (interleaved TCP). The picture is made by `gst-launch-1.0`
/// (`rtph264pay ! rtpstreampay` gives each RTP packet with a two-byte length,
/// which is turned into RTSP's interleaved framing here).
final class FakeRtspCamera {
  FakeRtspCamera._(this.server, this.port);

  final ServerSocket server;
  final int port;
  final List<Process> encoders = <Process>[];

  static Future<FakeRtspCamera> start(int port) async {
    final ServerSocket server = await ServerSocket.bind(InternetAddress.loopbackIPv4, port);
    final FakeRtspCamera camera = FakeRtspCamera._(server, port);
    server.listen(camera._serve);
    return camera;
  }

  static const String _sdp = 'v=0\r\no=- 0 0 IN IP4 127.0.0.1\r\ns=camera\r\nc=IN IP4 0.0.0.0\r\nt=0 0\r\n'
      'm=video 0 RTP/AVP 96\r\na=rtpmap:96 H264/90000\r\na=control:track0\r\n';

  void _serve(Socket socket) {
    final StringBuffer buffer = StringBuffer();
    socket.listen((List<int> chunk) {
      buffer.write(String.fromCharCodes(chunk));
      String text = buffer.toString();
      int end;
      while ((end = text.indexOf('\r\n\r\n')) >= 0) {
        final String request = text.substring(0, end);
        text = text.substring(end + 4);
        _answer(socket, request);
      }
      buffer
        ..clear()
        ..write(text);
    }, onError: (Object _) {}, onDone: () {});
  }

  void _answer(Socket socket, String request) {
    final List<String> lines = request.split('\r\n');
    final String method = lines.first.split(' ').first;
    final String cseq = lines.firstWhere((String l) => l.toLowerCase().startsWith('cseq:'), orElse: () => 'CSeq: 1').split(':').last.trim();
    String reply(int code, String reason, {Map<String, String> headers = const <String, String>{}, String body = ''}) =>
        'RTSP/1.0 $code $reason\r\nCSeq: $cseq\r\n'
        '${headers.entries.map((MapEntry<String, String> e) => '${e.key}: ${e.value}\r\n').join()}'
        '${body.isEmpty ? '' : 'Content-Length: ${body.length}\r\n'}\r\n$body';
    switch (method) {
      case 'OPTIONS':
        socket.write(reply(200, 'OK', headers: <String, String>{'Public': 'OPTIONS, DESCRIBE, SETUP, PLAY, TEARDOWN, GET_PARAMETER'}));
      case 'DESCRIBE':
        socket.write(reply(200, 'OK',
            headers: <String, String>{'Content-Type': 'application/sdp', 'Content-Base': 'rtsp://127.0.0.1:$port/cam/'},
            body: _sdp));
      case 'SETUP':
        socket.write(reply(200, 'OK',
            headers: <String, String>{'Transport': 'RTP/AVP/TCP;unicast;interleaved=0-1', 'Session': '12345678;timeout=60'}));
      case 'PLAY':
        socket.write(reply(200, 'OK', headers: <String, String>{'Session': '12345678', 'Range': 'npt=0.000-'}));
        unawaited(_send(socket));
      default:
        socket.write(reply(200, 'OK', headers: <String, String>{'Session': '12345678'}));
    }
  }

  Future<void> _send(Socket socket) async {
    final Process encoder = await Process.start('gst-launch-1.0', <String>[
      '-q', 'videotestsrc', 'is-live=true', 'pattern=solid-color', 'foreground-color=0xff00ff00', '!',
      'video/x-raw,width=320,height=240,framerate=15/1', '!', 'x264enc', 'tune=zerolatency', 'key-int-max=15', '!',
      'rtph264pay', 'config-interval=1', 'pt=96', '!', 'rtpstreampay', '!', 'fdsink', 'fd=1',
    ]);
    encoders.add(encoder);
    unawaited(encoder.stderr.drain<void>());
    // The player hanging up is the end of the picture, not an error.
    unawaited(socket.done.then((_) => encoder.kill(), onError: (Object _) => encoder.kill()));
    final List<int> pending = <int>[];
    encoder.stdout.listen((List<int> chunk) {
      pending.addAll(chunk);
      while (pending.length >= 2) {
        final int length = (pending[0] << 8) | pending[1];
        if (pending.length < 2 + length) break;
        final List<int> packet = pending.sublist(2, 2 + length);
        pending.removeRange(0, 2 + length);
        try {
          socket.add(<int>[0x24, 0, length >> 8, length & 0xff, ...packet]);
        } on Object {
          encoder.kill();
          return;
        }
      }
    });
  }

  Future<void> stop() async {
    for (final Process encoder in encoders) {
      encoder.kill();
    }
    await server.close();
  }
}
