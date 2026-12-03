import 'dart:io';

import 'package:args/args.dart';
import 'package:args/command_runner.dart';

import '../build/android_release_hardening.dart' show dvAndroidSigningEnvironmentFor;
import '../updates/cloud_updates.dart';
import '../updates/self_hosted_updates.dart';
import '../utils/logger.dart';

const String _patchSourceHelp =
    'Publish into a patch source this project hosts instead of Shorebird\'s '
    'service: the URL shorebird.yaml\'s base_url names on the web-server '
    'binary (with DARTVEL_UPDATES_TOKEN set to the token it was started '
    'with), or a directory a patch source is served from. Builds with '
    'Shorebird\'s Flutter at this project\'s Flutter version; needs no '
    'Shorebird account. Android, and iOS on macOS.';

void _addSelfHostedOptions(ArgParser parser) {
  parser
    ..addFlag(
      'cloud',
      negatable: false,
      help:
          'Publish to Dartvel Cloud instead (DARTVEL_CLOUD_TOKEN): Cloud names the '
          'patch source, the release\'s shorebird.yaml is pointed at it, and '
          'only signed patches are taken (--public-key, --private-key).',
    )
    ..addOption('patch-source', help: _patchSourceHelp, valueHelp: 'url|dir')
    ..addFlag(
      'auto-install',
      defaultsTo: null,
      help:
          'With --patch-source: install Shorebird\'s Flutter and patch tool '
          'without prompting. Defaults to prompting when interactive, and to '
          'installing in CI.',
    );
}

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
    addSubcommand(UpdatesPagesCommand(context: context));
    addSubcommand(UpdatesPagesKeyCommand());
  }
}

class UpdatesReleaseCommand extends _ShorebirdPlatformsCommand {
  @override
  final String name = 'release';

  @override
  final String description =
      'Create Shorebird releases for target platforms. Arguments after -- go '
      'to the build.';

  UpdatesReleaseCommand({super.context}) : super(action: 'release') {
    argParser.addOption(
      'public-key',
      valueHelp: 'public.pem',
      help:
          'With --patch-source: build this RSA public key (PEM) into the '
          'release. Its devices then boot only patches signed by the '
          'matching private key.',
    );
  }

  @override
  Future<void> runSelfHosted(
    DVSelfHostedUpdates updates,
    String platform,
    DVPatchSourceLocation source,
  ) => updates.release(
    platform: platform,
    source: source,
    buildArguments: argResults?.rest ?? const <String>[],
    publicKeyPath: argResults?['public-key'] as String?,
  );
}

class UpdatesPatchCommand extends _ShorebirdPlatformsCommand {
  @override
  String get name => 'patch';

  @override
  String get description =>
      'Create Shorebird patches for target platforms. Arguments after -- go '
      'to the build.';

  UpdatesPatchCommand({super.context}) : super(action: 'patch') {
    argParser
      ..addOption(
        'release-version',
        help:
            'Existing release version to patch. With --patch-source, defaults '
            'to the pubspec version.',
      )
      ..addOption(
        'channel',
        defaultsTo: 'stable',
        help: 'With --patch-source: the channel the patch is published to.',
      )
      ..addOption(
        'private-key',
        valueHelp: 'private.pem',
        help:
            'With --patch-source: sign the patch with this RSA private key '
            '(PEM), the pair of the --public-key its release was built with.',
      )
      ..addOption(
        'rollout',
        defaultsTo: '100',
        valueHelp: 'percent',
        help:
            'With --patch-source: the share of the release\'s devices the '
            'patch reaches at first. Raise it with `dartvel updates rollout`.',
      );
  }

  @override
  List<String> argsForPlatform(String platform) {
    final args = super.argsForPlatform(platform);
    final releaseVersion = argResults?['release-version'] as String?;
    if (releaseVersion != null && releaseVersion.trim().isNotEmpty) {
      args.addAll(<String>['--release-version', releaseVersion.trim()]);
    }
    return args;
  }

  @override
  Future<void> runSelfHosted(
    DVSelfHostedUpdates updates,
    String platform,
    DVPatchSourceLocation source,
  ) {
    final String? version = (argResults?['release-version'] as String?)?.trim();
    return updates.patch(
      platform: platform,
      source: source,
      releaseVersion: version == null || version.isEmpty ? null : version,
      channel: (argResults?['channel'] as String? ?? 'stable').trim(),
      buildArguments: argResults?.rest ?? const <String>[],
      privateKeyPath: argResults?['private-key'] as String?,
      rolloutPercent:
          int.tryParse(argResults?['rollout'] as String? ?? '') ?? -1,
    );
  }
}

class UpdatesPushCommand extends UpdatesPatchCommand {
  UpdatesPushCommand({super.context});

  @override
  String get name => 'push';

  @override
  String get description =>
      'Alias for updates patch. Use updates patch in new scripts.';
}

class UpdatesRollbackCommand extends Command<void> {
  @override
  final String name = 'rollback';

  @override
  final String description = 'Roll back a Shorebird patch track.';

  final DVUpdatesContext? context;

  UpdatesRollbackCommand({this.context}) {
    argParser
      ..addOption(
        'release-version',
        help: 'Release version containing the patch.',
        mandatory: true,
      )
      ..addOption(
        'patch-number',
        help: 'Patch number to move to the selected track.',
        mandatory: true,
      )
      ..addOption(
        'track',
        defaultsTo: 'stable',
        help: 'Target Shorebird track.',
      )
      ..addOption(
        'platform',
        defaultsTo: 'android',
        allowed: const <String>['android', 'ios'],
        help: 'With --patch-source: the platform whose patch is rolled back.',
      )
      ..addFlag(
        'dry-run',
        defaultsTo: false,
        help: 'Print the Shorebird command without executing it.',
      );
    _addSelfHostedOptions(argParser);
  }

  @override
  Future<void> run() async {
    final releaseVersion = (argResults?['release-version'] as String).trim();
    final patchNumber = (argResults?['patch-number'] as String).trim();
    final track = (argResults?['track'] as String? ?? 'stable').trim();
    if (releaseVersion.isEmpty || patchNumber.isEmpty || track.isEmpty) {
      throw UsageException(
        'release-version, patch-number, and track must be non-empty.',
        usage,
      );
    }
    final bool viaCloud = argResults?['cloud'] == true;
    final String? patchSource = argResults?['patch-source'] as String?;
    if (patchSource != null || viaCloud) {
      final int? number = int.tryParse(patchNumber);
      if (number == null || number < 1) {
        throw UsageException('patch-number must be a positive integer.', usage);
      }
      await _selfHosted(() async {
        final DVCloudUpdatesTarget? cloud =
            viaCloud ? await DVCloudUpdates(context ?? DVUpdatesContext()).prepare(action: 'rollback') : null;
        return DVSelfHostedUpdates(
              cloud?.context ?? context ?? DVUpdatesContext(),
              autoInstall: argResults?['auto-install'] as bool?,
            ).rollback(
              platform: argResults?['platform'] as String? ?? 'android',
              source: DVPatchSourceLocation.parse(cloud?.patchSource.toString() ?? patchSource!),
              releaseVersion: releaseVersion,
              number: number,
            );
      });
      return;
    }
    final args = <String>[
      'patches',
      'set-track',
      '--release-version',
      releaseVersion,
      '--patch-number',
      patchNumber,
      '--track',
      track,
    ];
    await _runShorebird(args, dryRun: argResults?['dry-run'] == true);
  }
}

class UpdatesRolloutCommand extends Command<void> {
  @override
  final String name = 'rollout';

  @override
  final String description =
      'Set the share of a release\'s devices a self-hosted patch reaches.';

  final DVUpdatesContext? context;

  UpdatesRolloutCommand({this.context}) {
    argParser
      ..addOption(
        'release-version',
        help: 'Release version containing the patch.',
        mandatory: true,
      )
      ..addOption(
        'patch-number',
        help: 'The patch whose rollout changes.',
        mandatory: true,
      )
      ..addOption(
        'percent',
        help:
            'The share of devices, 0 to 100. A device reached stays reached '
            'as the share grows.',
        mandatory: true,
      )
      ..addOption(
        'platform',
        defaultsTo: 'android',
        allowed: const <String>['android', 'ios'],
      )
      ..addOption(
        'patch-source',
        help:
            'The patch source the patch was published to: its URL (with '
            'DARTVEL_UPDATES_TOKEN set) or directory.',
        valueHelp: 'url|dir',
      )
      ..addFlag('cloud', negatable: false, help: 'The patch was published to Dartvel Cloud (DARTVEL_CLOUD_TOKEN).');
  }

  @override
  Future<void> run() async {
    final int? number = int.tryParse(
      (argResults?['patch-number'] as String).trim(),
    );
    final int? percent = int.tryParse(
      (argResults?['percent'] as String).trim(),
    );
    if (number == null || number < 1) {
      throw UsageException('patch-number must be a positive integer.', usage);
    }
    if (percent == null || percent < 0 || percent > 100) {
      throw UsageException('percent must be 0 to 100.', usage);
    }
    final bool viaCloud = argResults?['cloud'] == true;
    final String? given = argResults?['patch-source'] as String?;
    if (viaCloud == (given != null)) {
      throw UsageException('Name the patch source with --patch-source, or use --cloud.', usage);
    }
    await _selfHosted(() async {
      final DVCloudUpdatesTarget? cloud =
          viaCloud ? await DVCloudUpdates(context ?? DVUpdatesContext()).prepare(action: 'rollout') : null;
      return DVSelfHostedUpdates(cloud?.context ?? context ?? DVUpdatesContext()).rollout(
        platform: argResults?['platform'] as String? ?? 'android',
        source: DVPatchSourceLocation.parse(cloud?.patchSource.toString() ?? given!),
        releaseVersion: (argResults?['release-version'] as String).trim(),
        number: number,
        percent: percent,
      );
    });
  }
}

abstract class _ShorebirdPlatformsCommand extends Command<void> {
  final String action;
  final DVUpdatesContext? context;

  _ShorebirdPlatformsCommand({required this.action, this.context}) {
    argParser
      ..addMultiOption(
        'platform',
        abbr: 'p',
        defaultsTo: const <String>['android', 'ios'],
        allowed: const <String>['android', 'ios'],
        help:
            'Target platform. Repeat to run multiple platforms. With '
            '--patch-source, defaults to android.',
      )
      ..addFlag(
        'dry-run',
        defaultsTo: false,
        help: 'Print Shorebird commands without executing them.',
      );
    _addSelfHostedOptions(argParser);
  }

  DVCloudUpdatesTarget? _cloudTarget;

  List<String> argsForPlatform(String platform) => <String>[action, platform];

  Future<void> runSelfHosted(
    DVSelfHostedUpdates updates,
    String platform,
    DVPatchSourceLocation source,
  );

  @override
  Future<void> run() async {
    if (argResults?['cloud'] == true) {
      if (argResults?['patch-source'] != null) {
        throw UsageException('Use --cloud or --patch-source, not both.', usage);
      }
      final bool prepared = await _selfHosted(() async {
        final DVCloudUpdatesTarget target = await DVCloudUpdates(context ?? DVUpdatesContext()).prepare(
          action: action,
          publicKeyPath: argParser.options.containsKey('public-key') ? argResults?['public-key'] as String? : null,
          privateKeyPath: argParser.options.containsKey('private-key') ? argResults?['private-key'] as String? : null,
        );
        _cloudTarget = target;
        return target;
      });
      if (!prepared) return;
    }
    final DVCloudUpdatesTarget? cloud = _cloudTarget;
    final String? patchSource = cloud?.patchSource.toString() ?? argResults?['patch-source'] as String?;
    final List<String> platforms =
        patchSource != null && !(argResults?.wasParsed('platform') ?? false)
        ? const <String>['android']
        : argResults?['platform'] as List<String>? ?? const <String>[];
    if (platforms.isEmpty) {
      throw UsageException('At least one --platform is required.', usage);
    }
    if (patchSource != null) {
      final DVSelfHostedUpdates updates = DVSelfHostedUpdates(
        cloud?.context ?? context ?? DVUpdatesContext(),
        autoInstall: argResults?['auto-install'] as bool?,
      );
      for (final String platform in platforms) {
        if (!await _selfHosted(
          () => runSelfHosted(
            updates,
            platform,
            DVPatchSourceLocation.parse(patchSource),
          ),
        )) {
          return;
        }
      }
      return;
    }
    for (final platform in platforms) {
      await _runShorebird(
        argsForPlatform(platform),
        dryRun: argResults?['dry-run'] == true,
      );
    }
  }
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

/// `dartvel updates pages --cloud`: a signed page patch, for every target.
class UpdatesPagesCommand extends Command<void> {
  @override
  final String name = 'pages';

  @override
  final String description =
      'Publish a page bundle to Dartvel Cloud as a signed page patch. Page '
      'patches reach every target, web and desktop included; the app applies '
      'them with DV.Updates.applyPages.';

  final DVUpdatesContext? context;

  UpdatesPagesCommand({this.context}) {
    argParser
      ..addFlag('cloud', negatable: false, help: 'Publish to Dartvel Cloud (DARTVEL_CLOUD_TOKEN). Required.')
      ..addOption('bundle', valueHelp: 'pages.json', mandatory: true, help: 'The page bundle: {"version", "pages": [...]}.')
      ..addOption(
        'key',
        valueHelp: 'pages.key',
        defaultsTo: 'pages.key',
        help: 'The page key made by `dartvel updates pages-key`. Keep it out of git.',
      )
      ..addOption('channel', defaultsTo: 'production', help: 'The channel the patch goes to.')
      ..addOption('rollout', defaultsTo: '100', valueHelp: 'percent', help: 'The share of devices it reaches at first.');
  }

  @override
  Future<void> run() async {
    if (argResults?['cloud'] != true) {
      throw UsageException('Page patches are hosted by Dartvel Cloud: add --cloud.', usage);
    }
    final int? rollout = int.tryParse((argResults?['rollout'] as String).trim());
    if (rollout == null || rollout < 0 || rollout > 100) throw UsageException('rollout is 0 to 100.', usage);
    await _selfHosted(
      () => DVCloudUpdates(context ?? DVUpdatesContext()).publishPages(
        bundlePath: argResults?['bundle'] as String,
        keyPath: argResults?['key'] as String,
        channel: (argResults?['channel'] as String).trim(),
        rollout: rollout,
      ),
    );
  }
}

/// `dartvel updates pages-key`: the P-256 key page patches are signed with.
class UpdatesPagesKeyCommand extends Command<void> {
  @override
  final String name = 'pages-key';

  @override
  final String description =
      'Make the key page patches are signed with, and print the public key '
      'the app passes to DV.Updates.applyPages(signedBy: ...).';

  UpdatesPagesKeyCommand() {
    argParser.addOption('out', defaultsTo: 'pages.key', valueHelp: 'path', help: 'Where to write the key.');
  }

  @override
  Future<void> run() async {
    final String path = argResults?['out'] as String;
    await _selfHosted(() async {
      final String publicKey = DVCloudUpdates.createPageKey(path);
      stdout.writeln('Wrote $path (keep it secret and out of git).');
      stdout.writeln('Public key, for DV.Updates.applyPages(signedBy: ...): $publicKey');
      return publicKey;
    });
  }
}
