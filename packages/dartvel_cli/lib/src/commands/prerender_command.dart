import 'package:args/command_runner.dart';
import 'package:dartvel_core/dartvel.dart' show DVCommand;

import '../utils/logger.dart';
import 'dv_command_adapter.dart';

/// `dartvel prerender` -- the build's own capture, by its old name.
///
/// Capturing each route's document in Chrome, and writing sitemap.xml and
/// robots.txt from the project's declarations, are steps of `dartvel build
/// web`. This command used to be a second pipeline: its own server, an older
/// semantics walker that lost headings inside landmarks and captured guarded
/// routes, written over the build's capture files, and its own sitemap and
/// robots naming `http://localhost:8080` unless told otherwise. It now runs
/// the build and writes nothing of its own.
@DVCommand(
  description: 'Capture every route for crawlers and no-script readers '
      '(the same capture `dartvel build web` runs).',
)
// ignore: unused_element -- read by the generator, never called here.
Future<void> _prerender({
  // Kept so a script that passes them still runs; none is used.
  @DVCommand.option(abbr: 'p', hidden: true) String? port,
  @DVCommand.option(abbr: 'o', hidden: true) String? output,
  @DVCommand.option(hidden: true) String? baseUrl,
  // The runner the command is registered in, which runs the build.
  @DVCommand.option(fromHost: true) CommandRunner<void>? runner,
}) async {
  for (final (String old, String? given) in <(String, String?)>[
    ('port', port),
    ('output', output),
    ('base-url', baseUrl),
  ]) {
    if (given != null) {
      Logger.log('   --$old is not used: the capture is the build\'s, and the '
          'sitemap and robots.txt take the site URL from dartvel.seo.siteUrl.');
    }
  }
  Logger.log('🕷️  Prerendering is part of `dartvel build web`; running it.');
  await runner!.run(<String>['build', 'web']);
}

/// `dartvel prerender`, registered from the generated table. The runner it
/// is registered in is handed to the command, which runs `build web` there.
class PrerenderCommand extends DVCommandAdapter {
  PrerenderCommand() : super(dvGeneratedCommand('prerender'));

  @override
  Map<String, Object> get presets => <String, Object>{if (runner != null) 'runner': runner!};
}
