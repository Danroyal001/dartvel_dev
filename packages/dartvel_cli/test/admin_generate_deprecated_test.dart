// `dartvel admin generate` and `dartvel devtools` are deprecated: Studio is
// the one admin.
//
// They wrote lib/pages/_dartvel_admin/* into an application -- a model list,
// the queue, the cache, routes, the outbox, policies and telemetry -- each a
// second copy of a Studio screen that lives at its own URL behind the Studio
// grant. The commands keep working for one deprecation window and say where
// each view went every time they run.
import 'dart:convert';
import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:dartvel_cli/src/commands/admin_command.dart';
import 'package:test/test.dart';

Future<String> run(List<String> args, Directory root) async {
  final StringBuffer out = StringBuffer();
  final _Capture capture = _Capture(out);
  await IOOverrides.runZoned(
    () => (CommandRunner<void>('dartvel', 'test')
          ..addCommand(AdminCommand(root: root.path))
          ..addCommand(DevtoolsCommand(root: root.path)))
        .run(args),
    stdout: () => capture,
    stderr: () => capture,
  );
  return out.toString();
}

void main() {
  late Directory root;
  setUp(() => root = Directory.systemTemp.createTempSync('dv_admin_deprecated_'));
  tearDown(() => root.deleteSync(recursive: true));

  for (final List<String> command in <List<String>>[
    <String>['admin', 'generate'],
    <String>['devtools'],
  ]) {
    test('${command.join(' ')} says it is deprecated and where Studio has each view', () async {
      final String said = await run(command, root);
      expect(said, contains('deprecated'));
      for (final String screen in <String>[
        '/__studio/models',
        '/__studio/queues',
        '/__studio/cache',
        '/__studio/routes',
        '/__studio/outbox',
        '/__studio/policies',
        '/__studio/entitlements',
      ]) {
        expect(said, contains(screen));
      }
    });
  }
}

/// A stdout or stderr that keeps what is written to it.
class _Capture implements Stdout {
  _Capture(this.into);
  final StringBuffer into;

  @override
  void write(Object? object) => into.write(object);
  @override
  void writeln([Object? object = '']) => into.writeln(object);
  @override
  void writeAll(Iterable<Object?> objects, [String separator = '']) =>
      into.writeAll(objects, separator);
  @override
  void writeCharCode(int charCode) => into.writeCharCode(charCode);
  @override
  void add(List<int> data) => into.write(utf8.decode(data, allowMalformed: true));
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}
