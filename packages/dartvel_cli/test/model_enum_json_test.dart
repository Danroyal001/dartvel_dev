// An enum field, and a field holding another data model, survive jsonEncode.
//
// `toJson` used to leave an enum value in the map, and jsonEncode cannot
// write one, so a backend function answering with such a model failed with a
// 500. `fromJson` cast the decoded string straight to the enum, which throws
// on exactly what `toJson` should have produced. A nested model was left as
// the object too, and its `toJson` is an extension method that jsonEncode's
// dynamic call never finds.
import 'dart:io';

import 'package:dartvel_cli/src/generators/model_generator.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

const String _model = '''
import 'package:dartvel_core/dartvel.dart';

enum Kind { small, large }

@DVModel(generatePages: false)
class const _Crate({
  required final String id,
  required final Kind kind,
  final Kind size = Kind.small,
  final Kind? preferred,
  final List<Kind> allowed = const <Kind>[],
  final Label? label,
  final List<Label> labels = const <Label>[],
});

@DVModel(generatePages: false)
class const _Label({required final String id, final String text = ''});
''';

Future<String> generate(String source) async {
  final Directory root =
      await Directory.systemTemp.createTemp('dartvel_enum_json_');
  addTearDown(() => root.deleteSync(recursive: true));
  Directory(p.join(root.path, 'lib', 'models')).createSync(recursive: true);
  Directory(p.join(root.path, 'lib', 'dartvel_client'))
      .createSync(recursive: true);
  File(p.join(root.path, 'lib', 'models', 'model.dart'))
      .writeAsStringSync(source);
  await ModelGenerator.generate(
    root: root.path,
    pkgName: 'enum_app',
    buildId: 'test-build',
  );
  return File(p.join(root.path, 'lib', 'dartvel_client', 'models.g.dart'))
      .readAsStringSync();
}

/// The text of [member] up to the end of its statement or block.
String bodyOf(String generated, String member, {String end = '  };'}) {
  final int start = generated.indexOf(member);
  expect(start, greaterThan(-1), reason: 'no $member was generated');
  final int stop = generated.indexOf(end, start);
  return generated.substring(start, stop == -1 ? generated.length : stop);
}

void main() {
  test('toJson writes an enum as its name', () async {
    final String toJson =
        bodyOf(await generate(_model), 'Map<String, Object?> toJson() => {');
    expect(toJson, contains("'kind': kind.name,"));
    expect(toJson, contains("'size': size.name,"));
    expect(toJson, contains("'preferred': preferred?.name,"));
    expect(toJson, contains("'allowed': allowed.map((item) => item.name).toList(),"));
  });

  test('toPublicJson writes an enum as its name too', () async {
    final String toJson = bodyOf(
        await generate(_model), 'Map<String, Object?> toPublicJson() => {');
    expect(toJson, contains("'kind': kind.name,"));
  });

  test('toJson writes a nested data model as its JSON map', () async {
    final String toJson =
        bodyOf(await generate(_model), 'Map<String, Object?> toJson() => {');
    expect(toJson, contains("'label': label?.toJson(),"));
    expect(toJson, contains("'labels': labels.map((item) => item.toJson()).toList(),"));
  });

  test('fromJson reads an enum back by name', () async {
    final String fromJson =
        bodyOf(await generate(_model), 'static Crate fromJson(', end: '    );');
    expect(fromJson, isNot(contains("json['kind'] as Kind")));
    expect(fromJson, contains('Kind.values.byName('));
    expect(fromJson, contains("preferred: json['preferred'] == null ? null :"));
  });

  test('the GraphQL save reads an enum argument by name', () async {
    final String generated = await generate(_model);
    expect(generated, isNot(contains("args['kind'] as Kind")));
  });
}
