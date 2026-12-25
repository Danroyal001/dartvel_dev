// GENERATED – do not edit. `dartvel routes` writes this from the @DVCommand functions in lib/.
// ignore_for_file: unused_import, unused_shown_name, prefer_final_locals, avoid_print
import 'dart:io' as dv_io;

import 'package:dartvel_core/framework.dart' as dv_framework;
import 'dart:convert';
import 'dart:io';
import 'package:args/command_runner.dart' show UsageException;
import 'package:args/command_runner.dart';
import 'package:dartvel_cli/src/analysis/conventions_check.dart';
import 'package:dartvel_cli/src/analysis/syntax_check.dart';
import 'package:dartvel_cli/src/analysis/tooltip_lint.dart';
import 'package:dartvel_cli/src/build/app_id.dart' show dvAppIdDoctorLines;
import 'package:dartvel_cli/src/build/build_target.dart';
import 'package:dartvel_cli/src/build/deep_link_files.dart';
import 'package:dartvel_cli/src/build/ensure_path.dart';
import 'package:dartvel_cli/src/build/render_backends.dart';
import 'package:dartvel_cli/src/build/spec_status.dart';
import 'package:dartvel_cli/src/build/static_seo.dart' show dvGuardedRoutes;
import 'package:dartvel_cli/src/build/target_packages.dart';
import 'package:dartvel_cli/src/build/webos_package.dart';
import 'package:dartvel_cli/src/commands/analyze_command.dart' as command_source0;
import 'package:dartvel_cli/src/commands/artifact_command.dart' as command_source1;
import 'package:dartvel_cli/src/commands/build_command.dart'
    show embeddedBuildPlatforms, dvTargetContextFor;
import 'package:dartvel_cli/src/commands/docs_command.dart' as command_source2;
import 'package:dartvel_cli/src/commands/dv_command_adapter.dart';
import 'package:dartvel_cli/src/commands/ensure_path_command.dart' as command_source3;
import 'package:dartvel_cli/src/commands/explain_command.dart' as command_source4;
import 'package:dartvel_cli/src/commands/flags_command.dart' as command_source5;
import 'package:dartvel_cli/src/commands/mcp_command.dart' as command_source6;
import 'package:dartvel_cli/src/commands/migrate_code_command.dart' as command_source7;
import 'package:dartvel_cli/src/commands/prerender_command.dart' as command_source8;
import 'package:dartvel_cli/src/commands/push_command.dart' as command_source9;
import 'package:dartvel_cli/src/commands/routes_command.dart' as command_source10;
import 'package:dartvel_cli/src/commands/spec_command.dart' as command_source11;
import 'package:dartvel_cli/src/commands/store_command.dart' as command_source12;
import 'package:dartvel_cli/src/commands/update_command.dart' as command_source13;
import 'package:dartvel_cli/src/commands/version_command.dart' as command_source14;
import 'package:dartvel_cli/src/commands/version_command.dart';
import 'package:dartvel_cli/src/commands/webos_command.dart' as command_source15;
import 'package:dartvel_cli/src/config/dartvel_config.dart';
import 'package:dartvel_cli/src/docs/docs_server.dart';
import 'package:dartvel_cli/src/docs/docs_site.dart';
import 'package:dartvel_cli/src/doctor/doctor.dart' as command_source16;
import 'package:dartvel_cli/src/doctor/kiosk_check.dart';
import 'package:dartvel_cli/src/doctor/memory_check.dart';
import 'package:dartvel_cli/src/doctor/module_check.dart';
import 'package:dartvel_cli/src/doctor/project_layout_check.dart';
import 'package:dartvel_cli/src/doctor/pubspec_overrides_check.dart';
import 'package:dartvel_cli/src/generators/flag_generator.dart';
import 'package:dartvel_cli/src/generators/routes_generator.dart';
import 'package:dartvel_cli/src/graph/live_windows.dart';
import 'package:dartvel_cli/src/mcp/framework_mcp_server.dart';
import 'package:dartvel_cli/src/store/data_safety.dart';
import 'package:dartvel_cli/src/update/self_update.dart';
import 'package:dartvel_cli/src/upgrade/code_migrations.dart';
import 'package:dartvel_cli/src/utils/chunked_artifact.dart';
import 'package:dartvel_cli/src/utils/logger.dart';
import 'package:dartvel_core/dartvel.dart'
    show DVCommand, DVWebPushKeyPair, dvWebPushBase64Encode;
import 'package:dartvel_core/dartvel.dart' show DVCommand, DVDiagnostic, DVDiagnostics;
import 'package:dartvel_core/dartvel.dart' show DVCommand, DVKioskTarget, dvPlatformTargets;
import 'package:dartvel_core/dartvel.dart' show DVCommand;
import 'package:dartvel_core/framework.dart' show DVCommandUsageError;
import 'package:file/local.dart';
import 'package:glob/glob.dart';
import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

Future<void> _analyzeCommand(
  List<String> analysis, {
  @DVCommand.option(negatable: false, help: 'Emit the published measurements as JSON.') bool json = false,
  // The project; the working directory when absent. A test passes its own,
  // because that directory is one value shared by every suite in the process.
  @DVCommand.option(fromHost: true) String? root,
}) =>
    command_source0.DartvelAnalyze(root: root).run(analysis, asJson: json);

Future<void> _artifactSplitCommand(
  List<String> rest, {
  @DVCommand.option(abbr: 'o', help: 'Directory to write the chunks and manifest into.') String out = '.',
  // The literal is defaultChunkSize (90 MiB), which help shows as the default.
  @DVCommand.option(help: 'Bytes per chunk. The default is under GitHub\'s 100 MB hard block.')
  String chunkSize = '94371840',
}) =>
    command_source1.dvArtifactSplit(rest, out: out, chunkSize: chunkSize);

Future<void> _artifactJoinCommand(
  List<String> rest, {
  @DVCommand.option(
    abbr: 'o',
    help: 'Where to write the rebuilt file. Defaults to the manifest\'s '
        'own name, beside it.',
  )
  String? out,
}) =>
    command_source1.dvArtifactJoin(rest, out: out);

Future<void> _docsCommand({
  @DVCommand.option(abbr: 'o', help: 'Where to write the site, relative to the project.') String output = 'build/docs',
  @DVCommand.option(
    negatable: false,
    help: 'Serve the site on loopback and rebuild it when the project '
        'changes.',
  )
  bool serve = false,
  @DVCommand.option(help: 'The port for --serve.') String port = '4180',
  @DVCommand.option(
    negatable: false,
    help: 'Exit non-zero when a decision names a node that is gone '
        '(DV-DOCS-001) or a node cannot be mapped to its source '
        '(DV-DOCS-002).',
  )
  bool fatalWarnings = false,
}) =>
    command_source2.dvRunDocsCommand(output: output, serve: serve, port: port, fatalWarnings: fatalWarnings);

Future<void> _ensurePathCommand({
  @DVCommand.option(negatable: false, help: 'Print what would change without changing anything.') bool dryRun = false,
  @DVCommand.option(
    negatable: false,
    help: 'Change the PATH for every user rather than just this one. '
        'Needs administrator on Windows and root elsewhere.',
  )
  bool system = false,
  @DVCommand.option(help: 'The directory to add. Defaults to the one this binary is in.') String? directory,
}) =>
    command_source3.DartvelEnsurePath().run(dryRun: dryRun, system: system, directory: directory);

void _explainCommand(List<String> code) => Logger.log(command_source4.dvExplain(code));

Future<void> _flagsListCommand() async {
  final String root = Directory.current.path;
  stdout.writeln(await command_source5.dvFlagsList(root: root, pkgName: command_source5.dvFlagsPackageName(root)));
}

Future<void> _flagsPruneCommand() async {
  final String root = Directory.current.path;
  stdout.writeln(await command_source5.dvFlagsPrune(
    root: root,
    pkgName: command_source5.dvFlagsPackageName(root),
    now: DateTime.now().toUtc(),
  ));
}

Future<void> _mcpCommand() async {
  // Diagnostics go to stderr. stdout belongs to the protocol.
  stderr.writeln('dartvel mcp: serving the project graph for ${Directory.current.path}');
  await DartvelFrameworkMcpServer(root: Directory.current.path).serve();
}

Future<int> _migrateCodeCommand({
  @DVCommand.option(negatable: false, help: 'Write the rewrites. Without it nothing is written.') bool apply = false,
}) =>
    command_source7.dvRunMigrateCode(Directory.current.path, apply: apply, out: stdout.writeln);

Future<void> _prerenderCommand({
  // Kept so a script that passes them still runs; none is used.
  @DVCommand.option(abbr: 'p', hidden: true) String? port,
  @DVCommand.option(abbr: 'o', hidden: true) String? output,
  @DVCommand.option(hidden: true) String? baseUrl,
  // The runner the command is registered in, which runs the build.
  @DVCommand.option(fromHost: true) CommandRunner<void>? runner,
}) async {
  for (final (String old, String? given) in <(String, String?)>[
    ('port', port),
    ('output', output),
    ('base-url', baseUrl),
  ]) {
    if (given != null) {
      Logger.log('   --$old is not used: the capture is the build\'s, and the '
          'sitemap and robots.txt take the site URL from dartvel.seo.siteUrl.');
    }
  }
  Logger.log('🕷️  Prerendering is part of `dartvel build web`; running it.');
  await runner!.run(<String>['build', 'web']);
}

void _pushVapidKeysCommand() {
  final ({String publicKey, String privateKey}) keys = command_source9.dvGenerateVapidKeys();
  Logger.log('Public key (not secret; goes in pubspec.yaml):');
  Logger.log('  dartvel:');
  Logger.log('    push:');
  Logger.log('      web:');
  Logger.log('        vapidPublicKey: ${keys.publicKey}');
  Logger.log('');
  Logger.log('Private key (secret; shown once, keep it out of git):');
  Logger.log('  VAPID_PRIVATE_KEY=${keys.privateKey}');
  Logger.log('  VAPID_SUBJECT=mailto:you@example.com');
  Logger.log('');
  Logger.log('Keep this pair: browsers pin the public key when they '
      'subscribe, so replacing it ends every existing subscription.');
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
}) => command_source11.dvSpecStatus(contracts: contracts);

void _storeDataSafetyCommand({
  @DVCommand.option(allowed: <String>['csv', 'json', 'worksheet'], help: 'What to print when --out is not given.')
  String format = 'csv',
  @DVCommand.option(help: 'Write data-safety.csv and data-safety-worksheet.md here.') String? out,
  @DVCommand.option(
    help:
        "The CSV exported from Play Console's Data safety page. Its "
        'identifiers are used for every data type it lists.',
  )
  String? template,
  @DVCommand.option(
    negatable: false,
    help:
        'Also write rows under identifiers Google does not publish '
        '(recalled from the Console template). The Console shows an '
        'error for any it does not know; check the import preview.',
  )
  bool unverifiedIds = false,
  @DVCommand.option(fromHost: true) String? root,
  @DVCommand.option(fromHost: true) void Function(String line)? printLine,
}) => command_source12.dvStoreDataSafety(
  root: root ?? Directory.current.path,
  out: printLine ?? stdout.writeln,
  format: format,
  directory: out,
  templatePath: template,
  unverified: unverifiedIds,
);

Future<void> _updateCommand({
  @DVCommand.option(negatable: false, help: 'Report whether an update exists without installing it.')
  bool check = false,
  @DVCommand.option(negatable: false, help: 'Reinstall even when the running version is already the latest.')
  bool force = false,
}) =>
    command_source13.DartvelUpdate().run(checkOnly: check, force: force);

Future<void> _versionCommand() async {
  const version = command_source14.dartvelCliVersion;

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

void _webosVerifyPackageCommand(List<String> rest) => command_source15.dvVerifyWebosPackage(rest);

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
    allowedFrom: command_source16.dvDoctorTargets,
  )
  List<String> target = const <String>[],
  // The project checked by --modules, --target and --conventions; the
  // current directory when absent. Set by the host (a test), never the line.
  @DVCommand.option(fromHost: true)
  String? root,
}) =>
    command_source16.DartvelDoctor(root: root).run(modules: modules, conventions: conventions, targets: target);

/// The groups of subcommands this project declares with @DVCommand.group.
const List<dv_framework.DVCommandGroupSpec> dartvelCommandGroups = <dv_framework.DVCommandGroupSpec>[
  dv_framework.DVCommandGroupSpec(name: 'artifact', description: 'Split a large build artifact into committable chunks, or rejoin them.'),
  dv_framework.DVCommandGroupSpec(name: 'flags', description: 'List the declared feature flags, and the ones past their expiry.'),
  dv_framework.DVCommandGroupSpec(name: 'push', description: 'Push notification setup: Web Push VAPID keys.'),
  dv_framework.DVCommandGroupSpec(name: 'spec', description: 'Inspect the specification status index.'),
  dv_framework.DVCommandGroupSpec(name: 'store', description: 'Answers the app stores ask for, from the project.'),
  dv_framework.DVCommandGroupSpec(name: 'webos', description: 'Inspect and verify assembled webOS packages.'),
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
    name: 'artifact split',
    description: 'Split a file into chunks plus a manifest, for committing.',
    function: _artifactSplitCommand,
    invocation: 'dartvel artifact split <file> --out <dir>',
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'rest', type: .strings, positional: true, required: true),
      dv_framework.DVCommandParameter(name: 'out', type: .string, defaultText: '\'.\'', defaultValue: '.', abbr: 'o', help: 'Directory to write the chunks and manifest into.'),
      dv_framework.DVCommandParameter(name: 'chunkSize', type: .string, defaultText: '\'94371840\'', defaultValue: '94371840', help: 'Bytes per chunk. The default is under GitHub\'s 100 MB hard block.'),
    ],
  ),
  dv_framework.DVCommandSpec(
    name: 'artifact join',
    description: 'Rebuild a file from its chunks and manifest.',
    function: _artifactJoinCommand,
    invocation: 'dartvel artifact join <manifest.json> --out <file>',
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'rest', type: .strings, positional: true, required: true),
      dv_framework.DVCommandParameter(name: 'out', type: .string, abbr: 'o', help: 'Where to write the rebuilt file. Defaults to the manifest\'s own name, beside it.'),
    ],
  ),
  dv_framework.DVCommandSpec(
    name: 'docs',
    description: 'Build the documentation site from the project graph.',
    function: _docsCommand,
    invocation: 'dartvel docs [--output build/docs] [--serve [--port 4180]] [--fatal-warnings]',
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'output', type: .string, defaultText: '\'build/docs\'', defaultValue: 'build/docs', abbr: 'o', help: 'Where to write the site, relative to the project.'),
      dv_framework.DVCommandParameter(name: 'serve', type: .flag, defaultText: 'false', defaultValue: false, negatable: false, help: 'Serve the site on loopback and rebuild it when the project changes.'),
      dv_framework.DVCommandParameter(name: 'port', type: .string, defaultText: '\'4180\'', defaultValue: '4180', help: 'The port for --serve.'),
      dv_framework.DVCommandParameter(name: 'fatalWarnings', type: .flag, defaultText: 'false', defaultValue: false, negatable: false, help: 'Exit non-zero when a decision names a node that is gone (DV-DOCS-001) or a node cannot be mapped to its source (DV-DOCS-002).'),
    ],
  ),
  dv_framework.DVCommandSpec(
    name: 'ensure-path',
    description: 'Add the dartvel command to your PATH, if it is not already.',
    function: _ensurePathCommand,
    invocation: 'dartvel ensure-path [--dry-run] [--system]',
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'dryRun', type: .flag, defaultText: 'false', defaultValue: false, negatable: false, help: 'Print what would change without changing anything.'),
      dv_framework.DVCommandParameter(name: 'system', type: .flag, defaultText: 'false', defaultValue: false, negatable: false, help: 'Change the PATH for every user rather than just this one. Needs administrator on Windows and root elsewhere.'),
      dv_framework.DVCommandParameter(name: 'directory', type: .string, help: 'The directory to add. Defaults to the one this binary is in.'),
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
    name: 'mcp',
    description: 'Serve Dartvel\'s project-graph inspectors to a coding agent over MCP.',
    function: _mcpCommand,
    invocation: 'dartvel mcp',
  ),
  dv_framework.DVCommandSpec(
    name: 'migrate-code',
    description: 'Rewrite deprecated Dartvel names in this project to their replacements (a dry run unless --apply).',
    function: _migrateCodeCommand,
    invocation: 'dartvel migrate-code [--apply]',
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'apply', type: .flag, defaultText: 'false', defaultValue: false, negatable: false, help: 'Write the rewrites. Without it nothing is written.'),
    ],
  ),
  dv_framework.DVCommandSpec(
    name: 'prerender',
    description: 'Capture every route for crawlers and no-script readers (the same capture `dartvel build web` runs).',
    function: _prerenderCommand,
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'port', type: .string, abbr: 'p', hidden: true),
      dv_framework.DVCommandParameter(name: 'output', type: .string, abbr: 'o', hidden: true),
      dv_framework.DVCommandParameter(name: 'baseUrl', type: .string, hidden: true),
      dv_framework.DVCommandParameter(name: 'runner', type: .host),
    ],
  ),
  dv_framework.DVCommandSpec(
    name: 'push vapid-keys',
    description: 'Generate a VAPID key pair for Web Push. Prints the private key once.',
    function: _pushVapidKeysCommand,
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
    name: 'store data-safety',
    description: 'Play Console Data safety answers (import CSV) from the project\'s declarations. What cannot be derived is listed as TODO, never guessed.',
    function: _storeDataSafetyCommand,
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'format', type: .string, defaultText: '\'csv\'', defaultValue: 'csv', allowed: <String>['csv', 'json', 'worksheet'], help: 'What to print when --out is not given.'),
      dv_framework.DVCommandParameter(name: 'out', type: .string, help: 'Write data-safety.csv and data-safety-worksheet.md here.'),
      dv_framework.DVCommandParameter(name: 'template', type: .string, help: 'The CSV exported from Play Console\'s Data safety page. Its identifiers are used for every data type it lists.'),
      dv_framework.DVCommandParameter(name: 'unverifiedIds', type: .flag, defaultText: 'false', defaultValue: false, negatable: false, help: 'Also write rows under identifiers Google does not publish (recalled from the Console template). The Console shows an error for any it does not know; check the import preview.'),
      dv_framework.DVCommandParameter(name: 'root', type: .host),
      dv_framework.DVCommandParameter(name: 'printLine', type: .host),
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
    name: 'webos verify-package',
    description: 'Fail unless the package holds everything appinfo.json names.',
    function: _webosVerifyPackageCommand,
    invocation: 'dartvel webos verify-package <package-directory>',
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'rest', type: .strings, positional: true, required: true),
    ],
  ),
  dv_framework.DVCommandSpec(
    name: 'doctor',
    description: 'Check your environment and project for common issues.',
    function: _doctorCommand,
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'modules', type: .flag, defaultText: 'false', defaultValue: false, help: 'Verify every module pin (digest, signing key, publisher, version) and compare what each module uses against what this application grants.', negatable: false),
      dv_framework.DVCommandParameter(name: 'conventions', type: .flag, defaultText: 'false', defaultValue: false, help: 'Check application source against Dartvel conventions (DV-CONV-0xx rules).', negatable: false),
      dv_framework.DVCommandParameter(name: 'target', type: .strings, defaultText: 'const <String>[]', defaultValue: <String>[], help: 'Validate the toolchain for an embedded or TV build target, answer for a paid target through its package (or say how to get it), or, for android and ios, the deep-link verification documents the declared domains serve. Comma-separate several: --target android,ios.', allowedFrom: command_source16.dvDoctorTargets),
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
