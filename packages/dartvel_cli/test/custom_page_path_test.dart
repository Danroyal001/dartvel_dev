import 'dart:io';

import 'package:dartvel_cli/src/generators/client_generator.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

void main() {
  test('@DVPage(path:) overrides file-based route in router generation', () async {
    final root = await Directory.systemTemp.createTemp('dartvel_custom_path_');
    try {
      Directory(p.join(root.path, 'lib', 'pages')).createSync(recursive: true);
      File(p.join(root.path, 'lib', 'pages', 'archive.dart')).writeAsStringSync('''
import 'package:flutter/widgets.dart';

@DVPage(path: '/archive.html', title: 'Archive')
@pragma('vm:entry-point')
Widget _archive(BuildContext context) => const Text('archive');
''');
      Directory(p.join(root.path, 'lib', 'dartvel_client')).createSync(recursive: true);

      await ClientGenerator.generate(
        root: root.path,
        pagesDir: 'lib/pages',
        pkgName: 'custom_path_app',
        buildId: 'test-build',
        backendHost: '127.0.0.1',
        backendPort: 8080,
        devBackendHost: 'http://127.0.0.1:8080',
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

      final router = File(p.join(root.path, 'lib', 'dartvel_client', 'router.g.dart')).readAsStringSync();
      expect(router, contains("path: '/archive.html'"));
    } finally {
      root.deleteSync(recursive: true);
    }
  });
}
