// `dartvel.copyright` reaches the app as generated constants, so a layout's
// footer reads its holder and address from configuration (owner, 30 Dec
// 2026) instead of a line typed into it.
import 'dart:io';

import 'package:dartvel_cli/src/generators/client_generator.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

Future<String> generatedConfig(Map<String, Object?> dv, {String siteName = 'My Shop'}) async {
  final Directory root = await Directory.systemTemp.createTemp('dartvel_copyright_test_');
  try {
    Directory(p.join(root.path, '.dart_tool')).createSync();
    Directory(p.join(root.path, 'lib', 'dartvel_client')).createSync(recursive: true);
    Directory(p.join(root.path, 'lib', 'pages')).createSync(recursive: true);
    File(p.join(root.path, 'lib', 'pages', 'index.dart')).writeAsStringSync('''
import 'package:dartvel_flutter/dartvel_flutter.dart';

@DVPage()
class IndexPage extends DartvelPage {
  const IndexPage({super.key});
}
''');
    await ClientGenerator.generate(
      root: root.path,
      pagesDir: 'lib/pages',
      pkgName: 'my_shop',
      backendHost: '127.0.0.1',
      backendPort: 3000,
      devBackendHost: 'http://localhost:3000',
      prodBackendHost: 'https://api.example.test',
      apiBasePath: '/api',
      envFiles: const <String>[],
      seoSiteName: siteName,
      seoTitle: siteName,
      seoDesc: siteName,
      seoImage: '',
      seoTwitter: '',
      defaultTransition: 'fade',
      durationMs: 200,
      curve: 'easeInOut',
      normalizeTrailing: true,
      notFoundRedirect: '',
      plugins: const <String>[],
      ota: false,
      dv: YamlMap.wrap(dv),
    );
    return File(p.join(root.path, 'lib', 'dartvel_client', 'config.g.dart')).readAsStringSync();
  } finally {
    root.deleteSync(recursive: true);
  }
}

void main() {
  test('with no block the holder is the app\'s name and the link its home page', () async {
    final String config = await generatedConfig(<String, Object?>{}, siteName: "Mma's Kitchen");
    expect(config, contains(r"static const String copyrightHolder = 'Mma\'s Kitchen';"));
    expect(config, contains("static const String copyrightUrl = '/';"));
    expect(config, contains('static const String? copyrightLabel = null;'));
  });

  test('a block sets the holder, the address and the link name', () async {
    final String config = await generatedConfig(<String, Object?>{
      'copyright': <String, Object?>{
        'holder': 'SigmaDev Digital Ltd',
        'url': 'https://dartvel.tools.sigmadev.digital',
        'label': 'SigmaDev Digital Ltd: more apps',
      },
    });
    expect(config, contains("static const String copyrightHolder = 'SigmaDev Digital Ltd';"));
    expect(config, contains("static const String copyrightUrl = 'https://dartvel.tools.sigmadev.digital';"));
    expect(config, contains("static const String? copyrightLabel = 'SigmaDev Digital Ltd: more apps';"));
  });

  test('a block it cannot honour stops the build, naming the setting', () async {
    expect(
      () => generatedConfig(<String, Object?>{
        'copyright': <String, Object?>{'url': 'javascript:alert(1)'},
      }),
      throwsA(isA<ArgumentError>().having((ArgumentError e) => e.name, 'name', 'dartvel.copyright.url')),
    );
  });
}
