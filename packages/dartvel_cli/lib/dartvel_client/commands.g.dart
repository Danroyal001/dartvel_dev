// GENERATED – do not edit. `dartvel routes` writes this from the @DVCommand functions in lib/.
// ignore_for_file: unused_import, unused_shown_name, prefer_final_locals, avoid_print
import 'dart:io' as dv_io;

import 'package:dartvel_core/framework.dart' as dv_framework;
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'package:args/args.dart';
import 'package:args/command_runner.dart' show UsageException;
import 'package:args/command_runner.dart';
import 'package:crypto/crypto.dart';
import 'package:dartvel_cli/src/adoption/local_schema.dart';
import 'package:dartvel_cli/src/analysis/conventions_check.dart';
import 'package:dartvel_cli/src/analysis/syntax_check.dart';
import 'package:dartvel_cli/src/analysis/tooltip_lint.dart';
import 'package:dartvel_cli/src/build/android_release_hardening.dart' show dvAndroidSigningEnvironmentFor;
import 'package:dartvel_cli/src/build/app_id.dart' show dvAppIdDoctorLines;
import 'package:dartvel_cli/src/build/build_target.dart';
import 'package:dartvel_cli/src/build/capture_verification.dart';
import 'package:dartvel_cli/src/build/conpty_windows.dart';
import 'package:dartvel_cli/src/build/deep_link_files.dart';
import 'package:dartvel_cli/src/build/engine_build.dart';
import 'package:dartvel_cli/src/build/page_shots.dart' show DVShotSize, dvParseShotSizes;
import 'package:dartvel_cli/src/build/page_shots.dart';
import 'package:dartvel_cli/src/build/pty_capture.dart';
import 'package:dartvel_cli/src/build/pwa_sync_verification.dart';
import 'package:dartvel_cli/src/build/render_backends.dart';
import 'package:dartvel_cli/src/build/spec_status.dart';
import 'package:dartvel_cli/src/build/static_seo.dart' show dvGuardedRoutes;
import 'package:dartvel_cli/src/build/studio_shots.dart';
import 'package:dartvel_cli/src/build/target_packages.dart';
import 'package:dartvel_cli/src/cloud/cloud_build.dart';
import 'package:dartvel_cli/src/cloud/cloud_client.dart';
import 'package:dartvel_cli/src/commands/admin_command.dart' as command_source0;
import 'package:dartvel_cli/src/commands/ai_command.dart' as command_source1;
import 'package:dartvel_cli/src/commands/analyze_command.dart' as command_source2;
import 'package:dartvel_cli/src/commands/build_command.dart'
    show embeddedBuildPlatforms, dvTargetContextFor;
import 'package:dartvel_cli/src/commands/cache_command.dart' as command_source3;
import 'package:dartvel_cli/src/commands/capture_command.dart' as command_source4;
import 'package:dartvel_cli/src/commands/db_command.dart' as command_source5;
import 'package:dartvel_cli/src/commands/db_command.dart' show dvDatabaseSettings;
import 'package:dartvel_cli/src/commands/dv_command_adapter.dart';
import 'package:dartvel_cli/src/commands/engine_command.dart' as command_source6;
import 'package:dartvel_cli/src/commands/explain_command.dart' as command_source7;
import 'package:dartvel_cli/src/commands/firefox_capture_command.dart' as command_source8;
import 'package:dartvel_cli/src/commands/firefox_capture_command.dart';
import 'package:dartvel_cli/src/commands/flags_command.dart' as command_source9;
import 'package:dartvel_cli/src/commands/generate_command.dart' as command_source10;
import 'package:dartvel_cli/src/commands/infra_command.dart' as command_source11;
import 'package:dartvel_cli/src/commands/key_command.dart' as command_source12;
import 'package:dartvel_cli/src/commands/modules_command.dart' as command_source13;
import 'package:dartvel_cli/src/commands/observability_commands.dart' as command_source14;
import 'package:dartvel_cli/src/commands/page_shots_capture_command.dart' as command_source15;
import 'package:dartvel_cli/src/commands/page_shots_capture_command.dart';
import 'package:dartvel_cli/src/commands/privacy_command.dart' as command_source16;
import 'package:dartvel_cli/src/commands/pty_capture_command.dart' as command_source17;
import 'package:dartvel_cli/src/commands/pty_capture_command.dart';
import 'package:dartvel_cli/src/commands/pwa_sync_capture_command.dart' as command_source18;
import 'package:dartvel_cli/src/commands/pwa_sync_capture_command.dart';
import 'package:dartvel_cli/src/commands/queue_command.dart' as command_source19;
import 'package:dartvel_cli/src/commands/routes_command.dart' as command_source20;
import 'package:dartvel_cli/src/commands/shell_command.dart' as command_source21;
import 'package:dartvel_cli/src/commands/spec_command.dart' as command_source22;
import 'package:dartvel_cli/src/commands/studio_shots_capture_command.dart' as command_source23;
import 'package:dartvel_cli/src/commands/studio_shots_capture_command.dart';
import 'package:dartvel_cli/src/commands/test_command.dart' as command_source24;
import 'package:dartvel_cli/src/commands/update_command.dart' as command_source25;
import 'package:dartvel_cli/src/commands/updates_command.dart' as command_source26;
import 'package:dartvel_cli/src/commands/version_command.dart' as command_source27;
import 'package:dartvel_cli/src/commands/version_command.dart';
import 'package:dartvel_cli/src/config/dartvel_config.dart';
import 'package:dartvel_cli/src/doctor/doctor.dart' as command_source28;
import 'package:dartvel_cli/src/doctor/kiosk_check.dart';
import 'package:dartvel_cli/src/doctor/memory_check.dart';
import 'package:dartvel_cli/src/doctor/module_check.dart';
import 'package:dartvel_cli/src/doctor/project_layout_check.dart';
import 'package:dartvel_cli/src/doctor/pubspec_overrides_check.dart';
import 'package:dartvel_cli/src/generators/analytics_generator.dart';
import 'package:dartvel_cli/src/generators/annotation_args.dart';
import 'package:dartvel_cli/src/generators/flag_generator.dart';
import 'package:dartvel_cli/src/generators/generate_check.dart';
import 'package:dartvel_cli/src/generators/primary_constructors.dart';
import 'package:dartvel_cli/src/generators/privacy_declarations.dart';
import 'package:dartvel_cli/src/generators/routes_generator.dart' as routes;
import 'package:dartvel_cli/src/generators/routes_generator.dart';
import 'package:dartvel_cli/src/graph/live_windows.dart';
import 'package:dartvel_cli/src/graph/module_manifest.dart';
import 'package:dartvel_cli/src/graph/module_mounts.dart';
import 'package:dartvel_cli/src/infra/ssh_host.dart';
import 'package:dartvel_cli/src/module_trust/module_lock.dart';
import 'package:dartvel_cli/src/module_trust/module_publish.dart';
import 'package:dartvel_cli/src/module_trust/module_trust.dart';
import 'package:dartvel_cli/src/module_trust/package_digest.dart';
import 'package:dartvel_cli/src/secrets/secrets_analysis.dart';
import 'package:dartvel_cli/src/update/self_update.dart';
import 'package:dartvel_cli/src/updates/self_hosted_updates.dart';
import 'package:dartvel_cli/src/utils/logger.dart';
import 'package:dartvel_cli/src/utils/toolchain.dart' show isCiEnvironment, isExecutableOnPath;
import 'package:dartvel_cli/src/utils/toolchain.dart' show isCiEnvironment;
import 'package:dartvel_core/cloud.dart';
import 'package:dartvel_core/dartvel.dart'
    show
        DVAnalyticsRuntime,
        DVAnalyticsSettings,
        DVCommand,
        DVDatabaseAdapter,
        DVDatabaseConnection,
        DVDatabaseEngine,
        DVErasureResult,
        DVExportArchive,
        DVKeptRecord,
        DVPrivacy,
        DVPrivacyAdapter,
        DVPrivacyFinding,
        DVPrivacyDeclarationError,
        DVPrivacyRuntime,
        DVRetentionPlan,
        DVSubject,
        SqliteDVDatabaseAdapter,
        dvPrivacyKeyFrom;
import 'package:dartvel_core/dartvel.dart'
    show
        DVCommand,
        DVDatabaseAdapter,
        DVDatabaseConnection,
        DVMySqlDatabaseAdapter,
        DVPostgresDatabaseAdapter,
        dvGeneratedSqlFor,
        dvIndexSql,
        DVDatabaseEngine,
        DVGeneratedSchemaReport,
        dvAddColumnFor,
        dvAddColumnSql,
        dvApplyGeneratedSchema,
        DVCreateTable,
        DVSchemaChange,
        DVSchemaClassifier,
        DVSchemaDeployGate,
        DVSchemaFinding,
        DVSchemaGateResult,
        DVSchemaOverride,
        DVSchemaPlan,
        DVSchemaPlanner,
        DVSchemaSnapshot,
        DVSchemaSnapshotTable,
        SqliteDVDatabaseAdapter;
import 'package:dartvel_core/dartvel.dart'
    show
        DVCommand,
        DVDatabaseAdapter,
        DVDatabaseConnection,
        DVRecordAdapter,
        DVFilter,
        DVStudioGrant,
        DVStudioGrants,
        DVTenants,
        SqliteDVDatabaseAdapter;
import 'package:dartvel_core/dartvel.dart'
    show DVCacheTags, DVCommand, DVDatabaseCacheAdapter, DVTestHarness, SqliteDVDatabaseAdapter;
import 'package:dartvel_core/dartvel.dart' hide Platform;
import 'package:dartvel_core/dartvel.dart' show DVCommand, DVCommandLine;
import 'package:dartvel_core/dartvel.dart' show DVCommand, DVDiagnostic, DVDiagnostics;
import 'package:dartvel_core/dartvel.dart' show DVCommand, DVKioskTarget, dvPlatformTargets;
import 'package:dartvel_core/dartvel.dart' show DVCommand, DVQueues;
import 'package:dartvel_core/dartvel.dart' show DVCommand;
import 'package:dartvel_core/framework.dart' show DVCommandUsageError;
import 'package:file/local.dart';
import 'package:glob/glob.dart';
import 'package:glob/list_local_fs.dart';
import 'package:path/path.dart' as p;
import 'package:watcher/watcher.dart';
import 'package:yaml/yaml.dart';

Future<void> _adminGrantCommand(
  List<String> account, {
  @DVCommand.option(
    help: 'The SQLite file the application uses, such as '
        'dartvel_data/data.db beside a web-server binary. Defaults to '
        'DATABASE_URL, then dartvel.database.',
  )
  String? database,
  @DVCommand.option(help: 'The tenant the account signs in on.') String tenant = 'default',
  @DVCommand.option(fromHost: true) command_source0.DVAdminCommandIo? io,
}) =>
    command_source0.DartvelAdminGrant(io ?? command_source0.DVAdminCommandIo.standard(), database: database, tenant: tenant).run(account);

Future<void> _adminRevokeCommand(
  List<String> account, {
  @DVCommand.option(
    help: 'The SQLite file the application uses, such as '
        'dartvel_data/data.db beside a web-server binary. Defaults to '
        'DATABASE_URL, then dartvel.database.',
  )
  String? database,
  @DVCommand.option(help: 'The tenant the account signs in on.') String tenant = 'default',
  @DVCommand.option(fromHost: true) command_source0.DVAdminCommandIo? io,
}) =>
    command_source0.DartvelAdminRevoke(io ?? command_source0.DVAdminCommandIo.standard(), database: database, tenant: tenant).run(account);

Future<void> _adminListCommand({
  @DVCommand.option(
    help: 'The SQLite file the application uses, such as '
        'dartvel_data/data.db beside a web-server binary. Defaults to '
        'DATABASE_URL, then dartvel.database.',
  )
  String? database,
  @DVCommand.option(fromHost: true) command_source0.DVAdminCommandIo? io,
}) =>
    command_source0.DartvelAdminList(io ?? command_source0.DVAdminCommandIo.standard(), database: database).run();

void _adminGenerateCommand({
  @DVCommand.option(abbr: 'f', help: 'Overwrite generated admin files.') bool force = false,
  @DVCommand.option(fromHost: true) String? root,
}) =>
    command_source0.dvAdminGenerate(root ?? Directory.current.path, force: force);

void _devtoolsCommand({
  @DVCommand.option(abbr: 'f', help: 'Overwrite generated devtools files.') bool force = false,
  @DVCommand.option(fromHost: true) String? root,
}) =>
    command_source0.dvDevtools(root ?? Directory.current.path, force: force);

void _aiContextCommand({@DVCommand.option(fromHost: true) String? root}) => command_source1.dvAiContext(root ?? Directory.current.path);

void _aiDoctorCommand({@DVCommand.option(fromHost: true) String? root}) => command_source1.dvAiDoctor(root ?? Directory.current.path);

void _aiGenerateCommand(List<String> prompt, {@DVCommand.option(fromHost: true) String? root}) =>
    command_source1.dvAiGenerate(prompt, root ?? Directory.current.path);

Future<void> _analyzeCommand(
  List<String> analysis, {
  @DVCommand.option(negatable: false, help: 'Emit the published measurements as JSON.') bool json = false,
  // The project; the working directory when absent. A test passes its own,
  // because that directory is one value shared by every suite in the process.
  @DVCommand.option(fromHost: true) String? root,
}) =>
    command_source2.DartvelAnalyze(root: root).run(analysis, asJson: json);

Future<void> _cacheClearCommand({
  @DVCommand.option(help: 'Path to the SQLite database backing DVDatabaseCacheAdapter.') String? database,
  @DVCommand.option(help: 'Cache table name, when it was customised.') String table = 'dartvel_cache',
}) =>
    command_source3.dvCacheClear(database, table);

void _cacheRevalidateCommand(List<String> tag) => command_source3.dvCacheRevalidate(tag);

void _cacheInspectCommand(List<String> tag) => command_source3.dvCacheInspect(tag);

Future<void> _cachePurgeCommand({
  @DVCommand.option(help: 'Path to the SQLite database backing DVDatabaseCacheAdapter.') String? database,
  String table = 'dartvel_cache',
}) =>
    command_source3.dvCachePurge(database, table);

void _captureVerifyCommand(
  List<String> capture, {
  @DVCommand.option(help: 'Reject a capture narrower than this.') String minWidth = '1',
  @DVCommand.option(help: 'Reject a capture shorter than this.') String minHeight = '1',
  @DVCommand.option(help: 'Share of one colour above which the capture is called blank.') String maxDominant = '0.99',
  @DVCommand.option(aliases: <String>['expect-color'], help: 'An "r,g,b" the capture must contain.')
  String? expectColour,
  @DVCommand.option(help: 'What is being verified, for the failure message.') String label = 'the capture',
}) => command_source4.dvCaptureVerify(
  capture,
  minWidth: minWidth,
  minHeight: minHeight,
  maxDominant: maxDominant,
  expectColour: expectColour,
  label: label,
);

Future<void> _dbMigrateCommand({
  @DVCommand.option(
    help: 'Which tenant the rows written before the tenant column '
        'existed belong to. Required to add that column to a table that '
        'already has rows, because without it they belong to nobody and '
        'every tenant sees an empty table.',
  )
  String? tenant,
  @DVCommand.option(
    negatable: false,
    help: 'Convert the columns an earlier release made TEXT to the type '
        'their model declares (BIGINT, DOUBLE PRECISION), so numbers order '
        'and compare as numbers. A change of column type is blocking: '
        'PostgreSQL rewrites the table, MySQL rebuilds it, SQLite copies '
        'it into a new one. Run it when that is acceptable.',
  )
  bool upgradeColumnTypes = false,
  @DVCommand.option(
    negatable: false,
    help: 'Add the tenant column and leave existing rows belonging to no '
        'tenant, which hides them. For a staging database or a table '
        'being emptied. Never the default.',
  )
  bool orphanExistingRows = false,
  @DVCommand.option(
    negatable: false,
    help: 'Print the class of every change -- instant, online or '
        'blocking -- and apply none of them.',
  )
  bool plan = false,
  @DVCommand.option(
    negatable: false,
    help: 'Plan and gate the migration as if running it, and apply '
        'nothing.',
  )
  bool dryRun = false,
  @DVCommand.option(
    allowed: <String>['snapshot'],
    help: 'Rehearse against a snapshot of production: its server, version, '
        'columns and row counts. Needs --dry-run or --plan.',
  )
  String? against,
  @DVCommand.option(
    help: 'The snapshot file for --against snapshot. Defaults to '
        '.dartvel/db/production.snapshot.json.',
  )
  String? snapshot,
  @DVCommand.option(
    negatable: false,
    help: 'This migration runs against production: a blocking change is '
        'refused without --allow-blocking (DV-SCHEMA-002).',
  )
  bool production = false,
  @DVCommand.option(
    valueHelp: 'reason',
    help: 'Run a blocking change against production anyway. The reason is '
        'required and is logged to .dartvel/db/schema_overrides.jsonl.',
  )
  String? allowBlocking,
  @DVCommand.option(fromHost: true) String? root,
}) =>
    command_source5.DartvelDbMigrate(
      root: root ?? Directory.current.path,
      tenant: tenant,
      upgradeColumnTypes: upgradeColumnTypes,
      orphanExistingRows: orphanExistingRows,
      planOnly: plan,
      dryRun: dryRun,
      against: against,
      snapshot: snapshot,
      production: production,
      allowBlocking: allowBlocking,
    ).run();

Future<void> _dbPushCommand({@DVCommand.option(fromHost: true) String? root}) => command_source5.dvDbPush(root ?? Directory.current.path);

Future<void> _dbPullCommand({
  @DVCommand.option(
    negatable: false,
    help: 'Print @DVModel suggestions from the drift tables, isar '
        'collections and sqflite CREATE TABLE statements under lib/. '
        'Suggestions are printed, never applied.',
  )
  bool local = false,
  @DVCommand.option(fromHost: true) String? root,
}) =>
    command_source5.dvDbPull(root ?? Directory.current.path, local: local);

Future<void> _dbSeedCommand({@DVCommand.option(fromHost: true) String? root}) => command_source5.dvDbSeed(root ?? Directory.current.path);

void _enginePlanCommand({
  @DVCommand.option(help: 'Architecture to build for.', allowedFrom: command_source6.dvEngineArchNames) String arch = 'x64',
  @DVCommand.option(help: 'Target operating system.', allowed: <String>['linux']) String os = 'linux',
  @DVCommand.option(help: 'Engine runtime mode.', allowedFrom: command_source6.dvEngineModeNames) String mode = 'release',
  @DVCommand.option(help: 'Absolute path to engine/src, so paths handed to gn resolve.') String? srcRoot,
  @DVCommand.option(help: 'Directory to assemble the custom toolchain in, when one is needed.') String? toolchainRoot,
  @DVCommand.option(negatable: false, help: r'Emit key=value lines for $GITHUB_OUTPUT instead of prose.')
  bool githubOutput = false,
}) => command_source6.dvEnginePlan(
  arch: arch,
  os: os,
  mode: mode,
  srcRoot: srcRoot,
  toolchainRoot: toolchainRoot,
  githubOutput: githubOutput,
);

Future<void> _engineVerifyCommand(
  List<String> directory, {
  @DVCommand.option(help: 'Architecture to build for.', allowedFrom: command_source6.dvEngineArchNames) String arch = 'x64',
  @DVCommand.option(help: 'Target operating system.', allowed: <String>['linux']) String os = 'linux',
  @DVCommand.option(help: 'Engine runtime mode.', allowedFrom: command_source6.dvEngineModeNames) String mode = 'release',
}) => command_source6.dvEngineVerify(directory, arch: arch, os: os, mode: mode);

void _explainCommand(List<String> code) => Logger.log(command_source7.dvExplain(code));

Future<void> _captureFirefoxCommand(
  List<String> arguments, {
  @DVCommand.option(help: 'The Firefox binary to drive.') String firefox = 'firefox',
  @DVCommand.option(help: 'A prepared profile directory.') String? profile,
  @DVCommand.option(help: 'Seconds to wait for the page to lay out before giving up.') String settle = '40',
  String width = '1280',
  String height = '900',
}) =>
    command_source8.dvCaptureFirefox(arguments, firefox: firefox, profile: profile, settleOption: settle, width: width, height: height);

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

Future<void> _generatePageCommand(List<String> name, {@DVCommand.option(fromHost: true) String? root}) =>
    command_source10.dvGeneratePage(name, root ?? Directory.current.path);

Future<void> _generateModelCommand(List<String> name, {@DVCommand.option(fromHost: true) String? root}) =>
    command_source10.dvGenerateModel(name, root ?? Directory.current.path);

Future<void> _generateBackendFunctionCommand(List<String> name, {@DVCommand.option(fromHost: true) String? root}) =>
    command_source10.dvGenerateBackendFunction(name, root ?? Directory.current.path);

Future<void> _generateFormCommand(List<String> name, {@DVCommand.option(fromHost: true) String? root}) =>
    command_source10.dvGenerateForm(name, root ?? Directory.current.path);

Future<void> _infraPlanCommand(
  List<String> environment, {
  @DVCommand.option(help: 'Write the plan to this file for `provision --plan`.') String? out,
}) async {
  final String name = command_source11.dvInfraEnvironment(environment);
  exitCode = await command_source11.DVInfraCli(root: Directory.current.path).plan(name, outFile: out);
}

Future<void> _infraProvisionCommand(
  List<String> environment, {
  @DVCommand.option(help: 'Apply this plan file, and only while it is still the plan.') String? plan,
  @DVCommand.option(
    negatable: false,
    help: 'Apply steps that remove units, files or credentials '
        'without asking.',
  )
  bool confirmDestructive = false,
}) async {
  final String name = command_source11.dvInfraEnvironment(environment);
  exitCode = await command_source11.DVInfraCli(root: Directory.current.path)
      .provision(name, planFile: plan, confirmDestructive: confirmDestructive);
}

Future<void> _infraCheckCommand(
  List<String> environment, {
  @DVCommand.option(negatable: false, help: 'Print findings as JSON.') bool json = false,
}) async {
  final String name = command_source11.dvInfraEnvironment(environment);
  exitCode = await command_source11.DVInfraCli(root: Directory.current.path).check(name, json: json);
}

Future<void> _keyGenerateCommand({
  @DVCommand.option(
    allowed: <String>['auto', 'secret-service', 'file'],
    help: 'Where the key is held. auto uses the Secret Service when one answers, else a file only you can read.',
  )
  String store = 'auto',
  @DVCommand.option(help: 'The home directory for the file store. Defaults to yours.') String? home,
  @DVCommand.option(help: 'The application the key belongs to. Defaults to the pubspec name here.') String? app,
}) =>
    command_source12.dvRunKeyTool((command_source12.DVKeyTool tool) => tool.generate(), store: store, home: home, app: app);

Future<void> _keyRotateCommand({
  @DVCommand.option(
    allowed: <String>['auto', 'secret-service', 'file'],
    help: 'Where the key is held. auto uses the Secret Service when one answers, else a file only you can read.',
  )
  String store = 'auto',
  @DVCommand.option(help: 'The home directory for the file store. Defaults to yours.') String? home,
  @DVCommand.option(help: 'The application the key belongs to. Defaults to the pubspec name here.') String? app,
}) =>
    command_source12.dvRunKeyTool((command_source12.DVKeyTool tool) => tool.rotate(), store: store, home: home, app: app);

Future<void> _keyStatusCommand({
  @DVCommand.option(
    allowed: <String>['auto', 'secret-service', 'file'],
    help: 'Where the key is held. auto uses the Secret Service when one answers, else a file only you can read.',
  )
  String store = 'auto',
  @DVCommand.option(help: 'The home directory for the file store. Defaults to yours.') String? home,
  @DVCommand.option(help: 'The application the key belongs to. Defaults to the pubspec name here.') String? app,
}) =>
    command_source12.dvRunKeyTool((command_source12.DVKeyTool tool) => tool.status(), store: store, home: home, app: app);

Future<void> _keyCloudCommand(
  List<String> arguments, {
  @DVCommand.option(negatable: false, help: 'Remove the named credential from Dartvel Cloud.') bool delete = false,
  @DVCommand.option(
    help: 'The Dartvel Cloud token. Defaults to DARTVEL_CLOUD_TOKEN, '
        'which keeps it out of shell history.',
  )
  String? cloudToken,
  @DVCommand.option(fromHost: true) String? root,
  @DVCommand.option(fromHost: true) Map<String, String>? environment,
  @DVCommand.option(fromHost: true) void Function(String message)? log,
  @DVCommand.option(fromHost: true) Future<List<int>> Function()? readStdin,
}) async {
  exitCode = await command_source12.DartvelKeyCloud(root: root, environment: environment, log: log, readStdin: readStdin)
      .run(arguments, delete: delete, cloudToken: cloudToken);
}

void _modulesListCommand({@DVCommand.option(fromHost: true) String? root}) => command_source13.dvModulesList(root ?? Directory.current.path);

void _modulesManifestCommand({
  @DVCommand.option(help: 'Where to write the manifest.') String out = 'build/module-manifest.json',
  @DVCommand.option(
    help:
        'A file holding the 32-byte P-256 signing key, base64url. '
        'Without it the manifest is written unsigned.',
  )
  String? key,
  @DVCommand.option(help: 'The name a parent knows the signing key by.') String? keyId,
  @DVCommand.option(fromHost: true) String? root,
}) => command_source13.dvModulesManifest(root ?? Directory.current.path, out: out, keyPath: key, keyId: keyId);

Future<void> _modulesPublishCommand({
  @DVCommand.option(help: 'A file holding the 32-byte P-256 signing key, base64url.') String? key,
  @DVCommand.option(help: 'Your name for the signing key.') String? keyId,
  @DVCommand.option(
    help:
        'The verified pub.dev publisher, as a claim. Parents never '
        'trust it for itself: they pin what the registry verifies.',
  )
  String? publisher,
  @DVCommand.option(negatable: false, help: 'Sign, then run dart pub publish --dry-run.') bool dryRun = false,
  @DVCommand.option(negatable: false, help: 'Sign, and leave publishing to you.') bool signOnly = false,
  @DVCommand.option(fromHost: true) String? root,
  @DVCommand.option(fromHost: true) command_source13.ModulesProcessRun? processRun,
}) => command_source13.dvModulesPublish(
  root ?? Directory.current.path,
  processRun: processRun ?? command_source13.dvDefaultModulesProcessRun,
  keyPath: key,
  keyId: keyId,
  publisher: publisher,
  dryRun: dryRun,
  signOnly: signOnly,
);

void _modulesPinCommand(
  List<String> ids, {
  @DVCommand.option(
    negatable: false,
    help:
        'Pin a version older than the current pin. Without it, a '
        'rollback is refused.',
  )
  bool allowDowngrade = false,
  @DVCommand.option(fromHost: true) String? root,
}) => command_source13.dvModulesPin(root ?? Directory.current.path, ids, allowDowngrade: allowDowngrade);

Future<void> _logsCommand({
  @DVCommand.option(help: 'Base URL of the running Dartvel server to read from.') String url = 'http://localhost:8080',
  @DVCommand.option(help: 'Show only the most recent N entries.') String? limit,
  @DVCommand.option(negatable: false, help: 'Print each entry as the JSON the server sent, for piping.') bool json = false,
}) =>
    command_source14.dvReadDiagnostics(command_source14.DVDiagnosticsKind.logs, url: url, limit: limit, rawJson: json);

Future<void> _tracesCommand({
  @DVCommand.option(help: 'Base URL of the running Dartvel server to read from.') String url = 'http://localhost:8080',
  @DVCommand.option(help: 'Show only the most recent N entries.') String? limit,
  @DVCommand.option(negatable: false, help: 'Print each entry as the JSON the server sent, for piping.') bool json = false,
}) =>
    command_source14.dvReadDiagnostics(command_source14.DVDiagnosticsKind.traces, url: url, limit: limit, rawJson: json);

Future<void> _capturePagesCommand({
  @DVCommand.option(help: 'The built web output, with its sitemap.xml.') String web = 'build/web',
  @DVCommand.option(help: 'Where the screenshots are written.') String out = 'build/shots',
  @DVCommand.option(help: 'Viewports as WIDTHxHEIGHT, comma separated.') String sizes = '1440x900,390x844',
  @DVCommand.option(help: 'Paths to photograph, comma separated. Defaults to every page in sitemap.xml.')
  String? routes,
  @DVCommand.option(help: 'The browser to run. Defaults to DARTVEL_CHROME or a system Chrome.') String? chrome,
  @DVCommand.option(help: 'Exit 0 when no browser can be launched, instead of failing.') bool allowSkip = false,
}) =>
    command_source15.dvRunCapturePages(web: web, out: out, sizesOption: sizes, routesOption: routes, chrome: chrome, allowSkip: allowSkip);

Future<void> _privacyCheckCommand({@DVCommand.option(fromHost: true) command_source16.DVPrivacyCommandIo? io}) =>
    command_source16.DartvelPrivacyCheck(io ?? command_source16.DVPrivacyCommandIo()).run();

Future<void> _privacyExportCommand({
  @DVCommand.option(help: 'The subject, as model:id -- user:1042.') String? subject,
  @DVCommand.option(help: 'Where to write the archive. Required.') String? out,
  @DVCommand.option(negatable: false, help: 'Replace a file already at --out.') bool force = false,
  @DVCommand.option(fromHost: true) command_source16.DVPrivacyCommandIo? io,
}) =>
    command_source16.DartvelPrivacyExport(io ?? command_source16.DVPrivacyCommandIo()).run(rawSubject: subject, outPath: out, force: force);

Future<void> _privacyEraseCommand({
  @DVCommand.option(help: 'The subject, as model:id -- user:1042.') String? subject,
  @DVCommand.option(help: 'Why, as the audit record will say.') String? reason,
  @DVCommand.option(negatable: false, help: 'Erase without asking. Required where nobody can be asked.')
  bool yes = false,
  @DVCommand.option(fromHost: true) command_source16.DVPrivacyCommandIo? io,
}) =>
    command_source16.DartvelPrivacyErase(io ?? command_source16.DVPrivacyCommandIo()).run(rawSubject: subject, reason: reason, yes: yes);

Future<void> _privacyRetentionCommand({
  @DVCommand.option(
    negatable: false,
    help: 'Say what the next sweep would delete or anonymize, changing '
        'nothing.',
  )
  bool plan = false,
  @DVCommand.option(fromHost: true) command_source16.DVPrivacyCommandIo? io,
}) =>
    command_source16.DartvelPrivacyRetention(io ?? command_source16.DVPrivacyCommandIo()).run(plan: plan);

Future<void> _capturePtyCommand(
  List<String> arguments, {
  @DVCommand.option(help: 'How long to let the command run before ending the capture.') String seconds = '25',
  @DVCommand.option(help: 'Terminal height. The application lays out against this.') String rows = '40',
  @DVCommand.option(help: 'Terminal width.') String columns = '120',
  @DVCommand.option(
    negatable: false,
    help: 'End the capture by typing Ctrl+C, and fail unless the command '
        'then exits 0. Without it the command is killed.',
  )
  bool interrupt = false,
  @DVCommand.option(help: 'With --interrupt, seconds the command has to exit.') String exitWithin = '15',
}) =>
    command_source17.DartvelPtyCapture(
      arguments,
      secondsOption: seconds,
      rowsOption: rows,
      columnsOption: columns,
      interruptOption: interrupt,
      exitWithinOption: exitWithin,
    ).run();

Future<void> _capturePwaSyncCommand({
  @DVCommand.option(help: 'The built web output, with its sw.js.') String web = 'build/web',
  @DVCommand.option(help: 'The browser to run. Defaults to DARTVEL_CHROME or a system Chrome.') String? chrome,
  @DVCommand.option(
    help: 'Exit 0 when no browser can be launched, instead of failing. For machines that never had one.',
  )
  bool allowSkip = false,
}) => command_source18.dvCapturePwaSync(web: web, chrome: chrome, allowSkip: allowSkip);

Future<void> _queueWorkCommand({
  @DVCommand.option(help: 'Queue name to work.') String queue = 'default',
  @DVCommand.option(help: 'Maximum jobs to reserve and process.') String maxJobs = '1',
  // The project whose worker runs; the working directory when absent.
  @DVCommand.option(fromHost: true) String? root,
}) =>
    command_source19.dvQueueWork(queue: queue, maxJobs: maxJobs, root: root);

Future<void> _queueFailedCommand({@DVCommand.option(help: 'Queue name.') String queue = 'default'}) => command_source19.dvQueueFailed(queue);

Future<void> _queueRetryCommand(List<String> id) => command_source19.dvQueueRetry(id);

Future<void> _queueFlushCommand({@DVCommand.option(help: 'Queue name.') String queue = 'default'}) async {
  final removed = await const DVQueues().flush(queue: queue);
  stdout.writeln('Removed $removed job(s) from "$queue".');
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

Future<void> _shCommand(
  List<String> command, {
  @DVCommand.option(abbr: 'p', help: 'Print the resolved executable and arguments before running.') bool print = false,
  @DVCommand.option(abbr: 'q', help: 'Do not stream child process stdout/stderr.') bool quiet = false,
  @DVCommand.option(help: 'Environment override in KEY=value form. Can be repeated.') List<String> env = const <String>[],
}) =>
    command_source21.dvSh(command, env: env, printCommand: print, quiet: quiet);

Future<void> _taskCommand(
  List<String> task, {
  @DVCommand.option(abbr: 'l', help: 'List available Dartvel tasks.') bool list = false,
  @DVCommand.option(abbr: 'p', help: 'Print the resolved executable and arguments before running.') bool print = false,
  @DVCommand.option(abbr: 'q', help: 'Do not stream child process stdout/stderr.') bool quiet = false,
  // The project the tasks are read from and run in; the working directory
  // when absent. A test passes its own.
  @DVCommand.option(fromHost: true) String? root,
}) =>
    command_source21.dvTask(task, root: root ?? Directory.current.path, list: list, printCommand: print, quiet: quiet);

void _specStatusCommand({
  @DVCommand.option(
    help: 'List the frozen surfaces that are not finished.',
    negatable: false,
  )
  bool contracts = false,
}) => command_source22.dvSpecStatus(contracts: contracts);

Future<void> _captureStudioCommand({
  @DVCommand.option(help: 'Where the running Studio is.') String url = 'http://127.0.0.1:8080/__studio/',
  @DVCommand.option(help: 'Where the screenshots are written.') String out = 'build/studio-shots',
  @DVCommand.option(
    help:
        'The rail labels to photograph, comma separated. One that is '
        'not on this rail is skipped.',
  )
  String sections =
      'Pages,Data,Site map,Frontend,Backend,Modules,Tasks,'
      'Queue,Cache,Team,Flags,Operations',
  @DVCommand.option(help: 'The viewport, as WIDTHxHEIGHT.') String size = '1440x900',
  @DVCommand.option(
    help:
        'The sign-in endpoint, e.g. http://127.0.0.1:8080/api/auth/'
        'sign-in. Studio answers somebody who may not open it exactly '
        'as it answers a route that does not exist, so without this a '
        'capture photographs a 404.',
  )
  String? signIn,
  @DVCommand.option(help: 'The account to sign in as.') String? email,
  @DVCommand.option(help: 'Its password.') String? password,
  @DVCommand.option(
    help:
        'One thing to click inside a section once it is up, as '
        'SECTION=ITEM pairs. A builder photographed with nothing open '
        'is a true picture of an empty panel and says nothing about '
        'what the builder does.',
  )
  String open = 'Frontend=orderAhead,Backend=placeOrder',
  @DVCommand.option(
    help:
        'The browser to run. Defaults to DARTVEL_CHROME or a system '
        'Chrome.',
  )
  String? chrome,
  @DVCommand.option(help: 'Exit 0 when no browser can be launched, instead of failing.') bool allowSkip = false,
}) => command_source23.dvRunCaptureStudio(
  url: url,
  out: out,
  sectionsOption: sections,
  sizeOption: size,
  signIn: signIn,
  email: email,
  password: password,
  openOption: open,
  chrome: chrome,
  allowSkip: allowSkip,
);

Future<void> _testCommand(
  List<String> arguments, {
  @DVCommand.option(help: 'Force flutter test instead of dart test.') bool flutter = false,
  @DVCommand.option(help: 'Force dart test instead of flutter test.') bool dart = false,
  @DVCommand.option(
    help: 'Run the tests, then rerun them whenever a Dart file in the '
        'project changes: a changed test file reruns that file, any other '
        'change reruns the suite.',
  )
  bool watch = false,
  @DVCommand.option(help: 'Print the resolved test command without executing it.') bool dryRun = false,
  @DVCommand.option(help: 'Total number of CI shards running this test suite.') String? totalShards,
  @DVCommand.option(help: 'Zero-based index of this CI shard.') String? shardIndex,
  @DVCommand.option(help: 'Run tests with per-file isolation by forcing single concurrency.') bool isolate = false,
  @DVCommand.option(help: 'Update golden snapshot files for golden UI tests.') bool updateGoldens = false,
  @DVCommand.option(help: 'Pass a reporter to the selected test runner.') String? reporter,
  @DVCommand.option(fromHost: true) String? root,
}) =>
    command_source24.DartvelTest(
      root: root,
      rest: arguments,
      flutter: flutter,
      dart: dart,
      watch: watch,
      dryRun: dryRun,
      totalShards: totalShards,
      shardIndex: shardIndex,
      isolate: isolate,
      updateGoldens: updateGoldens,
      reporter: reporter,
    ).run();

Future<void> _updateCommand({
  @DVCommand.option(negatable: false, help: 'Report whether an update exists without installing it.')
  bool check = false,
  @DVCommand.option(negatable: false, help: 'Reinstall even when the running version is already the latest.')
  bool force = false,
}) =>
    command_source25.DartvelUpdate().run(checkOnly: check, force: force);

Future<void> _updatesReleaseCommand(
  List<String> build, {
  @DVCommand.option(
    abbr: 'p',
    allowed: <String>['android', 'ios'],
    help: 'Target platform. Repeat to run multiple platforms. With '
        '--patch-source, defaults to android.',
  )
  List<String> platform = const <String>['android', 'ios'],
  @DVCommand.option(help: 'Print Shorebird commands without executing them.') bool dryRun = false,
  @DVCommand.option(
    help: 'Publish into a patch source this project hosts instead of Shorebird\'s '
        'service: the URL shorebird.yaml\'s base_url names on the web-server '
        'binary (with DARTVEL_UPDATES_TOKEN set to the token it was started '
        'with), or a directory a patch source is served from. Builds with '
        'Shorebird\'s Flutter at this project\'s Flutter version; needs no '
        'Shorebird account. Android, and iOS on macOS.',
    valueHelp: 'url|dir',
  )
  String? patchSource,
  @DVCommand.option(
    help: 'With --patch-source: install Shorebird\'s Flutter and patch tool '
        'without prompting. Defaults to prompting when interactive, and to '
        'installing in CI.',
  )
  bool? autoInstall,
  @DVCommand.option(
    valueHelp: 'public.pem',
    help: 'With --patch-source: build this RSA public key (PEM) into the '
        'release. Its devices then boot only patches signed by the '
        'matching private key.',
  )
  String? publicKey,
  @DVCommand.option(fromHost: true) DVUpdatesContext? context,
  DVCommandLine? line,
}) =>
    command_source26.DartvelUpdatesPlatforms(
      action: 'release',
      context: context,
      buildArguments: build,
      platforms: platform,
      platformGiven: line?.wasGiven('platform') ?? false,
      dryRun: dryRun,
      patchSource: patchSource,
      autoInstall: autoInstall,
      publicKey: publicKey,
    ).run();

Future<void> _updatesPatchCommand(
  List<String> build, {
  @DVCommand.option(
    abbr: 'p',
    allowed: <String>['android', 'ios'],
    help: 'Target platform. Repeat to run multiple platforms. With '
        '--patch-source, defaults to android.',
  )
  List<String> platform = const <String>['android', 'ios'],
  @DVCommand.option(help: 'Print Shorebird commands without executing them.') bool dryRun = false,
  @DVCommand.option(
    help: 'Publish into a patch source this project hosts instead of Shorebird\'s '
        'service: the URL shorebird.yaml\'s base_url names on the web-server '
        'binary (with DARTVEL_UPDATES_TOKEN set to the token it was started '
        'with), or a directory a patch source is served from. Builds with '
        'Shorebird\'s Flutter at this project\'s Flutter version; needs no '
        'Shorebird account. Android, and iOS on macOS.',
    valueHelp: 'url|dir',
  )
  String? patchSource,
  @DVCommand.option(
    help: 'With --patch-source: install Shorebird\'s Flutter and patch tool '
        'without prompting. Defaults to prompting when interactive, and to '
        'installing in CI.',
  )
  bool? autoInstall,
  @DVCommand.option(
    help: 'Existing release version to patch. With --patch-source, defaults '
        'to the pubspec version.',
  )
  String? releaseVersion,
  @DVCommand.option(help: 'With --patch-source: the channel the patch is published to.') String channel = 'stable',
  @DVCommand.option(
    valueHelp: 'private.pem',
    help: 'With --patch-source: sign the patch with this RSA private key '
        '(PEM), the pair of the --public-key its release was built with.',
  )
  String? privateKey,
  @DVCommand.option(
    valueHelp: 'percent',
    help: 'With --patch-source: the share of the release\'s devices the '
        'patch reaches at first. Raise it with `dartvel updates rollout`.',
  )
  String rollout = '100',
  @DVCommand.option(fromHost: true) DVUpdatesContext? context,
  DVCommandLine? line,
}) =>
    command_source26.DartvelUpdatesPlatforms(
      action: 'patch',
      context: context,
      buildArguments: build,
      platforms: platform,
      platformGiven: line?.wasGiven('platform') ?? false,
      dryRun: dryRun,
      patchSource: patchSource,
      autoInstall: autoInstall,
      releaseVersion: releaseVersion,
      channel: channel,
      privateKey: privateKey,
      rollout: rollout,
    ).run();

Future<void> _updatesPushCommand(
  List<String> build, {
  @DVCommand.option(
    abbr: 'p',
    allowed: <String>['android', 'ios'],
    help: 'Target platform. Repeat to run multiple platforms. With '
        '--patch-source, defaults to android.',
  )
  List<String> platform = const <String>['android', 'ios'],
  @DVCommand.option(help: 'Print Shorebird commands without executing them.') bool dryRun = false,
  @DVCommand.option(
    help: 'Publish into a patch source this project hosts instead of Shorebird\'s '
        'service: the URL shorebird.yaml\'s base_url names on the web-server '
        'binary (with DARTVEL_UPDATES_TOKEN set to the token it was started '
        'with), or a directory a patch source is served from. Builds with '
        'Shorebird\'s Flutter at this project\'s Flutter version; needs no '
        'Shorebird account. Android, and iOS on macOS.',
    valueHelp: 'url|dir',
  )
  String? patchSource,
  @DVCommand.option(
    help: 'With --patch-source: install Shorebird\'s Flutter and patch tool '
        'without prompting. Defaults to prompting when interactive, and to '
        'installing in CI.',
  )
  bool? autoInstall,
  @DVCommand.option(
    help: 'Existing release version to patch. With --patch-source, defaults '
        'to the pubspec version.',
  )
  String? releaseVersion,
  @DVCommand.option(help: 'With --patch-source: the channel the patch is published to.') String channel = 'stable',
  @DVCommand.option(
    valueHelp: 'private.pem',
    help: 'With --patch-source: sign the patch with this RSA private key '
        '(PEM), the pair of the --public-key its release was built with.',
  )
  String? privateKey,
  @DVCommand.option(
    valueHelp: 'percent',
    help: 'With --patch-source: the share of the release\'s devices the '
        'patch reaches at first. Raise it with `dartvel updates rollout`.',
  )
  String rollout = '100',
  @DVCommand.option(fromHost: true) DVUpdatesContext? context,
  DVCommandLine? line,
}) =>
    command_source26.DartvelUpdatesPlatforms(
      action: 'patch',
      context: context,
      buildArguments: build,
      platforms: platform,
      platformGiven: line?.wasGiven('platform') ?? false,
      dryRun: dryRun,
      patchSource: patchSource,
      autoInstall: autoInstall,
      releaseVersion: releaseVersion,
      channel: channel,
      privateKey: privateKey,
      rollout: rollout,
    ).run();

Future<void> _updatesRollbackCommand({
  @DVCommand.option(help: 'Release version containing the patch.') required String releaseVersion,
  @DVCommand.option(help: 'Patch number to move to the selected track.') required String patchNumber,
  @DVCommand.option(help: 'Target Shorebird track.') String track = 'stable',
  @DVCommand.option(
    allowed: <String>['android', 'ios'],
    help: 'With --patch-source: the platform whose patch is rolled back.',
  )
  String platform = 'android',
  @DVCommand.option(help: 'Print the Shorebird command without executing it.') bool dryRun = false,
  @DVCommand.option(
    help: 'Publish into a patch source this project hosts instead of Shorebird\'s '
        'service: the URL shorebird.yaml\'s base_url names on the web-server '
        'binary (with DARTVEL_UPDATES_TOKEN set to the token it was started '
        'with), or a directory a patch source is served from. Builds with '
        'Shorebird\'s Flutter at this project\'s Flutter version; needs no '
        'Shorebird account. Android, and iOS on macOS.',
    valueHelp: 'url|dir',
  )
  String? patchSource,
  @DVCommand.option(
    help: 'With --patch-source: install Shorebird\'s Flutter and patch tool '
        'without prompting. Defaults to prompting when interactive, and to '
        'installing in CI.',
  )
  bool? autoInstall,
  @DVCommand.option(fromHost: true) DVUpdatesContext? context,
}) =>
    command_source26.dvUpdatesRollback(
      context: context,
      releaseVersion: releaseVersion,
      patchNumber: patchNumber,
      track: track,
      platform: platform,
      dryRun: dryRun,
      patchSource: patchSource,
      autoInstall: autoInstall,
    );

Future<void> _updatesRolloutCommand({
  @DVCommand.option(help: 'Release version containing the patch.') required String releaseVersion,
  @DVCommand.option(help: 'The patch whose rollout changes.') required String patchNumber,
  @DVCommand.option(
    help: 'The share of devices, 0 to 100. A device reached stays reached '
        'as the share grows.',
  )
  required String percent,
  @DVCommand.option(allowed: <String>['android', 'ios']) String platform = 'android',
  @DVCommand.option(
    help: 'The patch source the patch was published to: its URL (with '
        'DARTVEL_UPDATES_TOKEN set) or directory.',
    valueHelp: 'url|dir',
  )
  required String patchSource,
  @DVCommand.option(fromHost: true) DVUpdatesContext? context,
}) =>
    command_source26.dvUpdatesRollout(
      context: context,
      releaseVersion: releaseVersion,
      patchNumber: patchNumber,
      percent: percent,
      platform: platform,
      patchSource: patchSource,
    );

Future<void> _versionCommand() async {
  const version = command_source27.dartvelCliVersion;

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
  dv_framework.DVCommandGroupSpec(name: 'admin', description: 'Generate Dartvel admin surfaces, and say who may open Studio.'),
  dv_framework.DVCommandGroupSpec(name: 'ai', description: 'Leverage Dartvel AI integration helper commands.'),
  dv_framework.DVCommandGroupSpec(name: 'cache', description: 'Inspect and revalidate the Dartvel cache.'),
  dv_framework.DVCommandGroupSpec(name: 'db', description: 'Manage the Dartvel database schemas, migrations, and seeding.'),
  dv_framework.DVCommandGroupSpec(name: 'engine', description: 'Resolve and verify a from-source Flutter engine build.'),
  dv_framework.DVCommandGroupSpec(name: 'flags', description: 'List the declared feature flags, and the ones past their expiry.'),
  dv_framework.DVCommandGroupSpec(name: 'infra', description: 'Provision and check the hosts declared under dartvel.infra.'),
  dv_framework.DVCommandGroupSpec(name: 'key', description: 'The application key in the platform key store, and signing credentials in Dartvel Cloud.'),
  dv_framework.DVCommandGroupSpec(name: 'modules', description: 'Inspect mounted modules, publish a signed module, and pin what is mounted.'),
  dv_framework.DVCommandGroupSpec(name: 'privacy', description: 'Check subject paths and retention, and export, erase or plan a retention sweep over the application database.'),
  dv_framework.DVCommandGroupSpec(name: 'queue', description: 'Work and inspect Dartvel queues.'),
  dv_framework.DVCommandGroupSpec(name: 'spec', description: 'Inspect the specification status index.'),
  dv_framework.DVCommandGroupSpec(name: 'updates', description: 'Manage Over-The-Air (OTA) updates.'),
];

/// Every command this project declares, in path then declaration order.
const List<dv_framework.DVCommandSpec> dartvelCommands = <dv_framework.DVCommandSpec>[
  dv_framework.DVCommandSpec(
    name: 'admin grant',
    description: 'Let an account open Studio (Studio.access) on a deployed application.',
    function: _adminGrantCommand,
    invocation: 'dartvel admin grant [arguments]',
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'account', type: .strings, positional: true, required: true),
      dv_framework.DVCommandParameter(name: 'database', type: .string, help: 'The SQLite file the application uses, such as dartvel_data/data.db beside a web-server binary. Defaults to DATABASE_URL, then dartvel.database.'),
      dv_framework.DVCommandParameter(name: 'tenant', type: .string, defaultText: '\'default\'', defaultValue: 'default', help: 'The tenant the account signs in on.'),
      dv_framework.DVCommandParameter(name: 'io', type: .host),
    ],
  ),
  dv_framework.DVCommandSpec(
    name: 'admin revoke',
    description: 'Take an account\'s Studio access away.',
    function: _adminRevokeCommand,
    invocation: 'dartvel admin revoke [arguments]',
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'account', type: .strings, positional: true, required: true),
      dv_framework.DVCommandParameter(name: 'database', type: .string, help: 'The SQLite file the application uses, such as dartvel_data/data.db beside a web-server binary. Defaults to DATABASE_URL, then dartvel.database.'),
      dv_framework.DVCommandParameter(name: 'tenant', type: .string, defaultText: '\'default\'', defaultValue: 'default', help: 'The tenant the account signs in on.'),
      dv_framework.DVCommandParameter(name: 'io', type: .host),
    ],
  ),
  dv_framework.DVCommandSpec(
    name: 'admin list',
    description: 'List the accounts that may open Studio.',
    function: _adminListCommand,
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'database', type: .string, help: 'The SQLite file the application uses, such as dartvel_data/data.db beside a web-server binary. Defaults to DATABASE_URL, then dartvel.database.'),
      dv_framework.DVCommandParameter(name: 'io', type: .host),
    ],
  ),
  dv_framework.DVCommandSpec(
    name: 'admin generate',
    description: 'Generate Dartvel admin and devtools pages.',
    function: _adminGenerateCommand,
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'force', type: .flag, defaultText: 'false', defaultValue: false, abbr: 'f', help: 'Overwrite generated admin files.'),
      dv_framework.DVCommandParameter(name: 'root', type: .host),
    ],
  ),
  dv_framework.DVCommandSpec(
    name: 'devtools',
    description: 'Generate and open Dartvel devtools metadata pages.',
    function: _devtoolsCommand,
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'force', type: .flag, defaultText: 'false', defaultValue: false, abbr: 'f', help: 'Overwrite generated devtools files.'),
      dv_framework.DVCommandParameter(name: 'root', type: .host),
    ],
  ),
  dv_framework.DVCommandSpec(
    name: 'ai context',
    description: 'Export the codebase context to markdown for AI tools.',
    function: _aiContextCommand,
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'root', type: .host),
    ],
  ),
  dv_framework.DVCommandSpec(
    name: 'ai doctor',
    description: 'Diagnose and automatically resolve configuration issues using AI.',
    function: _aiDoctorCommand,
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'root', type: .host),
    ],
  ),
  dv_framework.DVCommandSpec(
    name: 'ai generate',
    description: 'Generate features, models, or views from a natural language prompt.',
    function: _aiGenerateCommand,
    invocation: 'dartvel ai generate [arguments]',
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'prompt', type: .strings, positional: true, required: true),
      dv_framework.DVCommandParameter(name: 'root', type: .host),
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
    name: 'cache clear',
    description: 'Clear a persistent cache, or local cache tag metadata.',
    function: _cacheClearCommand,
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'database', type: .string, help: 'Path to the SQLite database backing DVDatabaseCacheAdapter.'),
      dv_framework.DVCommandParameter(name: 'table', type: .string, defaultText: '\'dartvel_cache\'', defaultValue: 'dartvel_cache', help: 'Cache table name, when it was customised.'),
    ],
  ),
  dv_framework.DVCommandSpec(
    name: 'cache revalidate',
    description: 'Revalidate a cache tag and print affected keys.',
    function: _cacheRevalidateCommand,
    invocation: 'dartvel cache revalidate [arguments]',
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'tag', type: .strings, positional: true, required: true),
    ],
  ),
  dv_framework.DVCommandSpec(
    name: 'cache inspect',
    description: 'Inspect cache keys attached to a tag.',
    function: _cacheInspectCommand,
    invocation: 'dartvel cache inspect [arguments]',
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'tag', type: .strings, positional: true, required: true),
    ],
  ),
  dv_framework.DVCommandSpec(
    name: 'cache purge',
    description: 'Remove expired entries from a persistent cache, reclaiming space.',
    function: _cachePurgeCommand,
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'database', type: .string, help: 'Path to the SQLite database backing DVDatabaseCacheAdapter.'),
      dv_framework.DVCommandParameter(name: 'table', type: .string, defaultText: '\'dartvel_cache\'', defaultValue: 'dartvel_cache'),
    ],
  ),
  dv_framework.DVCommandSpec(
    name: 'capture verify',
    description: 'Fail unless the capture is a PNG showing something rendered.',
    function: _captureVerifyCommand,
    invocation: 'dartvel capture verify <file.png> [--min-width N]',
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'capture', type: .strings, positional: true, required: true),
      dv_framework.DVCommandParameter(name: 'minWidth', type: .string, defaultText: '\'1\'', defaultValue: '1', help: 'Reject a capture narrower than this.'),
      dv_framework.DVCommandParameter(name: 'minHeight', type: .string, defaultText: '\'1\'', defaultValue: '1', help: 'Reject a capture shorter than this.'),
      dv_framework.DVCommandParameter(name: 'maxDominant', type: .string, defaultText: '\'0.99\'', defaultValue: '0.99', help: 'Share of one colour above which the capture is called blank.'),
      dv_framework.DVCommandParameter(name: 'expectColour', type: .string, aliases: <String>['expect-color'], help: 'An "r,g,b" the capture must contain.'),
      dv_framework.DVCommandParameter(name: 'label', type: .string, defaultText: '\'the capture\'', defaultValue: 'the capture', help: 'What is being verified, for the failure message.'),
    ],
  ),
  dv_framework.DVCommandSpec(
    name: 'db migrate',
    description: 'Run pending database schema migrations.',
    function: _dbMigrateCommand,
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'tenant', type: .string, help: 'Which tenant the rows written before the tenant column existed belong to. Required to add that column to a table that already has rows, because without it they belong to nobody and every tenant sees an empty table.'),
      dv_framework.DVCommandParameter(name: 'upgradeColumnTypes', type: .flag, defaultText: 'false', defaultValue: false, negatable: false, help: 'Convert the columns an earlier release made TEXT to the type their model declares (BIGINT, DOUBLE PRECISION), so numbers order and compare as numbers. A change of column type is blocking: PostgreSQL rewrites the table, MySQL rebuilds it, SQLite copies it into a new one. Run it when that is acceptable.'),
      dv_framework.DVCommandParameter(name: 'orphanExistingRows', type: .flag, defaultText: 'false', defaultValue: false, negatable: false, help: 'Add the tenant column and leave existing rows belonging to no tenant, which hides them. For a staging database or a table being emptied. Never the default.'),
      dv_framework.DVCommandParameter(name: 'plan', type: .flag, defaultText: 'false', defaultValue: false, negatable: false, help: 'Print the class of every change -- instant, online or blocking -- and apply none of them.'),
      dv_framework.DVCommandParameter(name: 'dryRun', type: .flag, defaultText: 'false', defaultValue: false, negatable: false, help: 'Plan and gate the migration as if running it, and apply nothing.'),
      dv_framework.DVCommandParameter(name: 'against', type: .string, allowed: <String>['snapshot'], help: 'Rehearse against a snapshot of production: its server, version, columns and row counts. Needs --dry-run or --plan.'),
      dv_framework.DVCommandParameter(name: 'snapshot', type: .string, help: 'The snapshot file for --against snapshot. Defaults to .dartvel/db/production.snapshot.json.'),
      dv_framework.DVCommandParameter(name: 'production', type: .flag, defaultText: 'false', defaultValue: false, negatable: false, help: 'This migration runs against production: a blocking change is refused without --allow-blocking (DV-SCHEMA-002).'),
      dv_framework.DVCommandParameter(name: 'allowBlocking', type: .string, valueHelp: 'reason', help: 'Run a blocking change against production anyway. The reason is required and is logged to .dartvel/db/schema_overrides.jsonl.'),
      dv_framework.DVCommandParameter(name: 'root', type: .host),
    ],
  ),
  dv_framework.DVCommandSpec(
    name: 'db push',
    description: 'Push local schema changes directly to the database.',
    function: _dbPushCommand,
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'root', type: .host),
    ],
  ),
  dv_framework.DVCommandSpec(
    name: 'db pull',
    description: 'Pull the remote database schema snapshot, or with --local print model suggestions from drift, isar and sqflite schemas.',
    function: _dbPullCommand,
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'local', type: .flag, defaultText: 'false', defaultValue: false, negatable: false, help: 'Print @DVModel suggestions from the drift tables, isar collections and sqflite CREATE TABLE statements under lib/. Suggestions are printed, never applied.'),
      dv_framework.DVCommandParameter(name: 'root', type: .host),
    ],
  ),
  dv_framework.DVCommandSpec(
    name: 'db seed',
    description: 'Seed the database with test data.',
    function: _dbSeedCommand,
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'root', type: .host),
    ],
  ),
  dv_framework.DVCommandSpec(
    name: 'engine plan',
    description: 'Print the build a given architecture and mode resolves to.',
    function: _enginePlanCommand,
    invocation: 'dartvel engine plan --arch arm --mode release',
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'arch', type: .string, defaultText: '\'x64\'', defaultValue: 'x64', help: 'Architecture to build for.', allowedFrom: command_source6.dvEngineArchNames),
      dv_framework.DVCommandParameter(name: 'os', type: .string, defaultText: '\'linux\'', defaultValue: 'linux', help: 'Target operating system.', allowed: <String>['linux']),
      dv_framework.DVCommandParameter(name: 'mode', type: .string, defaultText: '\'release\'', defaultValue: 'release', help: 'Engine runtime mode.', allowedFrom: command_source6.dvEngineModeNames),
      dv_framework.DVCommandParameter(name: 'srcRoot', type: .string, help: 'Absolute path to engine/src, so paths handed to gn resolve.'),
      dv_framework.DVCommandParameter(name: 'toolchainRoot', type: .string, help: 'Directory to assemble the custom toolchain in, when one is needed.'),
      dv_framework.DVCommandParameter(name: 'githubOutput', type: .flag, defaultText: 'false', defaultValue: false, negatable: false, help: 'Emit key=value lines for \$GITHUB_OUTPUT instead of prose.'),
    ],
  ),
  dv_framework.DVCommandSpec(
    name: 'engine verify',
    description: 'Fail unless the built engine is actually the requested architecture.',
    function: _engineVerifyCommand,
    invocation: 'dartvel engine verify <dir> --arch arm --mode release',
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'directory', type: .strings, positional: true, required: true),
      dv_framework.DVCommandParameter(name: 'arch', type: .string, defaultText: '\'x64\'', defaultValue: 'x64', help: 'Architecture to build for.', allowedFrom: command_source6.dvEngineArchNames),
      dv_framework.DVCommandParameter(name: 'os', type: .string, defaultText: '\'linux\'', defaultValue: 'linux', help: 'Target operating system.', allowed: <String>['linux']),
      dv_framework.DVCommandParameter(name: 'mode', type: .string, defaultText: '\'release\'', defaultValue: 'release', help: 'Engine runtime mode.', allowedFrom: command_source6.dvEngineModeNames),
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
    name: 'capture firefox',
    description: 'Photograph a page in Firefox after it has drawn.',
    function: _captureFirefoxCommand,
    invocation: 'dartvel capture firefox <url> <output.png> --profile <dir>',
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'arguments', type: .strings, positional: true, required: true),
      dv_framework.DVCommandParameter(name: 'firefox', type: .string, defaultText: '\'firefox\'', defaultValue: 'firefox', help: 'The Firefox binary to drive.'),
      dv_framework.DVCommandParameter(name: 'profile', type: .string, help: 'A prepared profile directory.'),
      dv_framework.DVCommandParameter(name: 'settle', type: .string, defaultText: '\'40\'', defaultValue: '40', help: 'Seconds to wait for the page to lay out before giving up.'),
      dv_framework.DVCommandParameter(name: 'width', type: .string, defaultText: '\'1280\'', defaultValue: '1280'),
      dv_framework.DVCommandParameter(name: 'height', type: .string, defaultText: '\'900\'', defaultValue: '900'),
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
    name: 'generate page',
    description: 'Generate a new page functional widget.',
    function: _generatePageCommand,
    invocation: 'dartvel generate page [arguments]',
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'name', type: .strings, positional: true, required: true),
      dv_framework.DVCommandParameter(name: 'root', type: .host),
    ],
  ),
  dv_framework.DVCommandSpec(
    name: 'generate model',
    description: 'Generate a new data model class.',
    function: _generateModelCommand,
    invocation: 'dartvel generate model [arguments]',
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'name', type: .strings, positional: true, required: true),
      dv_framework.DVCommandParameter(name: 'root', type: .host),
    ],
  ),
  dv_framework.DVCommandSpec(
    name: 'generate backend-function',
    description: 'Generate a new backend function.',
    function: _generateBackendFunctionCommand,
    invocation: 'dartvel generate backend-function [arguments]',
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'name', type: .strings, positional: true, required: true),
      dv_framework.DVCommandParameter(name: 'root', type: .host),
    ],
  ),
  dv_framework.DVCommandSpec(
    name: 'generate form',
    description: 'Generate a form functional widget for a model.',
    function: _generateFormCommand,
    invocation: 'dartvel generate form [arguments]',
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'name', type: .strings, positional: true, required: true),
      dv_framework.DVCommandParameter(name: 'root', type: .host),
    ],
  ),
  dv_framework.DVCommandSpec(
    name: 'infra plan',
    description: 'Show the steps that would converge each host on dartvel.infra.<env>.',
    function: _infraPlanCommand,
    invocation: 'dartvel infra plan <environment>',
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'environment', type: .strings, positional: true, required: true),
      dv_framework.DVCommandParameter(name: 'out', type: .string, help: 'Write the plan to this file for `provision --plan`.'),
    ],
  ),
  dv_framework.DVCommandSpec(
    name: 'infra provision',
    description: 'Apply the plan to each host and verify the host matches afterwards.',
    function: _infraProvisionCommand,
    invocation: 'dartvel infra provision <environment>',
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'environment', type: .strings, positional: true, required: true),
      dv_framework.DVCommandParameter(name: 'plan', type: .string, help: 'Apply this plan file, and only while it is still the plan.'),
      dv_framework.DVCommandParameter(name: 'confirmDestructive', type: .flag, defaultText: 'false', defaultValue: false, negatable: false, help: 'Apply steps that remove units, files or credentials without asking.'),
    ],
  ),
  dv_framework.DVCommandSpec(
    name: 'infra check',
    description: 'Report drift, stopped services, failing certificate renewal and stale restores as DV-INFRA findings.',
    function: _infraCheckCommand,
    invocation: 'dartvel infra check <environment>',
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'environment', type: .strings, positional: true, required: true),
      dv_framework.DVCommandParameter(name: 'json', type: .flag, defaultText: 'false', defaultValue: false, negatable: false, help: 'Print findings as JSON.'),
    ],
  ),
  dv_framework.DVCommandSpec(
    name: 'key generate',
    description: 'Generate the application key. Refuses if one exists.',
    function: _keyGenerateCommand,
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'store', type: .string, defaultText: '\'auto\'', defaultValue: 'auto', allowed: <String>['auto', 'secret-service', 'file'], help: 'Where the key is held. auto uses the Secret Service when one answers, else a file only you can read.'),
      dv_framework.DVCommandParameter(name: 'home', type: .string, help: 'The home directory for the file store. Defaults to yours.'),
      dv_framework.DVCommandParameter(name: 'app', type: .string, help: 'The application the key belongs to. Defaults to the pubspec name here.'),
    ],
  ),
  dv_framework.DVCommandSpec(
    name: 'key rotate',
    description: 'Replace the application key, recording both fingerprints.',
    function: _keyRotateCommand,
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'store', type: .string, defaultText: '\'auto\'', defaultValue: 'auto', allowed: <String>['auto', 'secret-service', 'file'], help: 'Where the key is held. auto uses the Secret Service when one answers, else a file only you can read.'),
      dv_framework.DVCommandParameter(name: 'home', type: .string, help: 'The home directory for the file store. Defaults to yours.'),
      dv_framework.DVCommandParameter(name: 'app', type: .string, help: 'The application the key belongs to. Defaults to the pubspec name here.'),
    ],
  ),
  dv_framework.DVCommandSpec(
    name: 'key status',
    description: 'Say whether there is a key, where it is held, and its fingerprint.',
    function: _keyStatusCommand,
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'store', type: .string, defaultText: '\'auto\'', defaultValue: 'auto', allowed: <String>['auto', 'secret-service', 'file'], help: 'Where the key is held. auto uses the Secret Service when one answers, else a file only you can read.'),
      dv_framework.DVCommandParameter(name: 'home', type: .string, help: 'The home directory for the file store. Defaults to yours.'),
      dv_framework.DVCommandParameter(name: 'app', type: .string, help: 'The application the key belongs to. Defaults to the pubspec name here.'),
    ],
  ),
  dv_framework.DVCommandSpec(
    name: 'key cloud',
    description: 'Keep a signing or store credential in Dartvel Cloud for this project, or list them.',
    function: _keyCloudCommand,
    invocation: 'dartvel key cloud [<name> <file>|-] [--delete]',
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'arguments', type: .strings, positional: true, required: true),
      dv_framework.DVCommandParameter(name: 'delete', type: .flag, defaultText: 'false', defaultValue: false, negatable: false, help: 'Remove the named credential from Dartvel Cloud.'),
      dv_framework.DVCommandParameter(name: 'cloudToken', type: .string, help: 'The Dartvel Cloud token. Defaults to DARTVEL_CLOUD_TOKEN, which keeps it out of shell history.'),
      dv_framework.DVCommandParameter(name: 'root', type: .host),
      dv_framework.DVCommandParameter(name: 'environment', type: .host),
      dv_framework.DVCommandParameter(name: 'log', type: .host),
      dv_framework.DVCommandParameter(name: 'readStdin', type: .host),
    ],
  ),
  dv_framework.DVCommandSpec(
    name: 'modules list',
    description: 'The modules this application mounts.',
    function: _modulesListCommand,
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'root', type: .host),
    ],
  ),
  dv_framework.DVCommandSpec(
    name: 'modules manifest',
    description: 'Write the manifest this module publishes about itself.',
    function: _modulesManifestCommand,
    invocation: 'dartvel modules manifest [--out path] [--key file --key-id name]',
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'out', type: .string, defaultText: '\'build/module-manifest.json\'', defaultValue: 'build/module-manifest.json', help: 'Where to write the manifest.'),
      dv_framework.DVCommandParameter(name: 'key', type: .string, help: 'A file holding the 32-byte P-256 signing key, base64url. Without it the manifest is written unsigned.'),
      dv_framework.DVCommandParameter(name: 'keyId', type: .string, help: 'The name a parent knows the signing key by.'),
      dv_framework.DVCommandParameter(name: 'root', type: .host),
    ],
  ),
  dv_framework.DVCommandSpec(
    name: 'modules publish',
    description: 'Check a module\'s declared capabilities against its code, sign it, and publish it to pub.dev.',
    function: _modulesPublishCommand,
    invocation: 'dartvel modules publish --key file --key-id name [--publisher domain] [--dry-run | --sign-only]',
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'key', type: .string, help: 'A file holding the 32-byte P-256 signing key, base64url.'),
      dv_framework.DVCommandParameter(name: 'keyId', type: .string, help: 'Your name for the signing key.'),
      dv_framework.DVCommandParameter(name: 'publisher', type: .string, help: 'The verified pub.dev publisher, as a claim. Parents never trust it for itself: they pin what the registry verifies.'),
      dv_framework.DVCommandParameter(name: 'dryRun', type: .flag, defaultText: 'false', defaultValue: false, negatable: false, help: 'Sign, then run dart pub publish --dry-run.'),
      dv_framework.DVCommandParameter(name: 'signOnly', type: .flag, defaultText: 'false', defaultValue: false, negatable: false, help: 'Sign, and leave publishing to you.'),
      dv_framework.DVCommandParameter(name: 'root', type: .host),
      dv_framework.DVCommandParameter(name: 'processRun', type: .host),
    ],
  ),
  dv_framework.DVCommandSpec(
    name: 'modules pin',
    description: 'Pin the version, digest, signing key and publisher of mounted modules into dartvel.module.lock.',
    function: _modulesPinCommand,
    invocation: 'dartvel modules pin [module id ...] [--allow-downgrade]',
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'ids', type: .strings, positional: true, required: true),
      dv_framework.DVCommandParameter(name: 'allowDowngrade', type: .flag, defaultText: 'false', defaultValue: false, negatable: false, help: 'Pin a version older than the current pin. Without it, a rollback is refused.'),
      dv_framework.DVCommandParameter(name: 'root', type: .host),
    ],
  ),
  dv_framework.DVCommandSpec(
    name: 'logs',
    description: 'Read the recent log records of a running Dartvel server.',
    function: _logsCommand,
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'url', type: .string, defaultText: '\'http://localhost:8080\'', defaultValue: 'http://localhost:8080', help: 'Base URL of the running Dartvel server to read from.'),
      dv_framework.DVCommandParameter(name: 'limit', type: .string, help: 'Show only the most recent N entries.'),
      dv_framework.DVCommandParameter(name: 'json', type: .flag, defaultText: 'false', defaultValue: false, negatable: false, help: 'Print each entry as the JSON the server sent, for piping.'),
    ],
  ),
  dv_framework.DVCommandSpec(
    name: 'traces',
    description: 'Read the recent trace spans of a running Dartvel server.',
    function: _tracesCommand,
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'url', type: .string, defaultText: '\'http://localhost:8080\'', defaultValue: 'http://localhost:8080', help: 'Base URL of the running Dartvel server to read from.'),
      dv_framework.DVCommandParameter(name: 'limit', type: .string, help: 'Show only the most recent N entries.'),
      dv_framework.DVCommandParameter(name: 'json', type: .flag, defaultText: 'false', defaultValue: false, negatable: false, help: 'Print each entry as the JSON the server sent, for piping.'),
    ],
  ),
  dv_framework.DVCommandSpec(
    name: 'capture pages',
    description: 'Photograph every page in a web build\'s sitemap at each size, in a real browser, and fail on a page that shows no text.',
    function: _capturePagesCommand,
    invocation: 'dartvel capture pages --web build/web --out build/shots',
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'web', type: .string, defaultText: '\'build/web\'', defaultValue: 'build/web', help: 'The built web output, with its sitemap.xml.'),
      dv_framework.DVCommandParameter(name: 'out', type: .string, defaultText: '\'build/shots\'', defaultValue: 'build/shots', help: 'Where the screenshots are written.'),
      dv_framework.DVCommandParameter(name: 'sizes', type: .string, defaultText: '\'1440x900,390x844\'', defaultValue: '1440x900,390x844', help: 'Viewports as WIDTHxHEIGHT, comma separated.'),
      dv_framework.DVCommandParameter(name: 'routes', type: .string, help: 'Paths to photograph, comma separated. Defaults to every page in sitemap.xml.'),
      dv_framework.DVCommandParameter(name: 'chrome', type: .string, help: 'The browser to run. Defaults to DARTVEL_CHROME or a system Chrome.'),
      dv_framework.DVCommandParameter(name: 'allowSkip', type: .flag, defaultText: 'false', defaultValue: false, help: 'Exit 0 when no browser can be launched, instead of failing.'),
    ],
  ),
  dv_framework.DVCommandSpec(
    name: 'privacy check',
    description: 'List every model with its subject path and retention.',
    function: _privacyCheckCommand,
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'io', type: .host),
    ],
  ),
  dv_framework.DVCommandSpec(
    name: 'privacy export',
    description: 'Write a subject\'s records, as JSON, to the path --out names.',
    function: _privacyExportCommand,
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'subject', type: .string, help: 'The subject, as model:id -- user:1042.'),
      dv_framework.DVCommandParameter(name: 'out', type: .string, help: 'Where to write the archive. Required.'),
      dv_framework.DVCommandParameter(name: 'force', type: .flag, defaultText: 'false', defaultValue: false, negatable: false, help: 'Replace a file already at --out.'),
      dv_framework.DVCommandParameter(name: 'io', type: .host),
    ],
  ),
  dv_framework.DVCommandSpec(
    name: 'privacy erase',
    description: 'Erase a subject\'s records: delete them, or keep and anonymize the ones a declared retention holds.',
    function: _privacyEraseCommand,
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'subject', type: .string, help: 'The subject, as model:id -- user:1042.'),
      dv_framework.DVCommandParameter(name: 'reason', type: .string, help: 'Why, as the audit record will say.'),
      dv_framework.DVCommandParameter(name: 'yes', type: .flag, defaultText: 'false', defaultValue: false, negatable: false, help: 'Erase without asking. Required where nobody can be asked.'),
      dv_framework.DVCommandParameter(name: 'io', type: .host),
    ],
  ),
  dv_framework.DVCommandSpec(
    name: 'privacy retention',
    description: 'Preview the next retention sweep (--plan). Sweeps run as a job.',
    function: _privacyRetentionCommand,
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'plan', type: .flag, defaultText: 'false', defaultValue: false, negatable: false, help: 'Say what the next sweep would delete or anonymize, changing nothing.'),
      dv_framework.DVCommandParameter(name: 'io', type: .host),
    ],
  ),
  dv_framework.DVCommandSpec(
    name: 'capture pty',
    description: 'Run a command under a pseudo-terminal and save its raw output.',
    function: _capturePtyCommand,
    invocation: 'dartvel capture pty <output> --seconds <n> [--interrupt] -- <command...>',
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'arguments', type: .strings, positional: true, required: true),
      dv_framework.DVCommandParameter(name: 'seconds', type: .string, defaultText: '\'25\'', defaultValue: '25', help: 'How long to let the command run before ending the capture.'),
      dv_framework.DVCommandParameter(name: 'rows', type: .string, defaultText: '\'40\'', defaultValue: '40', help: 'Terminal height. The application lays out against this.'),
      dv_framework.DVCommandParameter(name: 'columns', type: .string, defaultText: '\'120\'', defaultValue: '120', help: 'Terminal width.'),
      dv_framework.DVCommandParameter(name: 'interrupt', type: .flag, defaultText: 'false', defaultValue: false, negatable: false, help: 'End the capture by typing Ctrl+C, and fail unless the command then exits 0. Without it the command is killed.'),
      dv_framework.DVCommandParameter(name: 'exitWithin', type: .string, defaultText: '\'15\'', defaultValue: '15', help: 'With --interrupt, seconds the command has to exit.'),
    ],
  ),
  dv_framework.DVCommandSpec(
    name: 'capture pwa-sync',
    description: 'Fail unless a POST made offline is queued by the worker and replayed once online, in a real browser.',
    function: _capturePwaSyncCommand,
    invocation: 'dartvel capture pwa-sync --web build/web',
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'web', type: .string, defaultText: '\'build/web\'', defaultValue: 'build/web', help: 'The built web output, with its sw.js.'),
      dv_framework.DVCommandParameter(name: 'chrome', type: .string, help: 'The browser to run. Defaults to DARTVEL_CHROME or a system Chrome.'),
      dv_framework.DVCommandParameter(name: 'allowSkip', type: .flag, defaultText: 'false', defaultValue: false, help: 'Exit 0 when no browser can be launched, instead of failing. For machines that never had one.'),
    ],
  ),
  dv_framework.DVCommandSpec(
    name: 'queue work',
    description: 'Run queued jobs for a queue.',
    function: _queueWorkCommand,
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'queue', type: .string, defaultText: '\'default\'', defaultValue: 'default', help: 'Queue name to work.'),
      dv_framework.DVCommandParameter(name: 'maxJobs', type: .string, defaultText: '\'1\'', defaultValue: '1', help: 'Maximum jobs to reserve and process.'),
      dv_framework.DVCommandParameter(name: 'root', type: .host),
    ],
  ),
  dv_framework.DVCommandSpec(
    name: 'queue failed',
    description: 'List dead-lettered jobs for a queue.',
    function: _queueFailedCommand,
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'queue', type: .string, defaultText: '\'default\'', defaultValue: 'default', help: 'Queue name.'),
    ],
  ),
  dv_framework.DVCommandSpec(
    name: 'queue retry',
    description: 'Retry a dead-lettered job by id.',
    function: _queueRetryCommand,
    invocation: 'dartvel queue retry [arguments]',
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'id', type: .strings, positional: true, required: true),
    ],
  ),
  dv_framework.DVCommandSpec(
    name: 'queue flush',
    description: 'Remove pending and failed jobs for a queue.',
    function: _queueFlushCommand,
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'queue', type: .string, defaultText: '\'default\'', defaultValue: 'default', help: 'Queue name.'),
    ],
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
    name: 'sh',
    description: 'Run a cross-platform command with Dartvel escaping, env, and glob handling.',
    function: _shCommand,
    invocation: 'dartvel sh [arguments]',
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'command', type: .strings, positional: true, required: true),
      dv_framework.DVCommandParameter(name: 'print', type: .flag, defaultText: 'false', defaultValue: false, abbr: 'p', help: 'Print the resolved executable and arguments before running.'),
      dv_framework.DVCommandParameter(name: 'quiet', type: .flag, defaultText: 'false', defaultValue: false, abbr: 'q', help: 'Do not stream child process stdout/stderr.'),
      dv_framework.DVCommandParameter(name: 'env', type: .strings, defaultText: 'const <String>[]', defaultValue: <String>[], help: 'Environment override in KEY=value form. Can be repeated.'),
    ],
  ),
  dv_framework.DVCommandSpec(
    name: 'task',
    description: 'Run a task from pubspec.yaml dartvel.tasks.',
    function: _taskCommand,
    invocation: 'dartvel task [arguments]',
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'task', type: .strings, positional: true, required: true),
      dv_framework.DVCommandParameter(name: 'list', type: .flag, defaultText: 'false', defaultValue: false, abbr: 'l', help: 'List available Dartvel tasks.'),
      dv_framework.DVCommandParameter(name: 'print', type: .flag, defaultText: 'false', defaultValue: false, abbr: 'p', help: 'Print the resolved executable and arguments before running.'),
      dv_framework.DVCommandParameter(name: 'quiet', type: .flag, defaultText: 'false', defaultValue: false, abbr: 'q', help: 'Do not stream child process stdout/stderr.'),
      dv_framework.DVCommandParameter(name: 'root', type: .host),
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
    name: 'capture studio',
    description: 'Photograph every section of a running Studio, and fail on one that renders nothing.',
    function: _captureStudioCommand,
    invocation: 'dartvel capture studio --url http://127.0.0.1:8080/__studio/',
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'url', type: .string, defaultText: '\'http://127.0.0.1:8080/__studio/\'', defaultValue: 'http://127.0.0.1:8080/__studio/', help: 'Where the running Studio is.'),
      dv_framework.DVCommandParameter(name: 'out', type: .string, defaultText: '\'build/studio-shots\'', defaultValue: 'build/studio-shots', help: 'Where the screenshots are written.'),
      dv_framework.DVCommandParameter(name: 'sections', type: .string, defaultText: '\'Pages,Data,Site map,Frontend,Backend,Modules,Tasks,\' \'Queue,Cache,Team,Flags,Operations\'', defaultValue: 'Pages,Data,Site map,Frontend,Backend,Modules,Tasks,Queue,Cache,Team,Flags,Operations', help: 'The rail labels to photograph, comma separated. One that is not on this rail is skipped.'),
      dv_framework.DVCommandParameter(name: 'size', type: .string, defaultText: '\'1440x900\'', defaultValue: '1440x900', help: 'The viewport, as WIDTHxHEIGHT.'),
      dv_framework.DVCommandParameter(name: 'signIn', type: .string, help: 'The sign-in endpoint, e.g. http://127.0.0.1:8080/api/auth/sign-in. Studio answers somebody who may not open it exactly as it answers a route that does not exist, so without this a capture photographs a 404.'),
      dv_framework.DVCommandParameter(name: 'email', type: .string, help: 'The account to sign in as.'),
      dv_framework.DVCommandParameter(name: 'password', type: .string, help: 'Its password.'),
      dv_framework.DVCommandParameter(name: 'open', type: .string, defaultText: '\'Frontend=orderAhead,Backend=placeOrder\'', defaultValue: 'Frontend=orderAhead,Backend=placeOrder', help: 'One thing to click inside a section once it is up, as SECTION=ITEM pairs. A builder photographed with nothing open is a true picture of an empty panel and says nothing about what the builder does.'),
      dv_framework.DVCommandParameter(name: 'chrome', type: .string, help: 'The browser to run. Defaults to DARTVEL_CHROME or a system Chrome.'),
      dv_framework.DVCommandParameter(name: 'allowSkip', type: .flag, defaultText: 'false', defaultValue: false, help: 'Exit 0 when no browser can be launched, instead of failing.'),
    ],
  ),
  dv_framework.DVCommandSpec(
    name: 'test',
    description: 'Run Dartvel tests.',
    function: _testCommand,
    invocation: 'dartvel test [arguments]',
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'arguments', type: .strings, positional: true, required: true),
      dv_framework.DVCommandParameter(name: 'flutter', type: .flag, defaultText: 'false', defaultValue: false, help: 'Force flutter test instead of dart test.'),
      dv_framework.DVCommandParameter(name: 'dart', type: .flag, defaultText: 'false', defaultValue: false, help: 'Force dart test instead of flutter test.'),
      dv_framework.DVCommandParameter(name: 'watch', type: .flag, defaultText: 'false', defaultValue: false, help: 'Run the tests, then rerun them whenever a Dart file in the project changes: a changed test file reruns that file, any other change reruns the suite.'),
      dv_framework.DVCommandParameter(name: 'dryRun', type: .flag, defaultText: 'false', defaultValue: false, help: 'Print the resolved test command without executing it.'),
      dv_framework.DVCommandParameter(name: 'totalShards', type: .string, help: 'Total number of CI shards running this test suite.'),
      dv_framework.DVCommandParameter(name: 'shardIndex', type: .string, help: 'Zero-based index of this CI shard.'),
      dv_framework.DVCommandParameter(name: 'isolate', type: .flag, defaultText: 'false', defaultValue: false, help: 'Run tests with per-file isolation by forcing single concurrency.'),
      dv_framework.DVCommandParameter(name: 'updateGoldens', type: .flag, defaultText: 'false', defaultValue: false, help: 'Update golden snapshot files for golden UI tests.'),
      dv_framework.DVCommandParameter(name: 'reporter', type: .string, help: 'Pass a reporter to the selected test runner.'),
      dv_framework.DVCommandParameter(name: 'root', type: .host),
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
    name: 'updates release',
    description: 'Create Shorebird releases for target platforms. Arguments after -- go to the build.',
    function: _updatesReleaseCommand,
    invocation: 'dartvel updates release [arguments]',
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'build', type: .strings, positional: true, required: true),
      dv_framework.DVCommandParameter(name: 'platform', type: .strings, defaultText: 'const <String>[\'android\', \'ios\']', defaultValue: <String>['android', 'ios'], abbr: 'p', allowed: <String>['android', 'ios'], help: 'Target platform. Repeat to run multiple platforms. With --patch-source, defaults to android.'),
      dv_framework.DVCommandParameter(name: 'dryRun', type: .flag, defaultText: 'false', defaultValue: false, help: 'Print Shorebird commands without executing them.'),
      dv_framework.DVCommandParameter(name: 'patchSource', type: .string, help: 'Publish into a patch source this project hosts instead of Shorebird\'s service: the URL shorebird.yaml\'s base_url names on the web-server binary (with DARTVEL_UPDATES_TOKEN set to the token it was started with), or a directory a patch source is served from. Builds with Shorebird\'s Flutter at this project\'s Flutter version; needs no Shorebird account. Android, and iOS on macOS.', valueHelp: 'url|dir'),
      dv_framework.DVCommandParameter(name: 'autoInstall', type: .flag, help: 'With --patch-source: install Shorebird\'s Flutter and patch tool without prompting. Defaults to prompting when interactive, and to installing in CI.'),
      dv_framework.DVCommandParameter(name: 'publicKey', type: .string, valueHelp: 'public.pem', help: 'With --patch-source: build this RSA public key (PEM) into the release. Its devices then boot only patches signed by the matching private key.'),
      dv_framework.DVCommandParameter(name: 'context', type: .host),
      dv_framework.DVCommandParameter(name: 'line', type: .line),
    ],
  ),
  dv_framework.DVCommandSpec(
    name: 'updates patch',
    description: 'Create Shorebird patches for target platforms. Arguments after -- go to the build.',
    function: _updatesPatchCommand,
    invocation: 'dartvel updates patch [arguments]',
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'build', type: .strings, positional: true, required: true),
      dv_framework.DVCommandParameter(name: 'platform', type: .strings, defaultText: 'const <String>[\'android\', \'ios\']', defaultValue: <String>['android', 'ios'], abbr: 'p', allowed: <String>['android', 'ios'], help: 'Target platform. Repeat to run multiple platforms. With --patch-source, defaults to android.'),
      dv_framework.DVCommandParameter(name: 'dryRun', type: .flag, defaultText: 'false', defaultValue: false, help: 'Print Shorebird commands without executing them.'),
      dv_framework.DVCommandParameter(name: 'patchSource', type: .string, help: 'Publish into a patch source this project hosts instead of Shorebird\'s service: the URL shorebird.yaml\'s base_url names on the web-server binary (with DARTVEL_UPDATES_TOKEN set to the token it was started with), or a directory a patch source is served from. Builds with Shorebird\'s Flutter at this project\'s Flutter version; needs no Shorebird account. Android, and iOS on macOS.', valueHelp: 'url|dir'),
      dv_framework.DVCommandParameter(name: 'autoInstall', type: .flag, help: 'With --patch-source: install Shorebird\'s Flutter and patch tool without prompting. Defaults to prompting when interactive, and to installing in CI.'),
      dv_framework.DVCommandParameter(name: 'releaseVersion', type: .string, help: 'Existing release version to patch. With --patch-source, defaults to the pubspec version.'),
      dv_framework.DVCommandParameter(name: 'channel', type: .string, defaultText: '\'stable\'', defaultValue: 'stable', help: 'With --patch-source: the channel the patch is published to.'),
      dv_framework.DVCommandParameter(name: 'privateKey', type: .string, valueHelp: 'private.pem', help: 'With --patch-source: sign the patch with this RSA private key (PEM), the pair of the --public-key its release was built with.'),
      dv_framework.DVCommandParameter(name: 'rollout', type: .string, defaultText: '\'100\'', defaultValue: '100', valueHelp: 'percent', help: 'With --patch-source: the share of the release\'s devices the patch reaches at first. Raise it with `dartvel updates rollout`.'),
      dv_framework.DVCommandParameter(name: 'context', type: .host),
      dv_framework.DVCommandParameter(name: 'line', type: .line),
    ],
  ),
  dv_framework.DVCommandSpec(
    name: 'updates push',
    description: 'Alias for updates patch. Use updates patch in new scripts.',
    function: _updatesPushCommand,
    invocation: 'dartvel updates push [arguments]',
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'build', type: .strings, positional: true, required: true),
      dv_framework.DVCommandParameter(name: 'platform', type: .strings, defaultText: 'const <String>[\'android\', \'ios\']', defaultValue: <String>['android', 'ios'], abbr: 'p', allowed: <String>['android', 'ios'], help: 'Target platform. Repeat to run multiple platforms. With --patch-source, defaults to android.'),
      dv_framework.DVCommandParameter(name: 'dryRun', type: .flag, defaultText: 'false', defaultValue: false, help: 'Print Shorebird commands without executing them.'),
      dv_framework.DVCommandParameter(name: 'patchSource', type: .string, help: 'Publish into a patch source this project hosts instead of Shorebird\'s service: the URL shorebird.yaml\'s base_url names on the web-server binary (with DARTVEL_UPDATES_TOKEN set to the token it was started with), or a directory a patch source is served from. Builds with Shorebird\'s Flutter at this project\'s Flutter version; needs no Shorebird account. Android, and iOS on macOS.', valueHelp: 'url|dir'),
      dv_framework.DVCommandParameter(name: 'autoInstall', type: .flag, help: 'With --patch-source: install Shorebird\'s Flutter and patch tool without prompting. Defaults to prompting when interactive, and to installing in CI.'),
      dv_framework.DVCommandParameter(name: 'releaseVersion', type: .string, help: 'Existing release version to patch. With --patch-source, defaults to the pubspec version.'),
      dv_framework.DVCommandParameter(name: 'channel', type: .string, defaultText: '\'stable\'', defaultValue: 'stable', help: 'With --patch-source: the channel the patch is published to.'),
      dv_framework.DVCommandParameter(name: 'privateKey', type: .string, valueHelp: 'private.pem', help: 'With --patch-source: sign the patch with this RSA private key (PEM), the pair of the --public-key its release was built with.'),
      dv_framework.DVCommandParameter(name: 'rollout', type: .string, defaultText: '\'100\'', defaultValue: '100', valueHelp: 'percent', help: 'With --patch-source: the share of the release\'s devices the patch reaches at first. Raise it with `dartvel updates rollout`.'),
      dv_framework.DVCommandParameter(name: 'context', type: .host),
      dv_framework.DVCommandParameter(name: 'line', type: .line),
    ],
  ),
  dv_framework.DVCommandSpec(
    name: 'updates rollback',
    description: 'Roll back a Shorebird patch track.',
    function: _updatesRollbackCommand,
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'releaseVersion', type: .string, required: true, help: 'Release version containing the patch.'),
      dv_framework.DVCommandParameter(name: 'patchNumber', type: .string, required: true, help: 'Patch number to move to the selected track.'),
      dv_framework.DVCommandParameter(name: 'track', type: .string, defaultText: '\'stable\'', defaultValue: 'stable', help: 'Target Shorebird track.'),
      dv_framework.DVCommandParameter(name: 'platform', type: .string, defaultText: '\'android\'', defaultValue: 'android', allowed: <String>['android', 'ios'], help: 'With --patch-source: the platform whose patch is rolled back.'),
      dv_framework.DVCommandParameter(name: 'dryRun', type: .flag, defaultText: 'false', defaultValue: false, help: 'Print the Shorebird command without executing it.'),
      dv_framework.DVCommandParameter(name: 'patchSource', type: .string, help: 'Publish into a patch source this project hosts instead of Shorebird\'s service: the URL shorebird.yaml\'s base_url names on the web-server binary (with DARTVEL_UPDATES_TOKEN set to the token it was started with), or a directory a patch source is served from. Builds with Shorebird\'s Flutter at this project\'s Flutter version; needs no Shorebird account. Android, and iOS on macOS.', valueHelp: 'url|dir'),
      dv_framework.DVCommandParameter(name: 'autoInstall', type: .flag, help: 'With --patch-source: install Shorebird\'s Flutter and patch tool without prompting. Defaults to prompting when interactive, and to installing in CI.'),
      dv_framework.DVCommandParameter(name: 'context', type: .host),
    ],
  ),
  dv_framework.DVCommandSpec(
    name: 'updates rollout',
    description: 'Set the share of a release\'s devices a self-hosted patch reaches.',
    function: _updatesRolloutCommand,
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'releaseVersion', type: .string, required: true, help: 'Release version containing the patch.'),
      dv_framework.DVCommandParameter(name: 'patchNumber', type: .string, required: true, help: 'The patch whose rollout changes.'),
      dv_framework.DVCommandParameter(name: 'percent', type: .string, required: true, help: 'The share of devices, 0 to 100. A device reached stays reached as the share grows.'),
      dv_framework.DVCommandParameter(name: 'platform', type: .string, defaultText: '\'android\'', defaultValue: 'android', allowed: <String>['android', 'ios']),
      dv_framework.DVCommandParameter(name: 'patchSource', type: .string, required: true, help: 'The patch source the patch was published to: its URL (with DARTVEL_UPDATES_TOKEN set) or directory.', valueHelp: 'url|dir'),
      dv_framework.DVCommandParameter(name: 'context', type: .host),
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
