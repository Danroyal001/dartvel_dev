// A stream is a steady video stream, whatever the programme does.
//
// Found with Media-Bits' test rig (tool/sim/scenario-stream.sh): with a still notice on air the server received 6, 0
// and 0 frames in three 5 second windows. The recorder pushed a frame only when it managed to capture one, a capture
// that could not run in a tick (the previous one still in flight, the box repainting, the box off screen for a
// moment) pushed nothing, and a live service that does not get its key frames drops the picture. The recorder now
// pushes exactly once per tick at the configured rate, the last picture again when there is no new one.
import 'dart:async';

import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

final class _CountingEncoder implements DVFrameEncoder {
  final List<DVVideoFrame> frames = <DVVideoFrame>[];
  final StreamController<String> _failures = StreamController<String>.broadcast();

  @override
  DVFrameEncoderCapabilities get capabilities =>
      const DVFrameEncoderCapabilities(file: true, stream: true, audio: false);

  @override
  Stream<String> get failures => _failures.stream;

  @override
  Future<void> start(DVFrameEncoderTarget target,
      {required int width, required int height, required int fps, required bool audio}) async {}

  @override
  void push(DVVideoFrame frame) => frames.add(frame);

  @override
  Future<Duration> stop() async => Duration.zero;

  @override
  Future<void> dispose() async => _failures.close();
}

Widget _stage(DVWidgetRecorder recorder) => MaterialApp(
      home: Center(
        child: SizedBox(
          width: 320,
          height: 180,
          child: DVBox.recorded(recorder: recorder, child: const ColoredBox(color: Color(0xff00aa00))),
        ),
      ),
    );

void main() {
  late _CountingEncoder encoder;
  setUp(() {
    encoder = _CountingEncoder();
    DVMediaBackends.registerFrameEncoder(() => encoder, capabilities: encoder.capabilities);
  });
  tearDown(DVMediaBackends.resetFrameEncoder);

  testWidgets('keeps pushing the last picture when the box cannot be captured for a while',
      (WidgetTester tester) async {
    final DVWidgetRecorder recorder = DVWidgetRecorder(fps: 20, quality: DVVideoQuality.sd480, audio: false);
    addTearDown(recorder.dispose);
    await tester.pumpWidget(_stage(recorder));
    await tester.runAsync(() async {
      await recorder.start(streamTo: Uri.parse('rtmp://live.example/app/key'));
      await Future<void>.delayed(const Duration(milliseconds: 400));
    });
    final int whileOnScreen = encoder.frames.length;
    expect(whileOnScreen, greaterThan(0));

    // The box leaves the screen (a page change, a window that is hidden): nothing can be captured.
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(() async {
      encoder.frames.clear();
      await Future<void>.delayed(const Duration(milliseconds: 1000));
    });

    // 20 fps for one second is 20 frames; allow for timer jitter on a loaded machine, but a stream that sends a
    // few frames a second (or none) is what the rig measured.
    expect(encoder.frames.length, inInclusiveRange(14, 26),
        reason: 'the stream must carry the configured rate while the picture does not change');
    expect(encoder.frames.every((DVVideoFrame f) => f.rgba.isNotEmpty), isTrue);
  });
}
