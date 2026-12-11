/// Redis support: the RESP protocol client plus the cache adapter built on it.
library dartvel_core.cache.redis;

import 'dart:async';
import 'dart:convert';

import 'adapters.dart';
import 'redis_socket_unsupported.dart'
    if (dart.library.io) 'redis_socket_io.dart';

/// One Redis connection. The transport is abstracted the way SMTP's is, so
/// the protocol layer stays testable and web builds get a stub.
abstract class DVRedisConnection {
  Stream<List<int>> get input;
  void write(List<int> bytes);
  Future<void> close();
}

typedef DVRedisConnect = Future<DVRedisConnection> Function(
  String host,
  int port,
);

/// Thrown when Redis answers with an error reply.
class DVRedisException implements Exception {
  final String message;

  const DVRedisException(this.message);

  @override
  String toString() => 'DVRedisException: $message';
}

/// A minimal RESP2 client: commands out as arrays of bulk strings, replies
/// parsed into Dart values. Covers what the cache adapter needs; not a
/// general Redis library.
class DVRedisClient {
  final DVRedisConnection _connection;
  final List<Completer<Object?>> _pending = [];
  final List<int> _buffer = [];
  void Function(List<Object?> message)? _onPush;
  void Function(String reason)? _onClosed;
  bool _closed = false;

  /// Whether the connection has gone: closed here, or by the server.
  bool get isClosed => _closed;

  DVRedisClient._(this._connection) {
    _connection.input.listen(
      (List<int> chunk) {
        _buffer.addAll(chunk);
        _drain();
      },
      onError: (Object error) => _failAll('connection error: $error'),
      onDone: () => _failAll('connection closed'),
    );
  }

  /// Connects and authenticates when a password is supplied.
  static Future<DVRedisClient> connect({
    String host = '127.0.0.1',
    int port = 6379,
    String? password,
    DVRedisConnect? connector,
  }) async {
    final connection = await (connector ?? dvConnectRedis)(host, port);
    final client = DVRedisClient._(connection);
    if (password != null) {
      await client.command(<String>['AUTH', password]);
    }
    return client;
  }

  /// Connects to the Redis at [url],
  /// `redis://[[user]:password@]host[:port][/database]`, authenticating and
  /// selecting the database the url names.
  ///
  /// A url it cannot use is an [ArgumentError] before anything connects, and
  /// the error never repeats the url, which may carry a password. `rediss://`
  /// is refused: this client has no TLS, and sending a password in the clear
  /// to a server that expects TLS is worse than not connecting.
  static Future<DVRedisClient> openUrl(
    String url, {
    DVRedisConnect? connector,
  }) async {
    final Uri? uri = Uri.tryParse(url);
    if (uri != null && uri.scheme == 'rediss') {
      throw ArgumentError(
        'The url uses rediss://, and Dartvel\'s Redis client has no TLS. '
        'Reach Redis over a private network or a TLS tunnel with redis://.',
        'url',
      );
    }
    if (uri == null || uri.scheme != 'redis' || uri.host.isEmpty) {
      throw ArgumentError('The url is not a redis:// url with a host.', 'url');
    }
    final String database = uri.path.replaceFirst('/', '');
    if (database.isNotEmpty && int.tryParse(database) == null) {
      throw ArgumentError(
        'The url names a database that is not a number; a Redis database is '
        'a number.',
        'url',
      );
    }

    final DVRedisClient client = await DVRedisClient.connect(
      host: uri.host,
      port: uri.hasPort ? uri.port : 6379,
      connector: connector,
    );
    try {
      final String userInfo = uri.userInfo;
      if (userInfo.isNotEmpty) {
        final int colon = userInfo.indexOf(':');
        final String user = colon == -1 ? '' : userInfo.substring(0, colon);
        final String password = Uri.decodeComponent(
          colon == -1 ? userInfo : userInfo.substring(colon + 1),
        );
        await client.command(<String>[
          'AUTH',
          if (user.isNotEmpty) Uri.decodeComponent(user),
          password,
        ]);
      }
      if (database.isNotEmpty && database != '0') {
        await client.command(<String>['SELECT', database]);
      }
      await client.command(<String>['PING']);
    } on Object {
      await client.close();
      rethrow;
    }
    return client;
  }

  /// Turns this connection into a subscriber: every array the server sends
  /// is handed to [onMessage] instead of being matched to a command, and
  /// [onClosed] is told when the connection goes. Subscribe with [send], which
  /// waits for no reply, because a subscribed connection answers with a stream
  /// of messages rather than one reply per command.
  ///
  /// Use a connection of its own: Redis refuses ordinary commands on one that
  /// is subscribed.
  void listenForPushes({
    required void Function(List<Object?> message) onMessage,
    required void Function(String reason) onClosed,
  }) {
    _onPush = onMessage;
    _onClosed = onClosed;
    if (_closed) onClosed('connection closed');
  }

  void _failAll(String reason) {
    _closed = true;
    _onClosed?.call(reason);
    for (final completer in _pending) {
      if (!completer.isCompleted) {
        completer.completeError(DVRedisException(reason));
      }
    }
    _pending.clear();
  }

  static List<int> _encode(List<String> parts) {
    // Encoded as bytes throughout: a value's UTF-8 length and its string
    // length differ, and RESP counts bytes.
    final bytes = <int>[];
    bytes.addAll(utf8.encode('*${parts.length}\r\n'));
    for (final part in parts) {
      final encoded = utf8.encode(part);
      bytes.addAll(utf8.encode('\$${encoded.length}\r\n'));
      bytes.addAll(encoded);
      bytes.addAll(const <int>[13, 10]);
    }
    return bytes;
  }

  /// Sends one command and returns its reply.
  Future<Object?> command(List<String> parts) {
    if (_closed) {
      return Future<Object?>.error(const DVRedisException('connection closed'));
    }
    final completer = Completer<Object?>();
    _pending.add(completer);
    _connection.write(_encode(parts));
    return completer.future;
  }

  /// Sends one command and does not wait for a reply: for SUBSCRIBE on a
  /// connection [listenForPushes] is listening on.
  void send(List<String> parts) {
    if (_closed) throw const DVRedisException('connection closed');
    _connection.write(_encode(parts));
  }

  void _drain() {
    while (_pending.isNotEmpty || _onPush != null) {
      final parsed = _tryParse(0);
      if (parsed == null) return;
      _buffer.removeRange(0, parsed.consumed);
      final push = _onPush;
      if (push != null) {
        final Object? message = parsed.value;
        if (message is List<Object?>) push(message);
        continue;
      }
      final completer = _pending.removeAt(0);
      final value = parsed.value;
      if (value is DVRedisException) {
        completer.completeError(value);
      } else {
        completer.complete(value);
      }
    }
  }

  /// Parses one reply starting at [start], or null when incomplete.
  ({Object? value, int consumed})? _tryParse(int start) {
    if (start >= _buffer.length) return null;
    final lineEnd = _findCrlf(start + 1);
    if (lineEnd == null) return null;
    final line = utf8.decode(_buffer.sublist(start + 1, lineEnd));
    final afterLine = lineEnd + 2;

    switch (_buffer[start]) {
      case 0x2B: // + simple string
        return (value: line, consumed: afterLine - start);
      case 0x2D: // - error
        return (value: DVRedisException(line), consumed: afterLine - start);
      case 0x3A: // : integer
        return (value: int.parse(line), consumed: afterLine - start);
      case 0x24: // $ bulk string
        final length = int.parse(line);
        if (length == -1) return (value: null, consumed: afterLine - start);
        if (_buffer.length < afterLine + length + 2) return null;
        final value =
            utf8.decode(_buffer.sublist(afterLine, afterLine + length));
        return (value: value, consumed: afterLine + length + 2 - start);
      case 0x2A: // * array
        final count = int.parse(line);
        if (count == -1) return (value: null, consumed: afterLine - start);
        final items = <Object?>[];
        var cursor = afterLine;
        for (var i = 0; i < count; i++) {
          final item = _tryParse(cursor);
          if (item == null) return null;
          items.add(item.value);
          cursor += item.consumed;
        }
        return (value: items, consumed: cursor - start);
      default:
        throw DVRedisException(
          'Unsupported RESP type byte ${_buffer[start]}.',
        );
    }
  }

  int? _findCrlf(int from) {
    for (var i = from; i + 1 < _buffer.length; i++) {
      if (_buffer[i] == 13 && _buffer[i + 1] == 10) return i;
    }
    return null;
  }

  Future<void> close() {
    _closed = true;
    return _connection.close();
  }
}

/// `DV.Cache` on Redis (or Valkey).
///
/// Values are JSON-wrapped the way [DVDatabaseCacheAdapter] wraps them, so
/// the two adapters are interchangeable. Redis expires keys natively:
/// [purgeExpired] therefore has nothing to reclaim and reports zero.
class DVRedisCacheAdapter
    implements DVCacheAdapter, DVAtomicCacheAdapter, DVCountingCacheAdapter {
  final DVRedisClient client;

  /// Prefix isolating this application's keys in a shared Redis.
  final String keyPrefix;

  DVRedisCacheAdapter(this.client, {this.keyPrefix = 'dartvel:'});

  /// Connects to the Redis at [url],
  /// `redis://[[user]:password@]host[:port][/database]`, authenticating and
  /// selecting the database the url names.
  ///
  /// How an application switches `DV.Cache` to Redis in code:
  /// `DV.Cache.withAdapter(await DVRedisCacheAdapter.connect(url))`. Read the
  /// url from the environment rather than writing a password into source.
  ///
  /// A url it cannot use is an [ArgumentError] before anything connects, and
  /// the error never repeats the url, which may carry a password. `rediss://`
  /// is refused: this client has no TLS, and sending a password in the clear
  /// to a server that expects TLS is worse than not connecting.
  static Future<DVRedisCacheAdapter> connect(
    String url, {
    String keyPrefix = 'dartvel:',
    DVRedisConnect? connector,
  }) async {
    final DVRedisClient client =
        await DVRedisClient.openUrl(url, connector: connector);
    return DVRedisCacheAdapter(client, keyPrefix: keyPrefix);
  }

  String _k(String key) => '$keyPrefix$key';

  @override
  Future<Object?> read(String key) async {
    final raw = await client.command(<String>['GET', _k(key)]);
    if (raw is! String) return null;
    final decoded = jsonDecode(raw);
    return decoded is Map<String, Object?> ? decoded['v'] : null;
  }

  @override
  Future<void> write(String key, Object? value, Duration? ttl) async {
    await client.command(<String>[
      'SET',
      _k(key),
      jsonEncode(<String, Object?>{'v': value}),
      if (ttl != null) ...<String>['PX', '${ttl.inMilliseconds}'],
    ]);
  }

  @override
  Future<bool> writeIfAbsent(String key, Object? value, Duration? ttl) async {
    // SET NX is Redis's compare-and-set for absence — the atomic primitive
    // the spec requires from a distributed provider before locks count.
    final reply = await client.command(<String>[
      'SET',
      _k(key),
      jsonEncode(<String, Object?>{'v': value}),
      'NX',
      if (ttl != null) ...<String>['PX', '${ttl.inMilliseconds}'],
    ]);
    return reply == 'OK';
  }

  @override
  Future<int> increment(String key, {int by = 1, Duration? ttl}) async {
    // INCRBY is the server's own addition, which is the whole point: two
    // instances that read, add and write back lose the hits in between, and
    // a rate limit built on that lets more through than it says.
    //
    // The counter is a bare number rather than the `{"v": ...}` envelope
    // `write` uses, because Redis can only add to a number. Read it back
    // through this, not through `read`.
    final Object? reply = await client.command(<String>[
      'INCRBY',
      _k(key),
      '$by',
    ]);
    final int count =
        reply is int ? reply : int.tryParse('$reply') ?? by;
    if (ttl != null) {
      // On every hit, not only the first. A PEXPIRE that is skipped because
      // the process died between INCRBY and here leaves a counter with no
      // expiry, and the caller it belongs to is then over the limit for
      // ever. Callers put the window in the key, so re-arming the expiry
      // cannot extend a window either.
      await client.command(<String>[
        'PEXPIRE',
        _k(key),
        '${ttl.inMilliseconds}',
      ]);
    }
    return count;
  }

  @override
  Future<void> delete(String key) async {
    await client.command(<String>['DEL', _k(key)]);
  }

  @override
  Future<void> clear() async {
    // Only this application's keys — FLUSHDB would take the whole database,
    // including whatever else shares the server.
    var cursor = '0';
    do {
      final reply = await client.command(
        <String>['SCAN', cursor, 'MATCH', '$keyPrefix*', 'COUNT', '500'],
      ) as List<Object?>;
      cursor = reply[0]! as String;
      final keys = (reply[1]! as List<Object?>).cast<String>();
      if (keys.isNotEmpty) {
        await client.command(<String>['DEL', ...keys]);
      }
    } while (cursor != '0');
  }

  @override
  Future<int> purgeExpired() async => 0;
}
