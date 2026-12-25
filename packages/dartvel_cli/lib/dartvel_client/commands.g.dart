// GENERATED – do not edit. `dartvel routes` writes this from the @DVCommand functions in lib/.
// ignore_for_file: unused_import, unused_shown_name, prefer_final_locals, avoid_print
import 'dart:io' as dv_io;

import 'package:dartvel_core/framework.dart' as dv_framework;
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';
import 'package:args/command_runner.dart' show UsageException;
import 'package:args/command_runner.dart';
import 'package:crypto/crypto.dart';
import 'package:dartvel_cli/src/adoption/adoption_inventory.dart';
import 'package:dartvel_cli/src/adoption/adoption_plan.dart';
import 'package:dartvel_cli/src/agents/agent_docs.dart';
import 'package:dartvel_cli/src/agents/architecture_docs.dart';
import 'package:dartvel_cli/src/analysis/conventions_check.dart';
import 'package:dartvel_cli/src/analysis/syntax_check.dart';
import 'package:dartvel_cli/src/analysis/tooltip_lint.dart';
import 'package:dartvel_cli/src/build/app_entry.dart';
import 'package:dartvel_cli/src/build/app_id.dart' show dvAppIdDoctorLines;
import 'package:dartvel_cli/src/build/app_id.dart';
import 'package:dartvel_cli/src/build/build_target.dart';
import 'package:dartvel_cli/src/build/deep_link_files.dart';
import 'package:dartvel_cli/src/build/dev_studio.dart';
import 'package:dartvel_cli/src/build/display_settings.dart';
import 'package:dartvel_cli/src/build/ensure_path.dart';
import 'package:dartvel_cli/src/build/lazy_backfill_setting.dart';
import 'package:dartvel_cli/src/build/platform_scaffold.dart';
import 'package:dartvel_cli/src/build/release_server.dart';
import 'package:dartvel_cli/src/build/render_backends.dart';
import 'package:dartvel_cli/src/build/runtime_packages.dart';
import 'package:dartvel_cli/src/build/seo_head.dart';
import 'package:dartvel_cli/src/build/spec_status.dart';
import 'package:dartvel_cli/src/build/static_seo.dart' show dvGuardedRoutes;
import 'package:dartvel_cli/src/build/symbols_bundle.dart';
import 'package:dartvel_cli/src/build/symbols_upload.dart';
import 'package:dartvel_cli/src/build/target_packages.dart';
import 'package:dartvel_cli/src/build/webos_package.dart';
import 'package:dartvel_cli/src/commands/add_command.dart' as command_source0;
import 'package:dartvel_cli/src/commands/adopt_command.dart' as command_source1;
import 'package:dartvel_cli/src/commands/adopt_command.dart' show dvAdoptFromTerminal;
import 'package:dartvel_cli/src/commands/analyze_command.dart' as command_source2;
import 'package:dartvel_cli/src/commands/artifact_command.dart' as command_source3;
import 'package:dartvel_cli/src/commands/build_command.dart'
    show embeddedBuildPlatforms, dvTargetContextFor;
import 'package:dartvel_cli/src/commands/build_command.dart' show buildPlatformArguments;
import 'package:dartvel_cli/src/commands/build_command.dart' show dvTargetContextFor;
import 'package:dartvel_cli/src/commands/compatibility_check_command.dart' as command_source4;
import 'package:dartvel_cli/src/commands/dev_command.dart' as command_source5;
import 'package:dartvel_cli/src/commands/docs_command.dart' as command_source6;
import 'package:dartvel_cli/src/commands/dv_command_adapter.dart';
import 'package:dartvel_cli/src/commands/ensure_path_command.dart' as command_source7;
import 'package:dartvel_cli/src/commands/explain_command.dart' as command_source8;
import 'package:dartvel_cli/src/commands/flags_command.dart' as command_source9;
import 'package:dartvel_cli/src/commands/i18n_command.dart' as command_source10;
import 'package:dartvel_cli/src/commands/import_command.dart' as command_source11;
import 'package:dartvel_cli/src/commands/init_command.dart' as command_source12;
import 'package:dartvel_cli/src/commands/init_command.dart' show dvLocalPackagesDir;
import 'package:dartvel_cli/src/commands/inspect_command.dart' as command_source13;
import 'package:dartvel_cli/src/commands/mcp_command.dart' as command_source14;
import 'package:dartvel_cli/src/commands/migrate_code_command.dart' as command_source15;
import 'package:dartvel_cli/src/commands/plugin_command.dart' as command_source16;
import 'package:dartvel_cli/src/commands/prerender_command.dart' as command_source17;
import 'package:dartvel_cli/src/commands/push_command.dart' as command_source18;
import 'package:dartvel_cli/src/commands/routes_command.dart' as command_source19;
import 'package:dartvel_cli/src/commands/spec_command.dart' as command_source20;
import 'package:dartvel_cli/src/commands/store_command.dart' as command_source21;
import 'package:dartvel_cli/src/commands/symbols_command.dart' as command_source22;
import 'package:dartvel_cli/src/commands/targets_command.dart' as command_source23;
import 'package:dartvel_cli/src/commands/update_command.dart' as command_source24;
import 'package:dartvel_cli/src/commands/update_command.dart';
import 'package:dartvel_cli/src/commands/upgrade_command.dart' as command_source25;
import 'package:dartvel_cli/src/commands/version_command.dart' as command_source26;
import 'package:dartvel_cli/src/commands/version_command.dart' show dartvelCliVersion;
import 'package:dartvel_cli/src/commands/version_command.dart';
import 'package:dartvel_cli/src/commands/webos_command.dart' as command_source27;
import 'package:dartvel_cli/src/config/dartvel_config.dart';
import 'package:dartvel_cli/src/devclient/android_dev_client.dart';
import 'package:dartvel_cli/src/devclient/dev_client_attach.dart';
import 'package:dartvel_cli/src/devclient/dev_client_server.dart';
import 'package:dartvel_cli/src/devclient/dev_preview_link.dart';
import 'package:dartvel_cli/src/docs/docs_server.dart';
import 'package:dartvel_cli/src/docs/docs_site.dart';
import 'package:dartvel_cli/src/doctor/doctor.dart' as command_source28;
import 'package:dartvel_cli/src/doctor/kiosk_check.dart';
import 'package:dartvel_cli/src/doctor/memory_check.dart';
import 'package:dartvel_cli/src/doctor/module_check.dart';
import 'package:dartvel_cli/src/doctor/project_layout_check.dart';
import 'package:dartvel_cli/src/doctor/pubspec_overrides_check.dart';
import 'package:dartvel_cli/src/generators/flag_generator.dart';
import 'package:dartvel_cli/src/generators/routes_generator.dart';
import 'package:dartvel_cli/src/graph/kiosk_inspection.dart';
import 'package:dartvel_cli/src/graph/live_windows.dart';
import 'package:dartvel_cli/src/graph/module_mounts.dart';
import 'package:dartvel_cli/src/graph/project_graph.dart';
import 'package:dartvel_cli/src/graph/windowing_config.dart';
import 'package:dartvel_cli/src/i18n/extract.dart';
import 'package:dartvel_cli/src/import/openapi_import.dart';
import 'package:dartvel_cli/src/import/postman_import.dart';
import 'package:dartvel_cli/src/mcp/framework_mcp_server.dart';
import 'package:dartvel_cli/src/module_trust/module_lock.dart';
import 'package:dartvel_cli/src/modules/described_api.dart';
import 'package:dartvel_cli/src/modules/first_party.dart';
import 'package:dartvel_cli/src/modules/foreign/apple_module.dart';
import 'package:dartvel_cli/src/modules/foreign/apple_surface.dart';
import 'package:dartvel_cli/src/modules/foreign/dart_package_module.dart';
import 'package:dartvel_cli/src/modules/foreign/dart_surface.dart';
import 'package:dartvel_cli/src/modules/foreign/ffi_module.dart';
import 'package:dartvel_cli/src/modules/foreign/ffi_surface.dart';
import 'package:dartvel_cli/src/modules/foreign/ffi_wasm.dart';
import 'package:dartvel_cli/src/modules/foreign/jvm_module.dart';
import 'package:dartvel_cli/src/modules/foreign/jvm_surface.dart';
import 'package:dartvel_cli/src/modules/foreign/module_writer.dart';
import 'package:dartvel_cli/src/modules/foreign/npm_module.dart';
import 'package:dartvel_cli/src/modules/foreign/npm_surface.dart';
import 'package:dartvel_cli/src/modules/foreign/resolver.dart';
import 'package:dartvel_cli/src/modules/foreign/wasm_module.dart';
import 'package:dartvel_cli/src/modules/graphql_module.dart';
import 'package:dartvel_cli/src/modules/openapi_module.dart';
import 'package:dartvel_cli/src/modules/source_detection.dart';
import 'package:dartvel_cli/src/store/data_safety.dart';
import 'package:dartvel_cli/src/templates/project_templates.dart';
import 'package:dartvel_cli/src/update/self_update.dart';
import 'package:dartvel_cli/src/upgrade/code_migrations.dart';
import 'package:dartvel_cli/src/upgrade/design_imports.dart';
import 'package:dartvel_cli/src/upgrade/project_upgrade.dart';
import 'package:dartvel_cli/src/upgrade/upgrade_plan.dart';
import 'package:dartvel_cli/src/utils/build_runner.dart' show hasPubDependency;
import 'package:dartvel_cli/src/utils/build_runner.dart' show readPubspecYaml;
import 'package:dartvel_cli/src/utils/build_runner.dart';
import 'package:dartvel_cli/src/utils/chunked_artifact.dart';
import 'package:dartvel_cli/src/utils/lan_address.dart';
import 'package:dartvel_cli/src/utils/linux_utils.dart';
import 'package:dartvel_cli/src/utils/logger.dart';
import 'package:dartvel_core/config.dart' show dvWithPlatforms;
import 'package:dartvel_core/dartvel.dart'
    show
        DVCommand,
        DVCompatibilityCheck,
        DVCompatibilityVerdict,
        DVProtocolLock,
        DVProtocolPlan,
        DVProtocolProblem,
        DVProtocolRelease,
        DVProtocolSessionSample,
        DVProtocolVersionPlan,
        DVProtocolWindow;
import 'package:dartvel_core/dartvel.dart'
    show DVAdminMount, DVCommand, DVCommandLine, DVCommandUsageError, DVPreviewAppLink, DVStudioDevGrant;
import 'package:dartvel_core/dartvel.dart'
    show DVCommand, DVCommandUsageError, DVModuleEnvironment, DVModuleOutcome;
import 'package:dartvel_core/dartvel.dart'
    show DVCommand, DVWebPushKeyPair, dvWebPushBase64Encode;
import 'package:dartvel_core/dartvel.dart' show DVCommand, DVCrashConfig;
import 'package:dartvel_core/dartvel.dart' show DVCommand, DVDiagnostic, DVDiagnostics;
import 'package:dartvel_core/dartvel.dart' show DVCommand, DVKioskTarget, dvPlatformTargets;
import 'package:dartvel_core/dartvel.dart' show DVCommand;
import 'package:dartvel_core/framework.dart' show DVCommandUsageError;
import 'package:dartvel_shelf/symbols.dart' show DVNativeStackSymbolizer;
import 'package:file/local.dart';
import 'package:glob/glob.dart';
import 'package:path/path.dart' as p;
import 'package:pub_semver/pub_semver.dart';
import 'package:watcher/watcher.dart';
import 'package:yaml/yaml.dart';

Future<void> _addCommand(
  List<String> source, {
  @DVCommand.option(
    allowed: <String>['unavailable', 'noop'],
    help: 'What an operation does in an environment the source cannot '
        'run in, instead of crossing to the backend where it can. '
        'Written into the module per operation.',
  )
  String? elsewhere,
  @DVCommand.option(
    name: 'class',
    help: 'For a JVM library: a class whose static methods the module '
        'exposes, dotted. Repeat it for more than one.',
  )
  List<String> classes = const <String>[],
  @DVCommand.option(name: 'as', help: 'The id the parent knows the module by.') String? id,
  @DVCommand.option(help: 'Where the parent serves it.') String? mount,
  @DVCommand.option(
    help: 'The endpoint a described API is called at. Required for a '
        'GraphQL schema, which names no server of its own.',
  )
  String? url,
  @DVCommand.option(negatable: false, help: 'Print the installation plan and change nothing.') bool dryRun = false,
  // The project to add to; the working directory when absent.
  @DVCommand.option(fromHost: true) String? root,
  // The network, for a source that is fetched.
  @DVCommand.option(fromHost: true) DVSourceFetcher fetcher = const DVSourceFetcher(),
}) =>
    command_source0.AddCommand.add(
      source,
      root: root,
      fetcher: fetcher,
      elsewhere: elsewhere,
      classes: classes,
      id: id,
      mount: mount,
      url: url,
      dryRun: dryRun,
    );

Future<int> _initCommand(
  List<String> folder, {
  @DVCommand.option(
    negatable: false,
    help: 'Print the compatibility report and the pubspec changes; write '
        'nothing.',
  )
  bool dryRun = false,
  @DVCommand.option(
    abbr: 'y',
    negatable: false,
    help: 'Apply without asking. Required where there is no terminal to '
        'ask at.',
  )
  bool yes = false,
  // The runner the command is registered in, which runs `create`.
  @DVCommand.option(fromHost: true) CommandRunner<void>? runner,
}) async {
  // With no project here, there is nothing to add Dartvel to: `init` makes
  // one, exactly as `create` does, asking first whether this folder is it.
  if (folder.isNotEmpty || command_source1.dvInitCreatesProject(Directory.current.path)) {
    await runner!.run(<String>['create', ...folder]);
    return 0;
  }
  return command_source1.dvAdoptFromTerminal(Directory.current.path, dryRun: dryRun, assumeYes: yes);
}

Future<void> _analyzeCommand(
  List<String> analysis, {
  @DVCommand.option(negatable: false, help: 'Emit the published measurements as JSON.') bool json = false,
  // The project; the working directory when absent. A test passes its own,
  // because that directory is one value shared by every suite in the process.
  @DVCommand.option(fromHost: true) String? root,
}) =>
    command_source2.DartvelAnalyze(root: root).run(analysis, asJson: json);

Future<void> _artifactSplitCommand(
  List<String> rest, {
  @DVCommand.option(abbr: 'o', help: 'Directory to write the chunks and manifest into.') String out = '.',
  // The literal is defaultChunkSize (90 MiB), which help shows as the default.
  @DVCommand.option(help: 'Bytes per chunk. The default is under GitHub\'s 100 MB hard block.')
  String chunkSize = '94371840',
}) =>
    command_source3.dvArtifactSplit(rest, out: out, chunkSize: chunkSize);

Future<void> _artifactJoinCommand(
  List<String> rest, {
  @DVCommand.option(
    abbr: 'o',
    help: 'Where to write the rebuilt file. Defaults to the manifest\'s '
        'own name, beside it.',
  )
  String? out,
}) =>
    command_source3.dvArtifactJoin(rest, out: out);

Future<int> _compatibilityCheckCommand({
  @DVCommand.option(
    valueHelp: 'environment',
    help: 'The environment whose clients the build is checked against, '
        'e.g. production. Needs --histogram.',
  )
  String? against,
  @DVCommand.option(
    valueHelp: 'file',
    help: 'JSON sessions per protocol version per day, exported from '
        'monitoring for that environment: '
        '{"samples": [{"protocol": 6, "day": "2026-09-10", '
        '"sessions": 1200}]}.',
  )
  String? histogram,
  @DVCommand.option(
    valueHelp: 'reason',
    help: 'Let a refused deploy through. The reason is logged with the '
        'histogram it overrode, in .dartvel/compatibility-overrides.jsonl.',
  )
  String? override,
}) =>
    command_source4.dvRunCompatibilityCheck(
      Directory.current.path,
      against: against,
      histogramPath: histogram,
      overrideReason: override,
      now: DateTime.now().toUtc(),
      out: stdout.writeln,
    );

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
    command_source5.DartvelDev(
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
    command_source6.dvRunDocsCommand(output: output, serve: serve, port: port, fatalWarnings: fatalWarnings);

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
    command_source7.DartvelEnsurePath().run(dryRun: dryRun, system: system, directory: directory);

void _explainCommand(List<String> code) => Logger.log(command_source8.dvExplain(code));

Future<void> _flagsListCommand() async {
  final String root = Directory.current.path;
  stdout.writeln(await command_source9.dvFlagsList(root: root, pkgName: command_source9.dvFlagsPackageName(root)));
}

Future<void> _flagsPruneCommand() async {
  final String root = Directory.current.path;
  stdout.writeln(await command_source9.dvFlagsPrune(
    root: root,
    pkgName: command_source9.dvFlagsPackageName(root),
    now: DateTime.now().toUtc(),
  ));
}

Future<void> _i18nExtractCommand({
  @DVCommand.option(abbr: 'l', help: 'Locales to write. Defaults to the catalogues already present.')
  List<String> locale = const <String>[],
}) =>
    command_source10.DartvelI18nExtract().run(locale: locale);

Future<void> _i18nCheckCommand({
  @DVCommand.option(negatable: false, help: 'Exit non-zero when a locale is missing a translation.') bool strict = false,
}) =>
    command_source10.DartvelI18nCheck().run(strict: strict);

Future<void> _importOpenapiCommand(
  List<String> rest, {
  @DVCommand.option(negatable: false, help: 'List what would be written, and write nothing.') bool dryRun = false,
  @DVCommand.option(negatable: false, help: 'Replace files that are already there.') bool overwrite = false,
  @DVCommand.option(fromHost: true) String? root,
}) =>
    command_source11.DVOpenApiImporter(root: root).run(rest, dryRun: dryRun, overwrite: overwrite);

Future<void> _importPostmanCommand(
  List<String> rest, {
  @DVCommand.option(negatable: false, help: 'List what would be written, and write nothing.') bool dryRun = false,
  @DVCommand.option(negatable: false, help: 'Replace files that are already there.') bool overwrite = false,
  @DVCommand.option(fromHost: true) String? root,
}) =>
    command_source11.DVPostmanImporter(root: root).run(rest, dryRun: dryRun, overwrite: overwrite);

Future<void> _createCommand(
  List<String> folder, {
  @DVCommand.option(help: 'Include web platform') bool web = true,
  @DVCommand.option(help: 'Include mobile platforms') bool mobile = true,
  @DVCommand.option(help: 'Include desktop platforms') bool desktop = true,
  // Reserved: accepted and not used yet.
  // ignore: unused_element_parameter
  @DVCommand.option(help: 'Enable SSR/SSG features') bool ssr = false,
  @DVCommand.option(
    help: 'The package name, when it should differ from the folder\'s. '
        'Lowercase with underscores, as `flutter create` requires.',
  )
  String? projectName,
  @DVCommand.option(
    abbr: 'o',
    help: 'Your organisation, reverse-domain (digital.sigmadev). The '
        'application id becomes <org>.<project name>. Never com.example.',
  )
  String? org,
  @DVCommand.option(
    help: 'Your organisation\'s web domain (sigmadev.digital); reversed '
        'into the organisation when --org is not given.',
  )
  String? domain,
  // The same two as `dartvel init`: in a project Dartvel did not make,
  // create adopts it exactly as init does.
  @DVCommand.option(negatable: false, help: 'In an existing project: print the adoption plan; write nothing.')
  bool dryRun = false,
  @DVCommand.option(abbr: 'y', negatable: false, help: 'In an existing project: apply the adoption plan without asking.')
  bool yes = false,
  // Where the developer's `.dartvel/config.yaml` is looked for; the user's
  // home directory when absent.
  @DVCommand.option(fromHost: true) String? home,
}) =>
    command_source12.DartvelCreate(home: home).run(
      folder,
      web: web,
      mobile: mobile,
      desktop: desktop,
      requestedName: projectName,
      orgOption: org,
      domain: domain,
      dryRun: dryRun,
      yes: yes,
    );

Future<void> _inspectCommand(
  List<String> inspector, {
  @DVCommand.option(negatable: false, help: 'Emit the graph as JSON. The shape is versioned by graphVersion.')
  bool json = false,
  @DVCommand.option(
    help: 'For kiosk: the device profile a build would select, whose kiosk '
        'entry goes over the section.',
  )
  String? deviceProfile,
  // The project; the working directory when absent. A test passes its own.
  @DVCommand.option(fromHost: true) String? root,
}) =>
    command_source13.DartvelInspect(root: root).run(inspector, asJson: json, deviceProfile: deviceProfile);

Future<void> _mcpCommand() async {
  // Diagnostics go to stderr. stdout belongs to the protocol.
  stderr.writeln('dartvel mcp: serving the project graph for ${Directory.current.path}');
  await DartvelFrameworkMcpServer(root: Directory.current.path).serve();
}

Future<int> _migrateCodeCommand({
  @DVCommand.option(negatable: false, help: 'Write the rewrites. Without it nothing is written.') bool apply = false,
}) =>
    command_source15.dvRunMigrateCode(Directory.current.path, apply: apply, out: stdout.writeln);

Future<void> _pluginAddCommand(
  List<String> rest, {
  @DVCommand.option(abbr: 'n', help: 'Plugin name (e.g., auth, analytics)') String? name,
  @DVCommand.option(fromHost: true) String? root,
}) =>
    command_source16.DartvelPluginAdd(root: root).run(rest, pluginName: name);

void _pluginListCommand() {
  Logger.log('Available plugins:');
  Logger.log('  • auth       - Authentication scaffolding (login/logout/me)');
  Logger.log('  • analytics  - Analytics tracking utilities');
  Logger.log('');
  Logger.log('Add a plugin: dartvel plugin add <name>');
}

void _pluginRemoveCommand({@DVCommand.option(fromHost: true) String? root}) => command_source16.dvRemovePlugins(root ?? Directory.current.path);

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
  final ({String publicKey, String privateKey}) keys = command_source18.dvGenerateVapidKeys();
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
}) => command_source20.dvSpecStatus(contracts: contracts);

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
}) => command_source21.dvStoreDataSafety(
  root: root ?? Directory.current.path,
  out: printLine ?? stdout.writeln,
  format: format,
  directory: out,
  templatePath: template,
  unverified: unverifiedIds,
);

void _symbolsCollectCommand({
  @DVCommand.option(help: 'The release the bundle is for. Defaults to the pubspec version.') String? release,
}) {
  final DVSymbolsCollection result = command_source22.dvCollectProjectSymbols(Directory.current.path, release: release);
  for (final String warning in result.warnings) {
    Logger.log('⚠️  $warning');
  }
  if (result.isEmpty) {
    exitCode = 1;
    return;
  }
  Logger.log('✅ ${result.manifest.files.length} file(s) for '
      '${result.manifest.release} in ${p.relative(result.directory)}');
}

Future<void> _symbolsUploadCommand({
  @DVCommand.option(help: 'The backend\'s origin. Defaults to dartvel.crashes.symbols.url.') String? url,
  @DVCommand.option(help: 'The release to upload. Defaults to the pubspec version.') String? release,
  @DVCommand.option(help: 'A bundle directory to upload instead.') String? dir,
}) async {
  final bool ok = await command_source22.dvUploadProjectSymbols(
    Directory.current.path,
    origin: url == null ? null : Uri.parse(url),
    release: release,
    directory: dir,
  );
  if (!ok) exitCode = 1;
}

Future<void> _targetsCommand(
  // `add` is read from the arguments rather than declared as a subcommand: a
  // command with subcommands cannot run on its own, and `dartvel targets`
  // alone is the listing.
  List<String> rest, {
  @DVCommand.option(
    help: 'With add: a local checkout of the package, instead of the '
        'git repository (for development). For `add pro`, the runtimes '
        'package is taken from beside it.',
  )
  String? path,
  // The literal is dvTargetsProGitUrl, which help shows as the default.
  @DVCommand.option(help: 'With add: the repository the package is fetched from.')
  String gitUrl = 'https://github.com/Danroyal001/dartvel_enterprise.git',
  @DVCommand.option(help: 'With add: a branch, tag or commit to pin.') String? gitRef,
  @DVCommand.option(fromHost: true) String? root,
  @DVCommand.option(fromHost: true) command_source23.TargetsProcessRun? processRun,
}) =>
    command_source23.DartvelTargets(root: root, processRun: processRun).run(rest, path: path, gitUrl: gitUrl, gitRef: gitRef);

Future<void> _updateCommand({
  @DVCommand.option(negatable: false, help: 'Report whether an update exists without installing it.')
  bool check = false,
  @DVCommand.option(negatable: false, help: 'Reinstall even when the running version is already the latest.')
  bool force = false,
}) =>
    command_source24.DartvelUpdate().run(checkOnly: check, force: force);

Future<int> _upgradeCommand({
  @DVCommand.option(
    negatable: false,
    help: 'Report what the upgrade changes across the toolchain, '
        'dependencies, source, generated code, protocol, database, modules, '
        'plugins and deployment. Writes nothing.',
  )
  bool plan = false,
  @DVCommand.option(
    negatable: false,
    help: 'Move the Dartvel packages in this project\'s pubspec.yaml (and '
        'its local modules) to this CLI\'s release, then resolve them. '
        'This is how a project on 0.13.x moves to 3.47 and later, which '
        '`pub upgrade` alone cannot do.',
  )
  bool project = false,
}) =>
    command_source25.dvRunUpgrade(Directory.current.path, plan: plan, project: project, out: stdout.writeln);

Future<void> _versionCommand() async {
  const version = command_source26.dartvelCliVersion;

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

void _webosVerifyPackageCommand(List<String> rest) => command_source27.dvVerifyWebosPackage(rest);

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
    allowedFrom: command_source28.dvDoctorTargets,
  )
  List<String> target = const <String>[],
  // The project checked by --modules, --target and --conventions; the
  // current directory when absent. Set by the host (a test), never the line.
  @DVCommand.option(fromHost: true)
  String? root,
}) =>
    command_source28.DartvelDoctor(root: root).run(modules: modules, conventions: conventions, targets: target);

/// The groups of subcommands this project declares with @DVCommand.group.
const List<dv_framework.DVCommandGroupSpec> dartvelCommandGroups = <dv_framework.DVCommandGroupSpec>[
  dv_framework.DVCommandGroupSpec(name: 'artifact', description: 'Split a large build artifact into committable chunks, or rejoin them.'),
  dv_framework.DVCommandGroupSpec(name: 'flags', description: 'List the declared feature flags, and the ones past their expiry.'),
  dv_framework.DVCommandGroupSpec(name: 'i18n', description: 'Extract translatable strings and check locale catalogues.'),
  dv_framework.DVCommandGroupSpec(name: 'import', description: 'Bring an external description into the project.'),
  dv_framework.DVCommandGroupSpec(name: 'plugin', description: 'Manage Dartvel plugins.'),
  dv_framework.DVCommandGroupSpec(name: 'push', description: 'Push notification setup: Web Push VAPID keys.'),
  dv_framework.DVCommandGroupSpec(name: 'spec', description: 'Inspect the specification status index.'),
  dv_framework.DVCommandGroupSpec(name: 'store', description: 'Answers the app stores ask for, from the project.'),
  dv_framework.DVCommandGroupSpec(name: 'symbols', description: 'Collect a release build\'s mapping and debug symbols, and upload them to the crash backend.'),
  dv_framework.DVCommandGroupSpec(name: 'webos', description: 'Inspect and verify assembled webOS packages.'),
];

/// Every command this project declares, in path then declaration order.
const List<dv_framework.DVCommandSpec> dartvelCommands = <dv_framework.DVCommandSpec>[
  dv_framework.DVCommandSpec(
    name: 'add',
    description: 'Resolve a capability source into a module the parent mounts.',
    function: _addCommand,
    invocation: 'dartvel add <source> [--as <id>] [--dry-run]',
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'source', type: .strings, positional: true, required: true),
      dv_framework.DVCommandParameter(name: 'elsewhere', type: .string, allowed: <String>['unavailable', 'noop'], help: 'What an operation does in an environment the source cannot run in, instead of crossing to the backend where it can. Written into the module per operation.'),
      dv_framework.DVCommandParameter(name: 'classes', type: .strings, defaultText: 'const <String>[]', defaultValue: <String>[], option: 'class', help: 'For a JVM library: a class whose static methods the module exposes, dotted. Repeat it for more than one.'),
      dv_framework.DVCommandParameter(name: 'id', type: .string, option: 'as', help: 'The id the parent knows the module by.'),
      dv_framework.DVCommandParameter(name: 'mount', type: .string, help: 'Where the parent serves it.'),
      dv_framework.DVCommandParameter(name: 'url', type: .string, help: 'The endpoint a described API is called at. Required for a GraphQL schema, which names no server of its own.'),
      dv_framework.DVCommandParameter(name: 'dryRun', type: .flag, defaultText: 'false', defaultValue: false, negatable: false, help: 'Print the installation plan and change nothing.'),
      dv_framework.DVCommandParameter(name: 'root', type: .host),
      dv_framework.DVCommandParameter(name: 'fetcher', type: .host, defaultText: 'const DVSourceFetcher()'),
    ],
  ),
  dv_framework.DVCommandSpec(
    name: 'init',
    description: 'Add Dartvel to an existing project: the dependency and the dartvel: key, nothing else.',
    function: _initCommand,
    invocation: 'dartvel init [<folder>] [--dry-run] [--yes]',
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'folder', type: .strings, positional: true, required: true),
      dv_framework.DVCommandParameter(name: 'dryRun', type: .flag, defaultText: 'false', defaultValue: false, negatable: false, help: 'Print the compatibility report and the pubspec changes; write nothing.'),
      dv_framework.DVCommandParameter(name: 'yes', type: .flag, defaultText: 'false', defaultValue: false, abbr: 'y', negatable: false, help: 'Apply without asking. Required where there is no terminal to ask at.'),
      dv_framework.DVCommandParameter(name: 'runner', type: .host),
    ],
  ),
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
    name: 'compatibility-check',
    description: 'Check the build\'s protocol against the clients an environment serves.',
    function: _compatibilityCheckCommand,
    invocation: 'dartvel compatibility-check [--against <environment> --histogram <file>] [--override <reason>]',
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'against', type: .string, valueHelp: 'environment', help: 'The environment whose clients the build is checked against, e.g. production. Needs --histogram.'),
      dv_framework.DVCommandParameter(name: 'histogram', type: .string, valueHelp: 'file', help: 'JSON sessions per protocol version per day, exported from monitoring for that environment: {"samples": [{"protocol": 6, "day": "2026-09-10", "sessions": 1200}]}.'),
      dv_framework.DVCommandParameter(name: 'override', type: .string, valueHelp: 'reason', help: 'Let a refused deploy through. The reason is logged with the histogram it overrode, in .dartvel/compatibility-overrides.jsonl.'),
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
    name: 'i18n extract',
    description: 'Collect translatable strings into lib/l10n/app_<locale>.arb.',
    function: _i18nExtractCommand,
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'locale', type: .strings, defaultText: 'const <String>[]', defaultValue: <String>[], abbr: 'l', help: 'Locales to write. Defaults to the catalogues already present.'),
    ],
  ),
  dv_framework.DVCommandSpec(
    name: 'i18n check',
    description: 'Report untranslated and stale keys in each locale catalogue.',
    function: _i18nCheckCommand,
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'strict', type: .flag, defaultText: 'false', defaultValue: false, negatable: false, help: 'Exit non-zero when a locale is missing a translation.'),
    ],
  ),
  dv_framework.DVCommandSpec(
    name: 'import openapi',
    description: 'Generate models and a typed client from an OpenAPI document.',
    function: _importOpenapiCommand,
    invocation: 'dartvel import openapi <file|url>',
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'rest', type: .strings, positional: true, required: true),
      dv_framework.DVCommandParameter(name: 'dryRun', type: .flag, defaultText: 'false', defaultValue: false, negatable: false, help: 'List what would be written, and write nothing.'),
      dv_framework.DVCommandParameter(name: 'overwrite', type: .flag, defaultText: 'false', defaultValue: false, negatable: false, help: 'Replace files that are already there.'),
      dv_framework.DVCommandParameter(name: 'root', type: .host),
    ],
  ),
  dv_framework.DVCommandSpec(
    name: 'import postman',
    description: 'Generate a typed client from a Postman collection export.',
    function: _importPostmanCommand,
    invocation: 'dartvel import postman <file|url>',
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'rest', type: .strings, positional: true, required: true),
      dv_framework.DVCommandParameter(name: 'dryRun', type: .flag, defaultText: 'false', defaultValue: false, negatable: false, help: 'List what would be written, and write nothing.'),
      dv_framework.DVCommandParameter(name: 'overwrite', type: .flag, defaultText: 'false', defaultValue: false, negatable: false, help: 'Replace files that are already there.'),
      dv_framework.DVCommandParameter(name: 'root', type: .host),
    ],
  ),
  dv_framework.DVCommandSpec(
    name: 'create',
    description: 'Create a Dartvel project, or add Dartvel to the project already in the folder (the same as dartvel init). (Aliases: new)',
    function: _createCommand,
    invocation: 'dartvel create [<folder>] [--project-name <name>]',
    aliases: <String>['new'],
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'folder', type: .strings, positional: true, required: true),
      dv_framework.DVCommandParameter(name: 'web', type: .flag, defaultText: 'true', defaultValue: true, help: 'Include web platform'),
      dv_framework.DVCommandParameter(name: 'mobile', type: .flag, defaultText: 'true', defaultValue: true, help: 'Include mobile platforms'),
      dv_framework.DVCommandParameter(name: 'desktop', type: .flag, defaultText: 'true', defaultValue: true, help: 'Include desktop platforms'),
      dv_framework.DVCommandParameter(name: 'ssr', type: .flag, defaultText: 'false', defaultValue: false, help: 'Enable SSR/SSG features'),
      dv_framework.DVCommandParameter(name: 'projectName', type: .string, help: 'The package name, when it should differ from the folder\'s. Lowercase with underscores, as `flutter create` requires.'),
      dv_framework.DVCommandParameter(name: 'org', type: .string, abbr: 'o', help: 'Your organisation, reverse-domain (digital.sigmadev). The application id becomes <org>.<project name>. Never com.example.'),
      dv_framework.DVCommandParameter(name: 'domain', type: .string, help: 'Your organisation\'s web domain (sigmadev.digital); reversed into the organisation when --org is not given.'),
      dv_framework.DVCommandParameter(name: 'dryRun', type: .flag, defaultText: 'false', defaultValue: false, negatable: false, help: 'In an existing project: print the adoption plan; write nothing.'),
      dv_framework.DVCommandParameter(name: 'yes', type: .flag, defaultText: 'false', defaultValue: false, abbr: 'y', negatable: false, help: 'In an existing project: apply the adoption plan without asking.'),
      dv_framework.DVCommandParameter(name: 'home', type: .host),
    ],
  ),
  dv_framework.DVCommandSpec(
    name: 'inspect',
    description: 'Inspect the project graph: routes, models, functions and jobs.',
    function: _inspectCommand,
    invocation: 'dartvel inspect [routes|models|model <Name>|modules|functions|function <name>|jobs|windows|kiosk|adoption] [--json] [--device-profile <id>]',
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'inspector', type: .strings, positional: true, required: true),
      dv_framework.DVCommandParameter(name: 'json', type: .flag, defaultText: 'false', defaultValue: false, negatable: false, help: 'Emit the graph as JSON. The shape is versioned by graphVersion.'),
      dv_framework.DVCommandParameter(name: 'deviceProfile', type: .string, help: 'For kiosk: the device profile a build would select, whose kiosk entry goes over the section.'),
      dv_framework.DVCommandParameter(name: 'root', type: .host),
    ],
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
    name: 'plugin add',
    description: 'Add a plugin to your project.',
    function: _pluginAddCommand,
    invocation: 'dartvel plugin add [arguments]',
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'rest', type: .strings, positional: true, required: true),
      dv_framework.DVCommandParameter(name: 'name', type: .string, abbr: 'n', help: 'Plugin name (e.g., auth, analytics)'),
      dv_framework.DVCommandParameter(name: 'root', type: .host),
    ],
  ),
  dv_framework.DVCommandSpec(
    name: 'plugin list',
    description: 'List available plugins.',
    function: _pluginListCommand,
  ),
  dv_framework.DVCommandSpec(
    name: 'plugin remove',
    description: 'Remove a plugin from your project.',
    function: _pluginRemoveCommand,
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'root', type: .host),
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
    name: 'symbols collect',
    description: 'Gather the R8 mapping, Flutter split-debug-info and native symbols of the last Android release build into build/symbols/<release>.',
    function: _symbolsCollectCommand,
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'release', type: .string, help: 'The release the bundle is for. Defaults to the pubspec version.'),
    ],
  ),
  dv_framework.DVCommandSpec(
    name: 'symbols upload',
    description: 'Send build/symbols/<release> to the crash backend. The token is read from DARTVEL_SYMBOLS_TOKEN.',
    function: _symbolsUploadCommand,
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'url', type: .string, help: 'The backend\'s origin. Defaults to dartvel.crashes.symbols.url.'),
      dv_framework.DVCommandParameter(name: 'release', type: .string, help: 'The release to upload. Defaults to the pubspec version.'),
      dv_framework.DVCommandParameter(name: 'dir', type: .string, help: 'A bundle directory to upload instead.'),
    ],
  ),
  dv_framework.DVCommandSpec(
    name: 'targets',
    description: 'List the build targets this install can build, and add the paid packages: dartvel targets add pro (targets and runtimes) or dartvel targets add runtimes (runtimes only).',
    function: _targetsCommand,
    invocation: 'dartvel targets [add pro|runtimes]',
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'rest', type: .strings, positional: true, required: true),
      dv_framework.DVCommandParameter(name: 'path', type: .string, help: 'With add: a local checkout of the package, instead of the git repository (for development). For `add pro`, the runtimes package is taken from beside it.'),
      dv_framework.DVCommandParameter(name: 'gitUrl', type: .string, defaultText: '\'https://github.com/Danroyal001/dartvel_enterprise.git\'', defaultValue: 'https://github.com/Danroyal001/dartvel_enterprise.git', help: 'With add: the repository the package is fetched from.'),
      dv_framework.DVCommandParameter(name: 'gitRef', type: .string, help: 'With add: a branch, tag or commit to pin.'),
      dv_framework.DVCommandParameter(name: 'root', type: .host),
      dv_framework.DVCommandParameter(name: 'processRun', type: .host),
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
    name: 'upgrade',
    description: 'Upgrade the CLI, plan a project upgrade with --plan, or move a project to this CLI\'s release with --project.',
    function: _upgradeCommand,
    invocation: 'dartvel upgrade [--plan | --project]',
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'plan', type: .flag, defaultText: 'false', defaultValue: false, negatable: false, help: 'Report what the upgrade changes across the toolchain, dependencies, source, generated code, protocol, database, modules, plugins and deployment. Writes nothing.'),
      dv_framework.DVCommandParameter(name: 'project', type: .flag, defaultText: 'false', defaultValue: false, negatable: false, help: 'Move the Dartvel packages in this project\'s pubspec.yaml (and its local modules) to this CLI\'s release, then resolve them. This is how a project on 0.13.x moves to 3.47 and later, which `pub upgrade` alone cannot do.'),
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
      dv_framework.DVCommandParameter(name: 'target', type: .strings, defaultText: 'const <String>[]', defaultValue: <String>[], help: 'Validate the toolchain for an embedded or TV build target, answer for a paid target through its package (or say how to get it), or, for android and ios, the deep-link verification documents the declared domains serve. Comma-separate several: --target android,ios.', allowedFrom: command_source28.dvDoctorTargets),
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
