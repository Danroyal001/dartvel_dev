// A real redis-server, started for one test file on a port nothing else uses.
//
// The Redis tests do not share the Redis on 6379: this server is private to
// the test run, holds nothing on disk, and is stopped by its own process id.
import 'dart:async';
import 'dart:io';

/// A running throwaway Redis, or null from [LocalRedis.start] when this
/// machine has no `redis-server` binary.
final class LocalRedis {
  LocalRedis._(this._process, this.port);

  final Process _process;

  /// The port it listens on, on 127.0.0.1.
  final int port;

  String get url => 'redis://127.0.0.1:$port';

  /// Starts `redis-server` on a free port and waits until it answers.
  static Future<LocalRedis?> start() async {
    final ServerSocket probe = await ServerSocket.bind(
      InternetAddress.loopbackIPv4,
      0,
    );
    final int port = probe.port;
    await probe.close();
    final Process process;
    try {
      process = await Process.start('redis-server', <String>[
        '--port',
        '$port',
        '--bind',
        '127.0.0.1',
        '--save',
        '',
        '--appendonly',
        'no',
      ]);
    } on ProcessException {
      return null;
    }
    unawaited(process.stdout.drain<void>());
    unawaited(process.stderr.drain<void>());
    final LocalRedis redis = LocalRedis._(process, port);
    final DateTime giveUp = DateTime.now().add(const Duration(seconds: 10));
    while (DateTime.now().isBefore(giveUp)) {
      try {
        final Socket socket = await Socket.connect(
          '127.0.0.1',
          port,
          timeout: const Duration(milliseconds: 200),
        );
        await socket.close();
        return redis;
      } on SocketException {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
    }
    process.kill();
    throw StateError('redis-server did not start on port $port');
  }

  /// Stops it, by its own process id.
  Future<void> stop() async {
    _process.kill();
    await _process.exitCode;
  }
}
