// GENERATED – do not edit. `dartvel routes` writes this from the @DVCommand functions in lib/.
// ignore_for_file: unused_import, prefer_final_locals, avoid_print
import 'dart:io' as dv_io;

import 'package:dartvel_core/framework.dart' as dv_framework;
import 'dart:io';
import 'package:dartvel_cli/src/commands/version_command.dart' as command_source0;
import 'package:dartvel_cli/src/utils/logger.dart';
import 'package:dartvel_core/dartvel.dart' show DVCommand;
import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

Future<void> _versionCommand() async {
  const version = command_source0.dartvelCliVersion;

  Logger.log('Dartvel CLI: $version');
  Logger.log('Dart SDK:    ${Platform.version.split(' ').first}');

  // Flutter version
  try {
    final res = await Process.run('flutter', ['--version']);
    if (res.exitCode == 0) {
      // Output format: Flutter 3.19.0 • channel stable • ...
      final line = (res.stdout as String).split('\n').first;
      Logger.log('Flutter:     $line');
    } else {
      Logger.log('Flutter:     (not installed)');
    }
  } catch (_) {
    Logger.log('Flutter:     (not installed)');
  }

  // Shorebird version
  try {
    final res = await Process.run('shorebird', ['--version']);
    if (res.exitCode == 0) {
      Logger.log('Shorebird:   ${(res.stdout as String).trim()}');
    } else {
      Logger.log('Shorebird:   (not installed)');
    }
  } catch (_) {
    Logger.log('Shorebird:   (not installed)');
  }
}

/// Every command this project declares, in path then declaration order.
const List<dv_framework.DVCommandSpec> dartvelCommands = <dv_framework.DVCommandSpec>[
  dv_framework.DVCommandSpec(
    name: 'version',
    description: 'Print the current version of Dartvel CLI.',
    function: _versionCommand,
  ),
];

/// Runs the command [args] names and returns its exit status.
Future<int> dartvelRunCommand(List<String> args) => dv_framework.dvRunCommands(
      args,
      dartvelCommands,
      executable: 'dartvel',
      out: dv_io.stdout,
      err: dv_io.stderr,
    );
