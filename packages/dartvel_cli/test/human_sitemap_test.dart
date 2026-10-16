import 'package:dartvel_cli/src/graph/module_mounts.dart';
// A sitemap is a list of URLs handed to strangers.
//
// NEW_SPEC.md says "Sensitive, private, and authenticated routes are excluded
// by default". They were not: the sitemap was built by scraping every
// `path:` literal out of the generated router with a regular expression,
// which cannot see the `redirect:` guard block sitting three lines below the
// path it just matched. So /admin, /billing and every route behind a folder
// guard were published to crawlers.
//
// The guard is still enforced when somebody follows the link, so this is
// disclosure rather than access -- but the URL of an internal tool is worth
// having, and a sitemap is the one file written specifically to be read by
// people who were not invited.
import 'dart:io';

import 'package:dartvel_cli/src/build/static_seo.dart';
import 'package:dartvel_cli/src/generators/client_generator.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

Future<String> _routerFor(Directory root) async {
  await ClientGenerator.generate(
    root: root.path,
    pagesDir: 'lib/pages',
    pkgName: 'sitemap_app',
    buildId: 'test-build',
    backendHost: '127.0.0.1',
    backendPort: 3000,
    devBackendHost: 'http://localhost:3000',
    prodBackendHost: 'https://api.example.test',
    apiBasePath: '/api',
    envFiles: const <String>[],
    seoSiteName: 'Sitemap App',
    seoTitle: 'Sitemap App',
    seoDesc: 'Sitemap App',
    seoImage: '',
    seoTwitter: '',
    defaultTransition: 'fade',
    durationMs: 200,
    curve: 'easeInOut',
    normalizeTrailing: true,
    notFoundRedirect: '',
    plugins: const <String>[],
    ota: false,
    modules: dvDiscoverModuleMounts(root.path),
    dv: YamlMap.wrap(<String, Object?>{}),
  );
  return File(p.join(root.path, 'lib', 'dartvel_client', 'router.g.dart'))
      .readAsStringSync();
}

void main() {
  inheritedModuleGuardTest();
  test(
    'default sitemap is a generated page; an application page wins',
    () async {
      final root = Directory.systemTemp.createTempSync('human_sitemap_');
      try {
        final pages = Directory(p.join(root.path, 'lib/pages'))
          ..createSync(recursive: true);
        Directory(p.join(root.path, 'lib/dartvel_client'))
            .createSync(recursive: true);
        File(p.join(pages.path, 'about.dart')).writeAsStringSync('''
@DVPage(title: 'About us', description: 'Our story')
Widget _About(BuildContext context) => DVText('Hello');
''');
        var router = await _routerFor(root);
        expect(router, contains("path: '/sitemap'"));
        expect(router, contains('static const sitemap = DVRouteTarget'));
        final generated = File(
          p.join(
            root.path,
            'lib/dartvel_client/framework_sitemap.g.dart',
          ),
        );
        expect(generated.existsSync(), isTrue);
        expect(generated.readAsStringSync(), contains('About us'));
        expect(generated.readAsStringSync(), contains('Our story'));
        File(p.join(pages.path, 'sitemap.dart')).writeAsStringSync('''
@DVPage(title: 'Our sitemap')
Widget _Sitemap(BuildContext context) => DVText('Custom');
''');
        router = await _routerFor(root);
        expect(
          RegExp("path: '/sitemap'").allMatches(router).length,
          2,
        ); // route and manifest
        expect(generated.existsSync(), isFalse);
      } finally {
        root.deleteSync(recursive: true);
      }
    },
  );
}

void inheritedModuleGuardTest() {
  test('an inherited application guard also hides mounted module pages', () async {
    final root = Directory.systemTemp.createTempSync('sitemap_module_guard_');
    try {
      Directory('${root.path}/lib/pages').createSync(recursive: true);
      Directory('${root.path}/lib/dartvel_client').createSync(recursive: true);
      File('${root.path}/lib/pages/_guard.dart').writeAsStringSync(
        'Future<String?> guard(Object? context, Object? state) async => null;',
      );
      File('${root.path}/pubspec.yaml').writeAsStringSync('''
name: sitemap_app
dartvel:
  modules:
    store:
      source: {path: modules/store}
      mount: /store
''');
      Directory('${root.path}/modules/store/lib/pages')
          .createSync(recursive: true);
      File('${root.path}/modules/store/pubspec.yaml').writeAsStringSync('''
name: store
dartvel:
  module: {id: store}
''');
      File('${root.path}/modules/store/lib/pages/index.dart').writeAsStringSync(
        "@DVPage(title: 'Internal')\nWidget _Index(BuildContext context) => DVText('Internal');",
      );
      final router = await _routerFor(root);
      expect(router, contains("path: '/store'"));
      expect(dvGuardedRoutes(router), contains('/store'));
      final body = File(
        '${root.path}/lib/dartvel_client/framework_sitemap.g.dart',
      ).readAsStringSync();
      expect(body, isNot(contains('DVRouteTarget("/store")')));
    } finally {
      root.deleteSync(recursive: true);
    }
  });
}
