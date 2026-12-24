/// Signed routes: a temporary link to any route of the application, with an
/// expiry and, when asked, a single use.
///
/// An e-mail verification link, a password reset, a preview of an unpublished
/// page, a one-time download: each is a route plus an expiry plus a signature.
/// The alternative every application writes is a token model with its own
/// table, its own cleanup job and its own replay bug. This is the one copy.
///
/// ```dart
/// final String link = DV.FileStorage.signedRoute(
///   '/verify-email?token=$id',
///   expires: const Duration(hours: 24),
///   once: true,
/// );
/// ```
///
/// What a link carries, besides the route's own query:
///
/// * `dv_exp`, the expiry in Unix seconds;
/// * `dv_kid`, which signing key made it, so a key can be rotated while links
///   made under the old one still work until they expire;
/// * `dv_nonce`, for a single-use link: 128 random bits that make each such
///   link its own, so two links to one route are spent separately;
/// * `dv_sig`, HMAC-SHA-256 over the method, the path and every other query
///   parameter, sorted. Changing, adding or removing anything breaks it.
///
/// Verification answers a reason ([DVSignedRouteFailure]) and the HTTP layer
/// must not pass that reason on: telling "expired" from "forged" from "used"
/// is an oracle. The order is fixed so that nothing is learned or spent by a
/// request that has not proved it holds the key: shape, key, signature,
/// expiry, and only then the single-use claim.
///
/// A single-use link is spent by recording a hash of its nonce until the link
/// would have expired -- no longer, since after that the expiry refuses it.
/// The record is in the application's database when it has one, so every
/// process sees it, and claimed atomically so of any number of simultaneous
/// requests exactly one succeeds.
library dartvel_core.auth.signed_routes;

import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart' as crypto;

import '../database/adapter.dart' show DVDatabaseAdapter;
import '../database/framework_tables.dart';
import '../tenancy/tenants.dart' show DVTenants;
import 'secret_hash.dart';

final RegExp _keyId = RegExp(r'^[A-Za-z0-9_-]{1,32}$');

/// One signing key: an id that goes in a link, and the secret that never does.
class DVSigningKey {
  /// [secret] must be at least [minimumSecretLength] characters, and [id] a
  /// short token of letters, digits, `_` and `-`, since it is written into
  /// URLs.
  DVSigningKey({required this.id, required this.secret}) {
    if (!_keyId.hasMatch(id)) {
      throw ArgumentError.value(
        id,
        'id',
        'A signing key id is 1 to 32 letters, digits, "_" or "-".',
      );
    }
    if (secret.length < minimumSecretLength) {
      throw ArgumentError.value(
        '(hidden)',
        'secret',
        'A signing secret is at least $minimumSecretLength characters; '
            'generate one with 32 random bytes.',
      );
    }
  }

  /// Shorter than this is guessable offline from one captured link.
  static const int minimumSecretLength = 32;

  final String id;
  final String secret;

  /// A fresh key from the platform's secure random source.
  factory DVSigningKey.random(String id, {Random? random}) =>
      DVSigningKey(id: id, secret: DVSecretHash.token(random ?? Random.secure(), 32));

  @override
  String toString() => 'DVSigningKey($id)';
}

/// The keys a process signs and verifies with: one current key, which signs,
/// and any number of retired ones, which only verify.
class DVSigningKeys {
  DVSigningKeys({
    required this.current,
    Iterable<DVSigningKey> retired = const <DVSigningKey>[],
  }) : _retired = List<DVSigningKey>.unmodifiable(retired) {
    final Set<String> seen = <String>{current.id};
    for (final DVSigningKey key in _retired) {
      if (!seen.add(key.id)) {
        throw ArgumentError.value(key.id, 'retired', 'Two signing keys share an id.');
      }
    }
  }

  /// One key.
  DVSigningKeys.single(String secret, {String id = 'k1'})
      : this(current: DVSigningKey(id: id, secret: secret));

  /// The variable the generated server reads.
  static const String environmentVariable = 'DARTVEL_SIGNING_KEYS';

  /// The key that signs.
  final DVSigningKey current;

  final List<DVSigningKey> _retired;

  /// Keys that still verify but no longer sign.
  List<DVSigningKey> get retired => _retired;

  /// The key called [id], current or retired, or null.
  DVSigningKey? find(String id) {
    if (id == current.id) return current;
    for (final DVSigningKey key in _retired) {
      if (key.id == id) return key;
    }
    return null;
  }

  /// These keys with [next] signing from now on and the present key retired,
  /// so links made a moment ago still verify. Throws [ArgumentError] when
  /// [next] reuses an id.
  DVSigningKeys rotate(DVSigningKey next) {
    if (find(next.id) != null) {
      throw ArgumentError.value(next.id, 'next', 'That key id is already in use.');
    }
    return DVSigningKeys(current: next, retired: <DVSigningKey>[current, ..._retired]);
  }

  /// The keys `DARTVEL_SIGNING_KEYS` names, or null when it is unset.
  ///
  /// A comma-separated list of `id:secret`, the first current and the rest
  /// retired; a single bare secret is one key called `k1`. Throws
  /// [StateError] naming the variable for a key that is too weak or an id
  /// used twice -- a server that carried on with a weak key would sign links
  /// anybody could forge.
  static DVSigningKeys? fromEnvironment(Map<String, String> environment) {
    final String? raw = environment[environmentVariable]?.trim();
    if (raw == null || raw.isEmpty) return null;
    final List<DVSigningKey> keys = <DVSigningKey>[];
    try {
      for (final String entry in raw.split(',')) {
        final String text = entry.trim();
        if (text.isEmpty) continue;
        final int colon = text.indexOf(':');
        keys.add(colon < 0
            ? DVSigningKey(id: 'k1', secret: text)
            : DVSigningKey(
                id: text.substring(0, colon),
                secret: text.substring(colon + 1),
              ));
      }
      if (keys.isEmpty) return null;
      return DVSigningKeys(current: keys.first, retired: keys.skip(1));
    } on ArgumentError catch (error) {
      throw StateError('$environmentVariable is not usable: ${error.message} '
          'Set it to "id:secret" with a secret of at least '
          '${DVSigningKey.minimumSecretLength} characters; more keys after '
          'commas are retired keys that still verify.');
    }
  }

  @override
  String toString() =>
      'DVSigningKeys(current: ${current.id}, retired: ${_retired.map((DVSigningKey k) => k.id).join(', ')})';
}

/// Signing keys kept in the application's database, for a deployment that
/// would rather not manage an environment variable.
///
/// Made on first use, shared by every process, and rotated in place. The
/// secrets are in the database in the clear, because a signature needs the
/// secret itself -- a database dump forges links, so a deployment that cares
/// sets `DARTVEL_SIGNING_KEYS` instead.
class DVDatabaseSigningKeys {
  DVDatabaseSigningKeys(this.database, {this.table = 'dv_signing_keys', Random? random})
      : _random = random ?? Random.secure();

  final DVDatabaseAdapter database;
  final String table;
  final Random _random;

  Future<void>? _ready;

  Future<void> _ensure() => _ready ??= dvEnsureFrameworkTable(
        database,
        'CREATE TABLE IF NOT EXISTS $table ('
        'key_id VARCHAR(32) PRIMARY KEY, secret VARCHAR(128) NOT NULL, '
        'created_at BIGINT NOT NULL)',
      );

  /// The keys, making the first one when there are none.
  Future<DVSigningKeys> load() async {
    await _ensure();
    DVSigningKeys? keys = await _read();
    if (keys != null) return keys;
    try {
      await _insert();
    } on Object {
      // Another process made it first; read what it made.
    }
    keys = await _read();
    if (keys == null) {
      throw StateError('The signing keys could not be made in $table.');
    }
    return keys;
  }

  /// Makes a new current key and retires the present one, which still
  /// verifies. Answers the keys after.
  Future<DVSigningKeys> rotate() async {
    await _ensure();
    await _insert();
    return (await _read())!;
  }

  /// Stops a retired key verifying. Refuses the current one.
  Future<DVSigningKeys> retire(String id) async {
    final DVSigningKeys? keys = await _read();
    if (keys == null || keys.current.id == id) {
      throw ArgumentError.value(id, 'id', 'The current signing key cannot be retired.');
    }
    await database.execute('DELETE FROM $table WHERE key_id = ?', <Object?>[id]);
    return (await _read())!;
  }

  Future<void> _insert() async {
    // Strictly after the newest key, so "the newest is current" holds even
    // when two keys are made in the same millisecond.
    final List<Map<String, Object?>> newest = await database.query(
      'SELECT created_at FROM $table ORDER BY created_at DESC LIMIT 1',
    );
    final int latest = newest.isEmpty ? 0 : (newest.first['created_at'] as num).toInt();
    final int created = max(DateTime.now().toUtc().millisecondsSinceEpoch, latest + 1);
    final DVSigningKey key = DVSigningKey.random('k${created.toRadixString(36)}', random: _random);
    await database.execute(
      'INSERT INTO $table (key_id, secret, created_at) VALUES (?, ?, ?)',
      <Object?>[key.id, key.secret, created],
    );
  }

  Future<DVSigningKeys?> _read() async {
    final List<Map<String, Object?>> rows = await database.query(
      'SELECT key_id, secret, created_at FROM $table ORDER BY created_at DESC',
    );
    if (rows.isEmpty) return null;
    final List<DVSigningKey> keys = <DVSigningKey>[
      for (final Map<String, Object?> row in rows)
        DVSigningKey(id: '${row['key_id']}', secret: '${row['secret']}'),
    ];
    return DVSigningKeys(current: keys.first, retired: keys.skip(1));
  }
}

/// Why a link was refused. The HTTP layer answers all of these the same way.
enum DVSignedRouteFailure {
  /// Not a signed link: a parameter missing, repeated or unreadable.
  malformed,

  /// Made by a key this process does not hold.
  unknownKey,

  /// The signature does not match: forged, edited, or for another method.
  badSignature,

  /// Past its expiry.
  expired,

  /// A single-use link that was already followed.
  alreadyUsed,
}

/// The outcome of [DVSignedRoutes.verify].
class DVSignedRouteResult {
  const DVSignedRouteResult._valid({
    required String this.path,
    required this.parameters,
    required DateTime this.expiresAt,
    required this.once,
  }) : failure = null;

  const DVSignedRouteResult._failed(DVSignedRouteFailure this.failure)
      : path = null,
        parameters = const <String, String>{},
        expiresAt = null,
        once = false;

  bool get isValid => failure == null;

  /// Why it was refused, or null for a good link.
  final DVSignedRouteFailure? failure;

  /// The route's path, for a good link.
  final String? path;

  /// The route's own query parameters, without the ones a signature adds.
  final Map<String, String> parameters;

  final DateTime? expiresAt;

  /// Whether the link was single use.
  final bool once;

  @override
  String toString() => isValid ? 'DVSignedRouteResult($path)' : 'DVSignedRouteResult(${failure!.name})';
}

/// Where spent single-use links are recorded.
abstract class DVSignedRouteStore {
  /// Records [key] as spent until [until], answering whether this call is
  /// the one that spent it. Of any number of simultaneous calls with one key,
  /// exactly one answers true.
  Future<bool> claim(String key, {required DateTime until});

  /// Whether [key] has been claimed and its record is still kept.
  Future<bool> isClaimed(String key);

  /// Forgets records whose links have expired. Answers how many.
  Future<int> purge();
}

/// Spent links in this process's memory: one process, and tests.
class DVMemorySignedRouteStore implements DVSignedRouteStore {
  DVMemorySignedRouteStore({DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  final DateTime Function() _clock;
  final Map<String, DateTime> _records = <String, DateTime>{};

  int get recordCount => _records.length;

  Iterable<String> get recordKeys => _records.keys;

  @override
  Future<bool> claim(String key, {required DateTime until}) async {
    // No await between the check and the write: nothing else runs between.
    if (_records.containsKey(key)) return false;
    _records[key] = until;
    return true;
  }

  @override
  Future<bool> isClaimed(String key) async => _records.containsKey(key);

  @override
  Future<int> purge() async {
    final DateTime now = _clock();
    final List<String> due = <String>[
      for (final MapEntry<String, DateTime> e in _records.entries)
        if (!e.value.isAfter(now)) e.key,
    ];
    due.forEach(_records.remove);
    return due.length;
  }
}

/// Spent links in the application's database, so every process that serves
/// the application sees them.
///
/// The key is the table's primary key, so two processes claiming one link at
/// once cannot both insert it. Inside one process claims on one key are
/// serialised as well, for an adapter that does not enforce the key.
class DVDatabaseSignedRouteStore implements DVSignedRouteStore {
  DVDatabaseSignedRouteStore(
    this.database, {
    this.table = 'dv_signed_route_uses',
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final DVDatabaseAdapter database;
  final String table;
  final DateTime Function() _clock;

  Future<void>? _ready;

  static final Map<String, Future<void>> _inFlight = <String, Future<void>>{};

  Future<void> _ensure() => _ready ??= dvEnsureFrameworkTable(
        database,
        'CREATE TABLE IF NOT EXISTS $table ('
        'use_key VARCHAR(64) PRIMARY KEY, until_at BIGINT NOT NULL)',
      );

  @override
  Future<bool> claim(String key, {required DateTime until}) async {
    await _ensure();
    final String lock = '${identityHashCode(database)}:$table:$key';
    final Future<void> previous = _inFlight[lock] ?? Future<void>.value();
    final Completer<void> mine = Completer<void>();
    _inFlight[lock] = mine.future;
    try {
      await previous;
      final List<Map<String, Object?>> held = await database.query(
        'SELECT use_key FROM $table WHERE use_key = ?',
        <Object?>[key],
      );
      if (held.isNotEmpty) return false;
      try {
        await database.execute(
          'INSERT INTO $table (use_key, until_at) VALUES (?, ?)',
          <Object?>[key, until.toUtc().millisecondsSinceEpoch],
        );
        return true;
      } on Object {
        // Lost to another process between the read and the write.
        final List<Map<String, Object?>> now = await database.query(
          'SELECT use_key FROM $table WHERE use_key = ?',
          <Object?>[key],
        );
        if (now.isNotEmpty) return false;
        rethrow;
      }
    } finally {
      mine.complete();
      if (identical(_inFlight[lock], mine.future)) unawaited(_inFlight.remove(lock));
    }
  }

  @override
  Future<bool> isClaimed(String key) async {
    await _ensure();
    final List<Map<String, Object?>> rows = await database.query(
      'SELECT use_key FROM $table WHERE use_key = ?',
      <Object?>[key],
    );
    return rows.isNotEmpty;
  }

  @override
  Future<int> purge() async {
    await _ensure();
    return database.execute(
      'DELETE FROM $table WHERE until_at <= ?',
      <Object?>[_clock().toUtc().millisecondsSinceEpoch],
    );
  }
}

/// Signs routes and verifies signed links.
class DVSignedRoutes {
  DVSignedRoutes({
    required this.keys,
    DVSignedRouteStore? store,
    this.origin,
    this.maxLifetime = const Duration(days: 30),
    DateTime Function()? clock,
    Random? random,
  })  : store = store ?? DVMemorySignedRouteStore(clock: clock),
        _clock = clock ?? DateTime.now,
        _random = random ?? Random.secure();

  /// The query parameter holding the signature.
  static const String signatureParameter = 'dv_sig';

  /// The query parameter holding the expiry, Unix seconds.
  static const String expiresParameter = 'dv_exp';

  /// The query parameter naming the signing key.
  static const String keyParameter = 'dv_kid';

  /// The query parameter making a single-use link its own.
  static const String nonceParameter = 'dv_nonce';

  static const Set<String> _owned = <String>{
    signatureParameter,
    expiresParameter,
    keyParameter,
    nonceParameter,
  };

  /// The longest query a link is read with. A signed link is a few hundred
  /// bytes; reading a megabyte of parameters is somebody else's CPU budget.
  static const int maxQueryLength = 4096;

  final DVSigningKeys keys;
  final DVSignedRouteStore store;

  /// Scheme and host links are made under, so they are fit for an e-mail;
  /// without one a link is a path and a query.
  final Uri? origin;

  /// The longest a link may live. A link that outlives its recipient's
  /// interest is a credential nobody remembers issuing.
  final Duration maxLifetime;

  final DateTime Function() _clock;
  final Random _random;

  static DVSignedRoutes? _installed;

  /// The routes the framework signs with, installed by the generated server
  /// or by [install].
  static DVSignedRoutes get current =>
      _installed ??
      (throw StateError('No signing key is configured in this process, so a '
          'link cannot be signed or verified. Set '
          '${DVSigningKeys.environmentVariable} to "id:secret" with a secret '
          'of at least ${DVSigningKey.minimumSecretLength} characters, or '
          'call DVSignedRoutes.install.'));

  /// Whether [install] has been called.
  static bool get isInstalled => _installed != null;

  static void install(DVSignedRoutes routes) => _installed = routes;

  /// Takes the installed routes away, for a test.
  static void uninstall() => _installed = null;

  /// A link to [route] that works until [expires] from now, and for one use
  /// when [once] is set.
  ///
  /// [route] is a path on this application with an optional query:
  /// `/verify-email?token=abc`. A scheme, a host, `//`, a backslash and a
  /// fragment are refused: the route is the application's own, and a signed
  /// link to somebody else's host is an open redirect with a signature on it.
  /// [method] is what the link is followed with; a link signed for GET does
  /// not verify for POST.
  String sign(
    String route, {
    required Duration expires,
    bool once = false,
    String method = 'GET',
  }) {
    if (expires <= Duration.zero) {
      throw ArgumentError.value(expires, 'expires', 'A link must live for a positive time.');
    }
    if (expires > maxLifetime) {
      throw ArgumentError.value(
          expires, 'expires', 'A link may live at most $maxLifetime.');
    }
    if (!route.startsWith('/') ||
        route.startsWith('//') ||
        route.contains('\\') ||
        route.contains('#') ||
        route.contains(RegExp(r'[\x00-\x20]'))) {
      throw ArgumentError.value(
          route, 'route', 'A signed route is a path on this application, such as /verify-email?token=abc.');
    }
    final Uri parsed;
    try {
      parsed = Uri.parse(route);
    } on FormatException {
      throw ArgumentError.value(route, 'route', 'is not a valid path.');
    }
    if (parsed.hasScheme || parsed.hasAuthority) {
      throw ArgumentError.value(route, 'route', 'must not name a host.');
    }
    final Map<String, List<String>> own = parsed.queryParametersAll;
    for (final String name in own.keys) {
      if (_owned.contains(name)) {
        throw ArgumentError.value(
            route, 'route', 'already carries "$name", which a signature owns.');
      }
    }
    final DateTime expiresAt = _clock().toUtc().add(expires);
    final DVSigningKey key = keys.current;
    final List<MapEntry<String, String>> pairs = <MapEntry<String, String>>[
      for (final MapEntry<String, List<String>> e in own.entries)
        for (final String v in e.value) MapEntry<String, String>(e.key, v),
      MapEntry<String, String>(expiresParameter, '${expiresAt.millisecondsSinceEpoch ~/ 1000}'),
      MapEntry<String, String>(keyParameter, key.id),
      if (once) MapEntry<String, String>(nonceParameter, DVSecretHash.token(_random, 16)),
    ];
    final String signature = _signature(key, method, parsed.path, pairs);
    final String query = <MapEntry<String, String>>[
      ...pairs,
      MapEntry<String, String>(signatureParameter, signature),
    ].map(_encode).join('&');
    final String relative = '${parsed.path}?$query';
    // A tenant's link goes to the tenant's own address (dartvel.tenancy
    // .siteUrl), where its people sign in; the bare one is the site's.
    final String? tenantOrigin = const DVTenants().siteUrl;
    if (tenantOrigin != null) return '$tenantOrigin$relative';
    final Uri? base = origin;
    return base == null ? relative : '${base.origin}$relative';
  }

  /// Checks [link] -- a string or a [Uri], absolute or just a path and query
  /// as a request carries it -- and, for a single-use link, spends it unless
  /// [consume] is false.
  ///
  /// Never throws for a bad link. [consume] false is for the page that shows
  /// a button: it learns the link is good without using it up, so a mail
  /// scanner that fetches every URL in a message cannot burn it.
  Future<DVSignedRouteResult> verify(
    Object link, {
    String method = 'GET',
    bool consume = true,
  }) async {
    final _Parsed? parsed = _parse(link);
    if (parsed == null) return const DVSignedRouteResult._failed(DVSignedRouteFailure.malformed);
    final DVSigningKey? key = keys.find(parsed.keyId);
    if (key == null) return const DVSignedRouteResult._failed(DVSignedRouteFailure.unknownKey);
    final String expected = _signature(key, method, parsed.path, parsed.signedPairs);
    if (!DVSecretHash.equals(expected, parsed.signature)) {
      return const DVSignedRouteResult._failed(DVSignedRouteFailure.badSignature);
    }
    final DateTime expiresAt =
        DateTime.fromMillisecondsSinceEpoch(parsed.expiresSeconds * 1000, isUtc: true);
    if (!_clock().toUtc().isBefore(expiresAt)) {
      return const DVSignedRouteResult._failed(DVSignedRouteFailure.expired);
    }
    final String? nonce = parsed.nonce;
    if (nonce != null) {
      final String useKey = DVSecretHash.of('${parsed.keyId}:$nonce');
      if (consume) {
        if (!await store.claim(useKey, until: expiresAt)) {
          return const DVSignedRouteResult._failed(DVSignedRouteFailure.alreadyUsed);
        }
      } else if (await store.isClaimed(useKey)) {
        return const DVSignedRouteResult._failed(DVSignedRouteFailure.alreadyUsed);
      }
    }
    return DVSignedRouteResult._valid(
      path: parsed.path,
      parameters: parsed.routeParameters,
      expiresAt: expiresAt,
      once: nonce != null,
    );
  }

  _Parsed? _parse(Object link) {
    final Uri? uri = link is Uri ? link : (link is String ? Uri.tryParse(link) : null);
    if (uri == null || uri.query.length > maxQueryLength) return null;
    final Map<String, List<String>> all;
    try {
      all = uri.queryParametersAll;
    } on Object {
      return null;
    }
    for (final String name in _owned) {
      final List<String>? values = all[name];
      if (values != null && values.length != 1) return null;
    }
    final String? signature = all[signatureParameter]?.single;
    final String? expires = all[expiresParameter]?.single;
    final String? keyId = all[keyParameter]?.single;
    if (signature == null || expires == null || keyId == null) return null;
    if (!RegExp(r'^[0-9]{1,12}$').hasMatch(expires)) return null;
    final List<MapEntry<String, String>> signedPairs = <MapEntry<String, String>>[
      for (final MapEntry<String, List<String>> e in all.entries)
        if (e.key != signatureParameter)
          for (final String v in e.value) MapEntry<String, String>(e.key, v),
    ];
    return _Parsed(
      path: uri.path,
      signature: signature,
      expiresSeconds: int.parse(expires),
      keyId: keyId,
      nonce: all[nonceParameter]?.single,
      signedPairs: signedPairs,
      routeParameters: <String, String>{
        for (final MapEntry<String, List<String>> e in all.entries)
          if (!_owned.contains(e.key)) e.key: e.value.last,
      },
    );
  }

  static String _encode(MapEntry<String, String> pair) =>
      '${Uri.encodeQueryComponent(pair.key)}=${Uri.encodeQueryComponent(pair.value)}';

  /// HMAC-SHA-256 over a canonical form that does not depend on the order the
  /// parameters arrived in or how they were percent-encoded.
  static String _signature(
    DVSigningKey key,
    String method,
    String path,
    List<MapEntry<String, String>> pairs,
  ) {
    final List<String> encoded = pairs.map(_encode).toList()..sort();
    final String canonical =
        'dv1\n${method.toUpperCase()}\n$path\n${encoded.join('&')}';
    final List<int> mac =
        crypto.Hmac(crypto.sha256, utf8.encode(key.secret)).convert(utf8.encode(canonical)).bytes;
    return base64Url.encode(mac).replaceAll('=', '');
  }
}

class _Parsed {
  const _Parsed({
    required this.path,
    required this.signature,
    required this.expiresSeconds,
    required this.keyId,
    required this.nonce,
    required this.signedPairs,
    required this.routeParameters,
  });

  final String path;
  final String signature;
  final int expiresSeconds;
  final String keyId;
  final String? nonce;
  final List<MapEntry<String, String>> signedPairs;
  final Map<String, String> routeParameters;
}
