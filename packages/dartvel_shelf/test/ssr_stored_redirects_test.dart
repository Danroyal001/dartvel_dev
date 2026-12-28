// A redirect saved in Studio is answered by the running web server with no
// rebuild, wins over dartvel.redirects for the same address, carries the
// query, answers a gone address 410 with the app's not-found page, and is
// never hidden behind a page the server kept from before it was saved.
import 'dart:convert';
import 'dart:io';

import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_core/framework.dart';
import 'package:dartvel_shelf/src/ssr_helper.dart';
import 'package:test/test.dart';

final Uri _origin = Uri.parse('http://127.0.0.1:8740');

Directory _site() {
  final Directory root = Directory.systemTemp.createTempSync('dv-ssr-stored-redirects-');
  File('${root.path}/index.html').writeAsStringSync(
      '<!DOCTYPE html><html><head><meta charset="UTF-8"><title>App</title></head><body></body></html>');
  File('${root.path}/dartvel_routes.json').writeAsStringSync(jsonEncode(<String, Object?>{
    'siteUrl': 'https://example.com',
    'routes': <String, Object?>{
      '/': <String, Object?>{'title': 'Home', 'text': <String>['Welcome']},
      '/pricing': <String, Object?>{'title': 'Pricing', 'text': <String>['Plans']},
      '/start': <String, Object?>{'title': 'Start', 'text': <String>['Begin']},
      '/404': <String, Object?>{'title': 'Not found', 'text': <String>['Nothing here']},
    },
    'redirects': <String, Object?>{
      '/build': <String, Object?>{'to': '/pricing', 'status': 301},
    },
  }));
  return root;
}

Request _visitor(String pathAndQuery) {
  final Uri asked = Uri.parse(pathAndQuery);
  return Request(
    method: 'GET',
    url: _origin.replace(path: asked.path, query: asked.hasQuery ? asked.query : null),
    headers: Headers(<String, String>{'host': 'example.com', 'accept': 'text/html'}),
    bodyStream: const Stream<List<int>>.empty(),
  );
}

void main() {
  late Directory root;
  late MemoryDVDatabaseAdapter database;

  Future<void> store(String from, String to, int status) async {
    final DVRecordAdapter records = DVRecordAdapter.over(database);
    await records.ensure(dvStudioRedirectsShape);
    await records.delete(dvStudioRedirectsTable, where: DVFilter.equals('from', from));
    await records.insert(dvStudioRedirectsTable,
        dvRedirectRecord(DVConfiguredRedirect.stored(from: from, to: to, status: status)));
    // What a Studio write does.
    DVStoredRedirects.current.invalidate();
    dvPurgeRenderedPages();
  }

  setUp(() {
    dvPurgeRenderedPages();
    root = _site();
    database = MemoryDVDatabaseAdapter();
    DVStoredRedirects.install(() => database);
  });
  tearDown(() {
    DVStoredRedirects.install(() => null);
    root.deleteSync(recursive: true);
  });

  test('a stored redirect is answered with no rebuild, query carried', () async {
    await store('/flyer', '/start?utm_source=flyer', 302);
    final Response moved = await handleSsrFallback(_visitor('/flyer?fbclid=1'), root.path);
    expect(moved.status, 302);
    expect(moved.headers.get('location'), '/start?utm_source=flyer&fbclid=1');
  });

  test("a stored redirect wins over the project's settings", () async {
    expect((await handleSsrFallback(_visitor('/build'), root.path)).headers.get('location'), '/pricing');
    await store('/build', '/start', 308);
    final Response moved = await handleSsrFallback(_visitor('/build'), root.path);
    expect(moved.status, 308);
    expect(moved.headers.get('location'), '/start');
  });

  test('a page kept from before is not served once its address redirects', () async {
    final Response page = await handleSsrFallback(_visitor('/pricing'), root.path);
    expect(page.status, 200);
    await store('/pricing', '/start', 301);
    final Response moved = await handleSsrFallback(_visitor('/pricing'), root.path);
    expect(moved.status, 301);
  });

  test('a gone address answers 410 with the not-found page, even over a route', () async {
    await store('/start', '', 410);
    final Response gone = await handleSsrFallback(_visitor('/start'), root.path);
    expect(gone.status, 410);
    expect(gone.headers.get('location'), isNull);
    expect(utf8.decode(await gone.body!.bytes()), contains('Nothing here'));
  });

  test('every visit is counted in memory, not written per request', () async {
    await store('/flyer', '/start', 302);
    for (int i = 0; i < 20; i++) {
      await handleSsrFallback(_visitor('/flyer'), root.path);
    }
    expect(DVStoredRedirects.current.pendingHits['/flyer'], 20);
    expect((await DVStoredRedirects.readAll(database))['/flyer']!.hits, 0);
    expect(DVStoredRedirects.current.reads, 1, reason: 'read once, kept');
    await DVStoredRedirects.current.flushHits();
    expect((await DVStoredRedirects.readAll(database))['/flyer']!.hits, 20);
  });
}
