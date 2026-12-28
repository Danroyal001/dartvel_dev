import 'dart:io';

import 'package:dartvel_core/dartvel.dart' show DVCommand;
import 'package:dartvel_core/framework.dart' show DVCommandUsageError;

import '../docs/docs_server.dart';
import '../docs/docs_site.dart';
import 'dv_command_adapter.dart';

/// Builds the documentation site for [root] into [output]. Returns the exit
/// code: 0, 1 when [fatalWarnings] is set and the build found drift, 2 when
/// it could not build or write.
///
/// Separated from the command so it can be tested without a CommandRunner.
Future<int> runDocs(
  String root, {
  String output = 'build/docs',
  bool fatalWarnings = false,
  void Function(String line) out = print,
}) async {
  final DVDocsSite site;
  try {
    site = await dvDocsBuildInto(
      root,
      dvDocsOutputPath(root, output),
      out: out,
    );
  } on StateError catch (error) {
    out('dartvel docs: ${error.message}');
    return 2;
  }
  if (fatalWarnings && site.findings.isNotEmpty) {
    out(
      'dartvel docs: failing on ${site.findings.length} warning(s) '
      '(--fatal-warnings)',
    );
    return 1;
  }
  return 0;
}

/// `dartvel docs`: the project's own reference, rendered from the project
/// graph -- models, functions, routes, jobs and cron, policies, modules,
/// the diagnostics glossary and the decision records that name them.
@DVCommand(
  description: 'Build the documentation site from the project graph.',
  invocation: 'dartvel docs [--output build/docs] [--serve [--port 4180]] [--fatal-warnings]',
)
// ignore: unused_element -- read by the generator, never called here.
Future<void> _docs({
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
    dvRunDocsCommand(output: output, serve: serve, port: port, fatalWarnings: fatalWarnings);

/// `dartvel docs`, registered from the generated table.
class DocsCommand extends DVCommandAdapter {
  DocsCommand() : super(dvGeneratedCommand('docs'));
}

/// The body of `dartvel docs`, run in the working directory.
Future<void> dvRunDocsCommand({
  required String output,
  required bool serve,
  required String port,
  required bool fatalWarnings,
}) async {
  final String root = Directory.current.path;
  if (serve) {
    final int? portNumber = int.tryParse(port);
    if (portNumber == null || portNumber < 0 || portNumber > 65535) {
      throw DVCommandUsageError('--port must be a port number.',
          usage: 'dartvel docs [--output build/docs] [--serve [--port 4180]] [--fatal-warnings]');
    }
    final DVDocsServer server;
    try {
      server = await DVDocsServer.start(root: root, output: output, port: portNumber);
    } on StateError catch (error) {
      stderr.writeln('dartvel docs: ${error.message}');
      exitCode = 2;
      return;
    }
    await ProcessSignal.sigint.watch().first;
    await server.close();
    return;
  }
  exitCode = await runDocs(root, output: output, fatalWarnings: fatalWarnings);
}
