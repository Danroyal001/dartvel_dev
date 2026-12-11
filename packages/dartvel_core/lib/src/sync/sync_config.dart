/// `dartvel.sync` in pubspec.yaml: how model changes and presence reach the
/// other instances of an application.
///
/// ```yaml
/// dartvel:
///   sync:
///     driver: redis         # memory | redis
///     url: ${REDIS_URL}     # redis only; an environment variable
///     prefix: "shop:"       # redis only; default "dartvel:"
/// ```
///
/// With no block, a change reaches the watchers of the process that saved it
/// and no other, which is right for one instance. Read twice through
/// [DVSyncConfig.read]: by the build, which refuses a block it cannot honour
/// (`DV-SYNC-002`, `003`), and by the generated server at startup, which
/// connects and refuses to start when it cannot (`DV-SYNC-004`): an instance
/// that believed it shared changes while it did not would show one person's
/// save to nobody else, and nothing would say so.
///
/// Choosing the driver is configuration rather than code, as the cache's is:
/// the carrier is how the framework delivers, not something an application
/// constructs.
library dartvel_core.sync.sync_config;

import '../cache/redis.dart';
import '../process/process_configuration.dart' show DVProcessConfigurationError;
import '../secrets/secrets.dart' show DVSecrets;
import 'model_sync.dart';
import 'presence.dart';
import 'redis_fanout.dart';

/// The drivers `dartvel.sync.driver` can name.
enum DVSyncDriver {
  /// This process only. The default, and right for one instance.
  memory,

  /// Redis or Valkey pub/sub, shared by every instance.
  redis,
}

/// A `dartvel.sync` block Dartvel cannot honour, found by the build.
final class DVSyncConfigException implements Exception {
  const DVSyncConfigException(this.code, this.message);

  /// `DV-SYNC-002` or `DV-SYNC-003`.
  final String code;

  final String message;

  @override
  String toString() => '$code: $message';
}

/// A read `dartvel.sync` block.
final class DVSyncConfig {
  const DVSyncConfig._({required this.driver, this.url, this.prefix});

  final DVSyncDriver driver;

  /// The url as written: a literal without credentials, or `${NAME}`.
  final String? url;

  /// What this application's channels start with on a shared Redis.
  final String? prefix;

  static final RegExp _reference = RegExp(r'^\$\{([A-Za-z_][A-Za-z0-9_]*)\}$');

  static const Map<DVSyncDriver, Set<String>> _keys =
      <DVSyncDriver, Set<String>>{
        DVSyncDriver.memory: <String>{'driver'},
        DVSyncDriver.redis: <String>{'driver', 'url', 'prefix'},
      };

  /// The environment variable [url] names, or null when it is a literal.
  String? get urlVariable =>
      url == null ? null : _reference.firstMatch(url!)?.group(1);

  /// Reads [block], the value of `dartvel.sync`. Null when there is none.
  ///
  /// Throws [DVSyncConfigException] for a driver or key Dartvel does not
  /// have, or a Redis driver with no usable url (`DV-SYNC-002`), and for a
  /// password written out in pubspec.yaml rather than read from the
  /// environment (`DV-SYNC-003`).
  static DVSyncConfig? read(Object? block) {
    if (block == null) return null;
    final String accepted =
        DVSyncDriver.values.map((DVSyncDriver d) => d.name).join(', ');
    if (block is! Map) {
      throw DVSyncConfigException(
        'DV-SYNC-002',
        'dartvel.sync must be a map with a driver, not "$block".',
      );
    }
    final Object? written = block['driver'];
    if (written == null) {
      throw DVSyncConfigException(
        'DV-SYNC-002',
        'dartvel.sync names no driver. Accepted: $accepted.',
      );
    }
    final DVSyncDriver? driver = DVSyncDriver.values
        .where((DVSyncDriver d) => d.name == '$written'.trim())
        .firstOrNull;
    if (driver == null) {
      throw DVSyncConfigException(
        'DV-SYNC-002',
        'dartvel.sync.driver: "$written" is not a driver Dartvel has. '
            'Accepted: $accepted.',
      );
    }
    final Set<String> allowed = _keys[driver]!;
    for (final Object? key in block.keys) {
      if (!allowed.contains('$key')) {
        throw DVSyncConfigException(
          'DV-SYNC-002',
          'dartvel.sync.$key is not something the ${driver.name} driver '
              'takes. It takes: ${allowed.join(', ')}.',
        );
      }
    }
    String? text(String key) {
      final Object? value = block[key];
      if (value == null) return null;
      final String trimmed = '$value'.trim();
      if (trimmed.isEmpty) {
        throw DVSyncConfigException(
          'DV-SYNC-002',
          'dartvel.sync.$key is empty.',
        );
      }
      return trimmed;
    }

    final String? url = text('url');
    final String? prefix = text('prefix');
    if (driver == DVSyncDriver.redis) {
      if (url == null) {
        throw const DVSyncConfigException(
          'DV-SYNC-002',
          r'dartvel.sync.driver: redis needs a url, such as url: ${REDIS_URL}. '
              'Without one each instance would keep its changes to itself.',
        );
      }
      if (url.startsWith(r'${')) {
        if (!_reference.hasMatch(url)) {
          throw DVSyncConfigException(
            'DV-SYNC-002',
            'dartvel.sync.url: "$url" is not an environment reference. '
                r'Write ${NAME}, with NAME the variable holding the url.',
          );
        }
      } else {
        _checkUrl(url, atBuild: true);
      }
    }
    return DVSyncConfig._(driver: driver, url: url, prefix: prefix);
  }

  /// Never repeats a url that carries a password: it would land in a build
  /// log or a crash report.
  static Uri _checkUrl(String url, {required bool atBuild}) {
    final String where =
        atBuild ? 'dartvel.sync.url' : 'The url dartvel.sync.url reads';
    final Uri? uri = Uri.tryParse(url);
    if (uri == null || uri.host.isEmpty) {
      throw DVSyncConfigException(
        'DV-SYNC-002',
        '$where is not a redis:// url with a host.',
      );
    }
    if (uri.scheme == 'rediss') {
      throw DVSyncConfigException(
        'DV-SYNC-002',
        '$where uses rediss://, and Dartvel\'s Redis client has no TLS. It is '
            'refused rather than sent in the clear; reach Redis over a '
            'private network or a TLS tunnel with redis://.',
      );
    }
    if (uri.scheme != 'redis') {
      throw DVSyncConfigException(
        'DV-SYNC-002',
        '$where must be a redis:// url, not ${uri.scheme}://.',
      );
    }
    final String userInfo = uri.userInfo;
    if (atBuild &&
        userInfo.contains(':') &&
        userInfo.substring(userInfo.indexOf(':') + 1).isNotEmpty) {
      throw const DVSyncConfigException(
        'DV-SYNC-003',
        'dartvel.sync.url has a password written into pubspec.yaml, which is '
            'committed and shipped. Put the url in an environment variable '
            r'and write url: ${REDIS_URL}.',
      );
    }
    final String path = uri.path.replaceFirst('/', '');
    if (path.isNotEmpty && int.tryParse(path) == null) {
      throw DVSyncConfigException(
        'DV-SYNC-002',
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
  };

  /// Connects the carrier and gives it to [DVModelSync] and [DVPresence].
  /// Answers it, or null for the memory driver, so the caller can close it.
  ///
  /// [read] looks up the variable a `${NAME}` url names, `DV.Secrets` by
  /// default. Throws [DVProcessConfigurationError] with `DV-SYNC-004` when
  /// the url is unset, unusable or unreachable.
  Future<DVRedisFanout?> install({
    String? Function(String key)? read,
    DVRedisConnect? redisConnector,
  }) async {
    if (driver == DVSyncDriver.memory) return null;
    final Uri uri = _resolve(read ?? const DVSecrets().maybeGet);
    try {
      final DVRedisFanout fanout = await DVRedisFanout.connect(
        uri.toString(),
        prefix: prefix ?? 'dartvel:',
        connector: redisConnector,
      ).timeout(const Duration(seconds: 10));
      DVModelSync.useTransport(fanout.models);
      DVPresence.useTransport(fanout.presence);
      return fanout;
    } on Object catch (error) {
      throw DVProcessConfigurationError(
        'DV-SYNC-004: dartvel.sync could not connect to redis at '
        '${uri.host}:${uri.hasPort ? uri.port : 6379} '
        '(${error.runtimeType}${error is DVRedisException ? ': ${error.message}' : ''}). '
        'The server does not start sharing nothing instead.',
      );
    }
  }

  Uri _resolve(String? Function(String key) read) {
    final String? variable = urlVariable;
    String? value = url;
    if (variable != null) {
      value = read(variable)?.trim();
      if (value == null || value.isEmpty) {
        throw DVProcessConfigurationError(
          'DV-SYNC-004: dartvel.sync.url reads $variable, which is not set. '
          'Set it to the redis url, in the environment or in .env.',
        );
      }
    }
    try {
      return _checkUrl(value!, atBuild: false);
    } on DVSyncConfigException catch (error) {
      throw DVProcessConfigurationError(
        'DV-SYNC-004: ${variable ?? 'dartvel.sync.url'}: ${error.message}',
      );
    }
  }
}
