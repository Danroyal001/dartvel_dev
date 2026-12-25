/// `dartvel capture pwa-sync --web build/web`: run the generated worker's
/// outbox in a real browser and fail unless a POST made offline is queued
/// and replayed once the network is back.
library;

import 'dart:io';

import 'package:dartvel_core/dartvel.dart' show DVCommand;
import 'package:dartvel_core/framework.dart' show DVCommandUsageError;

import '../build/pwa_sync_verification.dart';
import '../utils/logger.dart';
import 'dv_command_adapter.dart';

@DVCommand(
  name: 'capture pwa-sync',
  description: 'Fail unless a POST made offline is queued by the worker and replayed once online, in a real browser.',
  invocation: 'dartvel capture pwa-sync --web build/web',
)
// ignore: unused_element -- read by the generator, never called here.
Future<void> _capturePwaSync({
  @DVCommand.option(help: 'The built web output, with its sw.js.') String web = 'build/web',
  @DVCommand.option(help: 'The browser to run. Defaults to DARTVEL_CHROME or a system Chrome.') String? chrome,
  @DVCommand.option(
    help: 'Exit 0 when no browser can be launched, instead of failing. For machines that never had one.',
  )
  bool allowSkip = false,
}) => dvCapturePwaSync(web: web, chrome: chrome, allowSkip: allowSkip);

/// `dartvel capture pwa-sync`, registered from the generated table.
class PwaSyncCaptureCommand extends DVCommandAdapter {
  PwaSyncCaptureCommand() : super(dvGeneratedCommand('capture pwa-sync'));
}

/// `dartvel capture pwa-sync`.
Future<void> dvCapturePwaSync({required String web, String? chrome, bool allowSkip = false}) async {
  // A Dartvel build writes its worker over Flutter's flutter_service_worker.js,
  // which index.html registers; a hand-made page may call it sw.js.
  if (!File('$web/flutter_service_worker.js').existsSync() && !File('$web/sw.js').existsSync()) {
    throw DVCommandUsageError('$web has no service worker; build the web target first.');
  }
  final DVPwaSyncResult result = await dvVerifyPwaSync(webRoot: web, chromePath: chrome);
  Logger.log('pwa-sync: ${result.summary}');
  if (result.skipped != null) {
    if (allowSkip) return;
    throw DVCommandUsageError('pwa-sync could not run: ${result.skipped}');
  }
  if (!result.ok) throw DVCommandUsageError('pwa-sync failed: ${result.summary}');
}
