/// A draft record shown on its own page before it is published: the preview
/// of a `@DVModel(workflow: true)` record.
///
/// Studio issues a signed, expiring link to the record's page with
/// [DVRecordPreview.parameter] in its query. A request carrying a valid one
/// -- in the query, or in the cookie the first answer sets so the app's own
/// calls after the page loads carry it too -- is served with that one record
/// read as the draft holds it, wherever the page or a backend function reads
/// it: by key, in a list, in a count. Nothing is written: the model's table
/// still holds what is published, and every other request reads that.
///
/// A preview is never cached and never indexed: its answers leave with
/// `Cache-Control: private, no-store` and `X-Robots-Tag: noindex`, and the
/// server's page caches step aside while one is current. A link that fails
/// verification or has expired serves the published record, as a request
/// with no link does.
library;

import 'dart:async';

import '../database/records.dart' show DVFilter, DVSort, dvSortRecordMaps;
import '../http/wintercg.dart';

/// One record read as its draft holds it, for the request being served.
final class DVRecordPreview {
  const DVRecordPreview({
    required this.table,
    required this.key,
    required this.values,
    required this.lifetime,
  });

  /// The query parameter, and the cookie, a preview link travels in.
  static const String parameter = 'dv_record_preview';

  /// The model's table, as its record layer names it.
  final String table;

  /// The record's key, as text.
  final String key;

  /// The record's fields as the draft holds them, stored the way the table
  /// stores them.
  final Map<String, Object?> values;

  /// How much longer the link is good for: the cookie's lifetime.
  final Duration lifetime;

  static final Object _zoneKey = Object();

  /// The preview of the request being served, or null.
  static DVRecordPreview? get current =>
      Zone.current[_zoneKey] as DVRecordPreview?;

  /// Whether a preview is being served, so a cache steps aside.
  static bool get active => current != null;

  static Future<DVRecordPreview?> Function(String token)? _resolve;

  /// Installs what turns a link into a preview: Studio's API, which holds
  /// the workflows and their key. Without it no request is a preview.
  static void install(Future<DVRecordPreview?> Function(String token) resolve) =>
      _resolve = resolve;

  /// Removes what [install] installed. For tests.
  static void uninstall() => _resolve = null;

  /// Runs [body] with [preview] current.
  static R run<R>(DVRecordPreview preview, R Function() body) =>
      runZoned(body, zoneValues: <Object?, Object?>{_zoneKey: preview});

  /// [handler], serving a request that carries a valid link as a preview.
  static Future<Response> Function(Request request) wrap(
    FutureOr<Response> Function(Request request) handler,
  ) =>
      (Request request) async {
        final Future<DVRecordPreview?> Function(String)? resolve = _resolve;
        if (resolve == null) return handler(request);
        final String? fromQuery = request.url.queryParameters[parameter];
        final String? fromCookie =
            fromQuery == null ? _cookie(request, parameter) : null;
        final String? token = fromQuery ?? fromCookie;
        if (token == null || token.isEmpty) return handler(request);
        DVRecordPreview? preview;
        try {
          preview = await resolve(token);
        } on Object {
          preview = null;
        }
        if (preview == null) {
          final Response response = await handler(request);
          if (fromCookie != null) {
            // A link that no longer verifies is forgotten.
            response.headers.append(
                'set-cookie', '$parameter=; Path=/; Max-Age=0; HttpOnly; SameSite=Lax');
          }
          return response;
        }
        final DVRecordPreview shown = preview;
        final Response response =
            await run(shown, () => Future<Response>.value(handler(request)));
        response.headers
          ..set('cache-control', 'private, no-store')
          ..set('x-robots-tag', 'noindex, nofollow');
        if (fromQuery != null) {
          final int seconds =
              shown.lifetime.isNegative ? 0 : shown.lifetime.inSeconds;
          response.headers.append(
            'set-cookie',
            '$parameter=$token; Path=/; Max-Age=$seconds; HttpOnly; SameSite=Lax'
                '${request.url.scheme == 'https' ? '; Secure' : ''}',
          );
        }
        return response;
      };

  static String? _cookie(Request request, String name) {
    for (final String header in request.headers.getAll('cookie')) {
      for (final String part in header.split(';')) {
        final int eq = part.indexOf('=');
        if (eq < 0) continue;
        if (part.substring(0, eq).trim() == name) {
          return part.substring(eq + 1).trim();
        }
      }
    }
    return null;
  }

  /// Whether [row] is one [filter] picks. A condition only a SQL engine can
  /// answer (a related model's) does not pick it.
  static bool picks(DVFilter filter, Map<String, Object?> row) {
    try {
      return filter.matches(row);
    } on UnsupportedError {
      return false;
    }
  }

  /// [rows] in [orderBy], as the database orders them.
  static List<T> sorted<T>(
    List<T> rows,
    List<DVSort> orderBy,
    Map<String, Object?> Function(T row) values,
  ) =>
      dvSortRecordMaps<T>(rows, orderBy, values);
}
