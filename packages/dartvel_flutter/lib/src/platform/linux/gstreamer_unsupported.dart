/// Where GStreamer is not reachable (dart:ffi is missing: the web): the same
/// names, members and types as `gstreamer_ffi.dart`, so an application
/// compiles for every target, and an engine that reports it is unavailable
/// instead of failing at link time. `test/gstreamer_stub_parity_test.dart`
/// compares the two, so whatever the real API gains this one gains too.
library dartvel_flutter.platform.linux.gstreamer_unsupported;

import 'dart:async';
import 'dart:typed_data';

import 'package:dartvel_core/dartvel.dart'
    show
        DVMediaBackendCapabilities,
        DVMediaBackendEvent,
        DVMediaFailed,
        DVMediaPlayerBackend,
        DVMediaSource;
import 'package:flutter/foundation.dart' show ValueListenable, ValueNotifier;
import 'package:flutter/widgets.dart' show BuildContext, Widget;

import '../../media/media_box.dart' show DVVideoSurface;
import '../../media/video_frame.dart' show DVVideoFrame, DVVideoFrameView;
import '../../media/widget_recorder.dart'
    show
        DVFrameEncoder,
        DVFrameEncoderCapabilities,
        DVFrameEncoderTarget,
        DVRecordingUnavailable;
import 'gstreamer_values.dart';

export 'gstreamer_values.dart';

const String _unavailable = 'GStreamer is not available on this target';

/// A pipeline that cannot be built here.
final class DVGStreamerPipelineError implements Exception {
  const DVGStreamerPipelineError(this.description, this.reason,
      {this.missingElements = const <String>[]});

  final String description;
  final String reason;
  final List<String> missingElements;

  @override
  String toString() => 'DVGStreamerPipelineError: $reason';
}

/// GStreamer is not available on this target.
abstract final class DVGStreamer {
  static bool load() => false;
  static bool hasElement(String name) => false;
  static DVGStreamerPipelineError? check(String description) =>
      DVGStreamerPipelineError(description, _unavailable);
  static List<String> missingElements(String description) => const <String>[];

  /// Nothing opens here.
  static String? firstThatOpens(List<String> names) => null;

  /// Throws [DVGStreamerPipelineError]: there is no pipeline to run.
  static Future<void> runToEos(
    String description, {
    Duration timeout = const Duration(seconds: 30),
    Map<String, String> locations = const <String, String>{},
  }) async =>
      throw DVGStreamerPipelineError(description, _unavailable);
}

/// Never built here: [launch] throws [DVGStreamerPipelineError].
final class DVGStreamerPipeline {
  DVGStreamerPipeline._(this.description);

  /// The description it was launched from.
  final String description;

  static DVGStreamerPipeline launch(String description,
          {Duration pollInterval = const Duration(milliseconds: 20), bool start = true}) =>
      throw DVGStreamerPipelineError(description, _unavailable);

  Stream<DVGStreamerMessage> get messages => const Stream<DVGStreamerMessage>.empty();
  bool get isRunning => false;
  Duration? get runningTime => null;
  void play() {}
  void pause() {}
  bool hasElement(String name) => false;
  void setProperty(String element, String property, Object value) {}
  void setPadOffset(String element, Duration offset, {String pad = 'src'}) {}
  DVGStreamerSample? pullSample(String sink) => null;
  void pushBuffer(String source, Uint8List data,
      {Duration? pts, Duration? dts, Duration? duration, bool keyframe = true}) {}
  void endOfStream(String source) {}
  Future<void> stop({Duration timeout = const Duration(seconds: 5)}) async {}
  void dispose() {}
}

/// A `playbin` player that has nothing to play through here: [open] reports
/// [DVMediaFailed] with the reason, as the Linux player does when GStreamer
/// is not installed, and the controls refuse as an unopened player's do.
final class DVGStreamerPlayer implements DVMediaPlayerBackend, DVVideoSurface {
  DVGStreamerPlayer({
    this.audioSink,
    this.videoSink,
    this.pollInterval = const Duration(milliseconds: 50),
    this.frameInterval = const Duration(milliseconds: 15),
    this.audioOutputs = _audioOutputs,
    this.silentVideo = true,
  });

  static const List<String> _audioOutputs = <String>[
    'pipewiresink',
    'pulsesink',
    'alsasink',
  ];

  final List<String> audioOutputs;
  final bool silentVideo;
  final String? audioSink;
  final String? videoSink;
  final Duration pollInterval;
  final Duration frameInterval;

  bool get silent => false;

  static bool get drawsFrames => false;

  static DVMediaBackendCapabilities probe() => const DVMediaBackendCapabilities(
      adaptiveStreaming: false, backgroundAudio: false, video: false);

  /// Everything a player needs, since nothing of GStreamer is here.
  static List<String> missingElements({String? audioSink, String? videoSink}) =>
      <String>['playbin', audioSink ?? _audioOutputs.first, videoSink ?? 'fakesink'];

  final StreamController<DVMediaBackendEvent> _events =
      StreamController<DVMediaBackendEvent>.broadcast();
  final ValueNotifier<DVVideoFrame?> _frame = ValueNotifier<DVVideoFrame?>(null);
  bool _released = false;

  ValueListenable<DVVideoFrame?> get frame => _frame;
  bool get isPolling => false;
  bool get isReleased => _released;

  @override
  DVMediaBackendCapabilities get capabilities => probe();

  @override
  Widget buildSurface(BuildContext context) => DVVideoFrameView(_frame);

  @override
  Stream<DVMediaBackendEvent> get events => _events.stream;

  @override
  Future<void> open(DVMediaSource source, {Object? license}) async {
    if (!_events.isClosed) _events.add(const DVMediaFailed(_unavailable));
  }

  Never _notOpen() => throw StateError('This GStreamer player is not open.');

  @override
  Future<void> play() async => _notOpen();

  @override
  Future<void> pause() async => _notOpen();

  @override
  Future<void> seek(Duration position, int generation) async => _notOpen();

  @override
  Future<void> setVolume(double volume) async => _notOpen();

  @override
  Future<void> dispose() async {
    if (_released) return;
    _released = true;
    _frame.value = null;
    await _events.close();
  }
}

/// Frames into H.264, which nothing can do here: [capabilities] is
/// [DVFrameEncoderCapabilities.none] and [start] throws
/// [DVRecordingUnavailable].
final class DVGStreamerFrameEncoder implements DVFrameEncoder {
  DVGStreamerFrameEncoder({
    this.audioSource,
    this.microphones = _microphones,
    this.pollInterval = const Duration(milliseconds: 20),
  });

  static const List<String> _microphones = <String>[
    'pipewiresrc',
    'pulsesrc',
    'alsasrc',
  ];

  final List<String> microphones;
  final String? audioSource;
  final Duration pollInterval;

  static DVFrameEncoderCapabilities probe() => DVFrameEncoderCapabilities.none;

  final StreamController<String> _failures = StreamController<String>.broadcast();

  /// Frames refused for being the wrong size.
  int dropped = 0;

  @override
  DVFrameEncoderCapabilities get capabilities => probe();

  @override
  Stream<String> get failures => _failures.stream;

  @override
  Future<void> start(DVFrameEncoderTarget target,
          {required int width, required int height, required int fps, required bool audio}) async =>
      throw const DVRecordingUnavailable(_unavailable);

  @override
  void push(DVVideoFrame frame) {}

  @override
  Future<Duration> stop() async => Duration.zero;

  @override
  Future<void> dispose() => _failures.close();
}
