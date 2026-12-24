/// `DVBox.camera` in a browser: getUserMedia into a `<video>` shown as a
/// platform view, photos drawn off it onto a canvas, recordings through
/// MediaRecorder.
///
/// The web has no file paths. Photos and recordings go into
/// [DVWebCaptureStore]: the `DVFile.path` a capture hands back is a
/// `dvcapture:<n>.<ext>` key, and `DVWebCaptureStore.instance.bytesOf(path)`
/// is the bytes. They last as long as the page.
library dartvel_flutter.platform.web.camera;

import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';
import 'dart:ui_web' as ui_web;

import 'package:dartvel_core/dartvel.dart';
import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

import '../../media/media_box.dart';
import '../../media/web_media_mapping.dart';
import 'web_interop.dart';

/// Binds the browser camera.
abstract final class DVWebCamera {
  static bool _registered = false;

  /// What the page knows before opening anything. A browser does not say
  /// which cameras exist, or whether one has a torch, until it is asked for
  /// one -- and asking is the permission prompt. So both lenses are offered
  /// (`facingMode` falls back to whatever camera there is) and the torch is
  /// reported once a stream is open and its track says it has one.
  static DVCameraCapabilities get initialCapabilities => DVCameraCapabilities(
        lenses: <DVCameraLens>{
          DVCameraLens.back,
          DVCameraLens.front,
          if (screenAvailable) DVCameraLens.screen,
        },
        photo: true,
        video: recorderAvailable,
        preview: true,
        videoQualities: recorderAvailable
            ? const <DVVideoQuality>{
                DVVideoQuality.sd480,
                DVVideoQuality.hd720,
                DVVideoQuality.hd1080,
              }
            : const <DVVideoQuality>{},
      );

  static bool get recorderAvailable => globalContext.has('MediaRecorder');

  /// Whether this browser can share a screen: `getDisplayMedia`.
  static bool get screenAvailable {
    final JSObject? devices = _mediaDevices;
    return devices != null && dvJsMethod(devices, 'getDisplayMedia') != null;
  }

  static JSObject? get _mediaDevices {
    final JSObject? navigator = dvNavigator;
    return navigator == null ? null : dvJsObject(navigator, 'mediaDevices');
  }

  static void register() {
    if (_registered) return;
    _registered = true;
    DVMediaBackends.useCaptureFiles(DVWebCaptureStore.instance);
    DVMediaBackends.registerCamera(DVWebCameraBackend.new,
        capabilities: initialCapabilities);
  }
}

int _nextCameraView = 0;

final class DVWebCameraBackend
    implements DVCameraBackend, DVCameraSurface, DVCameraManualBackend {
  DVWebCameraBackend()
      : _video = web.document.createElement('video') as web.HTMLVideoElement,
        _viewType = 'dartvel-camera-${_nextCameraView++}' {
    _video
      ..autoplay = true
      ..muted = true;
    _video.setAttribute('playsinline', 'true');
    _video.style
      ..width = '100%'
      ..height = '100%'
      ..objectFit = 'cover';
    ui_web.platformViewRegistry.registerViewFactory(_viewType, (int _) => _video);
  }

  final web.HTMLVideoElement _video;
  final String _viewType;
  final StreamController<DVCameraEvent> _events =
      StreamController<DVCameraEvent>.broadcast();
  web.MediaStream? _stream;
  bool _torch = false;
  web.MediaRecorder? _recorder;
  final List<web.Blob> _chunks = <web.Blob>[];
  DateTime? _recordingSince;

  void _emit(DVCameraEvent event) {
    if (!_events.isClosed) _events.add(event);
  }

  @override
  DVCameraCapabilities get capabilities {
    final DVCameraCapabilities base = DVWebCamera.initialCapabilities;
    final JSObject? can = _trackCapabilities;
    final JSObject? exposure =
        can == null ? null : dvJsObject(can, 'exposureTime');
    final JSObject? iso = can == null ? null : dvJsObject(can, 'iso');
    final JSObject? focus = can == null ? null : dvJsObject(can, 'focusDistance');
    final num? closest = focus == null ? null : dvJsNum(focus, 'min');
    return DVCameraCapabilities(
      lenses: base.lenses,
      photo: base.photo,
      video: base.video,
      preview: base.preview,
      videoQualities: base.videoQualities,
      torch: _torch,
      // What MediaStreamTrack.getCapabilities() reports for the open
      // camera; nothing until one is open, as with the torch. A browser
      // never hands over RAW, so a measurement reads the processed frame.
      manualExposure: exposure != null && _modes(can, 'exposureMode').contains('manual'),
      manualSensitivity: iso != null && _modes(can, 'exposureMode').contains('manual'),
      manualFocus: focus != null && _modes(can, 'focusMode').contains('manual'),
      whiteBalanceLock: _modes(can, 'whiteBalanceMode').contains('manual'),
      regionStatistics: _stream != null,
      minExposureTime: _hundredMicros(exposure, 'min'),
      maxExposureTime: _hundredMicros(exposure, 'max'),
      minSensitivity: iso == null ? null : dvJsNum(iso, 'min')?.toInt(),
      maxSensitivity: iso == null ? null : dvJsNum(iso, 'max')?.toInt(),
      closestFocusDistance: closest != null && closest > 0 ? closest.toDouble() : null,
    );
  }

  JSObject? _trackCapabilities;

  static List<String> _modes(JSObject? capabilities, String name) {
    if (capabilities == null) return const <String>[];
    final JSAny? value = dvJsValue(capabilities, name);
    if (value == null || !value.isA<JSArray>()) return const <String>[];
    return <String>[
      for (final JSAny? mode in (value as JSArray<JSAny?>).toDart)
        if (mode != null && mode.isA<JSString>()) (mode as JSString).toDart,
    ];
  }

  /// The Image Capture spec gives exposure time in units of 100 µs.
  static Duration? _hundredMicros(JSObject? range, String end) {
    final num? value = range == null ? null : dvJsNum(range, end);
    return value == null ? null : Duration(microseconds: (value * 100).round());
  }

  @override
  Stream<DVCameraEvent> get events => _events.stream;

  web.MediaStreamTrack? get _videoTrack {
    final web.MediaStream? stream = _stream;
    if (stream == null) return null;
    final List<web.MediaStreamTrack> tracks = stream.getVideoTracks().toDart;
    return tracks.isEmpty ? null : tracks.first;
  }

  void _stopStream() {
    final web.MediaStream? stream = _stream;
    _stream = null;
    _trackCapabilities = null;
    _locked = null;
    if (stream == null) return;
    for (final web.MediaStreamTrack track in stream.getTracks().toDart) {
      track.stop();
    }
    _video.srcObject = null;
  }

  /// Cameras by `enumerateDevices`, whose labels are empty until the page
  /// has been allowed a camera once -- then named by position -- and the
  /// screen where it can be shared. A browser does not say which way a
  /// webcam faces, so each is [DVCameraLens.external].
  @override
  Future<List<DVCameraDevice>> devices() async {
    final List<DVCameraDevice> found = <DVCameraDevice>[];
    try {
      final List<web.MediaDeviceInfo> all =
          (await web.window.navigator.mediaDevices.enumerateDevices().toDart)
              .toDart;
      int number = 0;
      for (final web.MediaDeviceInfo info in all) {
        if (info.kind != 'videoinput') continue;
        number++;
        found.add(DVCameraDevice(
            id: info.deviceId,
            name: info.label.isEmpty ? 'Camera $number' : info.label,
            lens: DVCameraLens.external));
      }
    } on Object {
      // No mediaDevices (an insecure page): no cameras to list.
    }
    if (DVWebCamera.screenAvailable) {
      found.add(const DVCameraDevice(
          id: 'screen', name: 'Screen', lens: DVCameraLens.screen));
    }
    return found;
  }

  @override
  Future<void> open(DVCameraLens lens, {String? device}) async {
    _stopStream();
    try {
      final web.MediaStream stream;
      if (lens == DVCameraLens.screen) {
        // The browser's own picker chooses the screen, window or tab.
        stream = await web.window.navigator.mediaDevices
            .getDisplayMedia(web.DisplayMediaStreamOptions(video: true.toJS))
            .toDart;
      } else {
        final JSObject video = JSObject();
        if (device != null) {
          video.setProperty(
              'deviceId'.toJS, JSObject()..setProperty('exact'.toJS, device.toJS));
        } else {
          video.setProperty(
              'facingMode'.toJS,
              JSObject()
                ..setProperty('ideal'.toJS,
                    (lens == DVCameraLens.front ? 'user' : 'environment').toJS));
        }
        stream = await web.window.navigator.mediaDevices
            .getUserMedia(web.MediaStreamConstraints(video: video))
            .toDart;
      }
      _stream = stream;
      _video.srcObject = stream;
      await _video.play().toDart;
      final web.MediaStreamTrack? track = _videoTrack;
      int? width;
      int? height;
      if (track != null) {
        final JSObject settings = track.getSettings() as JSObject;
        width = dvJsNum(settings, 'width')?.toInt();
        height = dvJsNum(settings, 'height')?.toInt();
        final JSObject capabilities = dvJsMethod(track as JSObject, 'getCapabilities') == null
            ? JSObject()
            : track.getCapabilities() as JSObject;
        _torch = dvJsHas(capabilities, 'torch');
        _trackCapabilities = capabilities;
      }
      _emit(DVCameraOpened(lens, width: width, height: height));
    } on Object catch (error) {
      _emit(DVCameraFailed(dvJsReason(error)));
    }
  }

  @override
  Future<void> close() async {
    _stopStream();
    _emit(const DVCameraClosed());
  }

  @override
  Future<void> takePhoto(String path,
      {DVFlashMode flash = DVFlashMode.off}) async {
    try {
      final int width = _video.videoWidth;
      final int height = _video.videoHeight;
      if (width == 0 || height == 0) {
        throw StateError('the camera has sent no frame yet');
      }
      final web.HTMLCanvasElement canvas =
          web.document.createElement('canvas') as web.HTMLCanvasElement
            ..width = width
            ..height = height;
      (canvas.getContext('2d')! as web.CanvasRenderingContext2D)
          .drawImage(_video, 0, 0);
      final Completer<web.Blob?> encoded = Completer<web.Blob?>();
      canvas.toBlob(
          ((web.Blob? blob) => encoded.complete(blob)).toJS, 'image/jpeg', 0.92.toJS);
      final web.Blob? blob = await encoded.future;
      if (blob == null) throw StateError('the frame could not be encoded');
      DVWebCaptureStore.instance.write(path, await _bytes(blob));
      _emit(DVCameraPhotoTaken(path));
    } on Object catch (error) {
      _emit(DVCameraFailed('$error'));
    }
  }

  static Future<Uint8List> _bytes(web.Blob blob) async =>
      (await blob.arrayBuffer().toDart).toDart.asUint8List();

  String _recordingPath = '';

  @override
  Future<void> startRecording(String path,
      {DVVideoQuality quality = DVVideoQuality.hd720, bool audio = true}) async {
    final web.MediaStream? stream = _stream;
    if (stream == null) {
      _emit(const DVCameraFailed('the camera is not open'));
      return;
    }
    try {
      final List<web.MediaStreamTrack> tracks = <web.MediaStreamTrack>[
        ...stream.getVideoTracks().toDart,
      ];
      if (audio) {
        final web.MediaStream microphone = await web.window.navigator
            .mediaDevices
            .getUserMedia(web.MediaStreamConstraints(audio: true.toJS))
            .toDart;
        tracks.addAll(microphone.getAudioTracks().toDart);
      }
      final web.MediaStream recorded = web.MediaStream(tracks.toJS);
      // MP4 where the browser can write it, so the file matches the
      // request's video/mp4; WebM otherwise.
      final String type = web.MediaRecorder.isTypeSupported('video/mp4')
          ? 'video/mp4'
          : 'video/webm';
      final web.MediaRecorder recorder = web.MediaRecorder(
          recorded, web.MediaRecorderOptions(mimeType: type));
      _chunks.clear();
      _recordingPath = path;
      recorder.addEventListener(
          'dataavailable',
          ((web.BlobEvent event) {
            if (event.data.size > 0) _chunks.add(event.data);
          }).toJS);
      recorder.addEventListener(
          'stop',
          ((web.Event _) {
            unawaited(_finishRecording(recorded, audio));
          }).toJS);
      recorder.start();
      _recorder = recorder;
      _recordingSince = DateTime.now();
      _emit(const DVCameraRecordingStarted());
    } on Object catch (error) {
      _emit(DVCameraFailed(dvJsReason(error)));
    }
  }

  Future<void> _finishRecording(web.MediaStream recorded, bool audio) async {
    if (audio) {
      for (final web.MediaStreamTrack track
          in recorded.getAudioTracks().toDart) {
        track.stop();
      }
    }
    final web.Blob blob = web.Blob(_chunks.toJS);
    _chunks.clear();
    final Duration duration = DateTime.now()
        .difference(_recordingSince ?? DateTime.now());
    try {
      DVWebCaptureStore.instance.write(_recordingPath, await _bytes(blob));
      _emit(DVCameraRecordingStopped(duration));
    } on Object catch (error) {
      _emit(DVCameraFailed('$error'));
    }
  }

  @override
  Future<void> stopRecording() async {
    final web.MediaRecorder? recorder = _recorder;
    _recorder = null;
    if (recorder != null && recorder.state != 'inactive') recorder.stop();
  }

  @override
  Future<void> setTorch(bool on) async {
    final web.MediaStreamTrack? track = _videoTrack;
    if (track == null) return;
    final JSObject constraint = JSObject()
      ..setProperty('torch'.toJS, on.toJS);
    final JSObject constraints = JSObject()
      ..setProperty('advanced'.toJS, <JSObject>[constraint].toJS);
    await track
        .applyConstraints(constraints as web.MediaTrackConstraints)
        .toDart;
  }

  // --- manual control and measuring ---------------------------------------
  //
  // MediaStreamTrack.applyConstraints with the Image Capture constraints
  // (exposureMode, exposureTime, iso, focusMode, focusDistance,
  // whiteBalanceMode) where getCapabilities() reports them -- Chrome on
  // Android today -- and the box read off a canvas. No RAW: the samples are
  // the browser's processed frame, read as sRGB and linearised in Dart.

  JSObject? _locked;

  Future<void> _apply(JSObject constraint) async {
    final web.MediaStreamTrack? track = _videoTrack;
    if (track == null) throw const DVCameraUnavailable('the camera is not open');
    final JSObject constraints = JSObject()
      ..setProperty('advanced'.toJS, <JSObject>[constraint].toJS);
    await track.applyConstraints(constraints as web.MediaTrackConstraints).toDart;
  }

  JSObject _constraintFor(DVCameraManualSettings settings, {Duration? exposure}) {
    final JSObject constraint = JSObject();
    final web.MediaStreamTrack? track = _videoTrack;
    final JSObject now = track == null ? JSObject() : track.getSettings() as JSObject;
    final JSObject can = _trackCapabilities ?? JSObject();
    final Duration? time = exposure ?? settings.exposureTime;
    final DVCameraSensitivity? sensitivity = settings.sensitivity;
    if (time != null || sensitivity != null) {
      constraint.setProperty('exposureMode'.toJS, 'manual'.toJS);
      final num? currentTime = dvJsNum(now, 'exposureTime');
      final num? exposureUnits =
          time != null ? time.inMicroseconds / 100 : currentTime;
      if (exposureUnits != null) {
        constraint.setProperty('exposureTime'.toJS, _clamp(can, 'exposureTime', exposureUnits).toJS);
      }
      final num? iso = sensitivity != null ? sensitivity.iso : dvJsNum(now, 'iso');
      if (iso != null && dvJsHas(can, 'iso')) {
        constraint.setProperty('iso'.toJS, _clamp(can, 'iso', iso).toJS);
      }
    }
    final DVCameraFocus? focus = settings.focus;
    if (focus != null) {
      final JSObject? range = dvJsObject(can, 'focusDistance');
      final num closest = range == null ? 0 : dvJsNum(range, 'min') ?? 0;
      final num farthest = range == null ? focus.metres : dvJsNum(range, 'max') ?? focus.metres;
      constraint
        ..setProperty('focusMode'.toJS, 'manual'.toJS)
        ..setProperty('focusDistance'.toJS,
            (focus.metres.isInfinite ? farthest : focus.metres < closest ? closest : focus.metres).toJS);
    }
    if (settings.lockWhiteBalance) {
      constraint.setProperty('whiteBalanceMode'.toJS, 'manual'.toJS);
    }
    return constraint;
  }

  static num _clamp(JSObject capabilities, String name, num value) {
    final JSObject? range = dvJsObject(capabilities, name);
    if (range == null) return value;
    final num? low = dvJsNum(range, 'min');
    final num? high = dvJsNum(range, 'max');
    if (low != null && value < low) return low;
    if (high != null && value > high) return high;
    return value;
  }

  DVCameraAppliedSettings _applied() {
    final web.MediaStreamTrack? track = _videoTrack;
    final JSObject now = track == null ? JSObject() : track.getSettings() as JSObject;
    final num? exposure = dvJsNum(now, 'exposureTime');
    final num? iso = dvJsNum(now, 'iso');
    final num? focus = dvJsNum(now, 'focusDistance');
    final int width = _video.videoWidth;
    final int height = _video.videoHeight;
    return DVCameraAppliedSettings(
      exposureTime: exposure == null ? null : Duration(microseconds: (exposure * 100).round()),
      sensitivity: iso?.toInt(),
      focusDistance: focus?.toDouble(),
      whiteBalanceLocked: dvJsString(now, 'whiteBalanceMode') == 'manual',
      lens: track?.label,
      format: 'rgba ${width}x$height',
      processedSize: width > 0 && height > 0 ? (width, height) : null,
    );
  }

  @override
  Future<DVCameraAppliedSettings> lock(DVCameraManualSettings settings) async {
    final JSObject constraint = _constraintFor(settings);
    await _apply(constraint);
    _locked = constraint;
    return _applied();
  }

  @override
  Future<void> unlock() async {
    _locked = null;
    final JSObject can = _trackCapabilities ?? JSObject();
    final JSObject automatic = JSObject();
    for (final String mode in <String>['exposureMode', 'focusMode', 'whiteBalanceMode']) {
      if (_modes(can, mode).contains('continuous')) {
        automatic.setProperty(mode.toJS, 'continuous'.toJS);
      }
    }
    await _apply(automatic);
  }

  @override
  Future<DVCameraRegionSamples> measure(DVCameraMeasureRequest request) async {
    if (request.raw == DVCameraRawMode.required) {
      throw const DVCameraUnavailable('a browser has no RAW');
    }
    final Duration? override = request.exposureTime;
    if (override != null) {
      await _apply(_constraintFor(const DVCameraManualSettings(), exposure: override));
      // Frames already in flight were exposed the old way.
      await Future<void>.delayed(override * 3 + const Duration(milliseconds: 200));
    }
    try {
      final int width = _video.videoWidth;
      final int height = _video.videoHeight;
      if (width < 2 || height < 2) {
        throw const DVCaptureFailure('the camera has sent no frame yet');
      }
      final DVCameraBox box = DVCameraBox.centred(width, height, request.region);
      final web.HTMLCanvasElement canvas =
          web.document.createElement('canvas') as web.HTMLCanvasElement
            ..width = width
            ..height = height;
      final web.CanvasRenderingContext2D context2d =
          canvas.getContext('2d')! as web.CanvasRenderingContext2D;
      final DateTime end = DateTime.now().toUtc();
      context2d.drawImage(_video, 0, 0);
      final web.ImageData pixels =
          context2d.getImageData(box.x, box.y, box.width, box.height);
      final DVCameraAppliedSettings applied = _applied();
      return DVCameraRegionSamples(
        format: DVCameraSampleFormat.rgba8,
        width: box.width,
        height: box.height,
        samples: Uint8List.fromList(pixels.data.toDart),
        settings: applied,
        // A browser does not say when a frame was exposed: this is when it
        // was drawn, less the exposure time it reports.
        exposureStart: end.subtract(applied.exposureTime ?? Duration.zero),
        exposureEnd: end,
      );
    } finally {
      if (override != null) {
        final JSObject? locked = _locked;
        if (locked != null) {
          await _apply(locked);
        } else if (_modes(_trackCapabilities, 'exposureMode').contains('continuous')) {
          await _apply(JSObject()..setProperty('exposureMode'.toJS, 'continuous'.toJS));
        }
      }
    }
  }

  @override
  Widget buildPreview(BuildContext context) =>
      HtmlElementView(viewType: _viewType);

  @override
  Future<void> dispose() async {
    await stopRecording();
    _stopStream();
    await _events.close();
  }
}
