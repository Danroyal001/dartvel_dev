// The one generator runs the .dv compiler first: a page written in .dv gets
// its .dart file before routes are read, so it is a page like any other.
@Timeout(Duration(minutes: 4))
library;

import 'dart:io';

import 'package:dartvel_cli/src/generators/routes_generator.dart' as routes;
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  late Directory root;
  setUp(() => root = Directory.systemTemp.createTempSync('dv_generate_'));
  tearDown(() => root.deleteSync(recursive: true));

  void write(String rel, String content) {
    File(p.join(root.path, rel))
      ..createSync(recursive: true)
      ..writeAsStringSync(content);
  }

  test('a .dv page is lowered and routed', () async {
    write('pubspec.yaml', '''
name: dv_page_probe
publish_to: none
environment:
  sdk: ^3.14.0
dartvel:
  prodBackendHost: https://example.com
''');
    write('lib/pages/about.dv', '''
import 'package:flutter/widgets.dart'

@DVPage(title: 'About')
Widget _about(BuildContext context) => const SizedBox()
''');

    await routes.generate(root_: root.path);

    final page = File(p.join(root.path, 'lib', 'pages', 'about.dart'));
    expect(page.readAsStringSync(), contains('const SizedBox();'));
    final client = Directory(p.join(root.path, 'lib', 'dartvel_client'))
        .listSync(recursive: true)
        .whereType<File>()
        .map((file) => file.readAsStringSync())
        .join('\n');
    expect(client, contains('/about'));
  });
}
