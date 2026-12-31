// tool/publish.sh generates a module's client before the dry run, because a
// module ships it (its .pubignore keeps lib/dartvel_client/ in the archive).
//
// The silent failure worth a test: the loop picking packages by ".pubignore
// exists" alone. dartvel_core has had a .pubignore since 0.6.0 for a test key,
// is no module, and cannot run dartvel_cli, so the 3.50.14 dry run stopped at
// "dartvel_core: its client could not be generated" before anything was
// published.
import 'dart:io';

import 'package:test/test.dart';

File _publishScript() {
  Directory dir = Directory.current;
  for (int depth = 0; depth < 6; depth += 1) {
    final File script = File('${dir.path}/tool/publish.sh');
    if (script.existsSync()) return script;
    final Directory parent = dir.parent;
    if (parent.path == dir.path) break;
    dir = parent;
  }
  throw StateError('tool/publish.sh not found above ${Directory.current.path}');
}

void main() {
  test('only a module under modules/ has its client generated before the dry run', () {
    final List<String> lines = _publishScript().readAsLinesSync();
    final int generate = lines.indexWhere((String line) => line.contains('dartvel_cli:dartvel routes'));
    expect(generate, isNot(-1), reason: 'publish.sh no longer generates module clients');
    final String guard = lines
        .sublist(0, generate)
        .lastWhere((String line) => line.trimLeft().startsWith('if '));
    expect(guard, contains('.pubignore'));
    expect(guard, contains('modules/'),
        reason: 'a package with a .pubignore that is not a module (dartvel_core) '
            'would be asked to run dartvel_cli: $guard');
  });
}
