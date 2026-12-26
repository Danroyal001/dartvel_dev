@DVCommand.group(name: 'updates', description: 'Manage Over-The-Air (OTA) updates.')
library;

import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:dartvel_core/dartvel.dart' show DVCommand, DVCommandLine;
import 'package:dartvel_core/framework.dart' show DVCommandUsageError;

import '../build/android_release_hardening.dart' show dvAndroidSigningEnvironmentFor;
import '../updates/self_hosted_updates.dart';
import '../utils/logger.dart';
import 'dv_command_adapter.dart';

class UpdatesCommand extends Command<void> {
  @override
  final String name = 'updates';

  @override
  final String description = 'Manage Over-The-Air (OTA) updates.';

  UpdatesCommand({DVUpdatesContext? context}) {
    addSubcommand(UpdatesReleaseCommand(context: context));
    addSubcommand(UpdatesPatchCommand(context: context));
    addSubcommand(UpdatesRollbackCommand(context: context));
    addSubcommand(UpdatesRolloutCommand(context: context));
    addSubcommand(UpdatesPushCommand(context: context));
  }
}

Map<String, Object> _contextPreset(DVUpdatesContext? context) =>
    <String, Object>{if (context != null) 'context': context};

/// `dartvel updates release`, registered from the generated table.
class UpdatesReleaseCommand extends DVCommandAdapter {
  UpdatesReleaseCommand({DVUpdatesContext? context})
      : super(dvGeneratedCommand('updates release'), presets: _contextPreset(context));
}

/// `dartvel updates patch`, registered from the generated table.
class UpdatesPatchCommand extends DVCommandAdapter {
  UpdatesPatchCommand({DVUpdatesContext? context})
      : super(dvGeneratedCommand('updates patch'), presets: _contextPreset(context));
}

/// `dartvel updates push`, an alias for patch, registered from the generated table.
class UpdatesPushCommand extends DVCommandAdapter {
  UpdatesPushCommand({DVUpdatesContext? context})
      : super(dvGeneratedCommand('updates push'), presets: _contextPreset(context));
}

/// `dartvel updates rollback`, registered from the generated table.
class UpdatesRollbackCommand extends DVCommandAdapter {
  UpdatesRollbackCommand({DVUpdatesContext? context})
      : super(dvGeneratedCommand('updates rollback'), presets: _contextPreset(context));
}

/// `dartvel updates rollout`, registered from the generated table.
class UpdatesRolloutCommand extends DVCommandAdapter {
  UpdatesRolloutCommand({DVUpdatesContext? context})
      : super(dvGeneratedCommand('updates rollout'), presets: _contextPreset(context));
}

@DVCommand(
  name: 'updates release',
  description: 'Create Shorebird releases for target platforms. Arguments after -- go '
      'to the build.',
  invocation: 'dartvel updates release [arguments]',
)
// ignore: unused_element -- read by the generator, never called here.
Future<void> _updatesRelease(
  List<String> build, {
  @DVCommand.option(
    abbr: 'p',
    allowed: <String>['android', 'ios'],
    help: 'Target platform. Repeat to run multiple platforms. With '
        '--patch-source, defaults to android.',
  )
  List<String> platform = const <String>['android', 'ios'],
  @DVCommand.option(help: 'Print Shorebird commands without executing them.') bool dryRun = false,
  @DVCommand.option(
    help: 'Publish into a patch source this project hosts instead of Shorebird\'s '
        'service: the URL shorebird.yaml\'s base_url names on the web-server '
        'binary (with DARTVEL_UPDATES_TOKEN set to the token it was started '
        'with), or a directory a patch source is served from. Builds with '
        'Shorebird\'s Flutter at this project\'s Flutter version; needs no '
        'Shorebird account. Android, and iOS on macOS.',
    valueHelp: 'url|dir',
  )
  String? patchSource,
  @DVCommand.option(
    help: 'With --patch-source: install Shorebird\'s Flutter and patch tool '
        'without prompting. Defaults to prompting when interactive, and to '
        'installing in CI.',
  )
  bool? autoInstall,
  @DVCommand.option(
    valueHelp: 'public.pem',
    help: 'With --patch-source: build this RSA public key (PEM) into the '
        'release. Its devices then boot only patches signed by the '
        'matching private key.',
  )
  String? publicKey,
  @DVCommand.option(fromHost: true) DVUpdatesContext? context,
  DVCommandLine? line,
}) =>
    DartvelUpdatesPlatforms(
      action: 'release',
      context: context,
      buildArguments: build,
      platforms: platform,
      platformGiven: line?.wasGiven('platform') ?? false,
      dryRun: dryRun,
      patchSource: patchSource,
      autoInstall: autoInstall,
      publicKey: publicKey,
    ).run();

@DVCommand(
  name: 'updates patch',
  description: 'Create Shorebird patches for target platforms. Arguments after -- go '
      'to the build.',
  invocation: 'dartvel updates patch [arguments]',
)
// ignore: unused_element -- read by the generator, never called here.
Future<void> _updatesPatch(
  List<String> build, {
  @DVCommand.option(
    abbr: 'p',
    allowed: <String>['android', 'ios'],
    help: 'Target platform. Repeat to run multiple platforms. With '
        '--patch-source, defaults to android.',
  )
  List<String> platform = const <String>['android', 'ios'],
  @DVCommand.option(help: 'Print Shorebird commands without executing them.') bool dryRun = false,
  @DVCommand.option(
    help: 'Publish into a patch source this project hosts instead of Shorebird\'s '
        'service: the URL shorebird.yaml\'s base_url names on the web-server '
        'binary (with DARTVEL_UPDATES_TOKEN set to the token it was started '
        'with), or a directory a patch source is served from. Builds with '
        'Shorebird\'s Flutter at this project\'s Flutter version; needs no '
        'Shorebird account. Android, and iOS on macOS.',
    valueHelp: 'url|dir',
  )
  String? patchSource,
  @DVCommand.option(
    help: 'With --patch-source: install Shorebird\'s Flutter and patch tool '
        'without prompting. Defaults to prompting when interactive, and to '
        'installing in CI.',
  )
  bool? autoInstall,
  @DVCommand.option(
    help: 'Existing release version to patch. With --patch-source, defaults '
        'to the pubspec version.',
  )
  String? releaseVersion,
  @DVCommand.option(help: 'With --patch-source: the channel the patch is published to.') String channel = 'stable',
  @DVCommand.option(
    valueHelp: 'private.pem',
    help: 'With --patch-source: sign the patch with this RSA private key '
        '(PEM), the pair of the --public-key its release was built with.',
  )
  String? privateKey,
  @DVCommand.option(
    valueHelp: 'percent',
    help: 'With --patch-source: the share of the release\'s devices the '
        'patch reaches at first. Raise it with `dartvel updates rollout`.',
  )
  String rollout = '100',
  @DVCommand.option(fromHost: true) DVUpdatesContext? context,
  DVCommandLine? line,
}) =>
    DartvelUpdatesPlatforms(
      action: 'patch',
      context: context,
      buildArguments: build,
      platforms: platform,
      platformGiven: line?.wasGiven('platform') ?? false,
      dryRun: dryRun,
      patchSource: patchSource,
      autoInstall: autoInstall,
      releaseVersion: releaseVersion,
      channel: channel,
      privateKey: privateKey,
      rollout: rollout,
    ).run();

@DVCommand(
  name: 'updates push',
  description: 'Alias for updates patch. Use updates patch in new scripts.',
  invocation: 'dartvel updates push [arguments]',
)
// ignore: unused_element -- read by the generator, never called here.
Future<void> _updatesPush(
  List<String> build, {
  @DVCommand.option(
    abbr: 'p',
    allowed: <String>['android', 'ios'],
    help: 'Target platform. Repeat to run multiple platforms. With '
        '--patch-source, defaults to android.',
  )
  List<String> platform = const <String>['android', 'ios'],
  @DVCommand.option(help: 'Print Shorebird commands without executing them.') bool dryRun = false,
  @DVCommand.option(
    help: 'Publish into a patch source this project hosts instead of Shorebird\'s '
        'service: the URL shorebird.yaml\'s base_url names on the web-server '
        'binary (with DARTVEL_UPDATES_TOKEN set to the token it was started '
        'with), or a directory a patch source is served from. Builds with '
        'Shorebird\'s Flutter at this project\'s Flutter version; needs no '
        'Shorebird account. Android, and iOS on macOS.',
    valueHelp: 'url|dir',
  )
  String? patchSource,
  @DVCommand.option(
    help: 'With --patch-source: install Shorebird\'s Flutter and patch tool '
        'without prompting. Defaults to prompting when interactive, and to '
        'installing in CI.',
  )
  bool? autoInstall,
  @DVCommand.option(
    help: 'Existing release version to patch. With --patch-source, defaults '
        'to the pubspec version.',
  )
  String? releaseVersion,
  @DVCommand.option(help: 'With --patch-source: the channel the patch is published to.') String channel = 'stable',
  @DVCommand.option(
    valueHelp: 'private.pem',
    help: 'With --patch-source: sign the patch with this RSA private key '
        '(PEM), the pair of the --public-key its release was built with.',
  )
  String? privateKey,
  @DVCommand.option(
    valueHelp: 'percent',
    help: 'With --patch-source: the share of the release\'s devices the '
        'patch reaches at first. Raise it with `dartvel updates rollout`.',
  )
  String rollout = '100',
  @DVCommand.option(fromHost: true) DVUpdatesContext? context,
  DVCommandLine? line,
}) =>
    DartvelUpdatesPlatforms(
      action: 'patch',
      context: context,
      buildArguments: build,
      platforms: platform,
      platformGiven: line?.wasGiven('platform') ?? false,
      dryRun: dryRun,
      patchSource: patchSource,
      autoInstall: autoInstall,
      releaseVersion: releaseVersion,
      channel: channel,
      privateKey: privateKey,
      rollout: rollout,
    ).run();

@DVCommand(name: 'updates rollback', description: 'Roll back a Shorebird patch track.')
// ignore: unused_element -- read by the generator, never called here.
Future<void> _updatesRollback({
  @DVCommand.option(help: 'Release version containing the patch.') required String releaseVersion,
  @DVCommand.option(help: 'Patch number to move to the selected track.') required String patchNumber,
  @DVCommand.option(help: 'Target Shorebird track.') String track = 'stable',
  @DVCommand.option(
    allowed: <String>['android', 'ios'],
    help: 'With --patch-source: the platform whose patch is rolled back.',
  )
  String platform = 'android',
  @DVCommand.option(help: 'Print the Shorebird command without executing it.') bool dryRun = false,
  @DVCommand.option(
    help: 'Publish into a patch source this project hosts instead of Shorebird\'s '
        'service: the URL shorebird.yaml\'s base_url names on the web-server '
        'binary (with DARTVEL_UPDATES_TOKEN set to the token it was started '
        'with), or a directory a patch source is served from. Builds with '
        'Shorebird\'s Flutter at this project\'s Flutter version; needs no '
        'Shorebird account. Android, and iOS on macOS.',
    valueHelp: 'url|dir',
  )
  String? patchSource,
  @DVCommand.option(
    help: 'With --patch-source: install Shorebird\'s Flutter and patch tool '
        'without prompting. Defaults to prompting when interactive, and to '
        'installing in CI.',
  )
  bool? autoInstall,
  @DVCommand.option(fromHost: true) DVUpdatesContext? context,
}) =>
    dvUpdatesRollback(
      context: context,
      releaseVersion: releaseVersion,
      patchNumber: patchNumber,
      track: track,
      platform: platform,
      dryRun: dryRun,
      patchSource: patchSource,
      autoInstall: autoInstall,
    );

@DVCommand(name: 'updates rollout', description: 'Set the share of a release\'s devices a self-hosted patch reaches.')
// ignore: unused_element -- read by the generator, never called here.
Future<void> _updatesRollout({
  @DVCommand.option(help: 'Release version containing the patch.') required String releaseVersion,
  @DVCommand.option(help: 'The patch whose rollout changes.') required String patchNumber,
  @DVCommand.option(
    help: 'The share of devices, 0 to 100. A device reached stays reached '
        'as the share grows.',
  )
  required String percent,
  @DVCommand.option(allowed: <String>['android', 'ios']) String platform = 'android',
  @DVCommand.option(
    help: 'The patch source the patch was published to: its URL (with '
        'DARTVEL_UPDATES_TOKEN set) or directory.',
    valueHelp: 'url|dir',
  )
  required String patchSource,
  @DVCommand.option(fromHost: true) DVUpdatesContext? context,
}) =>
    dvUpdatesRollout(
      context: context,
      releaseVersion: releaseVersion,
      patchNumber: patchNumber,
      percent: percent,
      platform: platform,
      patchSource: patchSource,
    );

/// `dartvel updates release | patch | push`: Shorebird (or a self-hosted
/// patch source) for each platform.
class DartvelUpdatesPlatforms {
  DartvelUpdatesPlatforms({
    required this.action,
    this.context,
    this.buildArguments = const <String>[],
    required this.platforms,
    this.platformGiven = false,
    this.dryRun = false,
    this.patchSource,
    this.autoInstall,
    this.publicKey,
    this.releaseVersion,
    this.channel = 'stable',
    this.privateKey,
    this.rollout = '100',
  });

  /// `release` or `patch`.
  final String action;
  final DVUpdatesContext? context;
  final List<String> buildArguments;
  final List<String> platforms;

  /// Whether `--platform` was on the line: with --patch-source the default
  /// is android alone.
  final bool platformGiven;
  final bool dryRun;
  final String? patchSource;
  final bool? autoInstall;
  final String? publicKey;
  final String? releaseVersion;
  final String channel;
  final String? privateKey;
  final String rollout;

  List<String> _argsForPlatform(String platform) {
    final List<String> args = <String>[action, platform];
    final String? version = releaseVersion;
    if (action == 'patch' && version != null && version.trim().isNotEmpty) {
      args.addAll(<String>['--release-version', version.trim()]);
    }
    return args;
  }

  Future<void> _runSelfHosted(DVSelfHostedUpdates updates, String platform, DVPatchSourceLocation source) {
    if (action == 'release') {
      return updates.release(
        platform: platform,
        source: source,
        buildArguments: buildArguments,
        publicKeyPath: publicKey,
      );
    }
    final String? version = releaseVersion?.trim();
    return updates.patch(
      platform: platform,
      source: source,
      releaseVersion: version == null || version.isEmpty ? null : version,
      channel: channel.trim(),
      buildArguments: buildArguments,
      privateKeyPath: privateKey,
      rolloutPercent: int.tryParse(rollout) ?? -1,
    );
  }

  Future<void> run() async {
    final String? patchSource = this.patchSource;
    final List<String> platforms =
        patchSource != null && !platformGiven ? const <String>['android'] : this.platforms;
    if (platforms.isEmpty) {
      throw DVCommandUsageError('At least one --platform is required.', withDescription: true);
    }
    if (patchSource != null) {
      final DVSelfHostedUpdates updates = DVSelfHostedUpdates(
        context ?? DVUpdatesContext(),
        autoInstall: autoInstall,
      );
      for (final String platform in platforms) {
        if (!await _selfHosted(
          () => _runSelfHosted(updates, platform, DVPatchSourceLocation.parse(patchSource)),
        )) {
          return;
        }
      }
      return;
    }
    for (final platform in platforms) {
      await _runShorebird(_argsForPlatform(platform), dryRun: dryRun);
    }
  }
}

/// `dartvel updates rollback`.
Future<void> dvUpdatesRollback({
  DVUpdatesContext? context,
  required String releaseVersion,
  required String patchNumber,
  required String track,
  required String platform,
  bool dryRun = false,
  String? patchSource,
  bool? autoInstall,
}) async {
  final String version = releaseVersion.trim();
  final String patch = patchNumber.trim();
  final String trackName = track.trim();
  if (version.isEmpty || patch.isEmpty || trackName.isEmpty) {
    throw DVCommandUsageError('release-version, patch-number, and track must be non-empty.', withDescription: true);
  }
  if (patchSource != null) {
    final int? number = int.tryParse(patch);
    if (number == null || number < 1) {
      throw DVCommandUsageError('patch-number must be a positive integer.', withDescription: true);
    }
    await _selfHosted(
      () => DVSelfHostedUpdates(context ?? DVUpdatesContext(), autoInstall: autoInstall).rollback(
        platform: platform,
        source: DVPatchSourceLocation.parse(patchSource),
        releaseVersion: version,
        number: number,
      ),
    );
    return;
  }
  final args = <String>[
    'patches',
    'set-track',
    '--release-version',
    version,
    '--patch-number',
    patch,
    '--track',
    trackName,
  ];
  await _runShorebird(args, dryRun: dryRun);
}

/// `dartvel updates rollout`.
Future<void> dvUpdatesRollout({
  DVUpdatesContext? context,
  required String releaseVersion,
  required String patchNumber,
  required String percent,
  required String platform,
  required String patchSource,
}) async {
  final int? number = int.tryParse(patchNumber.trim());
  final int? share = int.tryParse(percent.trim());
  if (number == null || number < 1) {
    throw DVCommandUsageError('patch-number must be a positive integer.', withDescription: true);
  }
  if (share == null || share < 0 || share > 100) {
    throw DVCommandUsageError('percent must be 0 to 100.', withDescription: true);
  }
  await _selfHosted(
    () => DVSelfHostedUpdates(context ?? DVUpdatesContext()).rollout(
      platform: platform,
      source: DVPatchSourceLocation.parse(patchSource),
      releaseVersion: releaseVersion.trim(),
      number: number,
      percent: share,
    ),
  );
}

/// Runs a self-hosted step, reporting a refusal and setting the exit code.
Future<bool> _selfHosted(Future<Object?> Function() step) async {
  try {
    await step();
    return true;
  } on DVSelfHostedUpdateError catch (error) {
    Logger.error(error.message);
    exitCode = 1;
    return false;
  }
}

Future<void> _runShorebird(List<String> args, {required bool dryRun}) async {
  if (dryRun) {
    stdout.writeln('shorebird ${args.join(' ')}');
    return;
  }
  final check = await Process.run('shorebird', <String>['--version']);
  if (check.exitCode != 0) {
    Logger.error(
      'Shorebird CLI not found. Install it first: https://shorebird.dev',
    );
    exitCode = 1;
    return;
  }
  Logger.log('Running shorebird ${args.join(' ')}');
  // shorebird release/patch android runs the generated project's release
  // Gradle build, which signs with the key dartvel build resolves.
  final process = await Process.start('shorebird', args,
      environment: args.contains('android')
          ? <String, String>{
              ...Platform.environment,
              ...dvAndroidSigningEnvironmentFor(
                  Directory.current.path, Platform.environment),
            }
          : null);
  await stdout.addStream(process.stdout);
  await stderr.addStream(process.stderr);
  final code = await process.exitCode;
  if (code != 0) {
    Logger.error('shorebird ${args.join(' ')} failed with exit code $code.');
    exitCode = code;
  }
}
