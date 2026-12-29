// The deployed web-server binary and `dartvel dev --release` answer a page
// request with the same response.
//
// They used to be two copies of one pipeline: dartvel_shelf's
// handleSsrFallback behind the binary, and dvWebServerHandler behind
// `dartvel dev --release` and `dartvel build web-server`'s preview. Each
// called the same rendering functions and each re-implemented the order
// around them -- redirects, hosts, guards, the not-found page, the kept-page
// cache, the tenant -- and the copies drifted: a feature added to one was
// missing from the other, so the page a developer previewed was not the page
// the server sent. Every case here is one request asked of both, and the
// answers compared.
import 'dart:convert';
import 'dart:io';

import 'package:dartvel_cli/src/build/web_server.dart';
import 'package:dartvel_core/dartvel.dart'
    show
        DVImageVariants,
        DVMemoryModuleStateStore,
        DVOffSwitches,
        DVPageData,
        DVPageRequest,
        DVRoutePage,
        DVSitemapSource,
        DVSitemapUrl,
        DVSiteSeo,
        DVTenants,
        dvMinifyHtml,
        dvModuleRegistry,
        dvPrivacyOptOut;
import 'package:dartvel_core/framework.dart' show dvPurgeRenderedPages;
import 'package:dartvel_core/http.dart' as core;
import 'package:dartvel_shelf/dartvel_shelf.dart' as shelf_server
    show Router, ServerHandle, dvServePage, dvSiteFrontResponse, serve;
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:shelf/shelf.dart' as shelf;
import 'package:test/test.dart';

const String _shell = '<!DOCTYPE html>\n<html>\n  <head>\n    <meta charset="UTF-8">\n'
    '    <title>Example home</title>\n  </head>\n  <body>\n    <script src="main.dart.js"></script>\n'
    '  </body>\n</html>\n';

String _manifest() => dvWebServerManifest(
      routes: const <String>['/', '/404', '/about', '/members', '/reports/sales', '/orders/:id'],
      titles: const <String, String>{'/': 'Example', '/404': 'Not found', '/members': 'Members', '/reports/sales': 'Sales'},
      text: const <String, List<String>>{
        '/about': <String>['About us'],
        '/members': <String>['Members only'],
        '/reports/sales': <String>['Sales this month'],
      },
      siteUrl: 'https://example.com',
      site: const DVSiteSeo(name: 'Example site', description: 'What the site is'),
      guarded: const <String>{'/members'},
      images: const DVImageVariants(endpoint: true),
      pages: const <String, DVRoutePage>{
        '/': DVRoutePage(route: '/', title: 'Example', siteUrl: 'https://example.com', siteName: 'Example site', html: '<main><h1>Welcome</h1><a data-dv-module="reports" href="/reports/sales" title="Sales" aria-label="Sales">Sales</a></main>'),
        '/404': DVRoutePage(route: '/404', title: 'Not found', siteUrl: 'https://example.com', siteName: 'Example site', html: '<main><h1>Nothing here</h1></main>'),
      },
    );

/// One answer, by what a reader and a crawler can tell apart.
typedef _Answer = ({int status, Map<String, String?> headers, String body});

const List<String> _compared = <String>['content-type', 'cache-control', 'location', 'x-robots-tag', 'etag'];

late Directory _root;

DVPageData? Function(DVPageRequest)? _data;
bool? _optedOut;
List<DVSitemapSource> _sitemapEntries = <DVSitemapSource>[];

Future<DVPageData?> _resolve(DVPageRequest request) async {
  _optedOut = dvPrivacyOptOut;
  return _data?.call(request);
}

/// The deployed binary's answer: the page pipeline its serve() falls back to.
Future<_Answer> _deployed(String path, {Map<String, String> headers = const <String, String>{}}) async {
  final core.Request request = core.Request(
    method: 'GET',
    url: Uri.parse('http://example.com$path'),
    headers: core.Headers(<String, String>{'host': 'example.com', ...headers}),
    bodyStream: const Stream<List<int>>.empty(),
  );
  final core.Response response =
      await shelf_server.dvSiteFrontResponse(request, _root.path, sitemapEntries: _sitemapEntries) ??
          await shelf_server.dvServePage(request, _root.path, pageData: _resolve);
  return (
    status: response.status,
    headers: <String, String?>{for (final String name in _compared) name: response.headers.get(name)},
    body: utf8.decode(await response.body?.bytes() ?? <int>[], allowMalformed: true),
  );
}

/// `dartvel dev --release`'s answer, for the same request.
Future<_Answer> _preview(String path, {Map<String, String> headers = const <String, String>{}}) async {
  final shelf.Handler handler = dvWebServerHandler(webRoot: _root.path, pageData: _resolve, sitemapEntries: _sitemapEntries);
  final shelf.Response response = await handler(shelf.Request(
    'GET',
    Uri.parse('http://example.com$path'),
    headers: <String, String>{'host': 'example.com', ...headers},
  ));
  return (
    status: response.statusCode,
    headers: <String, String?>{for (final String name in _compared) name: response.headers[name]},
    body: utf8.decode(await response.read().expand((List<int> chunk) => chunk).toList(), allowMalformed: true),
  );
}

Future<void> _same(String path, {Map<String, String> headers = const <String, String>{}}) async {
  final _Answer deployed = await _deployed(path, headers: headers);
  dvPurgeRenderedPages();
  final _Answer preview = await _preview(path, headers: headers);
  expect(preview.status, deployed.status, reason: '$path: status');
  expect(preview.headers, deployed.headers, reason: '$path: headers');
  expect(preview.body, deployed.body, reason: '$path: body');
}

void main() {
  group('page policy', pagePolicyMain);
  group('pages', pagesMain);
}

void pagesMain() {
  setUp(() async {
    dvPurgeRenderedPages();
    DVOffSwitches.current = DVOffSwitches.none;
    _data = null;
    _optedOut = null;
    _sitemapEntries = <DVSitemapSource>[];
    _root = Directory.systemTemp.createTempSync('dv_serve_page_parity_');
    File(p.join(_root.path, 'index.html')).writeAsStringSync(dvMinifyHtml(_shell));
    File(p.join(_root.path, 'dartvel_routes.json')).writeAsStringSync(_manifest());
  });
  tearDown(() {
    _root.deleteSync(recursive: true);
    DVOffSwitches.current = DVOffSwitches.none;
    DVTenants.reset();
  });

  test('a captured page is the same page from both', () => _same('/'));

  test('a route with no captured page is the same page from both', () => _same('/about'));

  test("a path nothing serves is a 404 with the application's not-found page from both", () async {
    await _same('/no/such/page');
    expect((await _preview('/no/such/page')).body, contains('Nothing here'));
  });

  test('the sitemap with the pages written since the build is the same from both', () async {
    File(p.join(_root.path, 'sitemap.xml')).writeAsStringSync(
        '<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n  <url><loc>https://example.com/about</loc></url>\n</urlset>\n');
    _sitemapEntries = <DVSitemapSource>[() => <DVSitemapUrl>[DVSitemapUrl('/blog/posts/hello', lastModified: DateTime.utc(2026, 12, 1))]];
    await _same('/sitemap.xml');
    expect((await _preview('/sitemap.xml')).body, contains('<loc>https://example.com/blog/posts/hello</loc>'));
  });

  test('a guarded route with no sign-in page is the same 401 from both', () => _same('/members'));

  test("a page's data, and a page whose data refuses the reader, are the same from both", () async {
    _data = (DVPageRequest request) => request.params['id'] == 'hidden'
        ? const DVPageData(title: 'Hidden', visibility: .hidden)
        : DVPageData(title: 'Order ${request.params['id']}', description: 'One order');
    await _same('/orders/7');
    await _same('/orders/hidden');
  });

  test('off switches shape every page the same way from both', () async {
    DVOffSwitches.current = DVOffSwitches.parse('page-scroll-button');
    await _same('/');
    await _same('/no/such/page');
  });

  test('the shell asked for by name has the off switches applied from both', () async {
    DVOffSwitches.current = DVOffSwitches.parse('page-scroll-button');
    final _Answer preview = await _preview('/index.html');
    expect(preview.status, 200);
    expect(preview.body, DVOffSwitches.current.document(dvMinifyHtml(_shell)));
  });

  group('a module switched off at runtime', () {
    setUp(() async {
      dvModuleRegistry.resetForTesting();
      dvModuleRegistry.register(
        id: 'reports',
        mountPath: '/reports',
        config: const <String, Object?>{'deployment': 'embedded', 'version': '1.0.0'},
      );
      dvModuleRegistry.routeOwners = const <String, String>{'/reports/sales': 'reports'};
      await dvModuleRegistry.boot(DVMemoryModuleStateStore());
    });
    tearDown(() {
      dvModuleRegistry.resetForTesting();
      dvModuleRegistry.routeOwners = const <String, String>{};
    });

    test('has its pages answered as missing by both', () async {
      await dvModuleRegistry.disable('reports');
      await _same('/reports/sales');
      expect((await _preview('/reports/sales')).status, 404);
    });

    test("has its link left out of a captured page by both, and back when it is on", () async {
      expect((await _preview('/')).body, contains('href="/reports/sales"'));
      await dvModuleRegistry.disable('reports');
      await _same('/');
      expect((await _preview('/')).body, isNot(contains('/reports/sales')));
      expect((await _deployed('/')).body, isNot(contains('/reports/sales')));
      await dvModuleRegistry.enable('reports');
      await _same('/');
      expect((await _deployed('/')).body, contains('href="/reports/sales"'));
    });
  });

  test("a reader's Global Privacy Control signal is in force for the page's data on both", () async {
    _data = (DVPageRequest request) => const DVPageData(title: 'Order');
    await _deployed('/orders/1', headers: const <String, String>{'sec-gpc': '1'});
    expect(_optedOut, isTrue, reason: 'deployed');
    _optedOut = null;
    await _preview('/orders/1', headers: const <String, String>{'sec-gpc': '1'});
    expect(_optedOut, isTrue, reason: 'preview');
  });

  test("a tenant's page is canonical at the tenant's address on both", () async {
    const DVTenants().configure(siteUrl: 'https://{tenant}.example.com');
    Future<_Answer> asked(Future<_Answer> Function(String, {Map<String, String> headers}) server) =>
        server('/about', headers: const <String, String>{'host': 'acme.example.com'});
    final _Answer deployed = await asked(_deployed);
    dvPurgeRenderedPages();
    final _Answer preview = await asked(_preview);
    expect(deployed.body, contains('https://acme.example.com/about'));
    expect(preview.body, deployed.body);
  });

  test("a tenant's robots.txt names the tenant's sitemap on both", () async {
    const DVTenants().configure(siteUrl: 'https://{tenant}.example.com');
    File(p.join(_root.path, 'robots.txt')).writeAsStringSync('User-agent: *\nSitemap: https://example.com/sitemap.xml\n');
    final _Answer deployed = await _deployed('/robots.txt', headers: const <String, String>{'host': 'acme.example.com'});
    final _Answer preview = await _preview('/robots.txt', headers: const <String, String>{'host': 'acme.example.com'});
    expect(deployed.body, contains('Sitemap: https://acme.example.com/sitemap.xml'));
    expect(preview.body, deployed.body);
  });

  test('a resized image is served by both', () async {
    File(p.join(_root.path, 'assets', 'assets', 'wide.png'))
      ..createSync(recursive: true)
      ..writeAsBytesSync(img.encodePng(img.Image(width: 1000, height: 500)));
    const String path = '/_dartvel/image?src=assets%2Fassets%2Fwide.png&w=640';
    final _Answer deployed = await _deployed(path);
    final _Answer preview = await _preview(path);
    expect(deployed.status, 200);
    expect(deployed.headers['content-type'], startsWith('image/'));
    expect(preview.status, deployed.status);
    expect(preview.headers['content-type'], deployed.headers['content-type']);
  });
}

/// The deployed binary's page Content-Security-Policy, as its serve() sends
/// it on a real socket, beside `dartvel dev --release`'s for the same paths.
const String _pagePolicy = "default-src 'self'; script-src 'self' 'inline-scripts' 'wasm-unsafe-eval'";

void pagePolicyMain() {
  setUp(() async {
    dvPurgeRenderedPages();
    _root = Directory.systemTemp.createTempSync('dv_serve_page_csp_');
    File(p.join(_root.path, 'index.html')).writeAsStringSync(
        dvMinifyHtml(_shell.replaceFirst('</head>', '<script>window.boot = 1;</script></head>')));
    File(p.join(_root.path, 'dartvel_routes.json')).writeAsStringSync(_manifest());
  });
  tearDown(() => _root.deleteSync(recursive: true));

  test('the page Content-Security-Policy is the same from both, page by page', () async {
    final shelf_server.ServerHandle server = await shelf_server.serve(
      shelf_server.Router().call,
      host: '127.0.0.1',
      port: 0,
      spaRoot: _root.path,
      pageContentSecurityPolicy: _pagePolicy,
    );
    addTearDown(server.stop);
    final shelf.Handler preview = dvWebServerHandler(webRoot: _root.path, pageContentSecurityPolicy: _pagePolicy);
    final HttpClient client = HttpClient();
    addTearDown(() => client.close(force: true));
    for (final String path in <String>['/', '/about', '/no/such/page', '/index.html', '/robots.txt']) {
      dvPurgeRenderedPages();
      final HttpClientResponse deployed =
          await (await client.getUrl(Uri.parse('http://127.0.0.1:${server.port}$path'))).close();
      await deployed.drain<void>();
      dvPurgeRenderedPages();
      final shelf.Response previewed = await preview(shelf.Request('GET', Uri.parse('http://127.0.0.1$path')));
      await previewed.read().drain<void>();
      expect(previewed.headers['content-security-policy'], deployed.headers.value('content-security-policy'),
          reason: '$path: content-security-policy');
    }
  });
}
