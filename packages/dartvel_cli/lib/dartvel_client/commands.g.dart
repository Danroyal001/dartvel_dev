// GENERATED – do not edit. `dartvel routes` writes this from the @DVCommand functions in lib/.
// ignore_for_file: unused_import, unused_shown_name, prefer_final_locals, avoid_print
import 'dart:io' as dv_io;

import 'package:dartvel_core/framework.dart' as dv_framework;
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';
import 'package:args/args.dart';
import 'package:args/command_runner.dart' show UsageException;
import 'package:args/command_runner.dart';
import 'package:crypto/crypto.dart';
import 'package:dartvel_cli/src/adoption/adoption_inventory.dart';
import 'package:dartvel_cli/src/adoption/adoption_plan.dart';
import 'package:dartvel_cli/src/adoption/local_schema.dart';
import 'package:dartvel_cli/src/agents/agent_docs.dart';
import 'package:dartvel_cli/src/agents/architecture_docs.dart';
import 'package:dartvel_cli/src/analysis/conventions_check.dart';
import 'package:dartvel_cli/src/analysis/syntax_check.dart';
import 'package:dartvel_cli/src/analysis/tooltip_lint.dart';
import 'package:dartvel_cli/src/build/admin_mount.dart' show dvAdminMount;
import 'package:dartvel_cli/src/build/android_release_hardening.dart' show dvAndroidSigningEnvironmentFor;
import 'package:dartvel_cli/src/build/app_entry.dart';
import 'package:dartvel_cli/src/build/app_id.dart' show dvAppIdDoctorLines;
import 'package:dartvel_cli/src/build/app_id.dart';
import 'package:dartvel_cli/src/build/build_target.dart';
import 'package:dartvel_cli/src/build/capture_verification.dart';
import 'package:dartvel_cli/src/build/conpty_windows.dart';
import 'package:dartvel_cli/src/build/deep_link_files.dart';
import 'package:dartvel_cli/src/build/dev_studio.dart';
import 'package:dartvel_cli/src/build/display_settings.dart';
import 'package:dartvel_cli/src/build/engine_build.dart';
import 'package:dartvel_cli/src/build/ensure_path.dart';
import 'package:dartvel_cli/src/build/lazy_backfill_setting.dart';
import 'package:dartvel_cli/src/build/page_shots.dart' show DVShotSize, dvParseShotSizes;
import 'package:dartvel_cli/src/build/page_shots.dart';
import 'package:dartvel_cli/src/build/platform_scaffold.dart';
import 'package:dartvel_cli/src/build/pty_capture.dart';
import 'package:dartvel_cli/src/build/pwa_sync_verification.dart';
import 'package:dartvel_cli/src/build/release_server.dart';
import 'package:dartvel_cli/src/build/render_backends.dart';
import 'package:dartvel_cli/src/build/runtime_packages.dart';
import 'package:dartvel_cli/src/build/seo_head.dart';
import 'package:dartvel_cli/src/build/spec_status.dart';
import 'package:dartvel_cli/src/build/static_seo.dart' show dvGuardedRoutes;
import 'package:dartvel_cli/src/build/studio_shots.dart';
import 'package:dartvel_cli/src/build/symbols_bundle.dart';
import 'package:dartvel_cli/src/build/symbols_upload.dart';
import 'package:dartvel_cli/src/build/target_packages.dart';
import 'package:dartvel_cli/src/build/webos_package.dart';
import 'package:dartvel_cli/src/cloud/cloud_build.dart';
import 'package:dartvel_cli/src/cloud/cloud_client.dart';
import 'package:dartvel_cli/src/commands/add_command.dart' as command_source0;
import 'package:dartvel_cli/src/commands/admin_command.dart' as command_source1;
import 'package:dartvel_cli/src/commands/adopt_command.dart' as command_source2;
import 'package:dartvel_cli/src/commands/adopt_command.dart' show dvAdoptFromTerminal;
import 'package:dartvel_cli/src/commands/ai_command.dart' as command_source3;
import 'package:dartvel_cli/src/commands/analyze_command.dart' as command_source4;
import 'package:dartvel_cli/src/commands/artifact_command.dart' as command_source5;
import 'package:dartvel_cli/src/commands/backup_command.dart' as command_source6;
import 'package:dartvel_cli/src/commands/build_command.dart'
    show embeddedBuildPlatforms, dvTargetContextFor;
import 'package:dartvel_cli/src/commands/build_command.dart' show buildPlatformArguments;
import 'package:dartvel_cli/src/commands/build_command.dart' show dvTargetContextFor;
import 'package:dartvel_cli/src/commands/cache_command.dart' as command_source7;
import 'package:dartvel_cli/src/commands/capture_command.dart' as command_source8;
import 'package:dartvel_cli/src/commands/compatibility_check_command.dart' as command_source9;
import 'package:dartvel_cli/src/commands/db_command.dart' as command_source10;
import 'package:dartvel_cli/src/commands/db_command.dart' show dvDatabaseSettings;
import 'package:dartvel_cli/src/commands/dev_command.dart' as command_source11;
import 'package:dartvel_cli/src/commands/docs_command.dart' as command_source12;
import 'package:dartvel_cli/src/commands/dv_command_adapter.dart';
import 'package:dartvel_cli/src/commands/engine_command.dart' as command_source13;
import 'package:dartvel_cli/src/commands/ensure_path_command.dart' as command_source14;
import 'package:dartvel_cli/src/commands/explain_command.dart' as command_source15;
import 'package:dartvel_cli/src/commands/firefox_capture_command.dart' as command_source16;
import 'package:dartvel_cli/src/commands/firefox_capture_command.dart';
import 'package:dartvel_cli/src/commands/flags_command.dart' as command_source17;
import 'package:dartvel_cli/src/commands/generate_command.dart' as command_source18;
import 'package:dartvel_cli/src/commands/i18n_command.dart' as command_source19;
import 'package:dartvel_cli/src/commands/import_command.dart' as command_source20;
import 'package:dartvel_cli/src/commands/infra_command.dart' as command_source21;
import 'package:dartvel_cli/src/commands/init_command.dart' as command_source22;
import 'package:dartvel_cli/src/commands/init_command.dart' show dvLocalPackagesDir;
import 'package:dartvel_cli/src/commands/inspect_command.dart' as command_source23;
import 'package:dartvel_cli/src/commands/key_command.dart' as command_source24;
import 'package:dartvel_cli/src/commands/mcp_command.dart' as command_source25;
import 'package:dartvel_cli/src/commands/migrate_code_command.dart' as command_source26;
import 'package:dartvel_cli/src/commands/modules_command.dart' as command_source27;
import 'package:dartvel_cli/src/commands/observability_commands.dart' as command_source28;
import 'package:dartvel_cli/src/commands/page_shots_capture_command.dart' as command_source29;
import 'package:dartvel_cli/src/commands/page_shots_capture_command.dart';
import 'package:dartvel_cli/src/commands/plugin_command.dart' as command_source30;
import 'package:dartvel_cli/src/commands/prerender_command.dart' as command_source31;
import 'package:dartvel_cli/src/commands/privacy_command.dart' as command_source32;
import 'package:dartvel_cli/src/commands/pty_capture_command.dart' as command_source33;
import 'package:dartvel_cli/src/commands/pty_capture_command.dart';
import 'package:dartvel_cli/src/commands/push_command.dart' as command_source34;
import 'package:dartvel_cli/src/commands/pwa_sync_capture_command.dart' as command_source35;
import 'package:dartvel_cli/src/commands/pwa_sync_capture_command.dart';
import 'package:dartvel_cli/src/commands/queue_command.dart' as command_source36;
import 'package:dartvel_cli/src/commands/routes_command.dart' as command_source37;
import 'package:dartvel_cli/src/commands/shell_command.dart' as command_source38;
import 'package:dartvel_cli/src/commands/spec_command.dart' as command_source39;
import 'package:dartvel_cli/src/commands/store_command.dart' as command_source40;
import 'package:dartvel_cli/src/commands/studio_shots_capture_command.dart' as command_source41;
import 'package:dartvel_cli/src/commands/studio_shots_capture_command.dart';
import 'package:dartvel_cli/src/commands/symbols_command.dart' as command_source42;
import 'package:dartvel_cli/src/commands/targets_command.dart' as command_source43;
import 'package:dartvel_cli/src/commands/test_command.dart' as command_source44;
import 'package:dartvel_cli/src/commands/update_command.dart' as command_source45;
import 'package:dartvel_cli/src/commands/update_command.dart';
import 'package:dartvel_cli/src/commands/updates_command.dart' as command_source46;
import 'package:dartvel_cli/src/commands/upgrade_command.dart' as command_source47;
import 'package:dartvel_cli/src/commands/version_command.dart' as command_source48;
import 'package:dartvel_cli/src/commands/version_command.dart' show dartvelCliVersion;
import 'package:dartvel_cli/src/commands/version_command.dart';
import 'package:dartvel_cli/src/commands/webos_command.dart' as command_source49;
import 'package:dartvel_cli/src/config/dartvel_config.dart';
import 'package:dartvel_cli/src/devclient/android_dev_client.dart';
import 'package:dartvel_cli/src/devclient/backend_hot_reload.dart';
import 'package:dartvel_cli/src/devclient/dev_client_attach.dart';
import 'package:dartvel_cli/src/devclient/dev_client_server.dart';
import 'package:dartvel_cli/src/devclient/dev_preview_link.dart';
import 'package:dartvel_cli/src/docs/docs_server.dart';
import 'package:dartvel_cli/src/docs/docs_site.dart';
import 'package:dartvel_cli/src/doctor/doctor.dart' as command_source50;
import 'package:dartvel_cli/src/doctor/kiosk_check.dart';
import 'package:dartvel_cli/src/doctor/memory_check.dart';
import 'package:dartvel_cli/src/doctor/module_check.dart';
import 'package:dartvel_cli/src/doctor/project_layout_check.dart';
import 'package:dartvel_cli/src/doctor/pubspec_overrides_check.dart';
import 'package:dartvel_cli/src/dv/project.dart' show buildDvProject;
import 'package:dartvel_cli/src/dv/semicolons.dart' show toDialect;
import 'package:dartvel_cli/src/generators/analytics_generator.dart';
import 'package:dartvel_cli/src/generators/annotation_args.dart';
import 'package:dartvel_cli/src/generators/backend_generator.dart';
import 'package:dartvel_cli/src/generators/flag_generator.dart';
import 'package:dartvel_cli/src/generators/generate_check.dart';
import 'package:dartvel_cli/src/generators/primary_constructors.dart';
import 'package:dartvel_cli/src/generators/privacy_declarations.dart';
import 'package:dartvel_cli/src/generators/routes_generator.dart' as routes;
import 'package:dartvel_cli/src/generators/routes_generator.dart';
import 'package:dartvel_cli/src/graph/kiosk_inspection.dart';
import 'package:dartvel_cli/src/graph/live_windows.dart';
import 'package:dartvel_cli/src/graph/module_manifest.dart';
import 'package:dartvel_cli/src/graph/module_mounts.dart';
import 'package:dartvel_cli/src/graph/project_graph.dart';
import 'package:dartvel_cli/src/graph/windowing_config.dart';
import 'package:dartvel_cli/src/i18n/extract.dart';
import 'package:dartvel_cli/src/import/openapi_import.dart';
import 'package:dartvel_cli/src/import/postman_import.dart';
import 'package:dartvel_cli/src/infra/ssh_host.dart';
import 'package:dartvel_cli/src/mcp/framework_mcp_server.dart';
import 'package:dartvel_cli/src/module_trust/module_lock.dart';
import 'package:dartvel_cli/src/module_trust/module_publish.dart';
import 'package:dartvel_cli/src/module_trust/module_trust.dart';
import 'package:dartvel_cli/src/module_trust/package_digest.dart';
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
import 'package:dartvel_cli/src/secrets/secrets_analysis.dart';
import 'package:dartvel_cli/src/store/data_safety.dart';
import 'package:dartvel_cli/src/templates/project_templates.dart';
import 'package:dartvel_cli/src/templates/site_template.dart';
import 'package:dartvel_cli/src/update/self_update.dart';
import 'package:dartvel_cli/src/updates/self_hosted_updates.dart';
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
import 'package:dartvel_cli/src/utils/toolchain.dart' show isCiEnvironment, isExecutableOnPath;
import 'package:dartvel_cli/src/utils/toolchain.dart' show isCiEnvironment;
import 'package:dartvel_core/cloud.dart';
import 'package:dartvel_core/config.dart' show dvWithPlatforms;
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
        DVBackupCheck,
        DVBackupException,
        DVBackupRuntime,
        DVBackupSettings,
        DVBackupSnapshot,
        DVBackups,
        DVCommand,
        DVDatabaseConnection,
        DVDatabaseEngine,
        DVLocalFileStorageAdapter;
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
        DVStudioClaim,
        DVStudioGrant,
        DVStudioGrants,
        DVTenants,
        SqliteDVDatabaseAdapter;
import 'package:dartvel_core/dartvel.dart'
    show DVAdminMount, DVCommand, DVCommandLine, DVCommandUsageError, DVPreviewAppLink, DVStudioDevGrant;
import 'package:dartvel_core/dartvel.dart'
    show DVCacheTags, DVCommand, DVDatabaseCacheAdapter, DVTestHarness, SqliteDVDatabaseAdapter;
import 'package:dartvel_core/dartvel.dart'
    show DVCommand, DVCommandUsageError, DVModuleEnvironment, DVModuleOutcome;
import 'package:dartvel_core/dartvel.dart'
    show DVCommand, DVWebPushKeyPair, dvWebPushBase64Encode;
import 'package:dartvel_core/dartvel.dart' hide Platform;
import 'package:dartvel_core/dartvel.dart' show DVCommand, DVCommandLine;
import 'package:dartvel_core/dartvel.dart' show DVCommand, DVCrashConfig;
import 'package:dartvel_core/dartvel.dart' show DVCommand, DVCronSchedule;
import 'package:dartvel_core/dartvel.dart' show DVCommand, DVDiagnostic, DVDiagnostics;
import 'package:dartvel_core/dartvel.dart' show DVCommand, DVKioskTarget, dvPlatformTargets;
import 'package:dartvel_core/dartvel.dart' show DVCommand, DVQueues;
import 'package:dartvel_core/dartvel.dart' show DVCommand;
import 'package:dartvel_core/framework.dart' show DVCommandUsageError;
import 'package:dartvel_shelf/symbols.dart' show DVNativeStackSymbolizer;
import 'package:file/local.dart';
import 'package:glob/glob.dart';
import 'package:glob/list_local_fs.dart';
import 'package:path/path.dart' as p;
import 'package:pub_semver/pub_semver.dart';
import 'package:watcher/watcher.dart';
import 'package:yaml/yaml.dart' show loadYaml;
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

Future<void> _adminGrantCommand(
  List<String> account, {
  @DVCommand.option(
    help: 'The SQLite file the application uses, such as '
        'dartvel_data/data.db beside a web-server binary. Defaults to '
        'DATABASE_URL, then dartvel.database.',
  )
  String? database,
  @DVCommand.option(help: 'The tenant the account signs in on.') String tenant = 'default',
  @DVCommand.option(fromHost: true) command_source1.DVAdminCommandIo? io,
}) =>
    command_source1.DartvelAdminGrant(io ?? command_source1.DVAdminCommandIo.standard(), database: database, tenant: tenant).run(account);

Future<void> _adminRevokeCommand(
  List<String> account, {
  @DVCommand.option(
    help: 'The SQLite file the application uses, such as '
        'dartvel_data/data.db beside a web-server binary. Defaults to '
        'DATABASE_URL, then dartvel.database.',
  )
  String? database,
  @DVCommand.option(help: 'The tenant the account signs in on.') String tenant = 'default',
  @DVCommand.option(fromHost: true) command_source1.DVAdminCommandIo? io,
}) =>
    command_source1.DartvelAdminRevoke(io ?? command_source1.DVAdminCommandIo.standard(), database: database, tenant: tenant).run(account);

Future<void> _adminListCommand({
  @DVCommand.option(
    help: 'The SQLite file the application uses, such as '
        'dartvel_data/data.db beside a web-server binary. Defaults to '
        'DATABASE_URL, then dartvel.database.',
  )
  String? database,
  @DVCommand.option(fromHost: true) command_source1.DVAdminCommandIo? io,
}) =>
    command_source1.DartvelAdminList(io ?? command_source1.DVAdminCommandIo.standard(), database: database).run();

void _adminGenerateCommand({
  @DVCommand.option(abbr: 'f', help: 'Overwrite generated admin files.') bool force = false,
  @DVCommand.option(fromHost: true) String? root,
}) =>
    command_source1.dvAdminGenerate(root ?? Directory.current.path, force: force);

void _devtoolsCommand({
  @DVCommand.option(abbr: 'f', help: 'Overwrite generated devtools files.') bool force = false,
  @DVCommand.option(fromHost: true) String? root,
}) =>
    command_source1.dvDevtools(root ?? Directory.current.path, force: force);

Future<void> _adminSetupCodeCommand({
  @DVCommand.option(
    help: 'The SQLite file the application uses, such as '
        'dartvel_data/data.db beside a web-server binary. Defaults to '
        'DATABASE_URL, then dartvel.database.',
  )
  String? database,
  @DVCommand.option(fromHost: true) command_source1.DVAdminCommandIo? io,
}) =>
    command_source1.DartvelAdminSetupCode(io ?? command_source1.DVAdminCommandIo.standard(), database: database).run();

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
  if (folder.isNotEmpty || command_source2.dvInitCreatesProject(Directory.current.path)) {
    await runner!.run(<String>['create', ...folder]);
    return 0;
  }
  return command_source2.dvAdoptFromTerminal(Directory.current.path, dryRun: dryRun, assumeYes: yes);
}

void _aiContextCommand({@DVCommand.option(fromHost: true) String? root}) => command_source3.dvAiContext(root ?? Directory.current.path);

void _aiDoctorCommand({@DVCommand.option(fromHost: true) String? root}) => command_source3.dvAiDoctor(root ?? Directory.current.path);

void _aiGenerateCommand(List<String> prompt, {@DVCommand.option(fromHost: true) String? root}) =>
    command_source3.dvAiGenerate(prompt, root ?? Directory.current.path);

Future<void> _analyzeCommand(
  List<String> analysis, {
  @DVCommand.option(negatable: false, help: 'Emit the published measurements as JSON.') bool json = false,
  // The project; the working directory when absent. A test passes its own,
  // because that directory is one value shared by every suite in the process.
  @DVCommand.option(fromHost: true) String? root,
}) =>
    command_source4.DartvelAnalyze(root: root).run(analysis, asJson: json);

Future<void> _artifactSplitCommand(
  List<String> rest, {
  @DVCommand.option(abbr: 'o', help: 'Directory to write the chunks and manifest into.') String out = '.',
  // The literal is defaultChunkSize (90 MiB), which help shows as the default.
  @DVCommand.option(help: 'Bytes per chunk. The default is under GitHub\'s 100 MB hard block.')
  String chunkSize = '94371840',
}) =>
    command_source5.dvArtifactSplit(rest, out: out, chunkSize: chunkSize);

Future<void> _artifactJoinCommand(
  List<String> rest, {
  @DVCommand.option(
    abbr: 'o',
    help: 'Where to write the rebuilt file. Defaults to the manifest\'s '
        'own name, beside it.',
  )
  String? out,
}) =>
    command_source5.dvArtifactJoin(rest, out: out);

Future<void> _backupCreateCommand({
  @DVCommand.option(help: 'The SQLite file to back up, when it is not the one dartvel.database names.') String? database,
  @DVCommand.option(help: 'The folder DV.FileStorage keeps files in, when dartvel.backup.files does not say.') String? files,
  @DVCommand.option(help: 'Where backups are kept.') String? directory,
}) async {
  exitCode = await command_source6.DVBackupCli().create(database: database, files: files, directory: directory);
}

Future<void> _backupListCommand({
  @DVCommand.option(help: 'The SQLite file, when it is not the one dartvel.database names.') String? database,
  @DVCommand.option(help: 'The folder DV.FileStorage keeps files in.') String? files,
  @DVCommand.option(help: 'Where backups are kept.') String? directory,
}) async {
  exitCode = await command_source6.DVBackupCli().list(database: database, files: files, directory: directory);
}

Future<void> _backupVerifyCommand(
  List<String> backup, {
  @DVCommand.option(help: 'The SQLite file, when it is not the one dartvel.database names.') String? database,
  @DVCommand.option(help: 'The folder DV.FileStorage keeps files in.') String? files,
  @DVCommand.option(help: 'Where backups are kept.') String? directory,
}) async {
  exitCode = await command_source6.DVBackupCli().verify(
      backup.isEmpty ? 'latest' : backup.first,
      database: database, files: files, directory: directory);
}

Future<void> _backupRestoreCommand(
  List<String> backup, {
  @DVCommand.option(negatable: false, help: 'Restore without asking.') bool yes = false,
  @DVCommand.option(negatable: false, help: 'Stage the restore and let the server switch it in when it next starts, for a server that is running.') bool nextStart = false,
  @DVCommand.option(help: 'The SQLite file, when it is not the one dartvel.database names.') String? database,
  @DVCommand.option(help: 'The folder DV.FileStorage keeps files in.') String? files,
  @DVCommand.option(help: 'Where backups are kept.') String? directory,
}) async {
  exitCode = await command_source6.DVBackupCli().restore(
      backup.isEmpty ? 'latest' : backup.first,
      yes: yes, nextStart: nextStart,
      database: database, files: files, directory: directory);
}

Future<void> _backupPruneCommand({
  @DVCommand.option(help: 'The SQLite file, when it is not the one dartvel.database names.') String? database,
  @DVCommand.option(help: 'The folder DV.FileStorage keeps files in.') String? files,
  @DVCommand.option(help: 'Where backups are kept.') String? directory,
}) async {
  exitCode = await command_source6.DVBackupCli().prune(database: database, files: files, directory: directory);
}

Future<void> _dbBackupCommand({
  @DVCommand.option(help: 'The SQLite file to back up, when it is not the one dartvel.database names.') String? database,
  @DVCommand.option(help: 'The folder DV.FileStorage keeps files in, when dartvel.backup.files does not say.') String? files,
  @DVCommand.option(help: 'Where backups are kept.') String? directory,
}) async {
  exitCode = await command_source6.DVBackupCli().create(database: database, files: files, directory: directory);
}

Future<void> _dbRestoreCommand(
  List<String> backup, {
  @DVCommand.option(negatable: false, help: 'Restore without asking.') bool yes = false,
  @DVCommand.option(negatable: false, help: 'Stage the restore and let the server switch it in when it next starts.') bool nextStart = false,
  @DVCommand.option(help: 'The SQLite file, when it is not the one dartvel.database names.') String? database,
  @DVCommand.option(help: 'The folder DV.FileStorage keeps files in.') String? files,
  @DVCommand.option(help: 'Where backups are kept.') String? directory,
}) async {
  exitCode = await command_source6.DVBackupCli().restore(
      backup.isEmpty ? 'latest' : backup.first,
      yes: yes, nextStart: nextStart,
      database: database, files: files, directory: directory);
}

Future<void> _cacheClearCommand({
  @DVCommand.option(help: 'Path to the SQLite database backing DVDatabaseCacheAdapter.') String? database,
  @DVCommand.option(help: 'Cache table name, when it was customised.') String table = 'dartvel_cache',
}) =>
    command_source7.dvCacheClear(database, table);

void _cacheRevalidateCommand(List<String> tag) => command_source7.dvCacheRevalidate(tag);

void _cacheInspectCommand(List<String> tag) => command_source7.dvCacheInspect(tag);

Future<void> _cachePurgeCommand({
  @DVCommand.option(help: 'Path to the SQLite database backing DVDatabaseCacheAdapter.') String? database,
  String table = 'dartvel_cache',
}) =>
    command_source7.dvCachePurge(database, table);

void _captureVerifyCommand(
  List<String> capture, {
  @DVCommand.option(help: 'Reject a capture narrower than this.') String minWidth = '1',
  @DVCommand.option(help: 'Reject a capture shorter than this.') String minHeight = '1',
  @DVCommand.option(help: 'Share of one colour above which the capture is called blank.') String maxDominant = '0.99',
  @DVCommand.option(aliases: <String>['expect-color'], help: 'An "r,g,b" the capture must contain.')
  String? expectColour,
  @DVCommand.option(help: 'What is being verified, for the failure message.') String label = 'the capture',
}) => command_source8.dvCaptureVerify(
  capture,
  minWidth: minWidth,
  minHeight: minHeight,
  maxDominant: maxDominant,
  expectColour: expectColour,
  label: label,
);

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
    command_source9.dvRunCompatibilityCheck(
      Directory.current.path,
      against: against,
      histogramPath: histogram,
      overrideReason: override,
      now: DateTime.now().toUtc(),
      out: stdout.writeln,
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
    command_source10.DartvelDbMigrate(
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

Future<void> _dbPushCommand({@DVCommand.option(fromHost: true) String? root}) => command_source10.dvDbPush(root ?? Directory.current.path);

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
    command_source10.dvDbPull(root ?? Directory.current.path, local: local);

Future<void> _dbSeedCommand({@DVCommand.option(fromHost: true) String? root}) => command_source10.dvDbSeed(root ?? Directory.current.path);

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
    command_source11.DartvelDev(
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
    command_source12.dvRunDocsCommand(output: output, serve: serve, port: port, fatalWarnings: fatalWarnings);

void _enginePlanCommand({
  @DVCommand.option(help: 'Architecture to build for.', allowedFrom: command_source13.dvEngineArchNames) String arch = 'x64',
  @DVCommand.option(help: 'Target operating system.', allowed: <String>['linux']) String os = 'linux',
  @DVCommand.option(help: 'Engine runtime mode.', allowedFrom: command_source13.dvEngineModeNames) String mode = 'release',
  @DVCommand.option(help: 'Absolute path to engine/src, so paths handed to gn resolve.') String? srcRoot,
  @DVCommand.option(help: 'Directory to assemble the custom toolchain in, when one is needed.') String? toolchainRoot,
  @DVCommand.option(negatable: false, help: r'Emit key=value lines for $GITHUB_OUTPUT instead of prose.')
  bool githubOutput = false,
}) => command_source13.dvEnginePlan(
  arch: arch,
  os: os,
  mode: mode,
  srcRoot: srcRoot,
  toolchainRoot: toolchainRoot,
  githubOutput: githubOutput,
);

Future<void> _engineVerifyCommand(
  List<String> directory, {
  @DVCommand.option(help: 'Architecture to build for.', allowedFrom: command_source13.dvEngineArchNames) String arch = 'x64',
  @DVCommand.option(help: 'Target operating system.', allowed: <String>['linux']) String os = 'linux',
  @DVCommand.option(help: 'Engine runtime mode.', allowedFrom: command_source13.dvEngineModeNames) String mode = 'release',
}) => command_source13.dvEngineVerify(directory, arch: arch, os: os, mode: mode);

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
    command_source14.DartvelEnsurePath().run(dryRun: dryRun, system: system, directory: directory);

void _explainCommand(List<String> code) => Logger.log(command_source15.dvExplain(code));

Future<void> _captureFirefoxCommand(
  List<String> arguments, {
  @DVCommand.option(help: 'The Firefox binary to drive.') String firefox = 'firefox',
  @DVCommand.option(help: 'A prepared profile directory.') String? profile,
  @DVCommand.option(help: 'Seconds to wait for the page to lay out before giving up.') String settle = '40',
  String width = '1280',
  String height = '900',
}) =>
    command_source16.dvCaptureFirefox(arguments, firefox: firefox, profile: profile, settleOption: settle, width: width, height: height);

Future<void> _flagsListCommand() async {
  final String root = Directory.current.path;
  stdout.writeln(await command_source17.dvFlagsList(root: root, pkgName: command_source17.dvFlagsPackageName(root)));
}

Future<void> _flagsPruneCommand() async {
  final String root = Directory.current.path;
  stdout.writeln(await command_source17.dvFlagsPrune(
    root: root,
    pkgName: command_source17.dvFlagsPackageName(root),
    now: DateTime.now().toUtc(),
  ));
}

Future<void> _generatePageCommand(List<String> name, {@DVCommand.option(fromHost: true) String? root}) =>
    command_source18.dvGeneratePage(name, root ?? Directory.current.path);

Future<void> _generateModelCommand(List<String> name, {@DVCommand.option(fromHost: true) String? root}) =>
    command_source18.dvGenerateModel(name, root ?? Directory.current.path);

Future<void> _generateBackendFunctionCommand(List<String> name, {@DVCommand.option(fromHost: true) String? root}) =>
    command_source18.dvGenerateBackendFunction(name, root ?? Directory.current.path);

Future<void> _generateFormCommand(List<String> name, {@DVCommand.option(fromHost: true) String? root}) =>
    command_source18.dvGenerateForm(name, root ?? Directory.current.path);

Future<void> _i18nExtractCommand({
  @DVCommand.option(abbr: 'l', help: 'Locales to write. Defaults to the catalogues already present.')
  List<String> locale = const <String>[],
}) =>
    command_source19.DartvelI18nExtract().run(locale: locale);

Future<void> _i18nCheckCommand({
  @DVCommand.option(negatable: false, help: 'Exit non-zero when a locale is missing a translation.') bool strict = false,
}) =>
    command_source19.DartvelI18nCheck().run(strict: strict);

Future<void> _importOpenapiCommand(
  List<String> rest, {
  @DVCommand.option(negatable: false, help: 'List what would be written, and write nothing.') bool dryRun = false,
  @DVCommand.option(negatable: false, help: 'Replace files that are already there.') bool overwrite = false,
  @DVCommand.option(fromHost: true) String? root,
}) =>
    command_source20.DVOpenApiImporter(root: root).run(rest, dryRun: dryRun, overwrite: overwrite);

Future<void> _importPostmanCommand(
  List<String> rest, {
  @DVCommand.option(negatable: false, help: 'List what would be written, and write nothing.') bool dryRun = false,
  @DVCommand.option(negatable: false, help: 'Replace files that are already there.') bool overwrite = false,
  @DVCommand.option(fromHost: true) String? root,
}) =>
    command_source20.DVPostmanImporter(root: root).run(rest, dryRun: dryRun, overwrite: overwrite);

Future<void> _infraPlanCommand(
  List<String> environment, {
  @DVCommand.option(help: 'Write the plan to this file for `provision --plan`.') String? out,
  @DVCommand.option(
    negatable: false,
    help: 'Act on this machine instead of the hosts listed, without ssh: '
        'for a server provisioning itself after the installer.',
  )
  bool local = false,
}) async {
  final String name = command_source21.dvInfraEnvironment(environment);
  exitCode = await command_source21.DVInfraCli(root: Directory.current.path).plan(name, outFile: out, local: local);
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
  @DVCommand.option(
    negatable: false,
    help: 'Act on this machine instead of the hosts listed, without ssh: '
        'for a server provisioning itself after the installer.',
  )
  bool local = false,
}) async {
  final String name = command_source21.dvInfraEnvironment(environment);
  exitCode = await command_source21.DVInfraCli(root: Directory.current.path)
      .provision(name, planFile: plan, confirmDestructive: confirmDestructive, local: local);
}

Future<void> _infraCheckCommand(
  List<String> environment, {
  @DVCommand.option(negatable: false, help: 'Print findings as JSON.') bool json = false,
  @DVCommand.option(
    negatable: false,
    help: 'Act on this machine instead of the hosts listed, without ssh: '
        'for a server provisioning itself after the installer.',
  )
  bool local = false,
}) async {
  final String name = command_source21.dvInfraEnvironment(environment);
  exitCode = await command_source21.DVInfraCli(root: Directory.current.path).check(name, json: json, local: local);
}

Future<void> _createCommand(
  List<String> folder, {
  @DVCommand.option(help: 'Include web platform') bool web = true,
  @DVCommand.option(help: 'Include mobile platforms') bool mobile = true,
  @DVCommand.option(help: 'Include desktop platforms') bool desktop = true,
  // Reserved: accepted and not used yet.
  // ignore: unused_element_parameter
  @DVCommand.option(help: 'Enable SSR/SSG features') bool ssr = false,
  @DVCommand.option(
    negatable: false,
    help: 'Write the pages, backend functions and main file in .dv: '
        'Dart with data classes, union types, as? and optional '
        'semicolons. Each .dv file gets its .dart file beside it.',
  )
  bool dv = false,
  @DVCommand.option(
    help: 'What to start from. Asked on an interactive terminal; '
        'app when there is none.',
    allowed: <String>['app', 'site', 'blank'],
    allowedHelp: <String, String>{
      'app': 'One page to build from, with a sample backend function.',
      'site': 'A website: the blog, gallery, contact form and comments modules mounted, a home page, a menu and the account pages, in the app theme.',
      'blank': 'A page with only its title: no sample text, page states or backend functions.',
    },
  )
  String? template,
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
        'into the organisation when --org is not given, and the '
        'production address, https://<domain>, the sitemap and canonical '
        'links use.',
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
    command_source22.DartvelCreate(home: home).run(
      folder,
      web: web,
      mobile: mobile,
      desktop: desktop,
      requestedName: projectName,
      orgOption: org,
      domain: domain,
      dryRun: dryRun,
      yes: yes,
      dv: dv,
      template: template,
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
  // What "now" is for a schedule's next run; the machine's clock when absent.
  // A test pins it.
  @DVCommand.option(fromHost: true) DateTime Function()? clock,
}) =>
    command_source23.DartvelInspect(root: root, clock: clock).run(inspector, asJson: json, deviceProfile: deviceProfile);

Future<void> _keyGenerateCommand({
  @DVCommand.option(
    allowed: <String>['auto', 'secret-service', 'file'],
    help: 'Where the key is held. auto uses the Secret Service when one answers, else a file only you can read.',
  )
  String store = 'auto',
  @DVCommand.option(help: 'The home directory for the file store. Defaults to yours.') String? home,
  @DVCommand.option(help: 'The application the key belongs to. Defaults to the pubspec name here.') String? app,
}) =>
    command_source24.dvRunKeyTool((command_source24.DVKeyTool tool) => tool.generate(), store: store, home: home, app: app);

Future<void> _keyRotateCommand({
  @DVCommand.option(
    allowed: <String>['auto', 'secret-service', 'file'],
    help: 'Where the key is held. auto uses the Secret Service when one answers, else a file only you can read.',
  )
  String store = 'auto',
  @DVCommand.option(help: 'The home directory for the file store. Defaults to yours.') String? home,
  @DVCommand.option(help: 'The application the key belongs to. Defaults to the pubspec name here.') String? app,
}) =>
    command_source24.dvRunKeyTool((command_source24.DVKeyTool tool) => tool.rotate(), store: store, home: home, app: app);

Future<void> _keyStatusCommand({
  @DVCommand.option(
    allowed: <String>['auto', 'secret-service', 'file'],
    help: 'Where the key is held. auto uses the Secret Service when one answers, else a file only you can read.',
  )
  String store = 'auto',
  @DVCommand.option(help: 'The home directory for the file store. Defaults to yours.') String? home,
  @DVCommand.option(help: 'The application the key belongs to. Defaults to the pubspec name here.') String? app,
}) =>
    command_source24.dvRunKeyTool((command_source24.DVKeyTool tool) => tool.status(), store: store, home: home, app: app);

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
  exitCode = await command_source24.DartvelKeyCloud(root: root, environment: environment, log: log, readStdin: readStdin)
      .run(arguments, delete: delete, cloudToken: cloudToken);
}

Future<void> _mcpCommand() async {
  // Diagnostics go to stderr. stdout belongs to the protocol.
  stderr.writeln('dartvel mcp: serving the project graph for ${Directory.current.path}');
  await DartvelFrameworkMcpServer(root: Directory.current.path).serve();
}

Future<int> _migrateCodeCommand({
  @DVCommand.option(negatable: false, help: 'Write the rewrites. Without it nothing is written.') bool apply = false,
}) =>
    command_source26.dvRunMigrateCode(Directory.current.path, apply: apply, out: stdout.writeln);

void _modulesListCommand({@DVCommand.option(fromHost: true) String? root}) => command_source27.dvModulesList(root ?? Directory.current.path);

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
}) => command_source27.dvModulesManifest(root ?? Directory.current.path, out: out, keyPath: key, keyId: keyId);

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
  @DVCommand.option(fromHost: true) command_source27.ModulesProcessRun? processRun,
}) => command_source27.dvModulesPublish(
  root ?? Directory.current.path,
  processRun: processRun ?? command_source27.dvDefaultModulesProcessRun,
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
}) => command_source27.dvModulesPin(root ?? Directory.current.path, ids, allowDowngrade: allowDowngrade);

Future<void> _logsCommand({
  @DVCommand.option(help: 'Base URL of the running Dartvel server to read from.') String url = 'http://localhost:8080',
  @DVCommand.option(help: 'Show only the most recent N entries.') String? limit,
  @DVCommand.option(negatable: false, help: 'Print each entry as the JSON the server sent, for piping.') bool json = false,
}) =>
    command_source28.dvReadDiagnostics(command_source28.DVDiagnosticsKind.logs, url: url, limit: limit, rawJson: json);

Future<void> _tracesCommand({
  @DVCommand.option(help: 'Base URL of the running Dartvel server to read from.') String url = 'http://localhost:8080',
  @DVCommand.option(help: 'Show only the most recent N entries.') String? limit,
  @DVCommand.option(negatable: false, help: 'Print each entry as the JSON the server sent, for piping.') bool json = false,
}) =>
    command_source28.dvReadDiagnostics(command_source28.DVDiagnosticsKind.traces, url: url, limit: limit, rawJson: json);

Future<void> _capturePagesCommand({
  @DVCommand.option(help: 'The built web output, with its sitemap.xml.') String web = 'build/web',
  @DVCommand.option(help: 'Where the screenshots are written.') String out = 'build/shots',
  @DVCommand.option(help: 'Viewports as WIDTHxHEIGHT, comma separated.') String sizes = '1440x900,390x844',
  @DVCommand.option(help: 'Paths to photograph, comma separated. Defaults to every page in sitemap.xml.')
  String? routes,
  @DVCommand.option(help: 'The browser to run. Defaults to DARTVEL_CHROME or a system Chrome.') String? chrome,
  @DVCommand.option(help: 'Exit 0 when no browser can be launched, instead of failing.') bool allowSkip = false,
}) =>
    command_source29.dvRunCapturePages(web: web, out: out, sizesOption: sizes, routesOption: routes, chrome: chrome, allowSkip: allowSkip);

Future<void> _pluginAddCommand(
  List<String> rest, {
  @DVCommand.option(abbr: 'n', help: 'Plugin name (e.g., auth, analytics)') String? name,
  @DVCommand.option(fromHost: true) String? root,
}) =>
    command_source30.DartvelPluginAdd(root: root).run(rest, pluginName: name);

void _pluginListCommand() => command_source30.dvPluginList();

void _pluginRemoveCommand({@DVCommand.option(fromHost: true) String? root}) => command_source30.dvRemovePlugins(root ?? Directory.current.path);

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

Future<void> _privacyCheckCommand({@DVCommand.option(fromHost: true) command_source32.DVPrivacyCommandIo? io}) =>
    command_source32.DartvelPrivacyCheck(io ?? command_source32.DVPrivacyCommandIo()).run();

Future<void> _privacyExportCommand({
  @DVCommand.option(help: 'The subject, as model:id -- user:1042.') String? subject,
  @DVCommand.option(help: 'Where to write the archive. Required.') String? out,
  @DVCommand.option(negatable: false, help: 'Replace a file already at --out.') bool force = false,
  @DVCommand.option(fromHost: true) command_source32.DVPrivacyCommandIo? io,
}) =>
    command_source32.DartvelPrivacyExport(io ?? command_source32.DVPrivacyCommandIo()).run(rawSubject: subject, outPath: out, force: force);

Future<void> _privacyEraseCommand({
  @DVCommand.option(help: 'The subject, as model:id -- user:1042.') String? subject,
  @DVCommand.option(help: 'Why, as the audit record will say.') String? reason,
  @DVCommand.option(negatable: false, help: 'Erase without asking. Required where nobody can be asked.')
  bool yes = false,
  @DVCommand.option(fromHost: true) command_source32.DVPrivacyCommandIo? io,
}) =>
    command_source32.DartvelPrivacyErase(io ?? command_source32.DVPrivacyCommandIo()).run(rawSubject: subject, reason: reason, yes: yes);

Future<void> _privacyRetentionCommand({
  @DVCommand.option(
    negatable: false,
    help: 'Say what the next sweep would delete or anonymize, changing '
        'nothing.',
  )
  bool plan = false,
  @DVCommand.option(fromHost: true) command_source32.DVPrivacyCommandIo? io,
}) =>
    command_source32.DartvelPrivacyRetention(io ?? command_source32.DVPrivacyCommandIo()).run(plan: plan);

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
    command_source33.DartvelPtyCapture(
      arguments,
      secondsOption: seconds,
      rowsOption: rows,
      columnsOption: columns,
      interruptOption: interrupt,
      exitWithinOption: exitWithin,
    ).run();

void _pushVapidKeysCommand() {
  final ({String publicKey, String privateKey}) keys = command_source34.dvGenerateVapidKeys();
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

Future<void> _capturePwaSyncCommand({
  @DVCommand.option(help: 'The built web output, with its sw.js.') String web = 'build/web',
  @DVCommand.option(help: 'The browser to run. Defaults to DARTVEL_CHROME or a system Chrome.') String? chrome,
  @DVCommand.option(
    help: 'Exit 0 when no browser can be launched, instead of failing. For machines that never had one.',
  )
  bool allowSkip = false,
}) => command_source35.dvCapturePwaSync(web: web, chrome: chrome, allowSkip: allowSkip);

Future<void> _queueWorkCommand({
  @DVCommand.option(help: 'Queue name to work.') String queue = 'default',
  @DVCommand.option(help: 'Maximum jobs to reserve and process.') String maxJobs = '1',
  // The project whose worker runs; the working directory when absent.
  @DVCommand.option(fromHost: true) String? root,
}) =>
    command_source36.dvQueueWork(queue: queue, maxJobs: maxJobs, root: root);

Future<void> _queueFailedCommand({@DVCommand.option(help: 'Queue name.') String queue = 'default'}) => command_source36.dvQueueFailed(queue);

Future<void> _queueRetryCommand(List<String> id) => command_source36.dvQueueRetry(id);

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
    command_source38.dvSh(command, env: env, printCommand: print, quiet: quiet);

Future<void> _taskCommand(
  List<String> task, {
  @DVCommand.option(abbr: 'l', help: 'List available Dartvel tasks.') bool list = false,
  @DVCommand.option(abbr: 'p', help: 'Print the resolved executable and arguments before running.') bool print = false,
  @DVCommand.option(abbr: 'q', help: 'Do not stream child process stdout/stderr.') bool quiet = false,
  // The project the tasks are read from and run in; the working directory
  // when absent. A test passes its own.
  @DVCommand.option(fromHost: true) String? root,
}) =>
    command_source38.dvTask(task, root: root ?? Directory.current.path, list: list, printCommand: print, quiet: quiet);

void _specStatusCommand({
  @DVCommand.option(
    help: 'List the frozen surfaces that are not finished.',
    negatable: false,
  )
  bool contracts = false,
}) => command_source39.dvSpecStatus(contracts: contracts);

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
}) => command_source40.dvStoreDataSafety(
  root: root ?? Directory.current.path,
  out: printLine ?? stdout.writeln,
  format: format,
  directory: out,
  templatePath: template,
  unverified: unverifiedIds,
);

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
}) => command_source41.dvRunCaptureStudio(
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

void _symbolsCollectCommand({
  @DVCommand.option(help: 'The release the bundle is for. Defaults to the pubspec version.') String? release,
}) {
  final DVSymbolsCollection result = command_source42.dvCollectProjectSymbols(Directory.current.path, release: release);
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
  final bool ok = await command_source42.dvUploadProjectSymbols(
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
  @DVCommand.option(fromHost: true) command_source43.TargetsProcessRun? processRun,
}) =>
    command_source43.DartvelTargets(root: root, processRun: processRun).run(rest, path: path, gitUrl: gitUrl, gitRef: gitRef);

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
    command_source44.DartvelTest(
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
    command_source45.DartvelUpdate().run(checkOnly: check, force: force);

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
    command_source46.DartvelUpdatesPlatforms(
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
    command_source46.DartvelUpdatesPlatforms(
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
    command_source46.DartvelUpdatesPlatforms(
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
    command_source46.dvUpdatesRollback(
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
    command_source46.dvUpdatesRollout(
      context: context,
      releaseVersion: releaseVersion,
      patchNumber: patchNumber,
      percent: percent,
      platform: platform,
      patchSource: patchSource,
    );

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
    command_source47.dvRunUpgrade(Directory.current.path, plan: plan, project: project, out: stdout.writeln);

Future<void> _versionCommand() async {
  const version = command_source48.dartvelCliVersion;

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

void _webosVerifyPackageCommand(List<String> rest) => command_source49.dvVerifyWebosPackage(rest);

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
    allowedFrom: command_source50.dvDoctorTargets,
  )
  List<String> target = const <String>[],
  // The project checked by --modules, --target and --conventions; the
  // current directory when absent. Set by the host (a test), never the line.
  @DVCommand.option(fromHost: true)
  String? root,
}) =>
    command_source50.DartvelDoctor(root: root).run(modules: modules, conventions: conventions, targets: target);

/// The groups of subcommands this project declares with @DVCommand.group.
const List<dv_framework.DVCommandGroupSpec> dartvelCommandGroups = <dv_framework.DVCommandGroupSpec>[
  dv_framework.DVCommandGroupSpec(name: 'admin', description: 'Say who may open Studio. (admin generate is deprecated.)'),
  dv_framework.DVCommandGroupSpec(name: 'ai', description: 'Use AI on your project: export context, check setup, generate code.'),
  dv_framework.DVCommandGroupSpec(name: 'artifact', description: 'Split a large build artifact into committable chunks, or rejoin them.'),
  dv_framework.DVCommandGroupSpec(name: 'backup', description: 'Back up and restore the application\'s database and files.'),
  dv_framework.DVCommandGroupSpec(name: 'cache', description: 'Inspect and revalidate the Dartvel cache.'),
  dv_framework.DVCommandGroupSpec(name: 'db', description: 'Manage the Dartvel database schemas, migrations, and seeding.'),
  dv_framework.DVCommandGroupSpec(name: 'engine', description: 'Resolve and verify a from-source Flutter engine build.'),
  dv_framework.DVCommandGroupSpec(name: 'flags', description: 'List the declared feature flags, and the ones past their expiry.'),
  dv_framework.DVCommandGroupSpec(name: 'i18n', description: 'Extract translatable strings and check locale catalogues.'),
  dv_framework.DVCommandGroupSpec(name: 'import', description: 'Bring an external description into the project.'),
  dv_framework.DVCommandGroupSpec(name: 'infra', description: 'Provision and check the hosts declared under dartvel.infra.'),
  dv_framework.DVCommandGroupSpec(name: 'key', description: 'The application key in the platform key store, and signing credentials in Dartvel Cloud.'),
  dv_framework.DVCommandGroupSpec(name: 'modules', description: 'Inspect mounted modules, publish a signed module, and pin what is mounted.'),
  dv_framework.DVCommandGroupSpec(name: 'plugin', description: 'Manage Dartvel plugins.'),
  dv_framework.DVCommandGroupSpec(name: 'privacy', description: 'Check subject paths and retention, and export, erase or plan a retention sweep over the application database.'),
  dv_framework.DVCommandGroupSpec(name: 'push', description: 'Push notification setup: Web Push VAPID keys.'),
  dv_framework.DVCommandGroupSpec(name: 'queue', description: 'Work and inspect Dartvel queues.'),
  dv_framework.DVCommandGroupSpec(name: 'spec', description: 'Inspect the specification status index.'),
  dv_framework.DVCommandGroupSpec(name: 'store', description: 'Answers the app stores ask for, from the project.'),
  dv_framework.DVCommandGroupSpec(name: 'symbols', description: 'Collect a release build\'s mapping and debug symbols, and upload them to the crash backend.'),
  dv_framework.DVCommandGroupSpec(name: 'updates', description: 'Manage Over-The-Air (OTA) updates.'),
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
    description: 'Deprecated, removed after 3.53: Studio is the admin. Writes the old admin pages.',
    function: _adminGenerateCommand,
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'force', type: .flag, defaultText: 'false', defaultValue: false, abbr: 'f', help: 'Overwrite generated admin files.'),
      dv_framework.DVCommandParameter(name: 'root', type: .host),
    ],
  ),
  dv_framework.DVCommandSpec(
    name: 'devtools',
    description: 'Deprecated, removed after 3.53: Studio is the admin. Writes the old admin pages.',
    function: _devtoolsCommand,
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'force', type: .flag, defaultText: 'false', defaultValue: false, abbr: 'f', help: 'Overwrite generated devtools files.'),
      dv_framework.DVCommandParameter(name: 'root', type: .host),
    ],
  ),
  dv_framework.DVCommandSpec(
    name: 'admin setup-code',
    description: 'Print a fresh one-time code to claim Studio at <mount>/setup, when nobody owns it yet.',
    function: _adminSetupCodeCommand,
    invocation: 'dartvel admin setup-code [arguments]',
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'database', type: .string, help: 'The SQLite file the application uses, such as dartvel_data/data.db beside a web-server binary. Defaults to DATABASE_URL, then dartvel.database.'),
      dv_framework.DVCommandParameter(name: 'io', type: .host),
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
    name: 'backup create',
    description: 'Back up the database and every stored file now.',
    function: _backupCreateCommand,
    invocation: 'dartvel backup create',
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'database', type: .string, help: 'The SQLite file to back up, when it is not the one dartvel.database names.'),
      dv_framework.DVCommandParameter(name: 'files', type: .string, help: 'The folder DV.FileStorage keeps files in, when dartvel.backup.files does not say.'),
      dv_framework.DVCommandParameter(name: 'directory', type: .string, help: 'Where backups are kept.'),
    ],
  ),
  dv_framework.DVCommandSpec(
    name: 'backup list',
    description: 'List the backups, newest first, and when one last restored cleanly.',
    function: _backupListCommand,
    invocation: 'dartvel backup list',
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'database', type: .string, help: 'The SQLite file, when it is not the one dartvel.database names.'),
      dv_framework.DVCommandParameter(name: 'files', type: .string, help: 'The folder DV.FileStorage keeps files in.'),
      dv_framework.DVCommandParameter(name: 'directory', type: .string, help: 'Where backups are kept.'),
    ],
  ),
  dv_framework.DVCommandSpec(
    name: 'backup verify',
    description: 'Check every byte of a backup and restore its database into a throwaway copy.',
    function: _backupVerifyCommand,
    invocation: 'dartvel backup verify <backup|latest>',
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'backup', type: .strings, positional: true, required: true),
      dv_framework.DVCommandParameter(name: 'database', type: .string, help: 'The SQLite file, when it is not the one dartvel.database names.'),
      dv_framework.DVCommandParameter(name: 'files', type: .string, help: 'The folder DV.FileStorage keeps files in.'),
      dv_framework.DVCommandParameter(name: 'directory', type: .string, help: 'Where backups are kept.'),
    ],
  ),
  dv_framework.DVCommandSpec(
    name: 'backup restore',
    description: 'Put a backup back: restored beside the live data, checked, then switched in.',
    function: _backupRestoreCommand,
    invocation: 'dartvel backup restore <backup|latest> [--yes]',
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'backup', type: .strings, positional: true, required: true),
      dv_framework.DVCommandParameter(name: 'yes', type: .flag, defaultText: 'false', defaultValue: false, negatable: false, help: 'Restore without asking.'),
      dv_framework.DVCommandParameter(name: 'nextStart', type: .flag, defaultText: 'false', defaultValue: false, negatable: false, help: 'Stage the restore and let the server switch it in when it next starts, for a server that is running.'),
      dv_framework.DVCommandParameter(name: 'database', type: .string, help: 'The SQLite file, when it is not the one dartvel.database names.'),
      dv_framework.DVCommandParameter(name: 'files', type: .string, help: 'The folder DV.FileStorage keeps files in.'),
      dv_framework.DVCommandParameter(name: 'directory', type: .string, help: 'Where backups are kept.'),
    ],
  ),
  dv_framework.DVCommandSpec(
    name: 'backup prune',
    description: 'Remove the backups dartvel.backup.keep and max_age_days no longer keep.',
    function: _backupPruneCommand,
    invocation: 'dartvel backup prune',
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'database', type: .string, help: 'The SQLite file, when it is not the one dartvel.database names.'),
      dv_framework.DVCommandParameter(name: 'files', type: .string, help: 'The folder DV.FileStorage keeps files in.'),
      dv_framework.DVCommandParameter(name: 'directory', type: .string, help: 'Where backups are kept.'),
    ],
  ),
  dv_framework.DVCommandSpec(
    name: 'db backup',
    description: 'Back up the database and every stored file now (the same as dartvel backup create).',
    function: _dbBackupCommand,
    invocation: 'dartvel db backup',
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'database', type: .string, help: 'The SQLite file to back up, when it is not the one dartvel.database names.'),
      dv_framework.DVCommandParameter(name: 'files', type: .string, help: 'The folder DV.FileStorage keeps files in, when dartvel.backup.files does not say.'),
      dv_framework.DVCommandParameter(name: 'directory', type: .string, help: 'Where backups are kept.'),
    ],
  ),
  dv_framework.DVCommandSpec(
    name: 'db restore',
    description: 'Put a backup back (the same as dartvel backup restore).',
    function: _dbRestoreCommand,
    invocation: 'dartvel db restore <backup|latest> [--yes]',
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'backup', type: .strings, positional: true, required: true),
      dv_framework.DVCommandParameter(name: 'yes', type: .flag, defaultText: 'false', defaultValue: false, negatable: false, help: 'Restore without asking.'),
      dv_framework.DVCommandParameter(name: 'nextStart', type: .flag, defaultText: 'false', defaultValue: false, negatable: false, help: 'Stage the restore and let the server switch it in when it next starts.'),
      dv_framework.DVCommandParameter(name: 'database', type: .string, help: 'The SQLite file, when it is not the one dartvel.database names.'),
      dv_framework.DVCommandParameter(name: 'files', type: .string, help: 'The folder DV.FileStorage keeps files in.'),
      dv_framework.DVCommandParameter(name: 'directory', type: .string, help: 'Where backups are kept.'),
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
    name: 'engine plan',
    description: 'Print the build a given architecture and mode resolves to.',
    function: _enginePlanCommand,
    invocation: 'dartvel engine plan --arch arm --mode release',
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'arch', type: .string, defaultText: '\'x64\'', defaultValue: 'x64', help: 'Architecture to build for.', allowedFrom: command_source13.dvEngineArchNames),
      dv_framework.DVCommandParameter(name: 'os', type: .string, defaultText: '\'linux\'', defaultValue: 'linux', help: 'Target operating system.', allowed: <String>['linux']),
      dv_framework.DVCommandParameter(name: 'mode', type: .string, defaultText: '\'release\'', defaultValue: 'release', help: 'Engine runtime mode.', allowedFrom: command_source13.dvEngineModeNames),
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
      dv_framework.DVCommandParameter(name: 'arch', type: .string, defaultText: '\'x64\'', defaultValue: 'x64', help: 'Architecture to build for.', allowedFrom: command_source13.dvEngineArchNames),
      dv_framework.DVCommandParameter(name: 'os', type: .string, defaultText: '\'linux\'', defaultValue: 'linux', help: 'Target operating system.', allowed: <String>['linux']),
      dv_framework.DVCommandParameter(name: 'mode', type: .string, defaultText: '\'release\'', defaultValue: 'release', help: 'Engine runtime mode.', allowedFrom: command_source13.dvEngineModeNames),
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
    name: 'infra plan',
    description: 'Show the steps that would converge each host on dartvel.infra.<env>.',
    function: _infraPlanCommand,
    invocation: 'dartvel infra plan <environment>',
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'environment', type: .strings, positional: true, required: true),
      dv_framework.DVCommandParameter(name: 'out', type: .string, help: 'Write the plan to this file for `provision --plan`.'),
      dv_framework.DVCommandParameter(name: 'local', type: .flag, defaultText: 'false', defaultValue: false, negatable: false, help: 'Act on this machine instead of the hosts listed, without ssh: for a server provisioning itself after the installer.'),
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
      dv_framework.DVCommandParameter(name: 'local', type: .flag, defaultText: 'false', defaultValue: false, negatable: false, help: 'Act on this machine instead of the hosts listed, without ssh: for a server provisioning itself after the installer.'),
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
      dv_framework.DVCommandParameter(name: 'local', type: .flag, defaultText: 'false', defaultValue: false, negatable: false, help: 'Act on this machine instead of the hosts listed, without ssh: for a server provisioning itself after the installer.'),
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
      dv_framework.DVCommandParameter(name: 'dv', type: .flag, defaultText: 'false', defaultValue: false, negatable: false, help: 'Write the pages, backend functions and main file in .dv: Dart with data classes, union types, as? and optional semicolons. Each .dv file gets its .dart file beside it.'),
      dv_framework.DVCommandParameter(name: 'template', type: .string, help: 'What to start from. Asked on an interactive terminal; app when there is none.', allowed: <String>['app', 'site', 'blank'], allowedHelp: <String, String>{'app': 'One page to build from, with a sample backend function.', 'site': 'A website: the blog, gallery, contact form and comments modules mounted, a home page, a menu and the account pages, in the app theme.', 'blank': 'A page with only its title: no sample text, page states or backend functions.'}),
      dv_framework.DVCommandParameter(name: 'projectName', type: .string, help: 'The package name, when it should differ from the folder\'s. Lowercase with underscores, as `flutter create` requires.'),
      dv_framework.DVCommandParameter(name: 'org', type: .string, abbr: 'o', help: 'Your organisation, reverse-domain (digital.sigmadev). The application id becomes <org>.<project name>. Never com.example.'),
      dv_framework.DVCommandParameter(name: 'domain', type: .string, help: 'Your organisation\'s web domain (sigmadev.digital); reversed into the organisation when --org is not given, and the production address, https://<domain>, the sitemap and canonical links use.'),
      dv_framework.DVCommandParameter(name: 'dryRun', type: .flag, defaultText: 'false', defaultValue: false, negatable: false, help: 'In an existing project: print the adoption plan; write nothing.'),
      dv_framework.DVCommandParameter(name: 'yes', type: .flag, defaultText: 'false', defaultValue: false, abbr: 'y', negatable: false, help: 'In an existing project: apply the adoption plan without asking.'),
      dv_framework.DVCommandParameter(name: 'home', type: .host),
    ],
  ),
  dv_framework.DVCommandSpec(
    name: 'inspect',
    description: 'Inspect the project graph: routes, models, functions, jobs and schedules.',
    function: _inspectCommand,
    invocation: 'dartvel inspect [routes|models|model <Name>|modules|functions|function <name>|jobs|schedules|windows|kiosk|adoption] [--json] [--device-profile <id>]',
    parameters: <dv_framework.DVCommandParameter>[
      dv_framework.DVCommandParameter(name: 'inspector', type: .strings, positional: true, required: true),
      dv_framework.DVCommandParameter(name: 'json', type: .flag, defaultText: 'false', defaultValue: false, negatable: false, help: 'Emit the graph as JSON. The shape is versioned by graphVersion.'),
      dv_framework.DVCommandParameter(name: 'deviceProfile', type: .string, help: 'For kiosk: the device profile a build would select, whose kiosk entry goes over the section.'),
      dv_framework.DVCommandParameter(name: 'root', type: .host),
      dv_framework.DVCommandParameter(name: 'clock', type: .host),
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
    name: 'push vapid-keys',
    description: 'Generate a VAPID key pair for Web Push. Prints the private key once.',
    function: _pushVapidKeysCommand,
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
      dv_framework.DVCommandParameter(name: 'target', type: .strings, defaultText: 'const <String>[]', defaultValue: <String>[], help: 'Validate the toolchain for an embedded or TV build target, answer for a paid target through its package (or say how to get it), or, for android and ios, the deep-link verification documents the declared domains serve. Comma-separate several: --target android,ios.', allowedFrom: command_source50.dvDoctorTargets),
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
