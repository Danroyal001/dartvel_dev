import 'dart:convert';
import 'dart:io';

import 'package:dartvel_cli/src/build/web_server.dart';
import 'package:dartvel_core/framework.dart';
import 'package:dartvel_core/dartvel.dart'
    show DVPublishedPages, dvPublishedPagesPath;
import 'package:dartvel_shelf/src/ssr_helper.dart' show dvSsrRenderCount;
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

void main() {
  test(
    'a framework data endpoint is never treated as a rendered HTML page',
    () async {
      final root = Directory.systemTemp.createTempSync(
        'preview-endpoint-cache-',
      );
      addTearDown(() => root.deleteSync(recursive: true));
      File('${root.path}/index.html').writeAsStringSync(
        '<html><head><title>App</title></head><body></body></html>',
      );
      File('${root.path}/dartvel_routes.json').writeAsStringSync(
        jsonEncode({
          'routes': {
            dvPublishedPagesPath: {'title': 'Not a page'},
          },
        }),
      );
      final handler = dvWebServerHandler(
        webRoot: root.path,
        publishedPages: DVPublishedPages(database: () => null),
      );
      final response = await handler(
        Request('GET', Uri.parse('http://localhost$dvPublishedPagesPath')),
      );
      expect(
        response.headers['content-type'],
        'application/json; charset=utf-8',
      );
      expect(response.headers['etag'], isNull);
      expect(jsonDecode(await response.readAsString()), {'pages': []});
    },
  );

  test(
    'preview hits keep bytes; purge rerenders and opt-out bypasses',
    () async {
      final root = Directory.systemTemp.createTempSync(
        'preview-document-cache-',
      );
      addTearDown(() => root.deleteSync(recursive: true));
      final shell = File('${root.path}/index.html');
      shell.writeAsStringSync(
        '<html><head><title>App</title></head><body>original</body></html>',
      );
      File('${root.path}/dartvel_routes.json').writeAsStringSync(
        jsonEncode({
          'routes': {
            '/login': {'title': 'Login'},
            '/clock': {'title': 'Clock', 'cache': false},
          },
        }),
      );
      final handler = dvWebServerHandler(webRoot: root.path, streaming: false);
      Future<Response> get(
        String path, {
        Map<String, String> headers = const {},
      }) async => await handler(
        Request('GET', Uri.parse('http://localhost$path'), headers: headers),
      );
      final first = await get('/login');
      final original = await first.readAsString();
      expect(first.headers['etag'], isNotNull);
      // A hit is the kept bytes, not a second render.
      final int renders = dvSsrRenderCount;
      final hit = await get('/login');
      expect(await hit.readAsString(), original);
      expect(hit.headers['etag'], first.headers['etag']);
      expect(dvSsrRenderCount, renders, reason: 'the second request is a hit');
      // A build written over the old one is a new page, without a restart:
      // the kept page is keyed by the shell's content, as the deployed
      // server keys it. (The preview used to keep the old page until it was
      // restarted, which is how a rebuild under `dartvel dev --release`
      // served the previous build.)
      shell.writeAsStringSync(
        '<html><head><title>App</title></head><body>updated</body></html>',
      );
      final rebuilt = await get('/login');
      expect(await rebuilt.readAsString(), contains('updated'));
      expect(rebuilt.headers['etag'], isNot(first.headers['etag']));
      final cookie = await get('/login', headers: {'cookie': 'session=reader'});
      expect(cookie.headers['etag'], isNull);
      expect(await cookie.readAsString(), contains('updated'));
      final clock = await get('/clock');
      expect(clock.headers['etag'], isNull);
      final int beforePurge = dvSsrRenderCount;
      dvPurgeRenderedPages();
      final fresh = await get('/login');
      expect(await fresh.readAsString(), contains('updated'));
      expect(dvSsrRenderCount, beforePurge + 1, reason: 'a purge renders the page again');
      expect(fresh.headers['etag'], isNot(first.headers['etag']));
      final conditional = await get(
        '/login',
        headers: {'if-none-match': fresh.headers['etag']!},
      );
      expect(conditional.statusCode, 304);
      expect(await conditional.readAsString(), isEmpty);
    },
  );

  test('with Studio off the published pages list is empty, not a 404', () async {
    // The web app asks for it on every page; a release built without Studio
    // answered 404 and every visitor's console showed an error.
    final Directory root = Directory.systemTemp.createTempSync('studio-off-pages-');
    addTearDown(() => root.deleteSync(recursive: true));
    File('${root.path}/index.html')
        .writeAsStringSync('<html><head><title>App</title></head><body></body></html>');
    final Handler handler = dvWebServerHandler(webRoot: root.path);
    final Response response =
        await handler(Request('GET', Uri.parse('http://localhost$dvPublishedPagesPath')));
    expect(response.statusCode, 200);
    expect(response.headers['content-type'], 'application/json; charset=utf-8');
    expect(jsonDecode(await response.readAsString()), {'pages': <Object?>[]});
  });
}
