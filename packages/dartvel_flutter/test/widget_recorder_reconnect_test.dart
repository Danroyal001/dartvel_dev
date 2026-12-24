// A stream that drops comes back by itself, and says so while it is away.
//
// Found with Media-Bits' test rig (tool/sim/scenario-stream.sh): the streaming server was stopped for 4 seconds and
// the stream never came back; the desk went quietly back to "Stream". A church streaming a service cannot be at the
// keyboard to press it again. A recording to a file is different (a full disk does not heal), so only a stream
// reconnects.
import 'dart:async';

import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

final class _Encoder implements DVFrameEncoder {
  _Encoder({this.refuseStart});

  /// When set, start() throws this, as an encoder does that cannot build its pipeline.
  final String? refuseStart;
  final List<DVVideoFrame> frames = <DVVideoFrame>[];
  DVFrameEncoderTarget? target;
  bool stopped = false;
  bool disposed = false;
  final StreamController<String> _failures = StreamController<String>.broadcast();

  @override
  DVFrameEncoderCapabilities get capabilities =>
      const DVFrameEncoderCapabilities(file: true, stream: true, audio: false);

  @override
  Stream<String> get failures => _failures.stream;

  void fail(String message) => _failures.add(message);

  @override
  Future<void> start(DVFrameEncoderTarget target,
      {required int width, required int height, required int fps, required bool audio}) async {
    if (refuseStart != null) throw StateError(refuseStart!);
    this.target = target;
  }

  @override
  void push(DVVideoFrame frame) => frames.add(frame);

  @override
  Future<Duration> stop() async {
    stopped = true;
    return Duration.zero;
  }

  @override
  Future<void> dispose() async {
    disposed = true;
    await _failures.close();
  }
}

Widget _stage(DVWidgetRecorder recorder) => MaterialApp(
      home: Center(
        child: SizedBox(
          width: 320,
          height: 180,
          child: DVBox.recorded(recorder: recorder, child: const ColoredBox(color: Color(0xff0000aa))),
        ),
      ),
    );

Future<void> _until(bool Function() condition, {Duration within = const Duration(seconds: 5)}) async {
  final DateTime end = DateTime.now().add(within);
  while (!condition()) {
    if (DateTime.now().isAfter(end)) throw TimeoutException('condition not met', within);
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

void main() {
  late List<_Encoder> made;
  late List<_Encoder Function()> script;

  void useEncoders(List<_Encoder Function()> next) {
    made = <_Encoder>[];
    script = next;
    DVMediaBackends.registerFrameEncoder(() {
      final _Encoder encoder = script.length > made.length ? script[made.length]() : _Encoder();
      made.add(encoder);
      return encoder;
    }, capabilities: const DVFrameEncoderCapabilities(file: true, stream: true));
  }

  tearDown(DVMediaBackends.resetFrameEncoder);

  final Uri url = Uri.parse('rtmp://live.example/app/key');
  const List<Duration> quick = <Duration>[Duration(milliseconds: 20), Duration(milliseconds: 40)];

  testWidgets('a dropped stream shows it is reconnecting, then streams again to the same address',
      (WidgetTester tester) async {
    useEncoders(<_Encoder Function()>[]);
    final DVWidgetRecorder recorder =
        DVWidgetRecorder(fps: 20, audio: false, reconnectDelays: quick);
    addTearDown(recorder.dispose);
    await tester.pumpWidget(_stage(recorder));
    await tester.runAsync(() async {
      final List<DVWidgetRecorderState> seen = <DVWidgetRecorderState>[];
      recorder.state.changes.listen(seen.add);
      await recorder.start(streamTo: url);
      expect(recorder.state.value, DVWidgetRecorderState.streaming);
      await _until(() => made.first.frames.isNotEmpty);

      made.first.fail('Connection reset by peer');
      await _until(() => made.length == 2 && recorder.state.value == DVWidgetRecorderState.streaming);

      expect(seen, contains(DVWidgetRecorderState.reconnecting), reason: 'the operator must be able to see it');
      expect(made[1].target!.url, url);
      await _until(() => made[1].frames.isNotEmpty);
      expect(recorder.error.value, isNull, reason: 'a stream that is back has no error to show');
      expect(made.first.disposed, isTrue, reason: 'the broken encoder is let go');
      await recorder.stop();
    });
  });

  testWidgets('keeps trying, with a growing wait, while the server stays away',
      (WidgetTester tester) async {
    useEncoders(<_Encoder Function()>[
      () => _Encoder(),
      () => _Encoder(refuseStart: 'server down'),
      () => _Encoder(refuseStart: 'server down'),
    ]);
    final DVWidgetRecorder recorder =
        DVWidgetRecorder(fps: 20, audio: false, reconnectDelays: quick);
    addTearDown(recorder.dispose);
    await tester.pumpWidget(_stage(recorder));
    await tester.runAsync(() async {
      await recorder.start(streamTo: url);
      made.first.fail('Connection reset by peer');
      await _until(() => made.length >= 3);
      expect(recorder.state.value, DVWidgetRecorderState.reconnecting);
      expect(recorder.error.value, contains('server down'), reason: 'say why it is not back yet');
      await _until(() => made.length == 4 && recorder.state.value == DVWidgetRecorderState.streaming);
      expect(recorder.reconnectAttempts.value, 0, reason: 'once it is back the count starts again');
      await recorder.stop();
    });
  });

  testWidgets('stopping while it reconnects ends it and tries no more', (WidgetTester tester) async {
    useEncoders(<_Encoder Function()>[
      () => _Encoder(),
      () => _Encoder(refuseStart: 'server down'),
      () => _Encoder(refuseStart: 'server down'),
      () => _Encoder(refuseStart: 'server down'),
    ]);
    final DVWidgetRecorder recorder =
        DVWidgetRecorder(fps: 20, audio: false, reconnectDelays: quick);
    addTearDown(recorder.dispose);
    await tester.pumpWidget(_stage(recorder));
    await tester.runAsync(() async {
      await recorder.start(streamTo: url);
      made.first.fail('Connection reset by peer');
      await _until(() => recorder.state.value == DVWidgetRecorderState.reconnecting && made.length >= 2);

      final DVFile? file = await recorder.stop();
      final int tried = made.length;
      await Future<void>.delayed(const Duration(milliseconds: 300));

      expect(file, isNull);
      expect(recorder.state.value, DVWidgetRecorderState.idle);
      expect(made.length, tried, reason: 'a stopped stream must not come back');
    });
  });

  testWidgets('a recording to a file that fails still ends, it does not retry', (WidgetTester tester) async {
    useEncoders(<_Encoder Function()>[]);
    DVMediaBackends.useCaptureFiles(_Files());
    final DVWidgetRecorder recorder =
        DVWidgetRecorder(fps: 20, audio: false, reconnectDelays: quick);
    addTearDown(recorder.dispose);
    await tester.pumpWidget(_stage(recorder));
    await tester.runAsync(() async {
      await recorder.start();
      made.first.fail('the disk is full');
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(recorder.state.value, DVWidgetRecorderState.failed);
      expect(made.length, 1);
    });
  });

  testWidgets('a stream that cannot start at all is an error, not an endless retry',
      (WidgetTester tester) async {
    useEncoders(<_Encoder Function()>[() => _Encoder(refuseStart: 'no such pipeline')]);
    final DVWidgetRecorder recorder =
        DVWidgetRecorder(fps: 20, audio: false, reconnectDelays: quick);
    addTearDown(recorder.dispose);
    await tester.pumpWidget(_stage(recorder));
    await tester.runAsync(() async {
      await expectLater(recorder.start(streamTo: url), throwsStateError);
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(recorder.state.value, DVWidgetRecorderState.failed);
      expect(made.length, 1);
    });
  });
}

final class _Files implements DVCaptureFiles {
  @override
  Future<String> reserve(String extension) async => '/private/out.$extension';

  @override
  Future<int> seal(String path) async => 1;

  @override
  Future<void> discard(String path) async {}
}
