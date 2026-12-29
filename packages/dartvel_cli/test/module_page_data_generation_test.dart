// A mounted module's request-time page data: a module that has
// lib/backend/page_data/index.dart answers its own pages' server-rendered
// documents in the parent, under the parent's mount. Without this a module's
// list page (a blog's posts, an album's photos) went out with the text the
// build captured -- an empty list -- whatever its data said.
import 'dart:io';

import 'package:dartvel_cli/src/generators/backend_generator.dart';
import 'package:dartvel_cli/src/generators/model_generator.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

Future<Directory> _project({required String moduleHooks, String? appHooks}) async {
  final Directory root = await Directory.systemTemp.createTemp('dartvel_module_page_data_');
  Directory(p.join(root.path, '.dart_tool')).createSync();
  Directory(p.join(root.path, 'lib', 'dartvel_client')).createSync(recursive: true);
  Directory(p.join(root.path, 'lib', 'backend', 'functions')).createSync(recursive: true);
  File(p.join(root.path, 'pubspec.yaml')).writeAsStringSync('''
name: shop
dartvel:
  modules:
    blog:
      source: { path: modules/blog }
      mount: /journal
      deployment: embedded
      data: schema-isolated
''');
  if (appHooks != null) {
    File(p.join(root.path, 'lib', 'backend', 'page_data', 'index.dart'))
      ..createSync(recursive: true)
      ..writeAsStringSync(appHooks);
  }
  final Directory module = Directory(p.join(root.path, 'modules', 'blog'))..createSync(recursive: true);
  File(p.join(module.path, 'pubspec.yaml')).writeAsStringSync('''
name: shop_blog
dartvel:
  module:
    id: blog
''');
  Directory(p.join(module.path, 'lib', 'dartvel_client')).createSync(recursive: true);
  File(p.join(module.path, 'lib', 'backend', 'page_data', 'index.dart'))
    ..createSync(recursive: true)
    ..writeAsStringSync(moduleHooks);
  return root;
}

Future<String> _routes(Directory root) async {
  await ModelGenerator.generate(root: p.join(root.path, 'modules', 'blog'), pkgName: 'shop_blog', buildId: 'b');
  await ModelGenerator.generate(root: root.path, pkgName: 'shop', buildId: 'b');
  await BackendGenerator.generate(
    root: root.path,
    backendDir: 'lib/backend',
    pkgName: 'shop',
    buildId: 'b',
    backendHost: '127.0.0.1',
    backendPort: 3000,
    apiBasePath: '/api',
  );
  return File(p.join(root.path, '.dart_tool', 'dartvel_backend_routes.g.dart')).readAsStringSync();
}

const String _hooks = '''
import 'package:dartvel_core/dartvel.dart';

final dartvelRoutePageData = <String, DVPageDataResolver>{
  '/': (request) => DVPageData(title: 'Posts'),
};
''';

void main() {
  test("a mounted module's page_data resolvers answer under its mount", () async {
    final Directory root = await _project(moduleHooks: _hooks);
    try {
      final String routes = await _routes(root);
      final RegExpMatch? imported = RegExp(
        r"import 'package:shop_blog/backend/page_data/index\.dart' as (\w+);",
      ).firstMatch(routes);
      expect(imported, isNotNull, reason: routes);
      final String alias = imported!.group(1)!;
      expect(routes, contains("core.dvMountedPageData('blog', '/journal', $alias.dartvelRoutePageData)"));
      expect(routes, contains('core.dvRoutePageResolver('));
    } finally {
      root.deleteSync(recursive: true);
    }
  });

  test("the application's own resolvers and the module's are one map, the application's first", () async {
    final Directory root = await _project(moduleHooks: _hooks, appHooks: _hooks);
    try {
      final String routes = await _routes(root);
      final int app = routes.indexOf('...app_page_data.dartvelRoutePageData');
      final int module = routes.indexOf("core.dvMountedPageData('blog', '/journal'");
      expect(app, isNot(-1), reason: routes);
      expect(module, isNot(-1), reason: routes);
      // A spread later in a map literal wins, so the application's own comes
      // last: a page it wrote at the same address is the one it meant.
      expect(module, lessThan(app));
    } finally {
      root.deleteSync(recursive: true);
    }
  });

  test("a module's page_data that imports Flutter is refused", () async {
    final Directory root = await _project(moduleHooks: '''
import 'package:flutter/widgets.dart';
import 'package:dartvel_core/dartvel.dart';

final dartvelRoutePageData = <String, DVPageDataResolver>{};
''');
    try {
      await expectLater(_routes(root), throwsA(isA<StateError>().having((e) => e.message, 'message', contains('DV-PAGE-010'))));
    } finally {
      root.deleteSync(recursive: true);
    }
  });

  test("a page_data that exports dartvelSitemapEntries puts them in /sitemap.xml, a module's under its mount", () async {
    const String withSitemap = '''
import 'package:dartvel_core/dartvel.dart';

final dartvelRoutePageData = <String, DVPageDataResolver>{};

Future<List<DVSitemapUrl>> dartvelSitemapEntries() async => <DVSitemapUrl>[const DVSitemapUrl('/posts/a')];
''';
    final Directory root = await _project(moduleHooks: withSitemap, appHooks: withSitemap);
    try {
      final String routes = await _routes(root);
      final String alias = RegExp(r"import 'package:shop_blog/backend/page_data/index\.dart' as (\w+);").firstMatch(routes)!.group(1)!;
      expect(routes, contains("core.dvMountedSitemap('blog', '/journal', $alias.dartvelSitemapEntries)"));
      expect(routes, contains('app_page_data.dartvelSitemapEntries'));
      expect(routes, contains('sitemapEntries: dartvelSitemapEntries'));
    } finally {
      root.deleteSync(recursive: true);
    }
  });

  test("a page_data without dartvelSitemapEntries adds nothing to the sitemap", () async {
    final Directory root = await _project(moduleHooks: _hooks);
    try {
      final String routes = await _routes(root);
      expect(routes, isNot(contains('.dartvelSitemapEntries')));
      expect(routes, contains('sitemapEntries: dartvelSitemapEntries'));
      expect(routes, contains('final List<core.DVSitemapSource> dartvelSitemapEntries = <core.DVSitemapSource>[];'));
    } finally {
      root.deleteSync(recursive: true);
    }
  });
}
