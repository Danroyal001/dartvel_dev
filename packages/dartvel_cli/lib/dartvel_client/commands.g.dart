// GENERATED – do not edit. `dartvel routes` writes this from the @DVCommand functions in lib/.
// ignore_for_file: unused_import, unused_shown_name, prefer_final_locals, avoid_print
import 'dart:io' as dv_io;

import 'package:dartvel_core/framework.dart' as dv_framework;
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:args/command_runner.dart' show UsageException;
import 'package:crypto/crypto.dart';
import 'package:dartvel_cli/src/agents/agent_docs.dart';
import 'package:dartvel_cli/src/agents/architecture_docs.dart';
import 'package:dartvel_cli/src/analysis/conventions_check.dart';
import 'package:dartvel_cli/src/analysis/syntax_check.dart';
import 'package:dartvel_cli/src/analysis/tooltip_lint.dart';
import 'package:dartvel_cli/src/build/app_entry.dart';
import 'package:dartvel_cli/src/build/app_id.dart' show dvAppIdDoctorLines;
import 'package:dartvel_cli/src/build/build_target.dart';
import 'package:dartvel_cli/src/build/deep_link_files.dart';
import 'package:dartvel_cli/src/build/dev_studio.dart';
import 'package:dartvel_cli/src/build/display_settings.dart';
import 'package:dartvel_cli/src/build/lazy_backfill_setting.dart';
import 'package:dartvel_cli/src/build/platform_scaffold.dart';
import 'package:dartvel_cli/src/build/release_server.dart';
import 'package:dartvel_cli/src/build/render_backends.dart';
import 'package:dartvel_cli/src/build/seo_head.dart';
import 'package:dartvel_cli/src/build/spec_status.dart';
import 'package:dartvel_cli/src/build/static_seo.dart' show dvGuardedRoutes;
import 'package:dartvel_cli/src/build/target_packages.dart';
import 'package:dartvel_cli/src/commands/analyze_command.dart' as command_source0;
import 'package:dartvel_cli/src/commands/build_command.dart'
    show embeddedBuildPlatforms, dvTargetContextFor;
import 'package:dartvel_cli/src/commands/build_command.dart' show dvTargetContextFor;
import 'package:dartvel_cli/src/commands/dev_command.dart' as command_source1;
import 'package:dartvel_cli/src/commands/dv_command_adapter.dart';
import 'package:dartvel_cli/src/commands/explain_command.dart' as command_source2;
import 'package:dartvel_cli/src/commands/flags_command.dart' as command_source3;
import 'package:dartvel_cli/src/commands/routes_command.dart' as command_source4;
import 'package:dartvel_cli/src/commands/spec_command.dart' as command_source5;
import 'package:dartvel_cli/src/commands/update_command.dart' as command_source6;
import 'package:dartvel_cli/src/commands/version_command.dart' as command_source7;
import 'package:dartvel_cli/src/commands/version_command.dart';
import 'package:dartvel_cli/src/config/dartvel_config.dart';
import 'package:dartvel_cli/src/devclient/android_dev_client.dart';
import 'package:dartvel_cli/src/devclient/dev_client_attach.dart';
import 'package:dartvel_cli/src/devclient/dev_client_server.dart';
import 'package:dartvel_cli/src/devclient/dev_preview_link.dart';
import 'package:dartvel_cli/src/doctor/doctor.dart' as command_source8;
import 'package:dartvel_cli/src/doctor/kiosk_check.dart';
import 'package:dartvel_cli/src/doctor/memory_check.dart';
import 'package:dartvel_cli/src/doctor/module_check.dart';
import 'package:dartvel_cli/src/doctor/project_layout_check.dart';
import 'package:dartvel_cli/src/doctor/pubspec_overrides_check.dart';
import 'package:dartvel_cli/src/generators/flag_generator.dart';
import 'package:dartvel_cli/src/generators/routes_generator.dart';
import 'package:dartvel_cli/src/graph/live_windows.dart';
import 'package:dartvel_cli/src/update/self_update.dart';
import 'package:dartvel_cli/src/utils/build_runner.dart';
import 'package:dartvel_cli/src/utils/lan_address.dart';
import 'package:dartvel_cli/src/utils/linux_utils.dart';
import 'package:dartvel_cli/src/utils/logger.dart';
import 'package:dartvel_core/config.dart' show dvWithPlatforms;
import 'package:dartvel_core/dartvel.dart'
    show DVAdminMount, DVCommand, DVCommandLine, DVCommandUsageError, DVPreviewAppLink, DVStudioDevGrant;
import 'package:dartvel_core/dartvel.dart' show DVCommand, DVDiagnostic, DVDiagnostics;
import 'package:dartvel_core/dartvel.dart' show DVCommand, DVKioskTarget, dvPlatformTargets;
import 'package:dartvel_core/dartvel.dart' show DVCommand;
import 'package:dartvel_core/framework.dart' show DVCommandUsageError;
import 'package:file/local.dart';
import 'package:glob/glob.dart';
import 'package:path/path.dart' as p;
import 'package:watcher/watcher.dart';
import 'package:yaml/yaml.dart';

Future<void> _analyzeCommand(
  List<String> analysis, {
  @DVCommand.option(negatable: false, help: 'Emit the published measurements as JSON.') bool json = false,
  // The project; the working directory when absent. A test passes its own,
  // because that directory is one value shared by every suite in the process.
  @DVCommand.option(fromHost: true) String? root,
}) =>
    command_source0.DartvelAnalyze(root: root).run(analysis, asJson: json);

Future<void> _devCommand(
  List<String> target, {
  @DVCommand.option(abbr: 'd', help: 'Target device id or name (prefixes allowed)') String? device,
  @DVCommand.option(help: 'Serve the existing production build locally (build/web), without hot reload')
  bool release = false,
  @DVCommand.option(abbr: 'p', help: 'With --release: port to serve on') String port = '8080',
  @DVCommand.option(help: 'With --release: host to bind to') String host = '127.0.0.1',
  @DVCommand.option(help: 'Build in profile mode') bool profile = false,
  @DVCommand.option(help: 'Build in debug mode') bool debug = false,
  @DVCommand.option(help: 'Pass additional dart-defines to Flutter') List<String> dartDefine = const <String>[],
  @DVCommand.option(help: 'Pass dart-define-from-file to Flutter') List<String> dartDefineFromFile = const <String>[],
  @DVCommand.option(help: 'Select web renderer (auto, html, canvaskit)') String? webRenderer,
  @DVCommand.option(help: 'Hostname for the Flutter web-server device') String? webHostname,
  @DVCommand.option(help: 'Port for the Flutter web-server device') String? webPort,
  @DVCommand.option(abbr: 'v', help: 'Verbose output') bool verbose = false,
  @DVCommand.option(
    help: 'Port development builds pair on. debug development serves '
        'pairing: it prints a QR code to scan with a development build '
        '(dartvel build <target> --profile development) and hot reloads '
        'every paired device on save.',
  )
  String pairingPort = '8787',
  // The project; the working directory when absent. Set by the host (a test,
  // dartvel preview), never the line.
  @DVCommand.option(fromHost: true) String? root,
  DVCommandLine? line,
}) =>
    command_source1.DartvelDev(
      root: root,
      targets: target,
      line: line!,
      device: device,
      release: release,
      port: port,
      host: host,
      profile: profile,
      debug: debug,
      dartDefine: dartDefine,
      dartDefineFromFile: dartDefineFromFile,
      webRenderer: webRenderer,
      webHostname: webHostname,
      webPort: webPort,
      verbose: verbose,
      pairingPort: pairingPort,
    ).run();

void _explainCommand(List<String> code) => Logger.log(command_source2.dvExplain(code));

Future<void> _flagsListCommand() async {
  final String root = Directory.current.path;
  stdout.writeln(await command_source3.dvFlagsList(root: root, pkgName: command_source3.dvFlagsPackageName(root)));
}

Future<void> _flagsPruneCommand() async {
  final String root = Directory.current.path;
  stdout.writeln(await command_source3.dvFlagsPrune(
    root: root,
    pkgName: command_source3.dvFlagsPackageName(root),
    now: DateTime.now().toUtc(),
  ));
}

Future<void> _routesCommand({
  @DVCommand.option(
    help: 'The rendering backends this build links (gui, terminal, or '
        'both). `dartvel build` passes what it resolved from the -cli/-tui '
        'suffix and dartvel.terminal; run by hand it defaults to gui.',
  )
  String? render,
}) async {
  await generate(renderBackends: parseRenderBackends(render));
  Logger.log('Generated routes and client artifacts.');
}

void _specStatusCommand({
  @DVCommand.option(
    help: 'List the frozen surfaces that are not finished.',
    negatable: false,
  )
  bool contracts = false,
}) => command_source5.dvSpecStatus(contracts: contracts);

Future<void> _updateCommand({
  @DVCommand.option(negatable: false, help: 'Report whether an update exists without installing it.')
  bool check = false,
  @DVCommand.option(negatable: false, help: 'Reinstall even when the running version is already the latest.')
  bool force = false,
}) =>
    command_source6.DartvelUpdate().run(checkOnly: check, force: force);

Future<void> _versionCommand() async {
  const version = command_source7.dartvelCliVersion;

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
    allowedFrom: command_source8.dvDoctorTargets,
  )
  List<String> target = const <String>[],
  // The project checked by --modules, --target and --conventions; the
  // current directory when absent. Set by the host (a test), never the line.
  @DVCommand.option(fromHost: true)
  String? root,
}) =>
    command_source8.DartvelDoctor(root: root).run(modules: modules, conventions: conventions, targets: target);

/// The groups of subcommands this project declares with @DVCommand.group.
const List<dv_framework.DVCommandGroupSpec> dartvelCommandGroups = <dv_framework.DVCommandGroupSpec>[
  dv_framework.DVCommandGroupSpec(name: 'flags', description: 'List the declared feature flags, and the ones past their expiry.'),
  dv_framework.DVCommandGroupSpec(name: 'spec', description: 'Inspect the specification status index.'),
];

/// Every command this project declares, in path then declaration order.
const List<dv_framework.DVCommandSpec> dartvelCommands = <dv_framework.DVCommandSpec>[
  dv_framework.DVCommandSpec(
    name: 'analyze',
    description: 'Analyze a running application: performance measurements and findings.',
    function: _analyzeCommand,
    invocation: 'dartvel analyze performance [--json]',
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'analysis', type: .strings, positional: true, required: true),
      dv_framework.DVCommandParameter(name: 'json', type: .flag, defaultText: 'false', defaultValue: false, negatable: false, help: 'Emit the published measurements as JSON.'),
      dv_framework.DVCommandParameter(name: 'root', type: .host),
    ],
  ),
  dv_framework.DVCommandSpec(
    name: 'dev',
    description: 'Run the Dartvel development server and Flutter app. (Aliases: run, start)',
    function: _devCommand,
    invocation: 'dartvel dev [arguments]',
    aliases: <String>['run', 'start'],
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'target', type: .strings, positional: true, required: true),
      dv_framework.DVCommandParameter(name: 'device', type: .string, abbr: 'd', help: 'Target device id or name (prefixes allowed)'),
      dv_framework.DVCommandParameter(name: 'release', type: .flag, defaultText: 'false', defaultValue: false, help: 'Serve the existing production build locally (build/web), without hot reload'),
      dv_framework.DVCommandParameter(name: 'port', type: .string, defaultText: '\'8080\'', defaultValue: '8080', abbr: 'p', help: 'With --release: port to serve on'),
      dv_framework.DVCommandParameter(name: 'host', type: .string, defaultText: '\'127.0.0.1\'', defaultValue: '127.0.0.1', help: 'With --release: host to bind to'),
      dv_framework.DVCommandParameter(name: 'profile', type: .flag, defaultText: 'false', defaultValue: false, help: 'Build in profile mode'),
      dv_framework.DVCommandParameter(name: 'debug', type: .flag, defaultText: 'false', defaultValue: false, help: 'Build in debug mode'),
      dv_framework.DVCommandParameter(name: 'dartDefine', type: .strings, defaultText: 'const <String>[]', defaultValue: <String>[], help: 'Pass additional dart-defines to Flutter'),
      dv_framework.DVCommandParameter(name: 'dartDefineFromFile', type: .strings, defaultText: 'const <String>[]', defaultValue: <String>[], help: 'Pass dart-define-from-file to Flutter'),
      dv_framework.DVCommandParameter(name: 'webRenderer', type: .string, help: 'Select web renderer (auto, html, canvaskit)'),
      dv_framework.DVCommandParameter(name: 'webHostname', type: .string, help: 'Hostname for the Flutter web-server device'),
      dv_framework.DVCommandParameter(name: 'webPort', type: .string, help: 'Port for the Flutter web-server device'),
      dv_framework.DVCommandParameter(name: 'verbose', type: .flag, defaultText: 'false', defaultValue: false, abbr: 'v', help: 'Verbose output'),
      dv_framework.DVCommandParameter(name: 'pairingPort', type: .string, defaultText: '\'8787\'', defaultValue: '8787', help: 'Port development builds pair on. debug development serves pairing: it prints a QR code to scan with a development build (dartvel build <target> --profile development) and hot reloads every paired device on save.'),
      dv_framework.DVCommandParameter(name: 'root', type: .host),
      dv_framework.DVCommandParameter(name: 'line', type: .line),
    ],
  ),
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
    name: 'routes',
    description: 'Generate routes and client artifacts.',
    function: _routesCommand,
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'render', type: .string, help: 'The rendering backends this build links (gui, terminal, or both). `dartvel build` passes what it resolved from the -cli/-tui suffix and dartvel.terminal; run by hand it defaults to gui.'),
    ],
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
    name: 'update',
    description: 'Update the Dartvel CLI to the latest published release.',
    function: _updateCommand,
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'check', type: .flag, defaultText: 'false', defaultValue: false, negatable: false, help: 'Report whether an update exists without installing it.'),
      dv_framework.DVCommandParameter(name: 'force', type: .flag, defaultText: 'false', defaultValue: false, negatable: false, help: 'Reinstall even when the running version is already the latest.'),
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
      dv_framework.DVCommandParameter(name: 'target', type: .strings, defaultText: 'const <String>[]', defaultValue: <String>[], help: 'Validate the toolchain for an embedded or TV build target, answer for a paid target through its package (or say how to get it), or, for android and ios, the deep-link verification documents the declared domains serve. Comma-separate several: --target android,ios.', allowedFrom: command_source8.dvDoctorTargets),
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
