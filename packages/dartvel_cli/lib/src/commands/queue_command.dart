@DVCommand.group(name: 'queue', description: 'Work and inspect Dartvel queues.')
library;

import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:dartvel_core/dartvel.dart' show DVCommand, DVQueues;
import 'package:dartvel_core/framework.dart' show DVCommandUsageError;
import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

import '../generators/routes_generator.dart' as routes;
import 'dv_command_adapter.dart';

/// `dartvel queue`: its subcommands are @DVCommand functions, registered from
/// the generated table.
///
/// [root] is the project `queue work` runs the worker of; the working
/// directory when null, which is what the CLI passes.
class QueueCommand extends Command<void> {
  QueueCommand({String? root}) {
    addSubcommand(DVCommandAdapter(dvGeneratedCommand('queue work'),
        presets: <String, Object>{if (root != null) 'root': root}));
    addSubcommand(DVCommandAdapter(dvGeneratedCommand('queue failed')));
    addSubcommand(DVCommandAdapter(dvGeneratedCommand('queue retry')));
    addSubcommand(DVCommandAdapter(dvGeneratedCommand('queue flush')));
  }

  @override
  final String name = 'queue';

  @override
  String get description => 'Work and inspect Dartvel queues.';
}

@DVCommand(name: 'queue work', description: 'Run queued jobs for a queue.')
// ignore: unused_element -- read by the generator, never called here.
Future<void> _queueWork({
  @DVCommand.option(help: 'Queue name to work.') String queue = 'default',
  @DVCommand.option(help: 'Maximum jobs to reserve and process.') String maxJobs = '1',
  // The project whose worker runs; the working directory when absent.
  @DVCommand.option(fromHost: true) String? root,
}) =>
    dvQueueWork(queue: queue, maxJobs: maxJobs, root: root);

/// `dartvel queue work`.
Future<void> dvQueueWork({required String queue, required String maxJobs, String? root}) async {
  final int? jobs = int.tryParse(maxJobs);
  if (jobs == null || jobs < 1) {
    throw DVCommandUsageError('--max-jobs must be a positive integer.', withDescription: true);
  }

  // In a Dartvel project the jobs, their handlers and the queue are the
  // application's, and none of them is in this process: working the CLI's
  // own queue drained a queue nothing had dispatched to and registered no
  // handler. So the project's generated backend runs as a worker, the same
  // program a DARTVEL_ROLE=worker unit starts, bounded by --max-jobs.
  final Directory project = Directory(root ?? Directory.current.path);
  if (_isDartvelProject(project)) {
    await routes.generate(root_: project.path);
    final Process worker = await Process.start(
      'dart',
      <String>[
        'run',
        '.dart_tool/dartvel_server.dart',
        '--max-jobs=$jobs',
      ],
      workingDirectory: project.path,
      environment: <String, String>{
        'DARTVEL_ROLE': 'worker',
        'DARTVEL_QUEUE': queue,
      },
      mode: ProcessStartMode.inheritStdio,
    );
    exitCode = await worker.exitCode;
    return;
  }

  // Outside a project there is only this process's queue.
  final completed = await const DVQueues().work(
    queue: queue,
    maxJobs: jobs,
  );
  stdout.writeln('Processed $completed job(s) from "$queue".');
}

bool _isDartvelProject(Directory root) {
  final File pubspec = File(p.join(root.path, 'pubspec.yaml'));
  if (!pubspec.existsSync()) return false;
  try {
    final Object? yaml = loadYaml(pubspec.readAsStringSync());
    return yaml is YamlMap && yaml.containsKey('dartvel');
  } on Object {
    return false;
  }
}

@DVCommand(name: 'queue failed', description: 'List dead-lettered jobs for a queue.')
// ignore: unused_element -- read by the generator, never called here.
Future<void> _queueFailed({@DVCommand.option(help: 'Queue name.') String queue = 'default'}) => dvQueueFailed(queue);

/// `dartvel queue failed`.
Future<void> dvQueueFailed(String queue) async {
  final jobs = await const DVQueues().deadLetters(queue);
  if (jobs.isEmpty) {
    stdout.writeln('No failed jobs in "$queue".');
    return;
  }
  for (final job in jobs) {
    stdout.writeln(
      '${job.id}\t${job.payloadType}\tattempts=${job.attempts}\terror=${job.lastError}',
    );
  }
}

@DVCommand(
  name: 'queue retry',
  description: 'Retry a dead-lettered job by id.',
  invocation: 'dartvel queue retry [arguments]',
)
// ignore: unused_element -- read by the generator, never called here.
Future<void> _queueRetry(List<String> id) => dvQueueRetry(id);

/// `dartvel queue retry <id>`.
Future<void> dvQueueRetry(List<String> args) async {
  if (args.length != 1 || args.single.trim().isEmpty) {
    throw DVCommandUsageError('Provide a failed job id to retry.', withDescription: true);
  }
  final id = args.single.trim();
  final retried = await const DVQueues().retry(id);
  if (!retried) {
    stderr.writeln('Failed job "$id" was not found.');
    exitCode = 1;
    return;
  }
  stdout.writeln('Retried job "$id".');
}

@DVCommand(name: 'queue flush', description: 'Remove pending and failed jobs for a queue.')
// ignore: unused_element -- read by the generator, never called here.
Future<void> _queueFlush({@DVCommand.option(help: 'Queue name.') String queue = 'default'}) async {
  final removed = await const DVQueues().flush(queue: queue);
  stdout.writeln('Removed $removed job(s) from "$queue".');
}
