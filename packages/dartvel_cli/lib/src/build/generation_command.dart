/// How `dartvel build` starts the generator (`dartvel routes`) in its own
/// process.
///
/// `dart run dartvel_cli:dartvel routes` picks the project's own dartvel_cli,
/// which is why the build runs it that way, but pub first checks the
/// resolution and runs the build hooks again: seven of the fourteen seconds
/// generation took on dartvel.dev, every build, already done by the
/// `dart run` that started the build. When the build is that same
/// executable, the project's own pub snapshot, generation runs the snapshot
/// straight away: the same code, so the same files.
library;

import 'dart:io';

import 'package:path/path.dart' as p;

/// The command that runs `dartvel` with [arguments] in [projectRoot]: the
/// running [script] when it is [projectRoot]'s own `dart run` snapshot of
/// dartvel_cli (and still there), `dart run dartvel_cli:dartvel` otherwise.
(String, List<String>) dvGenerationCommand({
  required String projectRoot,
  required Uri script,
  required List<String> arguments,
}) {
  if (script.scheme == 'file') {
    final String path = p.normalize(p.absolute(script.toFilePath()));
    final String snapshots = p.normalize(p.absolute(p.join(projectRoot, '.dart_tool', 'pub', 'bin', 'dartvel_cli')));
    if (p.dirname(path) == snapshots && path.endsWith('.snapshot') && File(path).existsSync()) {
      return ('dart', <String>[path, ...arguments]);
    }
  }
  return ('dart', <String>['run', 'dartvel_cli:dartvel', ...arguments]);
}
