/// The server half of an `offline: true` backend function: an idempotency
/// key is answered once.
///
/// A device that keeps a call it could not send (`DVOfflineCalls`) sends it
/// again with the same `x-dartvel-idempotency-key`, and so does one whose
/// answer was lost on the way back. The generated route runs the function
/// inside [dvIdempotentCall], which answers a key it has already answered
/// with the first answer, marked `x-dartvel-replayed: 1`, and does not run the
/// function again. Two sends of one key that arrive together run it once.
///
/// A key belongs to one call: it is scoped to the tenant, the signed-in
/// person and the function's address, so a key cannot fetch somebody else's
/// answer. Only a success is kept. A refusal is judged again when the call
/// comes back, because what the server refused (a dish sold out) may be
/// accepted later, and a server error is never an answer. Answers are kept in
/// the application's database for seven days, so a restart still knows them;
/// in memory, bounded, when no database is configured.
library dartvel_core.http.idempotency;

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' show sha256;

import '../auth/session_authentication.dart' show DVSessionPrincipal;
import '../database/adapter.dart';
import '../database/framework_tables.dart' show dvEnsureFrameworkTable;
import '../tenancy/tenants.dart' show DVTenants;
import 'wintercg.dart' as dv;

/// The header the client sends its key in.
const String dvIdempotencyKeyHeader = 'x-dartvel-idempotency-key';

const String _table = 'dv_idempotent_answers';
const Duration _keptFor = Duration(days: 7);
const int _memoryLimit = 2000;

typedef _Answer = ({int status, String? contentType, Uint8List body});

final Map<String, Future<_Answer?>> _inFlight = <String, Future<_Answer?>>{};
final Map<String, _Answer> _memory = <String, _Answer>{};
final Expando<bool> _prepared = Expando<bool>('dv_idempotent_answers');

/// Runs [handler] for [request] once per idempotency key.
///
/// A request with no key runs [handler] as it is.
Future<dv.Response> dvIdempotentCall(
  dv.Request request,
  Future<dv.Response> Function() handler,
) async {
  final String? key = request.headers.get(dvIdempotencyKeyHeader)?.trim();
  if (key == null || key.isEmpty || key.length > 200) return handler();
  final String scoped = _scope(request, key);

  final Future<_Answer?>? running = _inFlight[scoped];
  if (running != null) {
    final _Answer? answer = await running;
    if (answer != null) return _replayed(answer);
    return dvIdempotentCall(request, handler);
  }
  // Claimed before the database is asked, so a second send arriving while
  // the first is still being looked up waits for it rather than running too.
  final Completer<_Answer?> done = Completer<_Answer?>();
  _inFlight[scoped] = done.future;
  try {
    final _Answer? kept = await _read(scoped);
    if (kept != null) {
      done.complete(kept);
      return _replayed(kept);
    }
    final dv.Response response = await handler();
    if (response.status < 200 || response.status > 299 || response.isStream) {
      done.complete(null);
      return response;
    }
    final Uint8List body = response.bufferedBytes ??
        (response.body == null ? Uint8List(0) : await response.body!.bytesU8());
    final _Answer answer = (
      status: response.status,
      contentType: response.headers.get('content-type'),
      body: body,
    );
    await _write(scoped, answer);
    done.complete(answer);
    return dv.Response.bytes(response.status, body, headers: response.headers);
  } catch (error) {
    if (!done.isCompleted) done.complete(null);
    rethrow;
  } finally {
    unawaited(_inFlight.remove(scoped));
  }
}

/// Forgets what this process holds in memory, for a test. The database is
/// left as a restart leaves it.
void dvIdempotentCallsResetForTesting() {
  _inFlight.clear();
  _memory.clear();
}

String _scope(dv.Request request, String key) {
  final DVSessionPrincipal? principal = DVSessionPrincipal.current;
  final String path = request.url.path;
  return sha256
      .convert(utf8.encode(<String>[
        const DVTenants().currentTenant,
        principal?.userId ?? '',
        request.method.toUpperCase(),
        path,
        key,
      ].join('\u0000')))
      .toString();
}

dv.Response _replayed(_Answer answer) => dv.Response.bytes(
      answer.status,
      answer.body,
      headers: dv.Headers(<String, String>{
        if (answer.contentType != null) 'content-type': answer.contentType!,
        'x-dartvel-replayed': '1',
        'cache-control': 'no-store',
      }),
    );

Future<DVDatabaseAdapter?> _database() async {
  final DVDatabaseAdapter? database = const DVDatabase().configuredAdapter;
  if (database == null) return null;
  if (_prepared[database] != true) {
    await dvEnsureFrameworkTable(
      database,
      'CREATE TABLE IF NOT EXISTS $_table (answer_key VARCHAR(64) PRIMARY KEY, '
      'status BIGINT, content_type VARCHAR(255), body TEXT, answered_at BIGINT)',
    );
    _prepared[database] = true;
  }
  return database;
}

Future<_Answer?> _read(String scoped) async {
  final _Answer? held = _memory[scoped];
  if (held != null) return held;
  final DVDatabaseAdapter? database = await _database();
  if (database == null) return null;
  final List<Map<String, Object?>> rows = await database.query(
    'SELECT status, content_type, body, answered_at FROM $_table '
    'WHERE answer_key = ?',
    <Object?>[scoped],
  );
  if (rows.isEmpty) return null;
  final Map<String, Object?> row = rows.first;
  final int at = (row['answered_at']! as num).toInt();
  if (DateTime.now().toUtc().microsecondsSinceEpoch - at >
      _keptFor.inMicroseconds) {
    return null;
  }
  return (
    status: (row['status']! as num).toInt(),
    contentType: row['content_type'] as String?,
    body: base64Decode('${row['body']}'),
  );
}

Future<void> _write(String scoped, _Answer answer) async {
  final DVDatabaseAdapter? database = await _database();
  if (database == null) {
    if (_memory.length >= _memoryLimit) _memory.remove(_memory.keys.first);
    _memory[scoped] = answer;
    return;
  }
  final int now = DateTime.now().toUtc().microsecondsSinceEpoch;
  await database.execute(
    'DELETE FROM $_table WHERE answered_at < ?',
    <Object?>[now - _keptFor.inMicroseconds],
  );
  await database.execute(
    'DELETE FROM $_table WHERE answer_key = ?',
    <Object?>[scoped],
  );
  await database.execute(
    'INSERT INTO $_table (answer_key, status, content_type, body, answered_at) '
    'VALUES (?, ?, ?, ?, ?)',
    <Object?>[
      scoped,
      answer.status,
      answer.contentType,
      base64Encode(answer.body),
      now,
    ],
  );
}
