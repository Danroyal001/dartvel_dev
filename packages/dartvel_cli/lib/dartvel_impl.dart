import 'dart:io';

import 'package:args/command_runner.dart';

import 'src/update/self_update.dart';
import 'src/commands/update_command.dart';
import 'src/commands/migrate_code_command.dart';
import 'src/commands/modules_command.dart';
import 'src/commands/analyze_command.dart';
import 'src/commands/inspect_command.dart';
import 'src/commands/admin_command.dart';
import 'src/commands/add_command.dart';
import 'src/commands/ai_command.dart';
import 'src/commands/artifact_command.dart';
import 'src/commands/capture_command.dart';
import 'src/commands/webos_command.dart';
import 'src/commands/docs_command.dart';
import 'src/commands/engine_command.dart';
import 'src/commands/ensure_path_command.dart';
import 'src/commands/build_command.dart';
import 'src/commands/targets_command.dart';
import 'src/commands/cache_command.dart';
import 'src/commands/compatibility_check_command.dart';
import 'src/commands/db_command.dart';
import 'src/commands/deploy_command.dart';
import 'src/commands/import_command.dart';
import 'src/commands/infra_command.dart';
import 'src/commands/dev_command.dart';
import 'src/commands/doctor_command.dart';
import 'src/commands/generate_command.dart';
import 'src/commands/i18n_command.dart';
import 'src/commands/adopt_command.dart';
import 'src/commands/init_command.dart';
import 'src/commands/observability_commands.dart';
import 'src/commands/plugin_command.dart';
import 'src/commands/prerender_command.dart';
import 'src/commands/preview_command.dart';
import 'src/commands/privacy_command.dart';
import 'src/commands/store_command.dart';
import 'src/commands/queue_command.dart';
import 'src/commands/shell_command.dart';
import 'src/commands/key_command.dart';
import 'src/commands/push_command.dart';
import 'src/commands/symbols_command.dart';
import 'src/commands/test_command.dart';
import 'src/commands/updates_command.dart';
import 'src/commands/upgrade_command.dart';
import 'package:dartvel_core/framework.dart' show dvInvokeCommand;

import 'src/commands/app_commands.dart';
import 'src/commands/dv_command_adapter.dart';
import 'src/tui/tui_launcher.dart';

Future<void> main(List<String> args) async {
  dvCleanupDeferredExecutables(File(Platform.resolvedExecutable));
  // Handle --version flag
  if (args.contains('--version')) {
    await dvInvokeCommand(dvGeneratedCommand('version'));
    return;
  }
  // Plain `dartvel` on an interactive terminal, and `dartvel --tui`: the
  // Dartvel TUI, a separate binary. Without a terminal or without it, plain
  // `dartvel` falls through to the help it always printed.
  final int? tuiStatus = await dvMaybeRunTui(args);
  if (tuiStatus != null) exit(tuiStatus);

  final runner = dartvelCommandRunner();

  // `dartvel <name>` for a name the CLI does not have and the project's
  // @DVCommand table does: the application's command, in its runtime.
  final int? appStatus = await dvMaybeRunApplicationCommand(args, cliCommands: runner.commands.keys.toSet());
  if (appStatus != null) exit(appStatus);

  try {
    await runner.run(args);
  } catch (e) {
    if (e is UsageException) {
      stderr.writeln(e.message);
      stderr.writeln(e.usage);
      exit(64);
    } else {
      stderr.writeln('An error occurred: $e');
      exit(1);
    }
  }
}

/// Every command the CLI has, in the order `dartvel --help` lists them.
///
/// A function so the table can be read without running a command. The
/// site builds its CLI reference from it, and a reference typed out by hand
/// goes stale the first time a command is added.
DartvelCommandRunner dartvelCommandRunner() =>
    DartvelCommandRunner('dartvel', 'The Dartvel CLI tool.')
      ..addCommand(InitCommand())
      ..addCommand(AdoptCommand())
      ..addCommand(DoctorCommand())
      ..addCommand(DevCommand())
      // run and start are aliases in DevCommand
      ..addCommand(DVCommandAdapter(dvGeneratedCommand('routes')))
      ..addCommand(InspectCommand())
      ..addCommand(AnalyzeCommand())
      ..addCommand(DVCommandAdapter(dvGeneratedCommand('mcp')))
      ..addCommand(BuildCommand())
      ..addCommand(TargetsCommand())
      ..addCommand(ArtifactCommand())
      ..addCommand(CaptureCommand())
      ..addCommand(WebosCommand())
      ..addCommand(DVCommandGroupAdapter.generated('spec'))
      ..addCommand(DVCommandGroupAdapter.generated('flags'))
      ..addCommand(DVCommandAdapter(dvGeneratedCommand('explain')))
      ..addCommand(DocsCommand())
      ..addCommand(EngineCommand())
      ..addCommand(EnsurePathCommand())
      ..addCommand(DeployCommand())
      ..addCommand(CompatibilityCheckCommand())
      ..addCommand(InfraCommand())
      ..addCommand(ImportCommand())
      ..addCommand(PreviewCommand())
      ..addCommand(PrerenderCommand())
      ..addCommand(PrivacyCommand())
      ..addCommand(StoreCommand())
      ..addCommand(PluginCommand())
      ..addCommand(AddCommand())
      ..addCommand(ModulesCommand())
      ..addCommand(UpdatesCommand())
      ..addCommand(QueueCommand())
      ..addCommand(CacheCommand())
      ..addCommand(KeyCommand())
      ..addCommand(PushCommand())
      ..addCommand(SymbolsCommand())
      ..addCommand(DbCommand())
      ..addCommand(GenerateCommand())
      ..addCommand(I18nCommand())
      ..addCommand(LogsCommand())
      ..addCommand(TracesCommand())
      ..addCommand(MetricsCommand())
      ..addCommand(AiCommand())
      ..addCommand(AdminCommand())
      ..addCommand(DevtoolsCommand())
      ..addCommand(ShCommand())
      ..addCommand(TaskCommand())
      ..addCommand(TestCommand())
      ..addCommand(MigrateCodeCommand())
      ..addCommand(UpdateCommand())
      ..addCommand(UpgradeCommand())
      ..addCommand(DVCommandAdapter(dvGeneratedCommand('version')));

