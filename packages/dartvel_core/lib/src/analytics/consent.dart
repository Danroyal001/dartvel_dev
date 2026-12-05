/// Consent for measurement: declared categories, the choices people make
/// about them, and the record each choice leaves.
///
/// Every failure this guards against is silent. A category nobody can be
/// asked about on some platform is denied for ever there and nobody knows
/// why. A choice made under last year's categories quietly stands for this
/// year's. A grant the database never stored is honoured anyway, and the
/// evidence that consent existed is missing exactly when somebody asks for it.
library dartvel_core.analytics.consent;

import 'dart:async';
import 'dart:convert';
import 'dart:math';

import '../database/adapter.dart';
import '../database/framework_tables.dart';
import '../diagnostics/diagnostics.dart';
import '../observability/logging.dart';
import '../privacy/opt_out.dart';
import '../web/public_suffix.dart';
import 'consent_cookie.dart';

/// A purpose somebody can consent to, by name.
///
/// A constant rather than a string at each call, so a misspelt category is a
/// compile error instead of a second category that is denied for ever.
final class DVConsentCategory {
  const DVConsentCategory(this.name);

  /// What the application needs to function. Declared `required`, never
  /// asked, always granted.
  static const DVConsentCategory essential = DVConsentCategory('essential');

  final String name;

  @override
  bool operator ==(Object other) =>
      other is DVConsentCategory && other.name == name;

  @override
  int get hashCode => name.hashCode;

  @override
  String toString() => 'DVConsentCategory($name)';
}

/// One category as the policy declares it.
final class DVConsentDeclaration {
  const DVConsentDeclaration(
    this.category, {
    this.required = false,
    bool? defaultGranted,
    this.tracking = false,
  }) : _defaultGranted = defaultGranted;

  final DVConsentCategory category;

  /// Needed for the application to work: always granted and never asked.
  final bool required;

  final bool? _defaultGranted;

  /// The state before anybody answers. Denied unless declared otherwise, and
  /// always granted for a required category.
  bool get defaultGranted => _defaultGranted ?? required;

  /// Whether the category implies tracking across other companies' apps and
  /// sites, which on iOS and tvOS means the App Tracking Transparency prompt.
  final bool tracking;
}

/// How a platform asks.
enum DVConsentPrompt { banner, appTrackingTransparency, settingsScreen }

/// A build target and the ways it has of asking.
final class DVConsentTarget {
  const DVConsentTarget(
    this.name, {
    required this.prompts,
    this.tracksWithAppTrackingTransparency = false,
  });

  static const DVConsentTarget web = DVConsentTarget(
    'web',
    prompts: <DVConsentPrompt>{
      DVConsentPrompt.banner,
      DVConsentPrompt.settingsScreen,
    },
  );
  static const DVConsentTarget ios = DVConsentTarget(
    'ios',
    prompts: <DVConsentPrompt>{
      DVConsentPrompt.settingsScreen,
      DVConsentPrompt.appTrackingTransparency,
    },
    tracksWithAppTrackingTransparency: true,
  );
  static const DVConsentTarget tvos = DVConsentTarget(
    'tvos',
    prompts: <DVConsentPrompt>{
      DVConsentPrompt.settingsScreen,
      DVConsentPrompt.appTrackingTransparency,
    },
    tracksWithAppTrackingTransparency: true,
  );
  static const DVConsentTarget android = DVConsentTarget(
    'android',
    prompts: <DVConsentPrompt>{DVConsentPrompt.settingsScreen},
  );
  static const DVConsentTarget macos = DVConsentTarget(
    'macos',
    prompts: <DVConsentPrompt>{DVConsentPrompt.settingsScreen},
  );
  static const DVConsentTarget windows = DVConsentTarget(
    'windows',
    prompts: <DVConsentPrompt>{DVConsentPrompt.settingsScreen},
  );
  static const DVConsentTarget linux = DVConsentTarget(
    'linux',
    prompts: <DVConsentPrompt>{DVConsentPrompt.settingsScreen},
  );

  final String name;
  final Set<DVConsentPrompt> prompts;

  /// Whether a tracking category needs the App Tracking Transparency prompt
  /// here rather than any prompt at all.
  final bool tracksWithAppTrackingTransparency;
}

/// A problem with the declarations, found before anything runs.
final class DVAnalyticsFinding {
  const DVAnalyticsFinding({
    required this.code,
    required this.category,
    required this.target,
    required this.message,
  });

  final String code;
  final String category;
  final String? target;
  final String message;

  @override
  String toString() => '$code: $message';
}

/// The declared categories, and the version somebody set for them.
final class DVConsentPolicy {
  DVConsentPolicy({
    required this.version,
    required List<DVConsentDeclaration> categories,
    this.banner = const DVConsentBannerText(),
    String? domain,
  })  : categories = List<DVConsentDeclaration>.unmodifiable(categories),
        domain = dvConsentDomain(domain) {
    if (version.trim().isEmpty) {
      throw ArgumentError.value(version, 'version', 'must be set');
    }
    final Set<String> names = <String>{};
    for (final DVConsentDeclaration d in categories) {
      if (!names.add(d.category.name)) {
        throw ArgumentError.value(
            d.category.name, 'category', 'is declared twice');
      }
      if (d.required && !d.defaultGranted) {
        throw ArgumentError.value(d.category.name, 'category',
            'is required and cannot default to denied');
      }
    }
  }

  /// Reads `dartvel.analytics.consent` from `pubspec.yaml`.
  ///
  /// The version is required. Without one a changed set of categories could
  /// never ask again, and every earlier answer would stand for purposes
  /// nobody was asked about.
  ///
  /// Read strictly. A key it does not know is refused rather than skipped:
  /// `tracknig: true` skipped is a tracking category that never shows the App
  /// Tracking Transparency prompt, and `required: "yes"` read as false is a
  /// category the application needs defaulting to denied. Neither throws
  /// anywhere later, so the configuration is the only place to catch them.
  factory DVConsentPolicy.fromConfig(Map<String, Object?> consent) {
    for (final String key in consent.keys) {
      if (!_consentKeys.contains(key)) {
        throw ArgumentError.value(key, 'consent',
            'is not a consent setting; accepted: ${_consentKeys.join(', ')}');
      }
    }
    final Object? version = consent['version'];
    if (version == null || '$version'.trim().isEmpty) {
      throw ArgumentError.value(consent, 'consent',
          'declares no version; a changed policy could never ask again');
    }
    final Object? raw = consent['categories'];
    if (raw is! Map) {
      throw ArgumentError.value(raw, 'categories', 'must be a map');
    }
    final List<DVConsentDeclaration> declarations = <DVConsentDeclaration>[];
    for (final MapEntry<Object?, Object?> entry in raw.entries) {
      final Object? body = entry.value;
      if (body != null && body is! Map) {
        throw ArgumentError.value(body, '${entry.key}',
            'must be a map of ${_categoryKeys.join(', ')}, such as '
                '{ default: denied }');
      }
      final Map<Object?, Object?> fields =
          body is Map ? body : const <Object?, Object?>{};
      for (final Object? key in fields.keys) {
        if (!_categoryKeys.contains(key)) {
          throw ArgumentError.value(key, '${entry.key}',
              'is not a category setting; accepted: ${_categoryKeys.join(', ')}');
        }
      }
      bool flag(String key) {
        final Object? value = fields[key];
        if (value == null) return false;
        if (value is bool) return value;
        throw ArgumentError.value(
            value, '${entry.key}.$key', 'must be true or false');
      }

      final bool required = flag('required');
      final bool tracking = flag('tracking');
      final Object? def = fields['default'];
      final bool? granted = switch (def) {
        null => null,
        'denied' => false,
        'granted' => true,
        _ => throw ArgumentError.value(def, '${entry.key}.default',
            'must be granted or denied'),
      };
      declarations.add(DVConsentDeclaration(
        DVConsentCategory('${entry.key}'),
        required: required,
        defaultGranted: granted,
        tracking: tracking,
      ));
    }
    return DVConsentPolicy(
      version: '$version',
      categories: declarations,
      banner: DVConsentBannerText.fromConfig(consent['banner']),
      domain: consent.containsKey('domain') ? '${consent['domain'] ?? ''}' : null,
    );
  }

  static const List<String> _consentKeys = <String>[
    'version',
    'categories',
    'banner',
    'domain',
  ];
  static const List<String> _categoryKeys = <String>[
    'required',
    'default',
    'tracking',
  ];

  final String version;
  final List<DVConsentDeclaration> categories;

  /// What the consent banner says: `dartvel.analytics.consent.banner`.
  final DVConsentBannerText banner;

  /// `dartvel.analytics.consent.domain`: the domain one choice covers, such
  /// as `example.com` for `example.com`, `tools.example.com` and every
  /// `<tool>.tools.example.com`. Null keeps each host's choice to itself.
  ///
  /// A browser keeps consent per origin, so without it a visitor who answered
  /// on one host is asked again on every other. With it the latest choice
  /// also travels in a first-party `dv_consent` cookie for this domain
  /// (`Secure` over https, `SameSite=Lax`, a year), and each host adopts it
  /// into its own records as consent loads (see `consent_cookie.dart`).
  final String? domain;

  DVConsentDeclaration? declaration(DVConsentCategory category) {
    for (final DVConsentDeclaration d in categories) {
      if (d.category == category) return d;
    }
    return null;
  }

  /// The categories somebody can be asked about.
  Iterable<DVConsentDeclaration> get askable =>
      categories.where((DVConsentDeclaration d) => !d.required);

  /// `DV-ANALYTICS-002` for every declared category with no way to ask on a
  /// target the application builds for.
  List<DVAnalyticsFinding> check({required List<DVConsentTarget> targets}) =>
      <DVAnalyticsFinding>[
        for (final DVConsentTarget target in targets)
          for (final DVConsentDeclaration d in askable)
            if (target.prompts.isEmpty ||
                (d.tracking &&
                    target.tracksWithAppTrackingTransparency &&
                    !target.prompts
                        .contains(DVConsentPrompt.appTrackingTransparency)))
              DVAnalyticsFinding(
                code: 'DV-ANALYTICS-002',
                category: d.category.name,
                target: target.name,
                message: target.prompts.isEmpty
                    ? '"${d.category.name}" cannot be asked about on '
                        '${target.name}, so it would be denied there for ever'
                    : '"${d.category.name}" implies tracking and '
                        '${target.name} has no App Tracking Transparency '
                        'prompt',
              ),
      ];
}

/// One choice, as it was recorded.
final class DVConsentRecord {
  const DVConsentRecord({
    required this.id,
    required this.seq,
    required this.installId,
    required this.userId,
    required this.policyVersion,
    required this.asked,
    required this.answers,
    required this.prompt,
    required this.recordedAt,
  });

  final String id;
  final int seq;
  final String installId;
  final String? userId;
  final String policyVersion;
  final Set<String> asked;
  final Map<String, bool> answers;
  final DVConsentPrompt prompt;
  final DateTime recordedAt;

  Map<String, Object?> toJson() => <String, Object?>{
        'id': id,
        'seq': seq,
        'installId': installId,
        'userId': userId,
        'policyVersion': policyVersion,
        'asked': (asked.toList()..sort()),
        'answers': answers,
        'prompt': prompt.name,
        'recordedAt': recordedAt.toIso8601String(),
      };

  static DVConsentRecord fromRow(Map<String, Object?> row) {
    final Object? answers = jsonDecode('${row['answers']}');
    return DVConsentRecord(
      id: '${row['id']}',
      seq: row['seq'] is int ? row['seq']! as int : int.parse('${row['seq']}'),
      installId: '${row['install_id']}',
      userId: row['user_id'] as String?,
      policyVersion: '${row['policy_version']}',
      asked: <String>{
        for (final Object? a in jsonDecode('${row['asked']}') as List) '$a',
      },
      answers: <String, bool>{
        for (final MapEntry<Object?, Object?> e in (answers as Map).entries)
          '${e.key}': e.value == true,
      },
      prompt: DVConsentPrompt.values.byName('${row['prompt']}'),
      recordedAt: DateTime.parse('${row['recorded_at']}'),
    );
  }
}

/// Which categories a change granted and which it withdrew.
final class DVConsentChange {
  const DVConsentChange({required this.granted, required this.withdrawn});

  final Set<DVConsentCategory> granted;
  final Set<DVConsentCategory> withdrawn;
}

/// The consent state of one install, read from its records.
class DVConsent {
  DVConsent({
    required this.policy,
    required this.database,
    required this.installId,
    DateTime Function()? clock,
    void Function(String code, String message)? onDiagnostic,
    this.sharedCookie,
  })  : _clock = clock ?? DateTime.now,
        _diagnose = onDiagnostic ?? dvLogAnalyticsDiagnostic;

  static const String table = 'dv_consent_records';

  /// The browser's cookies, through which a choice reaches the application's
  /// other hosts under [DVConsentPolicy.domain]. Used only when the policy
  /// names a domain; null outside a browser.
  final DVConsentCookieJar? sharedCookie;

  final DVConsentPolicy policy;
  final DVDatabaseAdapter database;

  /// The install the prompt was shown on. Consent is asked on a device before
  /// anybody signs in, so it belongs to the install, with the user recorded
  /// beside it when one is known.
  final String installId;

  final DateTime Function() _clock;
  final void Function(String code, String message) _diagnose;

  /// Answers recorded under the current policy version, or null when there
  /// are none.
  Map<String, bool>? _answers;

  /// Withdrawals that could not be written: collection stops anyway, since
  /// stopping loses nothing, but they are not evidence of anything.
  final Set<String> _unrecordedWithdrawals = <String>{};

  final List<void Function(DVConsentChange change)> _listeners =
      <void Function(DVConsentChange change)>[];

  Future<void> ensureSchema() => dvEnsureFrameworkTable(
        database,
        'CREATE TABLE IF NOT EXISTS $table (id TEXT, seq BIGINT, '
        'install_id TEXT, user_id TEXT, policy_version TEXT, asked TEXT, '
        'answers TEXT, prompt TEXT, recorded_at TEXT)',
      );

  /// Reads the latest choice for this install. A choice made under another
  /// version of the categories is not consent to this one, so it leaves every
  /// category at its default and [needsPrompt] true.
  ///
  /// Listeners are not told: loading is reading what was already so.
  Future<void> load() async {
    final List<DVConsentRecord> mine = await records();
    _answers = null;
    // Every choice under this version, oldest first: a partial choice -- a
    // withdrawal of one category from the settings screen -- keeps the
    // earlier answers for the categories it did not present, after a
    // restart exactly as before it. Reading only the latest record forgot
    // them, so a visitor who withdrew marketing found analytics withdrawn
    // too on their next visit.
    DateTime? latest;
    for (final DVConsentRecord record in mine) {
      if (record.policyVersion != policy.version) continue;
      _answers = <String, bool>{...?_answers, ...record.answers};
      latest = record.recordedAt;
    }
    await _shareAcrossHosts(latest);
  }

  /// With [DVConsentPolicy.domain] set: adopts a newer choice another host
  /// of the application left in the shared cookie, or shares this host's own
  /// when the cookie has none, an older one, or one under another version.
  /// [latest] is when this host last recorded a choice under this version.
  Future<void> _shareAcrossHosts(DateTime? latest) async {
    final DVConsentCookieJar? jar = sharedCookie;
    final String? domain = policy.domain;
    if (jar == null || domain == null) return;
    final DVConsentSharedChoice? shared =
        DVConsentCookie.decode(jar.read(DVConsentCookie.name));
    final bool usable = shared != null && shared.version == policy.version;
    if (usable && (latest == null || shared.recordedAt.isAfter(latest))) {
      final Map<DVConsentCategory, bool> answers = <DVConsentCategory, bool>{
        for (final MapEntry<String, bool> e in shared.answers.entries)
          if (policy.declaration(DVConsentCategory(e.key)) case final DVConsentDeclaration d
              when !d.required)
            d.category: e.value,
      };
      if (answers.isEmpty) return;
      // Kept as this host's own record, so the evidence sits beside the data
      // it allows; not written back, since it is the cookie's own choice.
      await _record(answers, prompt: shared.prompt, at: shared.recordedAt, share: false);
      return;
    }
    if (_answers != null && (!usable || shared.recordedAt.isBefore(latest!))) {
      _writeShared(latest ?? _clock().toUtc());
    }
  }

  void _writeShared(DateTime at) {
    final DVConsentCookieJar? jar = sharedCookie;
    final String? domain = policy.domain;
    final Map<String, bool>? answers = _answers;
    if (jar == null || domain == null || answers == null) return;
    try {
      jar.write(
        DVConsentCookie.name,
        DVConsentCookie.encode(
          version: policy.version,
          answers: answers,
          recordedAt: at,
          prompt: _lastPrompt,
        ),
        domain: DVConsentCookie.domainFor(jar.host, domain),
        secure: jar.secure,
        maxAge: DVConsentCookie.maxAge,
        sameSite: 'Lax',
      );
    } on Object catch (error) {
      _diagnose('DV-ANALYTICS-006',
          'a consent choice could not be shared with the other hosts ($error)');
    }
  }

  DVConsentPrompt _lastPrompt = DVConsentPrompt.banner;

  /// Whether nobody has answered under the current version.
  bool get needsPrompt => _answers == null;

  DVConsentDeclaration _declared(DVConsentCategory category) {
    final DVConsentDeclaration? d = policy.declaration(category);
    if (d == null) {
      throw ArgumentError.value(category.name, 'category',
          'is not declared in the consent policy ${policy.version}');
    }
    return d;
  }

  bool isGranted(DVConsentCategory category) {
    final DVConsentDeclaration d = _declared(category);
    if (d.required) return true;
    // A Global Privacy Control signal on the request is an opt-out of sale
    // and sharing, and a tracking category is what that means here. It beats
    // a recorded grant deliberately: the header is the person's own
    // instruction, sent now, and the stored answer is what they clicked once.
    // Categories that are not tracking are untouched -- the law asked about
    // sale and sharing, not about measurement.
    if (d.tracking && dvPrivacyOptOut) return false;
    if (_unrecordedWithdrawals.contains(category.name)) return false;
    return _answers?[category.name] ?? d.defaultGranted;
  }

  /// [userId] when [category] is granted, and null otherwise: an identity
  /// bound to a purpose goes where the purpose goes and nowhere else.
  String? boundIdentity(DVConsentCategory category, {required String? userId}) =>
      isGranted(category) ? userId : null;

  void addListener(void Function(DVConsentChange change) listener) =>
      _listeners.add(listener);

  void removeListener(void Function(DVConsentChange change) listener) =>
      _listeners.remove(listener);

  final List<void Function()> _answerListeners = <void Function()>[];

  /// Calls [listener] after every answer is recorded, including one that
  /// changes nothing -- a "No thanks" to categories that were denied by
  /// default is still an answer, and what was waiting for one (a first touch
  /// held in memory) has to hear it. [addListener] hears changes only.
  void addAnswerListener(void Function() listener) =>
      _answerListeners.add(listener);

  /// Records a choice, and returns whether it was written.
  ///
  /// A grant that cannot be written is not treated as consent
  /// (`DV-ANALYTICS-006`). A withdrawal that cannot be written still stops
  /// collection, because stopping loses nothing, and is reported the same
  /// way. A category that was [asked] and not answered is denied.
  Future<bool> record(
    Map<DVConsentCategory, bool> answers, {
    Set<DVConsentCategory>? asked,
    DVConsentPrompt prompt = DVConsentPrompt.settingsScreen,
    String? userId,
  }) =>
      _record(answers, asked: asked, prompt: prompt, userId: userId);

  Future<bool> _record(
    Map<DVConsentCategory, bool> answers, {
    Set<DVConsentCategory>? asked,
    DVConsentPrompt prompt = DVConsentPrompt.settingsScreen,
    String? userId,
    DateTime? at,
    bool share = true,
  }) async {
    final Set<DVConsentCategory> presented = <DVConsentCategory>{
      ...?asked,
      ...answers.keys,
    };
    for (final DVConsentCategory c in presented) {
      _declared(c);
    }
    final Map<String, bool> resolved = <String, bool>{
      for (final DVConsentCategory c in presented)
        if (!_declared(c).required) c.name: answers[c] ?? false,
    };
    final Map<DVConsentCategory, bool> before = _snapshot();

    final DateTime when = (at ?? _clock()).toUtc();
    try {
      final List<DVConsentRecord> mine = await records();
      final int seq = mine.isEmpty ? 1 : mine.last.seq + 1;
      await database.execute(
        'INSERT INTO $table (id, seq, install_id, user_id, policy_version, '
        'asked, answers, prompt, recorded_at) '
        'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)',
        <Object?>[
          _randomId(),
          seq,
          installId,
          userId,
          policy.version,
          jsonEncode(resolved.keys.toList()..sort()),
          jsonEncode(resolved),
          prompt.name,
          when.toIso8601String(),
        ],
      );
    } on Object catch (error) {
      _diagnose(
        'DV-ANALYTICS-006',
        'a consent choice could not be recorded ($error); it is not treated '
            'as consent',
      );
      for (final MapEntry<String, bool> e in resolved.entries) {
        if (!e.value) _unrecordedWithdrawals.add(e.key);
      }
      _notify(before);
      return false;
    }

    _answers = <String, bool>{
      // A partial choice under the same version keeps the earlier answers
      // for the categories it did not present.
      ...?_answers,
      ...resolved,
    };
    _unrecordedWithdrawals.removeAll(resolved.keys);
    _lastPrompt = prompt;
    if (share) _writeShared(when);
    _notify(before);
    for (final void Function() listener
        in List<void Function()>.of(_answerListeners)) {
      listener();
    }
    return true;
  }

  Map<DVConsentCategory, bool> _snapshot() => <DVConsentCategory, bool>{
        for (final DVConsentDeclaration d in policy.categories)
          d.category: isGranted(d.category),
      };

  void _notify(Map<DVConsentCategory, bool> before) {
    final Map<DVConsentCategory, bool> after = _snapshot();
    final DVConsentChange change = DVConsentChange(
      granted: <DVConsentCategory>{
        for (final DVConsentCategory c in after.keys)
          if (after[c]! && !before[c]!) c,
      },
      withdrawn: <DVConsentCategory>{
        for (final DVConsentCategory c in after.keys)
          if (!after[c]! && before[c]!) c,
      },
    );
    if (change.granted.isEmpty && change.withdrawn.isEmpty) return;
    for (final void Function(DVConsentChange) listener
        in List<void Function(DVConsentChange)>.of(_listeners)) {
      listener(change);
    }
  }

  /// Records for this install, oldest first; or, given [subject], every
  /// record whose install or user is [subject].
  Future<List<DVConsentRecord>> records({String? subject}) async {
    final List<Map<String, Object?>> rows = subject == null
        ? await database.query(
            'SELECT * FROM $table WHERE install_id = ?', <Object?>[installId])
        : await database.query('SELECT * FROM $table');
    return <DVConsentRecord>[
      for (final Map<String, Object?> row in rows)
        if (subject == null ||
            '${row['install_id']}' == subject ||
            (row['user_id'] != null && '${row['user_id']}' == subject))
          DVConsentRecord.fromRow(row),
    ]..sort((DVConsentRecord a, DVConsentRecord b) {
        final int bySeq = a.seq.compareTo(b.seq);
        return bySeq != 0 ? bySeq : a.recordedAt.compareTo(b.recordedAt);
      });
  }

  /// Replaces [subject] on every record naming it with [pseudonym], keeping
  /// what was asked, what was answered, when, and under which version.
  ///
  /// The install id goes too: it ties the record to a device, which is
  /// personal data as much as the account is. Returns how many records were
  /// kept this way.
  Future<int> pseudonymize(String subject, String pseudonym) async {
    final List<DVConsentRecord> named = await records(subject: subject);
    for (final DVConsentRecord r in named) {
      await database.execute(
        'UPDATE $table SET install_id = ?, user_id = ? WHERE id = ?',
        <Object?>[pseudonym, r.userId == null ? null : pseudonym, r.id],
      );
    }
    return named.length;
  }
}

final Random _random = Random.secure();

/// A random identifier with no structure anybody could read anything from.
String dvAnalyticsRandomId() => <String>[
      for (int i = 0; i < 16; i++)
        _random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ].join();

String _randomId() => dvAnalyticsRandomId();

final DVLogger _analyticsLogger = DVLogger();

/// Logs an analytics diagnostic at the level the registry gives its code.
void dvLogAnalyticsDiagnostic(String code, String message) {
  final String level = DVDiagnostics.all
          .where((DVDiagnostic d) => d.code == code)
          .firstOrNull
          ?.level ??
      'warning';
  _analyticsLogger.log(
    '$code: $message',
    level: switch (level) {
      'debug' => DVLogLevel.debug,
      'info' => DVLogLevel.info,
      'error' => DVLogLevel.error,
      _ => DVLogLevel.warn,
    },
    context: <String, Object?>{'code': code},
  );
}

/// The consent banner's words and privacy link,
/// `dartvel.analytics.consent.banner` in pubspec.yaml:
///
/// ```yaml
/// dartvel:
///   analytics:
///     consent:
///       version: "2026-11-18"
///       categories: { ... }
///       banner:
///         title: We value your privacy
///         body: We use cookies to measure which ads bring visitors.
///         privacyUrl: /privacy
/// ```
///
/// Every key is optional. Without [body] the banner names the categories it
/// asks about; without [privacyUrl] it shows no link.
final class DVConsentBannerText {
  const DVConsentBannerText({
    this.title = 'Your privacy choices',
    this.body,
    this.privacyUrl,
    this.privacyLabel = 'Privacy policy',
    this.acceptLabel = 'Accept all',
    this.rejectLabel = 'Reject all',
    this.settingsLabel = 'Settings',
  });

  final String title;
  final String? body;

  /// A web address (`https://...`) or a path on this site (`/privacy`).
  final String? privacyUrl;
  final String privacyLabel;
  final String acceptLabel;
  final String rejectLabel;
  final String settingsLabel;

  /// Reads `dartvel.analytics.consent.banner`. Null is the defaults; an
  /// unknown key, a value that is not text, or a privacy link that is not a
  /// web address or a path is refused.
  factory DVConsentBannerText.fromConfig(Object? config) {
    if (config == null) return const DVConsentBannerText();
    if (config is! Map) {
      throw ArgumentError.value(config, 'banner',
          'must be a map, such as { title: ..., privacyUrl: /privacy }');
    }
    for (final Object? key in config.keys) {
      if (!_keys.contains(key)) {
        throw ArgumentError.value(key, 'banner',
            'is not a banner setting; accepted: ${_keys.join(', ')}');
      }
    }
    String? text(String key) {
      final Object? value = config[key];
      if (value == null) return null;
      if (value is! String) {
        throw ArgumentError.value(value, 'banner.$key', 'must be text');
      }
      return value;
    }

    final String? privacyUrl = text('privacyUrl');
    if (privacyUrl != null) {
      final Uri? uri = Uri.tryParse(privacyUrl.trim());
      final bool web = uri != null &&
          (uri.scheme == 'https' || uri.scheme == 'http') &&
          uri.host.isNotEmpty;
      final bool path = privacyUrl.trim().startsWith('/') &&
          !privacyUrl.trim().startsWith('//');
      if (!web && !path) {
        throw ArgumentError.value(privacyUrl, 'banner.privacyUrl',
            'must be a web address (https://...) or a path on this site '
                '(/privacy)');
      }
    }
    const DVConsentBannerText defaults = DVConsentBannerText();
    return DVConsentBannerText(
      title: text('title') ?? defaults.title,
      body: text('body'),
      privacyUrl: privacyUrl?.trim(),
      privacyLabel: text('privacyLabel') ?? defaults.privacyLabel,
      acceptLabel: text('acceptLabel') ?? defaults.acceptLabel,
      rejectLabel: text('rejectLabel') ?? defaults.rejectLabel,
      settingsLabel: text('settingsLabel') ?? defaults.settingsLabel,
    );
  }

  static const List<String> _keys = <String>[
    'title',
    'body',
    'privacyUrl',
    'privacyLabel',
    'acceptLabel',
    'rejectLabel',
    'settingsLabel',
  ];
}

/// [domain] as `dartvel.analytics.consent.domain` gives it, checked: lower
/// case, without a leading dot; null when not given. A public suffix, an
/// address or anything that is not a host name is refused, since a browser
/// drops a cookie for it without a word.
String? dvConsentDomain(String? domain) {
  if (domain == null) return null;
  String name = domain.trim().toLowerCase();
  if (name.startsWith('.')) name = name.substring(1);
  if (dvIsPublicSuffix(name)) {
    throw ArgumentError.value(domain, 'domain',
        'is a public suffix; a browser refuses a cookie for it, so consent '
            'could not be shared. Name the site\'s own domain, such as example.com');
  }
  if (!RegExp(r'^[a-z0-9-]+(\.[a-z0-9-]+)+$').hasMatch(name) ||
      RegExp(r'^[0-9.]+$').hasMatch(name) ||
      dvRegistrableDomain(name) == null) {
    throw ArgumentError.value(domain, 'domain',
        'is not a domain name the hosts can share a cookie under, such as example.com');
  }
  return name;
}
