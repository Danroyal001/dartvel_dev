// A data model is usable where there is no Flutter.
//
// The generated models used to import Flutter, so the one place that most
// obviously should say `Product.all()` -- a backend function -- could not
// import them: a server build is pure Dart. Every server sample fell back to
// the record layer and wrote the model's table, key and columns out a second
// time.
//
// So this generates the models of a project that does not depend on Flutter
// at all, compiles a program that saves and reads one through the generated
// class ahead of time, and runs it. The widget members -- Form, Table, Page,
// Admin -- are the Flutter side's, and on a server they refuse at run time.
@Timeout(Duration(minutes: 10))
library;

import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:dartvel_cli/src/generators/model_generator.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

const String _model = '''
import 'package:dartvel_core/dartvel.dart';

@DVModel(generatePublicPages: true)
class const _Product({
  required final String slug,
  required final String name,
  final int priceCents = 0,
  final bool published = true,
  @DVModel.sensitiveField() final String? supplierNote,
});
''';

void main() {
  late Directory project;
  late String packages;

  setUpAll(() async {
    final Uri cli = (await Isolate.resolvePackageUri(
      Uri.parse('package:dartvel_cli/src/generators/model_generator.dart'),
    ))!;
    packages = p.dirname(
      p.dirname(p.dirname(p.dirname(p.dirname(cli.toFilePath())))),
    );
    project = Directory.systemTemp.createTempSync('dv_pure_models_');
    void write(String relative, String content) {
      final File file = File(p.join(project.path, relative));
      file.parent.createSync(recursive: true);
      file.writeAsStringSync(content);
    }

    // No Flutter anywhere: not a dependency, not an override.
    write('pubspec.yaml', '''
name: pure_models_probe
publish_to: none
environment:
  sdk: ^3.13.0
dependencies:
  dartvel_core:
    path: ${p.join(packages, 'dartvel_core')}
''');
    write('lib/models/product.dart', _model);
    await ModelGenerator.generate(
      root: project.path,
      pkgName: 'pure_models_probe',
    );

    final ProcessResult resolved = await Process.run(
      Platform.resolvedExecutable,
      <String>['pub', 'get', '--offline'],
      workingDirectory: project.path,
    );
    if (resolved.exitCode != 0) {
      throw StateError('dart pub get failed:\n${resolved.stderr}');
    }
  });

  tearDownAll(() {
    if (project.existsSync()) project.deleteSync(recursive: true);
  });

  test('the generated models library imports nothing of Flutter', () {
    final String models = File(
      p.join(project.path, 'lib', 'dartvel_client', 'models.g.dart'),
    ).readAsStringSync();
    expect(models, isNot(contains('package:flutter/')));
    expect(models, isNot(contains('package:dartvel_flutter/')));
  });

  test('a program saving and reading a model compiles ahead of time '
      'and runs', () async {
    final Object? schema = jsonDecode(File(
      p.join(project.path, '.dart_tool', 'dartvel_schema.g.json'),
    ).readAsStringSync());
    final String create = ((schema! as Map<String, Object?>)['tables']!
            as List<Object?>)
        .cast<Map<String, Object?>>()
        .firstWhere((Map<String, Object?> t) => t['model'] == 'Product')[
            'createSql']! as String;
    File(p.join(project.path, 'bin', 'main.dart'))
      ..parent.createSync(recursive: true)
      ..writeAsStringSync('''
import 'package:dartvel_core/framework.dart';
import 'package:dartvel_core/dartvel.dart';
import 'package:pure_models_probe/dartvel_client/models.g.dart';

Future<void> main() async {
  const DVDatabase().configure(MemoryDVDatabaseAdapter());
  // The framework's side of the test: the table the build would have made.
  await const DVDatabase().execute(${jsonEncode(create)});
  registerDartvelModels();

  await Product(slug: 'yirgacheffe', name: 'Yirgacheffe', priceCents: 1700)
      .save();
  // Defaults the input declared are the constructor's defaults.
  await Product(slug: 'house', name: 'House blend').save();

  final List<Product> shelf = await Product.all();
  final Product? found = await Product.find('yirgacheffe');
  print('count=\${shelf.length}');
  print('found=\${found?.name}:\${found?.priceCents}');
  print('house=\${(await Product.find('house'))?.priceCents}');
  print('paths=\${(await Product.publicStaticPaths()).join(',')}');
  try {
    Product.Form();
    print('form=built');
  } on UnsupportedError catch (error) {
    print('form=refused \${error.message}');
  }
}
''');
    // AOT, as a server is shipped. `dart compile exe` refuses a program whose
    // packages have build hooks -- dartvel_core has one -- and names
    // `dart build cli` as what replaces it, so that is what compiles it.
    final String out = p.join(project.path, 'build', 'probe');
    final ProcessResult compiled = await Process.run(
      Platform.resolvedExecutable,
      <String>['build', 'cli', '-t', 'bin/main.dart', '-o', out],
      workingDirectory: project.path,
    );
    final String exe = p.join(out, 'bundle', 'bin', 'main');
    expect(compiled.exitCode, 0,
        reason: 'dart build cli failed:\n${compiled.stdout}\n'
            '${compiled.stderr}');

    final ProcessResult ran = await Process.run(exe, const <String>[]);
    expect(ran.exitCode, 0, reason: '${ran.stdout}\n${ran.stderr}');
    final String printed = '${ran.stdout}';
    expect(printed, contains('count=2'));
    expect(printed, contains('found=Yirgacheffe:1700'));
    expect(printed, contains('house=0'));
    expect(printed, contains('paths=house,yirgacheffe'));
    expect(printed, contains('form=refused'),
        reason: 'a widget member on the server says it is not one');
  });
}
