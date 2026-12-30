/// Spam protection every form has without asking: a hidden field only a bot
/// fills (the honeypot), a signed stamp of when the form was drawn, and, when
/// the project names one, a challenge from a captcha provider.
///
/// The form asks the server for a stamp when it is drawn ([stampPath]); the
/// stamp is the issue time and a random nonce, signed with the application's
/// signing key (`DARTVEL_SIGNING_KEYS`, or the keys the server keeps in its
/// database). When the form is submitted, its requests carry the stamp, what
/// the honeypot holds (always empty for a person) and the challenge token in
/// three headers ([stampHeader], [trapHeader], [challengeHeader]), and the
/// server refuses:
///
/// * a stamp that is tampered with, signed by a key it does not hold, older
///   than `dartvel.forms.maximumAgeMinutes` or already used;
/// * a submission sooner than `dartvel.forms.minimumSeconds` (2 by default)
///   after the form was drawn -- faster than a person reads a label;
/// * a honeypot with anything in it;
/// * where a challenge is configured, a token its provider does not accept.
///
/// Refusals are quiet: the answer is the same few plain words whatever was
/// wrong ([DVFormVerdict.message]), so a bot learns nothing about which check
/// caught it, while a person who was simply quick is told to wait a moment
/// and try again. The reason goes to the log only.
///
/// What a form requires is the route's to say. Sign-up requires the proof of
/// a browser; a request with no browser headers is not a form being filled
/// in, so it is not asked for one, and a challenge, where there is one, is
/// required of every caller. Elsewhere proof that is present is checked and
/// proof that is absent is not required, because a backend function is also
/// called by code that has no form.
library dartvel_core.edge.form_protection;

import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart' as crypto;

import '../auth/secret_hash.dart' show DVSecretHash;
import '../auth/signed_routes.dart' show
        DVMemorySignedRouteStore,
        DVSignedRouteStore,
        DVSignedRoutes,
        DVSigningKey,
        DVSigningKeys;
import '../http/client_address.dart' show DVClientAddress;
import '../http/wintercg.dart';
import '../observability/observability.dart';
import 'bot_protection.dart';
import 'captcha_providers.dart';
import 'forms_config.dart';
import 'request_parts.dart';
import '../web/document_form.dart' show DVFormPosts;

/// What the protection concluded about one submission.
class DVFormVerdict {
  const DVFormVerdict.accepted()
      : accepted = true,
        reason = null,
        quiet = false;

  const DVFormVerdict.refused(String this.reason, {this.quiet = false})
      : accepted = false;

  final bool accepted;

  /// Why it was refused, for the log. Never sent to the client.
  final String? reason;

  /// Whether the refusal is one only a bot earns (a filled honeypot, a
  /// forged stamp): the person-facing words are the same either way.
  final bool quiet;

  /// What the person who submitted is told: the same words for every
  /// refusal, so the answer is no oracle.
  String get message => accepted ? '' : DVFormProtection.retryMessage;
}

/// Signs and checks the stamps that say when a form was drawn.
class DVFormStamps {
  DVFormStamps({
    required this.keys,
    this.minimumTime = const Duration(seconds: 2),
    DVSignedRouteStore? store,
    this.maximumAge = const Duration(hours: 24),
    DateTime Function()? clock,
    Random? random,
  })  : store = store ?? DVMemorySignedRouteStore(clock: clock),
        _clock = clock ?? DateTime.now,
        _random = random ?? Random.secure();

  final DVSigningKeys keys;

  /// Where a used stamp is recorded until it would have expired anyway:
  /// the store single-use links are spent in ([DVSignedRoutes.store]), the
  /// database when the application has one, so a stamp is used once
  /// across every process and every restart. In memory only when there
  /// is no database.
  final DVSignedRouteStore store;

  /// The least time between the form being drawn and being submitted.
  final Duration minimumTime;

  /// How long a drawn form may wait before it is submitted.
  final Duration maximumAge;

  final DateTime Function() _clock;
  final Random _random;

  /// How far a stamp may claim to be from the future: two processes'
  /// clocks disagree by a little.
  static const Duration _skew = Duration(seconds: 30);

  static const String _version = 'v1';

  /// A new stamp: `v1.<key id>.<issued ms>.<nonce>.<signature>`.
  String issue() {
    final int issued = _clock().toUtc().millisecondsSinceEpoch;
    final String nonce = base64Url
        .encode(List<int>.generate(12, (_) => _random.nextInt(256)))
        .replaceAll('=', '');
    final DVSigningKey key = keys.current;
    return '$_version.${key.id}.$issued.$nonce.${_sign(key, issued, nonce)}';
  }

  String _sign(DVSigningKey key, int issued, String nonce) => base64Url
      .encode(crypto.Hmac(crypto.sha256, utf8.encode(key.secret))
          .convert(utf8.encode('dartvel-form:$_version:$issued:$nonce'))
          .bytes)
      .replaceAll('=', '');

  /// Checks [stamp], and spends it when it passes. With [timing] false the
  /// minimum time is not asked for (a sign-in a password manager fills and
  /// submits in under a second); the signature, the age and the single use
  /// still are.
  Future<DVFormVerdict> verify(String? stamp, {bool timing = true}) async {
    if (stamp == null || stamp.isEmpty) {
      return const DVFormVerdict.refused('no form stamp');
    }
    final List<String> parts = stamp.split('.');
    if (parts.length != 5 || parts[0] != _version) {
      return const DVFormVerdict.refused('a form stamp of the wrong shape', quiet: true);
    }
    final DVSigningKey? key = keys.find(parts[1]);
    final int? issued = int.tryParse(parts[2]);
    if (key == null || issued == null) {
      return const DVFormVerdict.refused('a form stamp with a bad signature', quiet: true);
    }
    if (!_equal(_sign(key, issued, parts[3]), parts[4])) {
      return const DVFormVerdict.refused('a form stamp with a bad signature', quiet: true);
    }
    final int now = _clock().toUtc().millisecondsSinceEpoch;
    final int age = now - issued;
    if (age < -_skew.inMilliseconds) {
      return const DVFormVerdict.refused('a form stamp from the future', quiet: true);
    }
    if (age > maximumAge.inMilliseconds) {
      return const DVFormVerdict.refused('the form stamp expired');
    }
    if (timing && age < minimumTime.inMilliseconds) {
      return DVFormVerdict.refused('submitted too fast (${age}ms after the form was drawn)');
    }
    final bool first = await store.claim(
      DVSecretHash.of('form:${parts[1]}:${parts[3]}'),
      until: DateTime.fromMillisecondsSinceEpoch(issued + maximumAge.inMilliseconds, isUtc: true),
    );
    if (!first) {
      return const DVFormVerdict.refused('the form stamp was already used', quiet: true);
    }
    return const DVFormVerdict.accepted();
  }

  static bool _equal(String a, String b) {
    if (a.length != b.length) return false;
    int difference = 0;
    for (int i = 0; i < a.length; i++) {
      difference |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return difference == 0;
  }
}

/// The form proof a submission carries: its stamp, what its honeypot held,
/// and the challenge token, if the form drew a challenge.
class DVFormProof {
  const DVFormProof({required this.stamp, this.trap = '', this.challenge});

  final String stamp;
  final String trap;
  final String? challenge;

  Map<String, String> get headers => <String, String>{
        DVFormProtection.stampHeader: stamp,
        DVFormProtection.trapHeader: trap,
        if (challenge != null) DVFormProtection.challengeHeader: challenge!,
      };
}

final Object _proofKey = Object();

/// Runs [body] as a form's submission: every request the framework's
/// clients send to the application's own server while it runs carries
/// [proof] ([dvFormProofHeaders]).
R dvRunWithFormProof<R>(DVFormProof proof, R Function() body) =>
    runZoned(body, zoneValues: <Object?, Object?>{_proofKey: proof});

/// The headers of the form submission running now, or none.
///
/// The framework's own clients add these, and only to requests for the
/// application's own server: a third-party API never sees them, and would
/// turn its CORS preflight down for a header it does not know.
Map<String, String> dvFormProofHeaders() {
  final Object? proof = Zone.current[_proofKey];
  return proof is DVFormProof ? proof.headers : const <String, String>{};
}

/// The form protection a server runs, from `dartvel.forms`.
class DVFormProtection {
  DVFormProtection({
    required this.stamps,
    this.challenge,
    this.enabled = true,
  });

  final DVFormStamps stamps;

  /// The captcha provider, when the project configured one.
  final DVBotProtection? challenge;

  /// False when the project opted out (`dartvel.forms.spamProtection:
  /// false`): every check then passes.
  final bool enabled;

  /// Where a form asks for its stamp, under the API base path.
  static const String stampPath = '/forms/stamp';

  static const String stampHeader = 'x-dartvel-form-stamp';
  static const String trapHeader = 'x-dartvel-form-trap';
  static const String challengeHeader = 'x-dartvel-challenge';

  /// What a refused person reads.
  static const String retryMessage =
      'That did not go through. Wait a moment, then try again.';

  static DVFormProtection? _installed;

  /// The protection the server installed, or null.
  static DVFormProtection? get installed => _installed;

  static void install(DVFormProtection protection) => _installed = protection;

  static void uninstall() {
    _installed = null;
    _config = null;
  }

  /// Installs the protection `dartvel.forms` describes, as the generated
  /// server does at startup, after the signing keys.
  ///
  /// Stamps are signed with the application's signing keys
  /// ([DVSignedRoutes]) so every process verifies what any other issued.
  /// With none installed the process signs with a key of its own and says
  /// so: a stamp is then good only on the process that issued it. A
  /// challenge whose secret is not in [environment] stops the start
  /// ([StateError]): a form the project asked to protect is not served
  /// unprotected.
  static DVFormProtection configure(
    DVFormsConfig config, {
    required Map<String, String> environment,
  }) {
    _project = config;
    return _apply(config, environment, keepKeys: false);
  }

  /// What `dartvel.forms` in pubspec.yaml asked for, as the server started
  /// with it; null before [configure].
  static DVFormsConfig? get projectConfig => _project;
  static DVFormsConfig? _project;

  /// What the installed protection was made from: the project's, or the
  /// settings saved in Studio in their place.
  static DVFormsConfig? get config => _config;
  static DVFormsConfig? _config;

  /// Puts [settings], saved in Studio, in place of the project's
  /// `dartvel.forms`, or the project's back when null. Stamps already given
  /// out stay good: the signing keys are kept. Throws [StateError] naming
  /// the variable when a challenge's secret is not in [environment], and
  /// leaves the protection as it was.
  static DVFormProtection applySettings(
    DVFormsConfig? settings, {
    required Map<String, String> environment,
  }) =>
      _apply(settings ?? _project ?? const DVFormsConfig(), environment,
          keepKeys: true);

  static DVFormProtection _apply(
    DVFormsConfig config,
    Map<String, String> environment, {
    required bool keepKeys,
  }) {
    final DVFormStamps? kept = keepKeys ? _installed?.stamps : null;
    DVSigningKeys keys;
    DVSignedRouteStore? store;
    if (kept != null) {
      keys = kept.keys;
      store = kept.store;
    } else if (DVSignedRoutes.isInstalled) {
      keys = DVSignedRoutes.current.keys;
      store = DVSignedRoutes.current.store;
    } else {
      keys = DVSigningKeys(current: DVSigningKey.random('form'));
      if (config.spamProtection) {
        DVObservability.log(
            'No signing keys are installed, so form stamps are signed with a key '
            'of this process alone: set DARTVEL_SIGNING_KEYS to share one.',
            level: DVLogLevel.warn);
      }
    }
    final DVFormProtection protection = DVFormProtection(
      stamps: DVFormStamps(
        keys: keys,
        store: store,
        minimumTime: config.minimumTime,
        maximumAge: config.maximumAge,
      ),
      challenge: config.spamProtection ? config.challenge?.build(environment) : null,
      enabled: config.spamProtection,
    );
    install(protection);
    _config = config;
    return protection;
  }

  /// The check a generated route runs: null to go on, or the refusal to
  /// answer with. Passes when nothing is installed.
  static Future<Response?> guard(
    Request request, {
    required bool required,
    bool timing = true,
    bool anyCaller = false,
    String? action,
    Object? fields,
  }) async {
    final DVFormProtection? protection = _installed;
    if (protection == null) return null;
    final DVFormVerdict verdict = await protection.check(request,
        required: required,
        anyCaller: anyCaller,
        timing: timing,
        action: action,
        fields: fields is Map ? fields : null,
        source: DVClientAddress.sourceOf(request));
    return verdict.accepted ? null : refusal(verdict);
  }

  static const List<String> _browserHeaders = <String>[
    'origin',
    'sec-fetch-mode',
    'sec-fetch-site',
    'sec-fetch-dest',
  ];

  /// Checks [request]. [required] is whether a browser must have sent proof
  /// (sign-up), and with [anyCaller] every caller, browser or script (a
  /// function declared `formProof: DVFormCheck.required`); [timing] is
  /// whether the minimum time applies. [fields] is a form-encoded body: a
  /// server-rendered form posted with scripting off sends no headers, so its
  /// stamp and honeypot are its own fields ([DVFormPosts.stampField],
  /// [DVFormPosts.trapField]).
  Future<DVFormVerdict> check(
    Object request, {
    required bool required,
    bool timing = true,
    bool anyCaller = false,
    String? action,
    String? source,
    Map<Object?, Object?>? fields,
  }) async {
    if (!enabled) return const DVFormVerdict.accepted();
    String? field(String name) {
      final Object? value = fields?[name];
      return value is String ? value : null;
    }

    final String? stamp = dvEdgeHeader(request, stampHeader) ?? field(DVFormPosts.stampField);
    final String? trap = dvEdgeHeader(request, trapHeader) ?? field(DVFormPosts.trapField);
    final String? token = dvEdgeHeader(request, challengeHeader);
    final bool browser =
        _browserHeaders.any((String h) => dvEdgeHeader(request, h) != null);
    final bool present = stamp != null || trap != null;

    if (trap != null && trap.trim().isNotEmpty) {
      return _log(const DVFormVerdict.refused('the honeypot was filled in', quiet: true));
    }
    if (present || (required && (browser || anyCaller))) {
      final DVFormVerdict verdict = await stamps.verify(stamp, timing: timing);
      if (!verdict.accepted) return _log(verdict);
    }
    final DVBotProtection? provider = challenge;
    if (provider != null && (required || token != null)) {
      final DVBotVerdict verdict =
          await DVBotChallenge(provider, action: action).check(token, source: source);
      if (!verdict.human) {
        return _log(DVFormVerdict.refused(
            'the ${provider.provider} challenge was not passed: ${verdict.reason}'));
      }
    }
    return const DVFormVerdict.accepted();
  }

  static DVFormVerdict _log(DVFormVerdict verdict) {
    DVObservability.log('A form submission was refused: ${verdict.reason}.',
        level: DVLogLevel.info);
    return verdict;
  }

  /// The answer to a refused submission: 422 `form_refused`, the same plain
  /// words whatever was wrong.
  static Response refusal(DVFormVerdict verdict) => Response(
        422,
        headers: Headers(<String, Object?>{
          'content-type': 'application/json; charset=utf-8',
          'cache-control': 'no-store',
        }),
        body: Stream<List<int>>.value(utf8.encode(jsonEncode(<String, Object?>{
          'error': 'form_refused',
          'message': verdict.message,
        }))),
      );

  /// The answer to `GET <api>/forms/stamp`: a fresh stamp, the minimum time
  /// (so a form can hold its button until then) and the challenge to draw.
  Response stampResponse() {
    final DVBotProtection? provider = challenge;
    return Response(
      200,
      headers: Headers(<String, Object?>{
        'content-type': 'application/json; charset=utf-8',
        'cache-control': 'no-store',
      }),
      body: Stream<List<int>>.value(utf8.encode(jsonEncode(<String, Object?>{
        'enabled': enabled,
        'stamp': stamps.issue(),
        'minimumMs': stamps.minimumTime.inMilliseconds,
        'challenge': provider is DVCaptchaProtection
            ? <String, Object?>{
                'provider': provider.provider,
                'siteKey': provider.siteKey,
                if (provider is DVRecaptchaProtection) 'version': provider.version,
              }
            : null,
      }))),
    );
  }
}

/// What a form's request was refused with: `form_refused`, the spam check.
///
/// Its [message] is the same plain words whatever was wrong, meant for the
/// person: wait a moment and try again.
class DVFormRefused implements Exception {
  const DVFormRefused();

  String get message => DVFormProtection.retryMessage;

  @override
  String toString() => 'DVFormRefused: $message';
}

/// What `GET <api>/forms/stamp` answered: the stamp for a form being drawn,
/// and the challenge it should draw.
class DVFormTicket {
  const DVFormTicket({
    required this.stamp,
    this.enabled = true,
    this.minimumTime = const Duration(seconds: 2),
    this.challengeProvider,
    this.challengeSiteKey,
    this.challengeVersion,
  });

  final String stamp;
  final bool enabled;
  final Duration minimumTime;

  /// `turnstile`, `hcaptcha`, `recaptcha`, or null for no challenge.
  final String? challengeProvider;
  final String? challengeSiteKey;

  /// reCAPTCHA's version, 2 or 3.
  final int? challengeVersion;

  /// The ticket in [json], or null when it is not one.
  static DVFormTicket? fromJson(Object? json) {
    if (json is! Map) return null;
    final Object? stamp = json['stamp'];
    if (stamp is! String || stamp.isEmpty) return null;
    final Object? minimum = json['minimumMs'];
    final Object? challenge = json['challenge'];
    return DVFormTicket(
      stamp: stamp,
      enabled: json['enabled'] != false,
      minimumTime: Duration(milliseconds: minimum is int && minimum >= 0 ? minimum : 2000),
      challengeProvider: challenge is Map ? challenge['provider'] as String? : null,
      challengeSiteKey: challenge is Map ? challenge['siteKey'] as String? : null,
      challengeVersion: challenge is Map ? challenge['version'] as int? : null,
    );
  }
}
