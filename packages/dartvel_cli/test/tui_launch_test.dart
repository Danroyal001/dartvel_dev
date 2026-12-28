// `dartvel` on an interactive terminal opens the Dartvel TUI, when it is
// installed; `dartvel --tui` always asks for it.
//
// The TUI is a separate binary (`dartvel-tui`), so these tests stand a small
// script in for it and check what the CLI does around it: that it is found on
// PATH or under ~/.dartvel/toolchains, given the arguments and the terminal,
// and that its exit status is the CLI's. Without a terminal, or without the
// TUI, `dartvel` prints the help it always printed, so scripts and CI see no
// change. A real terminal is given with `script`, which runs the command on a
// pseudo-terminal.
@Timeout(Duration(minutes: 8))
@TestOn('linux')
library;

import 'dart:io';
import 'dart:isolate';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

late String cliRoot;

/// Today's CLI, compiled once for the whole file: a `dart run` per case
/// recompiles it every time.
late String cliKernel;
late Directory sandbox;
late Directory fakeBin;
late Directory home;

const String fakeTui = r'''#!/bin/sh
echo "fake tui: $*"
if [ -t 1 ]; then echo "fake tui: on a terminal"; fi
exit 5
''';

Map<String, String> environment({required bool withTui}) => <String, String>{
      ...Platform.environment,
      'HOME': home.path,
      'PATH': withTui ? '${fakeBin.path}:${Platform.environment['PATH']}' : Platform.environment['PATH']!,
    };

Future<ProcessResult> dartvel(List<String> args, {required bool withTui}) => Process.run(
      Platform.resolvedExecutable,
      <String>[cliKernel, ...args],
      workingDirectory: sandbox.path,
      environment: environment(withTui: withTui),
    );

/// `dartvel <args>` on a pseudo-terminal: what a person typing it sees.
Future<ProcessResult> dartvelOnTerminal(List<String> args, {required bool withTui}) => Process.run(
      'script',
      <String>[
        '-qec',
        // A terminal has a size; script's starts at 0x0, which Dart reports as
        // no terminal at all.
        'stty cols 120 rows 40; ${<String>[Platform.resolvedExecutable, cliKernel, ...args].join(' ')}',
        '/dev/null',
      ],
      workingDirectory: sandbox.path,
      environment: environment(withTui: withTui),
    );

void main() {
  setUpAll(() async {
    final Uri library = (await Isolate.resolvePackageUri(Uri.parse('package:dartvel_cli/dartvel_impl.dart')))!;
    cliRoot = p.dirname(p.dirname(library.toFilePath()));
    final Directory kernelDir = Directory.systemTemp.createTempSync('dv_cli_kernel_');
    addTearDown(() => kernelDir.deleteSync(recursive: true));
    cliKernel = p.join(kernelDir.path, 'dartvel.dill');
    final ProcessResult compiled = await Process.run(
      Platform.resolvedExecutable,
      <String>['compile', 'kernel', p.join(cliRoot, 'bin', 'dartvel.dart'), '-o', cliKernel],
      workingDirectory: cliRoot,
    );
    if (compiled.exitCode != 0) fail('could not compile the CLI:\n${compiled.stdout}${compiled.stderr}');
    sandbox = Directory.systemTemp.createTempSync('dv_tui_launch_');
    fakeBin = Directory(p.join(sandbox.path, 'bin'))..createSync();
    home = Directory(p.join(sandbox.path, 'home'))..createSync();
    final File tui = File(p.join(fakeBin.path, 'dartvel-tui'))..writeAsStringSync(fakeTui);
    await Process.run('chmod', <String>['+x', tui.path]);
  });

  tearDownAll(() => sandbox.deleteSync(recursive: true));

  test('without a terminal, plain dartvel prints the help it always printed, TUI or not', () async {
    final ProcessResult help = await dartvel(<String>['--help'], withTui: true);
    final ProcessResult bare = await dartvel(const <String>[], withTui: true);
    expect(bare.exitCode, 0);
    expect(bare.stdout, help.stdout);
    expect(bare.stdout, contains('Usage: dartvel <command> [arguments]'));
    expect(bare.stdout, isNot(contains('fake tui')));
  });

  test('on a terminal with dartvel-tui installed, plain dartvel opens it on the terminal', () async {
    final ProcessResult result = await dartvelOnTerminal(const <String>[], withTui: true);
    expect(result.stdout, contains('fake tui: --project ${sandbox.path}'));
    expect(result.stdout, contains('fake tui: on a terminal'));
    expect(result.exitCode, 5);
  });

  test('on a terminal without dartvel-tui, plain dartvel prints the help', () async {
    final ProcessResult result = await dartvelOnTerminal(const <String>[], withTui: false);
    expect(result.exitCode, 0);
    expect(result.stdout, contains('Usage: dartvel <command> [arguments]'));
  });

  test('dartvel --tui runs it even without a terminal, and its status is the CLI\'s', () async {
    final ProcessResult result = await dartvel(<String>['--tui'], withTui: true);
    expect(result.stdout, contains('fake tui: --project ${sandbox.path}'));
    expect(result.exitCode, 5);
  });

  test('dartvel --tui finds it under ~/.dartvel/toolchains when it is not on PATH', () async {
    final Directory installed = Directory(p.join(home.path, '.dartvel', 'toolchains', 'dartvel-tui', 'bin'))
      ..createSync(recursive: true);
    final File tui = File(p.join(installed.path, 'dartvel-tui'))..writeAsStringSync(fakeTui);
    await Process.run('chmod', <String>['+x', tui.path]);
    addTearDown(() => installed.parent.deleteSync(recursive: true));
    final ProcessResult result = await dartvel(<String>['--tui'], withTui: false);
    expect(result.stdout, contains('fake tui: --project ${sandbox.path}'));
    expect(result.exitCode, 5);
  });

  test('dartvel --tui without dartvel-tui says how to get it and exits 69', () async {
    final ProcessResult result = await dartvel(<String>['--tui'], withTui: false);
    expect(result.exitCode, 69);
    expect(result.stderr, contains('dartvel-tui is not installed'));
    expect(result.stderr, contains('github.com/Danroyal001/dartvel_dev/releases'));
    expect(result.stdout, '');
  });
}
