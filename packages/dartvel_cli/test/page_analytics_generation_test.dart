// `@DVPage(analytics: ...)` reaches the page shell, so the page's own answer
// wins over dartvel.analytics.interactions. A page that says "count nothing
// here" and is counted anyway is the silent kind of wrong.
import 'dart:io';

import 'package:dartvel_cli/src/generators/client_generator.dart';
import 'package:dartvel_cli/src/graph/module_mounts.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

Future<String> routerFor(String annotation) async {
  final Directory root = Directory.systemTemp.createTempSync('dartvel_analytics_');
  addTearDown(() => root.deleteSync(recursive: true));
  Directory(p.join(root.path, 'lib', 'dartvel_client'))
      .createSync(recursive: true);
  File(p.join(root.path, 'lib', 'pages', 'index.page.dart'))
    ..createSync(recursive: true)
    ..writeAsStringSync('''
import 'package:flutter/widgets.dart';
import 'package:dartvel_flutter/dartvel_flutter.dart';

$annotation
Widget _homePage(BuildContext context) => const DVText('hi');
''');
  File(p.join(root.path, 'pubspec.yaml')).writeAsStringSync('name: shopfront\n');

  await ClientGenerator.generate(
    root: root.path,
    pagesDir: 'lib/pages',
    pkgName: 'shopfront',
    buildId: 'b',
    modules: dvDiscoverModuleMounts(root.path),
    backendHost: '127.0.0.1',
    backendPort: 3000,
    devBackendHost: 'http://localhost:3000',
    prodBackendHost: 'https://example.com',
    apiBasePath: '/api',
    envFiles: const <String>[],
    seoSiteName: 'app',
    seoTitle: 'app',
    seoDesc: 'app',
    seoImage: '',
    seoTwitter: '',
    defaultTransition: 'none',
    durationMs: 200,
    curve: 'linear',
    normalizeTrailing: true,
    notFoundRedirect: '/',
    plugins: const <String>[],
    ota: false,
    dv: YamlMap(),
  );

  // Wherever the page's spec is written, it is written into the client.
  final StringBuffer client = StringBuffer();
  for (final FileSystemEntity file
      in Directory(p.join(root.path, 'lib')).listSync(recursive: true)) {
    if (file is File && file.path.endsWith('.g.dart')) {
      client.writeln(file.readAsStringSync());
    }
  }
  return client.toString();
}

void main() {
  test('a page that turns analytics off says so in its shell', () async {
    final String client = await routerFor(
        "@DVPage(title: 'Account', analytics: DVPageAnalytics.off)");
    expect(client, contains('analytics: DVPageAnalytics.off'));
  });

  test('a page that turns clicks off keeps the rest', () async {
    final String client = await routerFor(
        "@DVPage(title: 'Pay', analytics: const DVPageAnalytics(clicks: false))");
    expect(client, contains('analytics: DVPageAnalytics(clicks: false)'));
  });

  test('a page that says nothing writes nothing', () async {
    final String client = await routerFor("@DVPage(title: 'Home')");
    expect(client, isNot(contains('analytics: DVPageAnalytics')));
  });
}
