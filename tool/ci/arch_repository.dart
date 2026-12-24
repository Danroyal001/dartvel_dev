/// Builds and publishes the signed pacman repository (https://arch.dartvel.dev).
///
///     dart tool/ci/arch_repository.dart --pkgs dist/packages/pacman --root /srv/arch.dartvel.dev
///
/// Takes a directory of `<name>-<version>-<release>-<arch>.pkg.tar.zst` files
/// (built by `dartvel build linux --format pacman`), adds them to `x86_64/` and
/// `aarch64/`, signs each new package (a detached `.sig` beside it), rebuilds
/// each architecture's `dartvel.db` with `repo-add` in a throwaway Arch Linux
/// container (pacman is not installed on the build server and must not be),
/// signs the database, verifies the staged state and swaps it in atomically
/// (see repo_publish.dart). The passphrase of the key is read from
/// `DARTVEL_APT_GPG_PASSPHRASE`; signing is done by the host's gpg with the
/// same key as the apt and dnf repositories.
///
/// The `aarch64` directory follows Arch Linux ARM's layout (`<arch>/<repo>.db`
/// and the packages beside it), so the same `Server = .../$arch` line works on
/// both.
///
///     --pkgs <dir>       packages to add (required)
///     --root <dir>       repository root (default /srv/arch.dartvel.dev)
///     --keep <n>         newest versions kept per architecture (default 10)
///     --host <url>       public address (default https://arch.dartvel.dev)
///     --image <image>    container image with repo-add (default archlinux:latest)
///     --verify-only      check the live repository and exit
library;

import 'dart:convert';
import 'dart:io';

import 'repo_publish.dart';

const List<String> archArchitectures = <String>['x86_64', 'aarch64'];

/// The directory for [arch], refusing anything the repository does not serve.
String architectureDirectory(String arch) {
  if (!archArchitectures.contains(arch)) {
    throw ArgumentError.value(arch, 'arch', 'not served; the repository carries ${archArchitectures.join(' and ')}');
  }
  return arch;
}

/// A package file name taken apart: `dartvel-3.50.4-1-x86_64.pkg.tar.zst`.
class PkgFile {
  const PkgFile(this.name, this.version, this.release, this.arch, this.extension);
  final String name;
  final String version;
  final String release;
  final String arch;
  final String extension;

  String get fileName => '$name-$version-$release-$arch.pkg.tar.$extension';
}

/// The parts of [fileName], or null for anything that is not a package
/// (a `.sig`, a database).
PkgFile? parsePkgFileName(String fileName) {
  final RegExpMatch? match = RegExp(r'^(.+)-([^-]+)-([^-]+)-(x86_64|aarch64|any)\.pkg\.tar\.(zst|xz)$').firstMatch(fileName);
  return match == null ? null : PkgFile(match.group(1)!, match.group(2)!, match.group(3)!, match.group(4)!, match.group(5)!);
}

/// pacman's `vercmp` for `[epoch:]version-release`: alternating runs of digits
/// and letters, digits as numbers and newer than letters; a version that ends
/// where the other continues with letters is the newer one (`1.0` after `1.0beta1`).
int compareArchVersions(String a, String b) {
  final (int, String, String) left = _split(a);
  final (int, String, String) right = _split(b);
  if (left.$1 != right.$1) return left.$1.compareTo(right.$1);
  final int byVersion = _compareSegments(left.$2, right.$2);
  if (byVersion != 0) return byVersion;
  if (left.$3.isEmpty || right.$3.isEmpty) return 0;
  return _compareSegments(left.$3, right.$3);
}

(int, String, String) _split(String text) {
  String rest = text;
  int epoch = 0;
  final int colon = rest.indexOf(':');
  if (colon > 0) {
    epoch = int.tryParse(rest.substring(0, colon)) ?? 0;
    rest = rest.substring(colon + 1);
  }
  final int hyphen = rest.lastIndexOf('-');
  return hyphen < 0 ? (epoch, rest, '') : (epoch, rest.substring(0, hyphen), rest.substring(hyphen + 1));
}

int _compareSegments(String a, String b) {
  if (a == b) return 0;
  bool alnum(int c) => (c >= 0x30 && c <= 0x39) || (c >= 0x41 && c <= 0x5a) || (c >= 0x61 && c <= 0x7a);
  bool digit(int c) => c >= 0x30 && c <= 0x39;
  int i = 0;
  int j = 0;
  while (i < a.length && j < b.length) {
    while (i < a.length && !alnum(a.codeUnitAt(i))) {
      i++;
    }
    while (j < b.length && !alnum(b.codeUnitAt(j))) {
      j++;
    }
    if (i >= a.length || j >= b.length) break;
    final bool numeric = digit(a.codeUnitAt(i));
    final int startA = i;
    final int startB = j;
    if (numeric) {
      while (i < a.length && digit(a.codeUnitAt(i))) {
        i++;
      }
      while (j < b.length && digit(b.codeUnitAt(j))) {
        j++;
      }
    } else {
      while (i < a.length && alnum(a.codeUnitAt(i)) && !digit(a.codeUnitAt(i))) {
        i++;
      }
      while (j < b.length && alnum(b.codeUnitAt(j)) && !digit(b.codeUnitAt(j))) {
        j++;
      }
    }
    String left = a.substring(startA, i);
    String right = b.substring(startB, j);
    if (right.isEmpty) return numeric ? 1 : -1;
    if (numeric) {
      left = left.replaceFirst(RegExp(r'^0+'), '');
      right = right.replaceFirst(RegExp(r'^0+'), '');
      if (left.length != right.length) return left.length.compareTo(right.length);
    }
    final int order = left.compareTo(right);
    if (order != 0) return order < 0 ? -1 : 1;
  }
  final bool restA = i < a.length && alnum(a.codeUnitAt(i));
  final bool restB = j < b.length && alnum(b.codeUnitAt(j));
  if (!restA && !restB) return 0;
  // One side has more. More digits is newer; more letters is a pre-release suffix, so older.
  if (restA) return digit(a.codeUnitAt(i)) ? 1 : -1;
  return digit(b.codeUnitAt(j)) ? -1 : 1;
}

/// The package files to delete so that only the newest [keep] of each package
/// and architecture remain. Never fewer than one.
List<String> prunePackages(List<String> fileNames, {required int keep}) {
  final int kept = keep < 1 ? 1 : keep;
  final Map<String, List<PkgFile>> groups = <String, List<PkgFile>>{};
  for (final String fileName in fileNames) {
    final PkgFile? file = parsePkgFileName(fileName);
    if (file != null) groups.putIfAbsent('${file.name}/${file.arch}', () => <PkgFile>[]).add(file);
  }
  final List<String> remove = <String>[];
  for (final List<PkgFile> group in groups.values) {
    group.sort((PkgFile a, PkgFile b) => compareArchVersions('${b.version}-${b.release}', '${a.version}-${a.release}'));
    remove.addAll(group.skip(kept).map((PkgFile f) => f.fileName));
  }
  remove.sort();
  return remove;
}

/// The package files of [fileNames] in the order repo-add must be given them:
/// oldest first by pacman's version order, so the newest of each package is
/// the one its database keeps. repo-add keeps the last version it is handed,
/// and `ls` sorts 3.50.10 before 3.50.9.
List<String> repoAddOrder(List<String> fileNames) {
  final List<PkgFile> files = <PkgFile>[
    for (final String fileName in fileNames)
      if (parsePkgFileName(fileName) case final PkgFile file) file,
  ];
  files.sort((PkgFile a, PkgFile b) {
    final int byName = a.name.compareTo(b.name);
    if (byName != 0) return byName;
    return compareArchVersions('${a.version}-${a.release}', '${b.version}-${b.release}');
  });
  return <String>[for (final PkgFile file in files) file.fileName];
}

/// The block users append to /etc/pacman.conf. The database and every package
/// are checked against the key (`DatabaseRequired`, since the database is signed).
String pacmanConfSnippet({required String host}) => '[dartvel]\n'
    'SigLevel = Required DatabaseRequired\n'
    'Server = $host/\$arch\n';

Future<void> main(List<String> arguments) async => exitCode = await _run(arguments);

Future<int> _run(List<String> arguments) async {
  String? pkgs;
  String root = '/srv/arch.dartvel.dev';
  String host = 'https://arch.dartvel.dev';
  String image = 'archlinux:latest';
  int keep = 10;
  bool verifyOnly = false;
  for (int i = 0; i < arguments.length; i++) {
    switch (arguments[i]) {
      case '--pkgs':
        pkgs = arguments[++i];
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
  if (pkgs == null) {
    stderr.writeln('usage: arch_repository.dart --pkgs <dir> [--root <dir>] [--keep <n>] [--host <url>] [--image <image>]');
    return 64;
  }
  final List<File> incoming = Directory(pkgs).listSync(recursive: true).whereType<File>().where((File f) => parsePkgFileName(f.uri.pathSegments.last) != null).toList();
  if (incoming.isEmpty) {
    stderr.writeln('no .pkg.tar.zst files in $pkgs');
    return 1;
  }

  final Directory staging = dvStageRepository(root, pid: pid);
  try {
    // 1. Each architecture: published packages and their signatures (hard links), then the new ones.
    for (final String arch in archArchitectures) {
      Directory('${staging.path}/$arch').createSync(recursive: true);
      final Directory live = Directory('$root/current/$arch');
      if (live.existsSync()) {
        for (final File file in live.listSync().whereType<File>().where((File f) => RegExp(r'\.pkg\.tar\.(zst|xz)(\.sig)?$').hasMatch(f.path))) {
          final ProcessResult link = Process.runSync('ln', <String>[file.path, '${staging.path}/$arch/${file.uri.pathSegments.last}']);
          if (link.exitCode != 0) throw StateError('could not carry ${file.path}: ${link.stderr}');
        }
      }
    }
    for (final File pkg in incoming) {
      final String name = pkg.uri.pathSegments.last;
      final String arch = architectureDirectory(parsePkgFileName(name)!.arch);
      final String target = '${staging.path}/$arch/$name';
      dvWriteReplacing(target, pkg.readAsBytesSync());
      await dvGpgSign(target, '$target.sig', DVSignature.detachedBinary);
    }
    for (final String arch in archArchitectures) {
      final Directory directory = Directory('${staging.path}/$arch');
      final List<String> names = directory.listSync().whereType<File>().map((File f) => f.uri.pathSegments.last).toList();
      for (final String old in prunePackages(names, keep: keep)) {
        File('${directory.path}/$old').deleteSync();
        final File signature = File('${directory.path}/$old.sig');
        if (signature.existsSync()) signature.deleteSync();
      }
    }

    // 2. The database of each architecture, written by repo-add in a throwaway container.
    // Each architecture's packages are named oldest first (repoAddOrder):
    // repo-add keeps the last version it is given.
    final StringBuffer perArch = StringBuffer();
    for (final String arch in archArchitectures) {
      final Directory directory = Directory('${staging.path}/$arch');
      final List<String> ordered = directory.existsSync()
          ? repoAddOrder(<String>[for (final File f in directory.listSync().whereType<File>()) f.uri.pathSegments.last])
          : const <String>[];
      if (ordered.isEmpty) continue;
      perArch
        ..writeln('cd "/repo/$arch"')
        ..writeln('rm -f dartvel.db* dartvel.files*')
        ..writeln("repo-add --quiet dartvel.db.tar.gz ${ordered.map((String name) => "'$name'").join(' ')}");
    }
    final String script = '''
set -eu
${dvChownBack('/repo')}
$perArch''';
    final Directory scriptDir = Directory.systemTemp.createTempSync('dartvel-arch');
    try {
      File('${scriptDir.path}/run.sh').writeAsStringSync(script);
      final Process docker = await Process.start('docker', <String>[
        'run', '--rm', '-v', '${staging.path}:/repo', '-v', '${scriptDir.path}:/s:ro', image, 'sh', '/s/run.sh',
      ], mode: ProcessStartMode.inheritStdio);
      if (await docker.exitCode != 0) throw StateError('repo-add failed in the container');
    } finally {
      scriptDir.deleteSync(recursive: true);
    }

    // 3. Sign each database; dartvel.db and dartvel.files are symlinks pacman fetches by those names.
    for (final String arch in archArchitectures) {
      final String directory = '${staging.path}/$arch';
      if (!File('$directory/dartvel.db.tar.gz').existsSync()) continue;
      await dvGpgSign('$directory/dartvel.db.tar.gz', '$directory/dartvel.db.tar.gz.sig', DVSignature.detachedBinary);
      // repo-add made dartvel.db a symlink; the web server must serve real files under both names.
      for (final String name in <String>['dartvel.db', 'dartvel.files']) {
        final String source = '$directory/$name.tar.gz';
        if (!File(source).existsSync()) continue;
        final FileSystemEntityType kind = FileSystemEntity.typeSync('$directory/$name', followLinks: false);
        if (kind != FileSystemEntityType.notFound) File('$directory/$name').deleteSync();
        File(source).copySync('$directory/$name');
        if (name == 'dartvel.db') File('$source.sig').copySync('$directory/$name.sig');
      }
    }
    final ProcessResult armored = Process.runSync('gpg', <String>['--homedir', dvGnupgHome(), '--armor', '--export', dvRepositoryKeyFingerprint], stdoutEncoding: null);
    dvWriteReplacing('${staging.path}/dartvel.asc', armored.stdout as List<int>);
    dvWriteReplacing('${staging.path}/dartvel.conf', utf8.encode(pacmanConfSnippet(host: host)));

    // 4. Verify the staged state as a client would, before it can be served.
    if (await _verify(staging.path, image) != 0) {
      throw StateError('the staged repository did not verify; the live repository is unchanged');
    }
    stdout.writeln('published ${dvPublishRepository(staging, root)}');
    return 0;
  } on Object catch (error) {
    dvDiscardStaging(staging);
    stderr.writeln('pacman repository not published: $error');
    return 1;
  }
}

/// Verifies a repository directory: each signature checks against the served
/// key, and every package the database lists is present with the stated
/// SHA256. Returns the number of problems.
Future<int> _verify(String directory, String image) async {
  int problems = 0;
  void fail(String message) {
    problems++;
    stderr.writeln('verify: $message');
  }

  if (!Directory(directory).existsSync()) {
    fail('there is no repository at $directory');
    return problems;
  }
  for (final String arch in archArchitectures) {
    final Directory dir = Directory('$directory/$arch');
    // An architecture with no packages has no database to check.
    if (!dir.existsSync() || !dir.listSync().any((FileSystemEntity e) => parsePkgFileName(e.uri.pathSegments.last) != null)) continue;
    final List<File> signed = dir.listSync().whereType<File>().where((File f) => f.path.endsWith('.sig')).toList();
    for (final File signature in signed) {
      final String data = signature.path.substring(0, signature.path.length - 4);
      if (!File(data).existsSync()) {
        fail('${signature.path} has no file to verify');
        continue;
      }
      final String? error = await dvGpgVerify(publicKey: '$directory/dartvel.asc', signature: signature.path, data: data);
      if (error != null) fail(error);
    }
    for (final File pkg in dir.listSync().whereType<File>().where((File f) => parsePkgFileName(f.uri.pathSegments.last) != null)) {
      if (!File('${pkg.path}.sig').existsSync()) fail('${pkg.uri.pathSegments.last} is not signed');
    }
    if (!File('${dir.path}/dartvel.db.tar.gz').existsSync()) {
      fail('$arch has no dartvel.db.tar.gz');
      continue;
    }
    // The database must list exactly the packages that are present, with their digests.
    final Directory temp = Directory.systemTemp.createTempSync('dartvel-archdb');
    try {
      final ProcessResult unpack = Process.runSync('tar', <String>['-xzf', '${dir.path}/dartvel.db.tar.gz', '-C', temp.path]);
      if (unpack.exitCode != 0) {
        fail('$arch dartvel.db.tar.gz does not unpack: ${unpack.stderr}');
        continue;
      }
      final Set<String> listed = <String>{};
      for (final Directory entry in temp.listSync().whereType<Directory>()) {
        final String desc = File('${entry.path}/desc').readAsStringSync();
        String field(String key) => RegExp('%$key%\\n([^\\n]+)').firstMatch(desc)?.group(1) ?? '';
        final String fileName = field('FILENAME');
        final File pkg = File('${dir.path}/$fileName');
        listed.add(fileName);
        if (!pkg.existsSync()) {
          fail('$arch database lists $fileName, which is missing');
        } else if (dvDigest(pkg, 'sha256') != field('SHA256SUM')) {
          fail('$fileName does not match its checksum in the database');
        }
      }
      // repo-add keeps one entry per package, the newest; older files stay in the directory
      // so they can be downloaded, but the database must name the newest one of each.
      final Map<String, PkgFile> newest = <String, PkgFile>{};
      for (final File pkg in dir.listSync().whereType<File>()) {
        final PkgFile? parsed = parsePkgFileName(pkg.uri.pathSegments.last);
        if (parsed == null) continue;
        final PkgFile? best = newest[parsed.name];
        if (best == null || compareArchVersions('${parsed.version}-${parsed.release}', '${best.version}-${best.release}') > 0) {
          newest[parsed.name] = parsed;
        }
      }
      for (final PkgFile best in newest.values) {
        if (!listed.contains(best.fileName)) fail('${best.fileName} is the newest ${best.name} in the $arch directory but the database does not list it');
      }
    } finally {
      temp.deleteSync(recursive: true);
    }
  }
  if (problems == 0) stdout.writeln('verify: signatures, databases and packages in $directory are consistent');
  return problems;
}
