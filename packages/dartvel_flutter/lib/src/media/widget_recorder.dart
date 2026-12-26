/// Recording or streaming what part of the screen shows.
///
/// `DVBox.recorded(recorder: r, child: ...)` marks the subtree; `r.start()`
/// records it to a private MP4 and `r.start(streamTo: rtmpUrl)` sends it live
/// to a streaming service. The pixels are Flutter's own, so whatever the
/// subtree draws -- video, a camera, text, transitions -- is what is recorded,
/// at a fixed size chosen when it starts. Encoding is the target's: a
/// [DVFrameEncoder] registered with [DVMediaBackends].
library;

import 'dart:async';
import 'dart:ui' as ui;

import 'package:dartvel_core/dartvel.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import 'media_box.dart';
import 'video_frame.dart';

/// Where an encoder sends frames: a file, or a live stream.
final class DVFrameEncoderTarget {
  const DVFrameEncoderTarget.file(String this.path) : url = null;
  const DVFrameEncoderTarget.stream(Uri this.url) : path = null;

  /// Nowhere the recorder knows of: the application's own encoder decides
  /// what it records and where it streams (several destinations at once, a
  /// split recording), and the recorder only supplies the frames.
  const DVFrameEncoderTarget.custom()
      : path = null,
        url = null;

  final String? path;
  final Uri? url;

  /// Whether this is [DVFrameEncoderTarget.custom].
  bool get isCustom => path == null && url == null;
}

/// What a target's encoder can do. Reported, never assumed.
final class DVFrameEncoderCapabilities {
  const DVFrameEncoderCapabilities({
    this.file = false,
    this.stream = false,
    this.audio = false,
  });

  static const DVFrameEncoderCapabilities none = DVFrameEncoderCapabilities();

  /// Can write an MP4 file.
  final bool file;

  /// Can send RTMP to a streaming service.
  final bool stream;

  /// Can mix the microphone in.
  final bool audio;
}

/// A target's video encoder: frames in, a file or a stream out.
abstract interface class DVFrameEncoder {
  DVFrameEncoderCapabilities get capabilities;

  /// Why the encoder stopped on its own: a full disk, a stream the server
  /// dropped.
  Stream<String> get failures;

  /// Starts encoding [width] by [height] frames at [fps] into [target].
  Future<void> start(DVFrameEncoderTarget target,
      {required int width, required int height, required int fps, required bool audio});

  /// The next frame, exactly [width] by [height]. Timestamped on arrival.
  void push(DVVideoFrame frame);

  /// Finishes the file or ends the stream; the length recorded.
  Future<Duration> stop();

  Future<void> dispose();
}

/// Recording is not possible here: no encoder is bound, or it cannot do
/// what was asked.
final class DVRecordingUnavailable implements Exception {
  const DVRecordingUnavailable(this.reason);
  final String reason;

  @override
  String toString() => 'DVRecordingUnavailable: $reason';
}

/// Where a [DVWidgetRecorder] is.
///
/// [reconnecting] is a stream whose connection dropped: it is being brought
/// back by itself, and [DVWidgetRecorder.error] says why it is not back yet.
enum DVWidgetRecorderState { idle, recording, streaming, reconnecting, failed }

/// Records or streams a `DVBox.recorded` subtree.
final class DVWidgetRecorder {
  DVWidgetRecorder({
    this.fps = 30,
    this.quality = DVVideoQuality.hd720,
    this.audio = true,
    this.reconnectDelays = defaultReconnectDelays,
  })  : assert(fps > 0 && fps <= 60),
        assert(reconnectDelays.length > 0);

  /// How long a dropped stream waits before each new attempt; the last wait
  /// repeats for as long as the server stays away.
  static const List<Duration> defaultReconnectDelays = <Duration>[
    Duration(seconds: 1),
    Duration(seconds: 2),
    Duration(seconds: 4),
    Duration(seconds: 8),
    Duration(seconds: 15),
  ];

  /// A stream that stayed up this long before it dropped starts its waits
  /// over; one that drops at once keeps backing off.
  static const Duration _stableAfter = Duration(seconds: 10);

  final List<Duration> reconnectDelays;
  final int fps;
  final DVVideoQuality quality;

  /// Whether the microphone is mixed in, where the encoder can.
  final bool audio;

  final GlobalKey _boundary = GlobalKey(debugLabel: 'DVWidgetRecorder');
  final DVMutableMediaSignal<DVWidgetRecorderState> _state =
      DVMutableMediaSignal<DVWidgetRecorderState>(DVWidgetRecorderState.idle);
  final DVMutableMediaSignal<String?> _error = DVMutableMediaSignal<String?>(null);

  final DVMutableMediaSignal<int> _reconnectAttempts = DVMutableMediaSignal<int>(0);

  DVFrameEncoder? _encoder;
  StreamSubscription<String>? _failures;
  Timer? _timer;
  Timer? _retry;
  bool _capturing = false;
  String? _path;
  int _width = 0;
  int _height = 0;

  /// The picture the next tick pushes: the newest capture, or the last one
  /// again when none finished since.
  DVVideoFrame? _held;

  /// What a reconnect starts the encoder with.
  Uri? _streamTo;
  bool _withAudio = false;
  DateTime? _streamingSince;

  /// Waits taken since the stream last ran steadily, for the backoff.
  int _backoffStep = 0;

  DVMediaSignal<DVWidgetRecorderState> get state => _state;

  /// Why the last recording failed; null otherwise.
  DVMediaSignal<String?> get error => _error;

  /// How many times in a row the stream has been tried again since it
  /// dropped; 0 while it is up.
  DVMediaSignal<int> get reconnectAttempts => _reconnectAttempts;

  /// The key `DVBox.recorded` puts on its repaint boundary.
  @internal
  GlobalKey get boundaryKey => _boundary;

  int get _lines => switch (quality) {
        DVVideoQuality.sd480 => 480,
        DVVideoQuality.hd720 => 720,
        DVVideoQuality.hd1080 => 1080,
      };

  /// Starts recording into a private MP4, or streaming to [streamTo], an
  /// `rtmp://` or `rtmps://` URL with its key, as a streaming service gives
  /// it. Throws [DVRecordingUnavailable] where this target cannot, and a
  /// [StateError] when no `DVBox.recorded` with this recorder is on screen.
  ///
  /// With [encoder] the application brings its own: the recorder reserves no
  /// file, asks nothing of the bound encoder, and hands the frames and a
  /// [DVFrameEncoderTarget.custom] to it, so one start can record to a split
  /// file and stream to several services at once. The state is then
  /// `streaming`, and [stop] returns null.
  Future<void> start({Uri? streamTo, DVFrameEncoder? encoder}) async {
    final DVFrameEncoder? brought = encoder;
    if (_state.value == DVWidgetRecorderState.recording ||
        _state.value == DVWidgetRecorderState.streaming ||
        _state.value == DVWidgetRecorderState.reconnecting) {
      return;
    }
    if (streamTo != null && streamTo.scheme != 'rtmp' && streamTo.scheme != 'rtmps') {
      throw ArgumentError.value(
          streamTo, 'streamTo', 'a live stream is an rtmp:// or rtmps:// URL');
    }
    final DVFrameEncoderCapabilities can = DVMediaBackends.frameEncoderCapabilities;
    if (brought == null && (streamTo == null ? !can.file : !can.stream)) {
      throw DVRecordingUnavailable(streamTo == null
          ? 'this target cannot record video'
          : 'this target cannot stream video');
    }
    final RenderObject? render = _boundary.currentContext?.findRenderObject();
    if (render is! RenderRepaintBoundary || !render.hasSize || render.size.isEmpty) {
      throw StateError('Nothing to record: no DVBox.recorded with this '
          'recorder is on screen.');
    }
    final DVFrameEncoder? chosen = brought ?? DVMediaBackends.createFrameEncoder();
    if (chosen == null) {
      throw const DVRecordingUnavailable('no video encoder is bound');
    }
    _height = _lines;
    _width = (render.size.width / render.size.height * _height).round();
    if (_width.isOdd) _width++;
    String? path;
    if (streamTo == null && brought == null) {
      path = await DVMediaBackends.captureFiles.reserve('mp4');
    }
    _path = path;
    // A stream the application encodes itself is its own to bring back.
    _streamTo = brought == null ? streamTo : null;
    _withAudio = audio && (brought != null || can.audio);
    _held = null;
    _backoffStep = 0;
    _reconnectAttempts.set(0);
    _encoder = chosen;
    _error.set(null);
    _failures = chosen.failures.listen(_fail);
    try {
      await chosen.start(
          brought != null
              ? const DVFrameEncoderTarget.custom()
              : path == null
                  ? DVFrameEncoderTarget.stream(streamTo!)
                  : DVFrameEncoderTarget.file(path),
          width: _width,
          height: _height,
          fps: fps,
          audio: _withAudio);
    } on Object catch (error) {
      await _release();
      if (path != null) await DVMediaBackends.captureFiles.discard(path);
      _path = null;
      _streamTo = null;
      _fail('$error', reconnect: false);
      rethrow;
    }
    _state.set(path == null
        ? DVWidgetRecorderState.streaming
        : DVWidgetRecorderState.recording);
    _streamingSince = DateTime.now();
    _startTicking();
  }

  void _startTicking() {
    _timer?.cancel();
    _timer = Timer.periodic(
        Duration(microseconds: Duration.microsecondsPerSecond ~/ fps),
        (_) => _tick());
  }

  /// One frame goes to the encoder per tick, whatever the capture managed.
  ///
  /// A stream is a steady video stream: a still programme, a capture slower
  /// than a tick, a box that is off screen for a moment must not leave the
  /// encoder without frames, because it counts its key frames in frames and a
  /// live service that is not sent them drops the picture (measured: 6, 0 and
  /// 0 frames in three 5 second windows with a still notice on air). The
  /// capture only refreshes the picture held; the tick sends the one it has.
  void _tick() {
    final DVFrameEncoder? encoder = _encoder;
    final DVVideoFrame? frame = _held;
    if (encoder != null && frame != null) encoder.push(frame);
    unawaited(_capture());
  }

  Future<void> _capture() async {
    if (_capturing) return; // a slow frame drops the next, never queues it
    final DVFrameEncoder? encoder = _encoder;
    final RenderObject? render = _boundary.currentContext?.findRenderObject();
    if (encoder == null || render is! RenderRepaintBoundary || !render.hasSize) {
      return;
    }
    // A boundary waiting to repaint has no current layer; in a debug build
    // toImage asserts on it, so wait for the next tick. A release build reads
    // the last painted layer, at most one frame old.
    if (_waitingToPaint(render)) return;
    _capturing = true;
    try {
      final double ratio = _height / render.size.height;
      final ui.Image shot = await render.toImage(pixelRatio: ratio);
      final ui.Image sized;
      if (shot.width == _width && shot.height == _height) {
        sized = shot;
      } else {
        // Rounded to the encoder's even width.
        final ui.PictureRecorder recorder = ui.PictureRecorder();
        Canvas(recorder).drawImageRect(
            shot,
            Rect.fromLTWH(0, 0, shot.width.toDouble(), shot.height.toDouble()),
            Rect.fromLTWH(0, 0, _width.toDouble(), _height.toDouble()),
            Paint()..filterQuality = FilterQuality.medium);
        sized = await recorder.endRecording().toImage(_width, _height);
        shot.dispose();
      }
      final ByteData? bytes =
          await sized.toByteData(format: ui.ImageByteFormat.rawStraightRgba);
      sized.dispose();
      if (bytes == null || !identical(encoder, _encoder)) return;
      _held = DVVideoFrame(
          width: _width, height: _height, rgba: bytes.buffer.asUint8List());
    } finally {
      _capturing = false;
    }
  }

  static bool _waitingToPaint(RenderRepaintBoundary render) {
    bool waiting = false;
    assert(() {
      waiting = render.debugNeedsPaint;
      return true;
    }());
    return waiting;
  }

  /// The encoder stopped on its own. A stream is brought back; a recording
  /// ends, because what stopped it (a full disk) does not heal.
  void _fail(String message, {bool reconnect = true}) {
    _error.set(message);
    _timer?.cancel();
    _timer = null;
    final DVFrameEncoder? encoder = _encoder;
    final bool wasStable = _streamingSince != null &&
        DateTime.now().difference(_streamingSince!) >= _stableAfter;
    _streamingSince = null;
    if (reconnect && _streamTo != null) {
      if (wasStable) _backoffStep = 0;
      _state.set(DVWidgetRecorderState.reconnecting);
      // The broken encoder is let go at once: its pipeline is dead.
      _encoder = null;
      unawaited(_failures?.cancel());
      _failures = null;
      if (encoder != null) unawaited(encoder.dispose());
      _scheduleReconnect();
      return;
    }
    _state.set(DVWidgetRecorderState.failed);
    if (encoder != null) unawaited(encoder.stop().then((_) => _release(), onError: (_) => _release()));
  }

  void _scheduleReconnect() {
    final int step = _backoffStep++;
    final Duration wait = reconnectDelays[step < reconnectDelays.length ? step : reconnectDelays.length - 1];
    _retry?.cancel();
    _retry = Timer(wait, () => unawaited(_reconnect()));
  }

  Future<void> _reconnect() async {
    final Uri? url = _streamTo;
    if (url == null || _state.value != DVWidgetRecorderState.reconnecting) return;
    _reconnectAttempts.set(_reconnectAttempts.value + 1);
    final DVFrameEncoder? encoder = DVMediaBackends.createFrameEncoder();
    if (encoder == null) {
      _fail('no video encoder is bound', reconnect: false);
      return;
    }
    try {
      await encoder.start(DVFrameEncoderTarget.stream(url),
          width: _width, height: _height, fps: fps, audio: _withAudio);
    } on Object catch (error) {
      await encoder.dispose();
      if (_state.value != DVWidgetRecorderState.reconnecting || _streamTo != url) return;
      _error.set('$error');
      _scheduleReconnect();
      return;
    }
    if (_state.value != DVWidgetRecorderState.reconnecting || _streamTo != url) {
      // Stopped while the encoder was starting.
      await encoder.dispose();
      return;
    }
    _encoder = encoder;
    _failures = encoder.failures.listen(_fail);
    _error.set(null);
    _reconnectAttempts.set(0);
    _streamingSince = DateTime.now();
    _state.set(DVWidgetRecorderState.streaming);
    _startTicking();
  }

  /// Stops. A recording's file, or null for a stream.
  Future<DVFile?> stop() async {
    _retry?.cancel();
    _retry = null;
    final DVFrameEncoder? encoder = _encoder;
    if (encoder == null) {
      // A stream that was reconnecting has no encoder; stopping is still an end.
      if (_state.value == DVWidgetRecorderState.reconnecting) {
        _timer?.cancel();
        _timer = null;
        _streamTo = null;
        _held = null;
        _reconnectAttempts.set(0);
        _error.set(null);
        _state.set(DVWidgetRecorderState.idle);
      }
      return null;
    }
    _timer?.cancel();
    _timer = null;
    final Duration length = await encoder.stop();
    await _release();
    _streamTo = null;
    _held = null;
    _reconnectAttempts.set(0);
    final String? path = _path;
    _path = null;
    if (_state.value != DVWidgetRecorderState.failed) {
      _state.set(DVWidgetRecorderState.idle);
    }
    if (path == null) return null;
    final int size = await DVMediaBackends.captureFiles.seal(path);
    return DVFile(path: path, mimeType: 'video/mp4', sizeBytes: size, duration: length);
  }

  Future<void> _release() async {
    await _failures?.cancel();
    _failures = null;
    final DVFrameEncoder? encoder = _encoder;
    _encoder = null;
    await encoder?.dispose();
  }

  /// Stops without keeping a file.
  Future<void> dispose() async {
    _timer?.cancel();
    _timer = null;
    _retry?.cancel();
    _retry = null;
    _streamTo = null;
    _held = null;
    final DVFrameEncoder? encoder = _encoder;
    if (encoder != null) {
      await encoder.stop();
      await _release();
    }
    final String? path = _path;
    _path = null;
    if (path != null) await DVMediaBackends.captureFiles.discard(path);
  }
}

/// Built by `DVBox.recorded`.
@internal
class DVRecordedView extends StatelessWidget {
  const DVRecordedView({super.key, required this.recorder, required this.child});

  final DVWidgetRecorder recorder;
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      RepaintBoundary(key: recorder.boundaryKey, child: child);
}
