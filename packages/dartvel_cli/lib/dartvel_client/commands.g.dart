// GENERATED – do not edit. `dartvel routes` writes this from the @DVCommand functions in lib/.
// ignore_for_file: unused_import, unused_shown_name, prefer_final_locals, avoid_print
import 'dart:io' as dv_io;

import 'package:dartvel_core/framework.dart' as dv_framework;
import 'dart:convert';
import 'dart:io';
import 'package:args/command_runner.dart' show UsageException;
import 'package:dartvel_cli/src/analysis/conventions_check.dart';
import 'package:dartvel_cli/src/analysis/syntax_check.dart';
import 'package:dartvel_cli/src/analysis/tooltip_lint.dart';
import 'package:dartvel_cli/src/build/app_id.dart' show dvAppIdDoctorLines;
import 'package:dartvel_cli/src/build/build_target.dart';
import 'package:dartvel_cli/src/build/deep_link_files.dart';
import 'package:dartvel_cli/src/build/spec_status.dart';
import 'package:dartvel_cli/src/build/static_seo.dart' show dvGuardedRoutes;
import 'package:dartvel_cli/src/build/target_packages.dart';
import 'package:dartvel_cli/src/commands/build_command.dart'
    show embeddedBuildPlatforms, dvTargetContextFor;
import 'package:dartvel_cli/src/commands/explain_command.dart' as command_source0;
import 'package:dartvel_cli/src/commands/flags_command.dart' as command_source1;
import 'package:dartvel_cli/src/commands/spec_command.dart' as command_source2;
import 'package:dartvel_cli/src/commands/version_command.dart' as command_source3;
import 'package:dartvel_cli/src/config/dartvel_config.dart';
import 'package:dartvel_cli/src/doctor/doctor.dart' as command_source4;
import 'package:dartvel_cli/src/doctor/kiosk_check.dart';
import 'package:dartvel_cli/src/doctor/memory_check.dart';
import 'package:dartvel_cli/src/doctor/module_check.dart';
import 'package:dartvel_cli/src/doctor/project_layout_check.dart';
import 'package:dartvel_cli/src/doctor/pubspec_overrides_check.dart';
import 'package:dartvel_cli/src/generators/flag_generator.dart';
import 'package:dartvel_cli/src/utils/logger.dart';
import 'package:dartvel_core/dartvel.dart' show DVCommand, DVDiagnostic, DVDiagnostics;
import 'package:dartvel_core/dartvel.dart' show DVCommand, DVKioskTarget, dvPlatformTargets;
import 'package:dartvel_core/dartvel.dart' show DVCommand;
import 'package:file/local.dart';
import 'package:glob/glob.dart';
import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

void _explainCommand(List<String> code) => Logger.log(command_source0.dvExplain(code));

Future<void> _flagsListCommand() async {
  final String root = Directory.current.path;
  stdout.writeln(await command_source1.dvFlagsList(root: root, pkgName: command_source1.dvFlagsPackageName(root)));
}

Future<void> _flagsPruneCommand() async {
  final String root = Directory.current.path;
  stdout.writeln(await command_source1.dvFlagsPrune(
    root: root,
    pkgName: command_source1.dvFlagsPackageName(root),
    now: DateTime.now().toUtc(),
  ));
}

void _specStatusCommand({
  @DVCommand.option(
    help: 'List the frozen surfaces that are not finished.',
    negatable: false,
  )
  bool contracts = false,
}) => command_source2.dvSpecStatus(contracts: contracts);

Future<void> _versionCommand() async {
  const version = command_source3.dartvelCliVersion;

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

Future<void> _doctorCommand({
  @DVCommand.option(
    help: 'Verify every module pin (digest, signing key, publisher, '
        'version) and compare what each module uses against what this '
        'application grants.',
    negatable: false,
  )
  bool modules = false,
  @DVCommand.option(
    help: 'Check application source against Dartvel conventions (DV-CONV-0xx rules).',
    negatable: false,
  )
  bool conventions = false,
  @DVCommand.option(
    help: 'Validate the toolchain for an embedded or TV build target, '
        'answer for a paid target through its package (or say how to get '
        'it), or, for android and ios, the deep-link verification '
        'documents the declared domains serve. Comma-separate several: '
        '--target android,ios.',
    allowedFrom: command_source4.dvDoctorTargets,
  )
  List<String> target = const <String>[],
  // The project checked by --modules, --target and --conventions; the
  // current directory when absent. Set by the host (a test), never the line.
  @DVCommand.option(fromHost: true)
  String? root,
}) =>
    command_source4.DartvelDoctor(root: root).run(modules: modules, conventions: conventions, targets: target);

/// The groups of subcommands this project declares with @DVCommand.group.
const List<dv_framework.DVCommandGroupSpec> dartvelCommandGroups = <dv_framework.DVCommandGroupSpec>[
  dv_framework.DVCommandGroupSpec(name: 'flags', description: 'List the declared feature flags, and the ones past their expiry.'),
  dv_framework.DVCommandGroupSpec(name: 'spec', description: 'Inspect the specification status index.'),
];

/// Every command this project declares, in path then declaration order.
const List<dv_framework.DVCommandSpec> dartvelCommands = <dv_framework.DVCommandSpec>[
  dv_framework.DVCommandSpec(
    name: 'explain',
    description: 'Explain a Dartvel diagnostic code, e.g. dartvel explain DV-WINDOW-004.',
    function: _explainCommand,
    invocation: 'dartvel explain [DV-WINDOW-004 | DV-WINDOW]',
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'code', type: .strings, positional: true, required: true),
    ],
  ),
  dv_framework.DVCommandSpec(
    name: 'flags list',
    description: 'Every declared flag, with its type, default, owner and expiry.',
    function: _flagsListCommand,
  ),
  dv_framework.DVCommandSpec(
    name: 'flags prune',
    description: 'Flags past their expiry, with the code that still reads each one.',
    function: _flagsPruneCommand,
  ),
  dv_framework.DVCommandSpec(
    name: 'spec status',
    description: 'Summarise docs/spec-status.json: what is built and what is not.',
    function: _specStatusCommand,
    invocation: 'dartvel spec status [--contracts]',
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'contracts', type: .flag, defaultText: 'false', defaultValue: false, help: 'List the frozen surfaces that are not finished.', negatable: false),
    ],
  ),
  dv_framework.DVCommandSpec(
    name: 'version',
    description: 'Print the current version of Dartvel CLI.',
    function: _versionCommand,
  ),
  dv_framework.DVCommandSpec(
    name: 'doctor',
    description: 'Check your environment and project for common issues.',
    function: _doctorCommand,
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'modules', type: .flag, defaultText: 'false', defaultValue: false, help: 'Verify every module pin (digest, signing key, publisher, version) and compare what each module uses against what this application grants.', negatable: false),
      dv_framework.DVCommandParameter(name: 'conventions', type: .flag, defaultText: 'false', defaultValue: false, help: 'Check application source against Dartvel conventions (DV-CONV-0xx rules).', negatable: false),
      dv_framework.DVCommandParameter(name: 'target', type: .strings, defaultText: 'const <String>[]', defaultValue: <String>[], help: 'Validate the toolchain for an embedded or TV build target, answer for a paid target through its package (or say how to get it), or, for android and ios, the deep-link verification documents the declared domains serve. Comma-separate several: --target android,ios.', allowedFrom: command_source4.dvDoctorTargets),
      dv_framework.DVCommandParameter(name: 'root', type: .host),
    ],
  ),
];

/// Runs the command [args] names and returns its exit status.
Future<int> dartvelRunCommand(List<String> args) => dv_framework.dvRunCommands(
      args,
      dartvelCommands,
      groups: dartvelCommandGroups,
      executable: 'dartvel',
      out: dv_io.stdout,
      err: dv_io.stderr,
    );
