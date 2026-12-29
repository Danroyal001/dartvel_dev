// /sitemap.xml with the pages written after the build: the server adds the
// live entries the generated backend hands it to the sitemap the build wrote,
// on the site's own address -- never on the Host a request claims.
import 'dart:convert';
import 'dart:io';

import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_shelf/src/ssr_helper.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

Directory _site() {
  final Directory root = Directory.systemTemp.createTempSync('dv_live_sitemap_');
  File(p.join(root.path, 'index.html')).writeAsStringSync('<!doctype html><html><head><title>x</title></head><body></body></html>');
  File(p.join(root.path, 'sitemap.xml')).writeAsStringSync('<?xml version="1.0" encoding="UTF-8"?>\n'
      '<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n<url><loc>https://example.com/</loc></url>\n<url><loc>https://example.com/reports</loc></url>\n<url><loc>https://example.com/reports/sales</loc></url>\n</urlset>\n');
  File(p.join(root.path, 'dartvel_routes.json')).writeAsStringSync(jsonEncode(<String, Object?>{
    'siteUrl': 'https://example.com',
    'routes': <String, Object?>{'/': <String, Object?>{'title': 'Home'}},
  }));
  return root;
}

Request _get(String path, {String host = 'example.com'}) => Request(
      method: 'GET',
      url: Uri.parse('http://127.0.0.1:8080$path'),
      headers: Headers(<String, String>{'host': host, 'x-forwarded-host': 'evil.example', 'x-forwarded-proto': 'http'}),
      bodyStream: const Stream<List<int>>.empty(),
    );

Future<String> _body(Response response) async => utf8.decode(await response.body!.stream.expand((List<int> c) => c).toList());

void main() {
  test("the sitemap carries the live entries on the site's address, whatever Host the request names", () async {
    final Directory root = _site();
    addTearDown(() => root.deleteSync(recursive: true));
    final Response? response = await dvHostSiteFile(_get('/sitemap.xml', host: 'attacker.example'), root.path, sitemapEntries: <DVSitemapSource>[
      () => <DVSitemapUrl>[const DVSitemapUrl('/blog/posts/hello')],
    ]);
    expect(response, isNotNull);
    expect(response!.status, 200);
    expect(response.headers.get('content-type'), startsWith('application/xml'));
    final String text = await _body(response);
    expect(text, contains('<loc>https://example.com/</loc>'));
    expect(text, contains('<loc>https://example.com/blog/posts/hello</loc>'));
    expect(text, isNot(contains('attacker')));
    expect(text, isNot(contains('evil')));
  });

  test('with no live entries the built file is served as it was, by the file server', () async {
    final Directory root = _site();
    addTearDown(() => root.deleteSync(recursive: true));
    expect(await dvHostSiteFile(_get('/sitemap.xml'), root.path), isNull);
  });

  test("the server takes the site's address from the build's manifest, for code that writes absolute links", () {
    final Directory root = _site();
    addTearDown(() {
      root.deleteSync(recursive: true);
      DVSiteAddress.configure(null);
    });
    dvConfigureSiteAddress(root.path);
    expect(DVSiteAddress.current, 'https://example.com');
  });

  group("a module switched off at runtime", () {
    setUp(() async {
      dvModuleRegistry.resetForTesting();
      dvModuleRegistry.register(id: 'reports', mountPath: '/reports', config: const <String, Object?>{'deployment': 'embedded', 'version': '1.0.0'});
      dvModuleRegistry.routeOwners = const <String, String>{'/reports': 'reports', '/reports/sales': 'reports'};
      await dvModuleRegistry.boot(DVMemoryModuleStateStore());
    });
    tearDown(() {
      dvModuleRegistry.resetForTesting();
      dvModuleRegistry.routeOwners = const <String, String>{};
    });

    test("has its pages left out of the sitemap, built and live alike, and back when it is on", () async {
      final Directory root = _site();
      addTearDown(() => root.deleteSync(recursive: true));
      final List<DVSitemapSource> live = <DVSitemapSource>[
        dvMountedSitemap('reports', '/reports', () => <DVSitemapUrl>[const DVSitemapUrl('/monthly')]),
      ];
      expect(await _body((await dvHostSiteFile(_get('/sitemap.xml'), root.path, sitemapEntries: live))!), contains('/reports/sales<'));

      await dvModuleRegistry.disable('reports');
      for (final List<DVSitemapSource> entries in <List<DVSitemapSource>>[live, const <DVSitemapSource>[]]) {
        final Response? response = await dvHostSiteFile(_get('/sitemap.xml'), root.path, sitemapEntries: entries);
        expect(response, isNotNull);
        final String text = await _body(response!);
        expect(text, contains('<loc>https://example.com/</loc>'));
        expect(text, isNot(contains('/reports')));
      }

      await dvModuleRegistry.enable('reports');
      expect(await dvHostSiteFile(_get('/sitemap.xml'), root.path), isNull);
    });
  });
}
