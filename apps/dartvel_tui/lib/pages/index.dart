import 'package:flutter/material.dart';

import '../dartvel_client/dartvel_client.dart';
import '../components/dashboard.dart';
import '../project/project.dart';

/// The dashboard: the project's routes, data models and build targets, and
/// the CLI commands it runs, with their output underneath.
@DVPage(title: 'Dartvel')
@pragma('vm:entry-point')
Widget _dashboardPage(BuildContext context) => (() {
  final DVSignal<List<String>> output = context.signal(<String>[]);
  final DVSignal<String> running = context.signal('');

  Future<void> run(TuiAction action) async {
    if (running.value.isNotEmpty) return;
    running.value = action.label;
    output.value = <String>['\$ dartvel ${action.arguments.join(' ')}'];
    final int status = await runTuiAction(action, (String line) {
      // The last screenful: a terminal is small, and a dev server talks.
      final List<String> lines = <String>[...output.value, line];
      output.value = lines.length > 200 ? lines.sublist(lines.length - 200) : lines;
    });
    output.value = <String>[...output.value, 'exit $status'];
    running.value = '';
  }

  return DVBox.list([
    DVText('Dartvel  ${tuiProjectDirectory()}').modifier(titleText),
    FutureBuilder<TuiGraph>(
      future: tuiGraph,
      builder: (BuildContext context, AsyncSnapshot<TuiGraph> snapshot) {
        if (snapshot.hasError) return DVText('Could not read the project: ${snapshot.error}');
        final TuiGraph? graph = snapshot.data;
        if (graph == null) return const DVText('Reading the project...');
        return DVBox.row([
          Expanded(
            child: section('Routes (${graph.routes.length})', <String>[
              for (final TuiRoute route in graph.routes) '${route.path}  ${route.page}',
            ]),
          ),
          Expanded(
            child: section('Data models (${graph.models.length})', <String>[
              for (final TuiModel model in graph.models)
                '${model.name}  ${model.fields} fields${model.sensitive > 0 ? ', ${model.sensitive} sensitive' : ''}',
            ]),
          ),
          Expanded(
            child: section('Targets (${graph.platforms.length})', <String>[
              ...graph.platforms,
              '',
              '${graph.functions} backend functions',
              '${graph.jobs} jobs',
            ]),
          ),
        ], spacing: 2);
      },
    ),
    DVBox.wrapLine([
      for (final TuiAction action in TuiAction.values)
        DVText(running.value == action.label ? '[ ${action.label}... ]' : '[ ${action.label} ]')
            .modifier(const DVModifier().padding(4).tooltip(action.label).onPressed(() => run(action))),
    ], spacing: 2),
    DVBox.list([
      for (final String line in output.value) DVText(line),
    ]).modifier(const DVModifier().padding(4).backgroundColor(const Color(0xFF111827)).color(const Color(0xFFE5E7EB))),
  ]).modifier(const DVModifier().padding(4));
})();

