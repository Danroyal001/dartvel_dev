/// Publishes a release to the download site (https://dl.dartvel.dev).
///
///     dart tool/ci/dl_repository.dart --version 3.50.4 --files dist/packages/dl --root /srv/dl.dartvel.dev
///
/// The site is the layout `tool/linux-packages/install.sh` and
/// docs/packaging/tarball.md expect:
///
///     /install.sh                         the installer (copied from tool/linux-packages/install.sh)
///     /dartvel.asc                        the release key, armored
///     /latest                             the newest release's version, one line
///     /releases/v<version>/<files>        tarballs, AppImages, nix payloads, a flatpak bundle
///     /releases/v<version>/SHA256SUMS     a digest line for every file there
///     /releases/v<version>/SHA256SUMS.asc detached signature of SHA256SUMS
///
/// The new state is built in a staging directory (see repo_publish.dart): old
/// releases are carried over as hard links, the new release directory is
/// written and signed, `/latest` is written last (and only moves forward), the
/// staged site is verified the way the installer verifies it, and only then is
/// it swapped in. The passphrase of the key is read from
/// `DARTVEL_APT_GPG_PASSPHRASE`.
///
///     --version <v>      the release being published (required)
///     --files <dir>      the release's files, both architectures (required)
///     --root <dir>       site root (default /srv/dl.dartvel.dev)
///     --installer <file> install.sh to publish (default tool/linux-packages/install.sh)
///     --keep <n>         newest releases kept (default 20)
///     --verify-only      check the live site and exit
library;

import 'dart:convert';
import 'dart:io';

import 'repo_publish.dart';

final RegExp _version = RegExp(r'^v?(\d+)\.(\d+)\.(\d+)(?:-([0-9A-Za-z.-]+))?$');

/// Orders two release versions: numbers as numbers, and a pre-release
/// (`-beta.1`) below its release. A leading `v` is ignored.
int compareReleaseVersions(String a, String b) {
  final RegExpMatch left = _parse(a);
  final RegExpMatch right = _parse(b);
  for (int i = 1; i <= 3; i++) {
    final int order = int.parse(left.group(i)!).compareTo(int.parse(right.group(i)!));
    if (order != 0) return order;
  }
  final String? preLeft = left.group(4);
  final String? preRight = right.group(4);
  if (preLeft == null && preRight == null) return 0;
  if (preLeft == null) return 1;
  if (preRight == null) return -1;
  final List<String> partsLeft = preLeft.split('.');
  final List<String> partsRight = preRight.split('.');
  for (int i = 0; i < partsLeft.length || i < partsRight.length; i++) {
    if (i >= partsLeft.length) return -1;
    if (i >= partsRight.length) return 1;
    final int? numberLeft = int.tryParse(partsLeft[i]);
    final int? numberRight = int.tryParse(partsRight[i]);
    final int order = numberLeft != null && numberRight != null
        ? numberLeft.compareTo(numberRight)
        : partsLeft[i].compareTo(partsRight[i]);
    if (order != 0) return order;
  }
  return 0;
}

RegExpMatch _parse(String text) {
  final RegExpMatch? match = _version.firstMatch(text.trim());
  if (match == null) throw FormatException('"$text" is not a release version such as 3.50.4', text);
  return match;
}

/// `releases/v<version>`. Refuses anything that is not a version, so a value
/// from the command line can never name another path.
String releaseDirectory(String version) {
  _parse(version);
  return 'releases/v${version.trim().replaceFirst(RegExp('^v'), '')}';
}

/// What `/latest` holds after [published] goes out: [published] only when it
/// is a release newer than [current]. An older patch release and a
/// pre-release never move it.
String latestAfterPublishing({required String? current, required String published}) {
  final String next = published.replaceFirst(RegExp('^v'), '');
  if (current == null) return next;
  if (_parse(next).group(4) != null && _parse(current).group(4) == null) return current;
  return compareReleaseVersions(next, current) > 0 ? next : current;
}

/// The body of `/latest`: the version and a newline.
String latestFile(String version) => '${version.trim().replaceFirst(RegExp('^v'), '')}\n';

/// A `SHA256SUMS` file: `<digest>  <name>` per file, sorted by name, never
/// listing itself or its signature.
String sha256SumsFile(Map<String, String> digests) {
  final List<String> names = digests.keys.where((String n) => n != 'SHA256SUMS' && n != 'SHA256SUMS.asc').toList()..sort();
  return names.map((String name) => '${digests[name]}  $name\n').join();
}

/// The table a `SHA256SUMS` text lists.
Map<String, String> parseSha256Sums(String text) => <String, String>{
      for (final String line in const LineSplitter().convert(text))
        if (RegExp(r'^([0-9a-f]{64}) [ *](.+)$').firstMatch(line) case final RegExpMatch m) m.group(2)!: m.group(1)!,
    };

/// The files whose name does not carry [version] as a whole number group, so
/// 3.50.4 does not match inside 13.50.41. A release directory holding one is
/// refused: it would be signed and published under this version.
List<String> foreignFiles(List<String> fileNames, String version) {
  final RegExp carries = RegExp('(?<![0-9.])${RegExp.escape(version.replaceFirst(RegExp('^v'), ''))}(?![0-9])');
  return fileNames.where((String name) => !carries.hasMatch(name)).toList()..sort();
}

/// The release directories (`v<version>`) to delete so that the newest [keep]
/// remain. Names that are not releases (`seed`) are left alone; never fewer than one.
List<String> pruneReleases(List<String> directoryNames, {required int keep}) {
  final int kept = keep < 1 ? 1 : keep;
  final List<String> releases = directoryNames.where((String n) => _version.hasMatch(n)).toList()
    ..sort((String a, String b) => compareReleaseVersions(b, a));
  return releases.skip(kept).toList()..sort();
}

Future<void> main(List<String> arguments) async => exitCode = await _run(arguments);

Future<int> _run(List<String> arguments) async {
  String? version;
  String? files;
  String root = '/srv/dl.dartvel.dev';
  String installer = 'tool/linux-packages/install.sh';
  int keep = 20;
  bool verifyOnly = false;
  for (int i = 0; i < arguments.length; i++) {
    switch (arguments[i]) {
      case '--version':
        version = arguments[++i];
      case '--files':
        files = arguments[++i];
      case '--root':
        root = arguments[++i];
      case '--installer':
        installer = arguments[++i];
      case '--keep':
        keep = int.parse(arguments[++i]);
      case '--verify-only':
        verifyOnly = true;
      default:
        stderr.writeln('unknown argument ${arguments[i]}');
        return 64;
    }
  }
  if (verifyOnly) return await _verify('$root/current') == 0 ? 0 : 1;
  if (version == null || files == null) {
    stderr.writeln('usage: dl_repository.dart --version <v> --files <dir> [--root <dir>] [--installer <file>] [--keep <n>]');
    return 64;
  }
  final String bare = version.replaceFirst(RegExp('^v'), '');
  final String directory = releaseDirectory(bare);
  final List<File> incoming = Directory(files).listSync().whereType<File>().where((File f) {
    final String name = f.uri.pathSegments.last;
    return name != 'SHA256SUMS' && name != 'SHA256SUMS.asc' && !name.startsWith('.');
  }).toList();
  if (incoming.isEmpty) {
    stderr.writeln('no files in $files');
    return 1;
  }
  final List<String> foreign = foreignFiles(incoming.map((File f) => f.uri.pathSegments.last).toList(), bare);
  if (foreign.isNotEmpty) {
    stderr.writeln('files that do not carry version $bare, nothing published: ${foreign.join(', ')}');
    return 1;
  }
  if (!File(installer).existsSync()) {
    stderr.writeln('$installer is not there');
    return 1;
  }

  final Directory staging = dvStageRepository(root, pid: pid, carry: <String>['releases']);
  try {
    // 1. The release's files, their digests and the signature over the digests.
    final Map<String, String> digests = <String, String>{};
    for (final File file in incoming) {
      final String name = file.uri.pathSegments.last;
      final String target = '${staging.path}/$directory/$name';
      dvWriteReplacing(target, file.readAsBytesSync());
      digests[name] = dvDigest(File(target), 'sha256');
    }
    // A re-run of the same version replaces its files; anything else left in the
    // carried directory (an older upload of this version) is listed too.
    for (final File file in Directory('${staging.path}/$directory').listSync().whereType<File>()) {
      final String name = file.uri.pathSegments.last;
      if (name != 'SHA256SUMS' && name != 'SHA256SUMS.asc') digests.putIfAbsent(name, () => dvDigest(file, 'sha256'));
    }
    final String sums = '${staging.path}/$directory/SHA256SUMS';
    dvWriteReplacing(sums, utf8.encode(sha256SumsFile(digests)));
    await dvGpgSign(sums, '$sums.asc', DVSignature.detachedArmored);

    // 2. The installer and the key.
    dvWriteReplacing('${staging.path}/install.sh', File(installer).readAsBytesSync());
    final ProcessResult armored = Process.runSync('gpg', <String>['--homedir', dvGnupgHome(), '--armor', '--export', dvRepositoryKeyFingerprint], stdoutEncoding: null);
    dvWriteReplacing('${staging.path}/dartvel.asc', armored.stdout as List<int>);

    // 3. Old releases beyond the newest N.
    final Directory releases = Directory('${staging.path}/releases');
    final List<String> names = releases.listSync().whereType<Directory>().map((Directory d) => d.uri.pathSegments.where((String s) => s.isNotEmpty).last).toList();
    for (final String old in pruneReleases(names, keep: keep)) {
      Directory('${releases.path}/$old').deleteSync(recursive: true);
    }

    // 4. /latest last, once everything it can point at is in place.
    final File liveLatest = File('$root/current/latest');
    final String? current = liveLatest.existsSync() ? liveLatest.readAsStringSync().trim() : null;
    dvWriteReplacing('${staging.path}/latest', utf8.encode(latestFile(latestAfterPublishing(current: current, published: bare))));

    // 5. Verify the staged site as the installer will, before it can be served.
    if (await _verify(staging.path) != 0) {
      throw StateError('the staged site did not verify; the live site is unchanged');
    }
    stdout.writeln('published ${dvPublishRepository(staging, root)} (latest ${File('$root/current/latest').readAsStringSync().trim()})');
    return 0;
  } on Object catch (error) {
    dvDiscardStaging(staging);
    stderr.writeln('download site not published: $error');
    return 1;
  }
}

/// Verifies a site directory the way `install.sh` does: `/latest` names a
/// release that exists, each release's `SHA256SUMS.asc` verifies against the
/// served key, every file matches its digest, and the served installer carries
/// the fingerprint of that key. Returns the number of problems.
Future<int> _verify(String directory) async {
  int problems = 0;
  void fail(String message) {
    problems++;
    stderr.writeln('verify: $message');
  }

  final File latest = File('$directory/latest');
  if (!latest.existsSync()) {
    fail('no /latest');
  } else if (!Directory('$directory/${releaseDirectory(latest.readAsStringSync().trim())}').existsSync()) {
    fail('/latest names ${latest.readAsStringSync().trim()}, which has no release directory');
  }
  final File installer = File('$directory/install.sh');
  if (!installer.existsSync()) {
    fail('no /install.sh');
  } else if (!installer.readAsStringSync().contains(_spaced(dvRepositoryKeyFingerprint))) {
    fail('/install.sh does not pin the fingerprint of the signing key');
  }
  final Directory releases = Directory('$directory/releases');
  if (releases.existsSync()) {
    for (final Directory release in releases.listSync().whereType<Directory>()) {
      final String name = release.uri.pathSegments.where((String s) => s.isNotEmpty).last;
      if (!_version.hasMatch(name)) continue;
      final File sums = File('${release.path}/SHA256SUMS');
      if (!sums.existsSync()) {
        fail('$name has no SHA256SUMS');
        continue;
      }
      final String? error = await dvGpgVerify(publicKey: '$directory/dartvel.asc', signature: '${sums.path}.asc', data: sums.path);
      if (error != null) fail('$name: $error');
      final Map<String, String> table = parseSha256Sums(sums.readAsStringSync());
      for (final MapEntry<String, String> entry in table.entries) {
        final File file = File('${release.path}/${entry.key}');
        if (!file.existsSync()) {
          fail('$name: SHA256SUMS lists ${entry.key}, which is missing');
        } else if (dvDigest(file, 'sha256') != entry.value) {
          fail('$name: ${entry.key} does not match SHA256SUMS');
        }
      }
      for (final File file in release.listSync().whereType<File>()) {
        final String fileName = file.uri.pathSegments.last;
        if (fileName != 'SHA256SUMS' && fileName != 'SHA256SUMS.asc' && !table.containsKey(fileName)) {
          fail('$name: $fileName is not in SHA256SUMS');
        }
      }
    }
  }
  if (problems == 0) stdout.writeln('verify: /latest, the installer, signatures and digests in $directory are consistent');
  return problems;
}

/// The fingerprint in the groups of four install.sh prints it in.
String _spaced(String fingerprint) {
  final List<String> groups = <String>[
    for (int i = 0; i < fingerprint.length; i += 4) fingerprint.substring(i, i + 4),
  ];
  return groups.join(' ');
}
