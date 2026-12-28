/// The project the TUI shows, read from the same graph `dartvel inspect
/// --json` prints, and the CLI commands its actions run.
///
/// Nothing here rediscovers the project: the CLI's project graph is the one
/// answer every inspector gives, so the TUI asks the CLI rather than reading
/// lib/ itself and disagreeing with it.
library;

import 'dart:convert';
import 'dart:io';

/// A route and the page that answers it.
class const TuiRoute({required final String path, required final String page, required final String kind});

/// A data model and how many fields it has.
class const TuiModel({required final String name, required final int fields, required final int sensitive});

/// What `dartvel inspect --json` says about the project.
class const TuiGraph({
  required final List<TuiRoute> routes,
  required final List<TuiModel> models,
  required final List<String> platforms,
  required final int functions,
  required final int jobs,
}) {
  /// The graph from the JSON the CLI printed.
  factory TuiGraph.fromJsonText(String text) {
    final Object? decoded = jsonDecode(text);
    if (decoded is! Map<String, Object?>) {
      throw const FormatException('dartvel inspect --json did not print an object.');
    }
    List<Map<String, Object?>> objects(String key) => <Map<String, Object?>>[
          for (final Object? entry in (decoded[key] as List<Object?>?) ?? const <Object?>[])
            if (entry is Map<String, Object?>) entry,
        ];
    return TuiGraph(
      routes: <TuiRoute>[
        for (final Map<String, Object?> route in objects('routes'))
          TuiRoute(
            path: '${route['path']}',
            page: '${route['page']}',
            kind: '${route['kind'] ?? 'page'}',
          ),
      ],
      models: <TuiModel>[
        for (final Map<String, Object?> model in objects('models'))
          TuiModel(
            name: '${model['name']}',
            fields: ((model['fields'] as List<Object?>?) ?? const <Object?>[]).length,
            sensitive: <Object?>[
              for (final Object? field in (model['fields'] as List<Object?>?) ?? const <Object?>[])
                if (field is Map<String, Object?> && field['sensitive'] == true) field,
            ].length,
          ),
      ],
      platforms: <String>[for (final Object? platform in (decoded['platforms'] as List<Object?>?) ?? const <Object?>[]) '$platform'],
      functions: objects('functions').length,
      jobs: objects('jobs').length,
    );
  }
}

/// The project directory: what `dartvel` was run in. The CLI passes it as
/// `DARTVEL_PROJECT` (and `--project`); the working directory otherwise.
String tuiProjectDirectory() => Platform.environment['DARTVEL_PROJECT'] ?? Directory.current.path;

/// The CLI the actions run: the one that opened the TUI (`DARTVEL_CLI`), or
/// `dartvel` on PATH.
String tuiCliExecutable() => Platform.environment['DARTVEL_CLI'] ?? 'dartvel';

/// Reads the project graph through the CLI.
Future<TuiGraph> loadTuiGraph() async {
  final ProcessResult result = await Process.run(
    tuiCliExecutable(),
    const <String>['inspect', '--json'],
    workingDirectory: tuiProjectDirectory(),
  );
  if (result.exitCode != 0) {
    throw StateError('dartvel inspect --json exited ${result.exitCode}: ${result.stderr}');
  }
  return TuiGraph.fromJsonText(result.stdout as String);
}

/// The actions the dashboard offers, each one CLI command.
enum TuiAction {
  doctor('Doctor', <String>['doctor']),
  routes('Generate', <String>['routes']),
  buildWeb('Build web', <String>['build', 'web']),
  dev('Dev server', <String>['dev']);

  const TuiAction(this.label, this.arguments);

  /// The button's text, and its tooltip.
  final String label;

  /// What is passed to `dartvel`.
  final List<String> arguments;
}

/// Runs [action] in the project and hands each line it prints to [line].
/// Returns its exit status.
Future<int> runTuiAction(TuiAction action, void Function(String line) line) async {
  final Process process = await Process.start(
    tuiCliExecutable(),
    action.arguments,
    workingDirectory: tuiProjectDirectory(),
  );
  final Future<void> out = process.stdout.transform(utf8.decoder).transform(const LineSplitter()).forEach(line);
  final Future<void> err = process.stderr.transform(utf8.decoder).transform(const LineSplitter()).forEach(line);
  await Future.wait(<Future<void>>[out, err]);
  return process.exitCode;
}
