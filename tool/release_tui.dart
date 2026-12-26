/// Builds `dartvel-tui`, the Dartvel TUI, for a release.
///
///     dart tool/release_tui.dart [--enterprise <dir>] [--cli <dartvel>] [--out dist] [--dry-run]
///
/// The TUI is an ordinary Dartvel application (`apps/dartvel_tui`, public),
/// built for the terminal by `dartvel build linux-cli`. That target is paid:
/// its build code is `dartvel_targets_pro` in the private
/// `dartvel_enterprise`. The owner's decision (3 Dec 2026,
/// docs/design/cli-in-dartvel.md, option B) is that our release builds this
/// one app for free, on our own server, which has that checkout, so no
/// deploy key or CI access to the private repository is added. This program
/// is that step: run it on the release machine next to the CLI binaries, and
/// it refuses (exit 69) anywhere the private checkout is absent.
///
/// The app is copied to a temporary directory and the paid package is added
/// there (`dartvel targets add pro --path ...`), so the public source never
/// names the private package. Output: `<out>/dartvel-tui-linux-<arch>.tar.gz`
/// (the terminal bundle with `bin/dartvel-tui`), and its line appended to
/// `<out>/SHA256SUMS`, so `tool/ci/release_manifest.dart` lists it.
///
/// Imports only `dart:` libraries, so it runs as `dart tool/...` without
/// resolving the root package.
library;

import 'dart:io';

Future<void> main(List<String> arguments) async {
  exitCode = await _run(arguments);
}

Future<int> _run(List<String> arguments) async {
  final String repo = File(Platform.script.toFilePath()).parent.parent.path;
  final String home = Platform.environment['HOME'] ?? '';
  String enterprise = '$home/dartvel_enterprise';
  String out = '$repo/dist';
  String cli = '';
  var dryRun = false;
  for (var index = 0; index < arguments.length; index++) {
    final String argument = arguments[index];
    String value() {
      if (index + 1 >= arguments.length) throw ArgumentError('$argument needs a value');
      return arguments[++index];
    }

    switch (argument) {
      case '--enterprise':
        enterprise = value();
      case '--out':
        out = value();
      case '--cli':
        cli = value();
      case '--dry-run':
        dryRun = true;
      default:
        stderr.writeln('usage: release_tui.dart [--enterprise <dir>] [--cli <dartvel>] [--out dist] [--dry-run]');
        return 2;
    }
  }

  final String targetsPro = '$enterprise/packages/dartvel_targets_pro';
  if (!File('$targetsPro/pubspec.yaml').existsSync()) {
    stderr.writeln('dartvel-tui is built by our release, on the machine with the private dartvel_enterprise '
        'checkout: $targetsPro is not here. Pass --enterprise <dir>, or build the TUI on the release server.');
    return 69;
  }
  if (!Platform.isLinux) {
    stderr.writeln('dartvel-tui builds on Linux: the terminal embedder builds for Linux only.');
    return 69;
  }
  final String arch = _arch();
  final String asset = 'dartvel-tui-linux-$arch.tar.gz';
  final List<String> dartvel = cli.isEmpty
      ? <String>[Platform.resolvedExecutable, 'run', '$repo/packages/dartvel_cli/bin/dartvel.dart']
      : <String>[cli];

  final Directory work = Directory.systemTemp.createTempSync('dartvel_tui_release_');
  final String app = '${work.path}/dartvel_tui';
  final List<(String, List<String>, String)> steps = <(String, List<String>, String)>[
    ('add the paid targets package (in the copy only)',
        <String>[...dartvel, 'targets', 'add', 'pro', '--path', targetsPro], app),
    // flt has no AOT yet and refuses --release by name, so the bundle is a
    // debug (JIT) one.
    ('build for the terminal', <String>[...dartvel, 'build', 'linux-cli'], app),
  ];
  stdout.writeln('dartvel-tui: $asset from apps/dartvel_tui');
  stdout.writeln('  copy: apps/dartvel_tui to $app, its framework overrides pointed at $repo/packages');
  for (final (String what, List<String> command, String directory) in steps) {
    stdout.writeln('  $what: ${command.join(' ')}  (in $directory)');
  }
  if (dryRun) {
    work.deleteSync(recursive: true);
    return 0;
  }

  try {
    await _runChecked(<String>['cp', '-r', '$repo/apps/dartvel_tui', app]);
    for (final String generated in <String>['build', '.dart_tool', 'lib/dartvel_client']) {
      final Directory stale = Directory('$app/$generated');
      if (stale.existsSync()) stale.deleteSync(recursive: true);
    }
    // The overrides point at this repository's packages, which the copy no
    // longer sits beside.
    final File overrides = File('$app/pubspec_overrides.yaml');
    overrides.writeAsStringSync(overrides.readAsStringSync().replaceAll('../../packages', '$repo/packages'));
    for (final (String what, List<String> command, String directory) in steps) {
      final Process process = await Process.start(command.first, command.sublist(1),
          workingDirectory: directory, mode: ProcessStartMode.inheritStdio);
      final int status = await process.exitCode;
      if (status != 0) {
        stderr.writeln('dartvel-tui: "$what" failed (exit $status).');
        return status;
      }
    }
    final Directory bundle = Directory('$app/build/terminal');
    if (!bundle.existsSync()) {
      stderr.writeln('dartvel-tui: the build finished without build/terminal.');
      return 1;
    }
    final Directory staged = Directory('${work.path}/dartvel-tui')..createSync();
    await _runChecked(<String>['cp', '-r', '${bundle.path}/.', staged.path]);
    final File launcher = File('${staged.path}/bin/dartvel-tui')..createSync(recursive: true);
    launcher.writeAsStringSync(r'''#!/bin/sh
# dartvel-tui: the Dartvel TUI. `dartvel` opens it on an interactive terminal.
here="$(cd "$(dirname "$0")/.." && pwd)"
exec "$here/run.sh" "$@"
''');
    await _runChecked(<String>['chmod', '+x', launcher.path]);
    Directory(out).createSync(recursive: true);
    await _runChecked(<String>['tar', '-czf', '$out/$asset', '-C', work.path, 'dartvel-tui']);
    final ProcessResult sum = await Process.run('sha256sum', <String>[asset], workingDirectory: out);
    final File sums = File('$out/SHA256SUMS');
    final List<String> kept = sums.existsSync()
        ? <String>[for (final String line in sums.readAsLinesSync()) if (!line.endsWith(asset)) line]
        : <String>[];
    sums.writeAsStringSync('${<String>[...kept, (sum.stdout as String).trim()].join('\n')}\n');
    stdout.writeln('dartvel-tui: wrote $out/$asset');
    return 0;
  } finally {
    work.deleteSync(recursive: true);
  }
}

Future<void> _runChecked(List<String> command) async {
  final ProcessResult result = await Process.run(command.first, command.sublist(1));
  if (result.exitCode != 0) throw StateError('${command.join(' ')}: ${result.stderr}');
}

String _arch() {
  final String machine = (Process.runSync('uname', <String>['-m']).stdout as String).trim();
  return machine == 'aarch64' || machine == 'arm64' ? 'arm64' : 'amd64';
}
