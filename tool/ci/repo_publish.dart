/// What every Dartvel package repository (apt, dnf, pacman, apk) shares:
/// building the new state beside the live one, verifying it, and swapping it
/// in with one rename.
///
/// A repository served as plain files has no transaction, and its clients check
/// the index against the files: while the index names a package that is not
/// there yet (or the reverse), every client's update fails. So a release never
/// writes into the live tree. It builds a staging directory next to it, the
/// caller verifies that, and only then [dvPublishRepository] points `current`
/// at it. A run that stops anywhere before that leaves the live repository
/// exactly as it was.
///
/// Layout under the repository's root (the nginx root is `<root>/current`):
///
///     <root>/releases/<stamp>/   one complete state of the repository
///     <root>/current  -> releases/<stamp>     what nginx serves
///     <root>/previous -> releases/<older>     the state before, kept one run
///
/// The pool (the packages themselves) is carried into staging as hard links, so
/// old versions stay downloadable and a release copies no package bytes.
/// Indexes are never carried: they are rebuilt from the pool every run.
///
/// Imports only `dart:` libraries, so `dart tool/ci/<name>.dart` runs it
/// without resolving a package.
library;

import 'dart:convert';
import 'dart:io';

/// The signing key shared by every repository (see docs/linux-package-repositories.md).
const String dvRepositoryKeyFingerprint = '90E541549E54A48B5834D976C249694E4FABD2A8';

/// The GnuPG home holding the secret key, unless `DARTVEL_GNUPGHOME` says otherwise.
String dvGnupgHome() =>
    Platform.environment['DARTVEL_GNUPGHOME'] ??
    '${Platform.environment['HOME']}/.config/dartvel-apt/gnupg';

/// A new, empty staging directory inside [root] (`<root>/staging.<pid>`): the root is
/// the one directory the publishing user owns (its parent, `/srv`, belongs to root), and
/// the same filesystem as `releases/`, so the final move is a rename.
///
/// Any directory left by a crashed run with the same name is removed first.
/// Each name in [carry] that exists under the live `current` is brought in as
/// hard links (`cp -al`), so the staged copy shares the pool's bytes.
Directory dvStageRepository(String root, {required int pid, List<String> carry = const <String>[]}) {
  final Directory staging = Directory('$root/staging.$pid');
  if (staging.existsSync()) staging.deleteSync(recursive: true);
  staging.createSync(recursive: true);
  for (final String name in carry) {
    final Directory live = Directory('$root/current/$name');
    if (!live.existsSync()) continue;
    final ProcessResult result = Process.runSync('cp', <String>['-al', live.path, '${staging.path}/']);
    if (result.exitCode != 0) {
      throw StateError('could not carry $name into staging: ${result.stderr}');
    }
  }
  return staging;
}

/// Writes [bytes] to [path] as a new file renamed into place, never into the
/// existing inode. A staged file can be a hard link to the one the live
/// repository serves; truncating it would change the live repository.
void dvWriteReplacing(String path, List<int> bytes) {
  final File temp = File('$path.new.$pid');
  temp.parent.createSync(recursive: true);
  temp.writeAsBytesSync(bytes, flush: true);
  temp.renameSync(path);
}

/// Removes a staging directory after a failed or abandoned run.
void dvDiscardStaging(Directory staging) {
  if (!staging.existsSync()) return;
  try {
    staging.deleteSync(recursive: true);
  } on FileSystemException catch (error) {
    // A failed run must report why it failed, not why it could not tidy up.
    stderr.writeln('could not remove ${staging.path} (${error.osError?.message}); delete it by hand');
  }
}

/// The shell line that hands everything a throwaway container wrote under
/// [directory] back to the user running the tool, so the staging directory can
/// be verified, swapped in and (when a run fails) deleted without root.
String dvChownBack(String directory) {
  final String user = (Process.runSync('id', <String>['-u']).stdout as String).trim();
  final String group = (Process.runSync('id', <String>['-g']).stdout as String).trim();
  return "trap 'chown -R $user:$group $directory' EXIT";
}

/// The state `current` points at, as `releases/<stamp>`, or null before the first publish.
String? dvCurrentTarget(String root) {
  final Link link = Link('$root/current');
  return link.existsSync() ? link.targetSync() : null;
}

/// Makes [staging] the live repository: moves it to `releases/<stamp>`, points
/// `current` at it with one rename, keeps the state it replaces as `previous`
/// and deletes every older one. Returns the new `releases/<stamp>` name.
String dvPublishRepository(Directory staging, String root, {String? stamp}) {
  final String name = stamp ?? _stamp();
  final String? before = dvCurrentTarget(root);
  Directory('$root/releases').createSync(recursive: true);
  if (Directory('$root/releases/$name').existsSync()) {
    throw StateError('releases/$name already exists; refusing to overwrite a published state');
  }
  staging.renameSync('$root/releases/$name');
  _pointAt('$root/current', 'releases/$name');
  if (before != null) _pointAt('$root/previous', before);
  final Set<String> keep = <String>{
    name,
    if (before != null) before.split('/').last,
  };
  for (final FileSystemEntity entry in Directory('$root/releases').listSync()) {
    final String entryName = entry.uri.pathSegments.where((String s) => s.isNotEmpty).last;
    if (!keep.contains(entryName)) entry.deleteSync(recursive: true);
  }
  return 'releases/$name';
}

/// Replaces the symlink at [linkPath] with one to [target] in a single rename,
/// so a request sees the old state or the new one and never neither.
void _pointAt(String linkPath, String target) {
  final String temp = '$linkPath.tmp.$pid';
  final Link link = Link(temp);
  if (link.existsSync()) link.deleteSync();
  link.createSync(target);
  link.renameSync(linkPath);
}

String _stamp() {
  final DateTime now = DateTime.now().toUtc();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${now.year}${two(now.month)}${two(now.day)}T${two(now.hour)}${two(now.minute)}${two(now.second)}Z-$pid';
}

/// The hex digest of [file] by [algorithm] (`md5`, `sha1`, `sha256`), from
/// coreutils, which every host that publishes has.
String dvDigest(File file, String algorithm) {
  final ProcessResult result = Process.runSync('${algorithm}sum', <String>[file.path]);
  if (result.exitCode != 0) throw StateError('${algorithm}sum failed: ${result.stderr}');
  return (result.stdout as String).split(' ').first.trim();
}

/// The passphrase of the signing key, from `DARTVEL_APT_GPG_PASSPHRASE`.
/// Never printed, never put on a command line; handed to gpg on stdin.
String dvGpgPassphrase() {
  final String? value = Platform.environment['DARTVEL_APT_GPG_PASSPHRASE'];
  if (value == null || value.isEmpty) {
    throw StateError('DARTVEL_APT_GPG_PASSPHRASE is not set (it lives in ~/.config/agent-secrets.env)');
  }
  return value;
}

/// What kind of signature [dvGpgSign] writes.
enum DVSignature { detachedArmored, detachedBinary, clearsigned }

/// Signs [input] into [output] with the repository key. The passphrase goes to
/// gpg on stdin (`--passphrase-fd 0`) with loopback pinentry; nothing is
/// written to disk and nothing is on the command line.
Future<void> dvGpgSign(String input, String output, DVSignature kind) async {
  final String temp = '$output.signing.$pid';
  final List<String> arguments = <String>[
    '--homedir', dvGnupgHome(),
    '--batch', '--yes',
    '--pinentry-mode', 'loopback',
    '--passphrase-fd', '0',
    '--local-user', dvRepositoryKeyFingerprint,
    ...switch (kind) {
      DVSignature.detachedArmored => <String>['--armor', '--detach-sign'],
      DVSignature.detachedBinary => <String>['--detach-sign'],
      DVSignature.clearsigned => <String>['--clearsign'],
    },
    '--output', temp,
    input,
  ];
  final Process process = await Process.start('gpg', arguments);
  process.stdin.writeln(dvGpgPassphrase());
  await process.stdin.close();
  final String errors = await process.stderr.transform(utf8.decoder).join();
  await process.stdout.drain<void>();
  if (await process.exitCode != 0) {
    File(temp).deleteSync();
    throw StateError('gpg could not sign $input: $errors');
  }
  File(temp).renameSync(output);
}

/// Verifies [signature] over [data] against [publicKey], the file the
/// repository serves, using an empty keyring of its own: the secret key is
/// never consulted, so a pass proves that what clients download verifies.
/// For a clearsigned file pass the same path for both. Returns null when it
/// verifies, otherwise gpg's complaint.
Future<String?> dvGpgVerify({required String publicKey, required String signature, String? data}) async {
  final Directory home = Directory.systemTemp.createTempSync('dartvel-verify');
  try {
    Directory(home.path).createSync();
    await Process.run('chmod', <String>['700', home.path]);
    final ProcessResult imported = await Process.run('gpg', <String>['--homedir', home.path, '--batch', '--import', publicKey]);
    if (imported.exitCode != 0) return 'could not import $publicKey: ${imported.stderr}';
    final ProcessResult verified = await Process.run('gpg', <String>[
      '--homedir', home.path, '--batch', '--status-fd', '1',
      '--verify', signature,
      if (data != null && data != signature) data,
    ]);
    final String status = '${verified.stdout}';
    if (verified.exitCode == 0 && status.contains('VALIDSIG $dvRepositoryKeyFingerprint')) return null;
    return 'signature on $signature did not verify against $publicKey: ${verified.stderr}';
  } finally {
    home.deleteSync(recursive: true);
  }
}

/// A command line argument as the shell would need it, for printing only.
String dvQuote(String value) => RegExp(r'^[\w@%+=:,./-]+$').hasMatch(value) ? value : "'${value.replaceAll("'", "'\\''")}'";
