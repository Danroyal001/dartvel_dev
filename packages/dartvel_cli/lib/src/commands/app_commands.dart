/// `dartvel <name>`: one of the application's own `@DVCommand` functions.
///
/// The CLI's own commands come first: a name the CLI has is the CLI's. A name
/// it does not have, in a project whose generated command table declares it,
/// runs in the application -- through the generated server entry
/// (`--dartvel-command`, in the server's runtime: database, modules,
/// policies, jobs) when the project has a backend, or through the program's
/// own generated entry when it is a command-line program. Anything else is
/// left to the command runner, which says the command does not exist, as it
/// always did.
library;

import 'dart:io';

import 'package:path/path.dart' as p;

import '../generators/command_generator.dart';
import '../generators/routes_generator.dart' as routes;

/// The names `commands.g.dart` in [root] declares, by their first word
/// (`flags list` is `flags`); empty when there is no table.
Set<String> dvApplicationCommandWords(String root) {
  final File table = File(CommandGenerator.outputPath(root));
  if (!table.existsSync()) return const <String>{};
  return <String>{
    for (final RegExpMatch match in RegExp(r"DVCommand(?:Group)?Spec\((?:\s*)name: '([^']+)'").allMatches(table.readAsStringSync()))
      match.group(1)!.split(' ').first,
  };
}

/// Runs `dartvel <args>` as an application command when the CLI has no
/// command by that name and the project in the working directory declares
/// one. Returns its exit status, or null when the line is the CLI's.
Future<int?> dvMaybeRunApplicationCommand(List<String> args, {required Set<String> cliCommands}) async {
  if (args.isEmpty || args.first.startsWith('-') || cliCommands.contains(args.first)) return null;
  final String root = Directory.current.path;
  if (!File(p.join(root, 'pubspec.yaml')).existsSync() || !CommandGenerator.hasCommands(root)) return null;
  // The table and the entries are generated; regenerate when a source is
  // newer, so a command just written is a command that runs.
  if (_stale(root)) await routes.generate(root_: root);
  if (!dvApplicationCommandWords(root).contains(args.first)) return null;

  final File server = File(p.join(root, '.dart_tool', 'dartvel_server.dart'));
  final File program = File(CommandGenerator.entryPath(root));
  final List<String> entry;
  if (server.existsSync() && File(p.join(root, '.dart_tool', 'dartvel_backend_routes.g.dart')).readAsStringSync().contains('--dartvel-command')) {
    entry = <String>['run', server.path, '--dartvel-command', ...args];
  } else if (program.existsSync()) {
    entry = <String>['run', program.path, ...args];
  } else {
    return null;
  }
  final String self = Platform.resolvedExecutable;
  final String dart = p.basenameWithoutExtension(self) == 'dart' ? self : 'dart';
  final Process process = await Process.start(dart, entry, workingDirectory: root, mode: ProcessStartMode.inheritStdio);
  return process.exitCode;
}

/// Whether any of the project's sources under lib/ is newer than the
/// generated command table.
bool _stale(String root) {
  final File table = File(CommandGenerator.outputPath(root));
  if (!table.existsSync()) return true;
  final DateTime generated = table.lastModifiedSync();
  final Directory lib = Directory(p.join(root, 'lib'));
  final String client = '${p.separator}dartvel_client${p.separator}';
  for (final FileSystemEntity entity in lib.listSync(recursive: true, followLinks: false)) {
    if (entity is File && entity.path.endsWith('.dart') && !entity.path.contains(client) && entity.lastModifiedSync().isAfter(generated)) {
      return true;
    }
  }
  return false;
}
