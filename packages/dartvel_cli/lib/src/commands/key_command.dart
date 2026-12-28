/// `dartvel key generate | rotate | status`: the application key, in the
/// platform key store and never the repo. `dartvel key cloud`: signing and
/// store credentials, kept in Dartvel Cloud.
///
/// Generated per install and per user. `generate` refuses to replace a key
/// that exists -- a replaced key is every encrypted store on the machine
/// lost -- and points at `rotate`, which is the deliberate version and says
/// both fingerprints. `status` says whether there is a key, where it is
/// held and its fingerprint, never the key.
@DVCommand.group(
  name: 'key',
  description: 'The application key in the platform key store, and signing credentials in Dartvel Cloud.',
)
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:args/command_runner.dart';
import 'package:crypto/crypto.dart';
import 'package:dartvel_core/cloud.dart';
import 'package:dartvel_core/dartvel.dart' hide Platform;
import 'package:dartvel_core/framework.dart' show DVCommandUsageError;
import 'package:path/path.dart' as p;

import '../cloud/cloud_build.dart';
import '../cloud/cloud_client.dart';
import '../utils/logger.dart';
import 'dv_command_adapter.dart';

class DVKeyResult {
  final bool ok;
  final String message;

  /// The first 16 hex digits of the key's SHA-256: enough to tell two keys
  /// apart in a log, nothing anyone can turn back into the key.
  final String? fingerprint;

  const DVKeyResult({required this.ok, required this.message, this.fingerprint});
}

/// The operations, apart from the command line, so they can be tested and
/// reused by whatever else needs to mint a key.
class DVKeyTool {
  final DVAppKeyStore store;

  const DVKeyTool(this.store);

  static String fingerprintOf(Uint8List key) =>
      sha256.convert(key).toString().substring(0, 16);

  String get _where => DVAppKeyStores.describe(store);

  Future<DVKeyResult> generate() async {
    final Uint8List? existing = await store.read();
    if (existing != null) {
      return DVKeyResult(
        ok: false,
        fingerprint: fingerprintOf(existing),
        message: 'An application key already exists (${fingerprintOf(existing)}) '
            'in $_where. Replacing it would make every store encrypted with it '
            'unreadable; if that is what you mean, `dartvel key rotate` does it '
            'deliberately and records both fingerprints.',
      );
    }
    final Uint8List key = DVAppKey.generate();
    await store.write(key);
    final String fp = fingerprintOf(key);
    return DVKeyResult(
      ok: true,
      fingerprint: fp,
      message: 'Generated application key $fp, held in $_where.',
    );
  }

  Future<DVKeyResult> rotate() async {
    final Uint8List? existing = await store.read();
    final Uint8List next = DVAppKey.generate();
    await store.write(next);
    final String fp = fingerprintOf(next);
    if (existing == null) {
      return DVKeyResult(
        ok: true,
        fingerprint: fp,
        message: 'There was no key to rotate; generated $fp, held in $_where.',
      );
    }
    return DVKeyResult(
      ok: true,
      fingerprint: fp,
      message: 'Rotated application key ${fingerprintOf(existing)} -> $fp, '
          'held in $_where. Stores encrypted with the old key are re-encrypted '
          'by the application on its next start.',
    );
  }

  Future<DVKeyResult> status() async {
    final Uint8List? existing = await store.read();
    if (existing == null) {
      return DVKeyResult(
        ok: false,
        message: 'No application key. `dartvel key generate` makes one, in $_where.',
      );
    }
    final String fp = fingerprintOf(existing);
    return DVKeyResult(
      ok: true,
      fingerprint: fp,
      message: 'Application key $fp, held in $_where.',
    );
  }
}

class KeyCommand extends Command<void> {
  @override
  final String name = 'key';

  @override
  final String description =
      'The application key in the platform key store, and signing credentials in Dartvel Cloud.';

  KeyCommand({KeyCloudCommand? cloud}) {
    addSubcommand(cloud ?? KeyCloudCommand());
    addSubcommand(DVCommandAdapter(dvGeneratedCommand('key generate')));
    addSubcommand(DVCommandAdapter(dvGeneratedCommand('key rotate')));
    addSubcommand(DVCommandAdapter(dvGeneratedCommand('key status')));
  }

  /// The app name from a pubspec's text, or `dartvel` when it has none.
  static String appNameFrom(String pubspec) {
    final RegExpMatch? m = RegExp(r'^name:\s*([A-Za-z0-9_]+)\s*$', multiLine: true).firstMatch(pubspec);
    return m?.group(1) ?? 'dartvel';
  }
}

@DVCommand(name: 'key generate', description: 'Generate the application key. Refuses if one exists.')
// ignore: unused_element -- read by the generator, never called here.
Future<void> _keyGenerate({
  @DVCommand.option(
    allowed: <String>['auto', 'secret-service', 'file'],
    help: 'Where the key is held. auto uses the Secret Service when one answers, else a file only you can read.',
  )
  String store = 'auto',
  @DVCommand.option(help: 'The home directory for the file store. Defaults to yours.') String? home,
  @DVCommand.option(help: 'The application the key belongs to. Defaults to the pubspec name here.') String? app,
}) =>
    dvRunKeyTool((DVKeyTool tool) => tool.generate(), store: store, home: home, app: app);

@DVCommand(name: 'key rotate', description: 'Replace the application key, recording both fingerprints.')
// ignore: unused_element -- read by the generator, never called here.
Future<void> _keyRotate({
  @DVCommand.option(
    allowed: <String>['auto', 'secret-service', 'file'],
    help: 'Where the key is held. auto uses the Secret Service when one answers, else a file only you can read.',
  )
  String store = 'auto',
  @DVCommand.option(help: 'The home directory for the file store. Defaults to yours.') String? home,
  @DVCommand.option(help: 'The application the key belongs to. Defaults to the pubspec name here.') String? app,
}) =>
    dvRunKeyTool((DVKeyTool tool) => tool.rotate(), store: store, home: home, app: app);

@DVCommand(name: 'key status', description: 'Say whether there is a key, where it is held, and its fingerprint.')
// ignore: unused_element -- read by the generator, never called here.
Future<void> _keyStatus({
  @DVCommand.option(
    allowed: <String>['auto', 'secret-service', 'file'],
    help: 'Where the key is held. auto uses the Secret Service when one answers, else a file only you can read.',
  )
  String store = 'auto',
  @DVCommand.option(help: 'The home directory for the file store. Defaults to yours.') String? home,
  @DVCommand.option(help: 'The application the key belongs to. Defaults to the pubspec name here.') String? app,
}) =>
    dvRunKeyTool((DVKeyTool tool) => tool.status(), store: store, home: home, app: app);

/// `dartvel key generate | rotate | status`: [operation] on the store the
/// options choose.
Future<void> dvRunKeyTool(
  Future<DVKeyResult> Function(DVKeyTool tool) operation, {
  required String store,
  String? home,
  String? app,
}) async {
  final DVKeyResult result = await operation(DVKeyTool(await _keyStore(store: store, home: home, app: app)));
  if (!result.ok) throw DVCommandUsageError(result.message);
  Logger.log(result.message);
}

Future<DVAppKeyStore> _keyStore({required String store, String? home, String? app}) async {
  final String resolvedHome = home ??
      Platform.environment['HOME'] ??
      Platform.environment['USERPROFILE'] ??
      Directory.current.path;
  final String resolvedApp = app ?? _appName();
  final bool secretService = switch (store) {
    'file' => false,
    'secret-service' => true,
    _ => await DVSecretServiceAppKeyStore.isAvailable(),
  };
  if (store == 'secret-service' && !await DVSecretServiceAppKeyStore.isAvailable()) {
    throw DVCommandUsageError('No Secret Service answers on this session bus; use --store file or start a keyring.');
  }
  return DVAppKeyStores.choose(
    app: resolvedApp,
    home: resolvedHome,
    platform: Platform.operatingSystem,
    secretService: secretService,
  );
}

String _appName() {
  final File pubspec = File('pubspec.yaml');
  return pubspec.existsSync() ? KeyCommand.appNameFrom(pubspec.readAsStringSync()) : 'dartvel';
}

/// `dartvel key cloud [<name> <file>|-] [--delete]`: the credentials Dartvel
/// Cloud builds sign and publish with, kept in its credential store under
/// this project.
///
/// A value goes to the service once, from a file or from standard input so a
/// password is never an argument, and is not printed or kept here. With no
/// name the command lists the credentials the project has set, by name, and
/// the names it can set. The names are the protocol's own list, so the CLI
/// and the service agree on what a keystore is called.
@DVCommand(
  name: 'key cloud',
  description: 'Keep a signing or store credential in Dartvel Cloud for this project, or list them.',
  invocation: 'dartvel key cloud [<name> <file>|-] [--delete]',
)
// ignore: unused_element -- read by the generator, never called here.
Future<void> _keyCloud(
  List<String> arguments, {
  @DVCommand.option(negatable: false, help: 'Remove the named credential from Dartvel Cloud.') bool delete = false,
  @DVCommand.option(
    help: 'The Dartvel Cloud token. Defaults to DARTVEL_CLOUD_TOKEN, '
        'which keeps it out of shell history.',
  )
  String? cloudToken,
  @DVCommand.option(fromHost: true) String? root,
  @DVCommand.option(fromHost: true) Map<String, String>? environment,
  @DVCommand.option(fromHost: true) void Function(String message)? log,
  @DVCommand.option(fromHost: true) Future<List<int>> Function()? readStdin,
}) async {
  exitCode = await DartvelKeyCloud(root: root, environment: environment, log: log, readStdin: readStdin)
      .run(arguments, delete: delete, cloudToken: cloudToken);
}

/// `dartvel key cloud`, registered from the generated table. The values a
/// test hands it stand in for the project directory, the environment, the
/// log and standard input.
class KeyCloudCommand extends DVCommandAdapter {
  KeyCloudCommand({
    String? root,
    Map<String, String>? environment,
    void Function(String message)? log,
    Future<List<int>> Function()? readStdin,
  }) : super(dvGeneratedCommand('key cloud'), presets: <String, Object>{
          if (root != null) 'root': root,
          if (environment != null) 'environment': environment,
          if (log != null) 'log': log,
          if (readStdin != null) 'read-stdin': readStdin,
        });
}

/// The work behind `dartvel key cloud`, returning its exit status.
class DartvelKeyCloud {
  DartvelKeyCloud({
    this._root,
    Map<String, String>? environment,
    void Function(String message)? log,
    Future<List<int>> Function()? readStdin,
  })  : _environment = environment ?? Platform.environment,
        _log = log ?? Logger.log,
        _readStdin = readStdin ?? _stdinBytes;

  final String? _root;
  final Map<String, String> _environment;
  final void Function(String) _log;
  final Future<List<int>> Function() _readStdin;

  static Future<List<int>> _stdinBytes() async {
    final List<int> bytes = <int>[];
    await for (final List<int> chunk in stdin) {
      bytes.addAll(chunk);
    }
    return bytes;
  }

  String _known() => <String>[
        for (final MapEntry<String, String> c in dvCloudCredentials.entries)
          '   ${c.key.padRight(40)}${c.value}',
      ].join('\n');

  Future<int> run(List<String> rest, {required bool delete, String? cloudToken}) async {
    final String root = _root ?? Directory.current.path;
    final String? credential = rest.isEmpty ? null : rest.first;

    if (credential != null && !dvCloudIsCredentialName(credential)) {
      _log('❌ "$credential" is not a credential Dartvel Cloud keeps. These are:\n${_known()}');
      return 64;
    }
    if (credential != null && !delete && rest.length != 2) {
      _log('❌ Name the file to read it from, or - for standard input: '
          'dartvel key cloud $credential <file>');
      return 64;
    }

    List<int>? value;
    if (credential != null && !delete) {
      if (rest[1] == '-') {
        value = await _readStdin();
      } else {
        final File file = File(p.isAbsolute(rest[1]) ? rest[1] : p.join(root, rest[1]));
        if (!file.existsSync()) {
          _log('❌ There is nothing at ${rest[1]}.');
          return 66;
        }
        value = file.readAsBytesSync();
      }
      if (value.isEmpty) {
        _log('❌ $credential would be empty, so it was not sent.');
        return 65;
      }
    }

    final String? project = dvCloudProjectName(root);
    if (project == null) {
      _log('❌ There is no pubspec.yaml naming a package here, and credentials are kept under that name.');
      return 78;
    }
    final DVCloudAccess? access =
        DVCloudAccess.resolve(_environment, cloudToken, _log);
    if (access == null) return 77;

    final DVCloudClient client = DVCloudClient(access.url, access.token);
    try {
      if (credential == null) {
        final List<String> names = await client.credentials(project);
        _log(names.isEmpty
            ? 'No credentials are kept for $project.'
            : 'Kept for $project: ${names.join(', ')}');
        _log('Credentials Dartvel Cloud keeps:\n${_known()}');
        return 0;
      }
      if (delete) {
        await client.deleteCredential(project, credential);
        _log('🗑️  Removed $credential from $project.');
        return 0;
      }
      await client.putCredential(project, credential, value!);
      _log('🔐 Kept $credential for $project in Dartvel Cloud.');
      return 0;
    } on DVCloudException catch (error) {
      return dvCloudRefusalExit(error.refusal, _log);
    } on DVCloudUnreachable catch (error) {
      _log('❌ $error');
      return 69;
    } finally {
      client.close();
    }
  }
}
