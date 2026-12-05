/// What a running application reaches as `DV.Analytics` and `DV.Privacy`.
///
/// The pipeline ([DVAnalytics]), consent ([DVConsent]) and the privacy walk
/// ([DVPrivacy]) are complete on their own and were reachable from nothing:
/// an application had to construct all three, in the right order, over the
/// right database, and remember to hand the analytics adapters to the
/// erasure. Every way of getting that wrong is silent, so it is done once
/// here and started by the generated runtime from `dartvel.analytics`.
library dartvel_core.analytics.runtime;

import 'dart:async';
import 'dart:convert';

import '../../dartvel.dart' show DVQueues;
import '../database/adapter.dart';
import '../modules/modules.dart' show dvModuleRegistry;
import '../observability/observability.dart';
import '../privacy/privacy.dart';
import '../scheduling/scheduler.dart';
import 'attribution.dart';
import 'consent.dart';
import 'consent_cookie.dart' show dvConsentCookieJar;
import 'interactions.dart' show DVInteractionSettings, DVInteractions;
import 'product_analytics.dart';
import 'standard_events.dart';

/// `dartvel.analytics` from pubspec.yaml, checked.
final class DVAnalyticsSettings {
  DVAnalyticsSettings({
    required this.consent,
    this.flagExposureCategory,
    this.sessionCap = 1000,
    this.interactions,
  }) {
    final DVConsentCategory? flags = flagExposureCategory;
    if (flags != null && consent.declaration(flags) == null) {
      throw DVAnalyticsConfigurationError(
          null,
          'dartvel.analytics.flags.category: "${flags.name}" is not a '
          'category dartvel.analytics.consent declares');
    }
    if (sessionCap < 1) {
      throw DVAnalyticsConfigurationError(null,
          'dartvel.analytics.sessionCap: must be at least 1, not $sessionCap');
    }
  }

  /// Reads `dartvel.analytics`, refusing anything it does not understand.
  ///
  /// A misspelt key skipped is a setting the application believes it made:
  /// `consnet:` would leave the pipeline with no policy, and a flag category
  /// read as absent would leave an experiment recording nobody. So each is an
  /// error naming the key and what is accepted, and `dartvel build` stops on
  /// it.
  factory DVAnalyticsSettings.fromConfig(Map<Object?, Object?> analytics) {
    Never refuse(String message) =>
        throw DVAnalyticsConfigurationError(null, message);

    for (final Object? key in analytics.keys) {
      if (!_keys.contains(key)) {
        refuse('dartvel.analytics.$key is not a setting Dartvel reads; '
            'accepted: ${_keys.join(', ')}');
      }
    }

    final Object? store = analytics['store'];
    if (store != null && store != 'database') {
      refuse('dartvel.analytics.store: "$store" is not a store Dartvel has; '
          'accepted: database. A hosted provider is an adapter configured in '
          'code, not a store');
    }

    final Object? consent = analytics['consent'];
    if (consent is! Map) {
      refuse('dartvel.analytics.consent is required: analytics with no '
          'consent policy has nothing to check an event against. Declare a '
          'version and the categories');
    }
    final DVConsentPolicy policy;
    try {
      policy = DVConsentPolicy.fromConfig(<String, Object?>{
        for (final MapEntry<Object?, Object?> e in consent.entries)
          '${e.key}': e.value,
      });
    } on ArgumentError catch (error) {
      refuse('dartvel.analytics.consent: '
          '${error.name == null ? '' : '${error.name} '}${error.message}'
          '${error.invalidValue == null || error.invalidValue is Map ? '' : ' (${error.invalidValue})'}');
    }

    DVConsentCategory? flagCategory;
    final Object? flags = analytics['flags'];
    if (flags != null) {
      if (flags is! Map) {
        refuse('dartvel.analytics.flags must be a map, such as '
            '{ category: product }');
      }
      for (final Object? key in flags.keys) {
        if (key != 'category') {
          refuse('dartvel.analytics.flags.$key is not a setting Dartvel '
              'reads; accepted: category');
        }
      }
      final Object? category = flags['category'];
      if (category is! String || category.trim().isEmpty) {
        refuse('dartvel.analytics.flags.category must name a consent '
            'category');
      }
      flagCategory = DVConsentCategory(category.trim());
    }

    final Object? cap = analytics['sessionCap'];
    if (cap != null && (cap is! int || cap < 1)) {
      refuse('dartvel.analytics.sessionCap: must be a whole number of at '
          'least 1, not $cap');
    }

    return DVAnalyticsSettings(
      consent: policy,
      flagExposureCategory: flagCategory,
      sessionCap: cap is int ? cap : 1000,
      interactions: DVInteractionSettings.fromConfig(analytics['interactions'],
          consent: policy),
    );
  }

  static const List<String> _keys = <String>[
    'store',
    'consent',
    'flags',
    'sessionCap',
    'interactions',
  ];

  final DVConsentPolicy consent;

  /// The category Feature Flags' exposures are recorded under, or null when
  /// exposure is not recorded.
  final DVConsentCategory? flagExposureCategory;

  /// Events of one name per session past which the rest are dropped.
  final int sessionCap;
  /// First-party interaction analytics (`dartvel.analytics.interactions`),
  /// First-party interaction analytics (),
  /// or null when it is off. See [DVInteractions].
  final DVInteractionSettings? interactions;
}

/// The analytics pipeline for this process, as `DV.Analytics`.
///
/// Started once, by the generated runtime. Everything it does waits for the
/// stored consent to have been read: an event tracked in the first
/// milliseconds of a launch would otherwise be judged against the declared
/// defaults rather than against what the person chose, and a category that
/// defaults to granted would record an event from somebody who withdrew it
/// yesterday.
class DVAnalyticsRuntime {
  DVAnalyticsRuntime._(this.settings, this._providers, this._sensitiveFields);

  static DVAnalyticsRuntime? _current;

  /// The name of the row in the identity table holding this install's id.
  static const String installIdKey = 'install';

  /// The configured runtime.
  ///
  /// Throws until one is started. An application that never declared
  /// analytics has no policy, and a pipeline invented for it would either
  /// record everything or nothing without saying which.
  static DVAnalyticsRuntime get current =>
      _current ??
      (throw StateError(
          'DV.Analytics is not configured. Declare dartvel.analytics, with a '
          'consent policy, in pubspec.yaml; the generated runtime starts it '
          'from there.'));

  /// Whether a runtime has been started in this process.
  static bool get isConfigured => _current != null;

  /// Forgets the runtime, for tests.
  static void resetForTest() {
    _current = null;
    _startListeners.clear();
  }

  static final List<void Function(DVAnalyticsRuntime runtime)> _startListeners =
      <void Function(DVAnalyticsRuntime runtime)>[];

  /// Calls [listener] with the runtime once it is started: now, if it is
  /// already, or when [start] is called.
  ///
  /// For code that starts before the runtime does and needs it -- an
  /// analytics module, which the generated client starts before
  /// `DV.Analytics`. Asking [isConfigured] at that moment answered no, and a
  /// module that took the answer listened to nothing: the visitor's consent
  /// never reached it and it never loaded its script. An application that
  /// declares no `dartvel.analytics` never starts one, and [listener] is
  /// never called.
  static void whenStarted(void Function(DVAnalyticsRuntime runtime) listener) {
    final DVAnalyticsRuntime? current = _current;
    if (current != null) {
      listener(current);
      return;
    }
    _startListeners.add(listener);
  }

  final DVAnalyticsSettings settings;
  final List<DVAnalyticsProvider> _providers;
  final Set<String> _sensitiveFields;
  final Completer<DVAnalytics> _pipeline = Completer<DVAnalytics>();
  DVAnalytics? _ready;
  final List<void Function()> _readyListeners = <void Function()>[];

  /// Starts the pipeline over the database [database] opens, and makes it
  /// the process's `DV.Analytics`.
  ///
  /// Returns at once. The database is opened, the install id read or made,
  /// the stored consent loaded, Feature Flags connected when
  /// [DVAnalyticsSettings.flagExposureCategory] is set, and the analytics
  /// adapters installed into [DVPrivacyRuntime] -- in that order, and before
  /// any tracked event is judged.
  static DVAnalyticsRuntime start({
    required DVAnalyticsSettings settings,
    required FutureOr<DVDatabaseAdapter> Function() database,
    List<DVAnalyticsProvider> providers = const <DVAnalyticsProvider>[],
    Set<String> sensitiveFields = const <String>{},
  }) {
    // In a browser, the address the visitor landed on, before the first
    // route change takes its campaign out. Nothing anywhere else.
    DVAttribution.captureLanding();
    final DVAnalyticsRuntime runtime =
        DVAnalyticsRuntime._(settings, providers, sensitiveFields);
    _current = runtime;
    for (final void Function(DVAnalyticsRuntime runtime) listener
        in List<void Function(DVAnalyticsRuntime runtime)>.of(_startListeners)) {
      // Somebody else's code: it does not stop the runtime starting.
      try {
        listener(runtime);
      } on Object catch (error) {
        DVObservability.log('a listener failed as analytics started: $error',
            level: DVLogLevel.warn);
      }
    }
    _startListeners.clear();
    // Handled here so a pipeline that cannot start is reported through
    // track's result rather than as an unhandled error in the zone.
    unawaited(runtime._pipeline.future.then((_) {}, onError: (Object _) {}));
    unawaited(runtime._start(database));
    return runtime;
  }

  Future<void> _start(FutureOr<DVDatabaseAdapter> Function() open) async {
    try {
      final DVDatabaseAdapter db = await open();
      final DVConsent consent = DVConsent(
        policy: settings.consent,
        database: db,
        installId: await _installId(db),
        // A browser keeps consent per origin: with consent.domain the choice
        // reaches the application's other hosts through a cookie.
        sharedCookie: settings.consent.domain == null ? null : dvConsentCookieJar(),
      );
      await consent.ensureSchema();
      final DVAnalytics analytics = DVAnalytics(
        consent: consent,
        database: db,
        store: DVAnalyticsDatabaseStore(database: db),
        providers: _providers,
        sensitiveFields: _sensitiveFields,
        sessionCap: settings.sessionCap,
      );
      await analytics.ensureSchema();
      await consent.load();
      _governAttribution(consent);
      final DVConsentCategory? flags = settings.flagExposureCategory;
      if (flags != null) analytics.connectFlags(category: flags);
      DVPrivacyRuntime.installAdapters(analytics.privacyAdapters());
      _ready = analytics;
      _pipeline.complete(analytics);
      for (final void Function() listener
          in List<void Function()>.of(_readyListeners)) {
        listener();
      }
    } on Object catch (error, stack) {
      DVObservability.log(
        'analytics could not start; events are dropped until it does',
        level: DVLogLevel.error,
        error: error,
      );
      _pipeline.completeError(error, stack);
    }
  }

  /// The consent category the visitor's first and last touch are kept on the
  /// device under: the interactions category, else `analytics` when the
  /// policy declares it. Null keeps them in memory for the page load only.
  DVConsentCategory? get attributionCategory {
    final DVConsentCategory? interactions = settings.interactions?.category;
    if (interactions != null) return interactions;
    return settings.consent.declaration(DVStandardEvent.defaultCategory) == null
        ? null
        : DVStandardEvent.defaultCategory;
  }

  /// Keeps [DVAttribution.current] on the device only while the measurement
  /// category is granted: written on a grant, removed on a refusal or a
  /// withdrawal, and held in memory while nobody has answered.
  void _governAttribution(DVConsent consent) {
    final DVConsentCategory? category = attributionCategory;
    void apply() {
      try {
        final DVAttribution attribution = DVAttribution.current;
        if (category != null && consent.isGranted(category)) {
          attribution.allowPersistence();
        } else if (category != null && !consent.needsPrompt) {
          // Answered no, or withdrew.
          attribution.forget();
        }
      } on Object catch (error) {
        DVObservability.log('attribution could not follow consent: $error',
            level: DVLogLevel.warn);
      }
    }

    apply();
    consent.addListener((DVConsentChange _) => apply());
    // A refusal of what was already denied changes nothing, and is still the
    // answer the touches in memory were waiting for.
    consent.addAnswerListener(apply);
  }

  static Future<String> _installId(DVDatabaseAdapter db) async {
    await db.execute(DVAnalytics.identityTableSql);
    final List<Map<String, Object?>> rows = await db.query(
        'SELECT value FROM ${DVAnalytics.identityTable} WHERE id = ?',
        <Object?>[installIdKey]);
    if (rows.isNotEmpty) return '${rows.first['value']}';
    final String id = dvAnalyticsRandomId();
    await db.execute(
        'INSERT INTO ${DVAnalytics.identityTable} (id, value) VALUES (?, ?)',
        <Object?>[installIdKey, id]);
    return id;
  }

  /// Completes once the stored consent has been read; with an error when the
  /// pipeline could not start.
  Future<void> get ready => _pipeline.future;

  /// The pipeline, once [ready].
  Future<DVAnalytics> get pipeline => _pipeline.future;

  /// Consent, once it has been read.
  Future<DVConsent> get consent async => (await pipeline).consent;

  /// Consent when it has already been read, and null before: for a widget
  /// that must not show a choice it cannot yet know the answer to.
  DVConsent? get loadedConsent => _ready?.consent;

  /// Calls [listener] once consent has been read. Called at once when it
  /// already has been.
  void whenReady(void Function() listener) {
    if (_ready != null) {
      listener();
      return;
    }
    _readyListeners.add(listener);
  }

  /// Checks consent, once it has been read, and queues [event].
  ///
  /// Never records anything a pipeline that could not start was asked to:
  /// the event is dropped and the result says why.
  ///
  /// A [DVStandardEvent] is also published on [DVStandardEvent.topic] as
  /// this is called, before anything is awaited, so every mounted analytics
  /// module sends it at once under its own consent category. It is kept in
  /// the application's own store only when its category is declared.
  Future<DVTrackResult> track(DVAnalyticsEvent event) async {
    if (event is DVStandardEvent) {
      unawaited(dvModuleRegistry.publish(DVStandardEvent.topic, event.toPayload(),
          onError: (Object error, StackTrace _) => DVObservability.log(
              'an analytics module failed on "${event.name}": $error',
              level: DVLogLevel.warn)));
      if (settings.consent.declaration(event.category) == null) {
        return DVTrackResult.refused(
            reason: '"${event.name}" was sent to the analytics modules and '
                'not kept: the consent policy declares no '
                '"${event.category.name}" category');
      }
    }
    final DVAnalytics analytics;
    try {
      analytics = await pipeline;
    } on Object catch (error) {
      return DVTrackResult.refused(reason: 'analytics could not start: $error');
    }
    return analytics.track(event);
  }

  /// Where this visitor came from: `{firstTouch: {...}, lastTouch: {...}}`,
  /// plain data to send with a contact form or an order. See [DVAttribution].
  Map<String, Object?> get attribution => DVAttribution.current.toJson();

  /// Sets who later events belong to. See [DVAnalytics.identify].
  Future<void> identify(String? userId) async =>
      (await pipeline).identify(userId);

  /// Delivers queued events. See [DVAnalytics.flush].
  Future<int> flush() async => (await pipeline).flush();
}

/// Erasure, export and retention for this process, as `DV.Privacy`.
///
/// Configured where there is a database and a signing key -- the generated
/// server, from `DARTVEL_PRIVACY_KEY` -- and given every adapter the
/// framework's own stores provide without the application listing them. An
/// erasure missing the analytics adapters reports success while the
/// subject's events and consent records are still where they were.
abstract final class DVPrivacyRuntime {
  /// The environment variable holding the signing key.
  static const String keyVariable = 'DARTVEL_PRIVACY_KEY';

  static _DVPrivacyConfiguration? _configuration;
  static final Map<String, DVPrivacyAdapter> _installed =
      <String, DVPrivacyAdapter>{};
  static DVPrivacy? _built;

  /// Configures `DV.Privacy`. Declarations that cannot be honoured throw
  /// here ([DVPrivacyDeclarationError]) rather than at the first erasure.
  static void configure({
    required List<DVPrivacyModel> models,
    required DVDatabaseAdapter database,
    required List<int> signingKey,
    List<DVPrivacyAdapter> adapters = const <DVPrivacyAdapter>[],
    Duration deadline = const Duration(days: 30),
  }) {
    final _DVPrivacyConfiguration? previous = _configuration;
    _configuration = _DVPrivacyConfiguration(
        models, database, signingKey, adapters, deadline);
    try {
      _built = _build();
    } on Object {
      // A refused configuration leaves the last good one in force.
      _configuration = previous;
      _built = null;
      rethrow;
    }
  }

  /// Configures `DV.Privacy` from [keyVariable] in [environment].
  ///
  /// Returns false, configuring nothing, when the variable is not set:
  /// `DV.Privacy` then throws naming it. A key that is set and unusable is
  /// an error rather than a reason to carry on without one.
  static bool configureFromEnvironment({
    required Map<String, String> environment,
    required DVDatabaseAdapter? database,
    required List<DVPrivacyModel> models,
    Duration deadline = const Duration(days: 30),
  }) {
    final String? raw = environment[keyVariable]?.trim();
    if (raw == null || raw.isEmpty) return false;
    final List<int> key = dvPrivacyKeyFrom(raw);
    if (database == null) {
      throw StateError('$keyVariable is set and this process has no database '
          'for DV.Privacy to walk. Configure DV.Database or DATABASE_URL.');
    }
    configure(
        models: models, database: database, signingKey: key, deadline: deadline);
    return true;
  }

  /// Adds [adapters] to every `DV.Privacy` from now on, replacing any of the
  /// same name. Called by the framework's own stores as they start, so an
  /// adapter is installed whichever of the two is configured first.
  static void installAdapters(Iterable<DVPrivacyAdapter> adapters) {
    for (final DVPrivacyAdapter adapter in adapters) {
      _installed[adapter.name] = adapter;
    }
    _built = null;
  }

  /// Whether `DV.Privacy` is configured in this process.
  static bool get isConfigured => _configuration != null;

  /// The configured [DVPrivacy], with every installed adapter.
  static DVPrivacy get current {
    if (_configuration == null) {
      throw StateError(
          'DV.Privacy is not configured. Set $keyVariable -- at least 32 '
          'random bytes, as hex or base64 -- in the server environment; it '
          'signs erasure receipts and derives the pseudonyms records are kept '
          'under, so it has no default.');
    }
    return _built ??= _build();
  }

  static DVPrivacy _build() {
    final _DVPrivacyConfiguration c = _configuration!;
    final Map<String, DVPrivacyAdapter> adapters = <String, DVPrivacyAdapter>{
      ..._installed,
      // The application's own adapters win over a framework one of the same
      // name: it configured that one deliberately.
      for (final DVPrivacyAdapter a in c.adapters) a.name: a,
    };
    return DVPrivacy(
      models: c.models,
      database: c.database,
      signingKey: c.signingKey,
      adapters: adapters.values.toList(),
      deadline: c.deadline,
    );
  }

  /// The scheduled task that sweeps retention.
  static const String retentionTask = 'dartvel.privacy.retention';

  /// The scheduled task that runs open erasures before their deadline.
  static const String deadlineTask = 'dartvel.privacy.deadlines';

  /// When [retentionTask] runs: daily, at 03:00.
  static const String retentionSchedule = '0 3 * * *';

  /// When [deadlineTask] runs: hourly. A request whose job was lost is run a
  /// day after it was made, well inside a thirty-day deadline.
  static const String deadlineSchedule = '15 * * * *';

  /// What the generated server runs at start, in every process: creates the
  /// walk's own tables and registers its erasure and retention jobs, with
  /// their codecs, on [queues]. The jobs run on the `DV.Privacy` current when
  /// each one runs.
  ///
  /// Returns false, doing nothing, where `DV.Privacy` is not configured.
  static Future<bool> start({DVQueues queues = const DVQueues()}) async {
    if (!isConfigured) return false;
    await current.ensureSchema();
    DVPrivacy.registerJobsFor(queues, () => current);
    return true;
  }

  /// A scheduler holding [retentionTask] and [deadlineTask], or null where
  /// `DV.Privacy` is not configured.
  ///
  /// [lease] is claimed for each occurrence, so a deployment with several
  /// processes ticking sweeps once. Each task runs on the `DV.Privacy`
  /// current when it fires.
  static DVScheduler? schedules({
    DateTime Function()? clock,
    DVScheduleLease? lease,
    void Function(DVScheduledFailure failure)? onFailure,
  }) {
    if (!isConfigured) return null;
    return DVScheduler(clock: clock, lease: lease, onFailure: onFailure)
      ..register(retentionTask, retentionSchedule, () async {
        final DVRetentionSweep sweep = await current.sweepRetention();
        if (sweep.remaining > 0) {
          DVObservability.logger.warn(
              'The retention sweep left ${sweep.remaining} expired row(s) for '
              'its next run.');
        }
      })
      ..register(deadlineTask, deadlineSchedule, () async {
        await current.checkErasureDeadlines();
      });
  }

  /// [schedules], ticked every [every]. Null where `DV.Privacy` is not
  /// configured. The generated server starts it in the process that ticks
  /// the application's schedules.
  static Timer? startSchedules({
    Duration every = const Duration(seconds: 20),
    DateTime Function()? clock,
    DVScheduleLease? lease,
    void Function(DVScheduledFailure failure)? onFailure,
  }) {
    final DVScheduler? scheduler =
        schedules(clock: clock, lease: lease, onFailure: onFailure);
    if (scheduler == null) return null;
    return Timer.periodic(every, (Timer _) => unawaited(scheduler.tick()));
  }

  /// Forgets the configuration and installed adapters, for tests.
  static void resetForTest() {
    _configuration = null;
    _installed.clear();
    _built = null;
  }
}

final class _DVPrivacyConfiguration {
  const _DVPrivacyConfiguration(
      this.models, this.database, this.signingKey, this.adapters, this.deadline);

  final List<DVPrivacyModel> models;
  final DVDatabaseAdapter database;
  final List<int> signingKey;
  final List<DVPrivacyAdapter> adapters;
  final Duration deadline;
}

/// The bytes of a privacy signing key written as hex or base64.
///
/// Throws [StateError] for anything shorter than 32 bytes, naming
/// [DVPrivacyRuntime.keyVariable]: a short key would still sign and still
/// derive pseudonyms, just ones somebody could reverse.
List<int> dvPrivacyKeyFrom(String raw) {
  final String text = raw.trim();
  List<int>? bytes;
  if (RegExp(r'^(?:[0-9a-fA-F]{2})+$').hasMatch(text)) {
    bytes = <int>[
      for (int i = 0; i < text.length; i += 2)
        int.parse(text.substring(i, i + 2), radix: 16),
    ];
  } else {
    try {
      bytes = base64.decode(base64.normalize(text.replaceAll('-', '+')
          .replaceAll('_', '/')));
    } on FormatException {
      bytes = null;
    }
  }
  if (bytes == null || bytes.length < 32) {
    throw StateError('${DVPrivacyRuntime.keyVariable} must decode, as hex or '
        'base64, to at least 32 bytes'
        '${bytes == null ? '' : '; it decodes to ${bytes.length}'}.');
  }
  return bytes;
}
