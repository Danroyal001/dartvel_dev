/// MIDI on Linux, through the ALSA sequencer (`libasound`).
///
/// The sequencer is where the kernel keeps every MIDI port: a USB
/// controller, a software synth, another program. This process is one client
/// of it. Reading a controller is making a port of our own and subscribing it
/// to the controller's; sending is the same the other way round. Virtual
/// ports are ports nobody owns but us, which other programs (and a test) can
/// subscribe to.
///
/// ALSA's own `snd_midi_event` turns sequencer events into MIDI bytes and
/// back, so running status, System Exclusive and the rest are the library's;
/// the bytes then go through `DVMidiParser`, the same reader every platform
/// uses.
library;

import 'dart:async';
import 'dart:ffi';
import 'dart:io';

import 'package:dartvel_core/dartvel.dart';
import 'package:ffi/ffi.dart';

typedef _P = Pointer<Void>;

// snd_seq_open
const int _duplex = 3;
const int _nonblock = 1;
// snd_seq_port caps and type
const int _capRead = 1;
const int _capWrite = 2;
const int _capSubsRead = 32;
const int _capSubsWrite = 64;
const int _typeMidiGeneric = 2;
const int _typeApplication = 1 << 20;
// snd_seq_event_t
const int _eventSize = 28;
const int _eventNone = 255;
const int _queueDirect = 253;
const int _addressSubscribers = 254;
const int _addressUnknown = 255;
const int _eagain = -11;

final class _Asound {
  _Asound(DynamicLibrary lib)
      : open = lib.lookupFunction<Int32 Function(Pointer<_P>, Pointer<Utf8>, Int32, Int32),
            int Function(Pointer<_P>, Pointer<Utf8>, int, int)>('snd_seq_open'),
        close = lib.lookupFunction<Int32 Function(_P), int Function(_P)>('snd_seq_close'),
        setClientName = lib.lookupFunction<Int32 Function(_P, Pointer<Utf8>), int Function(_P, Pointer<Utf8>)>(
            'snd_seq_set_client_name'),
        clientId = lib.lookupFunction<Int32 Function(_P), int Function(_P)>('snd_seq_client_id'),
        createPort = lib.lookupFunction<Int32 Function(_P, Pointer<Utf8>, Uint32, Uint32),
            int Function(_P, Pointer<Utf8>, int, int)>('snd_seq_create_simple_port'),
        deletePort = lib.lookupFunction<Int32 Function(_P, Int32), int Function(_P, int)>('snd_seq_delete_simple_port'),
        connectFrom = lib.lookupFunction<Int32 Function(_P, Int32, Int32, Int32),
            int Function(_P, int, int, int)>('snd_seq_connect_from'),
        connectTo = lib.lookupFunction<Int32 Function(_P, Int32, Int32, Int32),
            int Function(_P, int, int, int)>('snd_seq_connect_to'),
        disconnectFrom = lib.lookupFunction<Int32 Function(_P, Int32, Int32, Int32),
            int Function(_P, int, int, int)>('snd_seq_disconnect_from'),
        disconnectTo = lib.lookupFunction<Int32 Function(_P, Int32, Int32, Int32),
            int Function(_P, int, int, int)>('snd_seq_disconnect_to'),
        eventInput = lib.lookupFunction<Int32 Function(_P, Pointer<Pointer<Uint8>>),
            int Function(_P, Pointer<Pointer<Uint8>>)>('snd_seq_event_input'),
        outputDirect = lib.lookupFunction<Int32 Function(_P, Pointer<Uint8>),
            int Function(_P, Pointer<Uint8>)>('snd_seq_event_output_direct'),
        clientInfoMalloc = lib.lookupFunction<Int32 Function(Pointer<_P>), int Function(Pointer<_P>)>(
            'snd_seq_client_info_malloc'),
        clientInfoFree = lib.lookupFunction<Void Function(_P), void Function(_P)>('snd_seq_client_info_free'),
        clientInfoSetClient = lib.lookupFunction<Void Function(_P, Int32), void Function(_P, int)>(
            'snd_seq_client_info_set_client'),
        clientInfoGetClient = lib.lookupFunction<Int32 Function(_P), int Function(_P)>('snd_seq_client_info_get_client'),
        clientInfoGetName = lib.lookupFunction<Pointer<Utf8> Function(_P), Pointer<Utf8> Function(_P)>(
            'snd_seq_client_info_get_name'),
        queryNextClient = lib.lookupFunction<Int32 Function(_P, _P), int Function(_P, _P)>('snd_seq_query_next_client'),
        portInfoMalloc =
            lib.lookupFunction<Int32 Function(Pointer<_P>), int Function(Pointer<_P>)>('snd_seq_port_info_malloc'),
        portInfoFree = lib.lookupFunction<Void Function(_P), void Function(_P)>('snd_seq_port_info_free'),
        portInfoSetClient =
            lib.lookupFunction<Void Function(_P, Int32), void Function(_P, int)>('snd_seq_port_info_set_client'),
        portInfoSetPort = lib.lookupFunction<Void Function(_P, Int32), void Function(_P, int)>('snd_seq_port_info_set_port'),
        portInfoGetPort = lib.lookupFunction<Int32 Function(_P), int Function(_P)>('snd_seq_port_info_get_port'),
        portInfoGetName = lib.lookupFunction<Pointer<Utf8> Function(_P), Pointer<Utf8> Function(_P)>(
            'snd_seq_port_info_get_name'),
        portInfoGetCaps =
            lib.lookupFunction<Uint32 Function(_P), int Function(_P)>('snd_seq_port_info_get_capability'),
        portInfoGetType = lib.lookupFunction<Uint32 Function(_P), int Function(_P)>('snd_seq_port_info_get_type'),
        queryNextPort = lib.lookupFunction<Int32 Function(_P, _P), int Function(_P, _P)>('snd_seq_query_next_port'),
        eventNew = lib.lookupFunction<Int32 Function(IntPtr, Pointer<_P>), int Function(int, Pointer<_P>)>(
            'snd_midi_event_new'),
        eventFree = lib.lookupFunction<Void Function(_P), void Function(_P)>('snd_midi_event_free'),
        eventEncodeByte = lib.lookupFunction<Int64 Function(_P, Int32, Pointer<Uint8>),
            int Function(_P, int, Pointer<Uint8>)>('snd_midi_event_encode_byte'),
        eventDecode = lib.lookupFunction<Int64 Function(_P, Pointer<Uint8>, Int64, Pointer<Uint8>),
            int Function(_P, Pointer<Uint8>, int, Pointer<Uint8>)>('snd_midi_event_decode'),
        eventResetDecode = lib.lookupFunction<Void Function(_P), void Function(_P)>('snd_midi_event_reset_decode');

  final int Function(Pointer<_P>, Pointer<Utf8>, int, int) open;
  final int Function(_P) close;
  final int Function(_P, Pointer<Utf8>) setClientName;
  final int Function(_P) clientId;
  final int Function(_P, Pointer<Utf8>, int, int) createPort;
  final int Function(_P, int) deletePort;
  final int Function(_P, int, int, int) connectFrom;
  final int Function(_P, int, int, int) connectTo;
  final int Function(_P, int, int, int) disconnectFrom;
  final int Function(_P, int, int, int) disconnectTo;
  final int Function(_P, Pointer<Pointer<Uint8>>) eventInput;
  final int Function(_P, Pointer<Uint8>) outputDirect;
  final int Function(Pointer<_P>) clientInfoMalloc;
  final void Function(_P) clientInfoFree;
  final void Function(_P, int) clientInfoSetClient;
  final int Function(_P) clientInfoGetClient;
  final Pointer<Utf8> Function(_P) clientInfoGetName;
  final int Function(_P, _P) queryNextClient;
  final int Function(Pointer<_P>) portInfoMalloc;
  final void Function(_P) portInfoFree;
  final void Function(_P, int) portInfoSetClient;
  final void Function(_P, int) portInfoSetPort;
  final int Function(_P) portInfoGetPort;
  final Pointer<Utf8> Function(_P) portInfoGetName;
  final int Function(_P) portInfoGetCaps;
  final int Function(_P) portInfoGetType;
  final int Function(_P, _P) queryNextPort;
  final int Function(int, Pointer<_P>) eventNew;
  final void Function(_P) eventFree;
  final int Function(_P, int, Pointer<Uint8>) eventEncodeByte;
  final int Function(_P, Pointer<Uint8>, int, Pointer<Uint8>) eventDecode;
  final void Function(_P) eventResetDecode;
}

/// The ALSA sequencer as a [DVMidiBackend].
final class DVAlsaMidiBackend implements DVMidiBackend {
  DVAlsaMidiBackend({this.clientName = 'Dartvel'});

  /// The name this process goes by in the sequencer (`aconnect -l` shows it).
  final String clientName;

  static _Asound? _lib;
  static bool _tried = false;

  static _Asound? _load() {
    if (_tried) return _lib;
    _tried = true;
    try {
      _lib = _Asound(DynamicLibrary.open('libasound.so.2'));
    } on Object {
      _lib = null;
    }
    return _lib;
  }

  /// Whether `libasound` is here.
  static bool get isInstalled => _load() != null;

  /// Why the sequencer cannot be used, or null when it can: no device, or no
  /// permission to open it (the user is not in the `audio` group).
  static String? sequencerProblem() {
    final File device = File('/dev/snd/seq');
    if (!device.existsSync()) return 'this computer has no ALSA sequencer (/dev/snd/seq)';
    try {
      device.openSync().closeSync();
    } on FileSystemException {
      return 'this user may not open /dev/snd/seq (add it to the audio group)';
    }
    return null;
  }

  /// Registers this backend with [DVMidi] when the sequencer can be opened.
  /// False, and nothing registered, where it cannot (no libasound, no
  /// `/dev/snd/seq`, a container with no sound).
  static bool tryRegister() {
    if (!isInstalled || sequencerProblem() != null) return false;
    DVMidi.registerBackend(DVAlsaMidiBackend());
    return true;
  }

  _P _seq = nullptr;
  int _client = -1;
  Timer? _poll;
  final Map<int, _ReadPort> _reading = <int, _ReadPort>{};
  final List<_OpenPort> _open = <_OpenPort>[];

  _Asound get _api => _load() ?? (throw const DVMidiUnavailable('libasound is not installed'));

  void _ensureOpen() {
    if (_seq != nullptr) return;
    final _Asound api = _api;
    final String? problem = sequencerProblem();
    if (problem != null) throw DVMidiUnavailable(problem);
    using((Arena arena) {
      final Pointer<_P> out = arena<_P>();
      final int status = api.open(out, 'default'.toNativeUtf8(allocator: arena), _duplex, _nonblock);
      if (status < 0) throw DVMidiUnavailable('the ALSA sequencer would not open (error $status)');
      _seq = out.value;
      api.setClientName(_seq, clientName.toNativeUtf8(allocator: arena));
      _client = api.clientId(_seq);
    });
  }

  @override
  Future<List<DVMidiPort>> ports() async {
    _ensureOpen();
    final _Asound api = _api;
    final List<DVMidiPort> found = <DVMidiPort>[];
    using((Arena arena) {
      final Pointer<_P> clientOut = arena<_P>();
      final Pointer<_P> portOut = arena<_P>();
      api.clientInfoMalloc(clientOut);
      api.portInfoMalloc(portOut);
      final _P clientInfo = clientOut.value;
      final _P portInfo = portOut.value;
      try {
        api.clientInfoSetClient(clientInfo, -1);
        while (api.queryNextClient(_seq, clientInfo) >= 0) {
          final int client = api.clientInfoGetClient(clientInfo);
          final String name = api.clientInfoGetName(clientInfo).toDartString();
          api.portInfoSetClient(portInfo, client);
          api.portInfoSetPort(portInfo, -1);
          while (api.queryNextPort(_seq, portInfo) >= 0) {
            final int caps = api.portInfoGetCaps(portInfo);
            final int type = api.portInfoGetType(portInfo);
            if (type & _typeMidiGeneric == 0) continue;
            final bool readable = caps & _capRead != 0 && caps & _capSubsRead != 0;
            final bool writable = caps & _capWrite != 0 && caps & _capSubsWrite != 0;
            if (!readable && !writable) continue;
            found.add(DVMidiPort(
              id: '$client:${api.portInfoGetPort(portInfo)}',
              name: api.portInfoGetName(portInfo).toDartString(),
              clientName: name,
              isInput: readable,
              isOutput: writable,
              isOwn: client == _client,
            ));
          }
        }
      } finally {
        api.clientInfoFree(clientInfo);
        api.portInfoFree(portInfo);
      }
    });
    return found;
  }

  static (int, int) _address(DVMidiPort port) {
    final List<String> parts = port.id.split(':');
    return (int.parse(parts[0]), int.parse(parts[1]));
  }

  int _createPort(String name, int caps) => using((Arena arena) {
        final int port = _api.createPort(_seq, name.toNativeUtf8(allocator: arena), caps, _typeMidiGeneric | _typeApplication);
        if (port < 0) throw DVMidiUnavailable('could not make the MIDI port “$name” (error $port)');
        return port;
      });

  _P _newCoder() => using((Arena arena) {
        final Pointer<_P> out = arena<_P>();
        _api.eventNew(4096, out);
        return out.value;
      });

  @override
  Future<DVMidiInput> openInput(DVMidiPort port) async {
    _ensureOpen();
    final (int client, int source) = _address(port);
    final int mine = _createPort('${port.name} in', _capWrite | _capSubsWrite);
    final int status = _api.connectFrom(_seq, mine, client, source);
    if (status < 0) {
      _api.deletePort(_seq, mine);
      throw DVMidiUnavailable('could not listen to ${port.label} (error $status)');
    }
    return _addReader(mine, () {
      _api.disconnectFrom(_seq, mine, client, source);
    });
  }

  @override
  Future<DVMidiInput> createVirtualInput(String name) async {
    _ensureOpen();
    final int mine = _createPort(name, _capWrite | _capSubsWrite);
    return _addReader(mine, () {});
  }

  DVMidiInput _addReader(int portNumber, void Function() disconnect) {
    final _ReadPort reader = _ReadPort(this, portNumber, disconnect, _newCoder());
    _reading[portNumber] = reader;
    _open.add(reader);
    _startPolling();
    return reader;
  }

  @override
  Future<DVMidiOutput> openOutput(DVMidiPort port) async {
    _ensureOpen();
    final (int client, int destination) = _address(port);
    final int mine = _createPort('${port.name} out', _capRead | _capSubsRead);
    final int status = _api.connectTo(_seq, mine, client, destination);
    if (status < 0) {
      _api.deletePort(_seq, mine);
      throw DVMidiUnavailable('could not send to ${port.label} (error $status)');
    }
    final _WritePort writer = _WritePort(this, mine, () => _api.disconnectTo(_seq, mine, client, destination), _newCoder());
    _open.add(writer);
    return writer;
  }

  @override
  Future<DVMidiOutput> createVirtualOutput(String name) async {
    _ensureOpen();
    final int mine = _createPort(name, _capRead | _capSubsRead);
    final _WritePort writer = _WritePort(this, mine, () {}, _newCoder());
    _open.add(writer);
    return writer;
  }

  void _startPolling() {
    _poll ??= Timer.periodic(const Duration(milliseconds: 4), (_) => _drain());
  }

  void _drain() {
    if (_seq == nullptr) return;
    final _Asound api = _api;
    using((Arena arena) {
      final Pointer<Pointer<Uint8>> out = arena<Pointer<Uint8>>();
      final Pointer<Uint8> bytes = arena<Uint8>(4096);
      // Bounded: a flood of events does not starve the app's own frames.
      for (int i = 0; i < 512; i++) {
        final int status = api.eventInput(_seq, out);
        if (status == _eagain || status < 0) break;
        final Pointer<Uint8> event = out.value;
        if (event == nullptr) break;
        final int destinationPort = event[15];
        final _ReadPort? reader = _reading[destinationPort];
        if (reader == null) continue;
        final int length = api.eventDecode(reader.coder, bytes, 4096, event);
        if (length > 0) reader.receive(bytes.asTypedList(length));
      }
    });
  }

  void _forget(_OpenPort port) {
    _open.remove(port);
    _reading.remove(port.portNumber);
    if (_seq != nullptr) _api.deletePort(_seq, port.portNumber);
    _api.eventFree(port.coder);
    if (_reading.isEmpty) {
      _poll?.cancel();
      _poll = null;
    }
  }

  /// Closes every port and the sequencer.
  Future<void> dispose() async {
    for (final _OpenPort port in List<_OpenPort>.of(_open)) {
      await port.close();
    }
    _poll?.cancel();
    _poll = null;
    if (_seq != nullptr) {
      _api.close(_seq);
      _seq = nullptr;
    }
  }
}

abstract base class _OpenPort {
  _OpenPort(this._backend, this.portNumber, this._disconnect, this.coder);

  final DVAlsaMidiBackend _backend;
  final int portNumber;
  final void Function() _disconnect;
  final _P coder;
  bool _closed = false;

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _disconnect();
    _backend._forget(this);
    await onClosed();
  }

  Future<void> onClosed() async {}
}

final class _ReadPort extends _OpenPort implements DVMidiInput {
  _ReadPort(super.backend, super.portNumber, super.disconnect, super.coder);

  final StreamController<DVMidiMessage> _controller = StreamController<DVMidiMessage>.broadcast();
  final DVMidiParser _parser = DVMidiParser();

  @override
  Stream<DVMidiMessage> get messages => _controller.stream;

  void receive(List<int> bytes) {
    for (final DVMidiMessage message in _parser.add(bytes)) {
      if (!_controller.isClosed) _controller.add(message);
    }
  }

  @override
  Future<void> onClosed() => _controller.close();
}

final class _WritePort extends _OpenPort implements DVMidiOutput {
  _WritePort(super.backend, super.portNumber, super.disconnect, super.coder);

  @override
  Future<void> send(DVMidiMessage message) async {
    if (_closed) throw StateError('This MIDI port is closed.');
    final _Asound api = _backend._api;
    using((Arena arena) {
      final Pointer<Uint8> event = arena<Uint8>(_eventSize);
      for (final int byte in message.toBytes()) {
        for (int i = 0; i < _eventSize; i++) {
          event[i] = 0;
        }
        event[0] = _eventNone;
        final int done = api.eventEncodeByte(coder, byte, event);
        if (done == 1) {
          event[3] = _queueDirect;
          event[12] = _backend._client;
          event[13] = portNumber;
          event[14] = _addressSubscribers;
          event[15] = _addressUnknown;
          final int status = api.outputDirect(_backend._seq, event);
          if (status < 0) throw DVMidiUnavailable('the MIDI message was not sent (error $status)');
        }
      }
    });
  }
}
