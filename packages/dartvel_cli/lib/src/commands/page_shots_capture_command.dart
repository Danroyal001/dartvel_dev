/// `dartvel capture pages --web build/web`: photograph every page in the
/// build's sitemap at each size, and fail on a page that showed no text.
library;

import 'dart:io';

import 'package:dartvel_core/dartvel.dart' show DVCommand;
import 'package:dartvel_core/framework.dart' show DVCommandUsageError;
import 'package:path/path.dart' as p;

import '../build/page_shots.dart';
import '../utils/logger.dart';
import 'dv_command_adapter.dart';

@DVCommand(
  name: 'capture pages',
  description: 'Photograph every page in a web build\'s sitemap at each size, in a real browser, and fail on a page that shows no text.',
  invocation: 'dartvel capture pages --web build/web --out build/shots',
)
// ignore: unused_element -- read by the generator, never called here.
Future<void> _capturePages({
  @DVCommand.option(help: 'The built web output, with its sitemap.xml.') String web = 'build/web',
  @DVCommand.option(help: 'Where the screenshots are written.') String out = 'build/shots',
  @DVCommand.option(help: 'Viewports as WIDTHxHEIGHT, comma separated.') String sizes = '1440x900,390x844',
  @DVCommand.option(help: 'Paths to photograph, comma separated. Defaults to every page in sitemap.xml.')
  String? routes,
  @DVCommand.option(help: 'The browser to run. Defaults to DARTVEL_CHROME or a system Chrome.') String? chrome,
  @DVCommand.option(help: 'Exit 0 when no browser can be launched, instead of failing.') bool allowSkip = false,
}) =>
    dvRunCapturePages(web: web, out: out, sizesOption: sizes, routesOption: routes, chrome: chrome, allowSkip: allowSkip);

/// `dartvel capture pages`, registered from the generated table.
class PageShotsCaptureCommand extends DVCommandAdapter {
  PageShotsCaptureCommand() : super(dvGeneratedCommand('capture pages'));
}

/// `dartvel capture pages`.
Future<void> dvRunCapturePages({
  required String web,
  required String out,
  required String sizesOption,
  String? routesOption,
  String? chrome,
  bool allowSkip = false,
}) async {
  if (!File(p.join(web, 'index.html')).existsSync()) {
    throw DVCommandUsageError('$web has no index.html; build the web target first.');
  }
  final List<DVShotSize> sizes;
  try {
    sizes = dvParseShotSizes(sizesOption);
  } on FormatException catch (error) {
    throw DVCommandUsageError('--sizes: ${error.message} (got ${error.source})');
  }
  final String? listed = routesOption;
  final File sitemap = File(p.join(web, 'sitemap.xml'));
  final List<String> routes = listed != null
      ? <String>[
          for (final String route in listed.split(','))
            if (route.trim().isNotEmpty) route.trim(),
        ]
      : dvSitemapRoutes(sitemap.existsSync() ? sitemap.readAsStringSync() : '');

  final DVPageShotsResult result = await dvCapturePages(
    webRoot: web,
    outDir: out,
    routes: routes,
    sizes: sizes,
    chromePath: chrome,
  );
  if (result.skipped != null) {
    if (allowSkip) {
      Logger.log('pages: skipped, ${result.skipped}');
      return;
    }
    throw DVCommandUsageError('pages could not run: ${result.skipped}');
  }
  for (final DVPageShot shot in result.shots) {
    Logger.log(
      '${shot.ok ? 'ok  ' : 'FAIL'} ${shot.size} ${shot.route} '
      '(${shot.textLength} characters) ${shot.file}',
    );
  }
  Logger.log(
    'pages: ${result.shots.length} screenshots of ${routes.length} '
    'routes at ${sizes.length} sizes, ${result.failures.length} showed no text',
  );
  if (result.failures.isNotEmpty) {
    throw DVCommandUsageError(
      '${result.failures.length} page(s) showed no text: '
      '${result.failures.map((DVPageShot s) => '${s.route} at ${s.size}').join(', ')}',
      withDescription: true,
    );
  }
}
