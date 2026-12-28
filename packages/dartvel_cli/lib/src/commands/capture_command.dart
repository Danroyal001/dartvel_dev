import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:dartvel_core/dartvel.dart' show DVCommand;
import 'package:dartvel_core/framework.dart' show DVCommandUsageError;

import '../build/capture_verification.dart';
import '../utils/logger.dart';
import 'dv_command_adapter.dart';
import 'firefox_capture_command.dart';
import 'page_shots_capture_command.dart';
import 'pty_capture_command.dart';
import 'pwa_sync_capture_command.dart';
import 'studio_shots_capture_command.dart';

/// `dartvel capture verify` — proving a runtime-verification screenshot shows
/// the application.
///
/// The jobs used to end at `test -s capture.png`. Every capture tool in them
/// writes a full-size image whether or not the application drew, so a crash
/// before the first frame produced a blank screen that passed.
class CaptureCommand extends Command<void> {
  @override
  final String name = 'capture';

  @override
  final String description = 'Capture what a target rendered, and check that it rendered anything.';

  CaptureCommand() {
    addSubcommand(DVCommandAdapter(dvGeneratedCommand('capture verify')));
    addSubcommand(PtyCaptureCommand());
    addSubcommand(FirefoxCaptureCommand());
    addSubcommand(PwaSyncCaptureCommand());
    addSubcommand(PageShotsCaptureCommand());
    addSubcommand(StudioShotsCaptureCommand());
  }
}

@DVCommand(
  name: 'capture verify',
  description: 'Fail unless the capture is a PNG showing something rendered.',
  invocation: 'dartvel capture verify <file.png> [--min-width N]',
)
// ignore: unused_element -- read by the generator, never called here.
void _captureVerify(
  List<String> capture, {
  @DVCommand.option(help: 'Reject a capture narrower than this.') String minWidth = '1',
  @DVCommand.option(help: 'Reject a capture shorter than this.') String minHeight = '1',
  @DVCommand.option(help: 'Share of one colour above which the capture is called blank.') String maxDominant = '0.99',
  @DVCommand.option(aliases: <String>['expect-color'], help: 'An "r,g,b" the capture must contain.')
  String? expectColour,
  @DVCommand.option(help: 'What is being verified, for the failure message.') String label = 'the capture',
}) => dvCaptureVerify(
  capture,
  minWidth: minWidth,
  minHeight: minHeight,
  maxDominant: maxDominant,
  expectColour: expectColour,
  label: label,
);

/// `dartvel capture verify <file.png>`.
void dvCaptureVerify(
  List<String> rest, {
  required String minWidth,
  required String minHeight,
  required String maxDominant,
  String? expectColour,
  required String label,
}) {
  const String invocation = 'dartvel capture verify <file.png> [--min-width N]';
  if (rest.isEmpty) {
    throw DVCommandUsageError('Give the capture to verify.', usage: invocation);
  }
  final file = File(rest.first);
  if (!file.existsSync()) {
    Logger.error(
      '::error::$label produced no capture at ${rest.first}; '
      'the run step failed.',
    );
    exit(1);
  }

  List<int>? expected;
  final raw = expectColour;
  if (raw != null && raw.isNotEmpty) {
    final parts = raw.split(',').map((String p) => int.tryParse(p.trim()));
    if (parts.length != 3 || parts.any((int? p) => p == null)) {
      throw DVCommandUsageError('--expect-colour takes "r,g,b".', usage: invocation);
    }
    expected = parts.map((int? p) => p!).toList();
  }

  final verdict = verifyCapture(
    file.readAsBytesSync(),
    minWidth: int.parse(minWidth),
    minHeight: int.parse(minHeight),
    maxDominantFraction: double.parse(maxDominant),
    expectColour: expected,
  );

  Logger.log(
    '$label: ${verdict.width}x${verdict.height}, '
    '${verdict.distinctColours} colours, '
    'dominant ${(verdict.dominantFraction * 100).toStringAsFixed(2)}%',
  );

  if (!verdict.ok) {
    for (final reason in verdict.reasons) {
      Logger.error('::error::$label: $reason');
    }
    exit(1);
  }
  Logger.log('$label shows a rendered application.');
}
