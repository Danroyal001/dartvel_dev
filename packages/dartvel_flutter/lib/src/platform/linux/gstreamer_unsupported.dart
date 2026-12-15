/// Where GStreamer is not reachable (dart:ffi is missing: the web): the same
/// names, so an application compiles for every target, and an engine that
/// reports it is unavailable instead of throwing at link time.
library dartvel_flutter.platform.linux.gstreamer_unsupported;

import 'dart:typed_data';

import 'gstreamer_values.dart';

export 'gstreamer_values.dart';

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
      DVGStreamerPipelineError(description, 'GStreamer is not available on this target');
  static List<String> missingElements(String description) => const <String>[];
}

/// Never built here: [launch] throws [DVGStreamerPipelineError].
final class DVGStreamerPipeline {
  DVGStreamerPipeline._();

  static DVGStreamerPipeline launch(String description,
          {Duration pollInterval = const Duration(milliseconds: 20), bool start = true}) =>
      throw DVGStreamerPipelineError(
          description, 'GStreamer is not available on this target');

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
