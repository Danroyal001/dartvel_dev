import 'package:dartvel_core/dartvel.dart' show DVCommand;

import '../build/render_backends.dart';
import '../generators/routes_generator.dart';
import '../utils/logger.dart';

/// `dartvel routes`: the generator. A generation input itself -- the command
/// that writes lib/dartvel_client/commands.g.dart is declared in it, which
/// is the bootstrap (tool/bootstrap_commands.dart is the way back when the
/// table is missing).
@DVCommand(description: 'Generate routes and client artifacts.')
// ignore: unused_element -- read by the generator, never called here.
Future<void> _routes({
  @DVCommand.option(
    help: 'The rendering backends this build links (gui, terminal, or '
        'both). `dartvel build` passes what it resolved from the -cli/-tui '
        'suffix and dartvel.terminal; run by hand it defaults to gui.',
  )
  String? render,
}) async {
  await generate(renderBackends: parseRenderBackends(render));
  Logger.log('Generated routes and client artifacts.');
}
