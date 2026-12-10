// What the generated backend does to give a route DV.Session.
//
// Every route runs inside the request's session scope, which costs a zone and
// no cookie until something touches the session; the cookie is set on the
// route's own answer type; and a form post refused by validation leaves its
// input and errors for the page it goes back to.
import 'dart:io';

import 'package:dartvel_cli/src/generators/backend_generator.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import 'generated_router.dart';

void main() {
  late Directory root;
  late String server;

  setUpAll(() async {
    root = await Directory.systemTemp.createTemp('dartvel_session_gen_');
    Directory(p.join(root.path, '.dart_tool')).createSync();
    Directory(p.join(root.path, 'lib', 'dartvel_client')).createSync(recursive: true);
    Directory(p.join(root.path, 'lib', 'backend', 'functions')).createSync(recursive: true);
    Directory(p.join(root.path, 'lib', 'pages')).createSync();
    const String client = "import '../../dartvel_client/dartvel_client.dart';\n";
    File(p.join(root.path, 'lib/backend/functions/plain.post.dart')).writeAsStringSync(
        "$client@DVBackendFunction()\nFuture<String> _plain(String name) async => name;\n");
    File(p.join(root.path, 'lib/backend/functions/signup.post.dart')).writeAsStringSync(
        "$client@DVBackendFunction(rules: {'email': [DVRule.required, DVRule.email]})\n"
        'Future<String> _signup(String email) async => email;\n');
    await BackendGenerator.generate(
      root: root.path,
      backendDir: 'lib/backend',
      pkgName: 'session_app',
      buildId: 'b',
      backendHost: '127.0.0.1',
      backendPort: 3000,
      apiBasePath: '/api',
    );
    server = File(p.join(root.path, '.dart_tool/dartvel_backend_routes.g.dart')).readAsStringSync();
  });
  tearDownAll(() => root.deleteSync(recursive: true));

  test('every route runs inside the request session, and the cookie goes on its own answer type', () {
    for (final String path in <String>['/plain', '/signup']) {
      final String route = dvRouteSource(server, path);
      expect(route, contains('core.dvWithRequestSession(req, onCookie: _dvSetSessionCookie,'), reason: path);
    }
    expect(server, contains('void _dvSetSessionCookie(Object? result, String cookie)'));
    expect(server, contains("result.headers.append('set-cookie', cookie)"));
  });

  test('a refused form post flashes its input and errors, a JSON one does not', () {
    final String route = dvRouteSource(server, '/signup');
    expect(route, contains('core.dvFlashRefusedForm(refusal'));
    expect(route, contains("'x-www-form-urlencoded'"));
    expect(route, contains("'multipart/form-data'"));
  });
}
