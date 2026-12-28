@DVCommand.group(
  name: 'modules',
  description:
      'Inspect mounted modules, publish a signed module, and pin what is '
      'mounted.',
)
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:args/command_runner.dart';
import 'package:dartvel_core/dartvel.dart' show DVCommand;
import 'package:dartvel_core/framework.dart' show DVCommandUsageError;
import 'package:path/path.dart' as p;

import '../graph/module_manifest.dart';
import '../graph/module_mounts.dart';
import '../module_trust/module_lock.dart';
import '../module_trust/module_publish.dart';
import '../module_trust/module_trust.dart';
import '../module_trust/package_digest.dart';
import '../utils/logger.dart';
import 'dv_command_adapter.dart';

/// Runs a process; replaceable so a test can see what would have run.
typedef ModulesProcessRun = Future<ProcessResult> Function(
  String executable,
  List<String> arguments, {
  String? workingDirectory,
  bool runInShell,
});

Future<ProcessResult> _defaultRun(
  String executable,
  List<String> arguments, {
  String? workingDirectory,
  bool runInShell = false,
}) => Process.run(executable, arguments, workingDirectory: workingDirectory, runInShell: runInShell);

/// `dartvel modules` — what this application mounts, and what it publishes.
class ModulesCommand extends Command<void> {
  @override
  final String name = 'modules';

  @override
  final String description =
      'Inspect mounted modules, publish a signed module, and pin what is '
      'mounted.';

  /// [root] is the project the subcommands act on; the current directory
  /// when null, read when a subcommand runs rather than when this is built.
  ModulesCommand({String? root, ModulesProcessRun? processRun}) {
    final Map<String, Object> rootPreset = <String, Object>{if (root != null) 'root': root};
    addSubcommand(DVCommandAdapter(dvGeneratedCommand('modules list'), presets: rootPreset));
    addSubcommand(DVCommandAdapter(dvGeneratedCommand('modules manifest'), presets: rootPreset));
    addSubcommand(
      DVCommandAdapter(
        dvGeneratedCommand('modules publish'),
        presets: <String, Object>{...rootPreset, if (processRun != null) 'process-run': processRun},
      ),
    );
    addSubcommand(DVCommandAdapter(dvGeneratedCommand('modules pin'), presets: rootPreset));
  }
}

/// The 32-byte P-256 signing key in the file at [path], base64url.
Uint8List _readSigningKey(String root, String path, String invocation) {
  final File file = File(p.normalize(p.join(root, path)));
  if (!file.existsSync()) {
    throw DVCommandUsageError('There is no signing key at $path.', usage: invocation);
  }
  final Uint8List key;
  try {
    key = Uint8List.fromList(base64Url.decode(base64Url.normalize(file.readAsStringSync().trim())));
  } on FormatException {
    throw DVCommandUsageError('$path does not hold a base64url key.', usage: invocation);
  }
  if (key.length != 32) {
    throw DVCommandUsageError('A P-256 signing key is 32 bytes; $path holds ${key.length}.', usage: invocation);
  }
  return key;
}

@DVCommand(name: 'modules list', description: 'The modules this application mounts.')
// ignore: unused_element -- read by the generator, never called here.
void _modulesList({@DVCommand.option(fromHost: true) String? root}) => dvModulesList(root ?? Directory.current.path);

/// `dartvel modules list`.
void dvModulesList(String root) {
  final List<DVModuleMount> mounts = dvDiscoverModuleMounts(root);
  if (mounts.isEmpty) {
    Logger.log('This application mounts no modules.');
    return;
  }
  for (final DVModuleMount mount in mounts) {
    Logger.log(
      '${mount.id}  ${mount.mount}  ${mount.deployment.name}  '
      '${mount.routes.length} route(s)',
    );
    for (final String problem in mount.problems) {
      Logger.log('  ⚠️  $problem');
    }
  }
}

@DVCommand(
  name: 'modules manifest',
  description: 'Write the manifest this module publishes about itself.',
  invocation: 'dartvel modules manifest [--out path] [--key file --key-id name]',
)
// ignore: unused_element -- read by the generator, never called here.
void _modulesManifest({
  @DVCommand.option(help: 'Where to write the manifest.') String out = 'build/module-manifest.json',
  @DVCommand.option(
    help:
        'A file holding the 32-byte P-256 signing key, base64url. '
        'Without it the manifest is written unsigned.',
  )
  String? key,
  @DVCommand.option(help: 'The name a parent knows the signing key by.') String? keyId,
  @DVCommand.option(fromHost: true) String? root,
}) => dvModulesManifest(root ?? Directory.current.path, out: out, keyPath: key, keyId: keyId);

/// `dartvel modules manifest`.
void dvModulesManifest(String root, {required String out, String? keyPath, String? keyId}) {
  const String invocation = 'dartvel modules manifest [--out path] [--key file --key-id name]';
  if ((keyPath == null) != (keyId == null)) {
    // Half a signature is not a signature: a key with no id cannot be
    // looked up by the parent, and an id with no key signs nothing.
    throw DVCommandUsageError('Signing needs both --key and --key-id.', usage: invocation);
  }

  final Uint8List? key = keyPath == null ? null : _readSigningKey(root, keyPath, invocation);

  final DVModuleManifestWrite result = dvWriteModuleManifest(
    root,
    out: p.normalize(p.join(root, out)),
    privateKey: key,
    keyId: keyId,
  );

  Logger.log(
    '${result.manifest.id} ${result.manifest.version}: '
    '${result.manifest.routes.length} route(s) → ${result.path}',
  );
  final String? trust = result.trustDeclaration;
  if (trust != null) {
    // What the parent has to add to accept it. Signing without a way to
    // learn the public key leaves the publisher with a manifest nobody
    // can be told to trust.
    Logger.log('   The parent trusts this publisher with:');
    Logger.log('     dartvel.modules.${result.manifest.id}.$trust');
  }
  if (!result.signed) {
    // Said every time, because an unsigned manifest that reaches a parent
    // is refused, and finding that out at mount time is finding it out on
    // somebody else's deployment.
    Logger.log(
      '   Unsigned. A parent will refuse it; pass --key and '
      '--key-id to publish one.',
    );
  }
}

/// `dartvel modules publish`: derive the capabilities, refuse a manifest that
/// disagrees with the code, sign, then `dart pub publish`.
@DVCommand(
  name: 'modules publish',
  description:
      'Check a module\'s declared capabilities against its code, sign it, and '
      'publish it to pub.dev.',
  invocation:
      'dartvel modules publish --key file --key-id name [--publisher domain] '
      '[--dry-run | --sign-only]',
)
// ignore: unused_element -- read by the generator, never called here.
Future<void> _modulesPublish({
  @DVCommand.option(help: 'A file holding the 32-byte P-256 signing key, base64url.') String? key,
  @DVCommand.option(help: 'Your name for the signing key.') String? keyId,
  @DVCommand.option(
    help:
        'The verified pub.dev publisher, as a claim. Parents never '
        'trust it for itself: they pin what the registry verifies.',
  )
  String? publisher,
  @DVCommand.option(negatable: false, help: 'Sign, then run dart pub publish --dry-run.') bool dryRun = false,
  @DVCommand.option(negatable: false, help: 'Sign, and leave publishing to you.') bool signOnly = false,
  @DVCommand.option(fromHost: true) String? root,
  @DVCommand.option(fromHost: true) ModulesProcessRun? processRun,
}) => dvModulesPublish(
  root ?? Directory.current.path,
  processRun: processRun ?? dvDefaultModulesProcessRun,
  keyPath: key,
  keyId: keyId,
  publisher: publisher,
  dryRun: dryRun,
  signOnly: signOnly,
);

/// The process runner `modules publish` uses unless a test hands it one.
const ModulesProcessRun dvDefaultModulesProcessRun = _defaultRun;

/// `dartvel modules publish`.
Future<void> dvModulesPublish(
  String root, {
  required ModulesProcessRun processRun,
  String? keyPath,
  String? keyId,
  String? publisher,
  bool dryRun = false,
  bool signOnly = false,
}) async {
  const String invocation =
      'dartvel modules publish --key file --key-id name [--publisher domain] '
      '[--dry-run | --sign-only]';
  if (keyPath == null || keyId == null) {
    // A module is signed by its publisher. An unsigned one is refused by
    // every parent that mounts it as a dependency, so publishing one would
    // be publishing something nobody can use.
    throw DVCommandUsageError('Publishing a module signs it, and signing needs --key and --key-id.', usage: invocation);
  }
  final Uint8List key = _readSigningKey(root, keyPath, invocation);

  final DVModulePublishResult result = dvPrepareModulePublish(
    root,
    privateKey: key,
    keyId: keyId,
    publisher: publisher,
  );
  if (!result.ok) {
    for (final DVModuleTrustFinding finding in result.findings) {
      Logger.error('   $finding');
    }
    Logger.log('❌ Not published: the manifest and the code disagree.');
    exitCode = 1;
    return;
  }

  Logger.log(
    '🔏 Signed ${result.statement!.package} '
    '${result.statement!.version}: sha256 ${result.statement!.sha256}',
  );
  Logger.log(
    '   Key fingerprint ${result.fingerprint}. Parents pin this '
    'key on first use.',
  );
  Logger.log(
    '   $dvModuleSignatureFile must be published with the package: '
    'keep it out of .gitignore and .pubignore.',
  );
  if (signOnly) return;

  final ProcessResult published = await processRun('dart', <String>[
    'pub',
    'publish',
    if (dryRun) '--dry-run',
  ], workingDirectory: root);
  if (published.exitCode != 0) {
    Logger.error('${published.stderr}'.trim());
    Logger.log('❌ dart pub publish exited ${published.exitCode}.');
    exitCode = published.exitCode;
  }
}

/// `dartvel modules pin`: trust on first use, and the explicit re-pin.
@DVCommand(
  name: 'modules pin',
  description:
      'Pin the version, digest, signing key and publisher of mounted modules '
      'into dartvel.module.lock.',
  invocation: 'dartvel modules pin [module id ...] [--allow-downgrade]',
)
// ignore: unused_element -- read by the generator, never called here.
void _modulesPin(
  List<String> ids, {
  @DVCommand.option(
    negatable: false,
    help:
        'Pin a version older than the current pin. Without it, a '
        'rollback is refused.',
  )
  bool allowDowngrade = false,
  @DVCommand.option(fromHost: true) String? root,
}) => dvModulesPin(root ?? Directory.current.path, ids, allowDowngrade: allowDowngrade);

/// `dartvel modules pin`.
void dvModulesPin(String root, List<String> ids, {bool allowDowngrade = false}) {
  final DVModulePinResult result = dvPinModules(
    root,
    only: ids.isEmpty ? null : ids.toSet(),
    allowDowngrade: allowDowngrade,
  );
  for (final String line in result.pinned) {
    Logger.log('📌 $line');
  }
  for (final DVModuleTrustFinding finding in result.refused) {
    Logger.error('   $finding');
  }
  if (!result.ok) {
    Logger.log('❌ ${result.refused.length} module(s) not pinned.');
    exitCode = 1;
    return;
  }
  if (result.pinned.isEmpty) {
    Logger.log('Nothing to pin.');
  } else {
    Logger.log(
      '   Commit $dvModuleLockFile. Pinning is identity, not '
      'permission: run dartvel doctor --modules to compare the grants.',
    );
  }
}
