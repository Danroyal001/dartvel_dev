// The typed routes, without Flutter, for the server.
//
// DVRoutes lived only in router.g.dart, which imports Flutter, so a page's
// data function (compiled into the server) could not name a route: a
// redirect to "/start" had to be a string, which drifts when the page moves.
// routes.g.dart holds DVRoutes with nothing but dartvel_core, and the server
// barrel exports it.
import 'dart:io';

import 'package:dartvel_cli/src/generators/client_generator.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

Future<Directory> _generate(
  Map<String, String> pages, {
  Object? auth,
  String? config,
}) async {
  final Directory root =
      await Directory.systemTemp.createTemp('dartvel_server_routes_');
  addTearDown(() => root.deleteSync(recursive: true));
  Directory(p.join(root.path, 'lib', 'dartvel_client')).createSync(recursive: true);
  pages.forEach((String name, String source) {
    File(p.join(root.path, 'lib', 'pages', name))
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(source);
  });
  await ClientGenerator.generate(
    root: root.path,
    pagesDir: 'lib/pages',
    pkgName: 'bank_app',
    buildId: 'test-build',
    backendHost: '127.0.0.1',
    backendPort: 3000,
    devBackendHost: 'http://localhost:3000',
    prodBackendHost: 'https://api.example.test',
    apiBasePath: '/api',
    envFiles: const <String>[],
    seoSiteName: 'Bank',
    seoTitle: 'Bank',
    seoDesc: 'Bank',
    seoImage: '',
    seoTwitter: '',
    defaultTransition: 'fade',
    durationMs: 200,
    curve: 'easeInOut',
    normalizeTrailing: true,
    notFoundRedirect: '',
    plugins: const <String>[],
    ota: false,
    dv: loadYaml(config ?? (auth == null ? '{}' : 'auth:\n  pages: $auth\n')) as YamlMap,
  );
  return root;
}

void main() {
  test('DVRoutes is also in a file with no Flutter, for the server',
      () async {
    final Directory root = await _generate(<String, String>{
      'start.dart': "@DVPage()\nWidget _startPage(BuildContext context) => const SizedBox();\n",
      'tv/[token].dart': "@DVPage()\nWidget _tvPage(BuildContext context) => const SizedBox();\n",
    });
    final String routes =
        File(p.join(root.path, 'lib', 'dartvel_client', 'routes.g.dart')).readAsStringSync();
    final String router =
        File(p.join(root.path, 'lib', 'dartvel_client', 'router.g.dart')).readAsStringSync();

    expect(routes, contains('class DVRoutes {'));
    expect(routes, contains("static const start = DVRouteTarget('/start');"));
    expect(routes, contains('({required String token}) => DVRouteTarget(\'/tv/\$token\');'));
    expect(routes, isNot(contains('package:flutter')));
    expect(routes, isNot(contains('dartvel_flutter')));
    expect(router, contains("static const start = DVRouteTarget('/start');"),
        reason: 'the app keeps its own DVRoutes');
  });
}
