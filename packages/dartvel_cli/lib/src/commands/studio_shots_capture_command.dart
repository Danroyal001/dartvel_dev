import 'dart:io';

import 'package:dartvel_core/dartvel.dart' show DVCommand;
import 'package:dartvel_core/framework.dart' show DVCommandUsageError;

import '../build/page_shots.dart' show DVShotSize, dvParseShotSizes;
import '../build/studio_shots.dart';
import '../utils/logger.dart';
import 'dv_command_adapter.dart';

/// `dartvel capture studio` — a picture of every section of a running Studio.
///
/// The site showed five Studio screenshots and Studio has a dozen sections,
/// so somebody deciding whether to use it could see the page builder and had
/// to take the rest on trust. Captured by hand, they also went stale twice; a
/// command means a section added today is photographed today.
@DVCommand(
  name: 'capture studio',
  description:
      "Photograph every section of a running Studio, and fail on one that "
      'renders nothing.',
  invocation: 'dartvel capture studio --url http://127.0.0.1:8080/__studio/',
)
// ignore: unused_element -- read by the generator, never called here.
Future<void> _captureStudio({
  @DVCommand.option(help: 'Where the running Studio is.') String url = 'http://127.0.0.1:8080/__studio/',
  @DVCommand.option(help: 'Where the screenshots are written.') String out = 'build/studio-shots',
  @DVCommand.option(
    help:
        'The rail labels to photograph, comma separated. One that is '
        'not on this rail is skipped.',
  )
  String sections =
      'Pages,Data,Site map,Frontend,Backend,Modules,Tasks,'
      'Queue,Cache,Team,Flags,Operations',
  @DVCommand.option(help: 'The viewport, as WIDTHxHEIGHT.') String size = '1440x900',
  @DVCommand.option(
    help:
        'The sign-in endpoint, e.g. http://127.0.0.1:8080/api/auth/'
        'sign-in. Studio answers somebody who may not open it exactly '
        'as it answers a route that does not exist, so without this a '
        'capture photographs a 404.',
  )
  String? signIn,
  @DVCommand.option(help: 'The account to sign in as.') String? email,
  @DVCommand.option(help: 'Its password.') String? password,
  @DVCommand.option(
    help:
        'One thing to click inside a section once it is up, as '
        'SECTION=ITEM pairs. A builder photographed with nothing open '
        'is a true picture of an empty panel and says nothing about '
        'what the builder does.',
  )
  String open = 'Frontend=orderAhead,Backend=placeOrder',
  @DVCommand.option(
    help:
        'The browser to run. Defaults to DARTVEL_CHROME or a system '
        'Chrome.',
  )
  String? chrome,
  @DVCommand.option(help: 'Exit 0 when no browser can be launched, instead of failing.') bool allowSkip = false,
}) => dvRunCaptureStudio(
  url: url,
  out: out,
  sectionsOption: sections,
  sizeOption: size,
  signIn: signIn,
  email: email,
  password: password,
  openOption: open,
  chrome: chrome,
  allowSkip: allowSkip,
);

/// `dartvel capture studio`, registered from the generated table.
class StudioShotsCaptureCommand extends DVCommandAdapter {
  StudioShotsCaptureCommand() : super(dvGeneratedCommand('capture studio'));
}

/// `dartvel capture studio`.
Future<void> dvRunCaptureStudio({
  required String url,
  required String out,
  required String sectionsOption,
  required String sizeOption,
  String? signIn,
  String? email,
  String? password,
  required String openOption,
  String? chrome,
  bool allowSkip = false,
}) async {
  final List<DVShotSize> sizes;
  try {
    sizes = dvParseShotSizes(sizeOption);
  } on FormatException catch (error) {
    throw DVCommandUsageError('--size: ${error.message} (got ${error.source})');
  }
  if (sizes.length != 1) throw DVCommandUsageError('--size takes one viewport.');

  if ((email == null) != (password == null)) {
    throw DVCommandUsageError('--email and --password go together.');
  }
  if (email != null && signIn == null) {
    throw DVCommandUsageError('--email needs --sign-in, which is where to post it.');
  }

  final DVStudioShotsResult result = await dvCaptureStudio(
    studio: Uri.parse(url),
    outDir: out,
    sections: <String>[
      for (final String label in (sectionsOption).split(','))
        if (label.trim().isNotEmpty) label.trim(),
    ],
    signIn: signIn == null ? null : Uri.parse(signIn),
    email: email,
    password: password,
    open: <String, String>{
      for (final String pair in (openOption).split(','))
        if (pair.contains('=')) pair.split('=').first.trim(): pair.split('=').last.trim(),
    },
    size: sizes.single,
    chromePath: chrome,
  );

  if (result.skipped != null) {
    if (allowSkip) {
      Logger.log('studio: skipped, ${result.skipped}');
      return;
    }
    throw DVCommandUsageError('studio could not run: ${result.skipped}');
  }
  for (final DVStudioShot shot in result.shots) {
    Logger.log(
      '   ${shot.ok ? '✓' : '✗'} ${shot.label} -> ${shot.file} '
      '(${shot.textLength} characters)',
    );
  }
  if (!result.ok) {
    final String blank = result.failures.map((DVStudioShot shot) => shot.label).join(', ');
    stderr.writeln(
      result.shots.isEmpty
          ? 'studio: photographed no section at all'
          : 'studio: these sections rendered nothing: $blank',
    );
    exitCode = 1;
    return;
  }
  Logger.log('studio: ${result.shots.length} section(s) photographed.');
}
