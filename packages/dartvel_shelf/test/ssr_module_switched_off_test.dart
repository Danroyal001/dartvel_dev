// A module switched off at runtime keeps its routes in the build, and its
// pages answer as paths nobody serves: 404, with the application's own
// not-found page, until it is switched on again. A page kept from before the
// switch is not served from the cache either.
import 'dart:convert';
import 'dart:io';

import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_core/framework.dart';
import 'package:dartvel_shelf/src/ssr_helper.dart';
import 'package:test/test.dart';

final Uri _origin = Uri.parse('http://127.0.0.1:8740');

Directory _site() {
  final Directory root = Directory.systemTemp.createTempSync('dv-ssr-module-off-');
  File('${root.path}/index.html').writeAsStringSync(
      '<!DOCTYPE html><html><head><meta charset="UTF-8"><title>App</title></head><body></body></html>');
  File('${root.path}/dartvel_routes.json').writeAsStringSync(jsonEncode(<String, Object?>{
    'siteUrl': 'https://example.com',
    'routes': <String, Object?>{
      '/': <String, Object?>{'title': 'Home', 'text': <String>['Welcome']},
      '/404': <String, Object?>{'title': 'Not found', 'text': <String>['Nothing here']},
      '/reports/sales': <String, Object?>{'title': 'Sales report', 'text': <String>['Sales this month']},
      '/dashboard': <String, Object?>{
        'title': 'Dashboard',
        'page': <String, Object?>{
          'route': '/dashboard',
          'title': 'Dashboard',
          'html': '<nav><a href="/">Home</a><a data-dv-module="reports" href="/reports/sales" title="Sales" aria-label="Sales">Sales</a></nav>'
              '<main><h1>Dashboard</h1><div data-dv-module="reports"><p>Sales this week</p></div><p>Our own words</p></main>',
        },
      },
    },
  }));
  return root;
}

Request _visitor(String path) => Request(
      method: 'GET',
      url: _origin.replace(path: path),
      headers: Headers(<String, String>{'host': 'example.com', 'accept': 'text/html'}),
      bodyStream: const Stream<List<int>>.empty(),
    );

void main() {
  late Directory root;
  setUp(() async {
    dvPurgeRenderedPages();
    dvModuleRegistry.resetForTesting();
    dvModuleRegistry.register(
      id: 'reports',
      mountPath: '/reports',
      config: const <String, Object?>{'deployment': 'embedded', 'version': '1.0.0'},
    );
    dvModuleRegistry.routeOwners = const <String, String>{'/reports/sales': 'reports'};
    await dvModuleRegistry.boot(DVMemoryModuleStateStore());
    root = _site();
  });
  tearDown(() {
    root.deleteSync(recursive: true);
    dvModuleRegistry.resetForTesting();
    dvModuleRegistry.routeOwners = const <String, String>{};
  });

  test("a switched-off module's page is a 404 with the not-found page", () async {
    final Response on = await handleSsrFallback(_visitor('/reports/sales'), root.path);
    expect(on.status, 200);
    expect(await on.body!.text(), contains('Sales this month'));

    await dvModuleRegistry.disable('reports');
    final Response off = await handleSsrFallback(_visitor('/reports/sales'), root.path);
    expect(off.status, 404);
    final String body = await off.body!.text();
    expect(body, isNot(contains('Sales this month')));
    expect(body, contains('Nothing here'));
  });

  test('switching it back on serves the page again', () async {
    await dvModuleRegistry.disable('reports');
    expect((await handleSsrFallback(_visitor('/reports/sales'), root.path)).status, 404);
    await dvModuleRegistry.enable('reports');
    expect((await handleSsrFallback(_visitor('/reports/sales'), root.path)).status, 200);
  });

  test("the application's own pages are untouched", () async {
    await dvModuleRegistry.disable('reports');
    expect((await handleSsrFallback(_visitor('/'), root.path)).status, 200);
  });

  group("what the module contributed to a captured page", () {
    test("is left out while it is off, from the kept page too, and back when it is on", () async {
      Future<String> page() async => (await dvServePage(_visitor('/dashboard'), root.path)).body!.text();
      final String on = await page();
      expect(on, contains('href="/reports/sales"'));
      expect(on, contains('Sales this week'));
      // Kept: the same page again.
      expect(await page(), on);

      await dvModuleRegistry.disable('reports');
      final String off = await page();
      expect(off, isNot(contains('/reports/sales')));
      expect(off, isNot(contains('Sales')));
      expect(off, contains('Our own words'));
      expect(off, contains('href="/"'));

      await dvModuleRegistry.enable('reports');
      final String back = await page();
      expect(back, contains('href="/reports/sales"'));
      expect(back, contains('Sales this week'));
    });
  });
}
