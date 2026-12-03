/// Studio opened from Dartvel Cloud: "Open in Studio" signs the person
/// straight in.
///
/// Cloud signs a short-lived, single-use token for one person and one app and
/// sends the browser to `<app origin>/<mount>/cloud-sign-in?dvsso=<token>`.
/// The app checks it with Cloud's public key -- it never holds a key that can
/// mint one, so a leaked app cannot sign anybody into another app, or into
/// itself -- finds or creates the person by address, grants them Studio, and
/// starts a session.
///
/// A token is `dvsso.<payload>.<signature>`, both base64url without padding.
/// The signature is ES256 (ECDSA P-256 with SHA-256) as r||s, 64 bytes, over
/// the ASCII bytes of `dvsso.<payload>`. The payload is JSON:
///
/// ```json
/// {"v":1,"iss":"https://cloud.example","aud":"https://shop.example",
///  "app":"shop","acct":"acme","sub":"<cloud user id>","email":"a@b",
///  "iat":1762171200,"exp":1762171260,"jti":"<128-bit random, hex>"}
/// ```
///
/// Nothing here names a particular Cloud: the issuer, its key and the app's
/// slug come from the environment the host gives the app
/// ([DVStudioCloudSignIn.fromEnvironment]), and with any of them missing the
/// route is not there at all.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:pointycastle/export.dart';

import '../auth/auth_endpoints.dart';
import '../auth/sessions.dart' show DVSessionCookie;
import '../database/adapter.dart';
import '../database/records.dart';
import '../http/wintercg.dart';
import '../middleware/middleware.dart' show dvWithRequestTenant;
import '../observability/observability.dart';
import '../tenancy/tenants.dart';
import 'admin_server.dart' show DVAdminMount;
import 'studio_access.dart';

const String _tokenPrefix = 'dvsso';

/// Why a Studio sign-in token was refused: `malformed`, `signature`,
/// `issuer`, `audience`, `expired`, `not_yet_valid` or `replayed`.
///
/// The reason is for the server's log; the person is told only that the
/// link did not work.
class DVStudioCloudSignInRefusal implements Exception {
  const DVStudioCloudSignInRefusal(this.reason);

  /// One of the words above.
  final String reason;

  @override
  String toString() => 'DVStudioCloudSignInRefusal($reason)';
}

/// What a verified Studio sign-in token says.
class DVStudioCloudSignInClaims {
  const DVStudioCloudSignInClaims({
    required this.issuer,
    required this.audience,
    required this.app,
    required this.account,
    required this.subject,
    required this.email,
    required this.issuedAt,
    required this.expiresAt,
    required this.id,
  });

  /// The Cloud origin that signed it.
  final String issuer;

  /// The app origin it was signed for.
  final String audience;

  /// The app's slug in Cloud.
  final String app;

  /// The Cloud account that owns the app.
  final String account;

  /// The person's id in Cloud.
  final String subject;

  /// The person's address, which is how the app finds their account.
  final String email;
  final DateTime issuedAt;
  final DateTime expiresAt;

  /// The token's own id, which is what makes it single use.
  final String id;
}

/// Where the ids of tokens already used are remembered until they expire.
abstract interface class DVStudioCloudSignInReplayStore {
  /// Records [id] as used until [expiresAt]; false when it already was.
  Future<bool> claim(String id, DateTime expiresAt, {DateTime? now});
}

/// The ids of used tokens, in this process's memory: enough for an app that
/// runs one process and has no database.
class DVStudioCloudSignInMemoryReplayStore implements DVStudioCloudSignInReplayStore {
  final Map<String, DateTime> _used = <String, DateTime>{};

  /// How many ids are remembered now.
  int get length => _used.length;

  @override
  Future<bool> claim(String id, DateTime expiresAt, {DateTime? now}) async {
    final DateTime at = (now ?? DateTime.now()).toUtc();
    _used.removeWhere((String _, DateTime until) => !until.isAfter(at));
    if (_used.containsKey(id)) return false;
    _used[id] = expiresAt;
    return true;
  }
}

/// The ids of used tokens, in the app's own database, so a token used on one
/// process of an app is refused on every other.
///
/// The id is the collection's key: on a SQL database a second insert of it
/// fails, so two processes racing for one token cannot both win.
class DVStudioCloudSignInDatabaseReplayStore implements DVStudioCloudSignInReplayStore {
  DVStudioCloudSignInDatabaseReplayStore(
    DVDatabaseAdapter database, {
    this.table = 'dv_studio_cloud_sign_ins',
  }) : _records = DVRecordAdapter.over(database);

  final DVRecordAdapter _records;

  /// The collection the ids are kept in.
  final String table;

  Future<void>? _ready;

  Future<void> _ensure() => _ready ??= _records.ensure(DVRecordShape(
        collection: table,
        key: 'token_id',
        fields: const <String, DVFieldType>{
          'token_id': DVFieldType.text,
          'expires_at': DVFieldType.integer,
        },
      ));

  @override
  Future<bool> claim(String id, DateTime expiresAt, {DateTime? now}) async {
    await _ensure();
    final int at = (now ?? DateTime.now()).toUtc().millisecondsSinceEpoch;
    await _records.delete(table,
        where: DVFilter.compare('expires_at', DVCompare.lessOrEqual, at));
    if (await _records.count(table, where: DVFilter.equals('token_id', id)) > 0) {
      return false;
    }
    try {
      await _records.insert(table, <String, Object?>{
        'token_id': id,
        'expires_at': expiresAt.toUtc().millisecondsSinceEpoch,
      });
    } on Object {
      // Another process recorded it first.
      return false;
    }
    return true;
  }
}

final ECDomainParameters _curve = ECDomainParameters('prime256v1');

/// Checks Studio sign-in tokens against Cloud's public key.
class DVStudioCloudSignInVerifier {
  /// [publicKey] is Cloud's key as its `GET /api/sso/key` publishes it: an
  /// uncompressed P-256 point (65 bytes), base64url with or without padding.
  /// Throws [FormatException] or [ArgumentError] for anything else.
  DVStudioCloudSignInVerifier({
    required String publicKey,
    required this.issuer,
    required this.app,
    required this.replay,
    this.skew = const Duration(seconds: 10),
  }) : _publicPoint = _decodePoint(publicKey);

  static ECPoint _decodePoint(String publicKey) {
    final Uint8List bytes = base64Url.decode(base64Url.normalize(publicKey.trim()));
    if (bytes.length != 65 || bytes.first != 4) {
      throw const FormatException('Not an uncompressed P-256 public key.');
    }
    final ECPoint? point = _curve.curve.decodePoint(bytes);
    if (point == null) throw const FormatException('Not a P-256 public key.');
    return point;
  }

  final ECPoint _publicPoint;

  /// The Cloud origin trusted to sign.
  final String issuer;

  /// This app's slug in Cloud.
  final String app;

  /// Where used token ids are remembered.
  final DVStudioCloudSignInReplayStore replay;

  /// How far the two clocks may disagree.
  final Duration skew;

  /// The longest life a token may claim: Cloud issues 60 seconds.
  static const Duration longestLifetime = Duration(seconds: 120);

  /// The claims of [token], signed for [audience] (this app's origin), or a
  /// [DVStudioCloudSignInRefusal]. A token that verifies is used up.
  Future<DVStudioCloudSignInClaims> verify(
    String token, {
    required String audience,
    DateTime? now,
  }) async {
    if (token.length > 4096) throw const DVStudioCloudSignInRefusal('malformed');
    final List<String> parts = token.split('.');
    if (parts.length != 3 || parts[0] != _tokenPrefix) {
      throw const DVStudioCloudSignInRefusal('malformed');
    }
    final Uint8List signature;
    try {
      signature = base64Url.decode(base64Url.normalize(parts[2]));
    } on FormatException {
      throw const DVStudioCloudSignInRefusal('malformed');
    }
    if (signature.length != 64) throw const DVStudioCloudSignInRefusal('malformed');
    final bool valid;
    try {
      final ECDSASigner verifier = ECDSASigner(SHA256Digest())
        ..init(false, PublicKeyParameter<ECPublicKey>(ECPublicKey(_publicPoint, _curve)));
      valid = verifier.verifySignature(
        Uint8List.fromList(ascii.encode('${parts[0]}.${parts[1]}')),
        ECSignature(_bigInt(signature.sublist(0, 32)), _bigInt(signature.sublist(32))),
      );
    } on Object {
      throw const DVStudioCloudSignInRefusal('signature');
    }
    if (!valid) throw const DVStudioCloudSignInRefusal('signature');

    final Map<String, Object?> payload = _payload(parts[1]);
    final Object? issued = payload['iat'];
    final Object? expires = payload['exp'];
    final Object? id = payload['jti'];
    final Object? email = payload['email'];
    if (payload['v'] != 1 ||
        issued is! int ||
        expires is! int ||
        id is! String ||
        id.isEmpty ||
        email is! String ||
        email.isEmpty) {
      throw const DVStudioCloudSignInRefusal('malformed');
    }
    if (payload['iss'] != issuer) throw const DVStudioCloudSignInRefusal('issuer');
    if (payload['aud'] != audience || payload['app'] != app) {
      throw const DVStudioCloudSignInRefusal('audience');
    }
    final DateTime at = (now ?? DateTime.now()).toUtc();
    final DateTime issuedAt = DateTime.fromMillisecondsSinceEpoch(issued * 1000, isUtc: true);
    final DateTime expiresAt = DateTime.fromMillisecondsSinceEpoch(expires * 1000, isUtc: true);
    if (expiresAt.difference(issuedAt) > longestLifetime) {
      throw const DVStudioCloudSignInRefusal('malformed');
    }
    if (issuedAt.isAfter(at.add(skew))) {
      throw const DVStudioCloudSignInRefusal('not_yet_valid');
    }
    if (!expiresAt.add(skew).isAfter(at)) throw const DVStudioCloudSignInRefusal('expired');
    if (!await replay.claim(id, expiresAt.add(skew), now: at)) {
      throw const DVStudioCloudSignInRefusal('replayed');
    }
    return DVStudioCloudSignInClaims(
      issuer: issuer,
      audience: audience,
      app: app,
      account: '${payload['acct']}',
      subject: '${payload['sub']}',
      email: email,
      issuedAt: issuedAt,
      expiresAt: expiresAt,
      id: id,
    );
  }

  static Map<String, Object?> _payload(String encoded) {
    try {
      final Object? decoded =
          jsonDecode(utf8.decode(base64Url.decode(base64Url.normalize(encoded))));
      if (decoded is Map) return decoded.cast<String, Object?>();
    } on FormatException {
      // Falls through.
    }
    throw const DVStudioCloudSignInRefusal('malformed');
  }
}

BigInt _bigInt(List<int> bytes) {
  BigInt result = BigInt.zero;
  for (final int byte in bytes) {
    result = (result << 8) | BigInt.from(byte);
  }
  return result;
}

/// Studio's `<mount>/cloud-sign-in` route: a Cloud token in, a Studio
/// session out.
///
/// [DVAdminServer] asks [claim] before anything else on the mount. A request
/// that is not for the route is not its business (null). One that is ends in
/// a redirect either way, so the token leaves the address bar and the
/// browser's history: to the mount, signed in, when the token verifies, and
/// to the sign-in page with a plain notice when it does not. Nothing about
/// the token, or why it failed, reaches the person or the log beyond the
/// refusal's one word.
class DVStudioCloudSignIn {
  DVStudioCloudSignIn({
    required this.verifier,
    this.audience,
    DVDatabaseAdapter? database,
  }) : _database = database;

  /// The sign-in configured from [environment]: [issuerVariable],
  /// [keyVariable] and [appVariable] all set, plus [audienceVariable] when
  /// the app's public origin is not what its requests say. Null when any of
  /// the three is missing or the key is not a P-256 public key, so the route
  /// answers as if it did not exist.
  ///
  /// With a [database] the used tokens are kept in it, which every process
  /// of the app shares; without one, in this process's memory.
  static DVStudioCloudSignIn? fromEnvironment(
    Map<String, String> environment, {
    DVDatabaseAdapter? database,
  }) {
    String? read(String name) {
      final String? value = environment[name]?.trim();
      return value == null || value.isEmpty ? null : value;
    }

    final String? issuer = read(issuerVariable);
    final String? key = read(keyVariable);
    final String? app = read(appVariable);
    if (issuer == null || key == null || app == null) return null;
    final String? audience = read(audienceVariable);
    try {
      return DVStudioCloudSignIn(
        verifier: DVStudioCloudSignInVerifier(
          publicKey: key,
          issuer: _origin(issuer),
          app: app,
          replay: database == null
              ? DVStudioCloudSignInMemoryReplayStore()
              : DVStudioCloudSignInDatabaseReplayStore(database),
        ),
        audience: audience == null ? null : _origin(audience),
        database: database,
      );
    } on Object {
      DVObservability.logger.error(
        '$keyVariable is not a P-256 public key; Studio sign-in from Dartvel '
        'Cloud is off.',
      );
      return null;
    }
  }

  /// Cloud's https origin, the `iss` its tokens carry.
  static const String issuerVariable = 'DARTVEL_CLOUD_SSO_ISSUER';

  /// Cloud's public key, the `publicKey` its `GET /api/sso/key` answers.
  static const String keyVariable = 'DARTVEL_CLOUD_SSO_KEY';

  /// This app's slug in Cloud.
  static const String appVariable = 'DARTVEL_CLOUD_APP';

  /// Optional: this app's public origin, when a proxy in front of it does
  /// not pass the browser's host through.
  static const String audienceVariable = 'DARTVEL_CLOUD_SSO_AUDIENCE';

  /// The route under the mount.
  static const String routeName = 'cloud-sign-in';

  /// The query parameter the token arrives in.
  static const String queryParameter = 'dvsso';

  /// The value of `notice` on the sign-in page a refused token is sent to.
  static const String failureNotice = 'cloud-sign-in';

  /// What the sign-in page says for [failureNotice].
  static const String failureMessage =
      'That link from Dartvel Cloud did not sign you in. It may have expired '
      'or been used already. Open Studio from Dartvel Cloud again, or sign in '
      'here.';

  /// Checks the tokens.
  final DVStudioCloudSignInVerifier verifier;

  /// The app's public origin, when configured; otherwise each request's own.
  final String? audience;

  final DVDatabaseAdapter? _database;

  /// The origin [request] was made to: [audience] when configured, else the
  /// browser's host over https -- or the request's own scheme on this
  /// machine, where a development server answers plain http.
  String audienceFor(Request request) {
    final String? configured = audience;
    if (configured != null) return configured;
    final String? hostHeader = request.headers.get('host')?.trim();
    final String host = hostHeader != null && hostHeader.isNotEmpty
        ? hostHeader.toLowerCase()
        : request.url.hasPort
            ? '${request.url.host}:${request.url.port}'
            : request.url.host;
    final String? forwardedProto =
        request.headers.get('x-forwarded-proto')?.split(',').first.trim();
    final bool local = DVSessionCookie.plainLocal(request.url,
        forwardedProto: forwardedProto, host: host);
    return '${local ? 'http' : 'https'}://$host';
  }

  /// The answer to [request] when it is for this route at [mount], or null.
  Future<Response?> claim(Request request, DVAdminMount mount) async {
    final String path = request.url.path;
    final String route = '${mount.path}/$routeName';
    if (path != route && path != '$route/') return null;
    if (request.method != 'GET' && request.method != 'HEAD') return null;
    final String? token = request.url.queryParameters[queryParameter];
    if (token == null || token.isEmpty) return _refused(mount, 'malformed');
    final DVStudioCloudSignInClaims claims;
    try {
      claims = await verifier.verify(token, audience: audienceFor(request));
    } on DVStudioCloudSignInRefusal catch (refusal) {
      return _refused(mount, refusal.reason);
    }
    return dvWithRequestTenant(request, () async {
      // Somewhere to keep the grant first: a person signed in and not let
      // into Studio would only be sent to its sign-in.
      final DVDatabaseAdapter? database = _database;
      if (database == null) return _refused(mount, 'no_database');
      final DVVerifiedSignIn? signedIn =
          await DVAuthEndpoints.signInVerified(request, email: claims.email);
      if (signedIn == null) return _refused(mount, 'account');
      final String userId = signedIn.userId;
      await DVStudioGrants(database)
          .grant(userId, tenant: const DVTenants().currentTenant);
      return Response(
        302,
        headers: Headers(<String, Object>{
          'location': '${mount.path}/',
          'set-cookie': signedIn.cookies,
          'cache-control': 'no-store',
          'referrer-policy': 'no-referrer',
        }),
        body: const Stream<List<int>>.empty(),
      );
    });
  }

  Response _refused(DVAdminMount mount, String reason) {
    DVObservability.logger.warn(
      'A Studio sign-in from Dartvel Cloud was refused ($reason).',
    );
    return Response(
      302,
      headers: Headers(<String, String>{
        'location': '${mount.path}/login?notice=$failureNotice',
        'cache-control': 'no-store',
        'referrer-policy': 'no-referrer',
      }),
      body: const Stream<List<int>>.empty(),
    );
  }
}

/// [value] as an origin to compare with a token's: no trailing slash.
String _origin(String value) => value.trim().replaceFirst(RegExp(r'/+$'), '');
