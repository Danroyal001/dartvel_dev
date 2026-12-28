/// `dartvel` with no command on an interactive terminal, and `dartvel --tui`:
/// the Dartvel TUI.
///
/// The TUI is a separate binary, `dartvel-tui`: a Dartvel application built
/// for the terminal by our release (docs/design/cli-in-dartvel.md, owner
/// decision 3 Dec 2026). It is never linked into this CLI, so the CLI that
/// CI and servers run carries no Flutter engine. This finds it and hands it
/// the terminal; without it, plain `dartvel` prints help exactly as before.
library;

import 'dart:io';

import 'package:path/path.dart' as p;

/// The executable's name, `dartvel-tui` (`dartvel-tui.exe` on Windows).
String get dvTuiExecutableName => Platform.isWindows ? 'dartvel-tui.exe' : 'dartvel-tui';

/// Where the release installs it when it is not on PATH.
String dvTuiToolchainPath(String home) =>
    p.join(home, '.dartvel', 'toolchains', 'dartvel-tui', 'bin', dvTuiExecutableName);

/// The installed `dartvel-tui`: the first on PATH, else the toolchain copy;
/// null when there is none.
String? dvFindTui({Map<String, String>? environment}) {
  final Map<String, String> env = environment ?? Platform.environment;
  final String separator = Platform.isWindows ? ';' : ':';
  for (final String directory in (env['PATH'] ?? '').split(separator)) {
    if (directory.isEmpty) continue;
    final File candidate = File(p.join(directory, dvTuiExecutableName));
    if (candidate.existsSync()) return candidate.path;
  }
  final String? home = env['HOME'] ?? env['USERPROFILE'];
  if (home != null) {
    final File installed = File(dvTuiToolchainPath(home));
    if (installed.existsSync()) return installed.path;
  }
  return null;
}

/// What `dartvel` (no arguments) and `dartvel --tui` do, before the command
/// runner sees the line. Returns the exit status when the TUI was asked for
/// (run, or refused), or null when the line is the command runner's.
Future<int?> dvMaybeRunTui(List<String> args) async {
  final bool asked = args.length == 1 && args.single == '--tui';
  final bool bare = args.isEmpty && stdin.hasTerminal && stdout.hasTerminal;
  if (!asked && !bare) return null;
  final String? tui = dvFindTui();
  if (tui == null) {
    if (!asked) return null;
    stderr
      ..writeln('dartvel-tui is not installed. It is the Dartvel TUI: a dashboard of this '
          "project's routes, data models, build targets and doctor, run in the terminal.")
      ..writeln('Download it from https://github.com/Danroyal001/dartvel_dev/releases '
          '(dartvel-tui-<os>-<arch>) and put it on PATH or at ${dvTuiToolchainPath('~')}.');
    return 69; // EX_UNAVAILABLE, as a refused paid target.
  }
  // The project, and the CLI its actions run: this binary when it is one
  // (not `dart run`, whose executable is dart).
  final String self = Platform.resolvedExecutable;
  final Process process = await Process.start(
    tui,
    <String>['--project', Directory.current.path],
    mode: ProcessStartMode.inheritStdio,
    environment: <String, String>{
      'DARTVEL_PROJECT': Directory.current.path,
      if (p.basenameWithoutExtension(self).startsWith('dartvel')) 'DARTVEL_CLI': self,
    },
  );
  return process.exitCode;
}
