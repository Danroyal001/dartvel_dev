/// Builds and publishes the signed Alpine apk repository (https://apk.dartvel.dev).
///
///     dart tool/ci/apk_repository.dart --apks dist/packages/apk --root /srv/apk.dartvel.dev
///
/// Takes a directory of `<name>-<version>-r<n>.apk` files (built by
/// `dartvel build linux --format apk`), adds them to `v3/main/x86_64/` and
/// `v3/main/aarch64/`, signs each new package and each architecture's
/// `APKINDEX.tar.gz` with the repository's RSA key, verifies the staged state
/// and swaps it in atomically (see repo_publish.dart).
///
/// apk cannot use the OpenPGP key of the other repositories: it verifies RSA
/// signatures named after a key file in /etc/apk/keys. The apk key is its own
/// 4096-bit RSA pair, `dartvel@apk.dartvel.dev-<hex>.rsa` (private) and
/// `.rsa.pub` (public), in `DARTVEL_APK_KEY_DIR` (default
/// `~/.config/dartvel-apk`, mode 700, private key mode 600, no passphrase: it
/// never leaves that directory except into a read-only mount of a throwaway
/// Alpine container, where `apk index` and `abuild-sign` run, because neither is
/// installed on the build server and must not be). The public key is served at
/// `/keys/`.
///
///     --apks <dir>       packages to add (required)
///     --root <dir>       repository root (default /srv/apk.dartvel.dev)
///     --keep <n>         newest versions kept per architecture (default 10)
///     --host <url>       public address (default https://apk.dartvel.dev)
///     --image <image>    container image (default alpine:3.21, apk-tools 2: it writes the index every apk release reads)
///     --verify-only      check the live repository and exit
library;

import 'dart:io';

import '../../packages/dartvel_cli/lib/src/packaging/apk_package.dart' show dvApkSignFile;
import 'repo_publish.dart';

const List<String> apkArchitectures = <String>['x86_64', 'aarch64'];

/// The directory for [arch], refusing anything the repository does not serve.
String architectureDirectory(String arch) {
  if (!apkArchitectures.contains(arch)) {
    throw ArgumentError.value(arch, 'arch', 'not served; the repository carries ${apkArchitectures.join(' and ')}');
  }
  return arch;
}

/// A package file name taken apart: `dartvel-3.50.4-r0.apk`.
class ApkFile {
  const ApkFile(this.name, this.version, this.revision);
  final String name;
  final String version;
  final int revision;

  String get fileName => '$name-$version-r$revision.apk';
}

/// The parts of [fileName], or null for anything that is not `<name>-<version>-r<n>.apk`.
ApkFile? parseApkFileName(String fileName) {
  final RegExpMatch? match = RegExp(r'^(.+)-([0-9][^-]*)-r(\d+)\.apk$').firstMatch(fileName);
  return match == null ? null : ApkFile(match.group(1)!, match.group(2)!, int.parse(match.group(3)!));
}

/// apk's version order: dotted numbers, an optional trailing letter, then
/// suffixes (`_alpha`, `_beta`, `_pre`, `_rc` before the release; `_cvs`,
/// `_svn`, `_git`, `_hg`, `_p` after it), then `-r<n>`.
int compareApkVersions(String a, String b) {
  final RegExp revision = RegExp(r'-r(\d+)$');
  final int revA = int.tryParse(revision.firstMatch(a)?.group(1) ?? '') ?? 0;
  final int revB = int.tryParse(revision.firstMatch(b)?.group(1) ?? '') ?? 0;
  final _ApkVersion left = _ApkVersion.parse(a.replaceFirst(revision, ''));
  final _ApkVersion right = _ApkVersion.parse(b.replaceFirst(revision, ''));
  final int length = left.numbers.length > right.numbers.length ? left.numbers.length : right.numbers.length;
  for (int i = 0; i < length; i++) {
    final int x = i < left.numbers.length ? left.numbers[i] : 0;
    final int y = i < right.numbers.length ? right.numbers[i] : 0;
    if (x != y) return x.compareTo(y);
  }
  if (left.letter != right.letter) return left.letter.compareTo(right.letter);
  final int suffixes = left.suffixes.length > right.suffixes.length ? left.suffixes.length : right.suffixes.length;
  for (int i = 0; i < suffixes; i++) {
    final (int, int) x = i < left.suffixes.length ? left.suffixes[i] : (0, 0);
    final (int, int) y = i < right.suffixes.length ? right.suffixes[i] : (0, 0);
    if (x.$1 != y.$1) return x.$1.compareTo(y.$1);
    if (x.$2 != y.$2) return x.$2.compareTo(y.$2);
  }
  return revA.compareTo(revB);
}

class _ApkVersion {
  _ApkVersion(this.numbers, this.letter, this.suffixes);

  factory _ApkVersion.parse(String text) {
    final RegExpMatch? match = RegExp(r'^([0-9]+(?:\.[0-9]+)*)([a-z]?)((?:_[a-z]+[0-9]*)*)').firstMatch(text);
    if (match == null) return _ApkVersion(<int>[], '', <(int, int)>[]);
    const Map<String, int> rank = <String, int>{
      'alpha': -4, 'beta': -3, 'pre': -2, 'rc': -1,
      'cvs': 1, 'svn': 2, 'git': 3, 'hg': 4, 'p': 5,
    };
    return _ApkVersion(
      match.group(1)!.split('.').map(int.parse).toList(),
      match.group(2)!,
      <(int, int)>[
        for (final RegExpMatch s in RegExp(r'_([a-z]+)([0-9]*)').allMatches(match.group(3)!))
          (rank[s.group(1)] ?? 0, int.tryParse(s.group(2)!) ?? 0),
      ],
    );
  }

  final List<int> numbers;
  final String letter;
  final List<(int, int)> suffixes;
}

/// The package files to delete so that only the newest [keep] of each package
/// remain. Never fewer than one.
List<String> pruneApks(List<String> fileNames, {required int keep}) {
  final int kept = keep < 1 ? 1 : keep;
  final Map<String, List<ApkFile>> groups = <String, List<ApkFile>>{};
  for (final String fileName in fileNames) {
    final ApkFile? file = parseApkFileName(fileName);
    if (file != null) groups.putIfAbsent(file.name, () => <ApkFile>[]).add(file);
  }
  final List<String> remove = <String>[];
  for (final List<ApkFile> group in groups.values) {
    group.sort((ApkFile a, ApkFile b) => compareApkVersions('${b.version}-r${b.revision}', '${a.version}-r${a.revision}'));
    remove.addAll(group.skip(kept).map((ApkFile f) => f.fileName));
  }
  remove.sort();
  return remove;
}

/// The public key's file name for a private key file `<name>.rsa`: apk looks the
/// signature's key name up in /etc/apk/keys, so the two must match exactly.
String keyFileName(String privateKeyFile) {
  if (!privateKeyFile.endsWith('.rsa')) {
    throw ArgumentError.value(privateKeyFile, 'privateKeyFile', 'an apk signing key is named <name>.rsa');
  }
  return '$privateKeyFile.pub';
}

/// The line for /etc/apk/repositories; apk appends `/<arch>/APKINDEX.tar.gz`.
String repositoriesLine({required String host}) => '$host/v3/main';

String _keyDirectory() => Platform.environment['DARTVEL_APK_KEY_DIR'] ?? '${Platform.environment['HOME']}/.config/dartvel-apk';

/// The signing key's private file name in the key directory.
String _privateKeyName() {
  final List<String> found = Directory(_keyDirectory())
      .listSync()
      .whereType<File>()
      .map((File f) => f.uri.pathSegments.last)
      .where((String n) => n.endsWith('.rsa'))
      .toList();
  if (found.length != 1) {
    throw StateError('expected exactly one <name>.rsa in ${_keyDirectory()}, found ${found.length}');
  }
  return found.single;
}

Future<void> main(List<String> arguments) async => exitCode = await _run(arguments);

Future<int> _run(List<String> arguments) async {
  String? apks;
  String root = '/srv/apk.dartvel.dev';
  String host = 'https://apk.dartvel.dev';
  String image = 'alpine:3.21';
  int keep = 10;
  bool verifyOnly = false;
  for (int i = 0; i < arguments.length; i++) {
    switch (arguments[i]) {
      case '--apks':
        apks = arguments[++i];
      case '--root':
        root = arguments[++i];
      case '--host':
        host = arguments[++i];
      case '--image':
        image = arguments[++i];
      case '--keep':
        keep = int.parse(arguments[++i]);
      case '--verify-only':
        verifyOnly = true;
      default:
        stderr.writeln('unknown argument ${arguments[i]}');
        return 64;
    }
  }
  if (verifyOnly) return await _verify('$root/current', image) == 0 ? 0 : 1;
  if (apks == null) {
    stderr.writeln('usage: apk_repository.dart --apks <dir> [--root <dir>] [--keep <n>] [--host <url>] [--image <image>]');
    return 64;
  }
  final List<File> incoming = Directory(apks).listSync(recursive: true).whereType<File>().where((File f) => parseApkFileName(f.uri.pathSegments.last) != null).toList();
  if (incoming.isEmpty) {
    stderr.writeln('no .apk files in $apks');
    return 1;
  }

  final String privateKey = _privateKeyName();
  final Directory staging = dvStageRepository(root, pid: pid);
  try {
    // 1. Each architecture: published packages (hard links, already signed), then the new ones.
    final Set<String> fresh = <String>{};
    for (final String arch in apkArchitectures) {
      Directory('${staging.path}/v3/main/$arch').createSync(recursive: true);
      final Directory live = Directory('$root/current/v3/main/$arch');
      if (live.existsSync()) {
        for (final File file in live.listSync().whereType<File>().where((File f) => f.path.endsWith('.apk'))) {
          final ProcessResult link = Process.runSync('ln', <String>[file.path, '${staging.path}/v3/main/$arch/${file.uri.pathSegments.last}']);
          if (link.exitCode != 0) throw StateError('could not carry ${file.path}: ${link.stderr}');
        }
      }
    }
    for (final File apk in incoming) {
      final String name = apk.uri.pathSegments.last;
      final String arch = _architectureOf(apk);
      dvWriteReplacing('${staging.path}/v3/main/$arch/$name', apk.readAsBytesSync());
      fresh.add('$arch/$name');
    }
    for (final String arch in apkArchitectures) {
      final Directory directory = Directory('${staging.path}/v3/main/$arch');
      final List<String> names = directory.listSync().whereType<File>().map((File f) => f.uri.pathSegments.last).toList();
      for (final String old in pruneApks(names, keep: keep)) {
        File('${directory.path}/$old').deleteSync();
        fresh.remove('$arch/$old');
      }
    }

    // 2. Sign the new packages here, with the packaging library's own signer (the layout apk-tools
    // verifies, checked against abuild's), then write each architecture's signed index in one
    // throwaway container: abuild-sign signs the index, which is what it is for.
    for (final String entry in fresh) {
      dvApkSignFile('${staging.path}/v3/main/$entry', privateKeyPath: '${_keyDirectory()}/$privateKey', keyName: keyFileName(privateKey));
    }
    final String script = '''
set -eu
${dvChownBack('/repo')}
apk add --quiet abuild >/dev/null
# apk checks signatures when it reads a package: trust the repository's own key, and only that.
mkdir -p /etc/apk/keys && cp /key/*.rsa.pub /etc/apk/keys/
export PACKAGER_PRIVKEY=/key/$privateKey
cd /repo/v3/main
for arch in x86_64 aarch64; do
  cd "/repo/v3/main/\$arch"
  ls *.apk >/dev/null 2>&1 || continue
  apk index --quiet --rewrite-arch "\$arch" -o APKINDEX.unsigned.tar.gz *.apk
  abuild-sign -k "\$PACKAGER_PRIVKEY" APKINDEX.unsigned.tar.gz
  mv APKINDEX.unsigned.tar.gz APKINDEX.tar.gz
done
''';
    final Directory scriptDir = Directory.systemTemp.createTempSync('dartvel-apk');
    try {
      File('${scriptDir.path}/new').writeAsStringSync('${fresh.join('\n')}\n');
      File('${scriptDir.path}/run.sh').writeAsStringSync(script);
      final Process docker = await Process.start('docker', <String>[
        'run', '--rm',
        '-v', '${staging.path}:/repo',
        '-v', '${scriptDir.path}:/s:ro',
        '-v', '${_keyDirectory()}:/key:ro',
        image, 'sh', '/s/run.sh',
      ], mode: ProcessStartMode.inheritStdio);
      if (await docker.exitCode != 0) throw StateError('signing or indexing in the container failed');
    } finally {
      scriptDir.deleteSync(recursive: true);
    }

    // 3. The public key apk verifies with, served under /keys/.
    dvWriteReplacing('${staging.path}/keys/${keyFileName(privateKey)}', File('${_keyDirectory()}/${keyFileName(privateKey)}').readAsBytesSync());

    // 4. Verify the staged state as a client would, before it can be served.
    if (await _verify(staging.path, image) != 0) {
      throw StateError('the staged repository did not verify; the live repository is unchanged');
    }
    stdout.writeln('published ${dvPublishRepository(staging, root)}');
    stdout.writeln('users add ${repositoriesLine(host: host)} to /etc/apk/repositories and $host/keys/${keyFileName(privateKey)} to /etc/apk/keys/');
    return 0;
  } on Object catch (error) {
    dvDiscardStaging(staging);
    stderr.writeln('apk repository not published: $error');
    return 1;
  }
}

/// The architecture directory a package belongs in, read from the `arch` line
/// of the package's own .PKGINFO (an apk carries it inside, not in its name).
/// `noarch` and anything else the repository does not serve is refused.
String _architectureOf(File apk) {
  final ProcessResult result = Process.runSync('tar', <String>['--ignore-zeros', '-xzOf', apk.path, '.PKGINFO']);
  final String? arch = RegExp(r'^arch = (\S+)$', multiLine: true).firstMatch(result.stdout as String)?.group(1);
  if (arch == null) throw StateError('${apk.path} has no arch line in .PKGINFO (${result.stderr})');
  return architectureDirectory(arch);
}

/// Verifies a repository directory the way apk would, in a container that
/// trusts only the served public key: `apk verify` on every package and
/// the index must pass. Returns the number of problems.
Future<int> _verify(String directory, String image) async {
  int problems = 0;
  void fail(String message) {
    problems++;
    stderr.writeln('verify: $message');
  }

  final Directory keys = Directory('$directory/keys');
  if (!keys.existsSync() || keys.listSync().isEmpty) {
    fail('no public key under keys/');
    return problems;
  }
  const String script = '''
set -u
mkdir -p /etc/apk/keys && cp /repo/keys/*.rsa.pub /etc/apk/keys/
bad=0
for arch in x86_64 aarch64; do
  d=/repo/v3/main/\$arch
  ls "\$d"/*.apk >/dev/null 2>&1 || continue   # an architecture with no packages has no index to check
  tar -tzf "\$d/APKINDEX.tar.gz" | grep -q "^.SIGN.RSA." || { echo "BAD  \$arch index has no signature"; bad=1; }
  # apk reads the index the way a user will: only this repository, only the keys in /etc/apk/keys.
  out=\$(apk update --no-cache --repositories-file /dev/null -X "\$d" 2>&1) && echo "ok   \$arch index: \$(echo "\$out" | tail -1)" || { echo "BAD  \$arch index: \$out"; bad=1; }
  for f in \$d/*.apk; do
    out=\$(apk verify "\$f" 2>&1) && echo "ok   \$f" || { echo "BAD  \$f: \$out"; bad=1; }
  done
done
exit \$bad
''';
  final Directory temp = Directory.systemTemp.createTempSync('dartvel-apk-verify');
  try {
    File('${temp.path}/verify.sh').writeAsStringSync(script);
    final ProcessResult result = await Process.run('docker', <String>[
      'run', '--rm', '-v', '${File(directory).resolveSymbolicLinksSync()}:/repo:ro', '-v', '${temp.path}:/v:ro', image, 'sh', '/v/verify.sh',
    ]);
    stdout.write(result.stdout);
    if (result.exitCode != 0) fail('a package or an index is unsigned, signed by another key, or damaged:\n${result.stderr}');
  } finally {
    temp.deleteSync(recursive: true);
  }
  if (problems == 0) stdout.writeln('verify: index and package signatures in $directory are consistent');
  return problems;
}
