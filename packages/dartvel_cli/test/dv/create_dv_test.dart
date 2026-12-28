// `dartvel create --dv`: the files a developer edits are .dv, and each one
// lowers back to exactly the Dart the ordinary scaffold writes.
import 'dart:io';

import 'package:dartvel_cli/dartvel_impl.dart' show dartvelCommandRunner;
import 'package:dartvel_cli/src/commands/init_command.dart';
import 'package:dartvel_cli/src/dv/lowering.dart';
import 'package:dartvel_cli/src/templates/project_templates.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  test('create takes --dv', () {
    final create = dartvelCommandRunner().commands['create']!;
    expect(create.argParser.options.keys, contains('dv'));
  });

  test(
    'the scaffold files become .dv files that lower to the same Dart',
    () async {
      final root = Directory.systemTemp.createTempSync('dv_create_');
      addTearDown(() => root.deleteSync(recursive: true));
      File(p.join(root.path, 'pubspec.yaml')).writeAsStringSync(
        "name: dv_create\nenvironment:\n  sdk: '>=3.14.0 <4.0.0'\n",
      );
      final templates = {
        'lib/pages/index.dart': ProjectTemplates.indexPageTemplate,
        'lib/pages/index.loading.dart': ProjectTemplates.loadingTemplate(
          'IndexPageLoading',
        ),
        'lib/pages/index.error.dart': ProjectTemplates.errorTemplate(
          'IndexPageError',
        ),
        'lib/backend/functions/health.get.dart':
            ProjectTemplates.healthFunctionTemplate,
        'lib/backend/functions/contact.dart':
            ProjectTemplates.contactFormTemplate,
        'lib/main.dart': ProjectTemplates.mainTemplate,
      };
      templates.forEach((path, text) {
        File(p.join(root.path, path))
          ..parent.createSync(recursive: true)
          ..writeAsStringSync(text);
      });

      final converted = await dvConvertScaffold(root.path);

      expect(converted, hasLength(templates.length));
      templates.forEach((path, text) {
        final dvPath = p.setExtension(p.join(root.path, path), '.dv');
        final dv = File(dvPath).readAsStringSync();
        expect(dv, isNot(contains(';\n')), reason: '$path keeps a semicolon');
        expect(
          File(p.join(root.path, path)).readAsStringSync(),
          '${dvHeader(dvPath)}$text',
          reason: '$path does not lower to the scaffold Dart',
        );
      });
    },
  );
}
