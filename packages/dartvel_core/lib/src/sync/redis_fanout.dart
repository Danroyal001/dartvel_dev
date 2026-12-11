/// Carries model changes and presence between server instances over Redis (or
/// Valkey) pub/sub.
///
/// A change saved on one instance is published to a channel; every other
/// instance is subscribed to it and republishes the change into its own
/// [DVModelSync], so a watcher on any instance sees a save on any other. It is
/// the framework's delivery, not an application's: nothing here is in the
/// barrel an application imports.
///
/// What pub/sub is, and what that means:
///
/// * a message goes to the instances subscribed when it is sent. One that is
///   away (a restart, a dropped connection) misses it. [DVRedisFanout]
///   reconnects and subscribes again, with backoff, and says how often it had
///   to ([reconnects]); it does not replay what it missed, because Redis does
///   not keep it. A watcher that must be exactly right reads the model again.
/// * an instance hears nothing it sent itself, or every change would reach its
///   own watchers twice.
/// * a message that is not one of ours (anything else published on the
///   channel) is ignored.
library dartvel_core.sync.redis_fanout;

import 'dart:async';
import 'dart:convert';
import 'dart:math';

import '../cache/redis.dart';
import 'model_sync.dart';
import 'presence.dart';

/// One pub/sub channel, as the transport both model sync and presence expect.
final class DVRedisChannel
    implements DVModelSyncTransport, DVPresenceTransport {
  DVRedisChannel._(this._fanout, this.name);

  final DVRedisFanout _fanout;

  /// The Redis channel, prefix included.
  final String name;

  final StreamController<Map<String, Object?>> _incoming =
      StreamController<Map<String, Object?>>.broadcast();

  @override
  Stream<Map<String, Object?>> get incoming => _incoming.stream;

  @override
  Future<void> send(Map<String, Object?> envelope) =>
      _fanout._publish(name, envelope);
}

/// Model sync and presence over one Redis.
final class DVRedisFanout {
  DVRedisFanout._(
    this._url,
    this._connector,
    this._publisher,
    this._reconnectFrom,
    this._reconnectTo,
    String prefix,
  )   : _origin = _newOrigin() {
    models = DVRedisChannel._(this, '${prefix}sync:models');
    presence = DVRedisChannel._(this, '${prefix}sync:presence');
  }

  final String _url;
  final DVRedisConnect? _connector;
  final Duration _reconnectFrom;
  final Duration _reconnectTo;
  final String _origin;
  DVRedisClient? _publisher;
  DVRedisClient? _subscriber;
  bool _closed = false;
  int _reconnects = 0;

  /// Model changes: give it to [DVModelSync.useTransport].
  late final DVRedisChannel models;

  /// Presence: give it to [DVPresence.useTransport].
  late final DVRedisChannel presence;

  /// How many times the subscription had to be made again after the
  /// connection went. Zero in a healthy process.
  int get reconnects => _reconnects;

  static String _newOrigin() {
    final Random random = Random.secure();
    return List<String>.generate(
      12,
      (int _) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
  }

  /// Connects to the Redis at [url] and subscribes, throwing when it cannot:
  /// an instance that believed it shared changes while it did not would show
  /// one person's save to nobody else.
  ///
  /// [prefix] keeps this application's channels apart on a shared Redis.
  static Future<DVRedisFanout> connect(
    String url, {
    String prefix = 'dartvel:',
    DVRedisConnect? connector,
    Duration reconnectFrom = const Duration(milliseconds: 250),
    Duration reconnectTo = const Duration(seconds: 15),
  }) async {
    final DVRedisClient publisher =
        await DVRedisClient.openUrl(url, connector: connector);
    final DVRedisFanout fanout = DVRedisFanout._(
      url,
      connector,
      publisher,
      reconnectFrom,
      reconnectTo,
      prefix,
    );
    try {
      await fanout._subscribe();
    } on Object {
      await fanout.close();
      rethrow;
    }
    return fanout;
  }

  /// Opens a connection of its own, subscribes it, and watches it: when it
  /// goes, a new one is made, with backoff, until [close].
  Future<void> _subscribe() async {
    final DVRedisClient client =
        await DVRedisClient.openUrl(_url, connector: _connector);
    final Completer<void> confirmed = Completer<void>();
    int confirmations = 0;
    client.listenForPushes(
      onMessage: (List<Object?> message) {
        if (message.length >= 3 && message[0] == 'subscribe') {
          if (++confirmations == 2 && !confirmed.isCompleted) {
            confirmed.complete();
          }
          return;
        }
        if (message.length == 3 && message[0] == 'message') {
          _deliver('${message[1]}', '${message[2]}');
        }
      },
      onClosed: (String reason) {
        if (!confirmed.isCompleted) {
          confirmed.completeError(DVRedisException(reason));
          return;
        }
        if (!_closed) unawaited(_resubscribe());
      },
    );
    client.send(<String>['SUBSCRIBE', models.name, presence.name]);
    _subscriber = client;
    await confirmed.future;
  }

  Future<void> _resubscribe() async {
    Duration delay = _reconnectFrom;
    while (!_closed) {
      await Future<void>.delayed(delay);
      if (_closed) return;
      try {
        _reconnects++;
        await _subscribe();
        return;
      } on Object {
        final int doubled = delay.inMilliseconds * 2;
        delay = Duration(
          milliseconds: min(doubled, _reconnectTo.inMilliseconds),
        );
      }
    }
  }

  void _deliver(String channel, String payload) {
    final DVRedisChannel? target = channel == models.name
        ? models
        : channel == presence.name
            ? presence
            : null;
    if (target == null || target._incoming.isClosed) return;
    final Object? decoded;
    try {
      decoded = jsonDecode(payload);
    } on FormatException {
      return;
    }
    if (decoded is! Map<String, Object?>) return;
    final Object? origin = decoded['o'];
    final Object? envelope = decoded['e'];
    if (origin is! String || envelope is! Map<String, Object?>) return;
    // Our own message coming back: it was delivered here when it was made.
    if (origin == _origin) return;
    target._incoming.add(envelope);
  }

  Future<void> _publish(String channel, Map<String, Object?> envelope) async {
    DVRedisClient? publisher = _publisher;
    if (publisher == null || publisher.isClosed) {
      // The connection went since the last send: make another, once.
      publisher = _publisher =
          await DVRedisClient.openUrl(_url, connector: _connector);
    }
    await publisher.command(<String>[
      'PUBLISH',
      channel,
      jsonEncode(<String, Object?>{'o': _origin, 'e': envelope}),
    ]);
  }

  /// Stops listening and closes both connections.
  Future<void> close() async {
    _closed = true;
    await _subscriber?.close();
    await _publisher?.close();
    await models._incoming.close();
    await presence._incoming.close();
  }
}
