import 'dart:io';

import 'package:args/command_runner.dart';

import '../upgrade/project_upgrade.dart';
import '../upgrade/release_metadata.dart';
import '../upgrade/upgrade_plan.dart';
import 'update_command.dart';

/// The CLI and project upgrade share one compensation boundary.
class UpgradeCommand extends Command<void> {
  UpgradeCommand() {
    argParser
      ..addFlag(
        'plan',
        negatable: false,
        help: 'Show the latest release project edits and compatibility checks. Writes nothing.',
      )
      ..addFlag(
        'project',
        defaultsTo: true,
        help: 'Upgrade the enclosing Dartvel project; --no-project only upgrades the CLI.',
      );
  }

  @override
  final String name = 'upgrade';
  @override
  final String description =
      'Upgrade the CLI and enclosing Dartvel project transactionally.';
  @override
  String get invocation => 'dartvel upgrade [--plan] [--no-project]';

  @override
  Future<void> run() async {
    final code = await dvRunUpgrade(
      Directory.current.path,
      plan: argResults!['plan'] as bool,
      noProject: !(argResults!['project'] as bool),
      out: stdout.writeln,
      fetchManifest: dvFetchReleaseManifest,
    );
    if (code != 0) exitCode = code;
  }
}

Future<int> dvRunUpgrade(
  String root, {
  required bool plan,
  required void Function(String) out,
  bool noProject = false,
  Future<void> Function()? selfUpgrade,
  Future<Map<String, Object?>> Function()? fetchManifest,
  DVProjectRelease? release,
  DVToolchainProbe? probe,
  DVGeneratedCheck? generatedCheck,
}) async {
  final project = noProject ? null : dvFindUpgradeProject(root);
  if (plan && project == null) {
    out(
      noProject
          ? 'Project upgrade disabled. Nothing has been changed.'
          : 'No Dartvel project found. Nothing has been changed.',
    );
    return noProject ? 0 : 1;
  }
  final manifest = fetchManifest != null
      ? await fetchManifest()
      : (!plan && selfUpgrade == null ? await dvFetchReleaseManifest() : null);
  final target =
      release ??
      (project != null && manifest != null
          ? await dvReadProjectRelease(manifest)
          : null);
  if (plan) {
    final result = await dvPlanUpgrade(
      project!,
      release: target,
      probe: probe,
      generatedCheck: generatedCheck,
    );
    out(result.render().trimRight());
    return result.blocked ? 1 : 0;
  }
  if (selfUpgrade != null) {
    // Legacy injection for CLI-only command tests.
    if (project != null) {
      throw StateError(
        'A project upgrade requires the transactional CLI updater.',
      );
    }
    await selfUpgrade();
  } else {
    await dvRunCliUpdate(
      manifest: manifest,
      projectUpgrade: project == null
          ? null
          : (context, installed, version) async {
              final metadata =
                  target ??
                  await dvReadProjectRelease(
                    manifest ?? await dvFetchReleaseManifest(),
                  );
              if (metadata.version != version) {
                throw StateError(
                  'Project target does not match installed CLI $version.',
                );
              }
              await dvApplyProjectUpgrade(
                context,
                project,
                metadata,
                executable: installed.path,
                out: out,
              );
            },
    );
  }
  return 0;
}
