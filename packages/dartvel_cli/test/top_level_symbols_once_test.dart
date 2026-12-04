// A file's top-level names are read once per generation, however many
// widgets or job handlers it declares.
//
// The read is a set of multi-line regular expressions over the whole file,
// and it used to run again for every @DVFunctionalWidget in that file. On a
// real application (sigmadev-dv) one 25 KB components file took 0.7-0.8 s a
// read and declared nine widgets, so `dartvel routes` spent about 6 s reading
// the same text nine times. The names depend only on the text, so reading it
// once gives the same answer.
import 'dart:io';

import 'package:dartvel_cli/src/generators/client_generator.dart';
import 'package:dartvel_cli/src/generators/job_generator.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

const String _imports = "import 'package:flutter/widgets.dart';\n"
    "import 'package:dartvel_flutter/dartvel_flutter.dart';\n";

String _widgets(int count) => <String>[
      _imports,
      'const String sharedLabel = "x";\n',
      for (int i = 0; i < count; i++)
        '@DVFunctionalWidget()\n'
            'Widget _card$i(String title) => DVText(title + sharedLabel);\n',
    ].join('\n');

/// Generates a project whose `lib/widgets.dart` is [widgets], and returns how
/// many top-level-name reads the generation did, with `widgets.g.dart`.
Future<(int, String)> _clientScans(String widgets) async {
  final Directory root =
      await Directory.systemTemp.createTemp('dartvel_symbols_once_');
  addTearDown(() => root.deleteSync(recursive: true));
  Directory(p.join(root.path, 'lib', 'pages')).createSync(recursive: true);
  Directory(p.join(root.path, 'lib', 'dartvel_client'))
      .createSync(recursive: true);
  File(p.join(root.path, 'lib', 'pages', 'index.page.dart')).writeAsStringSync(
    "$_imports@DVPage(title: 'Home')\n"
    "Widget _homePage(BuildContext context) => const DVText('hi');\n",
  );
  File(p.join(root.path, 'lib', 'widgets.dart')).writeAsStringSync(widgets);

  final int before = ClientGenerator.topLevelSymbolScans;
  await ClientGenerator.generate(
    root: root.path,
    pagesDir: 'lib/pages',
    pkgName: 'fw_app',
    buildId: 'test-build',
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
  return (
    ClientGenerator.topLevelSymbolScans - before,
    File(p.join(root.path, 'lib', 'dartvel_client', 'widgets.g.dart'))
        .readAsStringSync(),
  );
}

String _jobs(int count) => <String>[
      "import 'package:dartvel_core/dartvel.dart';\n",
      for (int i = 0; i < count; i++) ...<String>[
        '@DVJob()\nclass _Ping$i {\n  final String id;\n'
            '  const _Ping$i({required this.id});\n}\n',
        '@DVJob.handler()\n'
            'Future<void> _handlePing$i(Ping$i job) async => run(job);\n',
      ],
    ].join('\n');

Future<int> _jobScans(String source) async {
  final Directory root =
      await Directory.systemTemp.createTemp('dartvel_symbols_once_jobs_');
  addTearDown(() => root.deleteSync(recursive: true));
  Directory(p.join(root.path, 'lib', 'jobs')).createSync(recursive: true);
  File(p.join(root.path, 'lib', 'jobs', 'jobs.dart')).writeAsStringSync(source);
  final int before = JobGenerator.topLevelSymbolScans;
  await JobGenerator.generate(
    root: root.path,
    pkgName: 'job_app',
    buildId: 'test-build',
  );
  return JobGenerator.topLevelSymbolScans - before;
}

void main() {
  test('a file with five widgets is read as often as a file with one',
      () async {
    final (int one, _) = await _clientScans(_widgets(1));
    final (int five, String generated) = await _clientScans(_widgets(5));
    expect(one, greaterThan(0), reason: 'the reads are counted');
    expect(five, one);
    // Every widget still qualifies the file's own top-level names.
    for (int i = 0; i < 5; i++) {
      expect(generated, contains('class const Card$i('));
    }
    expect(RegExp(r'w0\.sharedLabel').allMatches(generated).length, 5);
  });

  test('a file with three job handlers is read as often as one with one',
      () async {
    final int one = await _jobScans(_jobs(1));
    final int three = await _jobScans(_jobs(3));
    expect(one, greaterThan(0), reason: 'the reads are counted');
    expect(three, one);
  });
}
