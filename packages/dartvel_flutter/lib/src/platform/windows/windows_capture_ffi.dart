/// Windows screens, cameras, photos and recording, over dart:ffi, through the
/// same `dartvel_media_windows.dll` as playback (see windows_media_ffi.dart).
///
/// The screen is taken with GDI (works on every machine that has a desktop, with
/// or without a graphics card), cameras and capture cards through Media
/// Foundation, a photo is a JPEG of the newest picture and a recording is the
/// pictures written to an H.264 MP4 by Windows' own encoder. Not here yet: sound
/// in a recording (it is silent) and RTMP streaming.
library dartvel_flutter.platform.windows.capture;

import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:typed_data';

import 'package:dartvel_core/dartvel.dart' hide Platform;
import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart' show ValueListenable, ValueNotifier, visibleForTesting;
import 'package:flutter/widgets.dart' show BuildContext, Widget;

import '../../media/media_box.dart';
import '../../media/video_frame.dart';
import '../../media/widget_recorder.dart';
import 'windows_media_ffi.dart';

/// The capture calls of the library, as Dart sees them. Tests use a stand-in.
abstract interface class DVWindowsCaptureNative {
  bool get supported;

  /// `{"monitors":[...],"cameras":[...]}`, or null when it cannot say.
  String? devicesJson();

  /// 0 when the library could not start it.
  int startScreen(int left, int top, int width, int height, int fps, bool cursor);
  int startCamera(String id, int width, int height);
  void freeCapture(int handle);
  int frameSerial(int handle);
  ({int serial, int width, int height, Uint8List rgba})? frameIfNewer(int handle, int seen);

  /// `{"state":"opening|running|failed","error":...,"pictures":n}`.
  String status(int handle);

  /// Writes the newest picture as a JPEG; null on success, else why not.
  String? photo(int handle, String path, int quality);

  /// 0 when it could not start; [onError] is told why.
  int startRecorder(String path, int width, int height, int fps, int bitrate, void Function(String) onError);
  bool pushRecorder(int handle, Uint8List rgba);

  /// Finishes the file: its length in milliseconds, or a reason.
  (int, String?) stopRecorder(int handle);
}

/// The real thing.
final class DVWindowsCaptureLibrary implements DVWindowsCaptureNative {
  DVWindowsCaptureLibrary._(DynamicLibrary library)
      : _devices = library.lookupFunction<Int32 Function(Pointer<Uint8>, UintPtr), int Function(Pointer<Uint8>, int)>(
            'dvwm_capture_devices'),
        _screen = library.lookupFunction<Pointer<Void> Function(Int32, Int32, Int32, Int32, Uint32, Int32),
            Pointer<Void> Function(int, int, int, int, int, int)>('dvwm_capture_screen'),
        _camera = library.lookupFunction<Pointer<Void> Function(Pointer<Utf8>, Uint32, Uint32),
            Pointer<Void> Function(Pointer<Utf8>, int, int)>('dvwm_capture_camera'),
        _free = library.lookupFunction<Void Function(Pointer<Void>), void Function(Pointer<Void>)>('dvwm_capture_free'),
        _serial = library.lookupFunction<Uint64 Function(Pointer<Void>), int Function(Pointer<Void>)>(
            'dvwm_capture_frame_serial'),
        _frame = library.lookupFunction<
            Int32 Function(Pointer<Void>, Uint64, Pointer<Uint8>, UintPtr, Pointer<Uint64>, Pointer<Uint32>, Pointer<Uint32>),
            int Function(Pointer<Void>, int, Pointer<Uint8>, int, Pointer<Uint64>, Pointer<Uint32>, Pointer<Uint32>)>(
          'dvwm_capture_frame',
        ),
        _status = library.lookupFunction<Int32 Function(Pointer<Void>, Pointer<Uint8>, UintPtr),
            int Function(Pointer<Void>, Pointer<Uint8>, int)>('dvwm_capture_status'),
        _photo = library.lookupFunction<Int32 Function(Pointer<Void>, Pointer<Utf8>, Int32, Pointer<Uint8>, UintPtr),
            int Function(Pointer<Void>, Pointer<Utf8>, int, Pointer<Uint8>, int)>('dvwm_capture_photo'),
        _recordStart = library.lookupFunction<
            Pointer<Void> Function(Pointer<Utf8>, Uint32, Uint32, Uint32, Uint32, Pointer<Uint8>, UintPtr),
            Pointer<Void> Function(Pointer<Utf8>, int, int, int, int, Pointer<Uint8>, int)>('dvwm_recorder_start'),
        _recordPush = library.lookupFunction<Int32 Function(Pointer<Void>, Pointer<Uint8>, UintPtr),
            int Function(Pointer<Void>, Pointer<Uint8>, int)>('dvwm_recorder_push'),
        _recordStop = library.lookupFunction<Int64 Function(Pointer<Void>, Pointer<Uint8>, UintPtr),
            int Function(Pointer<Void>, Pointer<Uint8>, int)>('dvwm_recorder_stop');

  /// The capture calls, or null when the library is not there (or is older than this Dart).
  static DVWindowsCaptureLibrary? get instance {
    if (_tried) return _instance;
    _tried = true;
    final DVWindowsMediaLibrary? media = DVWindowsMediaLibrary.instance;
    if (media == null) return null;
    try {
      _instance = DVWindowsCaptureLibrary._(media.raw);
    } on Object {
      _instance = null;
    }
    return _instance;
  }

  static bool _tried = false;
  static DVWindowsCaptureLibrary? _instance;

  final int Function(Pointer<Uint8>, int) _devices;
  final Pointer<Void> Function(int, int, int, int, int, int) _screen;
  final Pointer<Void> Function(Pointer<Utf8>, int, int) _camera;
  final void Function(Pointer<Void>) _free;
  final int Function(Pointer<Void>) _serial;
  final int Function(Pointer<Void>, int, Pointer<Uint8>, int, Pointer<Uint64>, Pointer<Uint32>, Pointer<Uint32>) _frame;
  final int Function(Pointer<Void>, Pointer<Uint8>, int) _status;
  final int Function(Pointer<Void>, Pointer<Utf8>, int, Pointer<Uint8>, int) _photo;
  final Pointer<Void> Function(Pointer<Utf8>, int, int, int, int, Pointer<Uint8>, int) _recordStart;
  final int Function(Pointer<Void>, Pointer<Uint8>, int) _recordPush;
  final int Function(Pointer<Void>, Pointer<Uint8>, int) _recordStop;

  Pointer<Uint8>? _frameBuffer;
  int _frameCapacity = 0;

  Pointer<Void> _of(int handle) => Pointer<Void>.fromAddress(handle);

  @override
  bool get supported => true;

  String? _text(int Function(Pointer<Uint8>, int) call, {int start = 4096}) {
    int capacity = start;
    for (int attempt = 0; attempt < 2; attempt++) {
      final Pointer<Uint8> buffer = malloc<Uint8>(capacity);
      try {
        final int length = call(buffer, capacity);
        if (length > 0) return utf8.decode(buffer.asTypedList(length), allowMalformed: true);
        if (length == 0 || length == -0x80000000) return null;
        capacity = -length;
      } finally {
        malloc.free(buffer);
      }
    }
    return null;
  }

  @override
  String? devicesJson() => _text(_devices);

  @override
  int startScreen(int left, int top, int width, int height, int fps, bool cursor) =>
      _screen(left, top, width, height, fps, cursor ? 1 : 0).address;

  @override
  int startCamera(String id, int width, int height) {
    final Pointer<Utf8> name = id.toNativeUtf8();
    try {
      return _camera(name, width, height).address;
    } finally {
      malloc.free(name);
    }
  }

  @override
  void freeCapture(int handle) => _free(_of(handle));

  @override
  int frameSerial(int handle) => _serial(_of(handle));

  @override
  ({int serial, int width, int height, Uint8List rgba})? frameIfNewer(int handle, int seen) {
    if (_serial(_of(handle)) == seen) return null;
    final Pointer<Uint64> serial = calloc<Uint64>();
    final Pointer<Uint32> width = calloc<Uint32>();
    final Pointer<Uint32> height = calloc<Uint32>();
    try {
      for (int attempt = 0; attempt < 2; attempt++) {
        if (_frameBuffer == null) {
          _frameCapacity = 1920 * 1080 * 4;
          _frameBuffer = malloc<Uint8>(_frameCapacity);
        }
        final int length = _frame(_of(handle), seen, _frameBuffer!, _frameCapacity, serial, width, height);
        if (length == 0) return null;
        if (length < 0) {
          malloc.free(_frameBuffer!);
          _frameCapacity = -length;
          _frameBuffer = malloc<Uint8>(_frameCapacity);
          continue;
        }
        return (serial: serial.value, width: width.value, height: height.value, rgba: Uint8List.fromList(_frameBuffer!.asTypedList(length)));
      }
      return null;
    } finally {
      calloc.free(serial);
      calloc.free(width);
      calloc.free(height);
    }
  }

  @override
  String status(int handle) => _text((Pointer<Uint8> b, int c) => _status(_of(handle), b, c)) ?? '{}';

  @override
  String? photo(int handle, String path, int quality) {
    final Pointer<Utf8> where = path.toNativeUtf8();
    final Pointer<Uint8> message = malloc<Uint8>(512);
    try {
      final int result = _photo(_of(handle), where, quality, message, 512);
      if (result == 0) return null;
      // The message is not terminated: its length is not returned here, so read to the first zero.
      final Uint8List bytes = message.asTypedList(512);
      final int end = bytes.indexOf(0);
      final String text = utf8.decode(bytes.sublist(0, end < 0 ? 512 : end), allowMalformed: true);
      return text.isEmpty ? 'the photo could not be taken' : text;
    } finally {
      malloc.free(where);
      malloc.free(message);
    }
  }

  @override
  int startRecorder(String path, int width, int height, int fps, int bitrate, void Function(String) onError) {
    final Pointer<Utf8> where = path.toNativeUtf8();
    final Pointer<Uint8> message = calloc<Uint8>(512);
    try {
      final Pointer<Void> handle = _recordStart(where, width, height, fps, bitrate, message, 511);
      if (handle == nullptr) {
        final int end = message.asTypedList(512).indexOf(0);
        final String text = utf8.decode(message.asTypedList(end < 0 ? 512 : end), allowMalformed: true);
        onError(text.isEmpty ? 'the recorder could not start' : text);
        return 0;
      }
      return handle.address;
    } finally {
      malloc.free(where);
      calloc.free(message);
    }
  }

  @override
  bool pushRecorder(int handle, Uint8List rgba) {
    final Pointer<Uint8> copy = malloc<Uint8>(rgba.length);
    try {
      copy.asTypedList(rgba.length).setAll(0, rgba);
      return _recordPush(_of(handle), copy, rgba.length) != 0;
    } finally {
      malloc.free(copy);
    }
  }

  @override
  (int, String?) stopRecorder(int handle) {
    final Pointer<Uint8> message = calloc<Uint8>(512);
    try {
      final int length = _recordStop(_of(handle), message, 511);
      if (length >= 0) return (length, null);
      final int end = message.asTypedList(512).indexOf(0);
      final String text = utf8.decode(message.asTypedList(end < 0 ? 512 : end), allowMalformed: true);
      return (0, text.isEmpty ? 'the recording could not be finished' : text);
    } finally {
      calloc.free(message);
    }
  }
}

/// Screens and cameras behind `DVBox.camera`.
final class DVWindowsCamera implements DVCameraBackend, DVCameraSurface {
  DVWindowsCamera(
    this._native, {
    this.autoPoll = true,
    this.pollInterval = const Duration(milliseconds: 16),
  });

  final DVWindowsCaptureNative _native;
  final bool autoPoll;
  final Duration pollInterval;

  final StreamController<DVCameraEvent> _events = StreamController<DVCameraEvent>.broadcast();
  final ValueNotifier<DVVideoFrame?> _frame = ValueNotifier<DVVideoFrame?>(null);

  int _handle = 0;
  DVCameraLens? _lens;
  Timer? _timer;
  int _seen = 0;
  bool _opened = false;
  bool _failureReported = false;
  bool _disposed = false;
  int _recorder = 0;
  int _recorderWidth = 0;
  int _recorderHeight = 0;

  /// The newest picture; null before the first.
  ValueListenable<DVVideoFrame?> get frame => _frame;

  /// What the library can do on this machine, which is the same everywhere.
  static const DVCameraCapabilities probed = DVCameraCapabilities(
    lenses: <DVCameraLens>{DVCameraLens.screen, DVCameraLens.external},
    photo: true,
    video: true,
    preview: true,
    videoQualities: <DVVideoQuality>{DVVideoQuality.sd480, DVVideoQuality.hd720, DVVideoQuality.hd1080},
  );

  @override
  DVCameraCapabilities get capabilities => probed;

  @override
  Stream<DVCameraEvent> get events => _events.stream;

  void _emit(DVCameraEvent event) {
    if (!_events.isClosed) _events.add(event);
  }

  Map<String, Object?> _devicesMap() {
    try {
      final Object? decoded = jsonDecode(_native.devicesJson() ?? '{}');
      return decoded is Map<String, Object?> ? decoded : const <String, Object?>{};
    } on FormatException {
      return const <String, Object?>{};
    }
  }

  @override
  Future<List<DVCameraDevice>> devices() async {
    final Map<String, Object?> found = _devicesMap();
    final List<DVCameraDevice> list = <DVCameraDevice>[];
    final Object? monitors = found['monitors'];
    if (monitors is List) {
      int number = 0;
      for (final Object? item in monitors) {
        if (item is! Map) continue;
        number++;
        final int width = (item['width'] as num?)?.toInt() ?? 0;
        final int height = (item['height'] as num?)?.toInt() ?? 0;
        list.add(DVCameraDevice(
          id: 'screen:${item['left']},${item['top']},$width,$height',
          name: 'Display $number ($width x $height${item['primary'] == true ? ', main' : ''})',
          lens: DVCameraLens.screen,
        ));
      }
    }
    final Object? cameras = found['cameras'];
    if (cameras is List) {
      for (final Object? item in cameras) {
        if (item is! Map || item['id'] is! String) continue;
        list.add(DVCameraDevice(id: 'camera:${item['id']}', name: '${item['name'] ?? item['id']}', lens: DVCameraLens.external));
      }
    }
    return list;
  }

  static final RegExp _screenId = RegExp(r'^screen:(-?\d+),(-?\d+),(\d+),(\d+)$');

  @override
  Future<void> open(DVCameraLens lens, {String? device}) async {
    await close();
    if (_disposed) return;
    _lens = lens;
    _opened = false;
    _failureReported = false;
    _seen = 0;
    int handle;
    if (lens == DVCameraLens.screen) {
      Match? match = device == null ? null : _screenId.firstMatch(device);
      if (match == null) {
        // The main monitor.
        final Object? monitors = _devicesMap()['monitors'];
        if (monitors is List) {
          for (final Object? item in monitors) {
            if (item is Map && (item['primary'] == true || match == null)) {
              match = _screenId.firstMatch('screen:${item['left']},${item['top']},${item['width']},${item['height']}');
              if (item['primary'] == true) break;
            }
          }
        }
      }
      if (match == null) {
        _emit(const DVCameraFailed('no display was found to share'));
        return;
      }
      handle = _native.startScreen(int.parse(match.group(1)!), int.parse(match.group(2)!), int.parse(match.group(3)!),
          int.parse(match.group(4)!), 30, true);
    } else {
      final String id = device != null && device.startsWith('camera:') ? device.substring(7) : '';
      handle = _native.startCamera(id, 1280, 720);
    }
    if (handle == 0) {
      _emit(const DVCameraFailed('the Windows media library could not start the capture'));
      return;
    }
    _handle = handle;
    if (autoPoll) _timer = Timer.periodic(pollInterval, (_) => poll());
  }

  /// Collects the newest picture and the state. Called by a timer; public for
  /// tests, which have none.
  @visibleForTesting
  void poll() {
    if (_disposed || _handle == 0) return;
    final picture = _native.frameIfNewer(_handle, _seen);
    if (picture != null) {
      _seen = picture.serial;
      _frame.value = DVVideoFrame(width: picture.width, height: picture.height, rgba: picture.rgba);
      if (!_opened) {
        _opened = true;
        _emit(DVCameraOpened(_lens ?? DVCameraLens.external, width: picture.width, height: picture.height));
      }
      if (_recorder != 0 && picture.width == _recorderWidth && picture.height == _recorderHeight) {
        _native.pushRecorder(_recorder, picture.rgba);
      }
    }
    if (_failureReported) return;
    try {
      final Object? status = jsonDecode(_native.status(_handle));
      if (status is Map && status['state'] == 'failed') {
        _failureReported = true;
        final String message = '${status['error'] ?? 'the capture stopped'}';
        _emit(_opened ? const DVCameraDisconnected() : DVCameraFailed(message));
      }
    } on FormatException {
      // No status this time.
    }
  }

  @override
  Future<void> close() async {
    _timer?.cancel();
    _timer = null;
    if (_recorder != 0) await stopRecording();
    if (_handle != 0) {
      _native.freeCapture(_handle);
      _handle = 0;
      _frame.value = null;
      _emit(const DVCameraClosed());
    }
  }

  @override
  Future<void> takePhoto(String path, {DVFlashMode flash = DVFlashMode.off}) async {
    if (_handle == 0) {
      _emit(const DVCameraFailed('the camera is not open'));
      return;
    }
    final String? problem = _native.photo(_handle, path, 90);
    _emit(problem == null ? DVCameraPhotoTaken(path) : DVCameraFailed(problem));
  }

  static int _bitrate(DVVideoQuality quality) => switch (quality) {
        DVVideoQuality.sd480 => 1500000,
        DVVideoQuality.hd720 => 4000000,
        DVVideoQuality.hd1080 => 8000000,
      };

  @override
  Future<void> startRecording(String path, {DVVideoQuality quality = DVVideoQuality.hd720, bool audio = true}) async {
    final DVVideoFrame? latest = _frame.value;
    if (_handle == 0 || latest == null) {
      _emit(const DVCameraFailed('a recording starts once the picture is up'));
      return;
    }
    String? why;
    final int recorder = _native.startRecorder(path, latest.width, latest.height, 30, _bitrate(quality), (String m) => why = m);
    if (recorder == 0) {
      _emit(DVCameraFailed(why ?? 'the recorder could not start'));
      return;
    }
    _recorder = recorder;
    _recorderWidth = latest.width;
    _recorderHeight = latest.height;
    _emit(const DVCameraRecordingStarted());
  }

  @override
  Future<void> stopRecording() async {
    if (_recorder == 0) return;
    final int recorder = _recorder;
    _recorder = 0;
    final (int ms, String? problem) = _native.stopRecorder(recorder);
    _emit(problem == null ? DVCameraRecordingStopped(Duration(milliseconds: ms)) : DVCameraFailed(problem));
  }

  @override
  Future<void> setTorch(bool on) async {}

  @override
  Widget buildPreview(BuildContext context) => DVVideoFrameView(_frame);

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    await close();
    _disposed = true;
    await _events.close();
  }
}

/// The programme recorded to an MP4 file. No RTMP and no sound yet.
final class DVWindowsFrameEncoder implements DVFrameEncoder {
  DVWindowsFrameEncoder(this._native);

  final DVWindowsCaptureNative _native;
  final StreamController<String> _failures = StreamController<String>.broadcast();
  int _handle = 0;
  int _width = 0;
  int _height = 0;

  static const DVFrameEncoderCapabilities probed = DVFrameEncoderCapabilities(file: true);

  @override
  DVFrameEncoderCapabilities get capabilities => probed;

  @override
  Stream<String> get failures => _failures.stream;

  @override
  Future<void> start(DVFrameEncoderTarget target, {required int width, required int height, required int fps, required bool audio}) async {
    if (target.path == null) {
      throw const DVRecordingUnavailable('Windows cannot stream over RTMP yet; recording to a file works');
    }
    String? why;
    final int bitrate = height >= 1000 ? 8000000 : height >= 700 ? 4000000 : 1500000;
    final int handle = _native.startRecorder(target.path!, width, height, fps, bitrate, (String m) => why = m);
    if (handle == 0) throw DVRecordingUnavailable(why ?? 'the recorder could not start');
    _handle = handle;
    _width = width;
    _height = height;
  }

  @override
  void push(DVVideoFrame frame) {
    if (_handle == 0 || frame.width != _width || frame.height != _height) return;
    _native.pushRecorder(_handle, frame.rgba);
  }

  @override
  Future<Duration> stop() async {
    if (_handle == 0) return Duration.zero;
    final int handle = _handle;
    _handle = 0;
    final (int ms, String? problem) = _native.stopRecorder(handle);
    if (problem != null) _failures.add(problem);
    return Duration(milliseconds: ms);
  }

  @override
  Future<void> dispose() async {
    if (_handle != 0) await stop();
    await _failures.close();
  }
}
