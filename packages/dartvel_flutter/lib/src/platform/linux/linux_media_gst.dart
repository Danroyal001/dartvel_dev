/// Linux playback and capture through GStreamer, over dart:ffi.
///
/// No platform channel and no plugin: direct calls into libgstreamer, the
/// library the eLinux embedder already builds its video player on. GStreamer's
/// bus is polled from a Dart timer rather than watched from a GLib main loop,
/// because a callback from a GStreamer streaming thread cannot enter Dart.
///
/// What is here: `playbin` for files, assets and URLs, with position,
/// duration, buffering, seeking, volume, completion and errors; and audio
/// recording into Opus/Ogg, WAV or AAC/MP4 through whichever encoders are
/// installed. What is not: frames drawn into Flutter (video decodes and its
/// audio plays under the box's poster, and the capability report says
/// `video: false`), and camera capture.
library dartvel_flutter.platform.linux.media;

import 'dart:async';
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:dartvel_core/dartvel.dart' hide Platform;
import 'package:dbus/dbus.dart' show DBusClient;
import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart' show ValueListenable, ValueNotifier;
import 'package:flutter/widgets.dart' show BuildContext, Widget;

import '../../../dartvel_flutter.dart' show DV;
import '../../media/media_box.dart';
import '../../media/video_frame.dart';
import '../../media/widget_recorder.dart';
import '../../windowing/displays.dart' show DVDisplay;
import 'gstreamer_values.dart';
import 'linux_mpris.dart';

part 'linux_gst_pipeline.dart';

typedef _PV = Pointer<Void>;

// GstState
const int _stateNull = 1;
const int _stateReady = 2;

// GstStateChangeReturn
const int _stateChangeFailure = 0;
const int _statePaused = 3;
const int _statePlaying = 4;

// GstMessageType
const int _msgEos = 1 << 0;
const int _msgError = 1 << 1;
const int _msgBuffering = 1 << 5;
const int _msgStateChanged = 1 << 6;
const int _msgDurationChanged = 1 << 18;
const int _msgAsyncDone = 1 << 21;

// GstParseFlags
const int _parseFatalErrors = 1 << 0;

const int _formatTime = 3;
const int _seekFlush = 1 << 0;
const int _seekAccurate = 1 << 1;

// GstMessage: a GstMiniObject (64 bytes on LP64), then the type, the
// timestamp and the source object. Stable across GStreamer 1.x.
const int _messageTypeOffset = 64;
const int _messageSourceOffset = 80;

// GstMapInfo: the memory, the flags, then the data pointer and its size,
// with user data and padding after -- 104 bytes on LP64.
const int _mapRead = 1 << 0;
const int _mapInfoSize = 104;
const int _mapDataOffset = 16;
const int _mapSizeOffset = 24;

/// The bin a player's video goes into when frames are drawn: converted and
/// scaled to RGBA, the newest frame kept, synced to the clock so it shows
/// when it is due rather than when it is decoded.
const String _frameSinkDescription = 'videoconvert ! videoscale ! '
    'video/x-raw,format=RGBA,pixel-aspect-ratio=1/1 ! '
    'appsink name=dvframes max-buffers=1 drop=true sync=true';

final class _Gst {
  _Gst(DynamicLibrary gst, DynamicLibrary gobject, DynamicLibrary glib)
      : initCheck = gst.lookupFunction<Int32 Function(_PV, _PV, _PV),
            int Function(_PV, _PV, _PV)>('gst_init_check'),
        factoryFind = gst.lookupFunction<_PV Function(Pointer<Utf8>),
            _PV Function(Pointer<Utf8>)>('gst_element_factory_find'),
        factoryMake = gst.lookupFunction<
            _PV Function(Pointer<Utf8>, Pointer<Utf8>),
            _PV Function(Pointer<Utf8>, Pointer<Utf8>)>(
          'gst_element_factory_make',
        ),
        parseLaunchFull = gst.lookupFunction<
            _PV Function(Pointer<Utf8>, _PV, Int32, Pointer<_PV>),
            _PV Function(Pointer<Utf8>, _PV, int, Pointer<_PV>)>(
          'gst_parse_launch_full',
        ),
        parseContextNew = gst.lookupFunction<_PV Function(), _PV Function()>(
            'gst_parse_context_new'),
        parseContextFree = gst.lookupFunction<Void Function(_PV),
            void Function(_PV)>('gst_parse_context_free'),
        parseContextMissing = gst.lookupFunction<
            Pointer<Pointer<Utf8>> Function(_PV),
            Pointer<Pointer<Utf8>> Function(_PV)>(
          'gst_parse_context_get_missing_elements',
        ),
        setState = gst.lookupFunction<Int32 Function(_PV, Int32),
            int Function(_PV, int)>('gst_element_set_state'),
        getBus = gst.lookupFunction<_PV Function(_PV), _PV Function(_PV)>(
            'gst_element_get_bus'),
        binByName = gst.lookupFunction<_PV Function(_PV, Pointer<Utf8>),
            _PV Function(_PV, Pointer<Utf8>)>('gst_bin_get_by_name'),
        pop = gst.lookupFunction<_PV Function(_PV, Uint64, Int32),
            _PV Function(_PV, int, int)>('gst_bus_timed_pop_filtered'),
        miniUnref = gst.lookupFunction<Void Function(_PV), void Function(_PV)>(
            'gst_mini_object_unref'),
        objectUnref = gst.lookupFunction<Void Function(_PV),
            void Function(_PV)>('gst_object_unref'),
        queryPosition = gst.lookupFunction<
            Int32 Function(_PV, Int32, Pointer<Int64>),
            int Function(_PV, int, Pointer<Int64>)>(
          'gst_element_query_position',
        ),
        queryDuration = gst.lookupFunction<
            Int32 Function(_PV, Int32, Pointer<Int64>),
            int Function(_PV, int, Pointer<Int64>)>(
          'gst_element_query_duration',
        ),
        seekSimple = gst.lookupFunction<Int32 Function(_PV, Int32, Int32, Int64),
            int Function(_PV, int, int, int)>('gst_element_seek_simple'),
        parseError = gst.lookupFunction<
            Void Function(_PV, Pointer<_PV>, Pointer<Pointer<Utf8>>),
            void Function(_PV, Pointer<_PV>, Pointer<Pointer<Utf8>>)>(
          'gst_message_parse_error',
        ),
        parseBuffering = gst.lookupFunction<Void Function(_PV, Pointer<Int32>),
            void Function(_PV, Pointer<Int32>)>('gst_message_parse_buffering'),
        parseStateChanged = gst.lookupFunction<
            Void Function(_PV, Pointer<Int32>, Pointer<Int32>, Pointer<Int32>),
            void Function(_PV, Pointer<Int32>, Pointer<Int32>,
                Pointer<Int32>)>('gst_message_parse_state_changed'),
        sendEvent = gst.lookupFunction<Int32 Function(_PV, _PV),
            int Function(_PV, _PV)>('gst_element_send_event'),
        eventEos = gst.lookupFunction<_PV Function(), _PV Function()>(
            'gst_event_new_eos'),
        getClock = gst.lookupFunction<_PV Function(_PV), _PV Function(_PV)>(
            'gst_element_get_clock'),
        clockTime = gst.lookupFunction<Uint64 Function(_PV), int Function(_PV)>(
            'gst_clock_get_time'),
        baseTime = gst.lookupFunction<Uint64 Function(_PV), int Function(_PV)>(
            'gst_element_get_base_time'),
        setString = gobject.lookupFunction<
            Void Function(_PV, Pointer<Utf8>, VarArgs<(Pointer<Utf8>, _PV)>),
            void Function(_PV, Pointer<Utf8>, Pointer<Utf8>, _PV)>(
          'g_object_set',
        ),
        setPointer = gobject.lookupFunction<
            Void Function(_PV, Pointer<Utf8>, VarArgs<(_PV, _PV)>),
            void Function(_PV, Pointer<Utf8>, _PV, _PV)>('g_object_set'),
        setBool = gobject.lookupFunction<
            Void Function(_PV, Pointer<Utf8>, VarArgs<(Int32, _PV)>),
            void Function(_PV, Pointer<Utf8>, int, _PV)>('g_object_set'),
        getPointer = gobject.lookupFunction<
            Void Function(_PV, Pointer<Utf8>, VarArgs<(Pointer<_PV>, _PV)>),
            void Function(_PV, Pointer<Utf8>, Pointer<_PV>, _PV)>('g_object_get'),
        setDouble = gobject.lookupFunction<
            Void Function(_PV, Pointer<Utf8>, VarArgs<(Double, _PV)>),
            void Function(_PV, Pointer<Utf8>, double, _PV)>('g_object_set'),
        parseBin = gst.lookupFunction<
            _PV Function(Pointer<Utf8>, Int32, Pointer<_PV>),
            _PV Function(Pointer<Utf8>, int, Pointer<_PV>)>(
          'gst_parse_bin_from_description',
        ),
        sampleBuffer = gst.lookupFunction<_PV Function(_PV), _PV Function(_PV)>(
            'gst_sample_get_buffer'),
        sampleCaps = gst.lookupFunction<_PV Function(_PV), _PV Function(_PV)>(
            'gst_sample_get_caps'),
        capsStructure = gst.lookupFunction<_PV Function(_PV, Uint32),
            _PV Function(_PV, int)>('gst_caps_get_structure'),
        structureInt = gst.lookupFunction<
            Int32 Function(_PV, Pointer<Utf8>, Pointer<Int32>),
            int Function(_PV, Pointer<Utf8>, Pointer<Int32>)>(
          'gst_structure_get_int',
        ),
        bufferMap = gst.lookupFunction<Int32 Function(_PV, _PV, Int32),
            int Function(_PV, _PV, int)>('gst_buffer_map'),
        bufferUnmap = gst.lookupFunction<Void Function(_PV, _PV),
            void Function(_PV, _PV)>('gst_buffer_unmap'),
        errorFree = glib.lookupFunction<Void Function(_PV), void Function(_PV)>(
            'g_error_free'),
        gFree = glib.lookupFunction<Void Function(_PV), void Function(_PV)>(
            'g_free'),
        strfreev = glib.lookupFunction<Void Function(Pointer<Pointer<Utf8>>),
            void Function(Pointer<Pointer<Utf8>>)>('g_strfreev');

  final int Function(_PV, _PV, _PV) initCheck;
  final _PV Function(Pointer<Utf8>) factoryFind;
  final _PV Function(Pointer<Utf8>, Pointer<Utf8>) factoryMake;
  final _PV Function(Pointer<Utf8>, _PV, int, Pointer<_PV>) parseLaunchFull;
  final _PV Function() parseContextNew;
  final void Function(_PV) parseContextFree;
  final Pointer<Pointer<Utf8>> Function(_PV) parseContextMissing;
  final void Function(Pointer<Pointer<Utf8>>) strfreev;

  /// Builds [description], or throws [DVGStreamerPipelineError].
  ///
  /// Never `gst_parse_launch` with no error out-parameter: given an element
  /// that is not installed it drops the element and returns what is left --
  /// on a machine with libgstreamer and no plugins, a lone filesink with no
  /// bus, which the caller then polled for thirty seconds. Fatal errors and a
  /// parse context turn that into a refusal naming the missing elements.
  _PV launch(String description) => using((Arena arena) {
        final _PV context = parseContextNew();
        final Pointer<_PV> error = arena<_PV>()..value = nullptr;
        final _PV built = parseLaunchFull(
            description.toNativeUtf8(allocator: arena),
            context,
            _parseFatalErrors,
            error);
        final List<String> missing = <String>[];
        if (context != nullptr) {
          final Pointer<Pointer<Utf8>> names = parseContextMissing(context);
          if (names != nullptr) {
            for (int i = 0; names[i] != nullptr; i++) {
              missing.add(names[i].toDartString());
            }
            strfreev(names);
          }
          parseContextFree(context);
        }
        String? message;
        if (error.value != nullptr) {
          message = gerrorText(error.value);
          errorFree(error.value);
        }
        if (message == null && built != nullptr) return built;
        if (built != nullptr) objectUnref(built);
        throw DVGStreamerPipelineError(
          description,
          missing.isNotEmpty
              ? 'these GStreamer elements are not installed: '
                  '${missing.join(', ')}'
              : message ?? 'GStreamer could not build $description',
          missingElements: List<String>.unmodifiable(missing),
        );
      });

  /// A GError's message: a GQuark and an int, then the string.
  static String gerrorText(_PV error) =>
      (error.cast<Pointer<Utf8>>() + 1).value.toDartString();
  final int Function(_PV, int) setState;
  final _PV Function(_PV) getBus;
  final _PV Function(_PV, Pointer<Utf8>) binByName;
  final _PV Function(_PV, int, int) pop;
  final void Function(_PV) miniUnref;
  final void Function(_PV) objectUnref;
  final int Function(_PV, int, Pointer<Int64>) queryPosition;
  final int Function(_PV, int, Pointer<Int64>) queryDuration;
  final int Function(_PV, int, int, int) seekSimple;
  final void Function(_PV, Pointer<_PV>, Pointer<Pointer<Utf8>>) parseError;
  final void Function(_PV, Pointer<Int32>) parseBuffering;
  final void Function(_PV, Pointer<Int32>, Pointer<Int32>, Pointer<Int32>)
      parseStateChanged;
  final int Function(_PV, _PV) sendEvent;
  final _PV Function() eventEos;
  final _PV Function(_PV) getClock;
  final int Function(_PV) clockTime;
  final int Function(_PV) baseTime;

  /// How long a playing pipeline has been running, by its own clock. What a
  /// live recording's length is: a pipeline ending in filesink answers no
  /// position query in time.
  Duration? runningTime(_PV element) {
    final _PV clock = getClock(element);
    if (clock == nullptr) return null;
    try {
      final int now = clockTime(clock) - baseTime(element);
      return now < 0 ? null : Duration(microseconds: now ~/ 1000);
    } finally {
      objectUnref(clock);
    }
  }
  final void Function(_PV, Pointer<Utf8>, Pointer<Utf8>, _PV) setString;
  final void Function(_PV, Pointer<Utf8>, _PV, _PV) setPointer;
  final void Function(_PV, Pointer<Utf8>, int, _PV) setBool;
  final void Function(_PV, Pointer<Utf8>, double, _PV) setDouble;
  final void Function(_PV, Pointer<Utf8>, Pointer<_PV>, _PV) getPointer;

  /// The sample a sink last rendered or prerolled: what a paused video
  /// shows. Owned by the caller.
  _PV lastSample(_PV sink) => using((Arena arena) {
        final Pointer<_PV> out = arena<_PV>()..value = nullptr;
        getPointer(sink, 'last-sample'.toNativeUtf8(allocator: arena), out, nullptr);
        return out.value;
      });
  final void Function(_PV) errorFree;
  final void Function(_PV) gFree;
  final _PV Function(Pointer<Utf8>, int, Pointer<_PV>) parseBin;
  final _PV Function(_PV) sampleBuffer;
  final _PV Function(_PV) sampleCaps;
  final _PV Function(_PV, int) capsStructure;
  final int Function(_PV, Pointer<Utf8>, Pointer<Int32>) structureInt;
  final int Function(_PV, _PV, int) bufferMap;
  final void Function(_PV, _PV) bufferUnmap;

  /// [description] as a bin whose unlinked pads become its own, or throws
  /// [DVGStreamerPipelineError].
  _PV bin(String description) => using((Arena arena) {
        final Pointer<_PV> error = arena<_PV>()..value = nullptr;
        final _PV built = parseBin(
            description.toNativeUtf8(allocator: arena), 1, error);
        if (error.value != nullptr) {
          final String message = gerrorText(error.value);
          errorFree(error.value);
          if (built != nullptr) objectUnref(built);
          throw DVGStreamerPipelineError(description, message);
        }
        if (built == nullptr) {
          throw DVGStreamerPipelineError(
              description, 'GStreamer could not build $description');
        }
        return built;
      });

  /// The newest RGBA frame in [sample], copied out of GStreamer's memory.
  DVVideoFrame? frameOf(_PV sample) => using((Arena arena) {
        final _PV caps = sampleCaps(sample);
        final _PV buffer = sampleBuffer(sample);
        if (caps == nullptr || buffer == nullptr) return null;
        final _PV structure = capsStructure(caps, 0);
        final Pointer<Int32> width = arena<Int32>();
        final Pointer<Int32> height = arena<Int32>();
        if (structure == nullptr ||
            structureInt(structure, 'width'.toNativeUtf8(allocator: arena),
                    width) ==
                0 ||
            structureInt(structure, 'height'.toNativeUtf8(allocator: arena),
                    height) ==
                0) {
          return null;
        }
        final Pointer<Uint8> info = arena<Uint8>(_mapInfoSize);
        if (bufferMap(buffer, info.cast(), _mapRead) == 0) return null;
        try {
          final Pointer<Uint8> data =
              Pointer<Pointer<Uint8>>.fromAddress(info.address + _mapDataOffset)
                  .value;
          final int size =
              Pointer<Uint64>.fromAddress(info.address + _mapSizeOffset).value;
          final int expected = width.value * height.value * 4;
          // RGBA rows are whole words, so there is no stride padding; a
          // buffer of any other size is not the format the caps promised.
          if (size < expected) return null;
          return DVVideoFrame(
              width: width.value,
              height: height.value,
              rgba: Uint8List.fromList(data.asTypedList(expected)));
        } finally {
          bufferUnmap(buffer, info.cast());
        }
      });

  _PV make(String factory) => using((Arena arena) =>
      factoryMake(factory.toNativeUtf8(allocator: arena), nullptr));

  void setStringProperty(_PV object, String name, String value) =>
      using((Arena arena) => setString(
            object,
            name.toNativeUtf8(allocator: arena),
            value.toNativeUtf8(allocator: arena),
            nullptr,
          ));

  void setPointerProperty(_PV object, String name, _PV value) => using(
      (Arena arena) => setPointer(
          object, name.toNativeUtf8(allocator: arena), value, nullptr));

  void setBoolProperty(_PV object, String name, bool value) =>
      using((Arena arena) => setBool(object,
          name.toNativeUtf8(allocator: arena), value ? 1 : 0, nullptr));

  void setDoubleProperty(_PV object, String name, double value) => using(
      (Arena arena) => setDouble(
          object, name.toNativeUtf8(allocator: arena), value, nullptr));

  Duration? position(_PV element) => using((Arena arena) {
        final Pointer<Int64> out = arena<Int64>();
        return queryPosition(element, _formatTime, out) != 0 && out.value >= 0
            ? Duration(microseconds: out.value ~/ 1000)
            : null;
      });

  Duration? duration(_PV element) => using((Arena arena) {
        final Pointer<Int64> out = arena<Int64>();
        return queryDuration(element, _formatTime, out) != 0 && out.value >= 0
            ? Duration(microseconds: out.value ~/ 1000)
            : null;
      });

  String errorMessage(_PV message) => using((Arena arena) {
        final Pointer<_PV> error = arena<_PV>();
        final Pointer<Pointer<Utf8>> debug = arena<Pointer<Utf8>>();
        parseError(message, error, debug);
        final String text = error.value == nullptr
            ? 'GStreamer reported an error'
            : gerrorText(error.value);
        if (error.value != nullptr) errorFree(error.value);
        if (debug.value != nullptr) gFree(debug.value.cast());
        return text;
      });

  static int typeOf(_PV message) =>
      (message.cast<Uint32>() + _messageTypeOffset ~/ 4).value;

  static _PV sourceOf(_PV message) =>
      (message.cast<_PV>() + _messageSourceOffset ~/ 8).value;
}

/// A pipeline GStreamer could not build: an element that is not installed,
/// a description that does not parse, or one that is not a pipeline at all.
final class DVGStreamerPipelineError implements Exception {
  const DVGStreamerPipelineError(this.description, this.reason,
      {this.missingElements = const <String>[]});

  final String description;
  final String reason;

  /// The element factories GStreamer's registry does not have, as GStreamer
  /// named them. Empty when the failure is something else.
  final List<String> missingElements;

  @override
  String toString() => 'DVGStreamerPipelineError: $reason';
}

/// GStreamer, loaded once for the process.
abstract final class DVGStreamer {
  /// Why [description] cannot be built here, or null when it can. Builds and
  /// discards it; an element left in the NULL state opens no device.
  static DVGStreamerPipelineError? check(String description) {
    if (!load()) {
      return DVGStreamerPipelineError(description, 'GStreamer is not installed');
    }
    try {
      _gst!.objectUnref(_gst!.launch(description));
      return null;
    } on DVGStreamerPipelineError catch (error) {
      return error;
    }
  }

  /// The elements [description] names that are not installed, from the
  /// registry. Empty when GStreamer itself is not installed: see [load].
  static List<String> missingElements(String description) =>
      check(description)?.missingElements ?? const <String>[];

  static _Gst? _gst;
  static bool _tried = false;

  /// `gst_app_sink_try_pull_sample`, from libgstapp: null when that library
  /// (gstreamer1.0-plugins-base) is not installed, and frames are not drawn.
  static _PV Function(_PV, int)? _pullSample;

  /// `gst_app_src_push_buffer`, from libgstapp; it takes the buffer.
  static int Function(_PV, _PV)? _pushBuffer;

  /// `gst_buffer_new_wrapped`: a buffer over memory it frees with g_free.
  static _PV Function(Pointer<Uint8>, int)? _wrapBuffer;

  /// Loads and initialises GStreamer. False when it is not installed.
  static bool load() {
    if (_tried) return _gst != null;
    _tried = true;
    try {
      final _Gst gst = _Gst(
        DynamicLibrary.open('libgstreamer-1.0.so.0'),
        DynamicLibrary.open('libgobject-2.0.so.0'),
        DynamicLibrary.open('libglib-2.0.so.0'),
      );
      if (gst.initCheck(nullptr, nullptr, nullptr) == 0) return false;
      _gst = gst;
      try {
        final DynamicLibrary app = DynamicLibrary.open('libgstapp-1.0.so.0');
        _pullSample = app.lookupFunction<_PV Function(_PV, Uint64),
            _PV Function(_PV, int)>('gst_app_sink_try_pull_sample');
        _pushBuffer = app.lookupFunction<Int32 Function(_PV, _PV),
            int Function(_PV, _PV)>('gst_app_src_push_buffer');
      } on ArgumentError {
        _pullSample = null;
        _pushBuffer = null;
      }
      _wrapBuffer = DynamicLibrary.open('libgstreamer-1.0.so.0').lookupFunction<
          _PV Function(Pointer<Uint8>, Size),
          _PV Function(Pointer<Uint8>, int)>('gst_buffer_new_wrapped');
      return true;
    } on ArgumentError {
      return false;
    }
  }

  static _Gst get _api {
    if (!load()) throw StateError('GStreamer is not installed.');
    return _gst!;
  }

  /// The first of [names] that is installed and opens its device -- a
  /// microphone whose sound server is running -- or null.
  static String? firstThatOpens(List<String> names) {
    if (!load()) return null;
    for (final String name in names) {
      if (hasElement(name) && DVGStreamerPlayer._opens(_gst!, name)) return name;
    }
    return null;
  }

  /// Whether an element factory named [name] is installed.
  static bool hasElement(String name) {
    if (!load()) return false;
    return using((Arena arena) =>
        _gst!.factoryFind(name.toNativeUtf8(allocator: arena)) != nullptr);
  }

  /// Runs a `gst-launch`-style pipeline until it ends. Throws on an error,
  /// and throws [DVGStreamerPipelineError] before running when the pipeline
  /// cannot be built.
  ///
  /// [locations] maps element names in [description] to the file each reads
  /// or writes, set as properties so a path is never parsed as pipeline
  /// syntax.
  static Future<void> runToEos(
    String description, {
    Duration timeout = const Duration(seconds: 30),
    Map<String, String> locations = const <String, String>{},
  }) async {
    final _Gst gst = _api;
    final _PV pipeline = gst.launch(description);
    for (final MapEntry<String, String> entry in locations.entries) {
      final _PV element = using((Arena arena) =>
          gst.binByName(pipeline, entry.key.toNativeUtf8(allocator: arena)));
      if (element == nullptr) {
        gst.objectUnref(pipeline);
        throw DVGStreamerPipelineError(
            description, 'no element named ${entry.key}');
      }
      gst.setStringProperty(element, 'location', entry.value);
      gst.objectUnref(element);
    }
    final _PV bus = gst.getBus(pipeline);
    if (bus == nullptr) {
      // One element parses to that element, not a pipeline, and nothing
      // posts to a bus it does not have.
      gst.objectUnref(pipeline);
      throw DVGStreamerPipelineError(
          description, '$description is a single element with no bus, '
          'not a pipeline');
    }
    gst.setState(pipeline, _statePlaying);
    final DateTime end = DateTime.now().add(timeout);
    try {
      while (true) {
        final _PV message = gst.pop(bus, 0, _msgEos | _msgError);
        if (message != nullptr) {
          final int type = _Gst.typeOf(message);
          final String? error =
              type == _msgError ? gst.errorMessage(message) : null;
          gst.miniUnref(message);
          if (error != null) throw StateError(error);
          return;
        }
        if (DateTime.now().isAfter(end)) {
          throw TimeoutException('pipeline did not finish', timeout);
        }
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
    } finally {
      gst.setState(pipeline, _stateNull);
      gst.objectUnref(bus);
      gst.objectUnref(pipeline);
    }
  }
}

/// A `playbin` player.
///
/// Video is drawn into Flutter when the frame elements are installed (see
/// [drawsFrames]): decoded frames are converted to RGBA and handed to a
/// [DVVideoFrameView]. Otherwise video decodes in step with the audio under
/// the box's poster.
final class DVGStreamerPlayer implements DVMediaPlayerBackend, DVVideoSurface {
  DVGStreamerPlayer({
    this.audioSink,
    this.videoSink,
    this.pollInterval = const Duration(milliseconds: 50),
    this.frameInterval = const Duration(milliseconds: 15),
    this.audioOutputs = _audioOutputs,
    this.silentVideo = true,
  });

  /// The audio outputs tried, in order, when [audioSink] is null: the first
  /// that opens is used.
  final List<String> audioOutputs;

  /// Whether a video plays without sound when no audio output opens -- a
  /// projector computer with no sound card, a sound server not running yet
  /// -- rather than failing. False for an audio player, which would be
  /// playing into nothing.
  final bool silentVideo;

  bool _silent = false;

  /// Whether this player found no audio output that opened and plays
  /// video without sound.
  bool get silent => _silent;

  /// Whether [name] can open its device: made and taken to READY, which is
  /// where an audio sink connects to its server or card.
  static bool _opens(_Gst gst, String name) {
    final _PV element = gst.make(name);
    if (element == nullptr) return false;
    try {
      return gst.setState(element, _stateReady) != _stateChangeFailure;
    } finally {
      gst.setState(element, _stateNull);
      gst.objectUnref(element);
    }
  }

  /// The audio output element, or null for the first installed of
  /// pipewiresink, pulsesink and alsasink that opens. A pipeline description
  /// ('interaudiosink channel=in1') is built as a bin, so an application can
  /// route a player's sound into its own audio graph instead of the speakers.
  final String? audioSink;

  /// The video output element, or null to draw frames into Flutter (or,
  /// where the frame elements are not installed, fakesink). An explicit sink
  /// is used as it is and no frames are drawn.
  final String? videoSink;

  final Duration pollInterval;

  /// How often a new frame is looked for. Below a display's refresh interval,
  /// so a frame waits at most one interval before it is drawn.
  final Duration frameInterval;

  /// Whether this machine can draw video frames into Flutter: libgstapp and
  /// the elements that convert frames to RGBA are installed.
  static bool get drawsFrames =>
      DVGStreamer.load() &&
      DVGStreamer._pullSample != null &&
      <String>['appsink', 'videoconvert', 'videoscale']
          .every(DVGStreamer.hasElement);

  static const List<String> _audioOutputs = <String>[
    'pipewiresink',
    'pulsesink',
    'alsasink',
    // Not autoaudiosink: it reports itself open and fails at playback when
    // nothing behind it works, which defeats choosing one that opens.
  ];

  /// What GStreamer on this machine can do.
  static DVMediaBackendCapabilities probe() => DVMediaBackendCapabilities(
        adaptiveStreaming: (DVGStreamer.hasElement('hlsdemux') ||
                DVGStreamer.hasElement('hlsdemux2')) &&
            (DVGStreamer.hasElement('dashdemux') ||
                DVGStreamer.hasElement('dashdemux2')),
        // A desktop process keeps running in the background.
        backgroundAudio: true,
        video: drawsFrames,
      );

  final StreamController<DVMediaBackendEvent> _events =
      StreamController<DVMediaBackendEvent>.broadcast();

  _PV _playbin = nullptr;
  _PV _bus = nullptr;
  Timer? _timer;
  bool _ready = false;
  bool _released = false;
  int _completedSeek = 0;
  int? _pendingSeek;
  int _lastState = 0;

  _PV _frameSink = nullptr;
  Timer? _frameTimer;
  bool _prerollShown = false;
  final ValueNotifier<DVVideoFrame?> _frame = ValueNotifier<DVVideoFrame?>(null);

  /// The newest decoded frame; null before the first and after [dispose].
  ValueListenable<DVVideoFrame?> get frame => _frame;

  /// Whether [sink] is a pipeline description rather than an element name:
  /// 'interaudiosink channel=a' or 'volume ! pulsesink'.
  static bool _isDescription(String sink) => sink.contains(RegExp(r'[\s!]'));

  /// What of [sink] is not installed, or null when it can be built.
  static String? _sinkMissing(String sink) {
    if (!_isDescription(sink)) return DVGStreamer.hasElement(sink) ? null : sink;
    final DVGStreamerPipelineError? error = DVGStreamer.check(sink);
    if (error == null) return null;
    return error.missingElements.isNotEmpty ? error.missingElements.join(', ') : sink;
  }

  /// The elements [open] would need that are not installed: playbin, the
  /// audio output -- [audioSink], or every default when none of them is --
  /// and [videoSink] or fakesink. Empty when this machine can play.
  static List<String> missingElements({String? audioSink, String? videoSink}) {
    final String video = videoSink ?? (drawsFrames ? 'appsink' : 'fakesink');
    return <String>[
      if (!DVGStreamer.hasElement('playbin')) 'playbin',
      if (audioSink != null && _sinkMissing(audioSink) != null)
        _sinkMissing(audioSink)!
      else if (audioSink == null && !_audioOutputs.any(DVGStreamer.hasElement))
        ..._audioOutputs,
      if (!DVGStreamer.hasElement(video)) video,
    ];
  }

  /// Whether the bus is still being polled.
  bool get isPolling => _timer?.isActive ?? false;

  /// Whether the pipeline has been torn down.
  bool get isReleased => _released;

  @override
  DVMediaBackendCapabilities get capabilities {
    final DVMediaBackendCapabilities probed = probe();
    return videoSink == null
        ? probed
        : DVMediaBackendCapabilities(
            adaptiveStreaming: probed.adaptiveStreaming,
            backgroundAudio: probed.backgroundAudio,
            video: false);
  }

  @override
  Widget buildSurface(BuildContext context) => DVVideoFrameView(_frame);

  @override
  Stream<DVMediaBackendEvent> get events => _events.stream;

  void _emit(DVMediaBackendEvent event) {
    if (!_events.isClosed) _events.add(event);
  }

  @override
  Future<void> open(DVMediaSource source, {Object? license}) async {
    if (!DVGStreamer.load()) {
      _emit(const DVMediaFailed('GStreamer is not installed'));
      return;
    }
    if (license != null) {
      _emit(const DVMediaFailed(
          'the GStreamer player has no content-protection support'));
      return;
    }
    final _Gst gst = DVGStreamer._api;

    // Every element is looked up before one is made, so a missing one fails
    // the open with its name instead of leaving a half-built player polling.
    final List<String> missing = <String>[
      for (final String element in missingElements(audioSink: audioSink, videoSink: videoSink))
        // With no audio output installed a video still plays, silently.
        if (!(silentVideo && audioSink == null && _audioOutputs.contains(element))) element,
    ];
    if (missing.isNotEmpty) {
      final bool noOutput =
          audioSink == null && _audioOutputs.every(missing.contains);
      final List<String> named = <String>[
        ...missing.where((String e) => !noOutput || !_audioOutputs.contains(e)),
        if (noOutput)
          'an audio output (pipewiresink, pulsesink or alsasink)',
      ];
      _emit(DVMediaFailed(
          'these GStreamer elements are not installed: ${named.join(', ')}'));
      return;
    }
    String? opened = audioSink;
    if (opened == null) {
      for (final String candidate in audioOutputs) {
        if (DVGStreamer.hasElement(candidate) && _opens(gst, candidate)) {
          opened = candidate;
          break;
        }
      }
    }
    if (opened == null) {
      if (!silentVideo) {
        _emit(DVMediaFailed('no audio output could be opened (tried '
            '${audioOutputs.join(', ')}): is the sound server running?'));
        return;
      }
      _silent = true;
    }
    final String audioName = opened ?? 'fakesink';
    final bool frames = videoSink == null && drawsFrames;
    final String videoName = frames ? 'the frame sink' : videoSink ?? 'fakesink';

    final _PV audio;
    if (audioSink != null && _isDescription(audioSink!)) {
      try {
        audio = gst.bin(audioSink!);
      } on DVGStreamerPipelineError catch (error) {
        _emit(DVMediaFailed(error.reason));
        return;
      }
    } else {
      audio = gst.make(audioName);
    }
    _PV video = nullptr;
    if (frames) {
      try {
        video = gst.bin(_frameSinkDescription);
      } on DVGStreamerPipelineError catch (error) {
        gst.objectUnref(audio);
        _emit(DVMediaFailed(error.reason));
        return;
      }
    } else {
      video = gst.make(videoName);
    }
    final _PV playbin = gst.make('playbin');
    if (audio == nullptr || video == nullptr || playbin == nullptr) {
      for (final _PV made in <_PV>[audio, video, playbin]) {
        if (made != nullptr) gst.objectUnref(made);
      }
      _emit(DVMediaFailed('GStreamer could not create playbin, $audioName '
          'and $videoName'));
      return;
    }
    for (final (_PV sink, String name) in <(_PV, String)>[
      (audio, audioName),
      (video, videoName),
    ]) {
      // A fakesink that does not sync runs as fast as the decoder can go,
      // and a position that races to the end is not playback.
      if (name == 'fakesink') gst.setBoolProperty(sink, 'sync', true);
    }

    _playbin = playbin;
    if (frames) {
      _frameSink = using((Arena arena) =>
          gst.binByName(video, 'dvframes'.toNativeUtf8(allocator: arena)));
    }
    gst.setStringProperty(playbin, 'uri', _uriFor(source));
    gst.setPointerProperty(playbin, 'audio-sink', audio);
    gst.setPointerProperty(playbin, 'video-sink', video);
    _bus = gst.getBus(playbin);
    gst.setState(playbin, _statePaused);
    _timer = Timer.periodic(pollInterval, (_) => _poll());
    if (_frameSink != nullptr) {
      _frameTimer = Timer.periodic(frameInterval, (_) => _pullFrame());
    }
  }

  void _pullFrame() {
    if (_released || _frameSink == nullptr) return;
    DVVideoFrame? next = _pullNewestFrame(_frameSink);
    // Paused -- loaded and not yet played, or after a seek -- the pipeline
    // holds one frame as its preroll and sends no samples. Without it a
    // cued video is a black box until it plays.
    if (next == null && !_prerollShown && _lastState != _statePlaying) {
      next = _pullNewestFrame(_frameSink, preroll: true);

      if (next != null) _prerollShown = true;
    }
    if (next == null) return;
    final DVVideoFrame? previous = _frame.value;
    if (previous == null ||
        previous.width != next.width ||
        previous.height != next.height) {
      _emit(DVMediaVideoSize(next.width, next.height));
    }
    _frame.value = next;
  }

  static String _uriFor(DVMediaSource source) => switch (source.kind) {
        DVMediaSourceKind.url => source.reference,
        DVMediaSourceKind.file => Uri.file(source.reference).toString(),
        // A Linux bundle keeps assets beside the executable.
        DVMediaSourceKind.asset => Uri.file(
                '${File(Platform.resolvedExecutable).parent.path}/data/'
                'flutter_assets/${source.reference}')
            .toString(),
      };

  void _poll() {
    if (_released || _playbin == nullptr) return;
    final _Gst gst = DVGStreamer._api;
    while (true) {
      final _PV message = gst.pop(_bus, 0, -1);
      if (message == nullptr) break;
      try {
        _handle(gst, message);
      } finally {
        gst.miniUnref(message);
      }
      if (_released) return;
    }
    if (_ready && _lastState == _statePlaying) {
      final Duration? at = gst.position(_playbin);
      if (at != null) _emit(DVMediaPosition(at, seek: _completedSeek));
    }
  }

  void _handle(_Gst gst, _PV message) {
    switch (_Gst.typeOf(message)) {
      case _msgError:
        _emit(DVMediaFailed(gst.errorMessage(message)));
      case _msgEos:
        _emit(const DVMediaCompleted());
      case _msgAsyncDone:
        if (!_ready) {
          _ready = true;
          _emit(DVMediaReady(duration: gst.duration(_playbin) ?? Duration.zero));
        }
        final int? seek = _pendingSeek;
        if (seek != null) {
          _pendingSeek = null;
          _completedSeek = seek;
          _emit(DVMediaSeekCompleted(
              seek, gst.position(_playbin) ?? Duration.zero));
        }
      case _msgDurationChanged:
        final Duration? duration = gst.duration(_playbin);
        if (_ready && duration != null) {
          _emit(DVMediaReady(duration: duration));
        }
      case _msgBuffering:
        using((Arena arena) {
          final Pointer<Int32> percent = arena<Int32>();
          gst.parseBuffering(message, percent);
          if (percent.value < 100) _emit(const DVMediaBuffering());
        });
      case _msgStateChanged:
        if (_Gst.sourceOf(message) != _playbin) return;
        using((Arena arena) {
          final Pointer<Int32> old = arena<Int32>();
          final Pointer<Int32> now = arena<Int32>();
          final Pointer<Int32> pending = arena<Int32>();
          gst.parseStateChanged(message, old, now, pending);
          _lastState = now.value;
          if (now.value == _statePlaying) {
            _emit(const DVMediaPlaying());
          } else if (now.value == _statePaused &&
              old.value == _statePlaying) {
            _emit(const DVMediaPaused());
          }
        });
    }
  }

  void _require() {
    if (_released || _playbin == nullptr) {
      throw StateError('This GStreamer player is not open.');
    }
  }

  @override
  Future<void> play() async {
    _require();
    DVGStreamer._api.setState(_playbin, _statePlaying);
  }

  @override
  Future<void> pause() async {
    _require();
    DVGStreamer._api.setState(_playbin, _statePaused);
  }

  @override
  Future<void> seek(Duration position, int generation) async {
    _require();
    final _Gst gst = DVGStreamer._api;
    _pendingSeek = generation;
    // A seek while paused prerolls the frame at the new position.
    _prerollShown = false;
    final bool accepted = gst.seekSimple(_playbin, _formatTime,
            _seekFlush | _seekAccurate, position.inMicroseconds * 1000) !=
        0;
    if (!accepted) {
      // Nothing will confirm a seek GStreamer refused. Confirm where playback
      // actually is, so the controller does not wait forever or believe the
      // target.
      _pendingSeek = null;
      _completedSeek = generation;
      _emit(DVMediaSeekCompleted(
          generation, gst.position(_playbin) ?? Duration.zero));
    }
  }

  @override
  Future<void> setVolume(double volume) async {
    _require();
    DVGStreamer._api.setDoubleProperty(_playbin, 'volume', volume);
  }

  @override
  Future<void> dispose() async {
    if (_released) return;
    _released = true;
    _timer?.cancel();
    _timer = null;
    _frameTimer?.cancel();
    _frameTimer = null;
    _frame.value = null;
    if (_playbin != nullptr) {
      final _Gst gst = DVGStreamer._api;
      gst.setState(_playbin, _stateNull);
      if (_frameSink != nullptr) gst.objectUnref(_frameSink);
      _frameSink = nullptr;
      if (_bus != nullptr) gst.objectUnref(_bus);
      gst.objectUnref(_playbin);
      _bus = nullptr;
      _playbin = nullptr;
    }
    await _events.close();
  }
}

/// Audio recording through a GStreamer pipeline.
final class DVGStreamerCapture implements DVCaptureBackend {
  DVGStreamerCapture({
    this.audioSource,
    this.pollInterval = const Duration(milliseconds: 20),
  });

  /// A pipeline fragment for the microphone, or null for the first installed
  /// of pipewiresrc, pulsesrc and alsasrc that opens.
  final String? audioSource;

  final Duration pollInterval;

  static const List<String> _microphones = <String>[
    'pipewiresrc',
    'pulsesrc',
    'alsasrc',
  ];

  static String? _aacEncoder() => <String>['avenc_aac', 'voaacenc', 'fdkaacenc']
      .cast<String?>()
      .firstWhere((String? e) => DVGStreamer.hasElement(e!),
          orElse: () => null);

  /// The elements between the microphone and the file, for [format]. One
  /// list for both [probe] and [start], so a format is never reported that
  /// the pipeline built for it cannot run.
  static List<String> _chain(DVAudioFormat format) => switch (format) {
        DVAudioFormat.opus => <String>[
            'audioconvert',
            'audioresample',
            'opusenc',
            'oggmux',
          ],
        DVAudioFormat.wav => <String>['audioconvert', 'wavenc'],
        DVAudioFormat.aac => <String>[
            'audioconvert',
            'audioresample',
            _aacEncoder() ?? 'avenc_aac',
            'mp4mux',
          ],
      };

  /// What this machine can record, from the elements installed.
  static DVCaptureCapabilities probe({String? audioSource}) {
    if (!DVGStreamer.load()) return DVCaptureCapabilities.none;
    return DVCaptureCapabilities(
      // A source fragment is built and discarded, so one naming an element
      // that is not installed is reported as no microphone.
      microphone: audioSource != null
          ? DVGStreamer.check(audioSource) == null
          : _microphones.any(DVGStreamer.hasElement),
      audioFormats: <DVAudioFormat>{
        for (final DVAudioFormat format in DVAudioFormat.values)
          if (<String>[..._chain(format), 'filesink']
              .every(DVGStreamer.hasElement))
            format,
      },
    );
  }

  final StreamController<DVCaptureBackendEvent> _events =
      StreamController<DVCaptureBackendEvent>.broadcast();

  _PV _pipeline = nullptr;
  _PV _bus = nullptr;
  Timer? _timer;
  bool _started = false;
  bool _stopped = false;
  Duration _recorded = Duration.zero;
  DateTime? _eosDeadline;

  /// Whether the bus is still being polled.
  bool get isPolling => _timer?.isActive ?? false;

  @override
  DVCaptureCapabilities get capabilities =>
      probe(audioSource: audioSource);

  @override
  Stream<DVCaptureBackendEvent> get events => _events.stream;

  void _emit(DVCaptureBackendEvent event) {
    if (!_events.isClosed) _events.add(event);
  }

  @override
  Future<void> start(DVCaptureRequest request, String outputPath) async {
    if (!DVGStreamer.load()) {
      _emit(const DVCaptureFailed('GStreamer is not installed'));
      return;
    }
    if (request.kind != DVCaptureKind.audio) {
      _emit(const DVCaptureFailed(
          'video capture is not implemented for GStreamer'));
      return;
    }
    final String? source = audioSource ??
        DVGStreamer.firstThatOpens(_microphones);
    if (source == null) {
      _emit(const DVCaptureFailed('no microphone source element is installed'));
      return;
    }
    final _Gst gst = DVGStreamer._api;
    final String description =
        '$source ! ${_chain(request.audioFormat!).join(' ! ')} ! '
        'filesink name=dvsink';
    final _PV pipeline;
    try {
      pipeline = gst.launch(description);
    } on DVGStreamerPipelineError catch (error) {
      // Failed before a timer exists: nothing polls a bus that is not there.
      _emit(DVCaptureFailed(error.reason));
      return;
    }
    final _PV bus = gst.getBus(pipeline);
    final _PV sink = using((Arena arena) =>
        gst.binByName(pipeline, 'dvsink'.toNativeUtf8(allocator: arena)));
    if (bus == nullptr || sink == nullptr) {
      if (sink != nullptr) gst.objectUnref(sink);
      if (bus != nullptr) gst.objectUnref(bus);
      gst.objectUnref(pipeline);
      _emit(DVCaptureFailed('could not build the pipeline $description'));
      return;
    }
    _pipeline = pipeline;
    _bus = bus;
    // Set as a property rather than written into the description, so a path
    // is never parsed as pipeline syntax. filesink opens the reserved file
    // for writing without recreating it, which keeps its 0600 mode.
    gst.setStringProperty(sink, 'location', outputPath);
    gst.objectUnref(sink);
    gst.setState(pipeline, _statePlaying);
    _timer = Timer.periodic(pollInterval, (_) => _poll());
  }

  void _poll() {
    if (_pipeline == nullptr) return;
    final _Gst gst = DVGStreamer._api;
    while (true) {
      final _PV message = gst.pop(_bus, 0, -1);
      if (message == nullptr) break;
      try {
        switch (_Gst.typeOf(message)) {
          case _msgStateChanged:
            if (_Gst.sourceOf(message) == _pipeline && !_started) {
              using((Arena arena) {
                final Pointer<Int32> old = arena<Int32>();
                final Pointer<Int32> now = arena<Int32>();
                final Pointer<Int32> pending = arena<Int32>();
                gst.parseStateChanged(message, old, now, pending);
                if (now.value == _statePlaying) {
                  _started = true;
                  _emit(const DVCaptureStarted());
                }
              });
            }
          case _msgEos:
            _finish();
            return;
          case _msgError:
            final String error = gst.errorMessage(message);
            _teardown();
            _emit(DVCaptureFailed(error));
            return;
        }
      } finally {
        gst.miniUnref(message);
      }
    }
    if (_started && !_stopped) {
      _recorded = gst.runningTime(_pipeline) ?? _recorded;
    }
    final DateTime? deadline = _eosDeadline;
    if (deadline != null && DateTime.now().isAfter(deadline)) {
      // The muxer never finished. Close anyway: an unfinalised file is better
      // than a microphone left open.
      _finish();
    }
  }

  void _finish() {
    if (_stopped && _pipeline == nullptr) return;
    _stopped = true;
    _teardown();
    _emit(DVCaptureStopped(_recorded));
  }

  void _teardown() {
    _timer?.cancel();
    _timer = null;
    if (_pipeline == nullptr) return;
    final _Gst gst = DVGStreamer._api;
    gst.setState(_pipeline, _stateNull);
    if (_bus != nullptr) gst.objectUnref(_bus);
    gst.objectUnref(_pipeline);
    _bus = nullptr;
    _pipeline = nullptr;
  }

  @override
  Future<void> stop() async {
    if (_pipeline == nullptr || _stopped) return;
    final _Gst gst = DVGStreamer._api;
    _recorded = gst.runningTime(_pipeline) ?? _recorded;
    _stopped = true;
    // End of stream lets the muxer write its trailer; the file is playable
    // only after it arrives on the bus.
    gst.sendEvent(_pipeline, gst.eventEos());
    _eosDeadline = DateTime.now().add(const Duration(seconds: 5));
  }

  @override
  Future<void> abort() async {
    if (_pipeline == nullptr) return;
    _recorded = DVGStreamer._api.runningTime(_pipeline) ?? _recorded;
    _finish();
  }

  @override
  Future<void> dispose() async {
    _teardown();
    await _events.close();
  }
}

/// The newest frame waiting in [appsink], or null when none has arrived
/// since the last pull.
DVVideoFrame? _pullNewestFrame(_PV appsink, {bool preroll = false}) {
  final _PV sample;
  if (preroll) {
    // What the sink holds while paused: its last sample, which a prerolled
    // sink has even though it sends no new ones.
    sample = DVGStreamer._api.lastSample(appsink);
  } else {
    final _PV Function(_PV, int)? pull = DVGStreamer._pullSample;
    if (pull == null) return null;
    sample = pull(appsink, 0);
  }

  if (sample == nullptr) return null;
  final _Gst gst = DVGStreamer._api;
  try {
    return gst.frameOf(sample);
  } finally {
    gst.miniUnref(sample);
  }
}

/// Webcams, capture cards and the screen, through GStreamer.
///
/// A camera is `v4l2src`; the screen is `ximagesrc` on an X11 display.
/// Wayland has no screen here yet: its screens are shared through the
/// desktop portal, which this backend does not speak, so the screen lens is
/// not offered there rather than offered and black. The picture is split
/// with a tee: one branch is converted to RGBA for the preview, and while
/// recording a second is encoded to H.264 and muxed with the microphone into
/// MP4. Starting and stopping a recording rebuilds the pipeline, so the
/// preview pauses for a moment then; the file is finalised before
/// [DVCameraRecordingStopped] is reported.
final class DVGStreamerCamera implements DVCameraBackend, DVCameraSurface {
  DVGStreamerCamera({
    this.videoSource,
    this.screenSource,
    this.audioSource,
    this.sysfsRoot = '/sys/class/video4linux',
    Map<String, String>? environment,
    Future<List<DVDisplay>> Function()? displays,
    this.pollInterval = const Duration(milliseconds: 20),
    this.frameInterval = const Duration(milliseconds: 15),
  })  : environment = environment ?? Platform.environment,
        _displays = displays ?? _platformDisplays;

  /// The displays, for one screen source each. Where the display list is
  /// not available, the whole screen is one source.
  final Future<List<DVDisplay>> Function() _displays;

  static Future<List<DVDisplay>> _platformDisplays() async {
    try {
      return await DV.Platform.window.refreshDisplays();
    } on Object {
      return const <DVDisplay>[];
    }
  }

  /// The `ximagesrc` fragment for a `screen:x,y,width,height` device, in
  /// physical pixels, or null when [device] is not one.
  static String? screenDescriptionFor(String device) {
    final Match? match = RegExp(r'^screen:([0-9]+),([0-9]+),([0-9]+),([0-9]+)$').firstMatch(device);
    if (match == null) return null;
    final List<int> at = <int>[for (int i = 1; i <= 4; i++) int.parse(match.group(i)!)];
    if (at[2] == 0 || at[3] == 0) return null;
    return 'ximagesrc use-damage=false show-pointer=true startx=${at[0]} starty=${at[1]} '
        'endx=${at[0] + at[2] - 1} endy=${at[1] + at[3] - 1} ! video/x-raw,framerate=30/1';
  }

  /// The source fragment for a camera that is a network address, or null when
  /// [device] is not one: `rtsp://` and `rtsps://` (an IP camera), `srt://`
  /// (a stream from another computer or encoder), and `ndi:<source name>`
  /// (an NDI source, through the community GStreamer NDI plugin and the
  /// user's own NDI runtime; Dartvel does not ship NDI). Quotes in the
  /// address are escaped so credentials and spaces stay one argument.
  static String? networkSourceFor(String device) {
    String quoted(String text) => '"${text.replaceAll(r'\', r'\\').replaceAll('"', r'\"')}"';
    if (device.startsWith('rtsp://') || device.startsWith('rtsps://')) {
      // Video only, a small jitter buffer (a camera on the same network should
      // not be a second behind), and over TCP: interleaved on the RTSP
      // connection, which every camera and every router lets through.
      return 'rtspsrc location=${quoted(device)} latency=200 protocols=tcp ! '
          'application/x-rtp,media=video ! decodebin';
    }
    if (device.startsWith('srt://')) return 'srtsrc uri=${quoted(device)} ! decodebin';
    if (device.startsWith('ndi:') && device.length > 4) {
      return 'ndisrc ndi-name=${quoted(device.substring(4))} ! ndisrcdemux name=dvndi dvndi.video';
    }
    return null;
  }

  /// The elements [networkSourceFor] needs that are not installed.
  static List<String> networkElementsMissing(String device) => <String>[
        if (device.startsWith('rtsp')) ...<String>['rtspsrc', 'decodebin'],
        if (device.startsWith('srt://')) ...<String>['srtsrc', 'decodebin'],
        if (device.startsWith('ndi:')) ...<String>['ndisrc', 'ndisrcdemux'],
      ].where((String e) => !DVGStreamer.hasElement(e)).toList();

  /// A pipeline fragment that replaces every camera device, or null for
  /// `v4l2src`. For tests and for a source a device needs set up a certain
  /// way.
  final String? videoSource;

  /// A pipeline fragment for the screen, or null for `ximagesrc` on X11.
  final String? screenSource;

  /// A pipeline fragment for the microphone recorded with video, or null for
  /// the first of pipewiresrc, pulsesrc and alsasrc that opens.
  final String? audioSource;

  /// Where the kernel lists video devices.
  final String sysfsRoot;

  /// Read for `DISPLAY` and `WAYLAND_DISPLAY`.
  final Map<String, String> environment;

  final Duration pollInterval;
  final Duration frameInterval;

  static final RegExp _videoNode = RegExp(r'^/dev/video[0-9]+$');

  static const List<String> _microphones = <String>[
    'pipewiresrc',
    'pulsesrc',
    'alsasrc',
  ];

  final StreamController<DVCameraEvent> _events =
      StreamController<DVCameraEvent>.broadcast();
  final ValueNotifier<DVVideoFrame?> _frame = ValueNotifier<DVVideoFrame?>(null);

  _PV _pipeline = nullptr;
  _PV _bus = nullptr;
  _PV _frameSink = nullptr;
  Timer? _busTimer;
  Timer? _frameTimer;
  DVCameraLens? _lens;
  String? _source;
  bool _announced = false;
  bool _disposed = false;

  // Recording.
  bool _recording = false;
  bool _stopping = false;
  DateTime? _recordingSince;
  DateTime? _eosDeadline;

  /// The newest preview frame; null while closed.
  ValueListenable<DVVideoFrame?> get frame => _frame;

  @override
  Stream<DVCameraEvent> get events => _events.stream;

  void _emit(DVCameraEvent event) {
    if (!_events.isClosed) _events.add(event);
  }

  /// The capture nodes under [sysfsRoot], in device order. A camera with
  /// metadata has a second node with index 1, which is not a picture.
  List<DVCameraDevice> _scan() {
    final Directory root = Directory(sysfsRoot);
    if (!root.existsSync()) return const <DVCameraDevice>[];
    final List<(int, DVCameraDevice)> found = <(int, DVCameraDevice)>[];
    for (final FileSystemEntity entry in root.listSync()) {
      final String node = entry.uri.pathSegments
          .lastWhere((String segment) => segment.isNotEmpty);
      final Match? number = RegExp(r'^video([0-9]+)$').firstMatch(node);
      if (number == null) continue;
      final File index = File('${entry.path}/index');
      if (index.existsSync() && index.readAsStringSync().trim() != '0') continue;
      final File name = File('${entry.path}/name');
      found.add((
        int.parse(number.group(1)!),
        DVCameraDevice(
          id: '/dev/$node',
          name: name.existsSync() ? name.readAsStringSync().trim() : node,
          lens: DVCameraLens.external,
        ),
      ));
    }
    found.sort(((int, DVCameraDevice) a, (int, DVCameraDevice) b) =>
        a.$1.compareTo(b.$1));
    return <DVCameraDevice>[for (final (_, DVCameraDevice d) in found) d];
  }

  String? get _screen {
    if (screenSource != null) return screenSource;
    final bool x11 = (environment['DISPLAY'] ?? '').isNotEmpty &&
        (environment['WAYLAND_DISPLAY'] ?? '').isEmpty;
    if (!x11 || !DVGStreamer.hasElement('ximagesrc')) return null;
    return 'ximagesrc use-damage=false show-pointer=true ! '
        'video/x-raw,framerate=30/1';
  }

  bool get _cameras =>
      videoSource != null ||
      (DVGStreamer.hasElement('v4l2src') && _scan().isNotEmpty);

  @override
  DVCameraCapabilities get capabilities {
    if (!DVGStreamer.load()) return DVCameraCapabilities.none;
    final bool video = <String>['x264enc', 'h264parse', 'mp4mux']
        .every(DVGStreamer.hasElement);
    return DVCameraCapabilities(
      lenses: <DVCameraLens>{
        if (_cameras) DVCameraLens.external,
        if (_screen != null) DVCameraLens.screen,
      },
      preview: DVGStreamerPlayer.drawsFrames && DVGStreamer.hasElement('tee'),
      photo: <String>['rawvideoparse', 'jpegenc'].every(DVGStreamer.hasElement),
      video: video,
      videoQualities: video ? DVVideoQuality.values.toSet() : const <DVVideoQuality>{},
    );
  }

  @override
  Future<List<DVCameraDevice>> devices() async {
    final List<DVCameraDevice> found = <DVCameraDevice>[
      if (DVGStreamer.load() && DVGStreamer.hasElement('v4l2src')) ..._scan(),
    ];
    if (!DVGStreamer.load() || _screen == null) return found;
    final List<DVDisplay> displays = await _displays();
    // One source per display, so the operator shares the screen they mean
    // -- not the projector's, which would show the programme inside itself.
    if (screenSource == null && displays.length > 1 && displays.every((DVDisplay d) => d.hasLayout)) {
      for (final DVDisplay display in displays) {
        final double scale = display.devicePixelRatio;
        found.add(DVCameraDevice(
          id: 'screen:${(display.bounds.left * scale).round()},${(display.bounds.top * scale).round()},'
              '${(display.bounds.width * scale).round()},${(display.bounds.height * scale).round()}',
          name: 'Screen: ${display.name}${display.isPrimary ? ' (main)' : ''}',
          lens: DVCameraLens.screen,
        ));
      }
    } else {
      found.add(const DVCameraDevice(id: 'screen', name: 'Screen', lens: DVCameraLens.screen));
    }
    return found;
  }

  @override
  Widget buildPreview(BuildContext context) => DVVideoFrameView(_frame);

  @override
  Future<void> open(DVCameraLens lens, {String? device}) async {
    _teardown();
    if (!DVGStreamer.load()) {
      _emit(const DVCameraFailed('GStreamer is not installed'));
      return;
    }
    final String? source;
    if (lens == DVCameraLens.screen) {
      source = screenSource == null && device != null && device != 'screen'
          ? screenDescriptionFor(device)
          : _screen;
      if (source == null) {
        _emit(const DVCameraFailed('this display cannot be shared here '
            '(Wayland, or no ximagesrc)'));
        return;
      }
    } else if (videoSource != null) {
      source = videoSource;
    } else if (device != null && networkSourceFor(device) != null) {
      final List<String> missing = networkElementsMissing(device);
      if (missing.isNotEmpty) {
        _emit(DVCameraFailed(device.startsWith('ndi:')
            ? 'NDI needs NDI Tools or the NDI Runtime installed and the GStreamer NDI plugin (${missing.join(', ')}); Dartvel does not ship NDI'
            : 'these GStreamer elements are not installed: ${missing.join(', ')}'));
        return;
      }
      source = networkSourceFor(device);
    } else {
      if (device != null && !_videoNode.hasMatch(device)) {
        _emit(DVCameraFailed('$device is not a camera: a camera here is a '
            '/dev/videoN node'));
        return;
      }
      final String? node = device ??
          (_scan().isEmpty ? null : _scan().first.id);
      if (node == null) {
        _emit(const DVCameraFailed('no camera is connected'));
        return;
      }
      if (!File(node).existsSync()) {
        _emit(DVCameraFailed('$node is not connected'));
        return;
      }
      source = 'v4l2src device=$node';
    }
    _lens = lens;
    _source = source;
    _announced = false;
    _start(_previewDescription(source!));
  }

  static const String _previewBranch = 'dvtee. ! queue leaky=downstream '
      'max-size-buffers=2 ! videoconvert ! videoscale ! '
      'video/x-raw,format=RGBA,pixel-aspect-ratio=1/1 ! '
      'appsink name=dvframes max-buffers=1 drop=true sync=false';

  static String _previewDescription(String source) =>
      '$source ! videoconvert ! tee name=dvtee $_previewBranch';

  String? _recordingDescription(String source, DVVideoQuality quality,
      {required bool audio}) {
    final int lines = switch (quality) {
      DVVideoQuality.sd480 => 480,
      DVVideoQuality.hd720 => 720,
      DVVideoQuality.hd1080 => 1080,
    };
    final String video = 'dvtee. ! queue ! videoconvert ! videoscale ! '
        'video/x-raw,height=$lines,pixel-aspect-ratio=1/1 ! '
        'x264enc tune=zerolatency speed-preset=veryfast key-int-max=30 ! '
        'h264parse ! mp4mux name=dvmux ! filesink name=dvsink';
    String sound = '';
    if (audio) {
      final String? microphone = audioSource ??
          DVGStreamer.firstThatOpens(_microphones);
      final String? aac = <String>['avenc_aac', 'voaacenc', 'fdkaacenc']
          .cast<String?>()
          .firstWhere((String? e) => DVGStreamer.hasElement(e!),
              orElse: () => null);
      if (microphone != null && aac != null) {
        sound = ' $microphone ! audioconvert ! audioresample ! $aac ! '
            'queue ! dvmux.';
      }
    }
    return '$source ! videoconvert ! tee name=dvtee $_previewBranch $video$sound';
  }

  /// Builds and plays [description]; false when it could not be built.
  bool _start(String description, {String? output}) {
    final _Gst gst = DVGStreamer._api;
    final _PV pipeline;
    try {
      pipeline = gst.launch(description);
    } on DVGStreamerPipelineError catch (error) {
      _emit(DVCameraFailed(error.reason));
      return false;
    }
    _PV named(String name) => using((Arena arena) =>
        gst.binByName(pipeline, name.toNativeUtf8(allocator: arena)));
    if (output != null) {
      final _PV sink = named('dvsink');
      gst.setStringProperty(sink, 'location', output);
      gst.objectUnref(sink);
    }
    _pipeline = pipeline;
    _bus = gst.getBus(pipeline);
    _frameSink = named('dvframes');
    gst.setState(pipeline, _statePlaying);
    _busTimer = Timer.periodic(pollInterval, (_) => _poll());
    _frameTimer = Timer.periodic(frameInterval, (_) => _pullFrame());
    return true;
  }

  void _pullFrame() {
    if (_frameSink == nullptr) return;
    final DVVideoFrame? next = _pullNewestFrame(_frameSink);
    if (next == null) return;
    _frame.value = next;
    if (!_announced) {
      _announced = true;
      _emit(DVCameraOpened(_lens!, width: next.width, height: next.height));
    }
  }

  void _poll() {
    if (_pipeline == nullptr) return;
    final _Gst gst = DVGStreamer._api;
    while (_pipeline != nullptr) {
      final _PV message = gst.pop(_bus, 0, -1);
      if (message == nullptr) break;
      try {
        switch (_Gst.typeOf(message)) {
          case _msgError:
            final String error = gst.errorMessage(message);
            final bool wasRecording = _recording;
            _teardown();
            _emit(DVCameraFailed(error));
            if (wasRecording) _emit(const DVCameraRecordingStopped(Duration.zero));
          case _msgEos:
            if (_stopping) {
              _finishRecording();
              return;
            }
          case _msgStateChanged:
            if (_recording &&
                _recordingSince == null &&
                _Gst.sourceOf(message) == _pipeline) {
              using((Arena arena) {
                final Pointer<Int32> old = arena<Int32>();
                final Pointer<Int32> now = arena<Int32>();
                final Pointer<Int32> pending = arena<Int32>();
                gst.parseStateChanged(message, old, now, pending);
                if (now.value == _statePlaying) {
                  _recordingSince = DateTime.now();
                  _emit(const DVCameraRecordingStarted());
                }
              });
            }
        }
      } finally {
        gst.miniUnref(message);
      }
    }
    final DateTime? deadline = _eosDeadline;
    if (_stopping && deadline != null && DateTime.now().isAfter(deadline)) {
      // An encoder that never drains: stop anyway, with what was written.
      _finishRecording();
    }
  }

  void _finishRecording() {
    final DateTime? since = _recordingSince;
    final Duration length =
        since == null ? Duration.zero : DateTime.now().difference(since);
    _teardown(keepFrame: true);
    _emit(DVCameraRecordingStopped(length));
    final String? source = _source;
    if (source != null && !_disposed) _start(_previewDescription(source));
  }

  @override
  Future<void> startRecording(String path,
      {DVVideoQuality quality = DVVideoQuality.hd720, bool audio = true}) async {
    final String? source = _source;
    if (source == null || _pipeline == nullptr) {
      _emit(const DVCameraFailed('the camera is not open'));
      return;
    }
    if (_recording) return;
    final String? description =
        _recordingDescription(source, quality, audio: audio);
    if (description == null) {
      _emit(const DVCameraFailed('this machine cannot encode H.264 into MP4'));
      return;
    }
    _teardown(keepFrame: true);
    _recording = true;
    _stopping = false;
    _recordingSince = null;
    if (!_start(description, output: path)) {
      _recording = false;
      _start(_previewDescription(source));
    }
  }

  @override
  Future<void> stopRecording() async {
    if (!_recording || _stopping || _pipeline == nullptr) return;
    _stopping = true;
    _eosDeadline = DateTime.now().add(const Duration(seconds: 10));
    final _Gst gst = DVGStreamer._api;
    gst.sendEvent(_pipeline, gst.eventEos());
  }

  @override
  Future<void> takePhoto(String path, {DVFlashMode flash = DVFlashMode.off}) async {
    final DVVideoFrame? frame = _frame.value;
    if (frame == null) {
      _emit(const DVCameraFailed('the camera has sent no frame yet'));
      return;
    }
    final File raw = File('$path.rgba');
    try {
      raw.writeAsBytesSync(frame.rgba, flush: true);
      await DVGStreamer.runToEos(
        'filesrc name=dvsrc blocksize=${frame.rgba.length} ! '
        'rawvideoparse width=${frame.width} height=${frame.height} '
        'format=rgba framerate=1/1 ! videoconvert ! jpegenc ! '
        'filesink name=dvsink',
        locations: <String, String>{'dvsrc': raw.path, 'dvsink': path},
      );
      _emit(DVCameraPhotoTaken(path));
    } on Object catch (error) {
      _emit(DVCameraFailed('the photo could not be written: $error'));
    } finally {
      if (raw.existsSync()) raw.deleteSync();
    }
  }

  /// No desktop camera here has a torch GStreamer can reach.
  @override
  Future<void> setTorch(bool on) async {
    if (on) throw const DVCameraUnavailable('this camera has no torch');
  }

  void _teardown({bool keepFrame = false}) {
    _busTimer?.cancel();
    _busTimer = null;
    _frameTimer?.cancel();
    _frameTimer = null;
    if (_pipeline != nullptr) {
      final _Gst gst = DVGStreamer._api;
      gst.setState(_pipeline, _stateNull);
      if (_frameSink != nullptr) gst.objectUnref(_frameSink);
      if (_bus != nullptr) gst.objectUnref(_bus);
      gst.objectUnref(_pipeline);
    }
    _pipeline = nullptr;
    _bus = nullptr;
    _frameSink = nullptr;
    _recording = false;
    _stopping = false;
    _eosDeadline = null;
    if (!keepFrame) _frame.value = null;
  }

  @override
  Future<void> close() async {
    final bool wasRecording = _recording;
    _teardown();
    _source = null;
    _lens = null;
    if (wasRecording) _emit(const DVCameraRecordingStopped(Duration.zero));
    _emit(const DVCameraClosed());
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _teardown();
    await _events.close();
  }
}

/// Frames from Flutter into H.264: an MP4 file, or a live RTMP stream.
///
/// `appsrc` timestamps each frame as it arrives, so a frame the recorder
/// dropped leaves a frame held longer rather than the clip running fast. A
/// stream always carries an audio track -- silence when the microphone is
/// off -- because streaming services refuse a stream without one.
final class DVGStreamerFrameEncoder implements DVFrameEncoder {
  DVGStreamerFrameEncoder({
    this.audioSource,
    this.microphones = _microphones,
    this.pollInterval = const Duration(milliseconds: 20),
  });

  /// The microphones tried, in order, when [audioSource] is null; the
  /// first that opens is recorded. With none, the recording has no sound
  /// (a stream carries silence).
  final List<String> microphones;

  /// A pipeline fragment for the microphone, or null for the first installed
  /// of pipewiresrc, pulsesrc and alsasrc that opens.
  final String? audioSource;

  final Duration pollInterval;

  static const List<String> _microphones = <String>[
    'pipewiresrc',
    'pulsesrc',
    'alsasrc',
  ];

  static String? _aac() => <String>['avenc_aac', 'voaacenc', 'fdkaacenc']
      .cast<String?>()
      .firstWhere((String? e) => DVGStreamer.hasElement(e!), orElse: () => null);

  static DVFrameEncoderCapabilities probe() {
    if (!DVGStreamer.load() || DVGStreamer._pushBuffer == null) {
      return DVFrameEncoderCapabilities.none;
    }
    final bool file = <String>['appsrc', 'videoconvert', 'x264enc', 'h264parse', 'mp4mux']
        .every(DVGStreamer.hasElement);
    return DVFrameEncoderCapabilities(
      file: file,
      stream: file &&
          DVGStreamer.hasElement('flvmux') &&
          DVGStreamer.hasElement('rtmp2sink') &&
          _aac() != null,
      audio: _aac() != null && DVGStreamer.firstThatOpens(_microphones) != null,
    );
  }

  final StreamController<String> _failures = StreamController<String>.broadcast();

  _PV _pipeline = nullptr;
  _PV _bus = nullptr;
  _PV _source = nullptr;
  Timer? _timer;
  int _width = 0;
  int _height = 0;
  DateTime? _since;
  Completer<void>? _ended;

  /// Frames refused for being the wrong size.
  int dropped = 0;

  @override
  DVFrameEncoderCapabilities get capabilities => probe();

  @override
  Stream<String> get failures => _failures.stream;

  @override
  Future<void> start(DVFrameEncoderTarget target,
      {required int width, required int height, required int fps, required bool audio}) async {
    if (_pipeline != nullptr) throw StateError('This encoder is already running.');
    final DVFrameEncoderCapabilities can = probe();
    final bool stream = target.url != null;
    if (stream ? !can.stream : !can.file) {
      throw DVRecordingUnavailable(
          'GStreamer here cannot ${stream ? 'stream' : 'record'} H.264');
    }
    final int kbps = height <= 480 ? 2000 : height <= 720 ? 4000 : 6000;
    final String video =
        'appsrc name=dvsrc is-live=true do-timestamp=true format=time '
        'caps=video/x-raw,format=RGBA,width=$width,height=$height,framerate=$fps/1 ! '
        'queue ! videoconvert ! video/x-raw,format=I420 ! '
        'x264enc tune=zerolatency speed-preset=veryfast bitrate=$kbps '
        'key-int-max=${fps * 2} ! video/x-h264,profile=main ! h264parse ! '
        '${stream ? 'flvmux name=dvmux streamable=true ! rtmp2sink name=dvsink' : 'mp4mux name=dvmux ! filesink name=dvsink'}';
    final String? aac = _aac();
    String? microphone = audio
        ? audioSource ??
            DVGStreamer.firstThatOpens(microphones)
        : null;
    if (microphone == null && stream) microphone = 'audiotestsrc is-live=true wave=silence';
    final String sound = microphone != null && aac != null
        ? ' $microphone ! audioconvert ! audioresample ! $aac ! queue ! dvmux.'
        : '';
    final _Gst gst = DVGStreamer._api;
    final _PV pipeline = gst.launch('$video$sound');
    _PV named(String name) => using((Arena arena) =>
        gst.binByName(pipeline, name.toNativeUtf8(allocator: arena)));
    final _PV sink = named('dvsink');
    gst.setStringProperty(sink, 'location', stream ? target.url.toString() : target.path!);
    gst.objectUnref(sink);
    _pipeline = pipeline;
    _bus = gst.getBus(pipeline);
    _source = named('dvsrc');
    _width = width;
    _height = height;
    dropped = 0;
    gst.setState(pipeline, _statePlaying);
    _since = DateTime.now();
    _timer = Timer.periodic(pollInterval, (_) => _poll());
  }

  @override
  void push(DVVideoFrame frame) {
    if (_source == nullptr || _ended != null) return;
    if (frame.width != _width || frame.height != _height) {
      dropped++;
      return;
    }
    final int size = frame.rgba.length;
    final Pointer<Uint8> memory = malloc<Uint8>(size);
    memory.asTypedList(size).setAll(0, frame.rgba);
    // The buffer owns the memory from here and frees it with g_free, which
    // is the C allocator's free.
    final _PV buffer = DVGStreamer._wrapBuffer!(memory, size);
    DVGStreamer._pushBuffer!(_source, buffer);
  }

  void _poll() {
    if (_pipeline == nullptr) return;
    final _Gst gst = DVGStreamer._api;
    while (_pipeline != nullptr) {
      final _PV message = gst.pop(_bus, 0, _msgEos | _msgError);
      if (message == nullptr) break;
      try {
        if (_Gst.typeOf(message) == _msgError) {
          final String error = gst.errorMessage(message);
          _teardown();
          if (!_failures.isClosed) _failures.add(error);
        } else {
          _teardown();
        }
      } finally {
        gst.miniUnref(message);
      }
    }
    final Completer<void>? ended = _ended;
    if (_pipeline == nullptr && ended != null && !ended.isCompleted) ended.complete();
  }

  @override
  Future<Duration> stop() async {
    final DateTime? since = _since;
    final Duration length =
        since == null ? Duration.zero : DateTime.now().difference(since);
    if (_pipeline == nullptr) return length;
    final Completer<void> ended = _ended = Completer<void>();
    final _Gst gst = DVGStreamer._api;
    // EOS from every source, so the muxer writes the MP4's index.
    gst.sendEvent(_pipeline, gst.eventEos());
    await ended.future.timeout(const Duration(seconds: 10), onTimeout: _teardown);
    _ended = null;
    return length;
  }

  void _teardown() {
    _timer?.cancel();
    _timer = null;
    if (_pipeline != nullptr) {
      final _Gst gst = DVGStreamer._api;
      gst.setState(_pipeline, _stateNull);
      if (_source != nullptr) gst.objectUnref(_source);
      if (_bus != nullptr) gst.objectUnref(_bus);
      gst.objectUnref(_pipeline);
    }
    _pipeline = nullptr;
    _bus = nullptr;
    _source = nullptr;
    _since = null;
  }

  @override
  Future<void> dispose() async {
    _teardown();
    await _failures.close();
  }
}

/// Registers the GStreamer player and recorder with [DVMediaBackends].
abstract final class DVLinuxMedia {
  /// False when GStreamer is not installed; nothing is registered then, and a
  /// media box reports that no player is bound.
  static bool register() {
    if (!DVGStreamer.load()) return false;
    // A desktop process keeps running with its window hidden, so background
    // audio needs nothing declared.
    DVMediaBackends.registerPlayer(
        (DVMediaSource source, DVMediaKind kind) => DVGStreamerPlayer(
            audioSink: DVMediaBackends.audioRoute?.call(source, kind),
            silentVideo: kind == DVMediaKind.video),
        backgroundAudioDeclared: true);
    DVMediaBackends.useCache(DVDiskMediaCache(cacheDirectory()));
    DVMediaBackends.registerCapture(
      capabilities: DVGStreamerCapture.probe(),
      backend: DVGStreamerCapture.new,
      directory: captureDirectory(),
    );
    DVMediaBackends.registerFrameEncoder(
        () => DVGStreamerFrameEncoder(audioSource: DVMediaBackends.recordingAudioSource),
        capabilities: DVGStreamerFrameEncoder.probe());
    DVMediaBackends.registerCamera(DVGStreamerCamera.new,
        capabilities: DVGStreamerCamera().capabilities,
        directory: captureDirectory());
    registerNowPlaying();
    return true;
  }

  /// Puts every player on MPRIS, the session bus surface GNOME's and KDE's
  /// media controls, the lock screen, `playerctl` and a headset's buttons
  /// read. Nothing is claimed on the bus until something plays, and a
  /// desktop with no session bus only loses the controls.
  static void registerNowPlaying(
          {DBusClient? client, String? identity}) =>
      DVMediaBackends.registerNowPlaying(
          DVMprisNowPlaying(client: client, identity: identity));

  /// `$XDG_CACHE_HOME/<executable>/dartvel-media`: the media disk cache.
  /// Under the cache directory, because everything in it can be fetched
  /// again and a desktop cleaner may delete it.
  static String cacheDirectory({Map<String, String>? environment}) {
    final Map<String, String> env = environment ?? Platform.environment;
    final String base = env['XDG_CACHE_HOME']?.isNotEmpty ?? false
        ? env['XDG_CACHE_HOME']!
        : '${env['HOME'] ?? Directory.systemTemp.path}/.cache';
    final String app = File(Platform.resolvedExecutable).uri.pathSegments.last;
    return '$base/$app/dartvel-media';
  }

  /// `$XDG_DATA_HOME/<executable>/captures`, the per-user data directory.
  static String captureDirectory() {
    final Map<String, String> env = Platform.environment;
    final String base = env['XDG_DATA_HOME']?.isNotEmpty ?? false
        ? env['XDG_DATA_HOME']!
        : '${env['HOME'] ?? Directory.systemTemp.path}/.local/share';
    final String app = File(Platform.resolvedExecutable).uri.pathSegments.last;
    return '$base/$app/captures';
  }
}
