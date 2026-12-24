/// Sessions: the record of a signed-in device that carries every authenticated
/// request, and the policy that says when a second factor is needed.
///
/// The runtime the specification's `# Sessions and Account Management`
/// describes. Authentication says how somebody gets in; this is what exists
/// afterwards, and its behaviour is the part that goes wrong silently:
///
/// * a session token is a bearer credential, so the store holds only its
///   hash — a dump of the table is not a list of working sessions;
/// * the token is reissued on every privilege boundary ([DVSessions.rotate],
///   [DVSessions.elevate], [DVSessions.completeMfa]), because a stable
///   identifier across one is session fixation;
/// * revocation is checked on the next request rather than at expiry, so a
///   sign-out elsewhere signs this device out;
/// * rotation keeps the original sign-in time, so a session kept alive by
///   rotating still ends at its absolute lifetime.
library dartvel_core.auth.sessions;

import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart' as crypto;

import '../cache/redis.dart';
import '../database/adapter.dart';
import '../database/framework_tables.dart';
import '../tenancy/tenants.dart';
import 'session_scope.dart';

/// A signed-in device.
///
/// A record of a device rather than a cookie with a friendly name. Nothing on
/// it is the bearer token: [id] is a separate handle, safe to list and to pass
/// to [DVSessions.revoke], so showing a person their devices never hands out
/// their other sessions.
class DVSession {
  /// Opaque handle for this session. Reissued with the token on rotation, and
  /// never a user identifier.
  final String id;

  final String userId;

  /// The tenant the session was issued on. It authenticates requests on this
  /// tenant only, and rotation does not change it: moving to another tenant
  /// is a new sign-in.
  final String tenant;

  /// When the person signed in. Rotation does not change it.
  final DateTime createdAt;

  /// When this session last authenticated a request.
  final DateTime lastSeenAt;

  /// What the platform reported the device as. Never a derived fingerprint.
  final String? device;

  /// Coarse location from the request, when the application configured one.
  final String? location;

  /// Server-issued claims. There is no way for a client to write one.
  final Map<String, Object?> claims;

  /// When a second factor was last presented in this session, or null.
  final DateTime? mfaSatisfiedAt;

  /// When the session was revoked, or null while it is live.
  final DateTime? revokedAt;

  /// Whether this is the session the listing was asked from.
  final bool isCurrent;

  const DVSession({
    required this.id,
    required this.userId,
    this.tenant = DVTenants.defaultTenant,
    required this.createdAt,
    required this.lastSeenAt,
    this.device,
    this.location,
    this.claims = const <String, Object?>{},
    this.mfaSatisfiedAt,
    this.revokedAt,
    this.isCurrent = false,
  });

  /// The claim a session issued at sign-in carries while the account's second
  /// factor has not been presented. Server-issued, like every claim.
  static const String mfaPendingClaim = 'dv.mfaPending';

  /// Whether this session was issued by a password alone for an account that
  /// has a second factor, which has not been presented yet. Such a session
  /// authenticates nothing but the second factor and sign-out:
  /// [DVSessions.completeMfa] records the factor, and the token it rotates to
  /// is the first that carries the person's privilege.
  bool get mfaPending => claims[mfaPendingClaim] == true && mfaSatisfiedAt == null;

  /// The session as a client may see it: never the token, which is not on a
  /// [DVSession] at all.
  Map<String, Object?> toJson() => <String, Object?>{
        'id': id,
        'userId': userId,
        'tenant': tenant,
        'createdAt': createdAt.toUtc().toIso8601String(),
        'lastSeenAt': lastSeenAt.toUtc().toIso8601String(),
        if (device != null) 'device': device,
        if (location != null) 'location': location,
        'claims': claims,
        'mfaSatisfiedAt': mfaSatisfiedAt?.toUtc().toIso8601String(),
        'isCurrent': isCurrent,
      };

  /// A session a server described with [toJson].
  factory DVSession.fromJson(Map<String, Object?> json) {
    DateTime? time(Object? value) =>
        value is String ? DateTime.tryParse(value)?.toUtc() : null;
    final Object? claims = json['claims'];
    return DVSession(
      id: json['id']! as String,
      userId: json['userId']! as String,
      tenant: json['tenant'] as String? ?? DVTenants.defaultTenant,
      createdAt: time(json['createdAt'])!,
      lastSeenAt: time(json['lastSeenAt'])!,
      device: json['device'] as String?,
      location: json['location'] as String?,
      claims: claims is Map
          ? Map<String, Object?>.unmodifiable(Map<String, Object?>.from(claims))
          : const <String, Object?>{},
      mfaSatisfiedAt: time(json['mfaSatisfiedAt']),
      isCurrent: json['isCurrent'] == true,
    );
  }

  DVSession _copy({
    String? id,
    DateTime? lastSeenAt,
    Map<String, Object?>? claims,
    DateTime? mfaSatisfiedAt,
    DateTime? revokedAt,
    bool? isCurrent,
  }) =>
      DVSession(
        id: id ?? this.id,
        userId: userId,
        tenant: tenant,
        createdAt: createdAt,
        lastSeenAt: lastSeenAt ?? this.lastSeenAt,
        device: device,
        location: location,
        claims: claims ?? this.claims,
        mfaSatisfiedAt: mfaSatisfiedAt ?? this.mfaSatisfiedAt,
        revokedAt: revokedAt ?? this.revokedAt,
        isCurrent: isCurrent ?? this.isCurrent,
      );

  @override
  String toString() => 'DVSession($id, user: $userId)';
}

/// A session and the token that authenticates it.
///
/// The only place the token exists outside the client that holds it: the
/// store has its hash, and nothing here logs it.
class DVIssuedSession {
  final DVSession session;
  final String token;

  const DVIssuedSession(this.session, this.token);

  @override
  String toString() => 'DVIssuedSession(${session.id})';
}

/// Why a token did not authenticate.
enum DVSessionFailure {
  /// No session has this token — never issued, or rotated away.
  unknown,

  /// The session was revoked, here or on another device.
  revoked,

  /// Idle for longer than the idle timeout, or older than the absolute one.
  expired,
}

/// The outcome of checking a token.
class DVSessionCheck {
  final DVSession? session;
  final DVSessionFailure? failure;

  const DVSessionCheck.valid(DVSession this.session) : failure = null;

  const DVSessionCheck.failed(DVSessionFailure this.failure) : session = null;

  /// The diagnostic a revoked session reports (`DV-SESSION-002`), or null.
  String? get code =>
      failure == DVSessionFailure.revoked ? 'DV-SESSION-002' : null;
}

/// A token that does not name a live session, where one was required.
class DVSessionInvalid implements Exception {
  final DVSessionFailure failure;

  const DVSessionInvalid(this.failure);

  @override
  String toString() => 'DVSessionInvalid(${failure.name})';
}

/// When a route or a backend function needs a second factor.
///
/// Declared where the risk is rather than at sign-in: a payout wants a recent
/// second factor, a settings page wants one at some point, most pages want
/// none.
final class DVMfa {
  const DVMfa._(this._needed, this.within);

  /// Step-up: a second factor within [window] of now.
  const DVMfa.recent(Duration window)
      : _needed = true,
        within = window;

  final bool _needed;

  /// How recent the second factor must be, or null for "at some point in
  /// this session".
  final Duration? within;

  /// No second factor needed.
  static const DVMfa none = DVMfa._(false, null);

  /// A second factor at some point in this session.
  static const DVMfa required = DVMfa._(true, null);

  /// Whether [session] meets this requirement at [now].
  bool isSatisfiedBy(DVSession session, DateTime now) {
    if (!_needed) return true;
    final DateTime? at = session.mfaSatisfiedAt;
    if (at == null) return false;
    final Duration? window = within;
    if (window == null) return true;
    return now.difference(at) <= window;
  }

  @override
  String toString() => !_needed
      ? 'DVMfa.none'
      : within == null
          ? 'DVMfa.required'
          : 'DVMfa.recent($within)';
}

/// A call that needs a second factor this session has not presented
/// (`DV-SESSION-001`).
///
/// Informational rather than a failure: the caller presents the challenge and
/// retries, the way a page redirect is followed.
class DVMfaRequired implements Exception {
  final DVMfa policy;
  final String sessionId;

  const DVMfaRequired(this.policy, this.sessionId);

  String get code => 'DV-SESSION-001';

  @override
  String toString() => 'DVMfaRequired($code: $policy for session $sessionId)';
}

/// One stored session: the public record plus the hash of its token.
class DVSessionRecord {
  final String tokenHash;
  final DVSession session;

  const DVSessionRecord(this.tokenHash, this.session);
}

/// Where sessions live.
///
/// Memory for one process and tests; [DVDatabaseSessionStore] over any
/// [DVDatabaseAdapter] — SQLite by default — when a session has to survive a
/// restart or be seen by more than one backend process; [DVRedisSessionStore]
/// when several processes share a Redis.
abstract class DVSessionStore {
  Future<void> insert(DVSessionRecord record);

  Future<DVSessionRecord?> byTokenHash(String tokenHash);

  Future<DVSessionRecord?> byId(String id);

  /// Moves the session stored under [oldTokenHash] to [record], in one step,
  /// so there is no moment where both tokens authenticate.
  Future<void> replace(String oldTokenHash, DVSessionRecord record);

  Future<void> touch(String tokenHash, DateTime lastSeenAt);

  Future<void> revoke(String id, DateTime at);

  /// Every session of [userId], revoked or not.
  Future<List<DVSessionRecord>> forUser(String userId);

  /// Removes every session of [userId], revoked or not, with the device,
  /// place and times each recorded. For an account that no longer exists: a
  /// revoked session is still a record of the person.
  Future<void> deleteForUser(String userId);

  /// Removes every session issued on [tenant], revoked or not. For a tenant
  /// being closed (`DV.Tenants.remove`): its sessions authenticate on that
  /// tenant only, and each still records a person's device, place and times.
  Future<void> deleteForTenant(String tenant);

  /// The stored rows as they are held, for tests that prove what is and is
  /// not written down.
  Future<List<Map<String, Object?>>> debugRows();
}

/// Sessions in process memory.
class DVMemorySessionStore implements DVSessionStore {
  final Map<String, DVSessionRecord> _byHash = <String, DVSessionRecord>{};

  @override
  Future<void> insert(DVSessionRecord record) async {
    _byHash[record.tokenHash] = record;
  }

  @override
  Future<DVSessionRecord?> byTokenHash(String tokenHash) async =>
      _byHash[tokenHash];

  @override
  Future<DVSessionRecord?> byId(String id) async {
    for (final DVSessionRecord record in _byHash.values) {
      if (record.session.id == id) return record;
    }
    return null;
  }

  @override
  Future<void> replace(String oldTokenHash, DVSessionRecord record) async {
    _byHash.remove(oldTokenHash);
    _byHash[record.tokenHash] = record;
  }

  @override
  Future<void> touch(String tokenHash, DateTime lastSeenAt) async {
    final DVSessionRecord? record = _byHash[tokenHash];
    if (record == null) return;
    _byHash[tokenHash] =
        DVSessionRecord(tokenHash, record.session._copy(lastSeenAt: lastSeenAt));
  }

  @override
  Future<void> revoke(String id, DateTime at) async {
    for (final MapEntry<String, DVSessionRecord> entry in _byHash.entries) {
      if (entry.value.session.id == id) {
        _byHash[entry.key] =
            DVSessionRecord(entry.key, entry.value.session._copy(revokedAt: at));
        return;
      }
    }
  }

  @override
  Future<List<DVSessionRecord>> forUser(String userId) async => <DVSessionRecord>[
        for (final DVSessionRecord record in _byHash.values)
          if (record.session.userId == userId) record,
      ];

  @override
  Future<void> deleteForUser(String userId) async {
    _byHash.removeWhere(
        (String _, DVSessionRecord record) => record.session.userId == userId);
  }

  @override
  Future<void> deleteForTenant(String tenant) async {
    _byHash.removeWhere(
        (String _, DVSessionRecord record) => record.session.tenant == tenant);
  }

  @override
  Future<List<Map<String, Object?>>> debugRows() async => <Map<String, Object?>>[
        for (final DVSessionRecord record in _byHash.values)
          _DVSessionRows.toRow(record),
      ];
}

/// Sessions in a database table, through [DVDatabaseAdapter].
///
/// Issues only the SQL subset the in-memory adapter runs, so the same store
/// works with no database configured, on SQLite, and on the server adapters.
class DVDatabaseSessionStore implements DVSessionStore {
  final DVDatabaseAdapter adapter;
  final String table;

  DVDatabaseSessionStore(this.adapter, {this.table = 'dv_sessions'});

  Future<void>? _ready;

  Future<void> _ensure() => _ready ??= dvEnsureFrameworkTable(
        adapter,
        'CREATE TABLE IF NOT EXISTS $table ('
        'token_hash TEXT, id TEXT, user_id TEXT, tenant TEXT, '
        'created_at BIGINT, last_seen_at BIGINT, mfa_at BIGINT, '
        'revoked_at BIGINT, device TEXT, location TEXT, claims TEXT)',
      );

  static const String _columns =
      'token_hash, id, user_id, tenant, created_at, last_seen_at, mfa_at, '
      'revoked_at, device, location, claims';

  @override
  Future<void> insert(DVSessionRecord record) async {
    await _ensure();
    final Map<String, Object?> row = _DVSessionRows.toRow(record);
    await adapter.execute(
      'INSERT INTO $table ($_columns) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
      <Object?>[
        row['token_hash'],
        row['id'],
        row['user_id'],
        row['tenant'],
        row['created_at'],
        row['last_seen_at'],
        row['mfa_at'],
        row['revoked_at'],
        row['device'],
        row['location'],
        row['claims'],
      ],
    );
  }

  @override
  Future<DVSessionRecord?> byTokenHash(String tokenHash) async {
    await _ensure();
    final List<Map<String, Object?>> rows = await adapter.query(
      'SELECT $_columns FROM $table WHERE token_hash = ?',
      <Object?>[tokenHash],
    );
    return rows.isEmpty ? null : _DVSessionRows.fromRow(rows.first);
  }

  @override
  Future<DVSessionRecord?> byId(String id) async {
    await _ensure();
    final List<Map<String, Object?>> rows = await adapter.query(
      'SELECT $_columns FROM $table WHERE id = ?',
      <Object?>[id],
    );
    return rows.isEmpty ? null : _DVSessionRows.fromRow(rows.first);
  }

  @override
  Future<void> replace(String oldTokenHash, DVSessionRecord record) async {
    await _ensure();
    final Map<String, Object?> row = _DVSessionRows.toRow(record);
    // One statement, so the old token stops authenticating in the same write
    // that makes the new one start.
    await adapter.execute(
      'UPDATE $table SET token_hash = ?, id = ?, last_seen_at = ?, mfa_at = ?, '
      'claims = ? WHERE token_hash = ?',
      <Object?>[
        row['token_hash'],
        row['id'],
        row['last_seen_at'],
        row['mfa_at'],
        row['claims'],
        oldTokenHash,
      ],
    );
  }

  @override
  Future<void> touch(String tokenHash, DateTime lastSeenAt) async {
    await _ensure();
    await adapter.execute(
      'UPDATE $table SET last_seen_at = ? WHERE token_hash = ?',
      <Object?>[lastSeenAt.millisecondsSinceEpoch, tokenHash],
    );
  }

  @override
  Future<void> revoke(String id, DateTime at) async {
    await _ensure();
    await adapter.execute(
      'UPDATE $table SET revoked_at = ? WHERE id = ?',
      <Object?>[at.millisecondsSinceEpoch, id],
    );
  }

  @override
  Future<List<DVSessionRecord>> forUser(String userId) async {
    await _ensure();
    final List<Map<String, Object?>> rows = await adapter.query(
      'SELECT $_columns FROM $table WHERE user_id = ?',
      <Object?>[userId],
    );
    return rows.map(_DVSessionRows.fromRow).toList();
  }

  @override
  Future<void> deleteForUser(String userId) async {
    await _ensure();
    await adapter.execute(
      'DELETE FROM $table WHERE user_id = ?',
      <Object?>[userId],
    );
  }

  @override
  Future<void> deleteForTenant(String tenant) async {
    await _ensure();
    await adapter.execute(
      'DELETE FROM $table WHERE tenant = ?',
      <Object?>[tenant],
    );
  }

  @override
  Future<List<Map<String, Object?>>> debugRows() async {
    await _ensure();
    return adapter.query('SELECT * FROM $table');
  }
}

/// Sessions in Redis (or Valkey), for a deployment of several backend
/// processes that must all see the same sign-ins and sign-outs.
///
/// A session is a hash, so a use of it, a sign-out and a rotation each change
/// the fields they own and none of them rewrites the whole record: a request
/// that touches a session in the same moment another process revokes it does
/// not bring it back. Every change that spans keys -- a new session, a
/// rotation, a use -- is one Lua script, which Redis runs without anything
/// in between, so there is no moment when the old token and the new one both
/// authenticate.
///
/// Keys, under [keyPrefix]:
///
/// * `h:<token hash>` the session, a hash of its columns;
/// * `i:<id>` the token hash of the session with that listed id;
/// * `u:<user id>` the listed ids of one person's sessions.
///
/// The token itself is in none of them, as in every store. Every key expires
/// [retention] after the session was last written, so sessions nobody signs
/// out of do not accumulate; a use renews it. Keep [retention] at or above
/// the sessions' idle timeout, or a session ends early as an unknown token
/// rather than as an expired one.
class DVRedisSessionStore implements DVSessionStore {
  DVRedisSessionStore(
    this.client, {
    this.keyPrefix = 'dartvel:session:',
    this.retention = const Duration(days: 90),
  });

  final DVRedisClient client;

  /// What this application's keys start with on a shared Redis.
  final String keyPrefix;

  /// How long a session record outlives its last write.
  final Duration retention;

  String get _retentionMs => '${retention.inMilliseconds}';

  String _hashKey(String tokenHash) => '${keyPrefix}h:$tokenHash';

  static const List<String> _integerColumns = <String>[
    'created_at',
    'last_seen_at',
    'mfa_at',
    'revoked_at',
  ];

  Future<Object?> _run(String script, List<String> keys, List<String> args) =>
      client.command(<String>['EVAL', script, '${keys.length}', ...keys, ...args]);

  static List<String> _pairs(Map<String, Object?> row) => <String>[
        for (final MapEntry<String, Object?> entry in row.entries)
          if (entry.value != null) ...<String>[entry.key, '${entry.value}'],
      ];

  static DVSessionRecord? _record(Object? reply) {
    if (reply is! List<Object?> || reply.isEmpty) return null;
    final Map<String, Object?> row = <String, Object?>{};
    for (int i = 0; i + 1 < reply.length; i += 2) {
      final String column = reply[i]! as String;
      final String value = reply[i + 1]! as String;
      row[column] =
          _integerColumns.contains(column) ? int.parse(value) : value;
    }
    return _DVSessionRows.fromRow(row);
  }

  static const String _insertScript = '''
local p = ARGV[1]
redis.call('HSET', KEYS[1], unpack(ARGV, 6))
redis.call('PEXPIRE', KEYS[1], ARGV[2])
redis.call('SET', p .. 'i:' .. ARGV[3], ARGV[5], 'PX', ARGV[2])
redis.call('SADD', p .. 'u:' .. ARGV[4], ARGV[3])
redis.call('PEXPIRE', p .. 'u:' .. ARGV[4], ARGV[2])
return 1
''';

  @override
  Future<void> insert(DVSessionRecord record) async {
    final Map<String, Object?> row = _DVSessionRows.toRow(record);
    await _run(_insertScript, <String>[_hashKey(record.tokenHash)], <String>[
      keyPrefix,
      _retentionMs,
      '${row['id']}',
      '${row['user_id']}',
      record.tokenHash,
      ..._pairs(row),
    ]);
  }

  @override
  Future<DVSessionRecord?> byTokenHash(String tokenHash) async =>
      _record(await client.command(<String>['HGETALL', _hashKey(tokenHash)]));

  @override
  Future<DVSessionRecord?> byId(String id) async {
    final Object? tokenHash =
        await client.command(<String>['GET', '${keyPrefix}i:$id']);
    return tokenHash is String ? byTokenHash(tokenHash) : null;
  }

  // A rotation: the old record's fields carry over, the changed ones are set,
  // and the old token, its id and its place in the person's list go in the
  // same step the new ones arrive. Nothing happens when the old token is gone.
  static const String _replaceScript = '''
local p = ARGV[1]
if redis.call('EXISTS', KEYS[1]) == 0 then return 0 end
local oldId = redis.call('HGET', KEYS[1], 'id')
local userId = redis.call('HGET', KEYS[1], 'user_id')
local carried = redis.call('HGETALL', KEYS[1])
redis.call('DEL', KEYS[1])
redis.call('DEL', p .. 'i:' .. oldId)
redis.call('SREM', p .. 'u:' .. userId, oldId)
redis.call('HSET', KEYS[2], unpack(carried))
local sets = tonumber(ARGV[5])
redis.call('HSET', KEYS[2], unpack(ARGV, 6, 5 + sets))
for i = 6 + sets, #ARGV do redis.call('HDEL', KEYS[2], ARGV[i]) end
redis.call('PEXPIRE', KEYS[2], ARGV[2])
redis.call('SET', p .. 'i:' .. ARGV[3], ARGV[4], 'PX', ARGV[2])
redis.call('SADD', p .. 'u:' .. userId, ARGV[3])
redis.call('PEXPIRE', p .. 'u:' .. userId, ARGV[2])
return 1
''';

  @override
  Future<void> replace(String oldTokenHash, DVSessionRecord record) async {
    final Map<String, Object?> row = _DVSessionRows.toRow(record);
    // The columns a rotation changes: the rest of the session stays as it was.
    const List<String> changed = <String>[
      'token_hash',
      'id',
      'last_seen_at',
      'mfa_at',
      'claims',
    ];
    final List<String> sets = _pairs(<String, Object?>{
      for (final String column in changed) column: row[column],
    });
    await _run(
      _replaceScript,
      <String>[_hashKey(oldTokenHash), _hashKey(record.tokenHash)],
      <String>[
        keyPrefix,
        _retentionMs,
        '${row['id']}',
        record.tokenHash,
        '${sets.length}',
        ...sets,
        for (final String column in changed)
          if (row[column] == null) column,
      ],
    );
  }

  // A use: only when the session still exists (a hash written for a session
  // that was removed would be a half a record), and it renews every key.
  static const String _touchScript = '''
if redis.call('EXISTS', KEYS[1]) == 0 then return 0 end
local p = ARGV[1]
redis.call('HSET', KEYS[1], 'last_seen_at', ARGV[3])
redis.call('PEXPIRE', KEYS[1], ARGV[2])
local id = redis.call('HGET', KEYS[1], 'id')
local userId = redis.call('HGET', KEYS[1], 'user_id')
redis.call('PEXPIRE', p .. 'i:' .. id, ARGV[2])
redis.call('PEXPIRE', p .. 'u:' .. userId, ARGV[2])
return 1
''';

  @override
  Future<void> touch(String tokenHash, DateTime lastSeenAt) async {
    await _run(_touchScript, <String>[_hashKey(tokenHash)], <String>[
      keyPrefix,
      _retentionMs,
      '${lastSeenAt.millisecondsSinceEpoch}',
    ]);
  }

  static const String _revokeScript = '''
local hash = redis.call('GET', ARGV[1] .. 'i:' .. ARGV[2])
if not hash then return 0 end
local key = ARGV[1] .. 'h:' .. hash
if redis.call('EXISTS', key) == 0 then return 0 end
redis.call('HSET', key, 'revoked_at', ARGV[3])
return 1
''';

  @override
  Future<void> revoke(String id, DateTime at) async {
    await _run(_revokeScript, const <String>[], <String>[
      keyPrefix,
      id,
      '${at.millisecondsSinceEpoch}',
    ]);
  }

  @override
  Future<List<DVSessionRecord>> forUser(String userId) async {
    final String listKey = '${keyPrefix}u:$userId';
    final List<Object?> ids = await client.command(
      <String>['SMEMBERS', listKey],
    ) as List<Object?>;
    final List<DVSessionRecord?> found = await Future.wait(<Future<DVSessionRecord?>>[
      for (final Object? id in ids) byId('$id'),
    ]);
    final List<DVSessionRecord> records = <DVSessionRecord>[];
    for (int i = 0; i < found.length; i++) {
      final DVSessionRecord? record = found[i];
      if (record == null) {
        // Expired or rotated away: the list forgets it.
        await client.command(<String>['SREM', listKey, '${ids[i]}']);
      } else {
        records.add(record);
      }
    }
    return records;
  }

  // Every key of every session on the person's list, and the list. A
  // session that expired away has no keys left to remove.
  static const String _deleteForUserScript = '''
local p = ARGV[1]
local ids = redis.call('SMEMBERS', KEYS[1])
for _, id in ipairs(ids) do
  local hash = redis.call('GET', p .. 'i:' .. id)
  if hash then redis.call('DEL', p .. 'h:' .. hash) end
  redis.call('DEL', p .. 'i:' .. id)
end
redis.call('DEL', KEYS[1])
return #ids
''';

  @override
  Future<void> deleteForUser(String userId) async {
    await _run(_deleteForUserScript, <String>['${keyPrefix}u:$userId'],
        <String>[keyPrefix]);
  }

  // Each session hash in KEYS that was issued on the tenant: the hash, its
  // id pointer and its place on the person's list.
  static const String _deleteForTenantScript = '''
local p = ARGV[1]
local removed = 0
for _, key in ipairs(KEYS) do
  if redis.call('HGET', key, 'tenant') == ARGV[2] then
    local id = redis.call('HGET', key, 'id')
    local userId = redis.call('HGET', key, 'user_id')
    if id then redis.call('DEL', p .. 'i:' .. id) end
    if id and userId then redis.call('SREM', p .. 'u:' .. userId, id) end
    redis.call('DEL', key)
    removed = removed + 1
  end
end
return removed
''';

  @override
  Future<void> deleteForTenant(String tenant) async {
    // No index by tenant, and none worth keeping for something done once
    // per tenant's life: the sessions are scanned for it.
    String cursor = '0';
    do {
      final List<Object?> reply = await client.command(<String>[
        'SCAN',
        cursor,
        'MATCH',
        '${keyPrefix}h:*',
        'COUNT',
        '500',
      ]) as List<Object?>;
      cursor = reply[0]! as String;
      final List<String> keys = <String>[
        for (final Object? key in reply[1]! as List<Object?>) '$key',
      ];
      if (keys.isNotEmpty) {
        await _run(_deleteForTenantScript, keys, <String>[keyPrefix, tenant]);
      }
    } while (cursor != '0');
  }

  @override
  Future<List<Map<String, Object?>>> debugRows() async {
    final List<Map<String, Object?>> rows = <Map<String, Object?>>[];
    String cursor = '0';
    do {
      final List<Object?> reply = await client.command(<String>[
        'SCAN',
        cursor,
        'MATCH',
        '${keyPrefix}h:*',
        'COUNT',
        '500',
      ]) as List<Object?>;
      cursor = reply[0]! as String;
      for (final Object? key in reply[1]! as List<Object?>) {
        final Object? hash = await client.command(<String>['HGETALL', '$key']);
        if (hash is List<Object?>) {
          rows.add(<String, Object?>{
            for (int i = 0; i + 1 < hash.length; i += 2)
              hash[i]! as String: hash[i + 1],
          });
        }
      }
    } while (cursor != '0');
    return rows;
  }
}

abstract final class _DVSessionRows {
  static Map<String, Object?> toRow(DVSessionRecord record) {
    final DVSession s = record.session;
    return <String, Object?>{
      'token_hash': record.tokenHash,
      'id': s.id,
      'user_id': s.userId,
      'tenant': s.tenant,
      'created_at': s.createdAt.millisecondsSinceEpoch,
      'last_seen_at': s.lastSeenAt.millisecondsSinceEpoch,
      'mfa_at': s.mfaSatisfiedAt?.millisecondsSinceEpoch,
      'revoked_at': s.revokedAt?.millisecondsSinceEpoch,
      'device': s.device,
      'location': s.location,
      'claims': jsonEncode(s.claims),
    };
  }

  static DVSessionRecord fromRow(Map<String, Object?> row) {
    DateTime? time(Object? value) => value == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch((value as num).toInt(),
            isUtc: true);
    final Object? claims = row['claims'];
    return DVSessionRecord(
      row['token_hash']! as String,
      DVSession(
        id: row['id']! as String,
        userId: row['user_id']! as String,
        tenant: row['tenant'] as String? ?? DVTenants.defaultTenant,
        createdAt: time(row['created_at'])!,
        lastSeenAt: time(row['last_seen_at'])!,
        mfaSatisfiedAt: time(row['mfa_at']),
        revokedAt: time(row['revoked_at']),
        device: row['device'] as String?,
        location: row['location'] as String?,
        claims: claims is String && claims.isNotEmpty
            ? Map<String, Object?>.unmodifiable(
                jsonDecode(claims) as Map<String, Object?>)
            : const <String, Object?>{},
      ),
    );
  }
}

/// Issues, authenticates, rotates and revokes sessions.
class DVSessions {
  final DVSessionStore store;

  /// A session unused for this long no longer authenticates.
  final Duration idleTimeout;

  /// A session older than this no longer authenticates, however recently it
  /// was used or rotated.
  final Duration absoluteTimeout;

  final DateTime Function() _clock;
  final Random _random = Random.secure();

  DVSessions({
    DVSessionStore? store,
    this.idleTimeout = const Duration(days: 14),
    this.absoluteTimeout = const Duration(days: 30),
    DateTime Function()? clock,
  })  : store = store ?? DVMemorySessionStore(),
        _clock = clock ?? DateTime.now;

  DateTime get _now => _clock().toUtc();

  /// Every session token starts with this, so a request's authentication
  /// stage can tell the application's own session from an API key (`dvk_`),
  /// an OAuth access token (`dvat_`) and any other bearer token the
  /// application uses, without asking the store about each.
  static const String tokenPrefix = 'dvs_';

  /// Signs [userId] in on a device: a new session and the token for it.
  ///
  /// The session belongs to [tenant], or to the tenant current where it is
  /// created -- the tenant the sign-in request resolved to -- and
  /// authenticates on that tenant only.
  Future<DVIssuedSession> create(
    String userId, {
    String? tenant,
    String? device,
    String? location,
    Map<String, Object?> claims = const <String, Object?>{},
  }) async {
    final DateTime now = _now;
    final String token = _token();
    final DVSession session = DVSession(
      id: 'ses_${_secret(16)}',
      userId: userId,
      tenant: tenant ?? const DVTenants().currentTenant,
      createdAt: now,
      lastSeenAt: now,
      device: device,
      location: location,
      claims: Map<String, Object?>.unmodifiable(claims),
    );
    await store.insert(DVSessionRecord(_hash(token), session));
    return DVIssuedSession(session, token);
  }

  /// The session [token] authenticates, with why not when it does not.
  ///
  /// A valid check records use, which is what keeps an active session inside
  /// its idle timeout.
  ///
  /// With [tenant], a session issued on any other tenant is
  /// [DVSessionFailure.unknown] -- there is no session with this token here
  /// -- and its use is not recorded, so presenting it elsewhere does not keep
  /// it alive.
  Future<DVSessionCheck> check(String token, {String? tenant}) async {
    final String hash = _hash(token);
    final DVSessionRecord? record = await store.byTokenHash(hash);
    if (record == null ||
        !_sameHash(record.tokenHash, hash) ||
        (tenant != null && record.session.tenant != tenant)) {
      return const DVSessionCheck.failed(DVSessionFailure.unknown);
    }
    final DVSession session = record.session;
    if (session.revokedAt != null) {
      return const DVSessionCheck.failed(DVSessionFailure.revoked);
    }
    final DateTime now = _now;
    if (_expired(session, now)) {
      return const DVSessionCheck.failed(DVSessionFailure.expired);
    }
    await store.touch(hash, now);
    return DVSessionCheck.valid(session._copy(lastSeenAt: now, isCurrent: true));
  }

  /// The session [token] authenticates, or null.
  Future<DVSession?> authenticate(String token) async =>
      (await check(token)).session;

  /// Reissues the token for [token]'s session. The old token stops
  /// authenticating in the same write.
  Future<DVIssuedSession> rotate(String token) => _rotate(token);

  /// Rotates and merges [claims] over the session's own — a privilege change,
  /// which is the boundary fixation exploits.
  Future<DVIssuedSession> elevate(
    String token, {
    required Map<String, Object?> claims,
  }) =>
      _rotate(token, claims: claims);

  /// Rotates and records that a second factor was presented now.
  Future<DVIssuedSession> completeMfa(String token) =>
      _rotate(token, mfaSatisfied: true);

  Future<DVIssuedSession> _rotate(
    String token, {
    Map<String, Object?>? claims,
    bool mfaSatisfied = false,
  }) async {
    final DVSessionCheck current = await check(token);
    final DVSession? session = current.session;
    if (session == null) throw DVSessionInvalid(current.failure!);
    final DateTime now = _now;
    final String next = _token();
    final DVSession rotated = session._copy(
      id: 'ses_${_secret(16)}',
      lastSeenAt: now,
      claims: claims == null
          ? null
          : Map<String, Object?>.unmodifiable(
              <String, Object?>{...session.claims, ...claims}),
      mfaSatisfiedAt: mfaSatisfied ? now : null,
      isCurrent: true,
    );
    await store.replace(_hash(token), DVSessionRecord(_hash(next), rotated));
    return DVIssuedSession(rotated, next);
  }

  /// The session [token] authenticates, if it meets [policy]; otherwise
  /// [DVMfaRequired] when the second factor is missing or stale, and
  /// [DVSessionInvalid] when there is no live session at all.
  Future<DVSession> requireMfa(String token, DVMfa policy) async {
    final DVSessionCheck current = await check(token);
    final DVSession? session = current.session;
    if (session == null) throw DVSessionInvalid(current.failure!);
    if (!policy.isSatisfiedBy(session, _now)) {
      throw DVMfaRequired(policy, session.id);
    }
    return session;
  }

  /// Every live session of [userId], newest sign-in first, with the one
  /// [currentToken] authenticates marked current.
  Future<List<DVSession>> list(String userId, {String? currentToken}) async {
    final DateTime now = _now;
    final String? currentHash =
        currentToken == null ? null : _hash(currentToken);
    final List<DVSessionRecord> records = await store.forUser(userId);
    final List<DVSession> live = <DVSession>[
      for (final DVSessionRecord record in records)
        if (record.session.revokedAt == null && !_expired(record.session, now))
          record.session._copy(
            isCurrent: currentHash != null &&
                _sameHash(record.tokenHash, currentHash),
          ),
    ]..sort((DVSession a, DVSession b) => b.createdAt.compareTo(a.createdAt));
    return live;
  }

  /// Revokes one session by its listed [id]. Its next request fails.
  Future<void> revoke(String id) => store.revoke(id, _now);

  /// Removes every session of [userId] from the store, revoked or not: their
  /// next request fails as an unknown token, and nothing of them -- device,
  /// place, times -- is left. For an account being deleted; a person signing
  /// out keeps a revoked record they can be shown.
  Future<void> erase(String userId) => store.deleteForUser(userId);

  /// Removes every session issued on [tenant]: a tenant being closed
  /// (`DV.Tenants.remove`) leaves no one signed in to it, and no record of
  /// where they were.
  Future<void> eraseTenant(String tenant) => store.deleteForTenant(tenant);

  /// Revokes every other live session of the person [currentToken] belongs
  /// to, and returns how many.
  Future<int> revokeOthers(String currentToken) async {
    final DVSessionCheck current = await check(currentToken);
    final DVSession? session = current.session;
    if (session == null) throw DVSessionInvalid(current.failure!);
    int revoked = 0;
    for (final DVSession other in await list(session.userId)) {
      if (other.id == session.id) continue;
      await store.revoke(other.id, _now);
      revoked++;
    }
    return revoked;
  }

  bool _expired(DVSession session, DateTime now) =>
      now.difference(session.lastSeenAt) >= idleTimeout ||
      now.difference(session.createdAt) >= absoluteTimeout;

  String _token() => '$tokenPrefix${_secret(32)}';

  String _secret(int bytes) => base64Url
      .encode(List<int>.generate(bytes, (_) => _random.nextInt(256)))
      .replaceAll('=', '');

  static String _hash(String token) =>
      crypto.sha256.convert(utf8.encode(token)).toString();

  static bool _sameHash(String a, String b) {
    if (a.length != b.length) return false;
    int difference = 0;
    for (int i = 0; i < a.length; i++) {
      difference |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return difference == 0;
  }
}

/// The session cookie on server-rendered targets.
///
/// Its attributes are not the application's to weaken: `HttpOnly`, `Secure`
/// and a `__Host-` name outside development, `SameSite=Lax` or `Strict`. A
/// cross-site session (`SameSite=None`) is a configuration error naming the
/// setting (`DV-SESSION-003`) rather than a quietly weaker cookie.
///
/// With a [scope] that spans the application's hosts, a host it covers gets
/// `__Secure-dv_session` with `Domain=<scope.domain>` instead -- the one
/// cookie a browser shares between sibling hosts -- and every other host
/// keeps its `__Host-` cookie. The old `__Host-` cookie is still read on a
/// covered host, and [migration] moves the person to the new one without
/// signing them out.
class DVSessionCookie {
  final String name;
  final String sameSite;

  /// How long the browser keeps the cookie, or null for the browser session.
  final Duration? maxAge;

  /// Which hosts share the session. Host-only unless the application's
  /// `dartvel.hosts` and `dartvel.auth` say otherwise.
  final DVSessionScope scope;

  const DVSessionCookie({
    this.name = 'dv_session',
    this.sameSite = 'Lax',
    this.maxAge,
    this.scope = const DVSessionScope.host(),
  });

  static final RegExp _cookieSafe = RegExp(r'^[A-Za-z0-9_\-]+$');
  /// Whether a request arrived over plain http at a loopback host, where a
  /// Secure cookie is one the browser drops.
  ///
  /// A fact about the request, not about how the binary was built: a release
  /// binary run on a developer's machine is served over http://localhost, and
  /// a Secure cookie set there is refused silently -- sign-in answers 200 and
  /// the next page is signed out, with no error anywhere. A proxy that
  /// terminated TLS says so in x-forwarded-proto, and the cookie stays Secure.
  static bool plainLocal(Uri url, {String? forwardedProto, String? host}) {
    final String scheme =
        (forwardedProto ?? (url.hasScheme ? url.scheme : 'http')).toLowerCase();
    if (scheme == 'https') return false;
    // The header, first: a server builds the request's URL from the address
    // it bound -- 0.0.0.0 for a binary serving every interface -- and the
    // browser's own address is the one in Host.
    final String name =
        (host != null && host.isNotEmpty ? host : url.host).toLowerCase();
    return _loopback(name);
  }

  /// Whether [host] is this machine, with any port and IPv6 brackets off.
  ///
  /// Split on the last colon only outside brackets: `::1` is a host, not a
  /// host and a port.
  static bool _loopback(String host) {
    String bare = host;
    if (bare.startsWith('[')) {
      final int close = bare.indexOf(']');
      bare = close < 0 ? bare.substring(1) : bare.substring(1, close);
    } else if (':'.allMatches(bare).length == 1) {
      bare = bare.split(':').first;
    }
    return bare == 'localhost' || bare == '127.0.0.1' || bare == '::1';
  }

  /// Whether a request on [host] gets the domain cookie. Never in
  /// development, whose cookie cannot be Secure.
  bool spans({required bool development, String? host}) =>
      !development && scope.covers(host);

  /// The name the cookie is set under. `__Host-` requires `Secure`, which
  /// plain-HTTP development cannot have, so development drops both rather
  /// than setting a cookie the browser silently refuses. A host the [scope]
  /// spans uses `__Secure-`, the prefix a cookie with a Domain may carry.
  String cookieName({required bool development, String? host}) => development
      ? name
      : spans(development: false, host: host)
          ? '__Secure-$name'
          : '__Host-$name';

  /// A `Set-Cookie` value carrying [token], for a request on [host].
  String header(String token, {required bool development, String? host}) {
    final String site = _validatedSameSite();
    if (!_cookieSafe.hasMatch(token)) {
      throw ArgumentError('A session token is URL-safe base64.');
    }
    final Duration? age = maxAge;
    final bool domain = spans(development: development, host: host);
    return <String>[
      '${cookieName(development: development, host: host)}=$token',
      if (domain) 'Domain=${scope.domain}',
      'Path=/',
      'HttpOnly',
      if (!development) 'Secure',
      'SameSite=$site',
      if (age != null) 'Max-Age=${age.inSeconds}',
    ].join('; ');
  }

  /// A `Set-Cookie` value that removes the host-only cookie.
  String clearHeader({required bool development}) => <String>[
        '${cookieName(development: development)}=',
        'Path=/',
        'HttpOnly',
        if (!development) 'Secure',
        'SameSite=${_validatedSameSite()}',
        'Max-Age=0',
      ].join('; ');

  /// Every `Set-Cookie` value sign-out, revocation and account deletion
  /// send on [host]: the domain cookie when the [scope] spans the host, and
  /// the host-only `__Host-` cookie always -- an old one left behind would
  /// keep this host signed in.
  List<String> clearHeaders({required bool development, String? host}) =>
      <String>[
        if (spans(development: development, host: host))
          <String>[
            '__Secure-$name=',
            'Domain=${scope.domain}',
            'Path=/',
            'HttpOnly',
            'Secure',
            'SameSite=${_validatedSameSite()}',
            'Max-Age=0',
          ].join('; '),
        clearHeader(development: development),
      ];

  /// The token in a request's `Cookie` header, or null.
  String? read(String? cookieHeader,
          {required bool development, String? host}) =>
      carried(cookieHeader, development: development, host: host)?.token;

  /// The token in a request's `Cookie` header and whether it came under the
  /// old `__Host-` name on a host the [scope] now spans, or null.
  ///
  /// Read under the name this host sets first and, on a spanned host, the
  /// old name second. Never under the bare development name outside
  /// development: a cookie under it is one a sibling could have set.
  ({String token, bool legacy})? carried(String? cookieHeader,
      {required bool development, String? host}) {
    if (cookieHeader == null) return null;
    final String wanted = cookieName(development: development, host: host);
    final String? current = _value(cookieHeader, wanted);
    if (current != null) return (token: current, legacy: false);
    if (!spans(development: development, host: host)) return null;
    final String? old = _value(cookieHeader, '__Host-$name');
    return old == null ? null : (token: old, legacy: true);
  }

  /// What a response on [host] sets to move a person from the old `__Host-`
  /// cookie to the domain one: the same token under the new name and the old
  /// one cleared, or only the old one cleared when the new one is already
  /// there. Empty when there is nothing to move.
  List<String> migration(String? cookieHeader,
      {required bool development, String? host}) {
    if (!spans(development: development, host: host)) return const <String>[];
    final ({String token, bool legacy})? found =
        carried(cookieHeader, development: development, host: host);
    if (found == null) return const <String>[];
    if (found.legacy) {
      return <String>[
        header(found.token, development: development, host: host),
        clearHeader(development: development),
      ];
    }
    return _value(cookieHeader!, '__Host-$name') == null
        ? const <String>[]
        : <String>[clearHeader(development: development)];
  }

  /// Whether a `Cookie` header carries a session under any of its names.
  bool presentIn(String? cookieHeader) =>
      cookieHeader != null &&
      <String>[name, '__Host-$name', '__Secure-$name']
          .any((String n) => _value(cookieHeader, n) != null);

  static String? _value(String cookieHeader, String wanted) {
    for (final String part in cookieHeader.split(';')) {
      final int equals = part.indexOf('=');
      if (equals < 0) continue;
      if (part.substring(0, equals).trim() != wanted) continue;
      final String value = part.substring(equals + 1).trim();
      return value.isEmpty ? null : value;
    }
    return null;
  }

  String _validatedSameSite() {
    switch (sameSite.toLowerCase()) {
      case 'lax':
        return 'Lax';
      case 'strict':
        return 'Strict';
    }
    throw DVSessionConfigError(
      setting: 'sameSite',
      value: sameSite,
      reason: sameSite.toLowerCase() == 'none'
          ? 'SameSite=None makes the session cross-site, which a first-party '
              'session never needs and a CSRF attack always does'
          : 'SameSite takes Lax or Strict',
    );
  }
}

/// A session setting weaker than a deployment allows (`DV-SESSION-003`).
class DVSessionConfigError extends Error {
  final String setting;
  final String value;
  final String reason;

  DVSessionConfigError({
    required this.setting,
    required this.value,
    required this.reason,
  });

  String get code => 'DV-SESSION-003';

  @override
  String toString() => '$code: session $setting "$value" refused — $reason.';
}
