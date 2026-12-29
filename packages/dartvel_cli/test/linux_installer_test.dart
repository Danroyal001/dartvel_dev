// tool/linux-packages/install.sh, the `curl | sh` installer. It is the one
// piece of this feature that runs before the user trusts anything, so every
// refusal is tested against a real local release server: a tarball changed
// after signing, a checksum line that is missing, a signature by another key,
// a key whose fingerprint is not the pinned one, and no gpg without saying so.
import 'dart:convert';
import 'dart:io';

import 'package:dartvel_cli/src/packaging/package_model.dart';
import 'package:dartvel_cli/src/packaging/tarball_package.dart';
import 'package:test/test.dart';

const String _installer = '../../tool/linux-packages/install.sh';

bool _have(String program) => Process.runSync('which', <String>[program]).exitCode == 0;

class _Release {
  _Release(this.server, this.root, this.fingerprint, this.gnupg);
  final HttpServer server;
  final Directory root;
  final String fingerprint;
  final String gnupg;
  String get url => 'http://127.0.0.1:${server.port}';
}

DVPackageSpec _spec(String version, DVLinuxArch arch) => DVPackageSpec(
  name: 'dartvel',
  version: version,
  arch: arch,
  maintainer: 'Test <t@example.org>',
  summary: 'Test build',
  description: 'Test build.',
  license: 'FSL-1.1-MIT',
  kind: DVPackageKind.cli,
  mainExecutable: '/usr/bin/dartvel',
  sourceDateEpoch: 1765400000,
  entries: <DVPackageEntry>[
    DVPackageEntry.generated('/usr/bin/dartvel', utf8.encode('#!/bin/sh\necho "Dartvel CLI $version (${arch.rpm})"\nif [ -n "\${DV_FAKE_LOG:-}" ]; then echo "\$PWD: \$*" >> "\$DV_FAKE_LOG"; fi\n'), mode: 493),
  ],
);

String _gpg(String home, List<String> args) {
  final ProcessResult result = Process.runSync('gpg', <String>['--homedir', home, '--batch', '--yes', ...args]);
  if (result.exitCode != 0) throw StateError('gpg ${args.join(' ')}: ${result.stderr}');
  return result.stdout as String;
}

Future<_Release> _release(Directory work, {List<String> versions = const <String>['9.9.9'], bool sign = true}) async {
  final String gnupg = '${work.path}/gnupg';
  Directory(gnupg).createSync();
  Process.runSync('chmod', <String>['700', gnupg]);
  _gpg(gnupg, <String>['--pinentry-mode', 'loopback', '--passphrase', '', '--quick-generate-key', 'Test Release <release@example.org>', 'ed25519', 'sign', 'never']);
  final String colons = _gpg(gnupg, <String>['--with-colons', '--fingerprint']);
  final String fingerprint = RegExp(r'^fpr:+([0-9A-F]{40}):', multiLine: true).firstMatch(colons)!.group(1)!;
  final Directory root = Directory('${work.path}/site')..createSync();
  File('${root.path}/dartvel.asc').writeAsStringSync(_gpg(gnupg, <String>['--armor', '--export', fingerprint]));
  for (final String version in versions) {
    final Directory release = Directory('${root.path}/releases/v$version')..createSync(recursive: true);
    for (final DVLinuxArch arch in DVLinuxArch.values) {
      dvWriteTarball(_spec(version, arch), release.path);
    }
    if (sign) {
      _gpg(gnupg, <String>['--pinentry-mode', 'loopback', '--passphrase', '', '--armor', '--detach-sign', '-o', '${release.path}/SHA256SUMS.asc', '${release.path}/SHA256SUMS']);
    }
  }
  File('${root.path}/latest').writeAsStringSync('${versions.last}\n');
  final HttpServer server = await HttpServer.bind('127.0.0.1', 0);
  server.listen((HttpRequest request) async {
    final File file = File('${root.path}${request.uri.path}');
    if (request.uri.path.contains('..') || !file.existsSync()) {
      request.response.statusCode = 404;
    } else {
      await request.response.addStream(file.openRead());
    }
    await request.response.close();
  });
  return _Release(server, root, fingerprint, gnupg);
}

/// A PATH holding only the tools the installer may use, so a missing program
/// is missing for real.
String _limitedPath(Directory work, {required Set<String> without}) {
  final Directory bin = Directory('${work.path}/bin')..createSync();
  for (final String tool in <String>[
    'sh', 'cat', 'sed', 'tr', 'cut', 'grep', 'mkdir', 'rm', 'mv', 'cp', 'chmod', 'mktemp', 'find', 'sort', 'tar', 'gzip', 'uname', 'id',
    'dirname', 'basename', 'curl', 'wget', 'sha256sum', 'shasum', 'gpg', 'head', 'awk', 'printf', 'echo', 'rmdir', 'ln', 'readlink', 'sleep', 'env', 'date', 'touch', 'wc',
  ]) {
    if (without.contains(tool)) continue;
    final ProcessResult found = Process.runSync('which', <String>[tool]);
    if (found.exitCode == 0 && !Link('${bin.path}/$tool').existsSync()) {
      Link('${bin.path}/$tool').createSync((found.stdout as String).trim());
    }
  }
  return bin.path;
}

Future<ProcessResult> _run(
  _Release release,
  Directory work,
  List<String> args, {
  String? fingerprint,
  Set<String> without = const <String>{},
  Map<String, String> extra = const <String, String>{},
}) => Process.run(
  '/bin/sh',
  <String>[_installer, ...args],
  environment: <String, String>{
    'PATH': _limitedPath(work, without: without),
    'HOME': '${work.path}/home',
    'TMPDIR': work.path,
    'DARTVEL_DL_URL': release.url,
    'DARTVEL_KEY_FINGERPRINT': fingerprint ?? release.fingerprint,
    ...extra,
  },
  includeParentEnvironment: false,
);

void main() {
  late Directory work;
  late _Release release;
  final bool ready = _have('gpg') && _have('curl');

  setUp(() async {
    work = Directory.systemTemp.createTempSync('installer_test');
    Directory('${work.path}/home').createSync();
    if (ready) release = await _release(work, versions: <String>['9.9.8', '9.9.9']);
  });
  tearDown(() async {
    if (ready) await release.server.close(force: true);
    work.deleteSync(recursive: true);
  });

  test('installs the latest release into ~/.local, verified, and the program runs', () async {
    if (!ready) return markTestSkipped('needs gpg and curl');
    final ProcessResult result = await _run(release, work, <String>[]);
    expect(result.exitCode, 0, reason: '${result.stdout}${result.stderr}');
    expect(result.stdout, contains('9.9.9'));
    expect(result.stdout, contains('Good signature'));
    final ProcessResult run = await Process.run('${work.path}/home/.local/bin/dartvel', <String>[]);
    expect(run.stdout, contains('Dartvel CLI 9.9.9'));
    expect(result.stdout, contains('PATH'));
  });

  test('--version installs that release, not the latest', () async {
    if (!ready) return markTestSkipped('needs gpg and curl');
    final ProcessResult result = await _run(release, work, <String>['--version', '9.9.8']);
    expect(result.exitCode, 0, reason: '${result.stdout}${result.stderr}');
    expect((await Process.run('${work.path}/home/.local/bin/dartvel', <String>[])).stdout, contains('9.9.8'));
  });

  test('--prefix chooses the folder, and --uninstall removes what was installed there', () async {
    if (!ready) return markTestSkipped('needs gpg and curl');
    final String prefix = '${work.path}/opt';
    expect((await _run(release, work, <String>['--prefix', prefix])).exitCode, 0);
    expect(File('$prefix/bin/dartvel').existsSync(), isTrue);
    final ProcessResult gone = await _run(release, work, <String>['--uninstall', '--prefix', prefix]);
    expect(gone.exitCode, 0, reason: '${gone.stdout}${gone.stderr}');
    expect(File('$prefix/bin/dartvel').existsSync(), isFalse);
  });

  test('a tarball changed after the release was signed is refused and nothing is installed', () async {
    if (!ready) return markTestSkipped('needs gpg and curl');
    final File tarball = File('${release.root.path}/releases/v9.9.9/dartvel-9.9.9-linux-${DVLinuxArch.host.rpm}.tar.gz');
    tarball.writeAsBytesSync(<int>[...tarball.readAsBytesSync(), 0]);
    final ProcessResult result = await _run(release, work, <String>[]);
    expect(result.exitCode, isNot(0));
    expect(result.stderr, contains('checksum'));
    expect(File('${work.path}/home/.local/bin/dartvel').existsSync(), isFalse);
  });

  test('a release whose SHA256SUMS has no line for this tarball is refused', () async {
    if (!ready) return markTestSkipped('needs gpg and curl');
    final File sums = File('${release.root.path}/releases/v9.9.9/SHA256SUMS');
    sums.writeAsStringSync('${'0' * 64}  something-else.tar.gz\n');
    _gpg(release.gnupg, <String>['--pinentry-mode', 'loopback', '--passphrase', '', '--armor', '--detach-sign', '-o', '${sums.path}.asc', sums.path]);
    final ProcessResult result = await _run(release, work, <String>[]);
    expect(result.exitCode, isNot(0));
    expect(result.stderr, contains('no checksum'));
  });

  test('a SHA256SUMS signed by a different key is refused', () async {
    if (!ready) return markTestSkipped('needs gpg and curl');
    final String other = '${work.path}/other';
    Directory(other).createSync();
    Process.runSync('chmod', <String>['700', other]);
    _gpg(other, <String>['--pinentry-mode', 'loopback', '--passphrase', '', '--quick-generate-key', 'Other <o@example.org>', 'ed25519', 'sign', 'never']);
    final String sums = '${release.root.path}/releases/v9.9.9/SHA256SUMS';
    _gpg(other, <String>['--pinentry-mode', 'loopback', '--passphrase', '', '--armor', '--detach-sign', '-o', '$sums.asc', sums]);
    final ProcessResult result = await _run(release, work, <String>[]);
    expect(result.exitCode, isNot(0));
    expect(result.stderr, contains('signature'));
    expect(File('${work.path}/home/.local/bin/dartvel').existsSync(), isFalse);
  });

  test('a published key whose fingerprint is not the pinned one is refused before it is used', () async {
    if (!ready) return markTestSkipped('needs gpg and curl');
    final ProcessResult result = await _run(release, work, <String>[], fingerprint: 'A' * 40);
    expect(result.exitCode, isNot(0));
    expect(result.stderr, contains('fingerprint'));
  });

  test('without gpg it refuses and names --no-verify; with --no-verify it still checks the checksum', () async {
    if (!ready) return markTestSkipped('needs gpg and curl');
    final ProcessResult refused = await _run(release, work, <String>[], without: <String>{'gpg'});
    expect(refused.exitCode, isNot(0));
    expect(refused.stderr, contains('--no-verify'));
    expect(File('${work.path}/home/.local/bin/dartvel').existsSync(), isFalse);
    final ProcessResult allowed = await _run(release, work, <String>['--no-verify'], without: <String>{'gpg'});
    expect(allowed.exitCode, 0, reason: '${allowed.stdout}${allowed.stderr}');
    expect(allowed.stdout, contains('NOT verified'));
    final File tarball = File('${release.root.path}/releases/v9.9.9/dartvel-9.9.9-linux-${DVLinuxArch.host.rpm}.tar.gz');
    tarball.writeAsBytesSync(<int>[...tarball.readAsBytesSync(), 0]);
    Directory('${work.path}/home/.local').deleteSync(recursive: true);
    final ProcessResult tampered = await _run(release, work, <String>['--no-verify'], without: <String>{'gpg'});
    expect(tampered.exitCode, isNot(0));
    expect(tampered.stderr, contains('checksum'));
  });

  test('works with wget when curl is absent', () async {
    if (!ready || !_have('wget')) return markTestSkipped('needs gpg and wget');
    final ProcessResult result = await _run(release, work, <String>[], without: <String>{'curl'});
    expect(result.exitCode, 0, reason: '${result.stdout}${result.stderr}');
  });

  test('an architecture with no build is refused with the list of what exists', () async {
    if (!ready) return markTestSkipped('needs gpg and curl');
    final Directory bin = Directory('${work.path}/fake')..createSync();
    File('${bin.path}/uname').writeAsStringSync('#!/bin/sh\necho riscv64\n');
    Process.runSync('chmod', <String>['755', '${bin.path}/uname']);
    final ProcessResult result = await Process.run(
      '/bin/sh',
      <String>[_installer],
      environment: <String, String>{
        'PATH': '${bin.path}:${_limitedPath(work, without: <String>{'uname'})}',
        'HOME': '${work.path}/home',
        'DARTVEL_DL_URL': release.url,
        'DARTVEL_KEY_FINGERPRINT': release.fingerprint,
      },
      includeParentEnvironment: false,
    );
    expect(result.exitCode, isNot(0));
    expect(result.stderr, contains('riscv64'));
    expect(result.stderr, contains('x86_64'));
  });

  // The mapping from what `uname -m` says to the build that runs here. Every
  // spelling of the two architectures a server is sold with lands on its
  // build: a wrong mapping installs a binary that cannot execute, and the
  // first sign is "Exec format error" on a server nobody is watching.
  for (final (String machine, String build) in <(String, String)>[
    ('x86_64', 'x86_64'),
    ('amd64', 'x86_64'),
    ('aarch64', 'aarch64'),
    ('arm64', 'aarch64'),
  ]) {
    test('uname -m $machine installs the $build build', () async {
      if (!ready) return markTestSkipped('needs gpg and curl');
      final Directory bin = Directory('${work.path}/fake')..createSync();
      File('${bin.path}/uname').writeAsStringSync(
        '#!/bin/sh\ncase "\$1" in -m) echo $machine;; *) echo Linux;; esac\n',
      );
      Process.runSync('chmod', <String>['755', '${bin.path}/uname']);
      final ProcessResult result = await Process.run(
        '/bin/sh',
        <String>[_installer],
        environment: <String, String>{
          'PATH': '${bin.path}:${_limitedPath(work, without: <String>{'uname'})}',
          'HOME': '${work.path}/home',
          'TMPDIR': work.path,
          'DARTVEL_DL_URL': release.url,
          'DARTVEL_KEY_FINGERPRINT': release.fingerprint,
        },
        includeParentEnvironment: false,
      );
      expect(result.exitCode, 0, reason: '${result.stdout}${result.stderr}');
      final ProcessResult run = await Process.run('${work.path}/home/.local/bin/dartvel', <String>[]);
      expect(run.stdout, contains('Dartvel CLI 9.9.9 ($build)'));
    });
  }

  test('--provision runs dartvel infra provision --local in the project, with '
      'the CLI it just installed', () async {
    if (!ready) return markTestSkipped('needs gpg and curl');
    final Directory project = Directory('${work.path}/shop')..createSync();
    File('${project.path}/pubspec.yaml').writeAsStringSync('name: shop\n');
    final String log = '${work.path}/calls.log';
    final ProcessResult result = await _run(
      release,
      work,
      <String>['--prefix', '${work.path}/opt', '--provision', 'production', '--project', project.path],
      extra: <String, String>{'DV_FAKE_LOG': log},
    );
    expect(result.exitCode, 0, reason: '${result.stdout}${result.stderr}');
    expect(File(log).readAsStringSync().trim(), '${project.path}: infra provision production --local');
  });

  test('--provision refuses a folder with no pubspec.yaml before installing '
      'anything', () async {
    if (!ready) return markTestSkipped('needs gpg and curl');
    final ProcessResult result = await _run(
      release,
      work,
      <String>['--provision', 'production', '--project', '${work.path}/nowhere'],
    );
    expect(result.exitCode, isNot(0));
    expect(result.stderr, contains('pubspec.yaml'));
    expect(Directory('${work.path}/home/.local').existsSync(), isFalse);
  });

  test('--help prints usage and installs nothing', () async {
    if (!ready) return markTestSkipped('needs gpg and curl');
    final ProcessResult result = await _run(release, work, <String>['--help']);
    expect(result.exitCode, 0);
    expect(result.stdout, contains('--no-verify'));
    expect(Directory('${work.path}/home/.local').existsSync(), isFalse);
  });
}
