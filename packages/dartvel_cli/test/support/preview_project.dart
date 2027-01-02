// A project as `dartvel create` and `dartvel routes` leave it, for the Dartvel
// Preview interpreter tests.
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

const String previewFixturePage = '''
import 'package:flutter/widgets.dart';
import '../dartvel_client/dartvel_client.dart';

@DVPage(title: 'Dartvel', showAppBar: true, centerTitle: true)
Widget _indexPage(BuildContext context) => DVBox.list([
      const DVText('Welcome to Dartvel'),
      DVText('DARTVEL').fontSize(28).fontWeight(.w800),
    ]).padding(24).align(.center);
''';

const String previewFixtureBody = '''
Widget dvPageBody(BuildContext context) {
  return DVBox.list([
        const DVText('Welcome to Dartvel'),
        DVText('DARTVEL').fontSize(28).fontWeight(.w800),
      ]).padding(24).align(.center);
}
''';

/// Writes the page body library the generator writes for lib/pages/index.dart.
void writePreviewBody(Directory root, String body) =>
    File(p.join(root.path, 'lib/dartvel_client/pages/index_page.g.dart'))
      ..parent.createSync(recursive: true)
      ..writeAsStringSync('''
// GENERATED – do not edit. A Dartvel page body.
//
// The body of lib/pages/index.dart, in a library of its own so the router can import it
// deferred and this page's code is fetched when the page is.
import 'package:material_ui/material_ui.dart';
import 'package:dartvel_flutter/dartvel_flutter.dart' hide DV;
import 'package:flutter/widgets.dart';
import 'package:shop/dartvel_client/dartvel_client.dart';
import 'package:shop/pages/index.dart' as p0;

$body''');

Directory project({
  String page = previewFixturePage,
  String body = previewFixtureBody,
  Map<String, String> extra = const {},
}) {
  final Directory root = Directory.systemTemp.createTempSync('dv_preview_');
  void write(String path, String text) => File(p.join(root.path, path))
    ..parent.createSync(recursive: true)
    ..writeAsStringSync(text);
  write('pubspec.yaml', 'name: shop\nenvironment:\n  sdk: ">=3.14.0 <4.0.0"\n');
  write('lib/main.dart',
      "import 'dartvel_client/dartvel_client.dart';\n\nvoid main() => DV.run();\n");
  write('lib/pages/index.dart', page);
  write('lib/pages/index.loading.dart', '''
import 'package:material_ui/material_ui.dart';
import '../dartvel_client/dartvel_client.dart';

@DVFunctionalWidget()
Widget _indexPageLoading(BuildContext context) => const DVBox(DVText('Loading...'));
''');
  write('lib/backend/functions/health.get.dart', '''
import 'package:dartvel_core/dartvel.dart';

@DVBackendFunction()
String _health() => 'ok';
''');
  write('lib/dartvel_client/dartvel_client.dart',
      "export 'package:dartvel_core/dartvel.dart';\nexport 'router.g.dart';\n");
  write('lib/dartvel_client/router.g.dart',
      "import 'package:go_router/go_router.dart';\n");
  write('lib/dartvel_client/widgets.g.dart', '''
import 'package:material_ui/material_ui.dart';
import 'package:dartvel_flutter/dartvel_flutter.dart' hide DV;
import 'package:shop/dartvel_client/dartvel_client.dart';

class const IndexPageLoading({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
  return const DVBox(DVText('Loading...'));
  }
}
''');
  writePreviewBody(root, body);
  extra.forEach(write);
  addTearDown(() {
    if (root.existsSync()) root.deleteSync(recursive: true);
  });
  return root;
}
