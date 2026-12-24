/// The Linux now-playing surface: MPRIS on the session bus.
///
/// GNOME's and KDE's media controls, the lock screen, `playerctl` and a
/// Bluetooth headset's buttons all read org.mpris.MediaPlayer2 objects, so a
/// player that publishes one is controllable from all of them. The name is
/// claimed on the first publish and released on clear, so an application
/// that is not playing anything is not listed as a player.
library;

import 'dart:async';
import 'dart:io';

import 'package:dartvel_core/dartvel.dart' hide Platform;
import 'package:dbus/dbus.dart';

const String _rootInterface = 'org.mpris.MediaPlayer2';
const String _playerInterface = 'org.mpris.MediaPlayer2.Player';
final DBusObjectPath _objectPath = DBusObjectPath('/org/mpris/MediaPlayer2');
final DBusObjectPath _trackId = DBusObjectPath('/dev/dartvel/track');

/// MPRIS as a [DVNowPlayingBackend].
final class DVMprisNowPlaying implements DVNowPlayingBackend {
  DVMprisNowPlaying({
    DBusClient? client,
    String? identity,
    DateTime Function()? now,
  })  : _client = client,
        identity = identity ?? _executableName(),
        _now = now ?? DateTime.now;

  DBusClient? _client;
  final String identity;
  final DateTime Function() _now;
  final StreamController<DVMediaCommand> _commands =
      StreamController<DVMediaCommand>.broadcast();

  _MprisObject? _object;
  bool _owned = false;

  /// Why the last publish reached no bus, or null.
  String? lastFailure;

  DVMediaSession? _session;
  DVNowPlayingState? _state;
  DateTime _stateAt = DateTime.fromMillisecondsSinceEpoch(0);

  /// `org.mpris.MediaPlayer2.<identity>`, with the characters a bus name
  /// may not carry replaced.
  String get busName =>
      'org.mpris.MediaPlayer2.${identity.replaceAll(RegExp(r'[^A-Za-z0-9_]'), '_')}';

  static String _executableName() =>
      File(Platform.resolvedExecutable).uri.pathSegments.last;

  @override
  Stream<DVMediaCommand> get commands => _commands.stream;

  /// Where playback is now: the last published position, advanced by the
  /// time since while playing, as MPRIS readers expect.
  Duration get position {
    final DVNowPlayingState? state = _state;
    if (state == null) return Duration.zero;
    if (!state.playing) return state.position;
    final Duration moved = state.position + _now().difference(_stateAt);
    final Duration end = state.duration;
    return end > Duration.zero && moved > end ? end : moved;
  }

  @override
  Future<void> publish(DVMediaSession session, DVNowPlayingState state) async {
    final DVNowPlayingState? before = _state;
    final DVMediaSession? sessionBefore = _session;
    _session = session;
    _state = state;
    _stateAt = _now();
    try {
      final DBusClient client = _client ??= DBusClient.session();
      if (_object == null) {
        final _MprisObject object = _MprisObject(this);
        await client.registerObject(object);
        _object = object;
      }
      if (!_owned) {
        final DBusRequestNameReply reply = await client.requestName(busName,
            flags: <DBusRequestNameFlag>{DBusRequestNameFlag.doNotQueue});
        _owned = reply == DBusRequestNameReply.primaryOwner ||
            reply == DBusRequestNameReply.alreadyOwner;
        if (!_owned) {
          lastFailure = '$busName is held by another process';
          return;
        }
      }
      lastFailure = null;
      final Map<String, DBusValue> changed = <String, DBusValue>{
        if (before?.playing != state.playing)
          'PlaybackStatus': DBusString(_status),
        if (sessionBefore != session || before?.duration != state.duration)
          'Metadata': _metadata,
      };
      if (changed.isNotEmpty) {
        await _object!.emitPropertiesChanged(_playerInterface,
            changedProperties: changed);
      }
      if (before != null && before.position != state.position) {
        await _object!.emitSignal(
            _playerInterface, 'Seeked', <DBusValue>[DBusInt64(_micros(position))]);
      }
    } on Object catch (error) {
      // No session bus: a minimal container, a service. Nowhere to publish
      // is not a reason for the player to fail.
      lastFailure = '$error';
    }
  }

  @override
  Future<void> clear() async {
    _session = null;
    _state = null;
    final DBusClient? client = _client;
    if (client == null || !_owned) return;
    _owned = false;
    try {
      await client.releaseName(busName);
    } on Object catch (error) {
      lastFailure = '$error';
    }
  }

  Future<void> close() async {
    await clear();
    final DBusClient? client = _client;
    _client = null;
    try {
      await client?.close();
    } on Object {
      // Never connected.
    }
    await _commands.close();
  }

  static int _micros(Duration d) => d.inMicroseconds;

  String get _status {
    final DVNowPlayingState? state = _state;
    if (state == null) return 'Stopped';
    return state.playing ? 'Playing' : 'Paused';
  }

  DBusValue get _metadata {
    final DVMediaSession? session = _session;
    final DVNowPlayingState? state = _state;
    if (session == null) return DBusDict.stringVariant(const <String, DBusValue>{});
    return DBusDict.stringVariant(<String, DBusValue>{
      'mpris:trackid': _trackId,
      'xesam:title': DBusString(session.title),
      if (session.artist != null)
        'xesam:artist': DBusArray.string(<String>[session.artist!]),
      if (session.album != null) 'xesam:album': DBusString(session.album!),
      if (session.artworkUrl != null)
        'mpris:artUrl': DBusString(session.artworkUrl!),
      if (state != null && state.duration > Duration.zero)
        'mpris:length': DBusInt64(_micros(state.duration)),
    });
  }

  Map<String, DBusValue> _playerProperties() => <String, DBusValue>{
        'PlaybackStatus': DBusString(_status),
        'Metadata': _metadata,
        'Position': DBusInt64(_micros(position)),
        'Rate': const DBusDouble(1),
        'MinimumRate': const DBusDouble(1),
        'MaximumRate': const DBusDouble(1),
        'Volume': const DBusDouble(1),
        'CanGoNext': const DBusBoolean(false),
        'CanGoPrevious': const DBusBoolean(false),
        'CanPlay': DBusBoolean(_session != null),
        'CanPause': DBusBoolean(_session != null),
        'CanSeek': DBusBoolean((_state?.duration ?? Duration.zero) > Duration.zero),
        'CanControl': const DBusBoolean(true),
      };

  Map<String, DBusValue> _rootProperties() => <String, DBusValue>{
        'Identity': DBusString(identity),
        'CanQuit': const DBusBoolean(false),
        'CanRaise': const DBusBoolean(false),
        'HasTrackList': const DBusBoolean(false),
        'SupportedUriSchemes': DBusArray.string(const <String>[]),
        'SupportedMimeTypes': DBusArray.string(const <String>[]),
      };

  void _send(DVMediaCommand command) {
    if (!_commands.isClosed) _commands.add(command);
  }

  DBusMethodResponse _call(DBusMethodCall call) {
    if (call.interface == _rootInterface) {
      return DBusMethodSuccessResponse();
    }
    if (call.interface != _playerInterface) {
      return DBusMethodErrorResponse.unknownInterface();
    }
    switch (call.name) {
      case 'Play':
        _send(const DVMediaCommand(DVTransportAction.play));
      case 'Pause':
        _send(const DVMediaCommand(DVTransportAction.pause));
      case 'PlayPause':
        _send(const DVMediaCommand(DVTransportAction.togglePlay));
      case 'Stop':
        _send(const DVMediaCommand(DVTransportAction.stop));
      case 'Next':
      case 'Previous':
      case 'OpenUri':
        break;
      case 'Seek':
        if (call.values.length != 1 || call.values.first is! DBusInt64) {
          return DBusMethodErrorResponse.invalidArgs();
        }
        Duration to = position +
            Duration(microseconds: (call.values.first as DBusInt64).value);
        if (to < Duration.zero) to = Duration.zero;
        _send(DVMediaCommand(DVTransportAction.seekTo, position: to));
      case 'SetPosition':
        if (call.values.length != 2 || call.values[1] is! DBusInt64) {
          return DBusMethodErrorResponse.invalidArgs();
        }
        final int micros = (call.values[1] as DBusInt64).value;
        if (micros < 0) break;
        _send(DVMediaCommand(DVTransportAction.seekTo,
            position: Duration(microseconds: micros)));
      default:
        return DBusMethodErrorResponse.unknownMethod();
    }
    return DBusMethodSuccessResponse();
  }
}

final class _MprisObject extends DBusObject {
  _MprisObject(this.owner) : super(_objectPath);

  final DVMprisNowPlaying owner;

  @override
  Future<DBusMethodResponse> handleMethodCall(DBusMethodCall methodCall) async =>
      owner._call(methodCall);

  Map<String, DBusValue>? _propertiesOf(String interface) => switch (interface) {
        _rootInterface => owner._rootProperties(),
        _playerInterface => owner._playerProperties(),
        _ => null,
      };

  @override
  Future<DBusMethodResponse> getProperty(String interface, String name) async {
    final DBusValue? value = _propertiesOf(interface)?[name];
    return value == null
        ? DBusMethodErrorResponse.unknownProperty()
        : DBusGetPropertyResponse(value);
  }

  @override
  Future<DBusMethodResponse> getAllProperties(String interface) async =>
      DBusGetAllPropertiesResponse(_propertiesOf(interface) ?? const <String, DBusValue>{});

  @override
  Future<DBusMethodResponse> setProperty(
          String interface, String name, DBusValue value) async =>
      DBusMethodErrorResponse.propertyReadOnly();

  @override
  List<DBusIntrospectInterface> introspect() {
    DBusIntrospectMethod method(String name,
            [List<(String, String)> args = const <(String, String)>[]]) =>
        DBusIntrospectMethod(name, args: <DBusIntrospectArgument>[
          for (final (String signature, String argName) in args)
            DBusIntrospectArgument(DBusSignature(signature), DBusArgumentDirection.in_,
                name: argName),
        ]);
    DBusIntrospectProperty prop(String name, String signature) =>
        DBusIntrospectProperty(name, DBusSignature(signature),
            access: DBusPropertyAccess.read);
    return <DBusIntrospectInterface>[
      DBusIntrospectInterface(_rootInterface,
          methods: <DBusIntrospectMethod>[method('Raise'), method('Quit')],
          properties: <DBusIntrospectProperty>[
            prop('Identity', 's'),
            prop('CanQuit', 'b'),
            prop('CanRaise', 'b'),
            prop('HasTrackList', 'b'),
            prop('SupportedUriSchemes', 'as'),
            prop('SupportedMimeTypes', 'as'),
          ]),
      DBusIntrospectInterface(_playerInterface,
          methods: <DBusIntrospectMethod>[
            method('Next'),
            method('Previous'),
            method('Pause'),
            method('PlayPause'),
            method('Stop'),
            method('Play'),
            method('Seek', <(String, String)>[('x', 'Offset')]),
            method('SetPosition',
                <(String, String)>[('o', 'TrackId'), ('x', 'Position')]),
            method('OpenUri', <(String, String)>[('s', 'Uri')]),
          ],
          signals: <DBusIntrospectSignal>[
            DBusIntrospectSignal('Seeked', args: <DBusIntrospectArgument>[
              DBusIntrospectArgument(DBusSignature('x'), DBusArgumentDirection.out,
                  name: 'Position'),
            ]),
          ],
          properties: <DBusIntrospectProperty>[
            prop('PlaybackStatus', 's'),
            prop('Rate', 'd'),
            prop('Metadata', 'a{sv}'),
            prop('Volume', 'd'),
            prop('Position', 'x'),
            prop('MinimumRate', 'd'),
            prop('MaximumRate', 'd'),
            prop('CanGoNext', 'b'),
            prop('CanGoPrevious', 'b'),
            prop('CanPlay', 'b'),
            prop('CanPause', 'b'),
            prop('CanSeek', 'b'),
            prop('CanControl', 'b'),
          ]),
    ];
  }
}
