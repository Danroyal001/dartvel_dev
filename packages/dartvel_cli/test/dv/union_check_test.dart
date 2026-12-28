// Union types are checked after lowering: what is passed, assigned or
// returned where a union is expected must be one of its members, and a
// switch over a union must handle every member. Errors point at .dv lines.
@Timeout(Duration(minutes: 5))
library;

import 'dart:io';

import 'package:dartvel_cli/src/dv/project.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

Future<DvProjectResult> build(Map<String, String> files) async {
  final root = Directory.systemTemp.createTempSync('dv_union_');
  addTearDown(() => root.deleteSync(recursive: true));
  File(p.join(root.path, 'pubspec.yaml')).writeAsStringSync(
    "name: dv_union\nenvironment:\n  sdk: '>=3.14.0 <4.0.0'\n",
  );
  files.forEach((path, text) {
    File(p.join(root.path, path))
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(text);
  });
  return buildDvProject(root.path);
}

void main() {
  const id = 'typedef Id = int | String\n';

  test(
    'an argument that is not a member is an error at its .dv line',
    () async {
      final result = await build({
        'lib/a.dv': '${id}void take(Id id) {}\nvoid main() {\n  take(1.5)\n}\n',
      });
      final error = result.errors.single;
      expect(error.code, 'dv_union_type');
      expect(error.path, endsWith('a.dv'));
      expect(error.line, 4);
      expect(error.message, contains('double'));
    },
  );

  test(
    'members, the union itself and subtypes of members are accepted',
    () async {
      final result = await build({
        'lib/a.dv':
            '${id}typedef N = num | String\n'
            'void take(Id id) {}\nvoid number(N n) {}\n'
            'void main() {\n  take(1)\n  take("a")\n  final Id x = 2\n'
            '  take(x)\n  number(1.5)\n}\n',
      });
      expect(result.errors, isEmpty, reason: result.errors.join('\n'));
    },
  );

  test('a variable and a return are checked too', () async {
    final result = await build({
      'lib/a.dv':
          '${id}Id make() => true\nvoid main() {\n'
          '  final Id x = 2.5\n}\n',
    });
    expect(
      result.errors.map((e) => (e.code, e.line)),
      unorderedEquals([('dv_union_type', 2), ('dv_union_type', 4)]),
    );
  });

  test('a switch that misses a member names it, at the switch', () async {
    final result = await build({
      'lib/a.dv':
          '${id}String f(Id id) => switch (id) {\n'
          '  int n => "n",\n}\n',
    });
    final error = result.errors.single;
    expect(error.code, 'dv_union_switch');
    expect(error.line, 2);
    expect(error.message, contains('String'));
  });

  test(
    'a switch over every member needs no default in the .dv source',
    () async {
      final result = await build({
        'lib/a.dv':
            '${id}String f(Id id) => switch (id) {\n'
            '  int n => "n",\n  String s => s,\n}\n',
      });
      expect(result.errors, isEmpty, reason: result.errors.join('\n'));
      final dart = result.files.single.dart;
      expect(dart, contains("_ => throw StateError("));
    },
  );

  test('a union declared in another .dv file is checked here', () async {
    final result = await build({
      'lib/ids.dv': id,
      'lib/use.dv':
          "import 'ids.dv'\nvoid take(Id id) {}\n"
          'void main() {\n  take(1.5)\n}\n',
    });
    expect(result.errors.single.path, endsWith('use.dv'));
    expect(result.errors.single.line, 4);
  });
}
