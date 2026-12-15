/// `dartvel.sessions` in pubspec.yaml: where sessions are kept.
///
/// ```yaml
/// dartvel:
///   sessions:
///     driver: redis         # memory | database | redis
///     url: ${REDIS_URL}     # redis only; an environment variable
///     prefix: "shop:"       # redis only; default "dartvel:" (keys are then
///                           # shop:session:...)
/// ```
///
/// With no block, sessions live in the process's database when it has one and
/// in memory when it has none. Read twice through [DVSessionsConfig.read]: by
/// the build, which refuses a block it cannot honour (`DV-SESSION-005`,
/// `006`), and by the generated server at startup, which opens the store and
/// refuses to start when it cannot (`DV-SESSION-007`). One reader means the
/// build and the running process cannot disagree about what a key means.
///
/// Choosing the driver is configuration rather than code on purpose, as the
/// cache's is: the store and the Redis client are how the framework keeps a
/// session, not things an application constructs.
library dartvel_core.auth.sessions_config;

import '../cache/redis.dart';
import '../database/adapter.dart' show DVDatabaseAdapter;
import '../process/process_configuration.dart' show DVProcessConfigurationError;
import '../secrets/secrets.dart' show DVSecrets;
import 'sessions.dart';

/// The drivers `dartvel.sessions.driver` can name.
enum DVSessionDriver {
  /// This process's memory: right for one process, and gone on restart.
  memory,

  /// A table in the database this deployment's processes share.
  database,

  /// Redis, or Valkey.
  redis,
}

/// A `dartvel.sessions` block Dartvel cannot honour, found by the build.
final class DVSessionsConfigException implements Exception {
  const DVSessionsConfigException(this.code, this.message);

  /// `DV-SESSION-005` or `DV-SESSION-006`.
  final String code;

  final String message;

  @override
  String toString() => '$code: $message';
}

/// A read `dartvel.sessions` block.
final class DVSessionsConfig {
  const DVSessionsConfig._({
    required this.driver,
    this.url,
    this.prefix,
    this.table,
  });

  final DVSessionDriver driver;

  /// The url as written: a literal without credentials, or `${NAME}`.
  final String? url;

  /// What this application's keys start with on a shared Redis.
  final String? prefix;

  /// The table a database driver keeps sessions in.
  final String? table;

  static final RegExp _reference = RegExp(r'^\$\{([A-Za-z_][A-Za-z0-9_]*)\}$');

  static const Map<DVSessionDriver, Set<String>> _keys =
      <DVSessionDriver, Set<String>>{
        DVSessionDriver.memory: <String>{'driver'},
        DVSessionDriver.database: <String>{'driver', 'table'},
        DVSessionDriver.redis: <String>{'driver', 'url', 'prefix'},
      };

  /// The environment variable [url] names, or null when it is a literal.
  String? get urlVariable =>
      url == null ? null : _reference.firstMatch(url!)?.group(1);

  /// Reads [block], the value of `dartvel.sessions`. Null when there is none.
  ///
  /// Throws [DVSessionsConfigException] for a driver or key Dartvel does not
  /// have, or a Redis driver with no usable url (`DV-SESSION-005`), and for a
  /// password written out in pubspec.yaml rather than read from the
  /// environment (`DV-SESSION-006`).
  static DVSessionsConfig? read(Object? block) {
    if (block == null) return null;
    final String accepted =
        DVSessionDriver.values.map((DVSessionDriver d) => d.name).join(', ');
    if (block is! Map) {
      throw DVSessionsConfigException(
        'DV-SESSION-005',
        'dartvel.sessions must be a map with a driver, not "$block".',
      );
    }
    final Object? written = block['driver'];
    if (written == null) {
      throw DVSessionsConfigException(
        'DV-SESSION-005',
        'dartvel.sessions names no driver. Accepted: $accepted.',
      );
    }
    final DVSessionDriver? driver = DVSessionDriver.values
        .where((DVSessionDriver d) => d.name == '$written'.trim())
        .firstOrNull;
    if (driver == null) {
      throw DVSessionsConfigException(
        'DV-SESSION-005',
        'dartvel.sessions.driver: "$written" is not a driver Dartvel has. '
            'Accepted: $accepted.',
      );
    }
    final Set<String> allowed = _keys[driver]!;
    for (final Object? key in block.keys) {
      if (!allowed.contains('$key')) {
        throw DVSessionsConfigException(
          'DV-SESSION-005',
          'dartvel.sessions.$key is not something the ${driver.name} driver '
              'takes. It takes: ${allowed.join(', ')}.',
        );
      }
    }
    String? text(String key) {
      final Object? value = block[key];
      if (value == null) return null;
      final String trimmed = '$value'.trim();
      if (trimmed.isEmpty) {
        throw DVSessionsConfigException(
          'DV-SESSION-005',
          'dartvel.sessions.$key is empty.',
        );
      }
      return trimmed;
    }

    final String? url = text('url');
    final String? prefix = text('prefix');
    final String? table = text('table');
    if (driver == DVSessionDriver.redis) {
      if (url == null) {
        throw const DVSessionsConfigException(
          'DV-SESSION-005',
          r'dartvel.sessions.driver: redis needs a url, such as url: ${REDIS_URL}. '
              'Without one each server would keep sessions of its own and a '
              'person would be signed out whenever they reached another.',
        );
      }
      if (url.startsWith(r'${')) {
        if (!_reference.hasMatch(url)) {
          throw DVSessionsConfigException(
            'DV-SESSION-005',
            'dartvel.sessions.url: "$url" is not an environment reference. '
                r'Write ${NAME}, with NAME the variable holding the url.',
          );
        }
      } else {
        _checkUrl(url, atBuild: true);
      }
    }
    if (table != null && !RegExp(r'^[A-Za-z_][A-Za-z0-9_]*$').hasMatch(table)) {
      throw DVSessionsConfigException(
        'DV-SESSION-005',
        'dartvel.sessions.table: "$table" is not a plain table name.',
      );
    }
    return DVSessionsConfig._(
      driver: driver,
      url: url,
      prefix: prefix,
      table: table,
    );
  }

  /// Never repeats a url that carries a password: it would land in a build
  /// log or a crash report.
  static Uri _checkUrl(String url, {required bool atBuild}) {
    final String where =
        atBuild ? 'dartvel.sessions.url' : 'The url dartvel.sessions.url reads';
    final Uri? uri = Uri.tryParse(url);
    if (uri == null || uri.host.isEmpty) {
      throw DVSessionsConfigException(
        'DV-SESSION-005',
        '$where is not a redis:// url with a host.',
      );
    }
    if (uri.scheme == 'rediss') {
      throw DVSessionsConfigException(
        'DV-SESSION-005',
        '$where uses rediss://, and Dartvel\'s Redis client has no TLS. It is '
            'refused rather than sent in the clear; reach Redis over a '
            'private network or a TLS tunnel with redis://.',
      );
    }
    if (uri.scheme != 'redis') {
      throw DVSessionsConfigException(
        'DV-SESSION-005',
        '$where must be a redis:// url, not ${uri.scheme}://.',
      );
    }
    final String userInfo = uri.userInfo;
    if (atBuild &&
        userInfo.contains(':') &&
        userInfo.substring(userInfo.indexOf(':') + 1).isNotEmpty) {
      throw const DVSessionsConfigException(
        'DV-SESSION-006',
        'dartvel.sessions.url has a password written into pubspec.yaml, which '
            'is committed and shipped. Put the url in an environment '
            r'variable and write url: ${REDIS_URL}.',
      );
    }
    final String path = uri.path.replaceFirst('/', '');
    if (path.isNotEmpty && int.tryParse(path) == null) {
      throw DVSessionsConfigException(
        'DV-SESSION-005',
        '$where names database "$path"; a Redis database is a number.',
      );
    }
    return uri;
  }

  /// This block as the map it was read from, for the generated server to
  /// carry and read again at startup.
  Map<String, Object?> toMap() => <String, Object?>{
    'driver': driver.name,
    if (url != null) 'url': url,
    if (prefix != null) 'prefix': prefix,
    if (table != null) 'table': table,
  };

  /// Opens the store this block names.
  ///
  /// [database] is the database this process shares with the rest of its
  /// deployment, which a database driver needs; [read] looks up the variable
  /// a `${NAME}` url names, `DV.Secrets` by default.
  ///
  /// Throws [DVProcessConfigurationError] with `DV-SESSION-007` when the url
  /// is unset, unusable or unreachable, or a database driver has no database.
  /// A process that believed it shared its sessions while keeping its own
  /// would sign people out at random, so it does not start.
  Future<DVSessionStore> open({
    required DVDatabaseAdapter? database,
    String? Function(String key)? read,
    DVRedisConnect? redisConnector,
  }) async {
    switch (driver) {
      case DVSessionDriver.memory:
        return DVMemorySessionStore();
      case DVSessionDriver.database:
        if (database == null) {
          throw const DVProcessConfigurationError(
            'DV-SESSION-007: dartvel.sessions.driver is database and this '
            'process shares no database: DATABASE_URL is not set. Set it, or '
            'choose another driver.',
          );
        }
        return table == null
            ? DVDatabaseSessionStore(database)
            : DVDatabaseSessionStore(database, table: table!);
      case DVSessionDriver.redis:
        final Uri uri = _resolve(read ?? const DVSecrets().maybeGet);
        try {
          final DVRedisClient client = await DVRedisClient.openUrl(
            uri.toString(),
            connector: redisConnector,
          ).timeout(const Duration(seconds: 10));
          return DVRedisSessionStore(
            client,
            keyPrefix: '${prefix ?? 'dartvel:'}session:',
          );
        } on Object catch (error) {
          throw DVProcessConfigurationError(
            'DV-SESSION-007: dartvel.sessions could not open redis at '
            '${uri.host}:${uri.hasPort ? uri.port : 6379} '
            '(${error.runtimeType}${error is DVRedisException ? ': ${error.message}' : ''}). '
            'The server does not start on sessions of its own instead.',
          );
        }
    }
  }

  Uri _resolve(String? Function(String key) read) {
    final String? variable = urlVariable;
    String? value = url;
    if (variable != null) {
      value = read(variable)?.trim();
      if (value == null || value.isEmpty) {
        throw DVProcessConfigurationError(
          'DV-SESSION-007: dartvel.sessions.url reads $variable, which is not '
          'set. Set it to the redis url, in the environment or in .env.',
        );
      }
    }
    try {
      return _checkUrl(value!, atBuild: false);
    } on DVSessionsConfigException catch (error) {
      throw DVProcessConfigurationError(
        'DV-SESSION-007: ${variable ?? 'dartvel.sessions.url'}: ${error.message}',
      );
    }
  }
}
