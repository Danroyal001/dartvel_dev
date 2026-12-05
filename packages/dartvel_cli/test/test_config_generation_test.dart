// A widget test can show any generated page on Flutter 3.50.
//
// Every generated page is a deferred library. Under Flutter 3.50's test
// binding a deferred load finishes in real time, and a widget test runs in
// fake time: a page a test pumps without loading it first sits on its loading
// state, and the zero-length timer behind its load is still pending when the
// test ends ("A Timer is still pending even after the widget tree was
// disposed"). On 3.47 the same test passed. sigmadev.digital's cart test,
// 5 Dec 2026.
//
// So the generated client lists every page's loader, and `dartvel routes`
// writes test/flutter_test_config.dart -- which flutter test runs around every
// test file -- to load them all in real time first. An application's own
// flutter_test_config.dart is never overwritten.
import 'dart:io';

import 'package:dartvel_cli/src/generators/client_generator.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

const String _page = '''
import 'package:material_ui/material_ui.dart';
import '../dartvel_client/dartvel_client.dart';

@DVPage()
Widget _cart(BuildContext context) => const Text('Cart');
''';

Future<void> _generate(Directory root) => ClientGenerator.generate(
      root: root.path,
      pagesDir: 'lib/pages',
      pkgName: 'shop',
      buildId: 'test-build',
      backendHost: '127.0.0.1',
      backendPort: 3000,
      devBackendHost: 'http://localhost:3000',
      prodBackendHost: 'https://api.example.test',
      apiBasePath: '/api',
      envFiles: const <String>[],
      seoSiteName: 'Shop',
      seoTitle: 'Shop',
      seoDesc: 'Shop',
      seoImage: '',
      seoTwitter: '',
      defaultTransition: 'fade',
      durationMs: 200,
      curve: 'easeInOut',
      normalizeTrailing: true,
      notFoundRedirect: '',
      plugins: const <String>[],
      ota: false,
      dv: loadYaml('{}') as YamlMap,
    );

void main() {
  late Directory root;

  setUp(() {
    root = Directory.systemTemp.createTempSync('dv_test_config_');
    Directory(p.join(root.path, 'lib', 'dartvel_client')).createSync(recursive: true);
    File(p.join(root.path, 'lib', 'pages', 'cart.dart'))
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(_page);
  });
  tearDown(() => root.deleteSync(recursive: true));

  File config() => File(p.join(root.path, 'test', 'flutter_test_config.dart'));

  test('the client lists every page loader, and the test config loads them',
      () async {
    Directory(p.join(root.path, 'test')).createSync();
    await _generate(root);
    final String router =
        File(p.join(root.path, 'lib', 'dartvel_client', 'router.g.dart'))
            .readAsStringSync();
    expect(router, contains('const List<Future<void> Function()> dartvelDeferredPageLoaders'));
    expect(router, contains('CartGeneratedPage.loadLibrary,'));
    final String text = config().readAsStringSync();
    expect(text, contains('Future<void> testExecutable('));
    expect(text, contains("import 'package:shop/dartvel_client/dartvel_client.dart';"));
    expect(text, contains('await dvLoadDeferredPages(dartvelDeferredPageLoaders);'));
    expect(text.indexOf('dvLoadDeferredPages'), lessThan(text.indexOf('await testMain()')));
  });

  test("an application's own flutter_test_config.dart is left as it is",
      () async {
    config()
      ..parent.createSync(recursive: true)
      ..writeAsStringSync('// mine\n');
    await _generate(root);
    expect(config().readAsStringSync(), '// mine\n');
  });

  test('a project with no test folder gets none', () async {
    await _generate(root);
    expect(config().existsSync(), isFalse);
  });
}
