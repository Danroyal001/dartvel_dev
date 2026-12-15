/// Builds and publishes the signed apt repository (https://apt.dartvel.dev).
///
///     dart tool/ci/apt_repository.dart --debs dist/packages/deb --root /srv/apt.dartvel.dev
///
/// Takes a directory of `dartvel_<version>_<arch>.deb` files (built by
/// `dartvel build linux --format deb`), adds them to the pool, rebuilds the
/// indexes for every version the pool holds, signs them with the repository key
/// and swaps the result in atomically (see repo_publish.dart). The passphrase of
/// the key is read from `DARTVEL_APT_GPG_PASSPHRASE`.
///
/// Version mapping and the control file belong to the packaging library
/// (packages/dartvel_cli/lib/src/packaging); this file only knows what a
/// repository needs: the pool layout, the Packages and Release indexes, their
/// signatures, and which old versions to drop.
///
///     --debs <dir>       packages to add (required)
///     --root <dir>       repository root (default /srv/apt.dartvel.dev)
///     --keep <n>         newest versions kept per architecture (default 10)
///     --host <url>       public address (default https://apt.dartvel.dev)
///     --verify-only      check the live repository's signatures and exit
library;

import 'dart:convert';
import 'dart:io';

import 'repo_publish.dart';

/// The architectures the repository carries.
const List<String> aptArchitectures = <String>['amd64', 'arm64'];

/// A package file name taken apart: `dartvel_3.50.4-1_amd64.deb`.
class DebFile {
  const DebFile(this.name, this.version, this.arch);
  final String name;
  final String version;
  final String arch;
}

/// The parts of [fileName], or null when it is not `<name>_<version>_<arch>.deb`.
DebFile? parseDebFileName(String fileName) {
  final RegExpMatch? match = RegExp(r'^([a-z0-9][a-z0-9+.-]*)_([^_/]+)_([a-z0-9-]+)\.deb$').firstMatch(fileName);
  return match == null ? null : DebFile(match.group(1)!, match.group(2)!, match.group(3)!);
}

/// dpkg's ordering of two version strings (Debian policy 5.6.12):
/// `[epoch:]upstream[-revision]`, compared piece by piece, where a tilde sorts
/// before everything (even the end of the string) and letters before other characters.
int compareDebVersions(String a, String b) {
  final _DebVersion left = _DebVersion.parse(a);
  final _DebVersion right = _DebVersion.parse(b);
  if (left.epoch != right.epoch) return left.epoch.compareTo(right.epoch);
  final int upstream = _compareFragment(left.upstream, right.upstream);
  return upstream != 0 ? upstream : _compareFragment(left.revision, right.revision);
}

class _DebVersion {
  _DebVersion(this.epoch, this.upstream, this.revision);

  factory _DebVersion.parse(String text) {
    String rest = text.trim();
    int epoch = 0;
    final int colon = rest.indexOf(':');
    if (colon > 0) {
      epoch = int.tryParse(rest.substring(0, colon)) ?? 0;
      rest = rest.substring(colon + 1);
    }
    final int hyphen = rest.lastIndexOf('-');
    return hyphen < 0
        ? _DebVersion(epoch, rest, '')
        : _DebVersion(epoch, rest.substring(0, hyphen), rest.substring(hyphen + 1));
  }

  final int epoch;
  final String upstream;
  final String revision;
}

int _order(int unit) {
  if (unit == 0x7e) return -1; // ~ sorts before everything, even the end
  if (unit >= 0x30 && unit <= 0x39) return 0;
  if ((unit >= 0x41 && unit <= 0x5a) || (unit >= 0x61 && unit <= 0x7a)) return unit;
  return unit + 256; // every other character sorts after letters
}

int _compareFragment(String a, String b) {
  int i = 0;
  int j = 0;
  bool digit(int unit) => unit >= 0x30 && unit <= 0x39;
  while (i < a.length || j < b.length) {
    // Non-digit run, character by character; the end of a string counts as 0.
    while ((i < a.length && !digit(a.codeUnitAt(i))) || (j < b.length && !digit(b.codeUnitAt(j)))) {
      final int left = i < a.length && !digit(a.codeUnitAt(i)) ? _order(a.codeUnitAt(i)) : 0;
      final int right = j < b.length && !digit(b.codeUnitAt(j)) ? _order(b.codeUnitAt(j)) : 0;
      if (left != right) return left.compareTo(right);
      if (i < a.length && !digit(a.codeUnitAt(i))) i++;
      if (j < b.length && !digit(b.codeUnitAt(j))) j++;
    }
    // Digit run, compared as a number.
    final int start = i;
    while (i < a.length && digit(a.codeUnitAt(i))) {
      i++;
    }
    final int otherStart = j;
    while (j < b.length && digit(b.codeUnitAt(j))) {
      j++;
    }
    final String left = a.substring(start, i).replaceFirst(RegExp(r'^0+'), '');
    final String right = b.substring(otherStart, j).replaceFirst(RegExp(r'^0+'), '');
    if (left.length != right.length) return left.length.compareTo(right.length);
    final int byDigits = left.compareTo(right);
    if (byDigits != 0) return byDigits;
  }
  return 0;
}

/// One paragraph of a Packages index: the package's control fields with the
/// repository's own (location, size, digests) after them. A field the package
/// carried under the same name is dropped first, so a digest recorded at build
/// time can never disagree with the one the index states.
String packagesEntry({
  required String control,
  required String filename,
  required int size,
  required String md5,
  required String sha1,
  required String sha256,
}) {
  const Set<String> ours = <String>{'filename', 'size', 'md5sum', 'sha1', 'sha256', 'sha512'};
  final List<String> kept = <String>[];
  bool dropping = false;
  for (final String line in const LineSplitter().convert(control)) {
    if (line.isEmpty) continue;
    if (line.startsWith(' ') || line.startsWith('\t')) {
      if (!dropping) kept.add(line);
      continue;
    }
    final int colon = line.indexOf(':');
    dropping = colon > 0 && ours.contains(line.substring(0, colon).toLowerCase());
    if (!dropping) kept.add(line);
  }
  return '${kept.join('\n')}\n'
      'Filename: $filename\n'
      'Size: $size\n'
      'MD5sum: $md5\n'
      'SHA1: $sha1\n'
      'SHA256: $sha256\n';
}

/// One index file the Release file lists.
class ReleaseIndex {
  const ReleaseIndex({required this.path, required this.size, required this.md5, required this.sha1, required this.sha256});
  final String path;
  final int size;
  final String md5;
  final String sha1;
  final String sha256;
}

/// The Release file: who publishes, for which architectures, and the digest of
/// every index, so one signature on this file covers all of them.
String releaseFile({
  required String suite,
  required String component,
  required List<String> architectures,
  required DateTime date,
  required List<ReleaseIndex> files,
}) {
  const List<String> days = <String>['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  const List<String> months = <String>['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  String two(int n) => n.toString().padLeft(2, '0');
  final DateTime utc = date.toUtc();
  final String stamp = '${days[utc.weekday - 1]}, ${two(utc.day)} ${months[utc.month - 1]} ${utc.year} '
      '${two(utc.hour)}:${two(utc.minute)}:${two(utc.second)} UTC';
  final StringBuffer out = StringBuffer()
    ..writeln('Origin: Dartvel')
    ..writeln('Label: Dartvel')
    ..writeln('Suite: $suite')
    ..writeln('Codename: $suite')
    ..writeln('Date: $stamp')
    ..writeln('Architectures: ${architectures.join(' ')}')
    ..writeln('Components: $component')
    ..writeln('Description: Dartvel command line tools');
  void list(String heading, String Function(ReleaseIndex) digest) {
    out.writeln('$heading:');
    for (final ReleaseIndex file in files) {
      out.writeln(' ${digest(file)} ${file.size} ${file.path}');
    }
  }
  list('MD5Sum', (ReleaseIndex f) => f.md5);
  list('SHA1', (ReleaseIndex f) => f.sha1);
  list('SHA256', (ReleaseIndex f) => f.sha256);
  return out.toString();
}

/// The deb822 source entry users put in /etc/apt/sources.list.d/dartvel.sources.
String sourcesFile({required String host}) => 'Types: deb\n'
    'URIs: $host\n'
    'Suites: stable\n'
    'Components: main\n'
    'Architectures: amd64 arm64\n'
    'Signed-By: /usr/share/keyrings/dartvel.gpg\n';

/// The package files to delete so that only the newest [keep] versions of each
/// package and architecture remain. Never leaves fewer than one.
List<String> pruneOldVersions(List<String> fileNames, {required int keep}) {
  final int kept = keep < 1 ? 1 : keep;
  final Map<String, List<DebFile>> groups = <String, List<DebFile>>{};
  for (final String fileName in fileNames) {
    final DebFile? file = parseDebFileName(fileName);
    if (file != null) groups.putIfAbsent('${file.name}/${file.arch}', () => <DebFile>[]).add(file);
  }
  final List<String> remove = <String>[];
  for (final List<DebFile> group in groups.values) {
    group.sort((DebFile a, DebFile b) => compareDebVersions(b.version, a.version));
    for (final DebFile old in group.skip(kept)) {
      remove.add('${old.name}_${old.version}_${old.arch}.deb');
    }
  }
  remove.sort();
  return remove;
}

/// The control file of a .deb, read with dpkg-deb (present on every host that
/// publishes an apt repository).
String _control(File deb) {
  final ProcessResult result = Process.runSync('dpkg-deb', <String>['--field', deb.path]);
  if (result.exitCode != 0) throw StateError('dpkg-deb could not read ${deb.path}: ${result.stderr}');
  return result.stdout as String;
}

String _poolDirectory(String name) => 'pool/main/${name.startsWith('lib') && name.length > 4 ? name.substring(0, 4) : name[0]}/$name';

/// Builds, verifies and publishes. Returns the process exit code.
Future<void> main(List<String> arguments) async => exitCode = await _run(arguments);

Future<int> _run(List<String> arguments) async {
  String? debs;
  String root = '/srv/apt.dartvel.dev';
  String host = 'https://apt.dartvel.dev';
  int keep = 10;
  bool verifyOnly = false;
  for (int i = 0; i < arguments.length; i++) {
    switch (arguments[i]) {
      case '--debs':
        debs = arguments[++i];
      case '--root':
        root = arguments[++i];
      case '--host':
        host = arguments[++i];
      case '--keep':
        keep = int.parse(arguments[++i]);
      case '--verify-only':
        verifyOnly = true;
      default:
        stderr.writeln('unknown argument ${arguments[i]}');
        return 64;
    }
  }
  if (verifyOnly) return _verify('$root/current');
  if (debs == null) {
    stderr.writeln('usage: apt_repository.dart --debs <dir> [--root <dir>] [--keep <n>] [--host <url>]');
    return 64;
  }
  final List<File> incoming = Directory(debs)
      .listSync(recursive: true)
      .whereType<File>()
      .where((File f) => parseDebFileName(f.uri.pathSegments.last) != null)
      .toList();
  if (incoming.isEmpty) {
    stderr.writeln('no .deb files in $debs');
    return 1;
  }

  final Directory staging = dvStageRepository(root, pid: pid, carry: <String>['pool']);
  try {
    // 1. The pool: carried packages plus the new ones (a re-run replaces a
    // package of the same name and version with the same bytes).
    for (final File deb in incoming) {
      final String name = deb.uri.pathSegments.last;
      final DebFile parsed = parseDebFileName(name)!;
      if (!aptArchitectures.contains(parsed.arch)) throw StateError('$name: architecture ${parsed.arch} is not served');
      final String target = '${staging.path}/${_poolDirectory(parsed.name)}/$name';
      dvWriteReplacing(target, deb.readAsBytesSync());
    }
    final Directory pool = Directory('${staging.path}/pool');
    final List<File> pooled = pool.existsSync() ? pool.listSync(recursive: true).whereType<File>().toList() : <File>[];
    for (final String old in pruneOldVersions(pooled.map((File f) => f.uri.pathSegments.last).toList(), keep: keep)) {
      pooled.where((File f) => f.uri.pathSegments.last == old).forEach((File f) => f.deleteSync());
    }

    // 2. The indexes, rebuilt from the pool.
    final List<ReleaseIndex> indexes = <ReleaseIndex>[];
    for (final String arch in aptArchitectures) {
      final StringBuffer packages = StringBuffer();
      final List<File> files = pool.existsSync()
          ? (pool.listSync(recursive: true).whereType<File>().where((File f) => f.path.endsWith('_$arch.deb')).toList()
            ..sort((File a, File b) => a.path.compareTo(b.path)))
          : <File>[];
      for (final File file in files) {
        packages.writeln(packagesEntry(
          control: _control(file),
          filename: file.path.substring(staging.path.length + 1),
          size: file.lengthSync(),
          md5: dvDigest(file, 'md5'),
          sha1: dvDigest(file, 'sha1'),
          sha256: dvDigest(file, 'sha256'),
        ));
      }
      final String directory = '${staging.path}/dists/stable/main/binary-$arch';
      dvWriteReplacing('$directory/Packages', utf8.encode(packages.toString()));
      dvWriteReplacing('$directory/Packages.gz', gzip.encode(utf8.encode(packages.toString())));
      dvWriteReplacing('$directory/Release', utf8.encode('Archive: stable\nComponent: main\nOrigin: Dartvel\nLabel: Dartvel\nArchitecture: $arch\n'));
      for (final String leaf in <String>['Packages', 'Packages.gz', 'Release']) {
        final File file = File('$directory/$leaf');
        indexes.add(ReleaseIndex(
          path: 'main/binary-$arch/$leaf',
          size: file.lengthSync(),
          md5: dvDigest(file, 'md5'),
          sha1: dvDigest(file, 'sha1'),
          sha256: dvDigest(file, 'sha256'),
        ));
      }
    }
    final String release = releaseFile(
      suite: 'stable',
      component: 'main',
      architectures: aptArchitectures,
      date: DateTime.now().toUtc(),
      files: indexes,
    );
    dvWriteReplacing('${staging.path}/dists/stable/Release', utf8.encode(release));

    // 3. Signatures, then the files clients fetch once.
    await dvGpgSign('${staging.path}/dists/stable/Release', '${staging.path}/dists/stable/Release.gpg', DVSignature.detachedArmored);
    await dvGpgSign('${staging.path}/dists/stable/Release', '${staging.path}/dists/stable/InRelease', DVSignature.clearsigned);
    final ProcessResult exportBinary = Process.runSync('gpg', <String>['--homedir', dvGnupgHome(), '--export', dvRepositoryKeyFingerprint], stdoutEncoding: null);
    dvWriteReplacing('${staging.path}/dartvel.gpg', exportBinary.stdout as List<int>);
    final ProcessResult exportArmored = Process.runSync('gpg', <String>['--homedir', dvGnupgHome(), '--armor', '--export', dvRepositoryKeyFingerprint], stdoutEncoding: null);
    dvWriteReplacing('${staging.path}/dartvel.asc', exportArmored.stdout as List<int>);
    dvWriteReplacing('${staging.path}/dartvel.sources', utf8.encode(sourcesFile(host: host)));

    // 4. Verify the staged state as a client would, before it can be served.
    final int problems = await _verify(staging.path);
    if (problems != 0) throw StateError('the staged repository did not verify; the live repository is unchanged');
    final String published = dvPublishRepository(staging, root);
    stdout.writeln('published $published');
    return 0;
  } on Object catch (error) {
    dvDiscardStaging(staging);
    stderr.writeln('apt repository not published: $error');
    return 1;
  }
}

/// Checks a repository directory the way apt would: both signatures verify
/// against the served key, every index matches the digest in Release, and every
/// package in Packages is present with the stated size and SHA256.
Future<int> _verify(String directory) async {
  int problems = 0;
  void fail(String message) {
    problems++;
    stderr.writeln('verify: $message');
  }

  final String key = '$directory/dartvel.asc';
  for (final MapEntry<String, String?> check in <String, String?>{
    'dists/stable/InRelease': null,
    'dists/stable/Release.gpg': 'dists/stable/Release',
  }.entries) {
    final String? error = await dvGpgVerify(
      publicKey: key,
      signature: '$directory/${check.key}',
      data: check.value == null ? null : '$directory/${check.value}',
    );
    if (error != null) fail(error);
  }
  final File release = File('$directory/dists/stable/Release');
  if (!release.existsSync()) {
    fail('no Release file');
    return problems;
  }
  final RegExp sha = RegExp(r'^ ([0-9a-f]{64}) (\d+) (\S+)$', multiLine: true);
  final String sha256Block = release.readAsStringSync().split('SHA256:\n').last;
  for (final RegExpMatch m in sha.allMatches(sha256Block)) {
    final File index = File('$directory/dists/stable/${m.group(3)}');
    if (!index.existsSync()) {
      fail('Release lists ${m.group(3)}, which is missing');
    } else if (dvDigest(index, 'sha256') != m.group(1) || index.lengthSync() != int.parse(m.group(2)!)) {
      fail('${m.group(3)} does not match its digest in Release');
    }
  }
  for (final String arch in aptArchitectures) {
    final File packages = File('$directory/dists/stable/main/binary-$arch/Packages');
    if (!packages.existsSync()) continue;
    String? filename;
    String? digest;
    int? size;
    for (final String line in <String>[...packages.readAsLinesSync(), '']) {
      if (line.startsWith('Filename: ')) filename = line.substring(10);
      if (line.startsWith('SHA256: ')) digest = line.substring(8);
      if (line.startsWith('Size: ')) size = int.parse(line.substring(6));
      if (line.isEmpty && filename != null) {
        final File deb = File('$directory/$filename');
        if (!deb.existsSync()) {
          fail('Packages ($arch) lists $filename, which is missing');
        } else if (deb.lengthSync() != size || dvDigest(deb, 'sha256') != digest) {
          fail('$filename does not match Packages ($arch)');
        }
        filename = digest = null;
        size = null;
      }
    }
  }
  if (problems == 0) stdout.writeln('verify: signatures, indexes and packages in $directory are consistent');
  return problems;
}
