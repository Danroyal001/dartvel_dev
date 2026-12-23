// A generated model's constructor asks for what the model file asks for.
//
// The generator used to write `required` before every field, so a field the
// model declared optional (nullable) or gave a default had to be passed on
// every construction anyway, and the declared defaults were used only when a
// stored row lacked the column. An application ended up writing builders to
// fill in what its own model file already said.
import 'dart:io';

import 'package:dartvel_cli/src/generators/model_generator.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

const String _model = '''
import 'package:dartvel_core/dartvel.dart';

enum Size { small, large }

@DVModel(generatePages: false)
class const _Parcel({
  required final String id,
  required final String label,
  final String note = '',
  final String? courier,
  final int weight = 0,
  final Size size = Size.small,
  final Size? preferred,
  final List<String> tags = const <String>['new'],
  required final String? requiredButNullable,
});
''';

/// A model written the long way, with `this.` formals and their defaults.
const String _classic = '''
import 'package:dartvel_core/dartvel.dart';

@DVModel(generatePages: false)
class _Ticket {
  final String id;
  final bool open;
  final String? assignee;

  const _Ticket({required this.id, this.open = true, this.assignee});
}
''';

Future<String> generate(String source) async {
  final Directory root =
      await Directory.systemTemp.createTemp('dartvel_ctor_optional_');
  addTearDown(() => root.deleteSync(recursive: true));
  Directory(p.join(root.path, 'lib', 'models')).createSync(recursive: true);
  Directory(p.join(root.path, 'lib', 'dartvel_client'))
      .createSync(recursive: true);
  File(p.join(root.path, 'lib', 'models', 'model.dart'))
      .writeAsStringSync(source);
  await ModelGenerator.generate(
    root: root.path,
    pkgName: 'ctor_app',
    buildId: 'test-build',
  );
  return File(p.join(root.path, 'lib', 'dartvel_client', 'models.g.dart'))
      .readAsStringSync();
}

/// The generated class's header: `class const Name({ ... }) {`.
String header(String source, String name) {
  final int start = source.indexOf(RegExp('class (const )?$name\\('));
  expect(start, isNonNegative, reason: 'no class $name');
  return source.substring(start, source.indexOf('}) {', start) + 4);
}

void main() {
  test('a field with no default and no ? stays required', () async {
    final String ctor = header(await generate(_model), 'Parcel');
    expect(ctor, contains('  required final String id,'));
    expect(ctor, contains('  required final String label,'));
  });

  test('a defaulted field is optional and keeps its default', () async {
    final String ctor = header(await generate(_model), 'Parcel');
    expect(ctor, contains("  final String note = '',"));
    expect(ctor, contains('  final int weight = 0,'));
    expect(ctor, contains('  final Size size = Size.small,'));
    expect(ctor, contains("  final core.List<String> tags = const <String>['new'],"));
  });

  test('a nullable field with no default is optional', () async {
    final String ctor = header(await generate(_model), 'Parcel');
    expect(ctor, contains('  final String? courier,'));
    expect(ctor, contains('  final Size? preferred,'));
    expect(ctor, isNot(contains('required final String? courier')));
  });

  test('a field the model file marks required stays required, nullable or not',
      () async {
    final String ctor = header(await generate(_model), 'Parcel');
    expect(ctor, contains('  required final String? requiredButNullable,'));
  });

  test('this. formals with defaults are read the same way', () async {
    final String ctor = header(await generate(_classic), 'Ticket');
    expect(ctor, contains('  required final String id,'));
    expect(ctor, contains('  final bool open = true,'));
    expect(ctor, contains('  final String? assignee,'));
  });
}
