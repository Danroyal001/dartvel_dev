// A field annotation belongs to the model whose class body holds the field.
//
// The generator read @DVModel.searchableField() and @DVModel.sensitiveField()
// across the whole file, so a plain model that shared a file with a searchable
// one was generated as searchable too, and a field that shared a name with a
// sensitive field of another model was withheld from the public JSON.
import 'dart:io';

import 'package:dartvel_cli/src/generators/model_generator.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

const String _twoModels = '''
import 'package:dartvel_core/dartvel.dart';

@DVModel()
class _Account {
  final String id;
  @DVModel.searchableField()
  final String name;
  @DVModel.sensitiveField()
  final String secret;
  const _Account({required this.id, required this.name, required this.secret});
}

@DVModel()
class _Widget {
  final String id;
  final String name;
  final String secret;
  const _Widget({required this.id, required this.name, required this.secret});
}
''';

Future<String> _generate(String source) async {
  final Directory root =
      await Directory.systemTemp.createTemp('dartvel_annotation_scope_');
  addTearDown(() => root.deleteSync(recursive: true));
  Directory(p.join(root.path, 'lib', 'models')).createSync(recursive: true);
  Directory(p.join(root.path, 'lib', 'dartvel_client'))
      .createSync(recursive: true);
  File(p.join(root.path, 'lib', 'models', 'models.dart'))
      .writeAsStringSync(source);
  await ModelGenerator.generate(
    root: root.path,
    pkgName: 'scope_app',
    buildId: 'test-build',
  );
  return File(p.join(root.path, 'lib', 'dartvel_client', 'models.g.dart'))
      .readAsStringSync();
}

/// The text of the class [name]'s generated model.
String _model(String code, String name) {
  final int start = code.indexOf('class const $name(');
  expect(start, isNonNegative, reason: 'no generated class $name');
  final int end = code.indexOf('\n}\n', start);
  return code.substring(start, end == -1 ? code.length : end);
}

/// The map [name]'s toPublicJson returns, which is what the public pages, the
/// search index and the API write out.
String _publicJson(String code, String name) {
  final int extension = code.indexOf('extension ${name}DartvelExtension');
  expect(extension, isNonNegative, reason: 'no generated extension for $name');
  final int start = code.indexOf('toPublicJson()', extension);
  expect(start, isNonNegative, reason: '$name has no toPublicJson');
  return code.substring(start, code.indexOf('};', start));
}

void main() {
  late String code;
  late String account;
  late String widget;

  setUpAll(() async {
    code = await _generate(_twoModels);
    account = _model(code, 'Account');
    widget = _model(code, 'Widget');
  });

  test('the model that declares a searchable field is indexed', () {
    expect(account, contains('DVSearchIndex<Account>'));
  });

  test('a model beside it, with a field of the same name, is not', () {
    expect(widget, isNot(contains('DVSearchIndex')));
    expect(widget, isNot(contains('reindexSearch')));
  });

  test('a sensitive field is left out of the public JSON of its own model', () {
    expect(_publicJson(code, 'Account'), isNot(contains("'secret'")));
  });

  test('a field of the same name in another model is public', () {
    expect(_publicJson(code, 'Widget'), contains("'secret'"));
  });
}
