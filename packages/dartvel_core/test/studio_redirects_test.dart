// Redirects kept in the application's database and edited in Studio, layered
// over dartvel.redirects: the stored one wins for the same address, the
// server reads them through a cache a Studio write clears, visits are
// written in batches, and a redirect that would loop is refused.
import 'dart:convert';

import 'package:dartvel_core/dartvel.dart';
import 'package:test/test.dart';

Request _request(String method, String path, {Object? body, bool csrf = true}) => Request(
      method: method,
      url: Uri.parse('http://localhost/__studio/api/$path'),
      headers: Headers(<String, String>{
        if (csrf) 'x-dartvel-csrf-token': 'test-token-test-token-test-token',
        if (body != null) 'content-type': 'application/json',
      }),
      bodyStream: body == null
          ? const Stream<List<int>>.empty()
          : Stream<List<int>>.value(utf8.encode(jsonEncode(body))),
    );

Future<(int, Object?)> _call(DVStudioApi api, String method, String path,
    {Object? body, bool csrf = true}) async {
  final Request request = _request(method, path, body: body, csrf: csrf);
  final Response response = await api.respond(request, path.split('?').first);
  final String text = utf8.decode(await response.body!.bytes());
  Object? decoded;
  try {
    decoded = jsonDecode(text);
  } on FormatException {
    decoded = text;
  }
  return (response.status, decoded);
}

const Map<String, Object?> _compiled = <String, Object?>{
  '/build': <String, Object?>{'to': '/pricing', 'status': 301},
  '/old-docs': <String, Object?>{'to': '/docs', 'status': 301},
};

void main() {
  late MemoryDVDatabaseAdapter database;
  late DVStudioApi api;

  setUp(() {
    database = MemoryDVDatabaseAdapter();
    DVStoredRedirects.install(() => database);
    api = DVStudioApi(
      database: database,
      mount: '/__studio',
      compiledRedirects: () => _compiled,
    );
  });

  group('the answer', () {
    test('a stored redirect wins over the project settings for the same address', () {
      final Map<String, Object?> layered = dvRedirectsWithStored(_compiled, <String, DVConfiguredRedirect>{
        '/build': const DVConfiguredRedirect.stored(from: '/build', to: '/start', status: 302),
      });
      final DVConfiguredRedirect? answer = dvConfiguredRedirect(layered, '/build');
      expect(answer!.status, 302);
      expect(dvRedirectLocation(answer.to, 'utm_source=ad'), '/start?utm_source=ad');
      expect(answer.stored, isTrue);
      final DVConfiguredRedirect? settings = dvConfiguredRedirect(layered, '/old-docs');
      expect(settings!.to, '/docs');
      expect(settings.stored, isFalse);
    });

    test('one parser reads a gone address: status 410 with nowhere to go', () {
      final DVConfiguredRedirect? answer = dvConfiguredRedirect(<String, Object?>{
        '/retired': <String, Object?>{'status': 410},
      }, '/retired');
      expect(answer!.status, 410);
      expect(answer.gone, isTrue);
      expect(answer.to, '');
      // Anything else still needs somewhere to go.
      expect(dvConfiguredRedirect(<String, Object?>{'/x': <String, Object?>{'status': 301}}, '/x'), isNull);
    });

    test('a stored record is read by the same parser, metadata and all', () {
      final DVConfiguredRedirect read = dvRedirectFromRecord(<String, Object?>{
        'from': '/old', 'to': '/new', 'status': 308, 'note': 'Renamed', 'hits': 4, 'createdBy': 'ada@example.com',
      });
      expect(read.from, '/old');
      expect(read.status, 308);
      expect(read.hits, 4);
      expect(read.note, 'Renamed');
      expect(read.stored, isTrue);
      expect(dvRedirectFromRecord(dvRedirectRecord(read)).toJson(), read.toJson());
    });

    test('the layered map replaces settings and keeps a gone address, which a redirecting host does not follow', () {
      final Map<String, Object?> layered = dvRedirectsWithStored(_compiled, <String, DVConfiguredRedirect>{
        '/build': const DVConfiguredRedirect.stored(from: '/build', to: '/start', status: 302),
        '/old-docs': const DVConfiguredRedirect.stored(from: '/old-docs', to: '', status: 410),
      });
      expect(dvConfiguredRedirect(layered, '/build')!.to, '/start');
      expect(dvConfiguredRedirect(layered, '/old-docs')!.gone, isTrue);
      final DVHostRedirectAnswer? moved = dvHostRedirectAnswer(
        <DVHostRedirect>[const DVHostRedirect(pattern: 'www.example.com', to: 'https://example.com', keepPath: true)],
        host: 'www.example.com',
        rawPath: '/old-docs',
        query: '',
        siteRedirects: layered,
      );
      expect(moved!.location, 'https://example.com/old-docs');
    });
  });

  group('checks on save', () {
    test('a redirect to itself is refused', () {
      expect(
          () => dvCheckRedirect(const DVConfiguredRedirect.stored(from: '/a', to: '/a?x=1', status: 301)),
          throwsA(isA<DVRedirectRefusal>().having((DVRedirectRefusal r) => r.code, 'code', 'loop')));
    });

    test('a loop through a stored redirect is refused', () {
      expect(
          () => dvCheckRedirect(const DVConfiguredRedirect.stored(from: '/a', to: '/b', status: 301),
              stored: <String, DVConfiguredRedirect>{
                '/b': const DVConfiguredRedirect.stored(from: '/b', to: '/a', status: 301),
              }),
          throwsA(isA<DVRedirectRefusal>().having((DVRedirectRefusal r) => r.code, 'code', 'loop')));
    });

    test("a loop through the project's settings is refused", () {
      expect(
          () => dvCheckRedirect(const DVConfiguredRedirect.stored(from: '/pricing', to: '/build', status: 301),
              compiled: dvConfiguredRedirects(_compiled)),
          throwsA(isA<DVRedirectRefusal>().having((DVRedirectRefusal r) => r.code, 'code', 'loop')));
    });

    test('a chain longer than one hop is saved with a warning', () {
      final DVCheckedRedirect checked = dvCheckRedirect(
          const DVConfiguredRedirect.stored(from: '/start', to: '/build', status: 301),
          compiled: dvConfiguredRedirects(_compiled));
      expect(checked.warnings.single, contains('/start → /build → /pricing'));
    });

    test("Studio's own mount, the API and the framework's paths are refused", () {
      for (final String from in <String>['/__studio', '/__studio/pages', '/api/orders', '/_dartvel/pages']) {
        expect(
            () => dvCheckRedirect(DVConfiguredRedirect.stored(from: from, to: '/', status: 301), mount: '/__studio'),
            throwsA(isA<DVRedirectRefusal>().having((DVRedirectRefusal r) => r.code, 'code', 'reserved')),
            reason: from);
      }
    });

    test('a new address has to be a path or a web address', () {
      for (final String to in <String>['javascript:alert(1)', '//evil.example', 'pricing', '']) {
        expect(() => dvCheckRedirect(DVConfiguredRedirect.stored(from: '/x', to: to, status: 301)),
            throwsA(isA<DVRedirectRefusal>()), reason: to);
      }
      expect(dvCheckRedirect(const DVConfiguredRedirect.stored(from: '/x', to: 'https://example.com/y', status: 301)).warnings,
          isEmpty);
      expect(dvCheckRedirect(const DVConfiguredRedirect.stored(from: '/x', to: '', status: 410)).redirect.gone, isTrue);
    });
  });

  group('the cache the server reads through', () {
    test('reads the database once, and again only after a Studio write', () async {
      final DVStoredRedirects store = DVStoredRedirects.current;
      expect(await store.match('/a'), isNull);
      for (int i = 0; i < 50; i++) {
        await store.match('/a');
      }
      expect(store.reads, 1, reason: 'no database read per request');
      final (int status, _) = await _call(api, 'POST', 'redirects',
          body: <String, Object?>{'from': '/a', 'to': '/b', 'status': 301});
      expect(status, 201);
      final DVConfiguredRedirect? now = await store.match('/a');
      expect(now?.to, '/b', reason: 'a Studio write is answered without a rebuild');
      expect(store.reads, 2);
    });

    test('reads again once the kept copy is older than refreshEvery', () async {
      DateTime now = DateTime.utc(2026, 12, 28, 12);
      final DVStoredRedirects store = DVStoredRedirects(
          database: () => database, refreshEvery: const Duration(seconds: 30), clock: () => now);
      await store.all();
      await store.all();
      expect(store.reads, 1);
      now = now.add(const Duration(seconds: 31));
      await store.all();
      expect(store.reads, 2);
    });

    test('visits are counted in memory and written in one batch', () async {
      await _call(api, 'POST', 'redirects', body: <String, Object?>{'from': '/a', 'to': '/b', 'status': 301});
      final DVStoredRedirects store = DVStoredRedirects.current;
      for (int i = 0; i < 100; i++) {
        store.countHit('/a');
      }
      expect((await DVStoredRedirects.readAll(database))['/a']!.hits, 0, reason: 'nothing written per visit');
      expect(store.pendingHits['/a'], 100);
      await store.flushHits();
      final DVConfiguredRedirect written = (await DVStoredRedirects.readAll(database))['/a']!;
      expect(written.hits, 100);
      expect(written.lastHitAt, isNotNull);
      expect(store.pendingHits, isEmpty);
    });
  });

  group('the Studio API', () {
    test('lists stored and compiled, the compiled ones marked when replaced', () async {
      await _call(api, 'POST', 'redirects',
          body: <String, Object?>{'from': '/build', 'to': '/start', 'status': 302, 'note': 'Launch week'});
      final (int status, Object? body) = await _call(api, 'GET', 'redirects');
      expect(status, 200);
      final Map<String, Object?> list = (body! as Map).cast<String, Object?>();
      final List<Object?> stored = list['redirects']! as List<Object?>;
      expect((stored.single! as Map)['note'], 'Launch week');
      expect((stored.single! as Map)['kind'], 'Moved for now (302)');
      final List<Object?> settings = list['fromSettings']! as List<Object?>;
      expect(settings, hasLength(2));
      expect((settings.firstWhere((Object? e) => (e! as Map)['from'] == '/build')! as Map)['replaced'], isTrue);
    });

    test('a write needs the CSRF header', () async {
      final (int status, _) = await _call(api, 'POST', 'redirects',
          body: <String, Object?>{'from': '/a', 'to': '/b', 'status': 301}, csrf: false);
      expect(status, 403);
    });

    test('adding an address twice is a conflict; update and delete by address', () async {
      await _call(api, 'POST', 'redirects', body: <String, Object?>{'from': '/a', 'to': '/b', 'status': 301});
      final (int again, _) = await _call(api, 'POST', 'redirects',
          body: <String, Object?>{'from': '/a', 'to': '/c', 'status': 301});
      expect(again, 409);
      final (int updated, Object? body) = await _call(api, 'PUT', 'redirects/${Uri.encodeComponent('/a')}',
          body: <String, Object?>{'from': '/a', 'to': '/c', 'status': 410});
      expect(updated, 200);
      expect(((body! as Map)['redirect'] as Map)['status'], 410);
      expect((await DVStoredRedirects.current.match('/a'))!.gone, isTrue);
      final (int deleted, _) = await _call(api, 'DELETE', 'redirects/${Uri.encodeComponent('/a')}');
      expect(deleted, 200);
      expect(await DVStoredRedirects.current.match('/a'), isNull);
    });

    test('a loop is refused with the circle in words', () async {
      await _call(api, 'POST', 'redirects', body: <String, Object?>{'from': '/b', 'to': '/a', 'status': 301});
      final (int status, Object? body) = await _call(api, 'POST', 'redirects',
          body: <String, Object?>{'from': '/a', 'to': '/b', 'status': 301});
      expect(status, 422);
      expect((body! as Map)['error'], 'loop');
      expect('${(body as Map)['message']}', contains('/a → /b → /a'));
    });

    test("Studio's own mount is refused", () async {
      final (int status, Object? body) = await _call(api, 'POST', 'redirects',
          body: <String, Object?>{'from': '/__studio/pages', 'to': '/', 'status': 301});
      expect(status, 422);
      expect((body! as Map)['error'], 'reserved');
    });

    test('says where an address ends up', () async {
      await _call(api, 'POST', 'redirects', body: <String, Object?>{'from': '/go', 'to': '/build', 'status': 302});
      final (int status, Object? body) = await _call(api, 'GET', 'redirects/test?path=/go');
      expect(status, 200);
      final Map<Object?, Object?> trace = body! as Map;
      expect(trace['end'], '/pricing');
      expect(trace['path'], '/go → /build → /pricing');
      expect((trace['hops']! as List).map((Object? h) => (h! as Map)['source']), <String>['studio', 'settings']);
    });

    test('CSV export and import round trip, refusing bad lines by number', () async {
      await _call(api, 'POST', 'redirects',
          body: <String, Object?>{'from': '/a', 'to': '/b', 'status': 301, 'note': 'Old, renamed "A"'});
      final (_, Object? exported) = await _call(api, 'GET', 'redirects/csv');
      final String csv = '${(exported! as Map)['csv']}';
      expect(csv, startsWith('from,to,status,note'));
      expect(csv, contains('"Old, renamed ""A"""'));
      await _call(api, 'DELETE', 'redirects/${Uri.encodeComponent('/a')}');
      final (int status, Object? body) = await _call(api, 'POST', 'redirects/import', body: <String, Object?>{
        'csv': '$csv/c,/c,301,\n/gone,,410,retired\n',
      });
      expect(status, 200);
      final Map<Object?, Object?> result = body! as Map;
      expect(result['saved'], 2);
      expect((result['refused']! as List).single, containsPair('line', 3));
      final Map<String, DVConfiguredRedirect> now = await DVStoredRedirects.readAll(database);
      expect(now['/a']!.note, 'Old, renamed "A"');
      expect(now['/gone']!.gone, isTrue);
      final Response download = await api.respond(_request('GET', 'redirects/export'), 'redirects/export');
      expect(download.headers.get('content-type'), startsWith('text/csv'));
    });
  });

  group('the server document', () {
    test('the screen lists both kinds, each stored one with its own URL', () {
      final DVStudioDocument document = dvStudioDocumentFor(
        dvStudioTargetFor('/__studio/redirects', mount: '/__studio')!,
        mount: '/__studio',
        data: DVStudioProjectData(redirects: <String, Object?>{
          'redirects': <Object?>[
            dvRedirectJson(const DVConfiguredRedirect.stored(from: '/old', to: '/new', status: 301, hits: 12)),
          ],
          'fromSettings': <Object?>[
            <String, Object?>{'from': '/build', 'to': '/pricing', 'status': 301, 'replaced': false},
          ],
        }),
      );
      expect(document.heading, 'Redirects');
      expect(document.html, contains('href="/__studio/redirects/old"'));
      expect(document.html, contains('Moved for good (301), 12 visits'));
      expect(document.html, contains("From the project's settings"));
      expect(document.html, contains('/api/redirects/export'));
      expect(document.text, contains('/build'));
    });

    test('one redirect has its own document', () {
      final DVStudioDocument document = dvStudioDocumentFor(
        dvStudioTargetFor('/__studio/redirects/${Uri.encodeComponent('old')}', mount: '/__studio')!,
        mount: '/__studio',
        data: DVStudioProjectData(redirects: <String, Object?>{
          'redirects': <Object?>[
            dvRedirectJson(const DVConfiguredRedirect.stored(
                from: '/old', to: '/new', status: 301, note: 'Renamed', createdBy: 'ada@example.com')),
          ],
        }),
      );
      expect(document.heading, '/old');
      expect(document.text, containsAll(<String>['Old address: /old', 'New address: /new', 'Note: Renamed']));
    });
  });
}
