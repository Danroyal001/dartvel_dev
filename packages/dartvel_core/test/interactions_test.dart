// First-party interaction analytics: page views with their referrer, clicks
// on links and buttons, and the events an application names, recorded only
// with the visitor's consent and kept on the application's own server.
//
// Every failure guarded here is silent. A click recorded before the visitor
// answered the banner looks like one recorded after. A referrer sent with
// every page view counts one visit from Google as ten. A mailto link sent
// whole puts the address in a table nobody meant to hold addresses. A
// withdrawal that leaves the queue alone sends what was queued after the
// visitor said no. So each is asserted on what leaves the collector and what
// reaches the store, not on what the code intended.
import 'dart:convert';

import 'package:dartvel_core/dartvel.dart';
import 'package:test/test.dart';

const DVConsentCategory analytics = DVConsentCategory('analytics');

DVAnalyticsSettings analyticsSettings(Object? interactions) =>
    DVAnalyticsSettings.fromConfig(<String, Object?>{
      'consent': <String, Object?>{
        'version': '2026-12-04',
        'categories': <String, Object?>{
          'essential': <String, Object?>{'required': true},
          'analytics': <String, Object?>{'default': 'denied'},
        },
      },
      'interactions': interactions,
    });

/// A collector with everything it reaches handed in, and what it sent kept.
class Harness {
  Harness({
    DVInteractionSettings settings = const DVInteractionSettings(),
    this.consented = false,
    this.doNotTrack = false,
    DVInteractionSession? session,
    Uri? landing,
    String? referrer,
    DateTime? now,
  })  : session = session ?? DVMemoryInteractionSession(),
        now = now ?? DateTime.utc(2026, 12, 4, 10) {
    collector = DVInteractions(
      settings: settings,
      consented: () => consented,
      doNotTrack: () => doNotTrack,
      session: this.session,
      send: (String body, {required bool beacon}) async {
        bodies.add(jsonDecode(body) as Map<String, Object?>);
        beacons.add(beacon);
        return true;
      },
      forward: (String name, Map<String, Object?> params) =>
          forwarded.add(MapEntry<String, Map<String, Object?>>(name, params)),
      clock: () => this.now,
      landing: landing ?? Uri.parse('https://dorxtra.com/'),
      landingReferrer: referrer,
      autoFlush: false,
    );
  }

  bool consented;
  bool doNotTrack;
  DateTime now;
  final DVInteractionSession session;
  late final DVInteractions collector;
  final List<Map<String, Object?>> bodies = <Map<String, Object?>>[];
  final List<bool> beacons = <bool>[];
  final List<MapEntry<String, Map<String, Object?>>> forwarded =
      <MapEntry<String, Map<String, Object?>>>[];

  List<Map<String, Object?>> get sent => <Map<String, Object?>>[
        for (final Map<String, Object?> body in bodies)
          for (final Object? event in body['events']! as List<Object?>)
            (event! as Map).cast<String, Object?>(),
      ];

  void page(String path, {DVPageAnalytics? analytics}) => collector.pageShown(
      DVPageView(location: Uri.parse(path), analytics: analytics));
}

void main() {
  group('consent', () {
    test('nothing is queued, sent, forwarded or stored before consent',
        () async {
      final Harness h = Harness(referrer: 'https://www.google.com/search?q=x');
      h.page('/');
      h.collector.tapped(name: 'Book on WhatsApp', destination: 'https://wa.me/234800');
      h.collector.track('book_whatsapp');
      expect(h.collector.pending, isEmpty);
      expect(await h.collector.flush(), 0);
      expect(h.bodies, isEmpty);
      expect(h.forwarded, isEmpty);
      // Not even the session's referrer: reject leaves nothing behind.
      expect(h.session.read(), isNull);
    });

    test('the page on screen when consent arrives is counted, once, with '
        'the landing referrer', () async {
      final Harness h = Harness(
        referrer: 'https://www.google.com/search?q=nails+uyo',
        landing: Uri.parse('https://dorxtra.com/?utm_source=ig&utm_medium=bio'
            '&utm_campaign=dec&fbclid=abc'),
      );
      h.page('/');
      h.consented = true;
      h.collector.consentChanged();
      h.collector.consentChanged();
      await h.collector.flush();
      expect(h.sent, hasLength(1));
      final Map<String, Object?> view = h.sent.single;
      expect(view['kind'], 'page_view');
      expect(view['route'], '/');
      expect(view['entry'], true);
      // The host only: a search referrer's path is somebody's search.
      expect(view['referrer'], 'www.google.com');
      expect(view['source'], 'ig');
      expect(view['medium'], 'bio');
      expect(view['campaign'], 'dec');
      expect(jsonEncode(view), isNot(contains('nails')));
      expect(jsonEncode(view), isNot(contains('fbclid')));
    });

    test('withdrawing consent drops what is queued and stops at once',
        () async {
      final Harness h = Harness(consented: true);
      h.page('/');
      h.collector.tapped(name: 'Services', destination: '/services');
      expect(h.collector.pending, hasLength(2));
      h.consented = false;
      h.collector.consentChanged();
      expect(h.collector.pending, isEmpty);
      expect(h.session.read(), isNull);
      h.collector.tapped(name: 'Book', destination: '/book');
      h.page('/book');
      expect(await h.collector.flush(), 0);
      expect(h.bodies, isEmpty);
    });

    test('Do Not Track and Global Privacy Control count as no consent unless '
        'the application says otherwise', () async {
      final Harness honoured = Harness(consented: true, doNotTrack: true);
      honoured.page('/');
      honoured.collector.track('book_whatsapp');
      expect(honoured.collector.pending, isEmpty);

      final Harness ignored = Harness(
        consented: true,
        doNotTrack: true,
        settings: const DVInteractionSettings(respectDoNotTrack: false),
      );
      ignored.page('/');
      expect(ignored.collector.pending, hasLength(1));
    });
  });

  group('referrer', () {
    test('captured once per session: later pages and later page loads in '
        'the same session do not repeat it', () async {
      final DVMemoryInteractionSession session = DVMemoryInteractionSession();
      final Harness first = Harness(
          consented: true,
          session: session,
          referrer: 'https://l.instagram.com/?u=x');
      first.page('/');
      first.page('/services');
      await first.collector.flush();
      expect(first.sent.map((Map<String, Object?> e) => e['entry']),
          <Object?>[true, null]);
      expect(first.sent.last.containsKey('referrer'), isFalse);

      // A full page load in the same tab: a new collector, the same session.
      final Harness second = Harness(
          consented: true,
          session: session,
          referrer: 'https://dorxtra.com/services');
      second.page('/book');
      await second.collector.flush();
      expect(second.sent.single['entry'], isNull);
      expect(second.sent.single.containsKey('referrer'), isFalse);
    });

    test("the site's own pages are not a referrer", () async {
      final Harness h = Harness(
          consented: true, referrer: 'https://dorxtra.com/services');
      h.page('/');
      await h.collector.flush();
      expect(h.sent.single['entry'], true);
      expect(h.sent.single.containsKey('referrer'), isFalse);
    });
  });

  group('clicks', () {
    test('a link click is recorded with its name, the page and where it goes',
        () async {
      final Harness h = Harness(consented: true);
      h.page('/services');
      h.collector.tapped(name: 'Book now', destination: '/book');
      await h.collector.flush();
      final Map<String, Object?> click = h.sent.last;
      expect(click['kind'], 'click');
      expect(click['name'], 'Book now');
      expect(click['route'], '/services');
      expect(click['destination'], '/book');
      expect(click.containsKey('outbound'), isFalse);
    });

    test('an outbound link carries its domain, and never its query', () async {
      final Harness h = Harness(consented: true);
      h.page('/');
      h.collector.tapped(
          name: 'Book on WhatsApp',
          destination: 'https://wa.me/2348086108910?text=Hello%20I%20am%20Ada');
      await h.collector.flush();
      final Map<String, Object?> click = h.sent.last;
      expect(click['outbound'], 'wa.me');
      expect(jsonEncode(click), isNot(contains('Ada')));
      expect(jsonEncode(click), isNot(contains('text=')));
    });

    test('mailto, tel and sms keep the scheme and never the address', () {
      expect(DVInteractionPrivacy.destination('mailto:ada@example.com?subject=hi'),
          'mailto:');
      expect(DVInteractionPrivacy.destination('tel:+2348012345678'), 'tel:');
      expect(DVInteractionPrivacy.destination('sms:+2348012345678'), 'sms:');
    });

    test('ids, emails and phone numbers are taken out of routes and names',
        () {
      expect(DVInteractionPrivacy.route('/orders/123456/items?x=1#top'),
          '/orders/:id/items');
      expect(
          DVInteractionPrivacy.route(
              '/u/ada@example.com/9f1c2a7e-3b4d-4c5e-8f9a-0b1c2d3e4f5a'),
          '/u/:id/:id');
      expect(DVInteractionPrivacy.name('Email ada@example.com'), isNull);
      expect(DVInteractionPrivacy.name('Call +234 801 234 5678'), isNull);
      expect(DVInteractionPrivacy.name('  Book   now  '), 'Book now');
      expect(DVInteractionPrivacy.name('x' * 300)!.length,
          DVInteractionPrivacy.maxNameLength);
    });

    test('an element that opted out is not recorded, nor a page that turned '
        'clicks off; an explicit event still is unless the page is off',
        () async {
      final Harness h = Harness(consented: true);
      h.page('/');
      h.collector.tapped(name: 'Secret', untracked: true);
      h.page('/checkout', analytics: const DVPageAnalytics(clicks: false));
      h.collector.tapped(name: 'Pay');
      h.collector.tapped(name: 'Pay', track: 'begin_payment');
      h.page('/private', analytics: DVPageAnalytics.off);
      h.collector.tapped(name: 'Hidden', track: 'hidden_event');
      await h.collector.flush();
      final List<Object?> names =
          h.sent.map((Map<String, Object?> e) => e['name']).toList();
      expect(names, isNot(contains('Secret')));
      expect(names, isNot(contains('Pay')));
      expect(names, contains('begin_payment'));
      expect(names, isNot(contains('hidden_event')));
      // The page that is off is not counted as a view either.
      expect(h.sent.where((Map<String, Object?> e) => e['route'] == '/private'),
          isEmpty);
    });

    test('a named element is recorded as its event, not also as a click',
        () async {
      final Harness h = Harness(consented: true);
      h.page('/');
      h.collector.tapped(
          name: 'Book on WhatsApp',
          destination: 'https://wa.me/2348086108910',
          track: 'book_whatsapp');
      await h.collector.flush();
      final List<Map<String, Object?>> taps = h.sent
          .where((Map<String, Object?> e) => e['kind'] != 'page_view')
          .toList();
      expect(taps, hasLength(1));
      expect(taps.single['kind'], 'event');
      expect(taps.single['name'], 'book_whatsapp');
      expect(taps.single['element'], 'Book on WhatsApp');
      expect(taps.single['outbound'], 'wa.me');
    });

    test('Studio and other framework pages are never counted', () async {
      final Harness h = Harness(consented: true);
      h.page('/__studio/analytics');
      h.collector.tapped(name: 'Export');
      expect(h.collector.pending, isEmpty);
    });

    test('an event name that is not a plain identifier is refused', () {
      final Harness h = Harness(consented: true);
      h.page('/');
      expect(() => h.collector.track('Book WhatsApp!'), throwsArgumentError);
    });
  });

  group('limits', () {
    test('past the per-minute budget events are dropped, and the budget '
        'comes back', () async {
      final Harness h = Harness(
          consented: true,
          settings: const DVInteractionSettings(maxPerMinute: 5));
      h.page('/');
      for (int i = 0; i < 10; i++) {
        h.now = h.now.add(const Duration(seconds: 1));
        h.collector.tapped(name: 'Button $i');
      }
      expect(h.collector.pending, hasLength(5));
      h.now = h.now.add(const Duration(minutes: 2));
      h.collector.tapped(name: 'Later');
      expect(h.collector.pending, hasLength(6));
    });

    test('a double tap on one control is one click', () {
      final Harness h = Harness(consented: true);
      h.page('/');
      h.collector.tapped(name: 'Book');
      h.collector.tapped(name: 'Book');
      expect(h.collector.pending, hasLength(2)); // the view and one click
    });

    test('a full batch is sent at once; hiding the page sends by beacon',
        () async {
      final Harness h = Harness(
          consented: true, settings: const DVInteractionSettings(batchSize: 3));
      h.page('/');
      h.now = h.now.add(const Duration(seconds: 1));
      h.collector.tapped(name: 'A');
      h.now = h.now.add(const Duration(seconds: 1));
      h.collector.tapped(name: 'B');
      await Future<void>.delayed(Duration.zero);
      expect(h.bodies, hasLength(1));
      expect(h.beacons.single, isFalse);
      h.now = h.now.add(const Duration(seconds: 1));
      h.collector.tapped(name: 'C');
      await h.collector.hidden();
      expect(h.bodies, hasLength(2));
      expect(h.beacons.last, isTrue);
    });
  });

  group('Google Analytics', () {
    test('clicks, outbound clicks and named events are forwarded by their '
        'names, and nothing without consent', () async {
      final Harness h = Harness();
      h.page('/');
      h.collector.tapped(name: 'Services', destination: '/services');
      expect(h.forwarded, isEmpty);

      h.consented = true;
      h.collector.consentChanged();
      h.now = h.now.add(const Duration(seconds: 1));
      h.collector.tapped(name: 'Services', destination: '/services');
      h.now = h.now.add(const Duration(seconds: 1));
      h.collector.tapped(name: 'Instagram', destination: 'https://instagram.com/dor');
      h.now = h.now.add(const Duration(seconds: 1));
      h.collector.tapped(
          name: 'Book on WhatsApp',
          destination: 'https://wa.me/2348086108910?text=hi',
          track: 'book_whatsapp');
      expect(h.forwarded.map((MapEntry<String, Map<String, Object?>> e) => e.key),
          <String>['click', 'outbound_click', 'book_whatsapp']);
      expect(h.forwarded[0].value['page_path'], '/');
      expect(h.forwarded[0].value['link_url'], '/services');
      expect(h.forwarded[1].value['link_domain'], 'instagram.com');
      expect(h.forwarded[2].value['link_domain'], 'wa.me');
      expect(h.forwarded[2].value['element'], 'Book on WhatsApp');
      // Page views are the Google Analytics module's own.
      expect(h.forwarded.map((MapEntry<String, Map<String, Object?>> e) => e.key),
          isNot(contains('page_view')));
    });

    test('forwarding can be turned off', () {
      final Harness h = Harness(
          consented: true,
          settings: const DVInteractionSettings(googleAnalytics: false));
      h.page('/');
      h.collector.track('book_whatsapp');
      expect(h.forwarded, isEmpty);
      expect(h.collector.pending, hasLength(2));
    });
  });

  group('settings', () {
    test('the privacy notice says what is counted, for how long, and where it '
        'goes', () {
      final String full = const DVInteractionSettings(retentionDays: 90)
          .privacyNotice(siteName: 'Dor Xtra')
          .join(' ');
      expect(full, contains('Dor Xtra'));
      expect(full, contains('90 days'));
      expect(full, contains('Google Analytics'));
      expect(full, contains('Do Not Track'));
      final String noGoogle =
          const DVInteractionSettings(googleAnalytics: false, respectDoNotTrack: false)
              .privacyNotice()
              .join(' ');
      expect(noGoogle, isNot(contains('Google Analytics')));
      expect(noGoogle, isNot(contains('Do Not Track')));
    });

    test('dartvel.analytics.interactions: true is the defaults', () {
      final DVInteractionSettings s = analyticsSettings(true).interactions!;
      expect(s.category, analytics);
      expect(s.clicks, isTrue);
      expect(s.pageViews, isTrue);
      expect(s.respectDoNotTrack, isTrue);
      expect(s.retentionDays, 395);
    });

    test('absent or false is off', () {
      expect(analyticsSettings(null).interactions, isNull);
      expect(analyticsSettings(false).interactions, isNull);
    });

    test('a misspelt key or an undeclared category stops the build', () {
      expect(() => analyticsSettings(<String, Object?>{'clikcs': false}),
          throwsA(isA<DVAnalyticsConfigurationError>()));
      expect(() => analyticsSettings(<String, Object?>{'category': 'stats'}),
          throwsA(isA<DVAnalyticsConfigurationError>()));
      expect(() => analyticsSettings(<String, Object?>{'retentionDays': 0}),
          throwsA(isA<DVAnalyticsConfigurationError>()));
    });

    test('a map sets each value', () {
      final DVInteractionSettings s = analyticsSettings(<String, Object?>{
        'clicks': false,
        'respectDoNotTrack': false,
        'retentionDays': 30,
        'sampleCap': 50,
        'googleAnalytics': false,
        'exclude': <String>['/admin'],
      }).interactions!;
      expect(s.clicks, isFalse);
      expect(s.respectDoNotTrack, isFalse);
      expect(s.retentionDays, 30);
      expect(s.sampleCap, 50);
      expect(s.googleAnalytics, isFalse);
      expect(s.excludes('/admin/users'), isTrue);
      expect(s.excludes('/administer'), isFalse);
    });
  });

  group('store', () {
    DVInteraction view(String route,
            {bool entry = false, String? referrer, String? source}) =>
        DVInteraction(
          kind: DVInteractionKind.pageView,
          route: route,
          entry: entry,
          referrer: referrer,
          source: source,
        );

    DVInteraction click(String name, String route, {String? destination}) =>
        DVInteraction(
            kind: DVInteractionKind.click,
            name: name,
            route: route,
            destination: destination);

    test('events roll up into daily counts per page, element and referrer',
        () async {
      DateTime now = DateTime.utc(2026, 12, 3, 9);
      final DVInteractionStore store =
          DVInteractionStore(records: DVMemoryRecordEngine(), clock: () => now);
      await store.ingest(<DVInteraction>[
        view('/', entry: true, referrer: 'www.google.com'),
        view('/', entry: true, referrer: 'www.google.com'),
        view('/services'),
        click('Book now', '/services', destination: '/book'),
        click('Book now', '/services', destination: '/book'),
        const DVInteraction(
            kind: DVInteractionKind.event,
            name: 'book_whatsapp',
            element: 'Book on WhatsApp',
            route: '/book',
            outbound: 'wa.me'),
      ]);
      now = DateTime.utc(2026, 12, 4, 9);
      await store.ingest(<DVInteraction>[view('/', entry: true)]);

      final Map<String, Object?> report = await store.report(days: 7);
      final Map<String, Object?> totals =
          (report['totals']! as Map).cast<String, Object?>();
      expect(totals['pageViews'], 4);
      expect(totals['visits'], 3);
      expect(totals['clicks'], 2);
      expect(totals['events'], 1);
      expect((report['topPages']! as List).first,
          <String, Object?>{'route': '/', 'count': 3});
      expect((report['topClicks']! as List).first, containsPair('name', 'Book now'));
      expect((report['topClicks']! as List).first, containsPair('count', 2));
      expect((report['referrers']! as List).first,
          containsPair('referrer', 'www.google.com'));
      expect((report['referrers']! as List).first, containsPair('count', 2));
      expect((report['events']! as List).single,
          <String, Object?>{'name': 'book_whatsapp', 'count': 1});
      expect((report['topClicks']! as List).firstWhere((Object? c) => (c! as Map)['event'] != null),
          containsPair('name', 'Book on WhatsApp'));
      final List<Object?> byDay = report['byDay']! as List<Object?>;
      expect(byDay.map((Object? d) => (d! as Map)['day']),
          containsAll(<String>['2026-12-03', '2026-12-04']));
    });

    test('a named event with no words of its own is listed once, by its name',
        () async {
      final DVInteractionStore store = DVInteractionStore(
          records: DVMemoryRecordEngine(),
          clock: () => DateTime.utc(2026, 12, 4));
      await store.ingest(const <DVInteraction>[
        DVInteraction(
            kind: DVInteractionKind.event, name: 'get_in_touch', route: '/'),
      ]);
      final Map<Object?, Object?> click =
          ((await store.report(days: 1))['topClicks']! as List).single!
              as Map<Object?, Object?>;
      expect(click['name'], 'get_in_touch');
      expect(click.containsKey('event'), isFalse);
    });

    test('the raw sample is capped per day; the counts are not', () async {
      final DVMemoryRecordEngine records = DVMemoryRecordEngine();
      final DVInteractionStore store = DVInteractionStore(
          records: records,
          sampleCap: 3,
          clock: () => DateTime.utc(2026, 12, 4));
      await store.ingest(<DVInteraction>[
        for (int i = 0; i < 10; i++) view('/'),
      ]);
      expect(await records.count(DVInteractionStore.sampleCollection), 3);
      final Map<String, Object?> report = await store.report(days: 1);
      expect((report['totals']! as Map)['pageViews'], 10);
    });

    test('distinct rows per day are bounded: past the cap they fold into '
        'one row', () async {
      final DVMemoryRecordEngine records = DVMemoryRecordEngine();
      final DVInteractionStore store = DVInteractionStore(
          records: records,
          maxRowsPerDay: 4,
          clock: () => DateTime.utc(2026, 12, 4));
      await store.ingest(<DVInteraction>[
        for (int i = 0; i < 20; i++) view('/page-$i'),
      ]);
      expect(await records.count(DVInteractionStore.dailyCollection),
          lessThanOrEqualTo(5));
      final Map<String, Object?> report = await store.report(days: 1);
      expect((report['totals']! as Map)['pageViews'], 20);
    });

    test('rows older than the retention are swept', () async {
      DateTime now = DateTime.utc(2026, 9, 1);
      final DVMemoryRecordEngine records = DVMemoryRecordEngine();
      final DVInteractionStore store = DVInteractionStore(
          records: records, retentionDays: 30, clock: () => now);
      await store.ingest(<DVInteraction>[view('/old')]);
      now = DateTime.utc(2026, 12, 4);
      await store.ingest(<DVInteraction>[view('/new')]);
      await store.sweep();
      final List<Map<String, Object?>> rows =
          await records.find(DVInteractionStore.dailyCollection);
      expect(rows.map((Map<String, Object?> r) => r['route']), <Object?>['/new']);
      expect(await records.count(DVInteractionStore.sampleCollection), 1);
    });

    test('the export is plain JSON of the daily counts', () async {
      final DVInteractionStore store = DVInteractionStore(
          records: DVMemoryRecordEngine(),
          clock: () => DateTime.utc(2026, 12, 4));
      await store.ingest(<DVInteraction>[view('/', entry: true)]);
      final Map<String, Object?> export = await store.export(days: 30);
      expect(jsonDecode(jsonEncode(export)), isA<Map<String, Object?>>());
      expect(export['daily'], hasLength(1));
      expect(export['retentionDays'], 395);
    });
  });

  group('ingest', () {
    DVInteractionIngest ingest({
      DVMemoryRecordEngine? records,
      int perSourcePerMinute = 120,
      bool respectDoNotTrack = true,
    }) =>
        DVInteractionIngest(
          store: DVInteractionStore(
              records: records ?? DVMemoryRecordEngine(),
              clock: () => DateTime.utc(2026, 12, 4)),
          perSourcePerMinute: perSourcePerMinute,
          respectDoNotTrack: respectDoNotTrack,
          clock: () => DateTime.utc(2026, 12, 4),
        );

    List<int> batch(List<Map<String, Object?>> events) =>
        utf8.encode(jsonEncode(<String, Object?>{'v': 1, 'events': events}));

    test('a batch is stored, cleaned again on the server', () async {
      final DVMemoryRecordEngine records = DVMemoryRecordEngine();
      final DVInteractionIngestResult result = await ingest(records: records)
          .accept(batch(<Map<String, Object?>>[
        <String, Object?>{'kind': 'page_view', 'route': '/orders/998877?a=1'},
        <String, Object?>{
          'kind': 'click',
          'name': 'mail ada@example.com',
          'route': '/',
          'destination': 'mailto:ada@example.com',
        },
      ]));
      expect(result.status, 204);
      expect(result.stored, 2);
      final String all = jsonEncode(
          await records.find(DVInteractionStore.dailyCollection));
      expect(all, isNot(contains('ada')));
      expect(all, isNot(contains('998877')));
      expect(all, contains('/orders/:id'));
    });

    test('an outbound destination cleaned on the page is kept as it was sent',
        () async {
      final DVMemoryRecordEngine records = DVMemoryRecordEngine();
      await ingest(records: records).accept(batch(<Map<String, Object?>>[
        <String, Object?>{
          'kind': 'event',
          'name': 'book_whatsapp',
          'route': '/',
          'destination': 'wa.me/:id',
          'outbound': 'wa.me',
        },
      ]));
      final List<Map<String, Object?>> rows =
          await records.find(DVInteractionStore.dailyCollection);
      expect(rows.single['destination'], 'wa.me/:id');
      expect(DVInteractionPrivacy.destination('/services/nails'), '/services/nails');
    });

    test('too large, not JSON, unknown kinds and too many events are refused',
        () async {
      final DVInteractionIngest i = ingest();
      expect((await i.accept(List<int>.filled(20000, 32))).status, 413);
      expect((await i.accept(utf8.encode('{nope'))).status, 400);
      expect(
          (await i.accept(batch(<Map<String, Object?>>[
            <String, Object?>{'kind': 'keystroke', 'route': '/'},
          ])))
              .stored,
          0);
      final DVInteractionIngestResult many = await i.accept(batch(<Map<String, Object?>>[
        for (int n = 0; n < 80; n++)
          <String, Object?>{'kind': 'page_view', 'route': '/'},
      ]));
      expect(many.stored, DVInteractionIngest.maxEventsPerBatch);
    });

    test('one source past its budget is answered 429', () async {
      final DVInteractionIngest i = ingest(perSourcePerMinute: 3);
      final List<int> one = batch(<Map<String, Object?>>[
        <String, Object?>{'kind': 'page_view', 'route': '/'},
        <String, Object?>{'kind': 'page_view', 'route': '/a'},
      ]);
      expect((await i.accept(one, source: '1.2.3.4')).status, 204);
      expect((await i.accept(one, source: '1.2.3.4')).status, 429);
      expect((await i.accept(one, source: '5.6.7.8')).status, 204);
    });

    test('a request carrying Sec-GPC or DNT is stored nowhere', () async {
      final DVMemoryRecordEngine records = DVMemoryRecordEngine();
      final DVInteractionIngestResult result = await ingest(records: records)
          .accept(
              batch(<Map<String, Object?>>[
                <String, Object?>{'kind': 'page_view', 'route': '/'},
              ]),
              headers: <String, String>{'sec-gpc': '1'});
      expect(result.status, 204);
      expect(result.stored, 0);
      expect(await records.count(DVInteractionStore.dailyCollection), 0);
    });
  });
}
