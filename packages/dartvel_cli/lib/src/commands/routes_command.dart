import 'package:dartvel_core/dartvel.dart' show DVCommand;

import '../build/render_backends.dart';
import '../generators/routes_generator.dart';
import '../utils/logger.dart';
import 'dv_command_adapter.dart';

/// `dartvel routes`: the one generator. A generation input: `dartvel routes`,
/// run over this package, lowers it into lib/dartvel_client/commands.g.dart.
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

/// `dartvel routes`, registered from the generated table.
class RoutesCommand extends DVCommandAdapter {
  RoutesCommand() : super(dvGeneratedCommand('routes'));
}
