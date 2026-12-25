import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:dartvel_core/dartvel.dart' show DVCommand;

import '../adoption/adoption_plan.dart';
import '../agents/agent_docs.dart';
import '../agents/architecture_docs.dart';
import 'dv_command_adapter.dart';
import 'init_command.dart' show dvLocalPackagesDir;

/// `dartvel init` -- Dartvel inside a project that already exists.
///
/// It used to be an alias of `create`, which replaces the pubspec with the
/// scaffold template. Adoption makes the two words mean different things:
/// `create` makes a project, `init` adds the dependency and the `dartvel:`
/// key to one, and nothing else.
///
/// The plan is always printed first. It is applied after a yes at a terminal
/// or with `--yes`, never by default where nobody can answer.
@DVCommand(
  name: 'init',
  description: 'Add Dartvel to an existing project: the dependency and the dartvel: '
      'key, nothing else.',
  invocation: 'dartvel init [<folder>] [--dry-run] [--yes]',
)
// ignore: unused_element -- read by the generator, never called here.
Future<int> _adopt(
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
  if (folder.isNotEmpty || dvInitCreatesProject(Directory.current.path)) {
    await runner!.run(<String>['create', ...folder]);
    return 0;
  }
  return dvAdoptFromTerminal(Directory.current.path, dryRun: dryRun, assumeYes: yes);
}

/// `dartvel init`, registered from the generated table. The runner it is
/// registered in is handed to the command, which runs `create` there.
class AdoptCommand extends DVCommandAdapter {
  AdoptCommand() : super(dvGeneratedCommand('init'));

  @override
  Map<String, Object> get presets => <String, Object>{if (runner != null) 'runner': runner!};
}

/// [dvRunInit] at a terminal: the one adoption path `dartvel init` and
/// `dartvel create` both take in a project Dartvel did not make.
Future<int> dvAdoptFromTerminal(
  String root, {
  required bool dryRun,
  required bool assumeYes,
}) async =>
    dvRunInit(
      root,
      dryRun: dryRun,
      assumeYes: assumeYes,
      interactive: stdin.hasTerminal,
      confirm: () async {
        stdout.write('Apply these changes to pubspec.yaml? [y/N] ');
        final String answer = (stdin.readLineSync() ?? '').trim().toLowerCase();
        return answer == 'y' || answer == 'yes';
      },
      out: stdout.writeln,
      localPackagesDir: await dvLocalPackagesDir(),
    );

/// The body of `dartvel init`, returning the exit code.
///
/// Exit codes: 0 applied, dry run, or nothing to do; 1 refused or blocked;
/// 2 not applied because nobody confirmed.
/// Whether `dartvel init` in [root] creates a project rather than adding
/// Dartvel to one: true when there is no `pubspec.yaml` there.
bool dvInitCreatesProject(String root) =>
    !File('$root${Platform.pathSeparator}pubspec.yaml').existsSync();

Future<int> dvRunInit(
  String root, {
  required bool dryRun,
  required bool assumeYes,
  required bool interactive,
  required Future<bool> Function() confirm,
  required void Function(String) out,
  String? localPackagesDir,
}) async {
  final DVAdoptionPlan plan =
      dvPlanAdoption(root, localPackagesDir: localPackagesDir);
  out(plan.render().trimRight());

  if (plan.refusal != null) return 1;
  if (plan.alreadyInitialized) return 0;
  if (plan.blocked) {
    out('');
    out('Not applied: the report above has blocking items.');
    return 1;
  }
  if (dryRun) {
    out('');
    out('This was a dry run; nothing was written.');
    return 0;
  }
  if (!assumeYes) {
    if (!interactive) {
      out('');
      out('Not applied: there is no terminal to confirm at. Re-run with '
          '--yes to apply this plan, or --dry-run to only see it.');
      return 2;
    }
    if (!await confirm()) {
      out('Not applied.');
      return 2;
    }
  }

  final DVAdoptionApplyResult result = dvApplyAdoption(plan);
  out('');
  out(result.message);

  if (result.written) {
    // The project now has Dartvel, so it gets the agent rules too, from the
    // same generated block `dartvel create` writes and `dartvel dev` keeps
    // matched to the installed version. Adopting Dartvel and then having no
    // rules for the agent that is going to write the code is half an
    // adoption; this is the other half, and it is additive -- a file the
    // project already had keeps its own text.
    final DVAgentDocsSyncResult agentDocs = await dvSyncAgentDocs(root: root);
    if (agentDocs.created.isNotEmpty) {
      out('Agent rules set up: ${agentDocs.created.join(', ')} '
          '(matched to Dartvel ${agentDocs.version}).');
    }
    if (agentDocs.failed.isNotEmpty) {
      out('Could not write ${agentDocs.failed.join(', ')}; their previous '
          'contents are unchanged.');
    }

    final DVArchitectureDocsSyncResult archDocs = await dvSyncArchitectureDocs(
      root: root,
      version: agentDocs.version,
    );
    if (archDocs.created.isNotEmpty || archDocs.updated.isNotEmpty) {
      out('Architecture docs: ${archDocs.created.isNotEmpty ? 'created' : 'updated'} '
          '${[...archDocs.created, ...archDocs.updated].join(', ')}');
    }
  }
  return result.written ? 0 : 1;
}
