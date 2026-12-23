/// What a native player, camera or media session queues, read into the
/// events the controllers in dartvel_core act on.
///
/// One shape for every target that talks JSON across the boundary -- the
/// Android Java and the Apple Swift both emit it -- so the reading is
/// written, and tested, once. Plain Dart with no JNI or FFI, so it runs in a
/// VM test.
///
/// Anything unreadable is dropped rather than thrown: these are read in a
/// poll loop, and one malformed event must not stop every player.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:dartvel_core/dartvel.dart';

Map<String, Object?>? _object(Object? value) =>
    value is Map ? value.cast<String, Object?>() : null;

List<Object?> _array(String? json) {
  if (json == null || json.isEmpty) return const <Object?>[];
  try {
    final Object? decoded = jsonDecode(json);
    return decoded is List ? decoded : const <Object?>[];
  } on FormatException {
    return const <Object?>[];
  }
}

Map<String, Object?>? _decodeObject(String json) {
  try {
    return _object(jsonDecode(json));
  } on FormatException {
    return null;
  }
}

Duration? _ms(Object? value) => value is num && value.isFinite
    ? Duration(milliseconds: value.round())
    : null;

int? _int(Object? value) =>
    value is num && value.isFinite ? value.toInt() : null;

/// One player event, or null.
DVMediaBackendEvent? dvParseMediaEvent(String json) {
  final Map<String, Object?>? event = _decodeObject(json);
  return event == null ? null : _mediaEvent(event);
}

/// A JSON array of player events. Empty for null.
List<DVMediaBackendEvent> dvParseMediaEvents(String? json) =>
    <DVMediaBackendEvent>[
      for (final Object? item in _array(json))
        if (_object(item) case final Map<String, Object?> event)
          if (_mediaEvent(event) case final DVMediaBackendEvent parsed) parsed,
    ];

DVMediaBackendEvent? _mediaEvent(Map<String, Object?> event) {
  switch (event['type']) {
    case 'ready':
      if (event['durationMs'] != null && _ms(event['durationMs']) == null)
        return null;
      return DVMediaReady(duration: _ms(event['durationMs']) ?? .zero);
    case 'playing':
      return const DVMediaPlaying();
    case 'paused':
      return const DVMediaPaused();
    case 'buffering':
      return const DVMediaBuffering();
    case 'completed':
      return const DVMediaCompleted();
    case 'position':
      final Duration? at = _ms(event['ms']);
      return at == null
          ? null
          : DVMediaPosition(at, seek: _int(event['seek']) ?? 0);
    case 'buffered':
      if (event['ranges'] case final List ranges) {
        final parsed = <DVRange>[];
        for (final Object? range in ranges) {
          if (range is! List || range.length != 2) return null;
          final start = _ms(range[0]);
          final end = _ms(range[1]);
          if (start == null || end == null || start > end) return null;
          parsed.add(DVRange(start, end));
        }
        return DVMediaBuffered(parsed);
      }
      final Duration? to = _ms(event['ms']);
      return to == null
          ? null
          : DVMediaBuffered(<DVRange>[DVRange(Duration.zero, to)]);
    case 'seekCompleted':
      final int? generation = _int(event['gen'] ?? event['seek']);
      final Duration? at = _ms(event['ms']);
      return generation == null || at == null
          ? null
          : DVMediaSeekCompleted(generation, at);
    case 'videoSize':
      final int? width = _int(event['width']);
      final int? height = _int(event['height']);
      return width == null || height == null
          ? null
          : DVMediaVideoSize(width, height);
    case 'pip':
      return DVMediaPictureInPictureChanged(event['active'] == true);
    case 'failed':
      return DVMediaFailed('${event['message'] ?? 'the player failed'}');
  }
  return null;
}

DVCameraLens? _lens(Object? name) => switch (name) {
  'back' => DVCameraLens.back,
  'front' => DVCameraLens.front,
  'external' => DVCameraLens.external,
  'screen' => DVCameraLens.screen,
  _ => null,
};

/// One camera event, or null.
DVCameraEvent? dvParseCameraEvent(String json) {
  final Map<String, Object?>? event = _decodeObject(json);
  return event == null ? null : _cameraEvent(event);
}

/// A JSON array of camera events. Empty for null.
List<DVCameraEvent> dvParseCameraEvents(String? json) => <DVCameraEvent>[
  for (final Object? item in _array(json))
    if (_object(item) case final Map<String, Object?> event)
      if (_cameraEvent(event) case final DVCameraEvent parsed) parsed,
];

DVCameraEvent? _cameraEvent(Map<String, Object?> event) {
  switch (event['type']) {
    case 'opened':
      final DVCameraLens? lens = _lens(event['lens']);
      return lens == null
          ? null
          : DVCameraOpened(
              lens,
              width: _int(event['width']),
              height: _int(event['height']),
            );
    case 'closed':
      return const DVCameraClosed();
    case 'photo':
      final Object? path = event['path'];
      return path is String ? DVCameraPhotoTaken(path) : null;
    case 'recordingStarted':
      return const DVCameraRecordingStarted();
    case 'recordingStopped':
      return DVCameraRecordingStopped(
        _ms(event['ms'] ?? event['durationMs']) ?? .zero,
      );
    case 'disconnected':
      return const DVCameraDisconnected();
    case 'failed':
      return DVCameraFailed('${event['message'] ?? 'the camera failed'}');
  }
  return null;
}

/// One lock-screen command, or null.
DVMediaCommand? dvParseMediaCommand(String json) {
  final Map<String, Object?>? command = _decodeObject(json);
  return command == null ? null : _command(command);
}

/// A JSON array of lock-screen commands. Empty for null.
List<DVMediaCommand> dvParseMediaCommands(String? json) => <DVMediaCommand>[
  for (final Object? item in _array(json))
    if (_object(item) case final Map<String, Object?> command)
      if (_command(command) case final DVMediaCommand parsed) parsed,
];

DVMediaCommand? _command(Map<String, Object?> command) {
  final Object? action = command['action'];
  for (final DVTransportAction known in DVTransportAction.values) {
    if (known.name != action) continue;
    if (known == DVTransportAction.seekTo) {
      final Duration? to = _ms(command['ms']);
      return to == null ? null : DVMediaCommand(known, position: to);
    }
    return DVMediaCommand(known);
  }
  return null;
}

/// What a device's camera report says it has. Nothing, for no report.
DVCameraCapabilities dvParseCameraCapabilities(String? json) {
  final Map<String, Object?>? report = json == null
      ? null
      : _decodeObject(json);
  if (report == null || report['error'] != null)
    return DVCameraCapabilities.none;
  final Set<DVCameraLens> lenses = <DVCameraLens>{
    for (final Object? name
        in report['lenses'] is List
            ? report['lenses'] as List
            : const <Object?>[])
      if (_lens(name) case final DVCameraLens lens) lens,
  };
  if (lenses.isEmpty) return DVCameraCapabilities.none;
  final Set<DVVideoQuality> qualities = <DVVideoQuality>{
    for (final Object? name
        in report['qualities'] is List
            ? report['qualities'] as List
            : const <Object?>[])
      for (final DVVideoQuality quality in DVVideoQuality.values)
        if (quality.name == name) quality,
  };
  final Map<String, Object?> manual =
      _object(report['manual']) ?? const <String, Object?>{};
  final (int, int)? exposure = _pair(manual['exposureNs']);
  final (int, int)? iso = _pair(manual['iso']);
  final Object? closest = manual['closestFocusMetres'];
  return DVCameraCapabilities(
    lenses: lenses,
    flash: report['flash'] == true,
    torch: report['torch'] == true,
    photo: true,
    preview: true,
    video: qualities.isNotEmpty,
    videoQualities: qualities,
    manualExposure: manual['manualExposure'] == true,
    manualSensitivity: manual['manualSensitivity'] == true,
    manualFocus: manual['manualFocus'] == true,
    whiteBalanceLock: manual['whiteBalanceLock'] == true,
    rawCapture: manual['raw'] == true,
    regionStatistics: manual['regionStatistics'] == true,
    apertures: <double>[
      if (manual['apertures'] case final List<Object?> apertures)
        for (final Object? aperture in apertures)
          if (aperture is num && aperture.isFinite) aperture.toDouble(),
    ],
    minExposureTime: exposure == null ? null : _ns(exposure.$1),
    maxExposureTime: exposure == null ? null : _ns(exposure.$2),
    minSensitivity: iso?.$1,
    maxSensitivity: iso?.$2,
    closestFocusDistance:
        closest is num && closest.isFinite && closest > 0
            ? closest.toDouble()
            : null,
  );
}

(int, int)? _pair(Object? value) => value is List &&
        value.length == 2 &&
        value[0] is num &&
        value[1] is num
    ? ((value[0] as num).toInt(), (value[1] as num).toInt())
    : null;

Duration _ns(int nanoseconds) => Duration(microseconds: nanoseconds ~/ 1000);

// --- manual control ---------------------------------------------------------

/// [settings] as the JSON the generated Java reads: `exposureNs`, `iso` (0
/// is the lowest the sensor has), `focusMetres` (0 is the closest, -1
/// infinity, since JSON has no Infinity), `lockWhiteBalance`, `aperture`.
String dvEncodeCameraManualSettings(DVCameraManualSettings settings) {
  final DVCameraFocus? focus = settings.focus;
  return jsonEncode(<String, Object?>{
    if (settings.exposureTime case final Duration time)
      'exposureNs': time.inMicroseconds * 1000,
    if (settings.sensitivity case final DVCameraSensitivity sensitivity)
      'iso': sensitivity.iso,
    if (focus != null) 'focusMetres': focus.metres.isInfinite ? -1 : focus.metres,
    'lockWhiteBalance': settings.lockWhiteBalance,
    if (settings.aperture case final double aperture) 'aperture': aperture,
  });
}

/// [request] as the JSON the generated Java reads, with the centre box cut
/// against each stream the device may read it from, as [applied] sizes them.
String dvEncodeCameraMeasureRequest(
  DVCameraMeasureRequest request,
  DVCameraAppliedSettings? applied,
) => jsonEncode(<String, Object?>{
  if (request.exposureTime case final Duration time)
    'exposureNs': time.inMicroseconds * 1000,
  'raw': request.raw.name,
  if (applied?.rawSize case (final int width, final int height))
    'rawBox': DVCameraBox.centred(width, height, request.region).toList(),
  if (applied?.processedSize case (final int width, final int height))
    'processedBox': DVCameraBox.centred(width, height, request.region).toList(),
});

/// What the device said it applied.
DVCameraAppliedSettings dvParseCameraAppliedSettings(Object? json) {
  final Map<String, Object?> settings =
      _object(json) ?? const <String, Object?>{};
  final Object? focus = settings['focusMetres'];
  final Object? aperture = settings['aperture'];
  final Object? lens = settings['lens'];
  final Object? format = settings['format'];
  return DVCameraAppliedSettings(
    exposureTime: switch (_int(settings['exposureNs'])) {
      final int ns => _ns(ns),
      null => null,
    },
    sensitivity: _int(settings['iso']),
    focusDistance: focus is num && focus.isFinite
        ? (focus < 0 ? double.infinity : focus.toDouble())
        : null,
    whiteBalanceLocked: settings['whiteBalanceLocked'] == true,
    aperture: aperture is num && aperture.isFinite ? aperture.toDouble() : null,
    lens: lens is String ? lens : null,
    format: format is String ? format : null,
    rawSize: _pair(settings['rawSize']),
    processedSize: _pair(settings['processedSize']),
  );
}

/// What the native side answers to lock, unlock and measure.
sealed class DVCameraManualReply {
  const DVCameraManualReply();
}

final class DVCameraLockedReply extends DVCameraManualReply {
  const DVCameraLockedReply(this.settings);
  final DVCameraAppliedSettings settings;
}

final class DVCameraLockFailedReply extends DVCameraManualReply {
  const DVCameraLockFailedReply(this.message);
  final String message;
}

final class DVCameraUnlockedReply extends DVCameraManualReply {
  const DVCameraUnlockedReply();
}

/// A measurement is ready; its samples are fetched by [id].
final class DVCameraMeasuredReply extends DVCameraManualReply {
  const DVCameraMeasuredReply({
    required this.id,
    required this.format,
    required this.width,
    required this.height,
    required this.cfa,
    required this.whiteLevel,
    required this.blackLevels,
    required this.exposureStart,
    required this.exposureEnd,
    required this.settings,
  });

  final int id;
  final DVCameraSampleFormat format;
  final int width;
  final int height;
  final DVCameraCfa? cfa;
  final int whiteLevel;
  final List<double> blackLevels;
  final DateTime exposureStart;
  final DateTime exposureEnd;
  final DVCameraAppliedSettings settings;

  /// The box, from [samples] as Java's signed `short[]` hands them over.
  DVCameraRegionSamples withSamples(List<int> samples) => DVCameraRegionSamples(
    format: format,
    width: width,
    height: height,
    samples: Uint16List.fromList(<int>[
      for (final int sample in samples) sample & 0xFFFF,
    ]),
    cfa: cfa,
    whiteLevel: whiteLevel,
    blackLevels: blackLevels,
    settings: settings,
    exposureStart: exposureStart,
    exposureEnd: exposureEnd,
  );
}

final class DVCameraMeasureFailedReply extends DVCameraManualReply {
  const DVCameraMeasureFailedReply(this.id, this.message);
  final int id;
  final String message;
}

/// The manual-control replies in a polled JSON array; other events are left
/// to [dvParseCameraEvents].
List<DVCameraManualReply> dvParseCameraManualReplies(String? json) =>
    <DVCameraManualReply>[
      for (final Object? item in _array(json))
        if (_object(item) case final Map<String, Object?> event)
          if (_manualReply(event) case final DVCameraManualReply parsed) parsed,
    ];

DVCameraManualReply? _manualReply(Map<String, Object?> event) {
  switch (event['type']) {
    case 'locked':
      return DVCameraLockedReply(dvParseCameraAppliedSettings(event['settings']));
    case 'lockFailed':
      return DVCameraLockFailedReply(
          '${event['message'] ?? 'the camera could not be locked'}');
    case 'unlocked':
      return const DVCameraUnlockedReply();
    case 'measureFailed':
      final int? id = _int(event['id']);
      return id == null
          ? null
          : DVCameraMeasureFailedReply(
              id, '${event['message'] ?? 'the measurement failed'}');
    case 'measured':
      final int? id = _int(event['id']);
      final int? width = _int(event['width']);
      final int? height = _int(event['height']);
      final int? start = _int(event['startUs']);
      final int? end = _int(event['endUs']);
      final DVCameraSampleFormat? format = switch (event['format']) {
        'bayer16' => DVCameraSampleFormat.bayer16,
        'yuv420' => DVCameraSampleFormat.yuv420,
        'rgba8' => DVCameraSampleFormat.rgba8,
        _ => null,
      };
      if (id == null ||
          width == null ||
          height == null ||
          start == null ||
          end == null ||
          format == null) {
        return id == null
            ? null
            : DVCameraMeasureFailedReply(id, 'the measurement was unreadable');
      }
      final Object? black = event['black'];
      return DVCameraMeasuredReply(
        id: id,
        format: format,
        width: width,
        height: height,
        cfa: switch (_int(event['cfa'])) {
          final int index => DVCameraCfa.fromIndex(index),
          null => null,
        },
        whiteLevel: _int(event['white']) ?? 255,
        blackLevels: black is List && black.length == 4 && black.every((b) => b is num)
            ? <double>[for (final Object? b in black) (b! as num).toDouble()]
            : const <double>[0, 0, 0, 0],
        exposureStart: DateTime.fromMicrosecondsSinceEpoch(start, isUtc: true),
        exposureEnd: DateTime.fromMicrosecondsSinceEpoch(end, isUtc: true),
        settings: dvParseCameraAppliedSettings(event['settings']),
      );
  }
  return null;
}

/// The session metadata and state handed to a native now-playing surface.
String dvEncodeNowPlaying(DVMediaSession session, DVNowPlayingState state) =>
    jsonEncode(<String, Object?>{
      'title': session.title,
      'artist': ?session.artist,
      'album': ?session.album,
      'artworkUrl': ?session.artworkUrl,
      'skipMs': session.skipInterval.inMilliseconds,
      'playing': state.playing,
      'positionMs': state.position.inMilliseconds,
      'durationMs': state.duration.inMilliseconds,
    });
