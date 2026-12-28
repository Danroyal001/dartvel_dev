// `dartvel dv`: build, analyze (errors at .dv lines), to-dart, lsp.
@Timeout(Duration(minutes: 4))
library;

import 'dart:io';

import 'package:dartvel_cli/dartvel_impl.dart' show dartvelCommandRunner;
import 'package:dartvel_cli/src/commands/dv_command.dart';
import 'package:dartvel_cli/src/dv/project.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  late Directory root;
  setUp(() {
    root = Directory.systemTemp.createTempSync('dv_command_');
    File(p.join(root.path, 'pubspec.yaml')).writeAsStringSync(
      "name: dv_command\nenvironment:\n  sdk: '>=3.14.0 <4.0.0'\n",
    );
  });
  tearDown(() => root.deleteSync(recursive: true));

  void write(String path, String text) => File(p.join(root.path, path))
    ..parent.createSync(recursive: true)
    ..writeAsStringSync(text);

  test('the CLI lists dv with its subcommands', () {
    final dv = dartvelCommandRunner().commands['dv']!;
    expect(
      dv.subcommands.keys,
      containsAll(['build', 'analyze', 'to-dart', 'lsp']),
    );
  });

  test('an analyzer line on a generated file is moved to the .dv line', () async {
    write('lib/a.dv', 'data class User(String name)\n\nint x = "a"\n');
    final result = await buildDvProject(root.path);
    final dartPath = p.join(root.path, 'lib', 'a.dart');
    final dart = File(dartPath).readAsStringSync();
    final lines = dart.split('\n');
    final line = lines.indexWhere((l) => l.startsWith('int x')) + 1;
    final machine =
        'ERROR|COMPILE_TIME_ERROR|INVALID_ASSIGNMENT|$dartPath|$line|9|3|'
        "A value of type 'String' can't be assigned to a variable of type 'int'.";
    final mapped = dvMapAnalyzerLine(machine, result);
    expect(mapped, isNotNull);
    expect(mapped!.path, p.join(root.path, 'lib', 'a.dv'));
    expect(mapped.line, 3);
    expect(mapped.column, 9);
    expect(mapped.severity, 'error');
  });

  test('a line on a hand-written file stays as it is', () async {
    final result = await buildDvProject(root.path);
    final mapped = dvMapAnalyzerLine(
      'INFO|LINT|x|${p.join(root.path, 'lib', 'b.dart')}|4|2|1|Message.',
      result,
    );
    expect(mapped!.path, p.join(root.path, 'lib', 'b.dart'));
    expect(mapped.line, 4);
  });

  test('dartvel dv analyze fails with the error on the .dv line', () async {
    write('lib/a.dv', 'data class User(String name)\n\nint x = "a"\n');
    final out = StringBuffer();
    final code = await runDvAnalyze(root.path, out: out);
    expect(code, isNot(0));
    expect('$out', contains('lib/a.dv:3:9'));
    expect('$out', isNot(contains('a.dart')));
  });
}
