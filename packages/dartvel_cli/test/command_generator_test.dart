// `@DVCommand` functions become a command-line program.
//
// A pure-Dart project writes private annotated functions; `dartvel routes`
// lowers them into lib/dartvel_client/commands.g.dart with a typed table and
// `dartvelRunCommand`, and a one-line bin/ main runs it. These tests generate
// a tiny project the way `dartvel routes` does and run the program it makes,
// so they check what a person typing the command sees, not the shape of the
// generated text.
@Timeout(Duration(minutes: 10))
library;

import 'dart:io';
import 'dart:isolate';

import 'package:dartvel_cli/src/generators/command_generator.dart';
import 'package:dartvel_cli/src/generators/routes_generator.dart' as routes;
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

late String packages;

Directory project(String name, Map<String, String> files) {
  final Directory root = Directory.systemTemp.createTempSync('dv_cmd_${name}_');
  addTearDown(() {
    if (root.existsSync()) root.deleteSync(recursive: true);
  });
  final String deps = '''
  dartvel_core:
    path: ${p.join(packages, 'dartvel_core')}
  dartvel_shelf:
    path: ${p.join(packages, 'dartvel_shelf')}
''';
  final Map<String, String> all = <String, String>{
    'pubspec.yaml': '''
name: $name
publish_to: none
environment:
  sdk: ^3.13.0
dependencies:
$deps''',
    'pubspec_overrides.yaml': 'dependency_overrides:\n$deps',
    ...files,
  };
  for (final MapEntry<String, String> entry in all.entries) {
    final File file = File(p.join(root.path, entry.key));
    file.parent.createSync(recursive: true);
    file.writeAsStringSync(entry.value);
  }
  return root;
}

const String greetSource = r'''
import 'package:dartvel_core/dartvel.dart';

import '../text/shout.dart';

const String greeting = 'Hello';

@DVCommand(description: 'Greet someone')
void _greet(String name, {bool shout = false, int times = 1}) {
  for (var index = 0; index < times; index++) {
    final String line = '$greeting, $name';
    print(shout ? loud(line) : line);
  }
}

@DVCommand(description: 'Exit with the code given', name: 'fail-with')
int _failWith(int code) => code;

@DVCommand(description: 'Backfill vectors')
Future<void> _backfillVectors({String? tenant}) async {
  print('backfill ${tenant ?? 'all'}');
}
''';

void main() {
  setUpAll(() async {
    final Uri cli = (await Isolate.resolvePackageUri(
      Uri.parse('package:dartvel_cli/src/templates/project_templates.dart'),
    ))!;
    packages = p.dirname(p.dirname(p.dirname(p.dirname(p.dirname(cli.toFilePath())))));
  });

  group('a pure-Dart project with @DVCommand functions', () {
    late Directory root;

    setUpAll(() async {
      root = project('tiny_tool', <String, String>{
        'lib/commands/greet.dart': greetSource,
        'lib/text/shout.dart': "String loud(String text) => text.toUpperCase();\n",
        'bin/tiny_tool.dart': '''
import 'dart:io';

import 'package:tiny_tool/dartvel_client/commands.g.dart';

Future<void> main(List<String> args) async => exitCode = await dartvelRunCommand(args);
''',
      });
      // What `dartvel routes` does in this project.
      await routes.generate(root_: root.path);
      final ProcessResult resolved = await Process.run(
        Platform.resolvedExecutable,
        <String>['pub', 'get', '--offline'],
        workingDirectory: root.path,
      );
      if (resolved.exitCode != 0) fail('pub get failed:\n${resolved.stderr}');
      // The first run builds the native libraries' hooks (cargo, when it is
      // installed) and prints the toolchain's progress on stderr; the runs
      // the tests check reuse that build, so what they see is the program's.
      await Process.run(Platform.resolvedExecutable, <String>['run', 'bin/tiny_tool.dart', '--help'],
          workingDirectory: root.path);
    });

    Future<ProcessResult> tool(List<String> args) => Process.run(
          Platform.resolvedExecutable,
          <String>['run', 'bin/tiny_tool.dart', ...args],
          workingDirectory: root.path,
        );

    test('routes generates the commands and no Flutter client', () {
      expect(File(p.join(root.path, 'lib/dartvel_client/commands.g.dart')).existsSync(), isTrue);
      expect(File(p.join(root.path, 'lib/dartvel_client/router.g.dart')).existsSync(), isFalse);
      expect(File(p.join(root.path, 'lib/dartvel_client/application.g.dart')).existsSync(), isFalse);
    });

    test('the program runs a command with typed arguments and the bodies imports', () async {
      final ProcessResult result = await tool(<String>['greet', 'Ada', '--times', '2', '--shout']);
      // dart run announces its native-asset build hooks on stderr; that is the
      // toolchain, not the program.
      expect((result.stderr as String).replaceAll('Running build hooks...', ''), '');
      expect(result.exitCode, 0);
      expect(result.stdout, 'HELLO, ADA\nHELLO, ADA\n');
    });

    test('an int return is the exit status; names come from the function or the annotation', () async {
      final ProcessResult failed = await tool(<String>['fail-with', '7']);
      expect(failed.exitCode, 7);
      final ProcessResult listed = await tool(const <String>[]);
      expect(listed.exitCode, 0);
      expect(listed.stdout, contains('  backfill-vectors  Backfill vectors\n'));
      expect(listed.stdout, contains('  fail-with         Exit with the code given\n'));
      expect(listed.stdout, contains('  greet             Greet someone\n'));
    });

    test('a bad value exits 64 with the command usage', () async {
      final ProcessResult result = await tool(<String>['greet', 'Ada', '--times', 'twice']);
      expect(result.exitCode, 64);
      expect(result.stderr, contains('--times expects an integer, got "twice".'));
      expect(result.stderr, contains('Usage: tiny_tool greet <name> [options]'));
      expect(result.stdout, '');
    });
  });

  group('a pure-Dart program whose main is DV.run()', () {
    late Directory root;

    setUpAll(() async {
      root = project('run_tool', <String, String>{
        'lib/main.dart': '''
import 'package:dartvel_core/dv.dart';

void main() => DV.run();
''',
        'lib/boot.dart': r'''
import 'package:dartvel_core/dartvel.dart';

@DVBoot(entries: <DVEntryKind>{.command})
void _announce(DVBoot boot) {
  print('boot ${(boot.entry as DVCommandEntry).name}');
}
''',
        'lib/commands/check.dart': r'''
import 'package:dartvel_core/dartvel.dart';

List<String> knownTargets() => <String>['android', 'ios', 'tizen'];

@DVCommand(description: 'Check targets')
int _check({
  @DVCommand.option(help: 'Targets to check.', allowedFrom: knownTargets)
  List<String> target = const <String>[],
  @DVCommand.option(help: 'Check modules.', negatable: false)
  bool modules = false,
  @DVCommand.option(hidden: true)
  String? root,
}) {
  print('check $target modules=$modules root=$root');
  return target.length;
}
''',
        'lib/commands/flags.dart': r'''
@DVCommand.group(name: 'flags', description: 'Manage feature flags.')
library;

import 'package:dartvel_core/dartvel.dart';

@DVCommand(name: 'flags list', description: 'List the flags')
void _flagsList({bool json = false}) => print('flags list json=$json');

@DVCommand(description: 'Echo words', invocation: 'run_tool echo [WORD...]')
void _echo(List<String> words) => print('echo $words');
''',
        'bin/run_tool.dart': "export 'package:run_tool/dartvel_client/main.g.dart';\n",
      });
      await routes.generate(root_: root.path);
      final ProcessResult resolved = await Process.run(
        Platform.resolvedExecutable,
        <String>['pub', 'get', '--offline'],
        workingDirectory: root.path,
      );
      if (resolved.exitCode != 0) fail('pub get failed:\n${resolved.stderr}');
    });

    Future<ProcessResult> tool(List<String> args) => Process.run(
          Platform.resolvedExecutable,
          <String>['run', 'bin/run_tool.dart', ...args],
          workingDirectory: root.path,
        );

    test('routes writes the entry that hands the process arguments to DV.run', () {
      expect(File(p.join(root.path, 'lib/dartvel_client/main.g.dart')).existsSync(), isTrue);
      expect(File(p.join(root.path, 'lib/dartvel_client/application.g.dart')).existsSync(), isFalse);
    });

    test('DV.run boots for the command entry, then runs the command with its list option', () async {
      final ProcessResult result = await tool(<String>['check', '--target', 'android,ios', '--modules', '--root', '/srv']);
      expect(result.stdout, 'boot check\ncheck [android, ios] modules=true root=/srv\n');
      expect(result.exitCode, 2);
    });

    test('a value outside the allowed list exits 64 and boots nothing', () async {
      final ProcessResult result = await tool(<String>['check', '--target', 'webos']);
      expect(result.exitCode, 64);
      expect(result.stdout, '');
      expect(result.stderr, contains('"webos" is not an allowed value for option "--target".'));
    });

    test('subcommands run under their group, which the command list shows once', () async {
      final ProcessResult listed = await tool(const <String>[]);
      expect(listed.stdout, contains('  flags  Manage feature flags.\n'));
      expect(listed.stdout, isNot(contains('flags list')));
      final ProcessResult ran = await tool(<String>['flags', 'list', '--json']);
      expect(ran.stdout, 'boot flags list\nflags list json=true\n');
      expect(ran.exitCode, 0);
    });

    test('a positional List<String> takes the rest, under the invocation written', () async {
      expect((await tool(<String>['echo', 'a', 'b'])).stdout, 'boot echo\necho [a, b]\n');
      expect((await tool(<String>['echo', '--help'])).stdout, contains('Usage: run_tool echo [WORD...]\n'));
    });

    test('--help shows the option help and allowed values, not the hidden option', () async {
      final ProcessResult result = await tool(<String>['check', '--help']);
      expect(result.exitCode, 0);
      expect(result.stdout, contains('--target <string,...>  Targets to check. [android, ios, tizen]'));
      expect(result.stdout, contains('--modules              Check modules.'));
      expect(result.stdout, isNot(contains('--root')));
      expect(result.stdout, isNot(contains('boot')));
    });
  });

  group('generation', () {
    test('refuses a command whose file reaches Flutter through another file', () {
      final Directory root = project('reach', <String, String>{
        'lib/ui/helper.dart': "import 'package:flutter/widgets.dart';\nString label() => 'x';\n",
        'lib/via.dart': "export 'ui/helper.dart';\n",
        'lib/bad.dart': '''
import 'package:dartvel_core/dartvel.dart';
import 'via.dart';
@DVCommand(description: 'x')
void _go() => print(label());
''',
      });
      expect(
        () => CommandGenerator.render(root: root.path, pkgName: 'reach'),
        throwsA(isA<StateError>().having(
          (StateError e) => e.message,
          'message',
          allOf(contains('lib/bad.dart'), contains('package:flutter/widgets.dart'), contains('pure Dart')),
        )),
      );
    });

    test('a @DVBoot naming the command entry from a file that imports Flutter is refused', () {
      final Directory root = project('bootui', <String, String>{
        'lib/main.dart': "import 'package:dartvel_core/dv.dart';\nvoid main() => DV.run();\n",
        'lib/boot.dart': '''
import 'package:flutter/widgets.dart';
import 'package:dartvel_core/dartvel.dart';
@DVBoot(entries: <DVEntryKind>{.command})
void _ui(DVBoot boot) {}
''',
        'lib/go.dart': '''
import 'package:dartvel_core/dartvel.dart';
@DVCommand(description: 'x')
void _go() {}
''',
      });
      expect(
        () => CommandGenerator.render(root: root.path, pkgName: 'bootui'),
        throwsA(isA<StateError>().having((StateError e) => e.message, 'message', allOf(contains('lib/boot.dart'), contains('command')))),
      );
    });

    test('is byte-identical on a second run', () {
      final Directory root = project('twice', <String, String>{
        'lib/commands/greet.dart': greetSource,
        'lib/text/shout.dart': "String loud(String text) => text.toUpperCase();\n",
      });
      expect(
        CommandGenerator.render(root: root.path, pkgName: 'twice'),
        CommandGenerator.render(root: root.path, pkgName: 'twice'),
      );
    });

    test('writes nothing for a project without commands, and removes a stale table', () async {
      final Directory root = project('none', <String, String>{
        'lib/thing.dart': 'int answer() => 42;\n',
        'lib/dartvel_client/commands.g.dart': '// stale\n',
      });
      expect(CommandGenerator.render(root: root.path, pkgName: 'none'), isNull);
      await CommandGenerator.generate(root: root.path, pkgName: 'none');
      expect(File(p.join(root.path, 'lib/dartvel_client/commands.g.dart')).existsSync(), isFalse);
    });

    void refuses(String source, Matcher message) {
      final Directory root = project('bad', <String, String>{'lib/bad.dart': source});
      expect(
        () => CommandGenerator.render(root: root.path, pkgName: 'bad'),
        throwsA(isA<StateError>().having((StateError e) => e.message, 'message', message)),
      );
    }

    test('a fromHost parameter may have any type, and becomes a host value, not an option', () {
      final Directory root = project('hosted', <String, String>{
        'lib/commands/probe.dart': '''
import 'package:dartvel_core/dartvel.dart';
@DVCommand(description: 'Probe')
void _probe({bool verbose = false, @DVCommand.option(fromHost: true) void Function(String line)? runner}) {}
''',
      });
      final String table = CommandGenerator.render(root: root.path, pkgName: 'hosted')!;
      expect(table, contains("DVCommandParameter(name: 'runner', type: .host)"));
    });

    test('refuses a fromHost parameter that is positional or required', () {
      refuses('''
import 'package:dartvel_core/dartvel.dart';
@DVCommand(description: 'x')
void _probe({@DVCommand.option(fromHost: true) required Object runner}) {}
''', allOf(contains('lib/bad.dart'), contains('runner'), contains('fromHost')));
    });

    test('carries what package:args takes, and the literal defaults as values', () {
      final Directory root = project('argsparity', <String, String>{
        'lib/commands/serve.dart': '''
import 'package:dartvel_core/dartvel.dart';
@DVCommand(description: 'Serve', aliases: <String>['run', 'start'], hidden: true)
void _serve({
  @DVCommand.option(abbr: 'p', valueHelp: 'port') String port = '8080',
  @DVCommand.option(abbr: 'v') bool verbose = false,
  @DVCommand.option(aliases: <String>['expect-color'], allowed: <String>['red'], allowedHelp: <String, String>{'red': 'Warm'})
  String? expectColour,
  @DVCommand.option(splitCommas: false) List<String> header = const <String>['a', 'b'],
  int retries = 3,
  double ratio = 0.5,
}) {}
''',
      });
      final String table = CommandGenerator.render(root: root.path, pkgName: 'argsparity')!;
      expect(table, contains("aliases: <String>['run', 'start'],"));
      expect(table, contains('hidden: true,'));
      expect(table, contains("name: 'port', type: .string, defaultText: '\\'8080\\'', defaultValue: '8080', abbr: 'p', valueHelp: 'port'"));
      expect(table, contains("name: 'verbose', type: .flag, defaultText: 'false', defaultValue: false, abbr: 'v'"));
      expect(table, contains("aliases: <String>['expect-color']"));
      expect(table, contains("allowedHelp: <String, String>{'red': 'Warm'}"));
      expect(table, contains("defaultValue: <String>['a', 'b'], splitCommas: false"));
      expect(table, contains("defaultValue: 3"));
      expect(table, contains("defaultValue: 0.5"));
    });

    test('a DVCommandLine parameter is the line itself, never an option', () {
      final Directory root = project('lined', <String, String>{
        'lib/commands/forward.dart': '''
import 'package:dartvel_core/dartvel.dart';
@DVCommand(description: 'Forward')
void _forward({String port = '8080', DVCommandLine? line}) {}
''',
      });
      final String table = CommandGenerator.render(root: root.path, pkgName: 'lined')!;
      expect(table, contains("DVCommandParameter(name: 'line', type: .line)"));
    });

    test('refuses a positional DVCommandLine', () {
      refuses('''
import 'package:dartvel_core/dartvel.dart';
@DVCommand(description: 'x')
void _forward(DVCommandLine line) {}
''', allOf(contains('lib/bad.dart'), contains('line'), contains('DVCommandLine')));
    });

    test('refuses a public input', () {
      refuses('''
import 'package:dartvel_core/dartvel.dart';
@DVCommand(description: 'x')
void greet() {}
''', allOf(contains('lib/bad.dart'), contains('must be private'), contains('_greet')));
    });

    test('refuses a parameter type it cannot parse, naming it', () {
      refuses('''
import 'package:dartvel_core/dartvel.dart';
@DVCommand(description: 'x')
void _tag(Set<int> names) {}
''', allOf(contains('lib/bad.dart'), contains('names'), contains('Set<int>')));
    });

    test('refuses a positional List<String> that is not the last positional', () {
      refuses('''
import 'package:dartvel_core/dartvel.dart';
@DVCommand(description: 'x')
void _tag(List<String> names, String other) {}
''', allOf(contains('names'), contains('last')));
    });

    test('refuses a positional bool, which has no spelling on a command line', () {
      refuses('''
import 'package:dartvel_core/dartvel.dart';
@DVCommand(description: 'x')
void _toggle(bool on) {}
''', allOf(contains('on'), contains('named')));
    });

    test('refuses a body that uses a private name of its file', () {
      refuses('''
import 'package:dartvel_core/dartvel.dart';
String _secret() => 's';
@DVCommand(description: 'x')
void _leak() => print(_secret());
''', allOf(contains('lib/bad.dart'), contains('_secret')));
    });

    test('refuses two commands with one name', () {
      refuses('''
import 'package:dartvel_core/dartvel.dart';
@DVCommand(description: 'x')
void _go() {}
@DVCommand(description: 'y', name: 'go')
void _other() {}
''', contains('"go"'));
    });
  });
}
