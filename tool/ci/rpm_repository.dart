/// Builds and publishes the signed dnf/yum/zypper repository (https://rpm.dartvel.dev).
///
///     dart tool/ci/rpm_repository.dart --rpms dist/packages/rpm --root /srv/rpm.dartvel.dev
///
/// Takes a directory of `<name>-<version>-<release>.<arch>.rpm` files (built by
/// `dartvel build linux --format rpm`), adds them to `x86_64/` and `aarch64/`,
/// signs each new package, rebuilds each architecture's repodata, signs
/// `repomd.xml`, verifies the staged state and swaps it in atomically (see
/// repo_publish.dart).
///
/// `rpm` and `createrepo_c` are not installed on the build server and must not
/// be: signing and indexing run in a throwaway Fedora container that is handed
/// a copy of the key ring and the passphrase as read-only mounts, both deleted
/// afterwards. The passphrase of the key is read from `DARTVEL_APT_GPG_PASSPHRASE`.
///
///     --rpms <dir>       packages to add (required)
///     --root <dir>       repository root (default /srv/rpm.dartvel.dev)
///     --keep <n>         newest versions kept per architecture (default 10)
///     --host <url>       public address (default https://rpm.dartvel.dev)
///     --image <image>    container image with dnf (default fedora:latest)
///     --verify-only      check the live repository and exit
library;

import 'dart:convert';
import 'dart:io';

import 'repo_publish.dart';

/// The architecture directories the repository serves.
const List<String> rpmArchitectures = <String>['x86_64', 'aarch64'];

/// The directory for [arch], refusing anything the repository does not serve
/// (`noarch` and `src` packages have no home here yet).
String architectureDirectory(String arch) {
  if (!rpmArchitectures.contains(arch)) {
    throw ArgumentError.value(arch, 'arch', 'not served; the repository carries ${rpmArchitectures.join(' and ')}');
  }
  return arch;
}

/// A package file name taken apart: `dartvel-3.50.4-1.x86_64.rpm`.
class RpmFile {
  const RpmFile(this.name, this.version, this.release, this.arch);
  final String name;
  final String version;
  final String release;
  final String arch;
}

/// The parts of [fileName], or null for anything that is not a binary package.
RpmFile? parseRpmFileName(String fileName) {
  final RegExpMatch? match = RegExp(r'^(.+)-([^-]+)-([^-]+)\.([A-Za-z0-9_]+)\.rpm$').firstMatch(fileName);
  if (match == null || match.group(4) == 'src' || match.group(4) == 'nosrc') return null;
  return RpmFile(match.group(1)!, match.group(2)!, match.group(3)!, match.group(4)!);
}

/// rpm's `rpmvercmp`: alternating runs of digits and letters; digits compare as
/// numbers and beat letters; `~` sorts before everything, even the end; `^`
/// sorts after the end but before any other continuation.
int compareRpmVersions(String a, String b) {
  if (a == b) return 0;
  bool alnum(int c) => (c >= 0x30 && c <= 0x39) || (c >= 0x41 && c <= 0x5a) || (c >= 0x61 && c <= 0x7a);
  bool digit(int c) => c >= 0x30 && c <= 0x39;
  int i = 0;
  int j = 0;
  while (i < a.length || j < b.length) {
    while (i < a.length && !alnum(a.codeUnitAt(i)) && a[i] != '~' && a[i] != '^') {
      i++;
    }
    while (j < b.length && !alnum(b.codeUnitAt(j)) && b[j] != '~' && b[j] != '^') {
      j++;
    }
    final bool tildeA = i < a.length && a[i] == '~';
    final bool tildeB = j < b.length && b[j] == '~';
    if (tildeA || tildeB) {
      if (!tildeA) return 1;
      if (!tildeB) return -1;
      i++;
      j++;
      continue;
    }
    final bool caretA = i < a.length && a[i] == '^';
    final bool caretB = j < b.length && b[j] == '^';
    if (caretA || caretB) {
      if (i >= a.length) return -1;
      if (j >= b.length) return 1;
      if (!caretA) return 1;
      if (!caretB) return -1;
      i++;
      j++;
      continue;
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
    if (right.isEmpty) return numeric ? 1 : -1; // numbers beat letters
    if (numeric) {
      left = left.replaceFirst(RegExp(r'^0+'), '');
      right = right.replaceFirst(RegExp(r'^0+'), '');
      if (left.length != right.length) return left.length.compareTo(right.length);
    }
    final int order = left.compareTo(right);
    if (order != 0) return order < 0 ? -1 : 1;
  }
  if (i >= a.length && j >= b.length) return 0;
  return i >= a.length ? -1 : 1;
}

/// The package files to delete so that only the newest [keep] of each package
/// and architecture remain (version first, then release). Never fewer than one.
List<String> pruneOldRpms(List<String> fileNames, {required int keep}) {
  final int kept = keep < 1 ? 1 : keep;
  final Map<String, List<RpmFile>> groups = <String, List<RpmFile>>{};
  for (final String fileName in fileNames) {
    final RpmFile? file = parseRpmFileName(fileName);
    if (file != null) groups.putIfAbsent('${file.name}/${file.arch}', () => <RpmFile>[]).add(file);
  }
  final List<String> remove = <String>[];
  for (final List<RpmFile> group in groups.values) {
    group.sort((RpmFile a, RpmFile b) {
      final int byVersion = compareRpmVersions(b.version, a.version);
      return byVersion != 0 ? byVersion : compareRpmVersions(b.release, a.release);
    });
    for (final RpmFile old in group.skip(kept)) {
      remove.add('${old.name}-${old.version}-${old.release}.${old.arch}.rpm');
    }
  }
  remove.sort();
  return remove;
}

/// The yum repository file users put in /etc/yum.repos.d/dartvel.repo. Both
/// the packages and the repository metadata are checked against the key.
String repoFile({required String host}) => '[dartvel]\n'
    'name=Dartvel\n'
    'baseurl=$host/\$basearch\n'
    'enabled=1\n'
    'gpgcheck=1\n'
    'repo_gpgcheck=1\n'
    'gpgkey=$host/dartvel.asc\n';

Future<void> main(List<String> arguments) async => exitCode = await _run(arguments);

Future<int> _run(List<String> arguments) async {
  String? rpms;
  String root = '/srv/rpm.dartvel.dev';
  String host = 'https://rpm.dartvel.dev';
  String image = 'fedora:latest';
  int keep = 10;
  bool verifyOnly = false;
  for (int i = 0; i < arguments.length; i++) {
    switch (arguments[i]) {
      case '--rpms':
        rpms = arguments[++i];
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
  if (rpms == null) {
    stderr.writeln('usage: rpm_repository.dart --rpms <dir> [--root <dir>] [--keep <n>] [--host <url>] [--image <image>]');
    return 64;
  }
  final List<File> incoming = Directory(rpms).listSync(recursive: true).whereType<File>().where((File f) => parseRpmFileName(f.uri.pathSegments.last) != null).toList();
  if (incoming.isEmpty) {
    stderr.writeln('no .rpm files in $rpms');
    return 1;
  }

  final Directory staging = dvStageRepository(root, pid: pid);
  final Directory secrets = Directory.systemTemp.createTempSync('dartvel-rpm-secrets');
  try {
    // 1. Each architecture: the packages already published (hard links), then the new ones.
    final Set<String> fresh = <String>{};
    for (final String arch in rpmArchitectures) {
      Directory('${staging.path}/$arch').createSync(recursive: true);
      final Directory live = Directory('$root/current/$arch');
      if (live.existsSync()) {
        for (final File file in live.listSync().whereType<File>().where((File f) => f.path.endsWith('.rpm'))) {
          final ProcessResult link = Process.runSync('ln', <String>[file.path, '${staging.path}/$arch/${file.uri.pathSegments.last}']);
          if (link.exitCode != 0) throw StateError('could not carry ${file.path}: ${link.stderr}');
        }
      }
    }
    for (final File rpm in incoming) {
      final String name = rpm.uri.pathSegments.last;
      final String arch = architectureDirectory(parseRpmFileName(name)!.arch);
      dvWriteReplacing('${staging.path}/$arch/$name', rpm.readAsBytesSync());
      fresh.add('$arch/$name');
    }
    for (final String arch in rpmArchitectures) {
      final Directory directory = Directory('${staging.path}/$arch');
      final List<String> names = directory.listSync().whereType<File>().map((File f) => f.uri.pathSegments.last).toList();
      for (final String old in pruneOldRpms(names, keep: keep)) {
        File('${directory.path}/$old').deleteSync();
        fresh.remove('$arch/$old');
      }
    }

    // 2. Sign the new packages and write each architecture's repodata, in one throwaway container.
    await Process.run('chmod', <String>['700', secrets.path]);
    final String passphraseFile = '${secrets.path}/pp';
    File(passphraseFile).writeAsStringSync(dvGpgPassphrase());
    await Process.run('chmod', <String>['600', passphraseFile]);
    final ProcessResult copy = Process.runSync('cp', <String>['-a', dvGnupgHome(), '${secrets.path}/gnupg']);
    if (copy.exitCode != 0) throw StateError('could not copy the key ring: ${copy.stderr}');
    // gpg-agent sockets and lock files from the host's own session must not travel.
    Process.runSync('sh', <String>['-c', 'rm -f "${secrets.path}"/gnupg/S.* "${secrets.path}"/gnupg/*.lock "${secrets.path}"/gnupg/.#*']);
    final String script = '''
set -eu
${dvChownBack('/repo')}
dnf -y -q install rpm-sign createrepo_c gnupg2 >/dev/null
cd /repo
for rpm in \$(cat /secrets/new); do
  rpmsign --define "_gpg_name $dvRepositoryKeyFingerprint" \\
          --define "_gpg_path /secrets/gnupg" \\
          --define "_gpg_sign_cmd_extra_args --pinentry-mode loopback --passphrase-file /secrets/pp" \\
          --addsign "\$rpm"
done
for arch in x86_64 aarch64; do
  createrepo_c --quiet --update --compress-type gz --general-compress-type gz "\$arch"
done
''';
    File('${secrets.path}/new').writeAsStringSync('${fresh.join('\n')}\n');
    File('${secrets.path}/run.sh').writeAsStringSync(script);
    final int signed = await _docker(<String>[
      'run', '--rm',
      '-v', '${staging.path}:/repo',
      '-v', '${secrets.path}:/secrets',
      image, 'sh', '/secrets/run.sh',
    ]);
    if (signed != 0) throw StateError('signing or indexing in the container failed');

    // 3. repomd.xml signature (the host's gpg, same key), key files, repo file.
    for (final String arch in rpmArchitectures) {
      await dvGpgSign('${staging.path}/$arch/repodata/repomd.xml', '${staging.path}/$arch/repodata/repomd.xml.asc', DVSignature.detachedArmored);
    }
    final ProcessResult armored = Process.runSync('gpg', <String>['--homedir', dvGnupgHome(), '--armor', '--export', dvRepositoryKeyFingerprint], stdoutEncoding: null);
    dvWriteReplacing('${staging.path}/dartvel.asc', armored.stdout as List<int>);
    dvWriteReplacing('${staging.path}/dartvel.repo', utf8.encode(repoFile(host: host)));

    // 4. Verify the staged state as a client would, before it can be served.
    if (await _verify(staging.path, image) != 0) {
      throw StateError('the staged repository did not verify; the live repository is unchanged');
    }
    stdout.writeln('published ${dvPublishRepository(staging, root)}');
    return 0;
  } on Object catch (error) {
    dvDiscardStaging(staging);
    stderr.writeln('rpm repository not published: $error');
    return 1;
  } finally {
    // The secret key ring copy and the passphrase file: never left behind.
    Process.runSync('sh', <String>['-c', 'shred -u "${secrets.path}/pp" 2>/dev/null; rm -rf "${secrets.path}"']);
  }
}

Future<int> _docker(List<String> arguments) async {
  final Process process = await Process.start('docker', arguments, mode: ProcessStartMode.inheritStdio);
  return process.exitCode;
}

/// Verifies a repository directory the way dnf would: each repomd.xml.asc
/// verifies against the served key, each file repomd.xml lists is present with
/// its checksum, and every package is signed by that key and intact
/// (`rpm --checksig` in a container that imported only the served key).
/// Returns the number of problems.
Future<int> _verify(String directory, String image) async {
  int problems = 0;
  void fail(String message) {
    problems++;
    stderr.writeln('verify: $message');
  }

  for (final String arch in rpmArchitectures) {
    final File repomd = File('$directory/$arch/repodata/repomd.xml');
    if (!repomd.existsSync()) {
      fail('$arch has no repodata/repomd.xml');
      continue;
    }
    final String? error = await dvGpgVerify(
      publicKey: '$directory/dartvel.asc',
      signature: '$directory/$arch/repodata/repomd.xml.asc',
      data: repomd.path,
    );
    if (error != null) fail(error);
    final String xml = repomd.readAsStringSync();
    for (final RegExpMatch m in RegExp(r'<checksum type="sha256">([0-9a-f]{64})</checksum>\s*<open-checksum[^>]*>[0-9a-f]+</open-checksum>\s*<location href="([^"]+)"').allMatches(xml)) {
      final File file = File('$directory/$arch/${m.group(2)}');
      if (!file.existsSync()) {
        fail('$arch repomd.xml lists ${m.group(2)}, which is missing');
      } else if (dvDigest(file, 'sha256') != m.group(1)) {
        fail('$arch ${m.group(2)} does not match its checksum in repomd.xml');
      }
    }
  }
  final String script = '''
set -u
rpm --import /repo/dartvel.asc
bad=0
for f in /repo/x86_64/*.rpm /repo/aarch64/*.rpm; do
  [ -e "\$f" ] || continue
  out=\$(rpm --checksig "\$f" 2>&1)
  case "\$out" in
    *"digests signatures OK"*) echo "ok   \$out" ;;
    *) echo "BAD  \$out"; bad=1 ;;
  esac
done
exit \$bad
''';
  final Directory temp = Directory.systemTemp.createTempSync('dartvel-rpm-verify');
  try {
    File('${temp.path}/verify.sh').writeAsStringSync(script);
    final ProcessResult result = await Process.run('docker', <String>[
      'run', '--rm', '-v', '${File(directory).resolveSymbolicLinksSync()}:/repo:ro', '-v', '${temp.path}:/v:ro', image, 'sh', '/v/verify.sh',
    ]);
    stdout.write(result.stdout);
    if (result.exitCode != 0) fail('a package is unsigned, signed by another key, or damaged:\n${result.stderr}');
  } finally {
    temp.deleteSync(recursive: true);
  }
  if (problems == 0) stdout.writeln('verify: repomd signatures, repodata and package signatures in $directory are consistent');
  return problems;
}
