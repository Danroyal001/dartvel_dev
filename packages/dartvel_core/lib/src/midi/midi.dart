/// MIDI: controllers, pads and keyboards in, lights and sound modules out.
///
/// The messages and the reader are pure Dart and work everywhere. Reaching a
/// device is the platform's: a backend registered with [DVMidi] (the ALSA
/// sequencer on Linux, in `dartvel_flutter`). Where none is registered,
/// [DVMidi.ports] throws [DVMidiUnavailable] rather than listing nothing, so
/// "no controller plugged in" and "this platform cannot do MIDI" are never
/// the same answer.
library;

import 'dart:async';

import 'package:meta/meta.dart';

int _in(String name, int value, int max) {
  if (value < 0 || value > max) {
    throw ArgumentError.value(value, name, 'must be 0 to $max');
  }
  return value;
}

const List<String> _noteNames = <String>['C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B'];

/// "C4" for note 60.
String dvMidiNoteName(int note) => '${_noteNames[note % 12]}${note ~/ 12 - 1}';

/// One MIDI message.
@immutable
sealed class DVMidiMessage {
  const DVMidiMessage();

  /// The bytes to send.
  List<int> toBytes();
}

/// A message on one of the 16 channels (0 to 15; people count from 1).
@immutable
sealed class DVMidiChannelMessage extends DVMidiMessage {
  const DVMidiChannelMessage(this.channel);
  final int channel;

  String get _where => 'channel ${channel + 1}';
}

final class DVMidiNoteOn extends DVMidiChannelMessage {
  DVMidiNoteOn({required int channel, required int note, required int velocity})
      : note = _in('note', note, 127),
        velocity = _in('velocity', velocity, 127),
        super(_in('channel', channel, 15));
  

  final int note;
  final int velocity;

  @override
  List<int> toBytes() => <int>[0x90 | channel, note, velocity];

  @override
  bool operator ==(Object other) =>
      other is DVMidiNoteOn && other.channel == channel && other.note == note && other.velocity == velocity;

  @override
  int get hashCode => Object.hash('on', channel, note, velocity);

  @override
  String toString() => 'note on ${dvMidiNoteName(note)} ($note) velocity $velocity, $_where';
}

final class DVMidiNoteOff extends DVMidiChannelMessage {
  DVMidiNoteOff({required int channel, required int note, int velocity = 0})
      : note = _in('note', note, 127),
        velocity = _in('velocity', velocity, 127),
        super(_in('channel', channel, 15));

  final int note;
  final int velocity;

  @override
  List<int> toBytes() => <int>[0x80 | channel, note, velocity];

  @override
  bool operator ==(Object other) =>
      other is DVMidiNoteOff && other.channel == channel && other.note == note && other.velocity == velocity;

  @override
  int get hashCode => Object.hash('off', channel, note, velocity);

  @override
  String toString() => 'note off ${dvMidiNoteName(note)} ($note), $_where';
}

final class DVMidiControlChange extends DVMidiChannelMessage {
  DVMidiControlChange({required int channel, required int controller, required int value})
      : controller = _in('controller', controller, 127),
        value = _in('value', value, 127),
        super(_in('channel', channel, 15));

  final int controller;
  final int value;

  @override
  List<int> toBytes() => <int>[0xb0 | channel, controller, value];

  @override
  bool operator ==(Object other) =>
      other is DVMidiControlChange && other.channel == channel && other.controller == controller && other.value == value;

  @override
  int get hashCode => Object.hash('cc', channel, controller, value);

  @override
  String toString() => 'controller $controller = $value, $_where';
}

final class DVMidiProgramChange extends DVMidiChannelMessage {
  DVMidiProgramChange({required int channel, required int program})
      : program = _in('program', program, 127),
        super(_in('channel', channel, 15));

  final int program;

  @override
  List<int> toBytes() => <int>[0xc0 | channel, program];

  @override
  bool operator ==(Object other) => other is DVMidiProgramChange && other.channel == channel && other.program == program;

  @override
  int get hashCode => Object.hash('pc', channel, program);

  @override
  String toString() => 'program $program, $_where';
}

/// A pitch wheel or a motor fader: 0 to 16383, 8192 at the centre.
final class DVMidiPitchBend extends DVMidiChannelMessage {
  DVMidiPitchBend({required int channel, required int value})
      : value = _in('value', value, 16383),
        super(_in('channel', channel, 15));

  final int value;

  @override
  List<int> toBytes() => <int>[0xe0 | channel, value & 0x7f, value >> 7];

  @override
  bool operator ==(Object other) => other is DVMidiPitchBend && other.channel == channel && other.value == value;

  @override
  int get hashCode => Object.hash('pb', channel, value);

  @override
  String toString() => 'pitch bend $value, $_where';
}

final class DVMidiChannelPressure extends DVMidiChannelMessage {
  DVMidiChannelPressure({required int channel, required int pressure})
      : pressure = _in('pressure', pressure, 127),
        super(_in('channel', channel, 15));

  final int pressure;

  @override
  List<int> toBytes() => <int>[0xd0 | channel, pressure];

  @override
  bool operator ==(Object other) =>
      other is DVMidiChannelPressure && other.channel == channel && other.pressure == pressure;

  @override
  int get hashCode => Object.hash('cp', channel, pressure);

  @override
  String toString() => 'pressure $pressure, $_where';
}

final class DVMidiPolyPressure extends DVMidiChannelMessage {
  DVMidiPolyPressure({required int channel, required int note, required int pressure})
      : note = _in('note', note, 127),
        pressure = _in('pressure', pressure, 127),
        super(_in('channel', channel, 15));

  final int note;
  final int pressure;

  @override
  List<int> toBytes() => <int>[0xa0 | channel, note, pressure];

  @override
  bool operator ==(Object other) =>
      other is DVMidiPolyPressure && other.channel == channel && other.note == note && other.pressure == pressure;

  @override
  int get hashCode => Object.hash('pp', channel, note, pressure);

  @override
  String toString() => 'pressure $pressure on ${dvMidiNoteName(note)}, $_where';
}

/// System Exclusive: [data] is what is between F0 and F7.
final class DVMidiSystemExclusive extends DVMidiMessage {
  DVMidiSystemExclusive(List<int> data) : data = List<int>.unmodifiable(data) {
    for (final int byte in data) {
      _in('System Exclusive data byte', byte, 127);
    }
  }

  final List<int> data;

  @override
  List<int> toBytes() => <int>[0xf0, ...data, 0xf7];

  @override
  bool operator ==(Object other) =>
      other is DVMidiSystemExclusive && other.data.length == data.length && Iterable<int>.generate(data.length).every((int i) => data[i] == other.data[i]);

  @override
  int get hashCode => Object.hashAll(data);

  @override
  String toString() => 'system exclusive, ${data.length} bytes';
}

/// A one-byte real-time message: the clock (0xF8), start (0xFA), continue
/// (0xFB), stop (0xFC), active sensing (0xFE), reset (0xFF).
final class DVMidiRealtime extends DVMidiMessage {
  const DVMidiRealtime(this.status);
  final int status;

  @override
  List<int> toBytes() => <int>[status];

  @override
  bool operator ==(Object other) => other is DVMidiRealtime && other.status == status;

  @override
  int get hashCode => status;

  @override
  String toString() => 'real-time 0x${status.toRadixString(16)}';
}

/// Turns the bytes a device sends into messages. Bytes may arrive in chunks
/// of any size; running status, real-time bytes inside other messages and
/// System Exclusive are handled. A byte that cannot belong to a message is
/// dropped, never read as another one.
final class DVMidiParser {
  int _status = 0;
  final List<int> _data = <int>[];
  List<int>? _sysex;

  static int _dataLength(int status) {
    switch (status & 0xf0) {
      case 0xc0:
      case 0xd0:
        return 1;
      default:
        return 2;
    }
  }

  List<DVMidiMessage> add(List<int> bytes) {
    final List<DVMidiMessage> messages = <DVMidiMessage>[];
    for (final int byte in bytes) {
      if (byte >= 0xf8) {
        // Real-time bytes may fall inside anything and change nothing.
        messages.add(DVMidiRealtime(byte));
      } else if (byte >= 0x80) {
        if (byte == 0xf0) {
          _sysex = <int>[];
          _status = 0;
          _data.clear();
        } else if (byte == 0xf7) {
          final List<int>? done = _sysex;
          _sysex = null;
          if (done != null) messages.add(DVMidiSystemExclusive(done));
        } else if (byte >= 0xf1) {
          // Other system common messages are not used by controllers here.
          _sysex = null;
          _status = 0;
          _data.clear();
        } else {
          _sysex = null;
          _status = byte;
          _data.clear();
        }
      } else if (_sysex != null) {
        _sysex!.add(byte);
      } else if (_status != 0) {
        _data.add(byte);
        if (_data.length == _dataLength(_status)) {
          messages.add(_build(_status, _data));
          _data.clear();
        }
      }
    }
    return messages;
  }

  static DVMidiMessage _build(int status, List<int> data) {
    final int channel = status & 0x0f;
    switch (status & 0xf0) {
      case 0x80:
        return DVMidiNoteOff(channel: channel, note: data[0], velocity: data[1]);
      case 0x90:
        // A note on with no velocity is how most controllers say note off.
        return data[1] == 0
            ? DVMidiNoteOff(channel: channel, note: data[0])
            : DVMidiNoteOn(channel: channel, note: data[0], velocity: data[1]);
      case 0xa0:
        return DVMidiPolyPressure(channel: channel, note: data[0], pressure: data[1]);
      case 0xb0:
        return DVMidiControlChange(channel: channel, controller: data[0], value: data[1]);
      case 0xc0:
        return DVMidiProgramChange(channel: channel, program: data[0]);
      case 0xd0:
        return DVMidiChannelPressure(channel: channel, pressure: data[0]);
      default:
        return DVMidiPitchBend(channel: channel, value: data[0] | (data[1] << 7));
    }
  }
}

/// One MIDI port a device or program offers.
@immutable
final class DVMidiPort {
  const DVMidiPort({
    required this.id,
    required this.name,
    this.clientName = '',
    this.isInput = false,
    this.isOutput = false,
    this.isOwn = false,
  });

  /// What the backend calls it, such as ALSA's `20:0`.
  final String id;

  /// The port's name, such as "Launchpad Mini MIDI 1".
  final String name;

  /// The device or program it belongs to.
  final String clientName;

  /// Whether messages can be read from it (a controller's output).
  final bool isInput;

  /// Whether messages can be sent to it (a controller's lights).
  final bool isOutput;

  /// Made by this process, so not a device to offer the operator.
  final bool isOwn;

  String get label => clientName.isEmpty || clientName == name ? name : '$clientName: $name';

  @override
  bool operator ==(Object other) => other is DVMidiPort && other.id == id && other.name == name;

  @override
  int get hashCode => Object.hash(id, name);

  @override
  String toString() => label;
}

/// An open port that messages are read from.
abstract interface class DVMidiInput {
  Stream<DVMidiMessage> get messages;
  Future<void> close();
}

/// An open port that messages are sent to.
abstract interface class DVMidiOutput {
  Future<void> send(DVMidiMessage message);
  Future<void> close();
}

/// MIDI cannot be done here: no backend for this platform, or the
/// platform's MIDI is not installed.
final class DVMidiUnavailable implements Exception {
  const DVMidiUnavailable(this.reason);
  final String reason;

  @override
  String toString() => 'MIDI is not available: $reason';
}

/// What a platform provides.
abstract interface class DVMidiBackend {
  Future<List<DVMidiPort>> ports();
  Future<DVMidiInput> openInput(DVMidiPort port);
  Future<DVMidiOutput> openOutput(DVMidiPort port);

  /// A port other programs can read from, which this program writes to.
  Future<DVMidiOutput> createVirtualOutput(String name);

  /// A port other programs can write to, which this program reads from.
  Future<DVMidiInput> createVirtualInput(String name);
}

/// MIDI for the app: `DVMidi.ports()`, `openInput`, `openOutput`.
abstract final class DVMidi {
  static DVMidiBackend? _backend;

  /// Registers the platform's backend; null removes it.
  static void registerBackend(DVMidiBackend? backend) => _backend = backend;

  static bool get isAvailable => _backend != null;

  static DVMidiBackend get _need =>
      _backend ?? (throw const DVMidiUnavailable('this platform has no MIDI backend registered'));

  /// Every port, this process's own marked [DVMidiPort.isOwn].
  static Future<List<DVMidiPort>> ports() async => _need.ports();

  static Future<DVMidiInput> openInput(DVMidiPort port) async => _need.openInput(port);

  static Future<DVMidiOutput> openOutput(DVMidiPort port) async => _need.openOutput(port);

  static Future<DVMidiOutput> createVirtualOutput(String name) async => _need.createVirtualOutput(name);

  static Future<DVMidiInput> createVirtualInput(String name) async => _need.createVirtualInput(name);
}

/// A backend with no hardware, for tests of code that uses MIDI: add ports,
/// [deliver] what a controller would send, read what was [sent].
final class DVFakeMidiBackend implements DVMidiBackend {
  final Map<String, DVMidiPort> _ports = <String, DVMidiPort>{};
  final Map<String, StreamController<DVMidiMessage>> _toApp = <String, StreamController<DVMidiMessage>>{};
  final Map<String, List<DVMidiMessage>> _fromApp = <String, List<DVMidiMessage>>{};

  void addPort(String name, {bool input = false, bool output = false}) {
    _ports[name] = DVMidiPort(id: name, name: name, isInput: input, isOutput: output);
  }

  void removePort(String name) => _ports.remove(name);

  /// A controller sends [message] from the port called [name].
  void deliver(String name, DVMidiMessage message) => _toApp[name]?.add(message);

  /// What the app sent to the port called [name].
  List<DVMidiMessage> sent(String name) => List<DVMidiMessage>.unmodifiable(_fromApp[name] ?? const <DVMidiMessage>[]);

  @override
  Future<List<DVMidiPort>> ports() async => _ports.values.toList();

  @override
  Future<DVMidiInput> openInput(DVMidiPort port) async {
    final StreamController<DVMidiMessage> controller = _toApp.putIfAbsent(port.id, () => StreamController<DVMidiMessage>.broadcast(sync: true));
    return _FakeInput(controller);
  }

  @override
  Future<DVMidiOutput> openOutput(DVMidiPort port) async => _FakeOutput(_fromApp.putIfAbsent(port.id, () => <DVMidiMessage>[]));

  @override
  Future<DVMidiOutput> createVirtualOutput(String name) async {
    addPort(name, input: true);
    return _FakeOutput(<DVMidiMessage>[]);
  }

  @override
  Future<DVMidiInput> createVirtualInput(String name) async {
    addPort(name, output: true);
    return _FakeInput(StreamController<DVMidiMessage>.broadcast(sync: true));
  }
}

final class _FakeInput implements DVMidiInput {
  _FakeInput(this._controller);
  final StreamController<DVMidiMessage> _controller;

  @override
  Stream<DVMidiMessage> get messages => _controller.stream;

  @override
  Future<void> close() async {}
}

final class _FakeOutput implements DVMidiOutput {
  _FakeOutput(this._log);
  final List<DVMidiMessage> _log;

  @override
  Future<void> send(DVMidiMessage message) async => _log.add(message);

  @override
  Future<void> close() async {}
}
