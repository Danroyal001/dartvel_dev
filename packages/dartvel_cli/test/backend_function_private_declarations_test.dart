// A backend function's file can keep private top-level declarations beside it.
//
// A private @DVBackendFunction is lowered: its body is copied into
// .dart_tool/dartvel_backend_fnN.g.dart with the file's imports, because
// nothing outside the file can call a private function. The private
// declarations the body used -- `final Map<String, List<int>> _tries = {};`
// above it -- were left behind, so the backend failed "Undefined name
// '_tries'" only at `dartvel build`, while the file itself analysed clean.
//
// They are carried into the lowered library now. The copy there is the only
// one the running backend touches, so mutable state stays one instance. When
// a public declaration of the same file also reads one of them, a copy would
// split that state in two, and `dartvel routes` refuses, naming it.
import 'dart:io';

import 'package:dartvel_cli/src/generators/backend_generator.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

Future<String> loweredFor(String functionSource) async {
  final Directory root =
      await Directory.systemTemp.createTemp('dartvel_backend_private_');
  addTearDown(() => root.deleteSync(recursive: true));

  Directory(p.join(root.path, '.dart_tool')).createSync();
  Directory(p.join(root.path, 'lib', 'dartvel_client'))
      .createSync(recursive: true);
  Directory(p.join(root.path, 'lib', 'backend', 'functions'))
      .createSync(recursive: true);
  File(p.join(root.path, 'lib', 'backend', 'functions', 'book.post.dart'))
      .writeAsStringSync(functionSource);

  await BackendGenerator.generate(
    root: root.path,
    backendDir: 'lib/backend',
    pkgName: 'backend_private_app',
    buildId: 'test-build',
    backendHost: '127.0.0.1',
    backendPort: 3000,
    apiBasePath: '/api',
  );

  return File(p.join(root.path, '.dart_tool', 'dartvel_backend_fn0.g.dart'))
      .readAsStringSync();
}

const String _imports = "import 'package:dartvel_core/dartvel.dart';\n";

void main() {
  test('the private declarations a body uses are carried, transitively',
      () async {
    final String lowered = await loweredFor('$_imports'
        'final Map<String, List<int>> _tries = <String, List<int>>{};\n'
        'const int _limit = 3;\n'
        '/// Counted per key.\n'
        'int _count(String key) => (_tries[key] ?? const <int>[]).length;\n'
        'int _unused = 0;\n'
        '@DVBackendFunction()\n'
        'Future<String> _book(String key) async {\n'
        '  _tries.putIfAbsent(key, () => <int>[]).add(1);\n'
        "  return _count(key) > _limit ? 'blocked' : 'ok \$_limit';\n"
        '}\n');

    expect(lowered,
        contains('final Map<String, List<int>> _tries = <String, List<int>>{};'));
    expect(lowered, contains('const int _limit = 3;'));
    expect(lowered,
        contains('int _count(String key) => (_tries[key] ?? const <int>[]).length;'));
    // Only what the body reaches.
    expect(lowered, isNot(contains('_unused')));
    // The function itself is lowered under its own name, not copied.
    expect(lowered, isNot(contains('Future<String> _book(')));
  });

  test('a private class and an interpolated private name are carried',
      () async {
    final String lowered = await loweredFor('$_imports'
        "const String _prefix = 'slot';\n"
        'class _Slot {\n'
        '  const _Slot(this.hour);\n'
        '  final int hour;\n'
        '}\n'
        '@DVBackendFunction()\n'
        "Future<String> _book(int hour) async => '\$_prefix \${const _Slot(1).hour + hour}';\n");

    expect(lowered, contains("const String _prefix = 'slot';"));
    expect(lowered, contains('class _Slot {'));
  });

  test('public names a carried declaration uses are reached through the file',
      () async {
    final String lowered = await loweredFor('$_imports'
        'int ceiling() => 3;\n'
        'int _limit() => ceiling();\n'
        '@DVBackendFunction()\n'
        'Future<int> _book() async => _limit();\n');

    expect(lowered, contains('int _limit() => dvSource.ceiling();'));
    expect(lowered, contains(' as dvSource;'));
  });

  test('private state a public declaration also reads is refused, named',
      () async {
    await expectLater(
      loweredFor('$_imports'
          'final Map<String, List<int>> _tries = <String, List<int>>{};\n'
          'int triesFor(String key) => _tries[key]?.length ?? 0;\n'
          '@DVBackendFunction()\n'
          'Future<int> _book(String key) async => (_tries[key] ??= <int>[]).length;\n'),
      throwsA(isA<StateError>().having(
        (StateError e) => e.message,
        'message',
        allOf(
          contains('_tries'),
          contains('triesFor'),
          contains('lib/backend/functions/book.post.dart'),
        ),
      )),
    );
  });
}
