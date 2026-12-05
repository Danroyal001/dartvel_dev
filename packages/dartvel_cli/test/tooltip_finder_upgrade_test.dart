// `dartvel upgrade --project` moves an application's widget tests onto
// dartvel_flutter's tooltip finder.
//
// flutter_test 3.50's `find.byTooltip` matches only flutter/material's
// Tooltip when the tooltip adds nothing to the semantics tree. Every Dartvel
// control names itself once, by its own label, with a material_ui Tooltip
// excluded from semantics, so after the move to material_ui an app's
// `find.byTooltip('Save')` finds nothing and its tests fail for a reason that
// has nothing to do with the app (sigmadev.digital: 28 failures, 5 Dec 2026).
// `find.dvTooltip` is the same rule read off material_ui's class.
//
// The quiet failures: a test left on byTooltip, an import added twice, a file
// that does not use the finder touched anyway, and a generated client file
// reported as an import the fix left behind when the next build regenerates
// it.
import 'dart:io';

import 'package:dartvel_cli/src/commands/upgrade_command.dart';
import 'package:dartvel_cli/src/templates/project_templates.dart';
import 'package:dartvel_cli/src/upgrade/design_imports.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  late Directory root;

  setUp(() => root = Directory.systemTemp.createTempSync('dv_tooltip_'));
  tearDown(() {
    if (root.existsSync()) root.deleteSync(recursive: true);
  });

  void write(String path, String text) {
    final File file = File(p.join(root.path, path));
    file.parent.createSync(recursive: true);
    file.writeAsStringSync(text);
  }

  String read(String path) => File(p.join(root.path, path)).readAsStringSync();

  const String usesByTooltip = '''
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('save', (WidgetTester tester) async {
    expect(find.byTooltip('Save'), findsOneWidget);
    expect(find.byTooltip(RegExp('Del'), skipOffstage: false), findsNothing);
  });
}
''';

  test('a test using find.byTooltip moves to find.dvTooltip, with its import',
      () {
    write('test/save_test.dart', usesByTooltip);
    final List<String> moved = dvMoveTooltipFinders(root.path);
    expect(moved, <String>['test/save_test.dart']);
    final String text = read('test/save_test.dart');
    expect(text, isNot(contains('find.byTooltip(')));
    expect(text, contains("find.dvTooltip('Save')"));
    expect(text, contains("find.dvTooltip(RegExp('Del'), skipOffstage: false)"));
    expect(text, contains(dvTestingImport));
    // After the other imports, so the file still analyzes cleanly.
    expect(text.indexOf(dvTestingImport),
        greaterThan(text.indexOf('package:flutter_test/flutter_test.dart')));
  });

  test('integration tests move too; a second run changes nothing', () {
    write('integration_test/app_test.dart', usesByTooltip);
    expect(dvMoveTooltipFinders(root.path), <String>['integration_test/app_test.dart']);
    final String once = read('integration_test/app_test.dart');
    expect(dvMoveTooltipFinders(root.path), isEmpty);
    expect(read('integration_test/app_test.dart'), once);
    expect(dvTestingImport.allMatches(once).length, 1);
  });

  test('files without the finder, and code outside the tests, are left alone',
      () {
    write('test/plain_test.dart', "import 'package:test/test.dart';\nvoid main() {}\n");
    write('lib/finders.dart', "// find.byTooltip('x') in a comment\n");
    expect(dvMoveTooltipFinders(root.path), isEmpty);
    expect(read('lib/finders.dart'), contains('find.byTooltip'));
  });

  test('dartvel upgrade --project moves the tests of a Dartvel Flutter app',
      () async {
    write('pubspec.yaml', '''
name: shop
environment:
  sdk: ">=3.14.0 <4.0.0"
dependencies:
  flutter:
    sdk: flutter
  material_ui: ^$dvMaterialUiVersion
  dartvel_core: ^$dartvelPackageVersion
  dartvel_flutter: ^$dartvelPackageVersion
''');
    write('test/save_test.dart', usesByTooltip);
    final List<String> out = <String>[];
    final int code = await dvRunUpgrade(
      root.path,
      plan: false,
      project: true,
      out: out.add,
      resolve: (String directory, {required bool flutter}) async => null,
      designFix: (String directory) async => null,
    );
    expect(code, 0, reason: out.join('\n'));
    expect(read('test/save_test.dart'), contains("find.dvTooltip('Save')"));
    expect(out.join('\n'), contains('test/save_test.dart'));
  });

  test('the generated client is regenerated, not reported as left behind', () {
    write('lib/dartvel_client/application.g.dart',
        "import 'package:flutter/material.dart';\n");
    write('lib/pages/index.dart', "import 'package:flutter/material.dart';\n");
    expect(dvFindDesignImports(root.path).keys, <String>['lib/pages/index.dart']);
  });
}
