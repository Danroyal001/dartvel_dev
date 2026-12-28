// The TUI reads the project from the graph `dartvel inspect --json` prints.
import 'package:dartvel_tui/project/project.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('reads routes, data models with their sensitive fields, targets, functions and jobs', () {
    final TuiGraph graph = TuiGraph.fromJsonText('''
{
  "graphVersion": 1,
  "routes": [{"path": "/", "page": "IndexPage", "source": "lib/pages/index.dart", "kind": "page"}],
  "models": [{"name": "User", "source": "lib/models/user.dart", "fields": [
    {"name": "id", "type": "String"}, {"name": "ssn", "type": "String", "sensitive": true}]}],
  "functions": [{"name": "health"}],
  "jobs": [],
  "modules": [],
  "platforms": ["web", "linux"]
}
''');
    expect(graph.routes.single.path, '/');
    expect(graph.routes.single.page, 'IndexPage');
    expect(graph.models.single.name, 'User');
    expect(graph.models.single.fields, 2);
    expect(graph.models.single.sensitive, 1);
    expect(graph.platforms, <String>['web', 'linux']);
    expect(graph.functions, 1);
    expect(graph.jobs, 0);
  });

  test('refuses output that is not the graph', () {
    expect(() => TuiGraph.fromJsonText('[]'), throwsFormatException);
  });

  test('every action is one CLI command', () {
    expect(TuiAction.doctor.arguments, <String>['doctor']);
    expect(TuiAction.buildWeb.arguments, <String>['build', 'web']);
  });
}
