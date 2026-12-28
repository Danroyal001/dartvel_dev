/// Signing in with an account somebody else keeps: an external OAuth 2.0
/// provider (a company's own WordPress, Google, GitHub, a partner's identity
/// service), as browser routes the generated server serves.
///
/// `GET /auth/external/<provider>/start?return=/somewhere` sends the browser
/// to the provider; `GET /auth/external/<provider>/callback` is where the
/// provider sends it back. The callback signs the person in to the local
/// account linked to their provider account -- linking or opening one the
/// first time -- with the same session cookie the password sign-in issues,
/// and redirects to the return path.
///
/// What goes wrong here still ends in a signed-in browser, so each guard is
/// stated where it lives:
///
/// * the authorization code flow with PKCE `S256` only; the verifier stays on
///   the server, in [DVExternalIdentityStore], and never reaches the browser;
/// * the `state` is bound to the browser that started: it travels in a
///   short-lived `HttpOnly` cookie (`__Host-` outside plain local http) and
///   in the redirect, and both must match a pending row that is deleted the
///   moment it is read -- a callback replayed, forged or finished in another
///   browser (login CSRF) is refused;
/// * a local account is found by the provider's stable subject, never by
///   e-mail: an address the provider never proved would hand its owner's
///   account to whoever typed it there. An address already used by a local
///   account that is not linked is refused (`email_in_use`); the person
///   signs in with the password and connects the provider while signed in;
/// * the return path is same-origin only: a path starting with one `/`;
///   anything else returns to `/`;
/// * the session is issued exactly as the password sign-in issues it: an
///   account with a second factor gets a session that authenticates nothing
///   until the factor is presented, and a deleted account is refused;
/// * an error is a redirect to the application's sign-in page with
///   `external_error=<code>` and nothing else: no token, code or provider
///   message is echoed or logged;
/// * starting is limited per source, because every start writes a row.
library dartvel_core.auth.external_sign_in;

import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart' as crypto;

import '../database/adapter.dart' show DVDatabaseAdapter;
import '../database/framework_tables.dart';
import '../edge/credentials.dart' show DVMemoryVelocityStore, DVVelocityStore;
import '../http/client_address.dart';
import '../http/transport.dart';
import '../http/wintercg.dart';
import '../observability/observability.dart';
import '../secrets/secrets.dart' show DVSecrets;
import '../tenancy/tenants.dart';
import 'auth.dart';
import 'auth_endpoints.dart';
import 'oauth2.dart';
import 'session_authentication.dart';
import 'session_scope.dart';
import 'sessions.dart';

/// Who the provider says the person is.
class DVExternalProfile {
  const DVExternalProfile({
    required this.subject,
    this.email,
    this.name,
    this.emailVerified,
    this.claims = const <String, Object?>{},
  });

  /// The provider's stable id for the person (`sub`). What accounts are
  /// linked by.
  final String subject;
  final String? email;
  final String? name;

  /// Whether the provider says it proved the address. Null when it does not
  /// say.
  final bool? emailVerified;

  /// Everything the user-info endpoint answered, for an application hook
  /// that wants more (a role, a picture).
  final Map<String, Object?> claims;

  /// Reads the OpenID Connect standard claims: `sub` (or `id`), `email`,
  /// `name` (or `preferred_username`), `email_verified`.
  static DVExternalProfile fromStandardClaims(Map<String, Object?> claims) {
    final Object? subject = claims['sub'] ?? claims['id'];
    if (subject == null || '$subject'.trim().isEmpty) {
      throw const FormatException('The user-info answer has no subject.');
    }
    String? text(Object? value) =>
        value == null || '$value'.trim().isEmpty ? null : '$value'.trim();
    final Object? verified = claims['email_verified'];
    return DVExternalProfile(
      subject: '$subject'.trim(),
      email: text(claims['email']),
      name: text(claims['name']) ?? text(claims['preferred_username']),
      emailVerified: verified is bool
          ? verified
          : verified is String
              ? verified == 'true'
              : null,
      claims: Map<String, Object?>.unmodifiable(claims),
    );
  }

  @override
  String toString() => 'DVExternalProfile($subject)';
}

/// One external provider the application offers.
class DVExternalProvider {
  DVExternalProvider({
    required this.id,
    required this.label,
    required this.config,
    DVExternalProfile Function(Map<String, Object?> claims)? profile,
    this.transport = dvSendHttpRequest,
    this.availabilityUrl,
  }) : profile = profile ?? DVExternalProfile.fromStandardClaims {
    if (!_idPattern.hasMatch(id)) {
      throw ArgumentError.value(id, 'id',
          'must be 1-40 lower-case letters, digits, - or _ (it is a path segment)');
    }
    if (config.userInfoEndpoint == null) {
      throw ArgumentError.value(config, 'config',
          'needs a userInfoEndpoint: it is how the person is known');
    }
  }

  /// Sign in with Google. [site] is this application's public address; the
  /// callback to register with Google is `<site>/auth/external/google/callback`.
  /// The client id and secret are `GOOGLE_CLIENT_ID` and
  /// `GOOGLE_CLIENT_SECRET` from [DVSecrets] unless passed.
  factory DVExternalProvider.google({
    required Uri site,
    String? clientId,
    String? clientSecret,
    Uri? availabilityUrl,
    DVHttpSend transport = dvSendHttpRequest,
  }) =>
      _preset('google', 'Google', site, clientId, clientSecret, availabilityUrl, transport,
          (String id, String? secret, Uri callback) =>
              DVOAuth2Config.google(clientId: id, clientSecret: secret, redirectUri: callback));

  /// Sign in with GitHub (`GITHUB_CLIENT_ID`, `GITHUB_CLIENT_SECRET`). GitHub
  /// gives the account's public address only; a person who keeps theirs
  /// private signs in to an account they already have.
  factory DVExternalProvider.github({
    required Uri site,
    String? clientId,
    String? clientSecret,
    Uri? availabilityUrl,
    DVHttpSend transport = dvSendHttpRequest,
  }) =>
      _preset('github', 'GitHub', site, clientId, clientSecret, availabilityUrl, transport,
          (String id, String? secret, Uri callback) =>
              DVOAuth2Config.github(clientId: id, clientSecret: secret, redirectUri: callback),
          profile: (Map<String, Object?> claims) => DVExternalProfile.fromStandardClaims(
              <String, Object?>{...claims, 'name': claims['name'] ?? claims['login']}));

  /// Sign in with GitLab (`GITLAB_CLIENT_ID`, `GITLAB_CLIENT_SECRET`);
  /// [host] for a self-managed GitLab.
  factory DVExternalProvider.gitlab({
    required Uri site,
    String? clientId,
    String? clientSecret,
    Uri? host,
    Uri? availabilityUrl,
    DVHttpSend transport = dvSendHttpRequest,
  }) =>
      _preset('gitlab', 'GitLab', site, clientId, clientSecret, availabilityUrl, transport,
          (String id, String? secret, Uri callback) => DVOAuth2Config.gitlab(
              clientId: id, clientSecret: secret, redirectUri: callback, host: host),
          profile: (Map<String, Object?> claims) => DVExternalProfile.fromStandardClaims(
              <String, Object?>{...claims, 'name': claims['name'] ?? claims['username']}));

  /// Sign in with Bitbucket (`BITBUCKET_CLIENT_ID`, `BITBUCKET_CLIENT_SECRET`).
  /// The account is known by its `uuid`; Bitbucket's user answer carries no
  /// address.
  factory DVExternalProvider.bitbucket({
    required Uri site,
    String? clientId,
    String? clientSecret,
    Uri? availabilityUrl,
    DVHttpSend transport = dvSendHttpRequest,
  }) =>
      _preset('bitbucket', 'Bitbucket', site, clientId, clientSecret, availabilityUrl, transport,
          (String id, String? secret, Uri callback) =>
              DVOAuth2Config.bitbucket(clientId: id, clientSecret: secret, redirectUri: callback),
          profile: (Map<String, Object?> claims) =>
              DVExternalProfile.fromStandardClaims(<String, Object?>{
                ...claims,
                'sub': claims['uuid'],
                'name': claims['display_name'] ?? claims['username'],
              }));

  /// Sign in with Microsoft (`MICROSOFT_CLIENT_ID`, `MICROSOFT_CLIENT_SECRET`);
  /// [tenant] is `common` for any account, or a directory id.
  factory DVExternalProvider.microsoft({
    required Uri site,
    String? clientId,
    String? clientSecret,
    String tenant = 'common',
    Uri? availabilityUrl,
    DVHttpSend transport = dvSendHttpRequest,
  }) =>
      _preset('microsoft', 'Microsoft', site, clientId, clientSecret, availabilityUrl, transport,
          (String id, String? secret, Uri callback) => DVOAuth2Config.microsoft(
              clientId: id, clientSecret: secret, redirectUri: callback, tenant: tenant));

  /// Sign in with LinkedIn (`LINKEDIN_CLIENT_ID`, `LINKEDIN_CLIENT_SECRET`).
  factory DVExternalProvider.linkedin({
    required Uri site,
    String? clientId,
    String? clientSecret,
    Uri? availabilityUrl,
    DVHttpSend transport = dvSendHttpRequest,
  }) =>
      _preset('linkedin', 'LinkedIn', site, clientId, clientSecret, availabilityUrl, transport,
          (String id, String? secret, Uri callback) =>
              DVOAuth2Config.linkedin(clientId: id, clientSecret: secret, redirectUri: callback));

  /// Sign in with Slack (`SLACK_CLIENT_ID`, `SLACK_CLIENT_SECRET`).
  factory DVExternalProvider.slack({
    required Uri site,
    String? clientId,
    String? clientSecret,
    Uri? availabilityUrl,
    DVHttpSend transport = dvSendHttpRequest,
  }) =>
      _preset('slack', 'Slack', site, clientId, clientSecret, availabilityUrl, transport,
          (String id, String? secret, Uri callback) =>
              DVOAuth2Config.slack(clientId: id, clientSecret: secret, redirectUri: callback));

  /// Sign in with X (`X_CLIENT_ID`, `X_CLIENT_SECRET`). X gives no address,
  /// so a person new to the application connects X from an account they
  /// already have.
  factory DVExternalProvider.x({
    required Uri site,
    String? clientId,
    String? clientSecret,
    Uri? availabilityUrl,
    DVHttpSend transport = dvSendHttpRequest,
  }) =>
      _preset('x', 'X', site, clientId, clientSecret, availabilityUrl, transport,
          (String id, String? secret, Uri callback) =>
              DVOAuth2Config.x(clientId: id, clientSecret: secret, redirectUri: callback),
          profile: (Map<String, Object?> claims) {
        final Object? data = claims['data'];
        if (data is! Map) throw const FormatException('The X user answer has no data.');
        return DVExternalProfile.fromStandardClaims(<String, Object?>{
          'id': data['id'],
          'name': data['name'] ?? data['username'],
        });
      });

  static DVExternalProvider _preset(
    String id,
    String name,
    Uri site,
    String? clientId,
    String? clientSecret,
    Uri? availabilityUrl,
    DVHttpSend transport,
    DVOAuth2Config Function(String clientId, String? clientSecret, Uri callback) config, {
    DVExternalProfile Function(Map<String, Object?> claims)? profile,
  }) {
    if (!site.hasScheme || !(site.isScheme('https') || site.isScheme('http')) || site.host.isEmpty) {
      throw ArgumentError.value(site, 'site',
          'must be the application\'s absolute http(s) address, e.g. https://app.example');
    }
    final String prefix = id.toUpperCase();
    final String base = site.path.endsWith('/') ? site.path.substring(0, site.path.length - 1) : site.path;
    final Uri callback = Uri(
        scheme: site.scheme,
        host: site.host,
        port: site.hasPort ? site.port : null,
        path: '$base${DVExternalSignIn.callbackPath(id)}');
    return DVExternalProvider(
      id: id,
      label: 'Sign in with $name',
      config: config(
        clientId ?? const DVSecrets().get('${prefix}_CLIENT_ID'),
        clientSecret ?? const DVSecrets().maybeGet('${prefix}_CLIENT_SECRET'),
        callback,
      ),
      profile: profile,
      transport: transport,
      availabilityUrl: availabilityUrl,
    );
  }

  static final RegExp _idPattern = RegExp(r'^[a-z0-9_-]{1,40}$');

  /// The path segment, e.g. `360` or `google`.
  final String id;

  /// What the button says, e.g. "Sign in with 360".
  final String label;

  /// Endpoints, client id and secret, and the redirect URI, which must be
  /// this application's `/auth/external/<id>/callback` as registered with the
  /// provider.
  final DVOAuth2Config config;

  /// Reads the user-info answer.
  final DVExternalProfile Function(Map<String, Object?> claims) profile;

  /// How the server talks to the provider; a test passes a fake.
  final DVHttpSend transport;

  /// A URL that answers 2xx to a GET only once the provider can sign people
  /// in -- its discovery document, say. With one, a start first asks it
  /// (cached: [DVExternalSignIn.availableFor] up, [DVExternalSignIn.unavailableFor]
  /// down), and a provider that is not ready sends the person back to the
  /// sign-in page with `external_error=provider_unavailable` rather than to a
  /// page that does not exist. Without one the provider is always available.
  final Uri? availabilityUrl;

  /// Where a button for this provider links to.
  String startPath({String? returnTo}) => DVExternalSignIn.startPath(id, returnTo: returnTo);

  @override
  String toString() => 'DVExternalProvider($id)';
}

/// A local account linked to a provider account.
class DVExternalIdentity {
  const DVExternalIdentity({
    required this.providerId,
    required this.subject,
    required this.userId,
    required this.linkedAt,
    this.email,
  });

  final String providerId;
  final String subject;
  final String userId;

  /// The address the provider gave when the link was made.
  final String? email;
  final DateTime linkedAt;

  Map<String, Object?> toJson() => <String, Object?>{
        'provider': providerId,
        'subject': subject,
        'userId': userId,
        if (email != null) 'email': email,
        'linkedAt': linkedAt.toUtc().toIso8601String(),
      };

  @override
  String toString() => 'DVExternalIdentity($providerId, $userId)';
}

/// A started sign-in waiting for its callback.
class DVExternalPending {
  const DVExternalPending({
    required this.providerId,
    required this.codeVerifier,
    required this.returnTo,
    required this.expiresAt,
    this.origin,
  });

  final String providerId;
  final String codeVerifier;
  final String returnTo;
  final DateTime expiresAt;

  /// Where the sign-in started, when that is not the host of the callback
  /// registered with the provider: a tenant's subdomain
  /// (`https://grand.example.com` for a callback on `example.com`). The
  /// provider's answer is forwarded there, where the state cookie is, so the
  /// person is signed in on the tenant they started on. Null otherwise.
  final String? origin;
}

/// Where links and pending sign-ins are kept.
abstract interface class DVExternalIdentityStore {
  Future<DVExternalIdentity?> find(String providerId, String subject);

  /// Links, answering false when the provider account is already linked
  /// (to anybody): the caller reads it again rather than overwrite.
  Future<bool> link(DVExternalIdentity identity);

  Future<List<DVExternalIdentity>> forUser(String userId);

  /// Removes the link, answering whether there was one.
  Future<bool> unlink(String providerId, String subject);

  /// Keeps [pending] under the hash of its state.
  Future<void> savePending(String stateHash, DVExternalPending pending);

  /// Reads and deletes in one step: a second read of the same state finds
  /// nothing, even when two callbacks race.
  Future<DVExternalPending?> takePending(String stateHash);
}

/// Links in a framework table of the application's database: every process
/// of a deployment reads the same rows, and they survive a restart.
class DVDatabaseExternalIdentityStore implements DVExternalIdentityStore {
  DVDatabaseExternalIdentityStore(
    this.database, {
    this.table = 'dv_external_identities',
    this.pendingTable = 'dv_external_pending',
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final DVDatabaseAdapter database;
  final String table;
  final String pendingTable;
  final DateTime Function() _clock;
  Future<void>? _ready;

  Future<void> _ensure() => _ready ??= () async {
        await dvEnsureFrameworkTable(
          database,
          'CREATE TABLE IF NOT EXISTS $table ('
          'identity_key VARCHAR(64) PRIMARY KEY, provider_id VARCHAR(40) NOT NULL, '
          'subject TEXT NOT NULL, user_id VARCHAR(64) NOT NULL, email TEXT, '
          'linked_at BIGINT)',
        );
        await dvEnsureFrameworkTable(
          database,
          'CREATE TABLE IF NOT EXISTS $pendingTable ('
          'state_hash VARCHAR(64) PRIMARY KEY, provider_id VARCHAR(40) NOT NULL, '
          'verifier TEXT NOT NULL, return_to TEXT NOT NULL, expires_at BIGINT)',
        );
      }();

  static String _key(String providerId, String subject) =>
      crypto.sha256.convert(utf8.encode('$providerId\n$subject')).toString();

  @override
  Future<DVExternalIdentity?> find(String providerId, String subject) async {
    await _ensure();
    final List<Map<String, Object?>> rows = await database.query(
      'SELECT provider_id, subject, user_id, email, linked_at FROM $table '
      'WHERE identity_key = ?',
      <Object?>[_key(providerId, subject)],
    );
    return rows.isEmpty ? null : _read(rows.first);
  }

  @override
  Future<bool> link(DVExternalIdentity identity) async {
    await _ensure();
    if (await find(identity.providerId, identity.subject) != null) return false;
    try {
      await database.execute(
        'INSERT INTO $table (identity_key, provider_id, subject, user_id, email, linked_at) '
        'VALUES (?, ?, ?, ?, ?, ?)',
        <Object?>[
          _key(identity.providerId, identity.subject),
          identity.providerId,
          identity.subject,
          identity.userId,
          identity.email,
          identity.linkedAt.toUtc().millisecondsSinceEpoch,
        ],
      );
      return true;
    } on Object {
      // The primary key decided a race between two callbacks.
      if (await find(identity.providerId, identity.subject) != null) return false;
      rethrow;
    }
  }

  @override
  Future<List<DVExternalIdentity>> forUser(String userId) async {
    await _ensure();
    final List<Map<String, Object?>> rows = await database.query(
      'SELECT provider_id, subject, user_id, email, linked_at FROM $table '
      'WHERE user_id = ?',
      <Object?>[userId],
    );
    return <DVExternalIdentity>[for (final Map<String, Object?> row in rows) _read(row)];
  }

  @override
  Future<bool> unlink(String providerId, String subject) async {
    await _ensure();
    final int affected = await database.execute(
      'DELETE FROM $table WHERE identity_key = ?',
      <Object?>[_key(providerId, subject)],
    );
    return affected > 0;
  }

  @override
  Future<void> savePending(String stateHash, DVExternalPending pending) async {
    await _ensure();
    // Expired starts go with every new one, so abandoned sign-ins do not
    // pile up.
    await database.execute(
      'DELETE FROM $pendingTable WHERE expires_at < ?',
      <Object?>[_clock().toUtc().millisecondsSinceEpoch],
    );
    await database.execute(
      'INSERT INTO $pendingTable (state_hash, provider_id, verifier, return_to, expires_at) '
      'VALUES (?, ?, ?, ?, ?)',
      <Object?>[
        stateHash,
        pending.providerId,
        pending.codeVerifier,
        // The origin rides in front of the path (a return path starts with
        // one slash), so the table keeps the shape it has.
        '${pending.origin ?? ''}${pending.returnTo}',
        pending.expiresAt.toUtc().millisecondsSinceEpoch,
      ],
    );
  }

  @override
  Future<DVExternalPending?> takePending(String stateHash) async {
    await _ensure();
    final List<Map<String, Object?>> rows = await database.query(
      'SELECT provider_id, verifier, return_to, expires_at FROM $pendingTable '
      'WHERE state_hash = ?',
      <Object?>[stateHash],
    );
    if (rows.isEmpty) return null;
    // Whoever deletes the row owns it: a racing second callback deletes
    // nothing and gets nothing.
    final int deleted = await database.execute(
      'DELETE FROM $pendingTable WHERE state_hash = ?',
      <Object?>[stateHash],
    );
    if (deleted < 1) return null;
    final Map<String, Object?> row = rows.first;
    final String stored = '${row['return_to']}';
    final Uri? from = stored.startsWith('http') ? Uri.tryParse(stored) : null;
    final String? origin = from == null || !from.hasAuthority ? null : from.origin;
    return DVExternalPending(
      providerId: '${row['provider_id']}',
      codeVerifier: '${row['verifier']}',
      returnTo: origin == null ? stored : stored.substring(origin.length),
      origin: origin,
      expiresAt: DateTime.fromMillisecondsSinceEpoch((row['expires_at'] as num).toInt(),
          isUtc: true),
    );
  }

  static DVExternalIdentity _read(Map<String, Object?> row) => DVExternalIdentity(
        providerId: '${row['provider_id']}',
        subject: '${row['subject']}',
        userId: '${row['user_id']}',
        email: row['email'] == null ? null : '${row['email']}',
        linkedAt: DateTime.fromMillisecondsSinceEpoch(
            (row['linked_at'] as num? ?? 0).toInt(),
            isUtc: true),
      );
}

/// What an application hook is told after a successful external sign-in.
class DVExternalSignInResult {
  const DVExternalSignInResult({
    required this.provider,
    required this.profile,
    required this.user,
    required this.accountCreated,
    required this.newlyLinked,
  });

  final DVExternalProvider provider;
  final DVExternalProfile profile;
  final AuthUser user;

  /// A local account was opened for this person just now.
  final bool accountCreated;

  /// The provider account was linked just now (to a new account or to the
  /// signed-in one).
  final bool newlyLinked;
}

/// An application hook refusing a sign-in. [code] goes to the sign-in page
/// as `external_error`.
class DVExternalSignInRefusal implements Exception {
  const DVExternalSignInRefusal([this.code = 'refused']);

  final String code;

  @override
  String toString() => 'DVExternalSignInRefusal($code)';
}

/// The registry and the routes. See the library comment for the guards.
class DVExternalSignIn {
  const DVExternalSignIn._();

  /// The route prefix. Outside the API base path on purpose: the callback is
  /// a URL registered with the provider, and must not move when the API does.
  static const String basePath = '/auth/external';
  static const String listPath = basePath;
  static const String startPattern = '$basePath/:provider/start';
  static const String callbackPattern = '$basePath/:provider/callback';

  /// The query parameter an error code reaches the sign-in page in.
  static const String errorParameter = 'external_error';

  /// How long a started sign-in may take to come back.
  static const Duration pendingLifetime = Duration(minutes: 10);

  /// How long an availability check may take before it counts as down.
  static Duration availabilityTimeout = const Duration(seconds: 3);

  /// How long an availability answer is kept: long while up, short while
  /// down, so a provider that has just been switched on is noticed soon.
  static Duration availableFor = const Duration(minutes: 10);
  static Duration unavailableFor = const Duration(minutes: 1);

  static final Map<String, ({bool up, DateTime until})> _availability =
      <String, ({bool up, DateTime until})>{};

  /// Starts per source in a window, before 429.
  static int startsPerSource = 30;
  static Duration startWindow = const Duration(minutes: 15);

  static const String _stateCookie = 'dv_external_state';

  static final Map<String, DVExternalProvider> _providers = <String, DVExternalProvider>{};
  static DVExternalIdentityStore? _store;
  static DVVelocityStore _starts = DVMemoryVelocityStore();
  static String _signInPage = '/login';
  static final List<Future<void> Function(DVExternalSignInResult result)> _hooks =
      <Future<void> Function(DVExternalSignInResult result)>[];
  static Random _random = Random.secure();

  /// The time pending sign-ins are measured by; a test moves it.
  static DateTime Function() clock = DateTime.now;

  /// Offers [provider]. Registering the same id again replaces it.
  static void register(DVExternalProvider provider) {
    _providers[provider.id] = provider;
    _availability.remove(provider.id);
  }

  /// Whether the provider [id] can sign people in now: registered, and its
  /// [DVExternalProvider.availabilityUrl] (if any) answered 2xx within
  /// [availabilityTimeout]. A hang, an error or any other status is down.
  /// For a page that shows a note instead of a button that would fail.
  static Future<bool> available(String id) async {
    final DVExternalProvider? provider = _providers[id];
    if (provider == null) return false;
    final Uri? url = provider.availabilityUrl;
    if (url == null) return true;
    final DateTime now = clock().toUtc();
    final ({bool up, DateTime until})? cached = _availability[id];
    if (cached != null && now.isBefore(cached.until)) return cached.up;
    bool up;
    try {
      final DVHttpResponse answer = await provider
          .transport(DVHttpRequest(url: url, method: 'GET', headers: const <String, String>{'accept': 'application/json'}))
          .timeout(availabilityTimeout);
      up = answer.statusCode >= 200 && answer.statusCode < 300;
    } on Object catch (error) {
      DVObservability.logger.warn(
          'The availability check of ${provider.id} failed (${error.runtimeType}); it counts as down.');
      up = false;
    }
    _availability[id] = (up: up, until: now.add(up ? availableFor : unavailableFor));
    return up;
  }

  static void unregister(String id) => _providers.remove(id);

  /// The providers offered, in registration order: what a sign-in page
  /// renders a button for.
  static List<DVExternalProvider> get providers =>
      List<DVExternalProvider>.unmodifiable(_providers.values);

  static DVExternalProvider? provider(String id) => _providers[id];

  /// Where a button links to. [returnTo] is kept only when it is a path on
  /// this origin.
  static String startPath(String providerId, {String? returnTo}) {
    final String path = '$basePath/${Uri.encodeComponent(providerId)}/start';
    final String? back = returnTo == null ? null : safeReturn(returnTo);
    return back == null || back == '/' ? path : '$path?return=${Uri.encodeQueryComponent(back)}';
  }

  /// The callback path to register with the provider, after the origin.
  static String callbackPath(String providerId) =>
      '$basePath/${Uri.encodeComponent(providerId)}/callback';

  /// Where links and pending sign-ins are kept. The generated server installs
  /// the database one when the application has a database and installed none.
  static void useStore(DVExternalIdentityStore store) => _store = store;

  static bool get storeInstalled => _store != null;

  /// Where starts are counted; the generated server passes the store the
  /// sign-in velocity limits use, so every process counts together.
  static void useStartCounter(DVVelocityStore store) => _starts = store;

  /// The page errors are sent to (default `/login`).
  static void useSignInPage(String path) {
    if (safeReturn(path) != path) {
      throw ArgumentError.value(path, 'path', 'must be a path on this origin, such as /login');
    }
    _signInPage = path;
  }

  /// Runs after every successful external sign-in, before the session is
  /// issued: create the application's own row for a new account, choose its
  /// role. Throw [DVExternalSignInRefusal] to refuse.
  static void onSignedIn(Future<void> Function(DVExternalSignInResult result) hook) =>
      _hooks.add(hook);

  /// The provider accounts linked to [userId].
  static Future<List<DVExternalIdentity>> identitiesOf(String userId) async {
    final DVExternalIdentityStore? store = _store;
    return store == null ? const <DVExternalIdentity>[] : store.forUser(userId);
  }

  /// Removes a link, e.g. from the person's own account page.
  static Future<bool> unlink(String providerId, String subject) async {
    final DVExternalIdentityStore? store = _store;
    return store != null && await store.unlink(providerId, subject);
  }

  /// Back to nothing registered, for a test.
  static void reset() {
    _providers.clear();
    _store = null;
    _starts = DVMemoryVelocityStore();
    _signInPage = '/login';
    _hooks.clear();
    _availability.clear();
    availabilityTimeout = const Duration(seconds: 3);
    availableFor = const Duration(minutes: 10);
    unavailableFor = const Duration(minutes: 1);
    _random = Random.secure();
    clock = DateTime.now;
    startsPerSource = 30;
    startWindow = const Duration(minutes: 15);
  }

  /// [raw] when it is a path on this origin, else null.
  static String? safeReturn(String? raw) {
    if (raw == null) return null;
    final String path = raw.trim();
    if (path.isEmpty || path.length > 1024) return null;
    if (!path.startsWith('/') || path.startsWith('//') || path.startsWith('/\\')) return null;
    if (path.codeUnits.any((int unit) => unit < 0x20 || unit == 0x7f || unit == 0x5c)) return null;
    final Uri? parsed = Uri.tryParse(path);
    if (parsed == null || parsed.hasScheme || parsed.hasAuthority) return null;
    return path;
  }

  // --- routes ----------------------------------------------------------------

  /// `GET /auth/external`: the providers offered, `[{id, label, start}]`.
  static Future<Response> list(Request request) async => _json(200, <String, Object?>{
        'providers': <Object?>[
          for (final DVExternalProvider p in _providers.values)
            <String, Object?>{
              'id': p.id,
              'label': p.label,
              'start': p.startPath(),
              'available': await available(p.id),
            },
        ],
      });

  /// `GET /auth/external/<provider>/start`.
  static Future<Response> start(Request request, String providerId) async {
    try {
      final DVExternalProvider? provider = _providers[providerId];
      if (provider == null) return _text(404, 'Not Found');
      final DVExternalIdentityStore? store = _store;
      if (store == null) return _fail('not_configured');
      if (!await available(provider.id)) return _fail('provider_unavailable');
      final String source = DVClientAddress.sourceOf(request);
      final DateTime now = clock().toUtc();
      final String counter = 'external-start:$source';
      if ((await _starts.since(counter, now.subtract(startWindow))).length >= startsPerSource) {
        return _text(429, 'Too Many Requests');
      }
      await _starts.record(counter, now, keepFor: startWindow);

      final DVOAuth2Authorization authorization =
          DVOAuth2Client(config: provider.config, transport: provider.transport, random: _random)
              .createAuthorization();
      final String returnTo = safeReturn(request.url.queryParameters['return']) ?? '/';
      await store.savePending(
        _hash(authorization.state),
        DVExternalPending(
          providerId: provider.id,
          codeVerifier: authorization.codeVerifier,
          returnTo: returnTo,
          expiresAt: now.add(pendingLifetime),
          origin: _tenantOrigin(request, provider),
        ),
      );
      return Response(
        303,
        headers: Headers(<String, Object?>{
          'location': authorization.url.toString(),
          'set-cookie': _stateCookieHeader(request, authorization.state),
          ..._noStore,
        }),
        body: Stream<List<int>>.value(const <int>[]),
      );
    } on Object catch (error) {
      DVObservability.logger.error(
          'An external sign-in could not start (${error.runtimeType}); the request was refused.');
      return _fail('unavailable');
    }
  }

  /// The origin of a start made on a subdomain of [provider]'s callback
  /// host (a tenant's `grand.example.com` for `example.com`), or null when
  /// it was made on the callback's own host or anywhere else. Only a
  /// subdomain: the start's host is the request's, and a host that is not
  /// the application's must never be where the provider's code is sent.
  static String? _tenantOrigin(Request request, DVExternalProvider provider) {
    final String? host = DVSessionScope.requestHost(request);
    final String callbackHost = provider.config.redirectUri.host.toLowerCase();
    if (host == null || host == callbackHost || !host.endsWith('.$callbackHost')) {
      return null;
    }
    final String scheme = DVSessionScope.requestSecure(request)
        ? 'https'
        : provider.config.redirectUri.scheme;
    return '$scheme://$host';
  }

  /// Where the provider's answer to a start made on a tenant's subdomain
  /// goes: that host's own callback, with the query as the provider sent it.
  /// The pending sign-in is put back for that host to take; one that is not
  /// a tenant's, or is for another provider or has expired, is spent here
  /// and the caller refuses it.
  static Future<String?> _forwardToTenant(Request request, DVExternalProvider provider,
      DVExternalIdentityStore store, String state) async {
    final String key = _hash(state);
    final DVExternalPending? pending = await store.takePending(key);
    final String? origin = pending?.origin;
    if (pending == null ||
        origin == null ||
        pending.providerId != provider.id ||
        !clock().toUtc().isBefore(pending.expiresAt)) {
      return null;
    }
    final Uri target = Uri.parse(origin);
    final String callbackHost = provider.config.redirectUri.host.toLowerCase();
    if (target.host == DVSessionScope.requestHost(request) ||
        !target.host.endsWith('.$callbackHost')) {
      return null;
    }
    await store.savePending(key, pending);
    return '$origin${callbackPath(provider.id)}?${request.url.query}';
  }

  /// `GET /auth/external/<provider>/callback`.
  static Future<Response> callback(Request request, String providerId) async {
    // Whatever happens next, the state cookie has done its job.
    final String clearState = _stateCookieHeader(request, '', clear: true);
    try {
      final DVExternalProvider? provider = _providers[providerId];
      if (provider == null) return _text(404, 'Not Found');
      final DVExternalIdentityStore? store = _store;
      if (store == null) return _fail('not_configured', clear: clearState);
      final Map<String, String> query = request.url.queryParameters;
      final String returnedState = query['state'] ?? '';
      final String? carried = _readStateCookie(request);
      if (returnedState.isNotEmpty && carried == null) {
        // Back on the callback the provider knows, from a sign-in that
        // started on a tenant's subdomain: the state cookie is on that host.
        // The answer goes there untouched, to be checked against it.
        final String? onward = await _forwardToTenant(request, provider, store, returnedState);
        if (onward != null) return _redirect(onward);
      }
      if (returnedState.isEmpty || carried == null || !_sameText(carried, returnedState)) {
        return _fail('state_mismatch', clear: clearState);
      }
      final DVExternalPending? pending = await store.takePending(_hash(returnedState));
      if (pending == null ||
          pending.providerId != provider.id ||
          !clock().toUtc().isBefore(pending.expiresAt) ||
          (pending.origin != null &&
              Uri.parse(pending.origin!).host != DVSessionScope.requestHost(request))) {
        return _fail('state_mismatch', clear: clearState);
      }
      if (query['error'] != null) {
        return _fail(query['error'] == 'access_denied' ? 'cancelled' : 'provider_refused',
            clear: clearState);
      }
      final String code = query['code'] ?? '';
      if (code.isEmpty) return _fail('provider_refused', clear: clearState);

      final DVOAuth2Client client =
          DVOAuth2Client(config: provider.config, transport: provider.transport);
      final DVExternalProfile profile;
      try {
        final DVOAuth2Tokens tokens = await client.exchangeCode(
          code: code,
          returnedState: returnedState,
          pending: DVOAuth2Authorization(
            url: provider.config.authorizationEndpoint,
            state: returnedState,
            codeVerifier: pending.codeVerifier,
          ),
        );
        profile = provider.profile(await client.fetchUserInfo(tokens));
      } on Object catch (error) {
        // The type only: an exception here can quote the provider's answer.
        DVObservability.logger.warn(
            'External sign-in with ${provider.id} failed at the provider (${error.runtimeType}).');
        return _fail('provider_failed', clear: clearState);
      }

      final _Outcome outcome = await _account(request, provider, profile, store);
      final String? refused = outcome.refused;
      if (refused != null) return _fail(refused, clear: clearState);
      final AuthUser user = outcome.user!;
      final DVExternalSignInResult result = DVExternalSignInResult(
        provider: provider,
        profile: profile,
        user: user,
        accountCreated: outcome.created,
        newlyLinked: outcome.linked,
      );
      try {
        for (final Future<void> Function(DVExternalSignInResult) hook in _hooks) {
          await hook(result);
        }
      } on DVExternalSignInRefusal catch (refusal) {
        return _fail(_codeText(refusal.code), clear: clearState);
      }
      if (outcome.alreadySignedIn) {
        return _redirect(pending.returnTo, cookies: <String>[clearState]);
      }
      if (DVAuthEndpoints.emailVerification == DVEmailVerificationPolicy.required &&
          user.emailVerified == false) {
        return _fail('email_not_verified', clear: clearState);
      }
      return await DVAuthEndpoints.signInByRedirect(
        request,
        user,
        to: pending.returnTo,
        secondFactorTo: _withQuery(_signInPage, <String, String>{
          'second_factor': '1',
          'return': pending.returnTo,
        }),
        refusedTo: _withQuery(_signInPage, <String, String>{errorParameter: 'account_deleted'}),
        extraCookies: <String>[clearState],
      );
    } on Object catch (error) {
      DVObservability.logger.error(
          'An external sign-in failed (${error.runtimeType}); the request was refused.');
      return _fail('unavailable', clear: clearState);
    }
  }

  static Future<_Outcome> _account(
    Request request,
    DVExternalProvider provider,
    DVExternalProfile profile,
    DVExternalIdentityStore store,
  ) async {
    final String? signedIn = await _signedInUser(request);
    final DVExternalIdentity? linked = await store.find(provider.id, profile.subject);
    if (linked != null) {
      if (signedIn != null && signedIn != linked.userId) {
        return const _Outcome.refused('linked_elsewhere');
      }
      final AuthUser? user = await _userOf(linked.userId);
      if (user == null) return const _Outcome.refused('account_missing');
      return _Outcome(user, alreadySignedIn: signedIn != null);
    }
    if (signedIn != null) {
      final AuthUser? user = await _userOf(signedIn);
      if (user == null) return const _Outcome.refused('account_missing');
      if (!await store.link(_identity(provider, profile, user.id))) {
        return const _Outcome.refused('linked_elsewhere');
      }
      return _Outcome(user, linked: true, alreadySignedIn: true);
    }
    final String? email = profile.email?.trim().toLowerCase();
    if (email == null || email.isEmpty || !email.contains('@')) {
      return const _Outcome.refused('no_email');
    }
    final AuthProvider? accounts = DVAuthEndpoints.accountProvider;
    if (accounts == null) return const _Outcome.refused('not_configured');
    if (accounts is DVAccountLookup &&
        await (accounts as DVAccountLookup).userByEmail(email) != null) {
      return const _Outcome.refused('email_in_use');
    }
    final AuthUser created;
    try {
      final AuthUser? made = await accounts.signUp(email, _unusablePassword(), name: profile.name);
      if (made == null) return const _Outcome.refused('not_configured');
      created = made;
    } on AuthException catch (error) {
      return _Outcome.refused(
          error.failure == AuthFailure.accountExists ? 'email_in_use' : 'no_email');
    }
    if (!await store.link(_identity(provider, profile, created.id))) {
      // Another callback for the same person linked first; that link wins and
      // this account is not used.
      final DVExternalIdentity? winner = await store.find(provider.id, profile.subject);
      final AuthUser? user = winner == null ? null : await _userOf(winner.userId);
      if (user == null) return const _Outcome.refused('unavailable');
      return _Outcome(user);
    }
    return _Outcome(created, created: true, linked: true);
  }

  static DVExternalIdentity _identity(
          DVExternalProvider provider, DVExternalProfile profile, String userId) =>
      DVExternalIdentity(
        providerId: provider.id,
        subject: profile.subject,
        userId: userId,
        email: profile.email,
        linkedAt: clock().toUtc(),
      );

  static Future<AuthUser?> _userOf(String id) async =>
      DVAuthEndpoints.accountDirectory?.userById(id);

  /// The person this browser is fully signed in as: a session still waiting
  /// for its second factor is nobody yet.
  static Future<String?> _signedInUser(Request request) async {
    final DVSessionAuthentication? stage = DVSessionAuthentication.installed;
    if (stage == null) return null;
    final String? token = stage.cookie.read(request.headers.get('cookie'),
        development: _plain(request, stage), host: DVSessionScope.requestHost(request));
    if (token == null) return null;
    final DVSession? session = (await DVSessionAuthentication.sessions
            .check(token, tenant: const DVTenants().currentTenant))
        .session;
    if (session == null || session.mfaPending) return null;
    return session.userId;
  }

  /// A password nobody knows: the account signs in through the provider, or
  /// after a password reset.
  static String _unusablePassword() =>
      base64Url.encode(List<int>.generate(32, (_) => _random.nextInt(256)));

  // --- the state cookie ------------------------------------------------------

  static bool _plain(Request request, DVSessionAuthentication? stage) =>
      (stage?.development ?? false) ||
      DVSessionCookie.plainLocal(
        request.url,
        forwardedProto: request.headers.get('x-forwarded-proto'),
        host: request.headers.get('host'),
      );

  static String _cookieName(bool plain) => plain ? _stateCookie : '__Host-$_stateCookie';

  /// Lax, because the callback is a top-level navigation from the provider's
  /// site; Strict would leave the cookie behind and refuse every sign-in.
  static String _stateCookieHeader(Request request, String value, {bool clear = false}) {
    final bool plain = _plain(request, DVSessionAuthentication.installed);
    return <String>[
      '${_cookieName(plain)}=$value',
      'Path=/',
      'HttpOnly',
      'SameSite=Lax',
      if (!plain) 'Secure',
      'Max-Age=${clear ? 0 : pendingLifetime.inSeconds}',
    ].join('; ');
  }

  static String? _readStateCookie(Request request) {
    final String header = request.headers.get('cookie') ?? '';
    final String name = _cookieName(_plain(request, DVSessionAuthentication.installed));
    for (final String part in header.split(';')) {
      final int equals = part.indexOf('=');
      if (equals < 0) continue;
      if (part.substring(0, equals).trim() == name) {
        final String value = part.substring(equals + 1).trim();
        return value.isEmpty ? null : value;
      }
    }
    return null;
  }

  static String _hash(String state) => crypto.sha256.convert(utf8.encode(state)).toString();

  static bool _sameText(String left, String right) {
    if (left.length != right.length) return false;
    int difference = 0;
    for (int i = 0; i < left.length; i++) {
      difference |= left.codeUnitAt(i) ^ right.codeUnitAt(i);
    }
    return difference == 0;
  }

  // --- answers ---------------------------------------------------------------

  static const Map<String, Object?> _noStore = <String, Object?>{
    'cache-control': 'no-store',
    'pragma': 'no-cache',
    'referrer-policy': 'no-referrer',
  };

  static final RegExp _codePattern = RegExp(r'^[a-z0-9_]{1,40}$');

  static String _codeText(String code) => _codePattern.hasMatch(code) ? code : 'refused';

  static String _withQuery(String path, Map<String, String> query) {
    final Uri uri = Uri.parse(path);
    return uri.replace(queryParameters: <String, String>{...uri.queryParameters, ...query}).toString();
  }

  static Response _fail(String code, {String? clear}) => _redirect(
        _withQuery(_signInPage, <String, String>{errorParameter: _codeText(code)}),
        cookies: <String>[if (clear != null) clear],
      );

  static Response _redirect(String to, {List<String> cookies = const <String>[]}) => Response(
        303,
        headers: Headers(<String, Object?>{
          'location': to,
          if (cookies.isNotEmpty) 'set-cookie': cookies,
          ..._noStore,
        }),
        body: Stream<List<int>>.value(const <int>[]),
      );

  static Response _json(int status, Map<String, Object?> body) => Response(
        status,
        headers: Headers(<String, Object?>{
          'content-type': 'application/json; charset=utf-8',
          ..._noStore,
        }),
        body: Stream<List<int>>.value(utf8.encode(jsonEncode(body))),
      );

  static Response _text(int status, String message) => Response(
        status,
        headers: Headers(<String, Object?>{
          'content-type': 'text/plain; charset=utf-8',
          ..._noStore,
        }),
        body: Stream<List<int>>.value(utf8.encode(message)),
      );
}

class _Outcome {
  const _Outcome(this.user,
      {this.created = false, this.linked = false, this.alreadySignedIn = false})
      : refused = null;

  const _Outcome.refused(this.refused)
      : user = null,
        created = false,
        linked = false,
        alreadySignedIn = false;

  final AuthUser? user;
  final String? refused;
  final bool created;
  final bool linked;
  final bool alreadySignedIn;
}
