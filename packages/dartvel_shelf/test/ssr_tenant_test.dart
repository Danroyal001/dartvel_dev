// The server-rendered page belongs to the tenant that asked for it.
//
// Nothing on this path had ever resolved a tenant. The page data resolver
// queries models, tenant-scoped models included, and it ran under whatever
// the process-wide tenant happened to be -- the default one on a fresh
// server, or the last tenant some other code had set. So a customer on their
// own subdomain got the default tenant's rows rendered into the title, the
// description, the structured data and the crawler-visible text, on the one
// path that a search engine then indexes.
import 'dart:convert';
import 'dart:io';

import 'package:dartvel_core/dartvel.dart'
    show DVPageData, DVPageDataResolver, DVPageRequest, DVTenants;
import 'package:dartvel_core/http.dart';
import 'package:dartvel_shelf/src/ssr_helper.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

const String _shell =
    '<!DOCTYPE html>\n<html><head><title>Shell</title></head><body></body></html>';

Directory _site({String pageDataMode = 'await'}) {
  final Directory root = Directory.systemTemp.createTempSync('dartvel_tenant_');
  addTearDown(() => root.deleteSync(recursive: true));
  File(p.join(root.path, 'index.html')).writeAsStringSync(_shell);
  File(p.join(root.path, 'dartvel_routes.json')).writeAsStringSync(
    jsonEncode(<String, Object?>{
      'siteUrl': 'https://example.com',
      'site': <String, Object?>{'name': 'Example'},
      'server': <String, Object?>{'pageDataMode': pageDataMode},
      'routes': <String, Object?>{
        '/orders': <String, Object?>{'title': 'Orders'},
      },
    }),
  );
  return root;
}

Future<String> _get(
  String host,
  String site, {
  required DVPageDataResolver pageData,
}) async {
  final Response response = await handleSsrFallback(
    Request(
      method: 'GET',
      url: Uri.parse('http://$host/orders'),
      headers: Headers(),
      bodyStream: const Stream<List<int>>.empty(),
    ),
    site,
    pageData: pageData,
  );
  return utf8.decode(<int>[
    for (final List<int> chunk in await response.body!.stream.toList()) ...chunk,
  ]);
}

void main() {
  tearDown(DVTenants.reset);
  _tenantAddress();

  test('the page data resolver runs as the tenant the host names', () async {
    final Directory site = _site();
    String? asked;

    await _get(
      'acme.example.com',
      site.path,
      pageData: (DVPageRequest request) async {
        asked = const DVTenants().currentTenant;
        return const DVPageData(title: 'Orders');
      },
    );

    expect(asked, 'acme');
  });

  test('a page kept for one tenant is not served to another', () async {
    // End to end, with the mode that keeps pages: the first tenant to ask
    // used to fill the entry for the path, and the next tenant was handed
    // that page.
    final Directory site = _site(pageDataMode: 'cache');

    Future<String> serve(String host) => _get(
          host,
          site.path,
          pageData: (DVPageRequest request) async =>
              DVPageData(title: 'Orders for ${const DVTenants().currentTenant}'),
        );

    expect(await serve('acme.example.com'), contains('Orders for acme'));
    expect(await serve('globex.example.com'), contains('Orders for globex'));
  });

  test('the tenant does not outlive the request', () async {
    await _get(
      'acme.example.com',
      _site().path,
      pageData: (DVPageRequest request) async => const DVPageData(title: 'Orders'),
    );

    expect(const DVTenants().currentTenant, DVTenants.defaultTenant);
  });
}

// A tenant's page names the tenant's own address as its canonical link
// (dartvel.tenancy.siteUrl), and its sitemap lists its own addresses, not the
// bare site's (hotel-dv, H23).
void _tenantAddress() {
  test("a tenant's page is canonical at the tenant's address", () async {
    const DVTenants().configure(siteUrl: 'https://{tenant}.example.com');

    final String html = await _get('acme.example.com', _site().path,
        pageData: (DVPageRequest request) async =>
            const DVPageData(title: 'Orders'));
    final String site = await _get('example.com', _site().path,
        pageData: (DVPageRequest request) async =>
            const DVPageData(title: 'Orders'));

    expect(html, contains('href="https://acme.example.com/orders"'));
    expect(html, isNot(contains('href="https://example.com/orders"')));
    expect(site, contains('href="https://example.com/orders"'));
  });

  test("a tenant's sitemap and robots.txt name the tenant's address",
      () async {
    const DVTenants().configure(siteUrl: 'https://{tenant}.example.com');
    final Directory root = _site();
    File(p.join(root.path, 'sitemap.xml')).writeAsStringSync(
        '<?xml version="1.0" encoding="UTF-8"?><urlset><url>'
        '<loc>https://example.com/orders</loc></url></urlset>');
    File(p.join(root.path, 'robots.txt')).writeAsStringSync(
        'User-agent: *\nAllow: /\n\nSitemap: https://example.com/sitemap.xml\n');

    Future<String?> file(String host, String path) async {
      final Response? response = await dvHostSiteFile(
          Request(
            method: 'GET',
            url: Uri.parse('http://$host$path'),
            headers: Headers(),
            bodyStream: const Stream<List<int>>.empty(),
          ),
          root.path);
      if (response == null) return null;
      return utf8.decode(<int>[
        for (final List<int> chunk in await response.body!.stream.toList())
          ...chunk,
      ]);
    }

    expect(await file('acme.example.com', '/sitemap.xml'),
        contains('<loc>https://acme.example.com/orders</loc>'));
    expect(await file('acme.example.com', '/robots.txt'),
        contains('Sitemap: https://acme.example.com/sitemap.xml'));
    expect(await file('example.com', '/sitemap.xml'), isNull,
        reason: 'the site itself is served the file as it was built');
  });
}
