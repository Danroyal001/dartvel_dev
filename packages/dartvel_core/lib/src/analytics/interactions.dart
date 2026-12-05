/// First-party interaction analytics: which pages are read, where visitors
/// came from, and which links and buttons they press -- counted on the
/// application's own server, and only with the visitor's consent.
///
/// `dartvel.analytics.interactions` turns it on. From then on every page the
/// shell shows is a page view, every `DVNavLink` and every control with an
/// `.onTap()` is a click named by its accessible name, and an element marked
/// `.track('book_whatsapp')` is an event of that name. Nothing is queued,
/// stored or sent -- not a cookie, not a session entry -- until the visitor
/// grants the consent category it is declared under (`analytics` by
/// default), and withdrawing it drops the queue and clears the session at
/// once. A browser sending Do Not Track or Global Privacy Control is treated
/// as having said no, unless the application turns that off.
///
/// What is kept is deliberately small. A page view carries its route with
/// ids taken out; the first page of a session carries the referring host and
/// the campaign (`utm_source`, `utm_medium`, `utm_campaign`) and nothing
/// else from the address. A click carries the control's name, the route and
/// where it goes: an outbound link its domain and path, a `mailto:`, `tel:`
/// or `sms:` link its scheme alone. Form contents, field values and anything
/// shaped like an email address or a phone number never leave the page.
///
/// Events go to the application's own backend in small batches -- by
/// `sendBeacon` when the page is hidden -- and are rolled up there into daily
/// counts ([DVInteractionStore]). With the Google Analytics module mounted
/// the same clicks are forwarded to it, as `click`, `outbound_click` and the
/// event's own name, under that module's own consent category.
library dartvel_core.analytics.interactions;

import 'dart:async';
import 'dart:convert';

import '../modules/modules.dart' show dvModuleRegistry;
import '../modules/page_views.dart';
import 'analytics_runtime.dart';
import 'consent.dart';
import 'interactions_none.dart'
    if (dart.library.js_interop) 'interactions_web.dart' as platform;
import 'product_analytics.dart' show DVAnalyticsConfigurationError;
import 'standard_events.dart' show DVStandardEvent;

/// `dartvel.analytics.interactions` from pubspec.yaml, checked.
final class DVInteractionSettings {
  const DVInteractionSettings({
    this.category = const DVConsentCategory('analytics'),
    this.pageViews = true,
    this.clicks = true,
    this.respectDoNotTrack = true,
    this.retentionDays = 395,
    this.sampleCap = 500,
    this.googleAnalytics = true,
    this.exclude = const <String>[],
    this.batchSize = 20,
    this.maxPerMinute = 60,
  });

  /// Reads the section: `true` for the defaults, a map for each value, and
  /// absent or `false` for off (null). Refuses a key it does not read and a
  /// category the consent policy does not declare -- a misspelt `clikcs:`
  /// skipped is a setting the application believes it made.
  static DVInteractionSettings? fromConfig(
    Object? raw, {
    required DVConsentPolicy consent,
  }) {
    if (raw == null || raw == false) return null;
    Never refuse(String message) =>
        throw DVAnalyticsConfigurationError(null, message);
    final Map<Object?, Object?> map;
    if (raw == true) {
      map = const <Object?, Object?>{};
    } else if (raw is Map) {
      map = raw;
    } else {
      refuse('dartvel.analytics.interactions must be true, false or a map, '
          'not "$raw"');
    }
    for (final Object? key in map.keys) {
      if (!_keys.contains(key)) {
        refuse('dartvel.analytics.interactions.$key is not a setting Dartvel '
            'reads; accepted: ${_keys.join(', ')}');
      }
    }
    bool flag(String key, bool fallback) {
      final Object? value = map[key];
      if (value == null) return fallback;
      if (value is! bool) {
        refuse('dartvel.analytics.interactions.$key must be true or false, '
            'not "$value"');
      }
      return value;
    }

    int whole(String key, int fallback, {int min = 1}) {
      final Object? value = map[key];
      if (value == null) return fallback;
      if (value is! int || value < min) {
        refuse('dartvel.analytics.interactions.$key must be a whole number '
            'of at least $min, not "$value"');
      }
      return value;
    }

    final Object? categoryName = map['category'] ?? 'analytics';
    if (categoryName is! String || categoryName.trim().isEmpty) {
      refuse('dartvel.analytics.interactions.category must name a consent '
          'category');
    }
    final DVConsentCategory category = DVConsentCategory(categoryName.trim());
    if (consent.declaration(category) == null) {
      refuse('dartvel.analytics.interactions.category: "${category.name}" is '
          'not a category dartvel.analytics.consent declares. Declare it '
          '(for example analytics: { default: denied }) or name one that is');
    }
    final Object? exclude = map['exclude'];
    if (exclude != null &&
        (exclude is! List ||
            exclude.any((Object? e) => e is! String || !e.startsWith('/')))) {
      refuse('dartvel.analytics.interactions.exclude must be a list of paths '
          'beginning with /');
    }
    return DVInteractionSettings(
      category: category,
      pageViews: flag('pageViews', true),
      clicks: flag('clicks', true),
      respectDoNotTrack: flag('respectDoNotTrack', true),
      retentionDays: whole('retentionDays', 395),
      sampleCap: whole('sampleCap', 500, min: 0),
      googleAnalytics: flag('googleAnalytics', true),
      exclude: <String>[if (exclude is List) ...exclude.cast<String>()],
    );
  }

  static const List<String> _keys = <String>[
    'category',
    'pageViews',
    'clicks',
    'respectDoNotTrack',
    'retentionDays',
    'sampleCap',
    'googleAnalytics',
    'exclude',
  ];

  /// The consent category nothing is recorded without.
  final DVConsentCategory category;

  /// Whether pages are counted.
  final bool pageViews;

  /// Whether links and buttons are counted without being marked.
  final bool clicks;

  /// Whether Do Not Track and Global Privacy Control count as no consent.
  final bool respectDoNotTrack;

  /// How long the daily counts are kept, in days. The raw sample is kept for
  /// at most 30 days, and never longer than this.
  final int retentionDays;

  /// Raw events kept per day beside the counts, for a look at what arrives.
  final int sampleCap;

  /// Whether clicks and named events are forwarded to the Google Analytics
  /// module when it is mounted.
  final bool googleAnalytics;

  /// Paths, and everything under them, that are never counted. Framework
  /// paths (`/__studio`, anything beginning `/__`) never are.
  final List<String> exclude;

  /// Events sent per request, and the queue length that sends at once.
  final int batchSize;

  /// Events one page load records per minute; the rest are dropped.
  final int maxPerMinute;

  /// Whether [path] is never counted.
  bool excludes(String path) {
    if (path.startsWith('/__')) return true;
    for (final String prefix in exclude) {
      final String bare = prefix.endsWith('/')
          ? prefix.substring(0, prefix.length - 1)
          : prefix;
      if (path == bare || path.startsWith('$bare/')) return true;
    }
    return false;
  }

  /// What this measurement does, in plain sentences for the application's
  /// privacy page, from the settings in force: what is counted, what is
  /// never kept, for how long, where it goes and how to stop it. [siteName]
  /// names the site; "this site" without it.
  List<String> privacyNotice({String? siteName}) {
    final String site = siteName == null || siteName.trim().isEmpty
        ? 'this site'
        : siteName.trim();
    return <String>[
      'If you accept measurement in the cookie banner, $site counts which '
          'pages are opened, which links and buttons are pressed, and which '
          'website or campaign brought you here (the referring site\'s name '
          'and the utm_source, utm_medium and utm_campaign of the link).',
      'Nothing is counted, sent or stored on your device until you accept, '
          'and withdrawing consent in the cookie settings stops it at once.'
          '${respectDoNotTrack ? ' If your browser sends Do Not Track or Global Privacy Control, nothing is counted.' : ''}',
      'We never record what you type into forms, email addresses, phone '
          'numbers or anything else that identifies you. The counts are kept '
          'on $site\'s own server as daily totals for $retentionDays days; a '
          'small sample of individual events, with nothing that identifies '
          'you, is kept for at most ${retentionDays < 30 ? retentionDays : 30} days.',
      if (googleAnalytics)
        'If Google Analytics is in use on $site, the same clicks are also '
            'sent to Google Analytics, only if you accepted measurement.',
    ];
  }

  /// The settings as Dart source, for the generated client and server.
  String toSource() {
    const DVInteractionSettings d = DVInteractionSettings();
    String text(String v) => "'${v.replaceAll(r'\', r'\\').replaceAll("'", r"\'").replaceAll(r'$', r'\$')}'";
    final List<String> args = <String>[
      if (category != d.category) 'category: DVConsentCategory(${text(category.name)})',
      if (pageViews != d.pageViews) 'pageViews: $pageViews',
      if (clicks != d.clicks) 'clicks: $clicks',
      if (respectDoNotTrack != d.respectDoNotTrack)
        'respectDoNotTrack: $respectDoNotTrack',
      if (retentionDays != d.retentionDays) 'retentionDays: $retentionDays',
      if (sampleCap != d.sampleCap) 'sampleCap: $sampleCap',
      if (googleAnalytics != d.googleAnalytics)
        'googleAnalytics: $googleAnalytics',
      if (exclude.isNotEmpty)
        'exclude: <String>[${exclude.map(text).join(', ')}]',
    ];
    return 'DVInteractionSettings(${args.join(', ')})';
  }
}

/// One page's own answer, over `dartvel.analytics.interactions`: the page
/// wins. `@DVPage(analytics: DVPageAnalytics(clicks: false))` counts the
/// page and none of its clicks; [DVPageAnalytics.off] counts nothing on it.
/// A value left null follows the application's setting.
final class DVPageAnalytics {
  const DVPageAnalytics({this.pageViews, this.clicks, this.events});

  /// Nothing on this page is counted: not the view, not a click, not an
  /// event an element names.
  static const DVPageAnalytics off =
      DVPageAnalytics(pageViews: false, clicks: false, events: false);

  final bool? pageViews;
  final bool? clicks;

  /// Whether elements marked `.track('name')` are counted on this page.
  final bool? events;
}

/// What an interaction is.
enum DVInteractionKind {
  pageView('page_view'),
  click('click'),
  event('event');

  const DVInteractionKind(this.wire);

  /// The name it is sent and stored under.
  final String wire;

  static DVInteractionKind? fromWire(Object? value) {
    for (final DVInteractionKind kind in values) {
      if (kind.wire == value) return kind;
    }
    return null;
  }
}

/// One interaction, already cleaned: what is sent and what is stored.
final class DVInteraction {
  const DVInteraction({
    required this.kind,
    required this.route,
    this.name,
    this.element,
    this.destination,
    this.outbound,
    this.entry = false,
    this.referrer,
    this.source,
    this.medium,
    this.campaign,
  });

  final DVInteractionKind kind;

  /// The page it happened on, ids taken out.
  final String route;

  /// A click's control name, or a named event's name.
  final String? name;

  /// The control a named event came from.
  final String? element;

  /// Where a link goes, cleaned by [DVInteractionPrivacy.destination].
  final String? destination;

  /// The domain an outbound link leaves for.
  final String? outbound;

  /// Whether this page view began a session. Only an entry carries the
  /// referrer and the campaign.
  final bool entry;
  final String? referrer;
  final String? source, medium, campaign;

  Map<String, Object?> toJson() => <String, Object?>{
        'kind': kind.wire,
        'route': route,
        'name': ?name,
        'element': ?element,
        'destination': ?destination,
        'outbound': ?outbound,
        if (entry) 'entry': true,
        'referrer': ?referrer,
        'source': ?source,
        'medium': ?medium,
        'campaign': ?campaign,
      };

  /// [json] as an interaction, cleaned again: the server never trusts what
  /// a client says it cleaned. Null for anything that is not one.
  static DVInteraction? fromJson(Object? json) {
    if (json is! Map) return null;
    final DVInteractionKind? kind = DVInteractionKind.fromWire(json['kind']);
    final Object? route = json['route'];
    if (kind == null || route is! String) return null;
    String? text(String key) {
      final Object? value = json[key];
      return value is String ? value : null;
    }

    final String? name = kind == DVInteractionKind.event
        ? DVInteractionPrivacy.eventName(text('name'))
        : DVInteractionPrivacy.name(text('name'));
    if (kind == DVInteractionKind.event && name == null) return null;
    final String? destination =
        DVInteractionPrivacy.destination(text('destination'));
    final bool entry = kind == DVInteractionKind.pageView && json['entry'] == true;
    return DVInteraction(
      kind: kind,
      route: DVInteractionPrivacy.route(route),
      name: kind == DVInteractionKind.pageView ? null : name,
      element: kind == DVInteractionKind.event
          ? DVInteractionPrivacy.name(text('element'))
          : null,
      destination: kind == DVInteractionKind.pageView ? null : destination,
      outbound: kind == DVInteractionKind.pageView
          ? null
          : DVInteractionPrivacy.host(text('outbound')),
      entry: entry,
      referrer: entry ? DVInteractionPrivacy.host(text('referrer')) : null,
      source: entry ? DVInteractionPrivacy.campaignValue(text('source')) : null,
      medium: entry ? DVInteractionPrivacy.campaignValue(text('medium')) : null,
      campaign:
          entry ? DVInteractionPrivacy.campaignValue(text('campaign')) : null,
    );
  }
}

/// What is taken out of everything before it is queued, and again on the
/// server before it is stored.
abstract final class DVInteractionPrivacy {
  /// The longest control name kept.
  static const int maxNameLength = 80;

  /// The longest route or destination kept.
  static const int maxPathLength = 200;

  static final RegExp _email =
      RegExp(r'[^\s@/]+@[^\s@/]+\.[A-Za-z]{2,}');
  static final RegExp _phone = RegExp(r'\+?\d[\d\s().-]{6,}\d');
  static final RegExp _uuid = RegExp(
      r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$');
  static final RegExp _hex = RegExp(r'^[0-9a-fA-F]{16,}$');
  static final RegExp _digits = RegExp(r'\d{4,}');
  static final RegExp _eventName = RegExp(r'^[a-z][a-z0-9_]{0,39}$');

  /// [path] without its query or fragment, with each segment that looks
  /// like an id, an email address or a long number replaced by `:id`.
  static String route(String path) {
    String bare = path.split('#').first.split('?').first.trim();
    if (bare.isEmpty) bare = '/';
    if (!bare.startsWith('/')) bare = '/$bare';
    final String cleaned = bare
        .split('/')
        .map((String segment) => _identifying(segment) ? ':id' : segment)
        .join('/');
    return cleaned.length > maxPathLength
        ? cleaned.substring(0, maxPathLength)
        : cleaned;
  }

  static bool _identifying(String segment) {
    final String s = Uri.decodeComponent(segment);
    return _email.hasMatch(s) ||
        _uuid.hasMatch(s) ||
        _hex.hasMatch(s) ||
        _digits.hasMatch(s);
  }

  /// Where a link goes, without anything personal: a route or an outbound
  /// `host/path` with ids taken out and no query; a `mailto:`, `tel:` or
  /// `sms:` link as its scheme alone. Null for nothing.
  static String? destination(String? target) {
    if (target == null) return null;
    final String t = target.trim();
    if (t.isEmpty) return null;
    final Uri? uri = Uri.tryParse(t);
    if (uri == null) return null;
    final String scheme = uri.scheme.toLowerCase();
    if (scheme == 'mailto' || scheme == 'tel' || scheme == 'sms') {
      return '$scheme:';
    }
    if (scheme.isEmpty && !uri.hasAuthority) {
      // `host/path`, as this function itself writes an outbound link: what
      // the page cleaned arrives at the server in this form and is cleaned
      // again there, so it must come out the same.
      final String first = t.split('/').first;
      if (!t.startsWith('/') && first.contains('.') && host(first) != null) {
        return destination('https://$t');
      }
      return route(uri.path);
    }
    if (scheme != 'http' && scheme != 'https') {
      return scheme.isEmpty ? null : '$scheme:';
    }
    final String path = uri.path.isEmpty || uri.path == '/' ? '' : route(uri.path);
    final String joined = '${uri.host.toLowerCase()}$path';
    return joined.length > maxPathLength
        ? joined.substring(0, maxPathLength)
        : joined;
  }

  /// The host of [value] -- a URL or a bare host -- lower-cased, or null.
  static String? host(String? value) {
    if (value == null || value.trim().isEmpty) return null;
    final String v = value.trim();
    final Uri? uri = Uri.tryParse(v.contains('://') ? v : 'https://$v');
    final String? host = uri?.host.toLowerCase();
    if (host == null ||
        host.isEmpty ||
        host.length > 100 ||
        !RegExp(r'^[a-z0-9.-]+$').hasMatch(host)) {
      return null;
    }
    return host;
  }

  /// A control's name, whitespace collapsed and cut to [maxNameLength];
  /// null for none, and for a name holding an email address or a phone
  /// number, which is somebody's, not the control's.
  static String? name(String? value) {
    if (value == null) return null;
    final String collapsed = value.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (collapsed.isEmpty) return null;
    if (_email.hasMatch(collapsed) || _phone.hasMatch(collapsed)) return null;
    return collapsed.length > maxNameLength
        ? collapsed.substring(0, maxNameLength)
        : collapsed;
  }

  /// [value] when it is an event name: lower-case letters, digits and
  /// underscores, starting with a letter, at most 40 long -- what Google
  /// Analytics accepts too.
  static String? eventName(String? value) =>
      value != null && _eventName.hasMatch(value) ? value : null;

  /// A `utm_*` value, cut to 100 characters, or null.
  static String? campaignValue(String? value) {
    final String? v = name(value);
    if (v == null) return null;
    return v.length > 100 ? v.substring(0, 100) : v;
  }
}

/// Where a session's start is kept: `sessionStorage` in a browser, memory
/// elsewhere. Written only once the visitor consents.
abstract interface class DVInteractionSession {
  String? read();
  void write(String value);
  void clear();
}

/// A session held in memory, for tests and for platforms with no tab.
final class DVMemoryInteractionSession implements DVInteractionSession {
  String? _value;

  @override
  String? read() => _value;

  @override
  void write(String value) => _value = value;

  @override
  void clear() => _value = null;
}

/// Sends one batch, as JSON; [beacon] when the page is going away.
typedef DVInteractionSend = Future<bool> Function(String body,
    {required bool beacon});

/// The collector for this page load. See the library documentation.
class DVInteractions {
  DVInteractions({
    required this.settings,
    required bool Function() consented,
    required DVInteractionSend send,
    bool Function()? doNotTrack,
    DVInteractionSession? session,
    void Function(String name, Map<String, Object?> params)? forward,
    DateTime Function()? clock,
    Uri? landing,
    String? landingReferrer,
    this.autoFlush = true,
  })  : _consented = consented,
        _send = send,
        _doNotTrack = doNotTrack ?? (() => false),
        _session = session ?? DVMemoryInteractionSession(),
        _forward = forward,
        _clock = clock ?? DateTime.now,
        _landing = landing,
        _landingReferrer = landingReferrer;

  /// The session key a browser keeps the session's start under.
  static const String sessionKey = 'dartvel.interactions';

  /// The most events kept waiting when the server cannot be reached.
  static const int maxQueued = 100;

  /// How long one control's repeated presses count as one.
  static const Duration repeatWindow = Duration(milliseconds: 600);

  static DVInteractions? _current;

  /// The collector this process started, or null.
  static DVInteractions? get current => _current;

  /// Forgets [current], for tests.
  static void resetForTest() => _current = null;

  /// Makes [collector] the current one, for tests of the controls that
  /// report to it.
  static void installForTest(DVInteractions collector) => _current = collector;

  /// Starts the collector the generated client runs, posting to the URL
  /// [endpoint] gives: listens for the shell's page views, for consent as
  /// `DV.Analytics` reads and changes it, and for the page being hidden.
  static DVInteractions start({
    required DVInteractionSettings settings,
    required Uri Function() endpoint,
  }) {
    final DVInteractions collector = DVInteractions(
      settings: settings,
      consented: () {
        if (!DVAnalyticsRuntime.isConfigured) return false;
        final DVConsent? consent = DVAnalyticsRuntime.current.loadedConsent;
        return consent != null && consent.isGranted(settings.category);
      },
      doNotTrack: platform.dvDoNotTrack,
      session: platform.dvInteractionSession(sessionKey),
      send: (String body, {required bool beacon}) =>
          platform.dvSendInteractions(endpoint(), body, beacon: beacon),
      forward: (String name, Map<String, Object?> params) => unawaited(
          dvModuleRegistry.publish(DVStandardEvent.topic,
              <String, Object?>{'name': name, 'params': params},
              onError: (Object _, StackTrace _) {})),
      landing: platform.dvInteractionLanding(),
      landingReferrer: platform.dvInteractionReferrer(),
    );
    _current = collector;
    DVPageViews.addListener(collector.pageShown);
    DVAnalyticsRuntime.whenStarted((DVAnalyticsRuntime analytics) {
      analytics.whenReady(() {
        analytics.loadedConsent
            ?.addListener((DVConsentChange _) => collector.consentChanged());
        analytics.loadedConsent?.addAnswerListener(collector.consentChanged);
        collector.consentChanged();
      });
    });
    platform.dvOnPageHidden(() => unawaited(collector.hidden()));
    return collector;
  }

  final DVInteractionSettings settings;
  final bool Function() _consented;
  final DVInteractionSend _send;
  final bool Function() _doNotTrack;
  final DVInteractionSession _session;
  final void Function(String name, Map<String, Object?> params)? _forward;
  final DateTime Function() _clock;
  final Uri? _landing;
  final String? _landingReferrer;

  /// Whether a full queue and a timer send by themselves. Off in tests.
  final bool autoFlush;

  final List<DVInteraction> _queue = <DVInteraction>[];
  final List<DateTime> _recent = <DateTime>[];
  DVPageView? _page;
  bool _pageCounted = false;
  String? _lastTapKey;
  DateTime? _lastTapAt;
  Timer? _timer;
  bool _wasActive = false;

  /// What is queued and not yet sent.
  List<DVInteraction> get pending => List<DVInteraction>.unmodifiable(_queue);

  /// Whether anything may be recorded now: consent granted, and no Do Not
  /// Track or Global Privacy Control signal the application honours.
  bool get active {
    try {
      if (!_consented()) return false;
      if (settings.respectDoNotTrack && _doNotTrack()) return false;
      return true;
    } on Object {
      return false;
    }
  }

  String get _route => DVInteractionPrivacy.route(
      (_page ?? DVPageViews.current)?.location.path ?? '/');

  DVPageAnalytics? get _pageSettings =>
      (_page ?? DVPageViews.current)?.analytics;

  /// The shell showed [view].
  void pageShown(DVPageView view) {
    if (_page?.location == view.location) return;
    _page = view;
    _pageCounted = false;
    _countPage();
  }

  void _countPage() {
    final DVPageView? page = _page;
    if (page == null || _pageCounted || !active) return;
    _pageCounted = true;
    if (!(page.analytics?.pageViews ?? settings.pageViews)) return;
    final String path = page.location.path.isEmpty ? '/' : page.location.path;
    if (settings.excludes(path)) return;
    final Map<String, String?>? entry = _startSession();
    _record(DVInteraction(
      kind: DVInteractionKind.pageView,
      route: DVInteractionPrivacy.route(path),
      entry: entry != null,
      referrer: entry?['referrer'],
      source: entry?['source'],
      medium: entry?['medium'],
      campaign: entry?['campaign'],
    ));
  }

  /// The session's start when this page begins one, written to the session
  /// store; null when the session had already begun.
  Map<String, String?>? _startSession() {
    try {
      if (_session.read() != null) return null;
    } on Object {
      return null;
    }
    final Uri? landing = _landing;
    final String? referrerHost = DVInteractionPrivacy.host(_landingReferrer);
    final String? ownHost = landing?.host.toLowerCase();
    final Map<String, String> query = landing?.queryParameters ?? const <String, String>{};
    final Map<String, String?> entry = <String, String?>{
      'referrer': referrerHost == null || referrerHost == ownHost
          ? null
          : referrerHost,
      'source': DVInteractionPrivacy.campaignValue(query['utm_source']),
      'medium': DVInteractionPrivacy.campaignValue(query['utm_medium']),
      'campaign': DVInteractionPrivacy.campaignValue(query['utm_campaign']),
    };
    try {
      _session.write(jsonEncode(<String, Object?>{
        'at': _clock().toUtc().toIso8601String(),
        for (final MapEntry<String, String?> e in entry.entries)
          if (e.value != null) e.key: e.value,
      }));
    } on Object {
      // Storage turned off: this page load still counts its entry once.
    }
    return entry;
  }

  /// A control was pressed. [name] is its accessible name; [destination]
  /// where it goes, for a link. [track] names it as an event, which is
  /// recorded instead of a click; [untracked] is an element that opted out.
  void tapped({
    String? name,
    String? destination,
    String? track,
    bool untracked = false,
  }) {
    if (untracked || !active) return;
    final String route = _route;
    if (settings.excludes(route)) return;
    final String? event = track == null ? null : DVInteractionPrivacy.eventName(track);
    if (track != null && event == null) {
      throw ArgumentError.value(track, 'track',
          'is not an event name: lower-case letters, digits and underscores, '
          'starting with a letter, at most 40 long');
    }
    if (event == null && !(_pageSettings?.clicks ?? settings.clicks)) return;
    if (event != null && !(_pageSettings?.events ?? true)) return;
    final String? cleanName = DVInteractionPrivacy.name(name);
    final String key = '${event ?? cleanName}|$destination';
    final DateTime now = _clock();
    if (_lastTapKey == key &&
        _lastTapAt != null &&
        now.difference(_lastTapAt!) < repeatWindow) {
      return;
    }
    _lastTapKey = key;
    _lastTapAt = now;
    final String? cleanDestination = DVInteractionPrivacy.destination(destination);
    final String? outbound = _outbound(destination);
    _record(DVInteraction(
      kind: event == null ? DVInteractionKind.click : DVInteractionKind.event,
      route: route,
      name: event ?? cleanName,
      element: event == null ? null : cleanName,
      destination: cleanDestination,
      outbound: outbound,
    ));
  }

  /// An event the application names, such as `book_whatsapp`, from code.
  void track(String name, {String? element, String? destination}) =>
      tapped(name: element, destination: destination, track: name);

  String? _outbound(String? destination) {
    if (destination == null) return null;
    final Uri? uri = Uri.tryParse(destination.trim());
    if (uri == null || !uri.hasAuthority) return null;
    if (uri.scheme != 'http' && uri.scheme != 'https') return null;
    final String host = uri.host.toLowerCase();
    final String? own = _landing?.host.toLowerCase();
    if (own != null && own.isNotEmpty && host == own) return null;
    return DVInteractionPrivacy.host(host);
  }

  void _record(DVInteraction interaction) {
    final DateTime now = _clock();
    _recent.removeWhere(
        (DateTime at) => now.difference(at) >= const Duration(minutes: 1));
    if (_recent.length >= settings.maxPerMinute) return;
    _recent.add(now);
    _queue.add(interaction);
    if (_queue.length > maxQueued) _queue.removeAt(0);
    _forwardToGoogle(interaction);
    // Nothing here is ever awaited by the control that was pressed: the tap
    // only queues, and returns before anything is sent. A press that leaves
    // the site (an outbound link) or names an event (a booking) is sent on
    // the next turn of the event loop -- after the control has opened where
    // it goes -- by sendBeacon, which the browser keeps going after the page
    // is left, so the visitor reaches WhatsApp at once and the count is not
    // lost on the way. A dead or slow endpoint holds up nothing.
    if (autoFlush &&
        (interaction.outbound != null ||
            interaction.kind == DVInteractionKind.event)) {
      Timer.run(() => unawaited(flush(beacon: true)));
      return;
    }
    if (_queue.length >= settings.batchSize) {
      unawaited(flush());
    } else if (autoFlush) {
      _timer ??= Timer(const Duration(seconds: 5), () {
        _timer = null;
        unawaited(flush());
      });
    }
  }

  void _forwardToGoogle(DVInteraction i) {
    final void Function(String, Map<String, Object?>)? forward = _forward;
    if (forward == null || !settings.googleAnalytics) return;
    if (i.kind == DVInteractionKind.pageView) return;
    String? cut(String? v) =>
        v == null ? null : (v.length > 100 ? v.substring(0, 100) : v);
    final Map<String, Object?> params = <String, Object?>{
      'page_path': cut(i.route),
      'element': ?cut(i.kind == DVInteractionKind.event ? i.element : i.name),
      'link_url': ?cut(i.destination),
      'link_domain': ?i.outbound,
    };
    final String name = switch (i.kind) {
      DVInteractionKind.event => i.name!,
      _ => i.outbound == null ? 'click' : 'outbound_click',
    };
    try {
      forward(name, params);
    } on Object {
      // A module is somebody else's code; counting does not fail on it.
    }
  }

  /// Consent was read or changed. Granted: the page on screen is counted if
  /// it was not. Withdrawn: the queue is dropped and the session cleared.
  void consentChanged() {
    final bool now = active;
    if (!now) {
      _queue.clear();
      _timer?.cancel();
      _timer = null;
      if (_wasActive || _session.read() != null) {
        try {
          _session.clear();
        } on Object {
          // Nothing to clear.
        }
      }
      _pageCounted = false;
      _wasActive = false;
      return;
    }
    _wasActive = true;
    _countPage();
  }

  /// Sends what is queued, and answers how many were sent.
  Future<int> flush({bool beacon = false}) async {
    _timer?.cancel();
    _timer = null;
    if (_queue.isEmpty || !active) {
      if (!active) _queue.clear();
      return 0;
    }
    final List<DVInteraction> batch = List<DVInteraction>.of(_queue);
    _queue.clear();
    final String body = jsonEncode(<String, Object?>{
      'v': 1,
      'events': <Object?>[for (final DVInteraction i in batch) i.toJson()],
    });
    bool sent;
    try {
      sent = await _send(body, beacon: beacon);
    } on Object {
      sent = false;
    }
    if (!sent && active) {
      // Kept for the next try, never past the cap.
      _queue.insertAll(0, batch);
      if (_queue.length > maxQueued) {
        _queue.removeRange(0, _queue.length - maxQueued);
      }
      return 0;
    }
    return sent ? batch.length : 0;
  }

  /// The page is being hidden or unloaded: what is queued goes by beacon.
  Future<int> hidden() => flush(beacon: true);
}

/// Called by the shell's controls and links as they are pressed. Does
/// nothing when interactions are not configured.
void dvInteractionTapped({
  String? name,
  String? destination,
  String? track,
  bool untracked = false,
}) {
  final DVInteractions? collector = DVInteractions.current;
  if (collector == null) return;
  try {
    collector.tapped(
        name: name, destination: destination, track: track, untracked: untracked);
  } on Object {
    // Counting never stops a control from working.
  }
}
