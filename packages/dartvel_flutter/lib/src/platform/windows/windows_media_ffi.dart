/// Windows playback through Media Foundation, over dart:ffi.
///
/// No platform channel and no plugin. The work is in `dartvel_media_windows.dll`
/// (Rust, built from `native/windows_media` by this package's build hook):
/// Media Foundation decodes whatever Windows can play, WASAPI speaks, and a
/// thread of the library's own does both, so a slow network never stalls Dart.
/// This file is Dart's half: it queues commands, collects events and pictures on
/// a timer (a callback from a Windows thread cannot enter Dart, the same reason
/// the GStreamer player polls) and turns them into what the player controller
/// and the media box understand.
///
/// Media Foundation is part of Windows, so there is nothing to install and
/// nothing to redistribute; H.264, AAC and MP3 play on every desktop edition.
/// Windows Server and the "N" editions of Windows need the Media Feature Pack or
/// the Server-Media-Foundation feature.
library dartvel_flutter.platform.windows.media;

import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:dartvel_core/dartvel.dart' hide Platform;
import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart' show ValueListenable, ValueNotifier, visibleForTesting;
import 'package:flutter/widgets.dart' show BuildContext, Widget;

import '../../media/media_box.dart';
import '../../media/video_frame.dart';
import 'windows_capture_ffi.dart';

/// A speaker (or microphone) as Windows lists it.
final class DVAudioOutput {
  const DVAudioOutput({required this.id, required this.name, required this.isDefault});

  /// What to pass to a player to use it; stable while it stays plugged in.
  final String id;
  final String name;

  /// What Windows plays on when nothing is chosen.
  final bool isDefault;

  @override
  String toString() => 'DVAudioOutput($name${isDefault ? ', default' : ''})';
}

/// The calls into the library, as Dart sees them. The real one is
/// [DVWindowsMediaLibrary]; tests use a stand-in.
abstract interface class DVWindowsMediaNative {
  /// Whether the library loaded and does anything on this machine.
  bool get supported;

  /// The speakers (or microphones) as a JSON array, or null when it cannot say.
  String? audioDevicesJson({bool capture = false});

  /// A new player; 0 when the library could not make one.
  int newPlayer();
  void freePlayer(int player);
  void open(int player, String location, {required bool video, String? device});
  void play(int player);
  void pause(int player);
  void seek(int player, int microseconds, int generation);
  void setVolume(int player, double volume);
  void setDevice(int player, String? device);

  /// The next event as JSON, or null when there is none.
  String? nextEvent(int player);

  /// The picture, when its serial is not [seen].
  ({int serial, int width, int height, Uint8List rgba})? frameIfNewer(int player, int seen);

  /// Counters, as JSON.
  String stats(int player);
}

/// Where the library file is looked for: [DARTVEL_MEDIA_WINDOWS_DLL] when set,
/// beside the program (where the build puts it), then wherever Windows looks
/// for a DLL of that name.
List<String> dvWindowsMediaLibraryCandidates({
  required String executable,
  required Map<String, String> environment,
}) {
  final String? chosen = environment['DARTVEL_MEDIA_WINDOWS_DLL'];
  final int slash = executable.lastIndexOf(RegExp(r'[\\/]'));
  final String folder = slash < 0 ? '' : executable.substring(0, slash + 1);
  return <String>[
    if (chosen != null && chosen.isNotEmpty) chosen,
    '${folder}dartvel_media_windows.dll',
    'dartvel_media_windows.dll',
  ];
}

/// One event from the library as a player event, or null for one this version
/// does not know (a newer library under an older Dart is not an error).
DVMediaBackendEvent? dvWindowsMediaEvent(Map<String, Object?> event) {
  int number(String key) => (event[key] as num?)?.toInt() ?? 0;
  switch (event['e']) {
    case 'ready':
      return DVMediaReady(duration: Duration(milliseconds: number('duration')));
    case 'playing':
      return const DVMediaPlaying();
    case 'paused':
      return const DVMediaPaused();
    case 'buffering':
      return const DVMediaBuffering();
    case 'position':
      return DVMediaPosition(Duration(milliseconds: number('ms')), seek: number('seek'));
    case 'seeked':
      return DVMediaSeekCompleted(number('generation'), Duration(milliseconds: number('ms')));
    case 'completed':
      return const DVMediaCompleted();
    case 'failed':
      return DVMediaFailed('${event['message'] ?? 'playback failed'}');
    case 'size':
      return DVMediaVideoSize(number('width'), number('height'));
  }
  return null;
}

typedef _Handle = Pointer<Void>;

/// The real library.
final class DVWindowsMediaLibrary implements DVWindowsMediaNative {
  DVWindowsMediaLibrary._(DynamicLibrary library)
      : raw = library,
        _devices = library.lookupFunction<Int32 Function(Int32, Pointer<Uint8>, UintPtr), int Function(int, Pointer<Uint8>, int)>(
            'dvwm_audio_devices'),
        _new = library.lookupFunction<_Handle Function(), _Handle Function()>('dvwm_player_new'),
        _free = library.lookupFunction<Void Function(_Handle), void Function(_Handle)>('dvwm_player_free'),
        _open = library.lookupFunction<Int32 Function(_Handle, Pointer<Utf8>, Int32, Pointer<Utf8>),
            int Function(_Handle, Pointer<Utf8>, int, Pointer<Utf8>)>('dvwm_player_open'),
        _play = library.lookupFunction<Void Function(_Handle), void Function(_Handle)>('dvwm_player_play'),
        _pause = library.lookupFunction<Void Function(_Handle), void Function(_Handle)>('dvwm_player_pause'),
        _seek = library.lookupFunction<Void Function(_Handle, Int64, Uint64), void Function(_Handle, int, int)>(
            'dvwm_player_seek'),
        _volume = library.lookupFunction<Void Function(_Handle, Float), void Function(_Handle, double)>(
            'dvwm_player_set_volume'),
        _device = library.lookupFunction<Void Function(_Handle, Pointer<Utf8>), void Function(_Handle, Pointer<Utf8>)>(
            'dvwm_player_set_device'),
        _event = library.lookupFunction<Int32 Function(_Handle, Pointer<Uint8>, UintPtr),
            int Function(_Handle, Pointer<Uint8>, int)>('dvwm_player_next_event'),
        _serial = library.lookupFunction<Uint64 Function(_Handle), int Function(_Handle)>('dvwm_player_frame_serial'),
        _frame = library.lookupFunction<
            Int32 Function(_Handle, Uint64, Pointer<Uint8>, UintPtr, Pointer<Uint64>, Pointer<Uint32>, Pointer<Uint32>),
            int Function(_Handle, int, Pointer<Uint8>, int, Pointer<Uint64>, Pointer<Uint32>, Pointer<Uint32>)>(
          'dvwm_player_frame',
        ),
        _stats = library.lookupFunction<Int32 Function(_Handle, Pointer<Uint8>, UintPtr),
            int Function(_Handle, Pointer<Uint8>, int)>('dvwm_player_stats');

  /// The library that this process loaded, or null (with [loadError] saying why).
  static DVWindowsMediaLibrary? get instance {
    if (_tried) return _instance;
    _tried = true;
    if (!Platform.isWindows) {
      _loadError = 'not Windows';
      return null;
    }
    final List<String> tried = <String>[];
    for (final String path in dvWindowsMediaLibraryCandidates(
      executable: Platform.resolvedExecutable,
      environment: Platform.environment,
    )) {
      try {
        final DynamicLibrary library = DynamicLibrary.open(path);
        final int version = library.lookupFunction<Uint32 Function(), int Function()>('dvwm_abi_version')();
        if (version != _abiVersion) {
          tried.add('$path is version $version, this Dart needs $_abiVersion');
          continue;
        }
        _instance = DVWindowsMediaLibrary._(library);
        _loadError = null;
        return _instance;
      } on Object catch (error) {
        tried.add('$path: $error');
      }
    }
    _loadError = 'dartvel_media_windows.dll could not be loaded (${tried.join('; ')}). '
        'It is built from packages/dartvel_flutter/native/windows_media when the app is built '
        'and needs Rust (cargo) on the build machine.';
    return null;
  }

  /// The ABI this Dart speaks. Bumped with the library's.
  static const int _abiVersion = 1;

  static bool _tried = false;
  static DVWindowsMediaLibrary? _instance;
  static String? _loadError;

  /// Why the library is not there, when it is not.
  static String? get loadError {
    instance;
    return _loadError;
  }

  /// The loaded library, for the capture bindings (windows_capture_ffi.dart).
  final DynamicLibrary raw;

  final int Function(int, Pointer<Uint8>, int) _devices;
  final _Handle Function() _new;
  final void Function(_Handle) _free;
  final int Function(_Handle, Pointer<Utf8>, int, Pointer<Utf8>) _open;
  final void Function(_Handle) _play;
  final void Function(_Handle) _pause;
  final void Function(_Handle, int, int) _seek;
  final void Function(_Handle, double) _volume;
  final void Function(_Handle, Pointer<Utf8>) _device;
  final int Function(_Handle, Pointer<Uint8>, int) _event;
  final int Function(_Handle) _serial;
  final int Function(_Handle, int, Pointer<Uint8>, int, Pointer<Uint64>, Pointer<Uint32>, Pointer<Uint32>) _frame;
  final int Function(_Handle, Pointer<Uint8>, int) _stats;

  Pointer<Uint8>? _frameBuffer;
  int _frameCapacity = 0;

  @override
  bool get supported => true;

  _Handle _of(int player) => Pointer<Void>.fromAddress(player);

  /// Calls a function that fills a text buffer, growing it once when it was too small.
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
  String? audioDevicesJson({bool capture = false}) =>
      _text((Pointer<Uint8> buffer, int capacity) => _devices(capture ? 1 : 0, buffer, capacity));

  @override
  int newPlayer() => _new().address;

  @override
  void freePlayer(int player) => _free(_of(player));

  @override
  void open(int player, String location, {required bool video, String? device}) {
    final Pointer<Utf8> where = location.toNativeUtf8();
    final Pointer<Utf8> speaker = (device ?? '').toNativeUtf8();
    try {
      _open(_of(player), where, video ? 1 : 0, speaker);
    } finally {
      malloc.free(where);
      malloc.free(speaker);
    }
  }

  @override
  void play(int player) => _play(_of(player));

  @override
  void pause(int player) => _pause(_of(player));

  @override
  void seek(int player, int microseconds, int generation) => _seek(_of(player), microseconds, generation);

  @override
  void setVolume(int player, double volume) => _volume(_of(player), volume);

  @override
  void setDevice(int player, String? device) {
    final Pointer<Utf8> speaker = (device ?? '').toNativeUtf8();
    try {
      _device(_of(player), speaker);
    } finally {
      malloc.free(speaker);
    }
  }

  @override
  String? nextEvent(int player) => _text((Pointer<Uint8> buffer, int capacity) => _event(_of(player), buffer, capacity));

  @override
  ({int serial, int width, int height, Uint8List rgba})? frameIfNewer(int player, int seen) {
    if (_serial(_of(player)) == seen) return null;
    final Pointer<Uint64> serial = calloc<Uint64>();
    final Pointer<Uint32> width = calloc<Uint32>();
    final Pointer<Uint32> height = calloc<Uint32>();
    try {
      for (int attempt = 0; attempt < 2; attempt++) {
        if (_frameBuffer == null) {
          _frameCapacity = 1920 * 1080 * 4;
          _frameBuffer = malloc<Uint8>(_frameCapacity);
        }
        final int length = _frame(_of(player), seen, _frameBuffer!, _frameCapacity, serial, width, height);
        if (length == 0) return null;
        if (length < 0) {
          malloc.free(_frameBuffer!);
          _frameCapacity = -length;
          _frameBuffer = malloc<Uint8>(_frameCapacity);
          continue;
        }
        // Copied: the buffer is reused for the next picture.
        return (
          serial: serial.value,
          width: width.value,
          height: height.value,
          rgba: Uint8List.fromList(_frameBuffer!.asTypedList(length)),
        );
      }
      return null;
    } finally {
      calloc.free(serial);
      calloc.free(width);
      calloc.free(height);
    }
  }

  @override
  String stats(int player) =>
      _text((Pointer<Uint8> buffer, int capacity) => _stats(_of(player), buffer, capacity)) ?? '{}';
}

/// A Media Foundation player.
final class DVWindowsPlayer implements DVMediaPlayerBackend, DVVideoSurface {
  DVWindowsPlayer(
    this._native, {
    this.audioDevice,
    this.video = true,
    this.autoPoll = true,
    this.pollInterval = const Duration(milliseconds: 16),
    String? assetRoot,
  }) : _assetRoot = assetRoot ?? _defaultAssetRoot() {
    _handle = _native.newPlayer();
    _registry.add(this);
    if (autoPoll && _handle != 0) {
      _timer = Timer.periodic(pollInterval, (_) => poll());
    }
  }

  final DVWindowsMediaNative _native;

  /// The speaker to play on, or null for the one Windows plays on.
  String? audioDevice;

  /// False for an audio player, which is not asked for a picture.
  final bool video;
  final bool autoPoll;
  final Duration pollInterval;
  final String _assetRoot;

  late final int _handle;
  Timer? _timer;
  bool _disposed = false;
  int _seenSerial = 0;
  final StreamController<DVMediaBackendEvent> _events = StreamController<DVMediaBackendEvent>.broadcast();
  final ValueNotifier<DVVideoFrame?> _frame = ValueNotifier<DVVideoFrame?>(null);

  /// Players that are alive, so the speaker can be changed under all of them.
  static final Set<DVWindowsPlayer> _registry = <DVWindowsPlayer>{};
  static Iterable<DVWindowsPlayer> get live => List<DVWindowsPlayer>.of(_registry);

  /// The newest picture; null before the first.
  ValueListenable<DVVideoFrame?> get frame => _frame;

  static String _defaultAssetRoot() {
    final String exe = Platform.resolvedExecutable;
    final int slash = exe.lastIndexOf(RegExp(r'[\\/]'));
    return '${slash < 0 ? '' : exe.substring(0, slash)}\\data\\flutter_assets';
  }

  @override
  DVMediaBackendCapabilities get capabilities => const DVMediaBackendCapabilities(
        // Media Foundation's source reader plays progressive files and streams,
        // not HLS or DASH manifests.
        adaptiveStreaming: false,
        backgroundAudio: true,
        video: true,
      );

  @override
  Widget buildSurface(BuildContext context) => DVVideoFrameView(_frame);

  @override
  Stream<DVMediaBackendEvent> get events => _events.stream;

  void _emit(DVMediaBackendEvent event) {
    if (!_events.isClosed) _events.add(event);
  }

  void _require() {
    if (_disposed) throw StateError('This Windows player is disposed.');
  }

  String _location(DVMediaSource source) => switch (source.kind) {
        DVMediaSourceKind.file => source.reference,
        DVMediaSourceKind.url => source.reference,
        DVMediaSourceKind.asset => '$_assetRoot\\${source.reference.replaceAll('/', '\\')}',
      };

  @override
  Future<void> open(DVMediaSource source, {Object? license}) async {
    _require();
    if (license != null) {
      _emit(const DVMediaFailed('the Windows player has no content-protection support'));
      return;
    }
    if (_handle == 0) {
      _emit(DVMediaFailed(DVWindowsMediaLibrary.loadError ?? 'the Windows media library could not make a player'));
      return;
    }
    _native.open(_handle, _location(source), video: video, device: audioDevice);
  }

  /// Collects what the library has for Dart: pictures, then events. Called by a
  /// timer; public for tests, which have no timer.
  @visibleForTesting
  void poll() {
    if (_disposed || _handle == 0) return;
    final picture = _native.frameIfNewer(_handle, _seenSerial);
    if (picture != null) {
      _seenSerial = picture.serial;
      _frame.value = DVVideoFrame(width: picture.width, height: picture.height, rgba: picture.rgba);
    }
    for (int i = 0; i < 64; i++) {
      final String? json = _native.nextEvent(_handle);
      if (json == null) break;
      try {
        final Object? decoded = jsonDecode(json);
        if (decoded is Map<String, Object?>) {
          final DVMediaBackendEvent? event = dvWindowsMediaEvent(decoded);
          if (event != null) _emit(event);
        }
      } on FormatException {
        // A line that is not JSON is dropped; the next one is still good.
      }
    }
  }

  @override
  Future<void> play() async {
    _require();
    _native.play(_handle);
  }

  @override
  Future<void> pause() async {
    _require();
    _native.pause(_handle);
  }

  @override
  Future<void> seek(Duration position, int generation) async {
    _require();
    _native.seek(_handle, position.inMicroseconds, generation);
  }

  @override
  Future<void> setVolume(double volume) async {
    _require();
    _native.setVolume(_handle, volume);
  }

  /// Plays on another speaker from now on, without losing the place.
  void setAudioDevice(String? device) {
    _require();
    audioDevice = device;
    _native.setDevice(_handle, device);
  }

  /// Counters for diagnostics and tests, as JSON.
  String stats() => _handle == 0 ? '{}' : _native.stats(_handle);

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _registry.remove(this);
    _timer?.cancel();
    _timer = null;
    _frame.value = null;
    if (_handle != 0) _native.freePlayer(_handle);
    await _events.close();
  }
}

/// Registers the Windows player with [DVMediaBackends], and lists speakers.
abstract final class DVWindowsMedia {
  /// The speaker new players use: null is the one Windows plays on.
  static String? _chosenOutput;

  /// The speaker chosen, or null for the default.
  static String? get audioOutput => _chosenOutput;

  /// Registers the player. False when the library is not there (Rust was not
  /// available when the app was built, or this is not Windows); nothing is
  /// registered then and a media box says that no player is bound.
  static bool register({DVWindowsMediaNative? native, DVWindowsCaptureNative? captureNative}) {
    final DVWindowsMediaNative? library = native ?? DVWindowsMediaLibrary.instance;
    if (library == null || !library.supported) return false;
    DVMediaBackends.registerPlayer(
      (DVMediaSource source, DVMediaKind kind) =>
          DVWindowsPlayer(library, audioDevice: _chosenOutput, video: kind == DVMediaKind.video),
      backgroundAudioDeclared: true,
    );
    DVMediaBackends.useCache(DVDiskMediaCache(cacheDirectory()));
    final DVWindowsCaptureNative? capture = captureNative ?? DVWindowsCaptureLibrary.instance;
    if (capture != null && capture.supported) {
      DVMediaBackends.registerCamera(() => DVWindowsCamera(capture),
          capabilities: DVWindowsCamera.probed, directory: captureDirectory());
      DVMediaBackends.registerFrameEncoder(() => DVWindowsFrameEncoder(capture),
          capabilities: DVWindowsFrameEncoder.probed);
    }
    return true;
  }

  /// The speakers Windows has now, the default marked. Empty when the library
  /// is not there.
  static List<DVAudioOutput> audioOutputs() {
    final DVWindowsMediaNative? library = DVWindowsMediaLibrary.instance;
    return library == null ? const <DVAudioOutput>[] : audioOutputsFrom(library);
  }

  /// The same, from any [DVWindowsMediaNative].
  @visibleForTesting
  static List<DVAudioOutput> audioOutputsFrom(DVWindowsMediaNative library, {bool capture = false}) {
    final String? json = library.audioDevicesJson(capture: capture);
    if (json == null) return const <DVAudioOutput>[];
    try {
      final Object? decoded = jsonDecode(json);
      if (decoded is! List) return const <DVAudioOutput>[];
      return <DVAudioOutput>[
        for (final Object? item in decoded)
          if (item is Map && item['id'] is String)
            DVAudioOutput(
              id: item['id']! as String,
              name: '${item['name'] ?? item['id']}',
              isDefault: item['default'] == true,
            ),
      ];
    } on FormatException {
      return const <DVAudioOutput>[];
    }
  }

  /// Plays on the speaker [id] (from [audioOutputs]) from now on, for every
  /// player already playing and every one made after; null goes back to the
  /// default speaker.
  static void selectAudioOutput(String? id) {
    _chosenOutput = id;
    for (final DVWindowsPlayer player in DVWindowsPlayer.live) {
      player.setAudioDevice(id);
    }
  }

  /// `%LOCALAPPDATA%\<program>\captures`: photos and clips.
  static String captureDirectory({Map<String, String>? environment}) {
    final Map<String, String> env = environment ?? Platform.environment;
    final String base = (env['LOCALAPPDATA']?.isNotEmpty ?? false)
        ? env['LOCALAPPDATA']!
        : '${env['USERPROFILE'] ?? Directory.systemTemp.path}\\AppData\\Local';
    final String exe = Platform.resolvedExecutable;
    final String app = exe.substring(exe.lastIndexOf(RegExp(r'[\\/]')) + 1);
    return '$base\\$app\\captures';
  }

  /// `%LOCALAPPDATA%\<program>\dartvel-media`: the media disk cache. Under the
  /// local data folder, because everything in it can be fetched again.
  static String cacheDirectory({Map<String, String>? environment}) {
    final Map<String, String> env = environment ?? Platform.environment;
    final String base = (env['LOCALAPPDATA']?.isNotEmpty ?? false)
        ? env['LOCALAPPDATA']!
        : '${env['USERPROFILE'] ?? Directory.systemTemp.path}\\AppData\\Local';
    final String exe = Platform.resolvedExecutable;
    final String app = exe.substring(exe.lastIndexOf(RegExp(r'[\\/]')) + 1);
    return '$base\\$app\\dartvel-media';
  }
}
