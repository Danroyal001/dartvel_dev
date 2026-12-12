part of 'linux_media_gst.dart';

// GstMessageType, beyond the ones the player and recorder watch.
const int _msgWarning = 1 << 2;
const int _msgElement = 1 << 15;

// GstBuffer: a GstMiniObject (64 bytes on LP64) whose `flags` word is at 16,
// then the pool, and the three timestamps. Public fields, stable across
// GStreamer 1.x; the GST_BUFFER_PTS and friends macros read the same places.
const int _bufferFlagsOffset = 16;
const int _bufferPtsOffset = 72;
const int _bufferDtsOffset = 80;
const int _bufferDurationOffset = 88;
const int _bufferFlagDeltaUnit = 1 << 13;
const int _clockTimeNone = -1; // GST_CLOCK_TIME_NONE, all bits set

/// Extra GStreamer entry points the pipeline handle needs, looked up on
/// first use.
final class _GstPipelineApi {
  _GstPipelineApi._()
      : _gst = DynamicLibrary.open('libgstreamer-1.0.so.0'),
        _glib = DynamicLibrary.open('libglib-2.0.so.0') {
    setObjectArg = _gst.lookupFunction<
        Void Function(_PV, Pointer<Utf8>, Pointer<Utf8>),
        void Function(_PV, Pointer<Utf8>, Pointer<Utf8>)>('gst_util_set_object_arg');
    staticPad = _gst.lookupFunction<_PV Function(_PV, Pointer<Utf8>),
        _PV Function(_PV, Pointer<Utf8>)>('gst_element_get_static_pad');
    padSetOffset = _gst.lookupFunction<Void Function(_PV, Int64),
        void Function(_PV, int)>('gst_pad_set_offset');
    getStructure = _gst.lookupFunction<_PV Function(_PV), _PV Function(_PV)>(
        'gst_message_get_structure');
    structureToString = _gst.lookupFunction<Pointer<Utf8> Function(_PV),
        Pointer<Utf8> Function(_PV)>('gst_structure_to_string');
    objectName = _gst.lookupFunction<Pointer<Utf8> Function(_PV),
        Pointer<Utf8> Function(_PV)>('gst_object_get_name');
    capsToString = _gst.lookupFunction<Pointer<Utf8> Function(_PV),
        Pointer<Utf8> Function(_PV)>('gst_caps_to_string');
    parseWarning = _gst.lookupFunction<
        Void Function(_PV, Pointer<_PV>, Pointer<Pointer<Utf8>>),
        void Function(_PV, Pointer<_PV>, Pointer<Pointer<Utf8>>)>(
      'gst_message_parse_warning',
    );
    final DynamicLibrary app = DynamicLibrary.open('libgstapp-1.0.so.0');
    endOfStream = app.lookupFunction<Int32 Function(_PV), int Function(_PV)>(
        'gst_app_src_end_of_stream');
  }

  static _GstPipelineApi? _instance;
  static _GstPipelineApi get instance => _instance ??= _GstPipelineApi._();

  final DynamicLibrary _gst;
  final DynamicLibrary _glib;
  late final void Function(_PV, Pointer<Utf8>, Pointer<Utf8>) setObjectArg;
  late final _PV Function(_PV, Pointer<Utf8>) staticPad;
  late final void Function(_PV, int) padSetOffset;
  late final _PV Function(_PV) getStructure;
  late final Pointer<Utf8> Function(_PV) structureToString;
  late final Pointer<Utf8> Function(_PV) objectName;
  late final Pointer<Utf8> Function(_PV) capsToString;
  late final void Function(_PV, Pointer<_PV>, Pointer<Pointer<Utf8>>) parseWarning;
  late final int Function(_PV) endOfStream;

  late final void Function(_PV) _gFree = _glib
      .lookupFunction<Void Function(_PV), void Function(_PV)>('g_free');

  /// A GLib-allocated string, copied and freed.
  String takeString(Pointer<Utf8> text) {
    if (text == nullptr) return '';
    final String copy = text.toDartString();
    _gFree(text.cast());
    return copy;
  }
}

/// A GStreamer pipeline that keeps running while the application changes,
/// reads and feeds it: the long-lived counterpart of [DVGStreamer.runToEos].
///
/// What it adds to launching a description: element properties changed while
/// it plays ([setProperty], from the string GStreamer itself parses, so
/// enums, numbers, booleans and caps all work); what its elements say
/// ([messages], including a `level` meter's readings); samples pulled from
/// an `appsink` and buffers, with timestamps, pushed into an `appsrc`; and a
/// stop that sends end-of-stream first so a muxer finishes its file.
///
/// The bus is polled from a Dart timer, as everywhere in this file: a
/// callback from a GStreamer streaming thread cannot enter Dart.
final class DVGStreamerPipeline {
  DVGStreamerPipeline._(this.description, this._pipeline, this._bus, Duration poll) {
    _timer = Timer.periodic(poll, (_) => _poll());
  }

  /// Builds [description] and starts it. Throws [DVGStreamerPipelineError]
  /// when it cannot be built, naming any element that is not installed.
  /// With [start] false it stays paused until [play].
  static DVGStreamerPipeline launch(
    String description, {
    Duration pollInterval = const Duration(milliseconds: 20),
    bool start = true,
  }) {
    final _Gst gst = DVGStreamer._api;
    final _PV pipeline = gst.launch(description);
    final _PV bus = gst.getBus(pipeline);
    if (bus == nullptr) {
      gst.objectUnref(pipeline);
      throw DVGStreamerPipelineError(
          description, '$description is a single element with no bus, not a pipeline');
    }
    final DVGStreamerPipeline built =
        DVGStreamerPipeline._(description, pipeline, bus, pollInterval);
    if (start) built.play();
    return built;
  }

  final String description;
  final _PV _pipeline;
  final _PV _bus;
  late final Timer _timer;
  final Map<String, _PV> _elements = <String, _PV>{};
  final StreamController<DVGStreamerMessage> _messages =
      StreamController<DVGStreamerMessage>.broadcast();
  Completer<void>? _ended;
  bool _released = false;

  /// What the pipeline's elements say: errors, warnings, end of stream and
  /// element messages. Closes when the pipeline is stopped.
  Stream<DVGStreamerMessage> get messages => _messages.stream;

  /// Whether the pipeline has not been torn down.
  bool get isRunning => !_released;

  void play() {
    _check();
    DVGStreamer._api.setState(_pipeline, _statePlaying);
  }

  void pause() {
    _check();
    DVGStreamer._api.setState(_pipeline, _statePaused);
  }

  /// How long the pipeline has been playing, by its own clock.
  Duration? get runningTime =>
      _released ? null : DVGStreamer._api.runningTime(_pipeline);

  void _check() {
    if (_released) throw StateError('This pipeline has been stopped.');
  }

  _PV _element(String name) {
    _check();
    final _PV? known = _elements[name];
    if (known != null) return known;
    final _PV found = using((Arena arena) => DVGStreamer._api
        .binByName(_pipeline, name.toNativeUtf8(allocator: arena)));
    if (found == nullptr) {
      throw ArgumentError.value(
          name, 'element', 'the pipeline has no element with this name');
    }
    return _elements[name] = found;
  }

  /// Whether the pipeline has an element named [name].
  bool hasElement(String name) {
    try {
      _element(name);
      return true;
    } on ArgumentError {
      return false;
    }
  }

  /// Sets [property] of the element named [element], while the pipeline
  /// runs. [value] is a number, a boolean, a string, an enum's nick or caps
  /// text, whatever GStreamer parses for that property. Throws an
  /// [ArgumentError] for an element that is not there.
  void setProperty(String element, String property, Object value) {
    final _PV target = _element(element);
    final String text = value is bool ? (value ? 'true' : 'false') : '$value';
    using((Arena arena) => _GstPipelineApi.instance.setObjectArg(
        target,
        property.toNativeUtf8(allocator: arena),
        text.toNativeUtf8(allocator: arena)));
  }

  /// Shifts the sound or picture leaving the element named [element] (its
  /// [pad], by default `src`) by [offset] against the rest of the pipeline:
  /// positive is later. How a channel is delayed to match a slower video.
  void setPadOffset(String element, Duration offset, {String pad = 'src'}) {
    final _PV target = _element(element);
    final _GstPipelineApi api = _GstPipelineApi.instance;
    final _PV found = using((Arena arena) =>
        api.staticPad(target, pad.toNativeUtf8(allocator: arena)));
    if (found == nullptr) {
      throw ArgumentError.value(pad, 'pad', '$element has no static pad with this name');
    }
    api.padSetOffset(found, offset.inMicroseconds * 1000);
    DVGStreamer._api.objectUnref(found);
  }

  /// The next sample waiting in the `appsink` named [sink], or null when
  /// there is none yet.
  DVGStreamerSample? pullSample(String sink) {
    final _PV element = _element(sink);
    final _PV Function(_PV, int)? pull = DVGStreamer._pullSample;
    if (pull == null) {
      throw const DVRecordingUnavailable('libgstapp is not installed');
    }
    final _PV sample = pull(element, 0);
    if (sample == nullptr) return null;
    final _Gst gst = DVGStreamer._api;
    try {
      final _PV buffer = gst.sampleBuffer(sample);
      if (buffer == nullptr) return null;
      final _PV caps = gst.sampleCaps(sample);
      return DVGStreamerSample(
        data: _bytesOf(gst, buffer),
        caps: caps == nullptr
            ? ''
            : _GstPipelineApi.instance
                .takeString(_GstPipelineApi.instance.capsToString(caps)),
        pts: _timeAt(buffer, _bufferPtsOffset),
        dts: _timeAt(buffer, _bufferDtsOffset),
        duration: _timeAt(buffer, _bufferDurationOffset),
        isKeyframe: (Pointer<Uint32>.fromAddress(buffer.address + _bufferFlagsOffset)
                    .value &
                _bufferFlagDeltaUnit) ==
            0,
      );
    } finally {
      gst.miniUnref(sample);
    }
  }

  static Uint8List _bytesOf(_Gst gst, _PV buffer) => using((Arena arena) {
        final Pointer<Uint8> info = arena<Uint8>(_mapInfoSize);
        if (gst.bufferMap(buffer, info.cast(), _mapRead) == 0) return Uint8List(0);
        try {
          final Pointer<Uint8> data =
              Pointer<Pointer<Uint8>>.fromAddress(info.address + _mapDataOffset).value;
          final int size =
              Pointer<Uint64>.fromAddress(info.address + _mapSizeOffset).value;
          return Uint8List.fromList(data.asTypedList(size));
        } finally {
          gst.bufferUnmap(buffer, info.cast());
        }
      });

  static Duration? _timeAt(_PV buffer, int offset) {
    final int nanoseconds =
        Pointer<Int64>.fromAddress(buffer.address + offset).value;
    return nanoseconds == _clockTimeNone
        ? null
        : Duration(microseconds: nanoseconds ~/ 1000);
  }

  static void _writeTime(_PV buffer, int offset, Duration? time) =>
      Pointer<Int64>.fromAddress(buffer.address + offset).value =
          time == null ? _clockTimeNone : time.inMicroseconds * 1000;

  /// Pushes [data] into the `appsrc` named [source], with the timestamps
  /// given (none: the element's own, when it timestamps on arrival). A
  /// buffer that is not a [keyframe] is marked as depending on an earlier
  /// one.
  void pushBuffer(
    String source,
    Uint8List data, {
    Duration? pts,
    Duration? dts,
    Duration? duration,
    bool keyframe = true,
  }) {
    final _PV element = _element(source);
    final int Function(_PV, _PV)? push = DVGStreamer._pushBuffer;
    if (push == null) {
      throw const DVRecordingUnavailable('libgstapp is not installed');
    }
    final Pointer<Uint8> memory = malloc<Uint8>(data.length);
    memory.asTypedList(data.length).setAll(0, data);
    // The buffer owns the memory from here and frees it with g_free, which
    // is the C allocator's free.
    final _PV buffer = DVGStreamer._wrapBuffer!(memory, data.length);
    _writeTime(buffer, _bufferPtsOffset, pts);
    _writeTime(buffer, _bufferDtsOffset, dts);
    _writeTime(buffer, _bufferDurationOffset, duration);
    if (!keyframe) {
      final Pointer<Uint32> flags =
          Pointer<Uint32>.fromAddress(buffer.address + _bufferFlagsOffset);
      flags.value = flags.value | _bufferFlagDeltaUnit;
    }
    push(element, buffer);
  }

  /// Tells the `appsrc` named [source] nothing more is coming.
  void endOfStream(String source) =>
      _GstPipelineApi.instance.endOfStream(_element(source));

  void _poll() {
    if (_released) return;
    final _Gst gst = DVGStreamer._api;
    final _GstPipelineApi extra = _GstPipelineApi.instance;
    while (!_released) {
      final _PV message =
          gst.pop(_bus, 0, _msgEos | _msgError | _msgWarning | _msgElement);
      if (message == nullptr) break;
      try {
        final int type = _Gst.typeOf(message);
        final _PV origin = _Gst.sourceOf(message);
        final String source = origin == nullptr ? '' : extra.takeString(extra.objectName(origin));
        if (type == _msgError) {
          _emit(DVGStreamerMessage(
              DVGStreamerMessageKind.error, source, gst.errorMessage(message)));
        } else if (type == _msgWarning) {
          _emit(DVGStreamerMessage(DVGStreamerMessageKind.warning, source,
              _warningText(gst, extra, message)));
        } else if (type == _msgEos) {
          _emit(DVGStreamerMessage(DVGStreamerMessageKind.eos, source, ''));
          _ended?.complete();
        } else {
          final _PV structure = extra.getStructure(message);
          if (structure != nullptr) {
            _emit(DVGStreamerMessage(DVGStreamerMessageKind.element, source,
                extra.takeString(extra.structureToString(structure))));
          }
        }
      } finally {
        gst.miniUnref(message);
      }
    }
  }

  static String _warningText(_Gst gst, _GstPipelineApi extra, _PV message) =>
      using((Arena arena) {
        final Pointer<_PV> error = arena<_PV>();
        final Pointer<Pointer<Utf8>> debug = arena<Pointer<Utf8>>();
        extra.parseWarning(message, error, debug);
        final String text =
            error.value == nullptr ? 'GStreamer warned' : _Gst.gerrorText(error.value);
        if (error.value != nullptr) gst.errorFree(error.value);
        if (debug.value != nullptr) gst.gFree(debug.value.cast());
        return text;
      });

  void _emit(DVGStreamerMessage message) {
    if (!_messages.isClosed) _messages.add(message);
  }

  /// Sends end-of-stream through the pipeline, waits for it to arrive (so a
  /// muxer writes its index), then tears it down. Tears down regardless
  /// after [timeout].
  Future<void> stop({Duration timeout = const Duration(seconds: 5)}) async {
    if (_released) return;
    final Completer<void> ended = _ended = Completer<void>();
    final _Gst gst = DVGStreamer._api;
    gst.sendEvent(_pipeline, gst.eventEos());
    try {
      await ended.future.timeout(timeout);
    } on TimeoutException {
      // Torn down below.
    } finally {
      _ended = null;
      dispose();
    }
  }

  /// Tears the pipeline down at once, without waiting for end-of-stream.
  void dispose() {
    if (_released) return;
    _poll();
    _released = true;
    _timer.cancel();
    final _Gst gst = DVGStreamer._api;
    gst.setState(_pipeline, _stateNull);
    for (final _PV element in _elements.values) {
      gst.objectUnref(element);
    }
    _elements.clear();
    gst.objectUnref(_bus);
    gst.objectUnref(_pipeline);
    if (!_messages.isClosed) unawaited(_messages.close());
    final Completer<void>? ended = _ended;
    if (ended != null && !ended.isCompleted) ended.complete();
  }
}
