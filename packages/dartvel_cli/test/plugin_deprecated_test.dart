// `dartvel plugin add auth|analytics` is deprecated.
//
// Both write a second copy of something Dartvel already has: `auth` wrote
// login/logout/me endpoints and a login page beside the accounts the
// generated server already serves at <api>/auth/* with the DV.Auth pages;
// `analytics` wrote an in-memory Analytics class beside DV.Analytics, which
// checks consent and has providers (`dartvel add dartvel_google_analytics`).
// The command still works for one deprecation window, and says what to use
// instead every time it runs.
import 'dart:convert';
import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:dartvel_cli/src/commands/plugin_command.dart';
import 'package:test/test.dart';

Future<String> run(List<String> args, Directory root) async {
  final StringBuffer out = StringBuffer();
  final _Capture capture = _Capture(out);
  await IOOverrides.runZoned(
    () => (CommandRunner<void>('dartvel', 'test')
          ..addCommand(PluginCommand(root: root.path)))
        .run(args),
    stdout: () => capture,
    stderr: () => capture,
  );
  return out.toString();
}

void main() {
  late Directory root;
  setUp(() {
    root = Directory.systemTemp.createTempSync('dv_plugin_deprecated_');
    exitCode = 0;
  });
  tearDown(() {
    root.deleteSync(recursive: true);
    exitCode = 0;
  });

  test('plugin add auth says it is deprecated and names the generated accounts', () async {
    final String said = await run(<String>['plugin', 'add', 'auth'], root);
    expect(said, contains('deprecated'));
    expect(said, contains('<api>/auth/'));
    expect(said, contains('DV.Auth'));
  });

  test('plugin add analytics says it is deprecated and names DV.Analytics', () async {
    final String said = await run(<String>['plugin', 'add', 'analytics'], root);
    expect(said, contains('deprecated'));
    expect(said, contains('DV.Analytics'));
    expect(said, contains('dartvel add dartvel_google_analytics'));
  });

  test('plugin list says the command is deprecated', () async {
    final String said = await run(<String>['plugin', 'list'], root);
    expect(said, contains('deprecated'));
  });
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
