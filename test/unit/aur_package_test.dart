// The AUR package text (tool/ci/aur_package.dart).
//
// The AUR builds the package on the user's machine from these two files, so a
// wrong digest or a wrong source URL is a failed install for everyone who runs
// `yay -S dartvel-bin`, and the AUR cannot be corrected the way a file on our
// own host can once users hold a cached copy. The files are therefore checked
// by makepkg itself in an Arch container where docker is available.
import 'dart:io';

import 'package:test/test.dart';

import '../../tool/ci/aur_package.dart';

const String _sums = '''
aba8e13c7607791edc74549827f44ecc0e14b52067bba7b0f839eb3a99007675  dartvel-linux-amd64
7d082ca19740ae1cec75c020637af70b308f52d86b8a498b9a84264a2217fe3d  dartvel-linux-arm64
''';
final String _licenseSha = 'c' * 64;

AurRelease _release({String version = '3.50.4', int release = 1, List<String>? architectures}) => AurRelease(
  version: version,
  release: release,
  sha256ByArchitecture: parseSha256Sums(_sums, architectures: architectures ?? <String>['x86_64', 'aarch64']),
  licenseSha256: _licenseSha,
);

void main() {
  group('parseSha256Sums', () {
    test('maps the release assets to Arch architectures', () {
      expect(parseSha256Sums(_sums, architectures: <String>['x86_64', 'aarch64']), <String, String>{
        'x86_64': 'aba8e13c7607791edc74549827f44ecc0e14b52067bba7b0f839eb3a99007675',
        'aarch64': '7d082ca19740ae1cec75c020637af70b308f52d86b8a498b9a84264a2217fe3d',
      });
    });
    test('a requested architecture the release does not carry is refused, not skipped', () {
      expect(
        () => parseSha256Sums('aba8e13c7607791edc74549827f44ecc0e14b52067bba7b0f839eb3a99007675  dartvel-linux-amd64\n',
            architectures: <String>['x86_64', 'aarch64']),
        throwsA(isA<FormatException>().having((FormatException e) => e.message, 'message', contains('dartvel-linux-arm64'))),
      );
    });
    test('a digest that is not 64 hex characters is refused', () {
      expect(
        () => parseSha256Sums('abc  dartvel-linux-amd64\n', architectures: <String>['x86_64']),
        throwsFormatException,
      );
    });
    test('architectures can be limited', () {
      expect(parseSha256Sums(_sums, architectures: <String>['x86_64']).keys, <String>['x86_64']);
    });
  });

  group('aurPkgbuild', () {
    final String pkgbuild = aurPkgbuild(_release());
    test('names the package and its version', () {
      expect(pkgbuild, contains('pkgname=dartvel-bin\n'));
      expect(pkgbuild, contains('pkgver=3.50.4\n'));
      expect(pkgbuild, contains('pkgrel=1\n'));
      expect(pkgbuild, startsWith('# Maintainer: SigmaDev Digital Ltd <danroyaleffiong@gmail.com>\n'));
    });
    test('takes the release binaries from the GitHub release, with their digests', () {
      expect(
        pkgbuild,
        contains(
          'source_x86_64=("dartvel-\$pkgver-x86_64::https://github.com/Danroyal001/dartvel_dev/releases/download/v\${_tag}/dartvel-linux-amd64")\n',
        ),
      );
      expect(
        pkgbuild,
        contains(
          'source_aarch64=("dartvel-\$pkgver-aarch64::https://github.com/Danroyal001/dartvel_dev/releases/download/v\${_tag}/dartvel-linux-arm64")\n',
        ),
      );
      expect(pkgbuild, contains("sha256sums_x86_64=('aba8e13c7607791edc74549827f44ecc0e14b52067bba7b0f839eb3a99007675')\n"));
      expect(pkgbuild, contains("sha256sums_aarch64=('7d082ca19740ae1cec75c020637af70b308f52d86b8a498b9a84264a2217fe3d')\n"));
    });
    test('ships the licence text, which Arch requires for a licence it does not carry', () {
      expect(pkgbuild, contains("license=('LicenseRef-FSL-1.1-MIT')\n"));
      expect(pkgbuild, contains('raw.githubusercontent.com/Danroyal001/dartvel_dev/v\${_tag}/LICENSE'));
      expect(pkgbuild, contains("sha256sums=('$_licenseSha')\n"));
      expect(pkgbuild, contains(r'install -Dm644 "$srcdir/LICENSE-$pkgver" "$pkgdir/usr/share/licenses/$pkgname/LICENSE"'));
    });
    test('depends on glibc 2.34 and gcc-libs, replaces the source-built name', () {
      expect(pkgbuild, contains("depends=('glibc>=2.34' 'gcc-libs')\n"));
      expect(pkgbuild, contains("provides=('dartvel')\n"));
      expect(pkgbuild, contains("conflicts=('dartvel')\n"));
    });
    test('installs the binary as /usr/bin/dartvel', () {
      expect(pkgbuild, contains(r'install -Dm755 "$srcdir/dartvel-$pkgver-$CARCH" "$pkgdir/usr/bin/dartvel"'));
    });
    test('does not strip a shell launcher', () {
      expect(pkgbuild, contains("options=('!strip' '!debug')\n"));
    });
    test('one architecture only when asked', () {
      final String only = aurPkgbuild(_release(architectures: <String>['x86_64']));
      expect(only, contains("arch=('x86_64')\n"));
      expect(only, isNot(contains('aarch64')));
    });
    test('a pre-release gets a pacman version and keeps its tag in the URL', () {
      final String beta = aurPkgbuild(_release(version: '3.51.0-beta.1'));
      expect(beta, contains('_tag=3.51.0-beta.1\n'));
      expect(beta, contains('pkgver=3.51.0beta.1\n'));
    });
  });

  group('aurSrcinfo', () {
    final String srcinfo = aurSrcinfo(_release());
    test('is the pkgbase block then the pkgname block, tab indented', () {
      expect(srcinfo, startsWith('pkgbase = dartvel-bin\n\tpkgdesc = '));
      expect(srcinfo, contains('\n\tpkgver = 3.50.4\n\tpkgrel = 1\n'));
      expect(srcinfo, endsWith('\npkgname = dartvel-bin\n'));
    });
    test('has expanded sources and the digests, arch-specific ones after the common ones', () {
      expect(
        srcinfo,
        contains(
          '\tsource_x86_64 = dartvel-3.50.4-x86_64::https://github.com/Danroyal001/dartvel_dev/releases/download/v3.50.4/dartvel-linux-amd64\n',
        ),
      );
      expect(srcinfo, contains('\tsha256sums_x86_64 = aba8e13c7607791edc74549827f44ecc0e14b52067bba7b0f839eb3a99007675\n'));
      expect(srcinfo.indexOf('\tsha256sums = '), lessThan(srcinfo.indexOf('\tsource_x86_64 = ')));
    });
    test('lists both architectures, dependencies and conflicts', () {
      expect(srcinfo, contains('\tarch = x86_64\n\tarch = aarch64\n'));
      expect(srcinfo, contains('\tdepends = glibc>=2.34\n\tdepends = gcc-libs\n'));
      expect(srcinfo, contains('\tprovides = dartvel\n'));
      expect(srcinfo, contains('\tconflicts = dartvel\n'));
    });
  });

  group('makepkg in an Arch container', () {
    test('accepts the files, agrees on .SRCINFO, verifies digests and refuses a wrong one', () {
      final bool dockerOk = Process.runSync('docker', <String>['image', 'inspect', 'archlinux:latest']).exitCode == 0;
      final File sums = File('${Platform.environment['HOME']}/wt-scratch-apt/dl/SHA256SUMS');
      if (!dockerOk || !sums.existsSync()) {
        markTestSkipped('needs docker, archlinux:latest and the v3.50.4 SHA256SUMS in ~/wt-scratch-apt/dl');
        return;
      }
      final Directory work = Directory.systemTemp.createTempSync('aur_test');
      addTearDown(() {
        final String uid = (Process.runSync('id', <String>['-u']).stdout as String).trim();
        Process.runSync('docker', <String>['run', '--rm', '-v', '${work.path}:/work', 'archlinux:latest', 'chown', '-R', uid, '/work']);
        work.deleteSync(recursive: true);
      });
      final ProcessResult license = Process.runSync('curl', <String>[
        '-fsSL', '-o', '${work.path}/LICENSE',
        'https://raw.githubusercontent.com/Danroyal001/dartvel_dev/v3.50.4/LICENSE',
      ]);
      expect(license.exitCode, 0, reason: '${license.stderr}');
      final AurRelease release = AurRelease(
        version: '3.50.4',
        release: 1,
        sha256ByArchitecture: parseSha256Sums(sums.readAsStringSync(), architectures: <String>['x86_64']),
        licenseSha256: sha256OfFile('${work.path}/LICENSE'),
      );
      File('${work.path}/PKGBUILD').writeAsStringSync(aurPkgbuild(release));
      File('${work.path}/.SRCINFO.expected').writeAsStringSync(aurSrcinfo(release));
      File('${work.path}/wrong').writeAsStringSync(
        aurPkgbuild(release).replaceFirst(RegExp(r"sha256sums_x86_64=\('[0-9a-f]{64}'\)"), "sha256sums_x86_64=('${'0' * 64}')"),
      );
      final ProcessResult run = Process.runSync('docker', <String>[
        'run', '--rm', '-v', '${work.path}:/work', 'archlinux:latest', 'bash', '-ec', r'''
pacman -Sy --noconfirm fakeroot >/dev/null 2>&1
useradd -m builder
chown -R builder /work
su builder -c 'cd /work && makepkg --printsrcinfo > .SRCINFO.actual'
[ "$(cat /work/.SRCINFO.expected)" = "$(cat /work/.SRCINFO.actual)" ] || { echo SRCINFO-DIFFERS; cat /work/.SRCINFO.actual; exit 1; }
echo SRCINFO-AGREES
su builder -c 'cd /work && makepkg --noconfirm -f > build.log 2>&1'
grep -E "Validating source|Passed|Making package|Finished" /work/build.log
echo BUILD-OK
ls /work/*.pkg.tar.zst
pacman -U --noconfirm /work/dartvel-bin-*.pkg.tar.zst >/dev/null 2>&1
su builder -c 'dartvel --version'
pacman -Qi dartvel-bin | grep -E "^(Name|Version|Licenses|Depends On|Provides|Conflicts With)"
test -s /usr/share/licenses/dartvel-bin/LICENSE
echo LICENSE-INSTALLED
cp /work/wrong /work/PKGBUILD.wrong
su builder -c 'cd /work && rm -rf src pkg *.pkg.tar.zst && cp PKGBUILD.wrong PKGBUILD && if makepkg --noconfirm -f > wrong.log 2>&1; then echo WRONG-ACCEPTED; else echo WRONG-REFUSED; fi'
grep -E "FAILED|One or more files did not pass" /work/wrong.log
''',
      ]);
      final String log = '${run.stdout}\n${run.stderr}';
      expect(run.exitCode, 0, reason: log);
      expect(run.stdout, contains('SRCINFO-AGREES'));
      expect(run.stdout, contains('Passed'));
      expect(run.stdout, contains('BUILD-OK'));
      expect(run.stdout, contains('Dartvel CLI'));
      expect(run.stdout, contains('LICENSE-INSTALLED'));
      expect(run.stdout, contains('WRONG-REFUSED'));
      expect(run.stdout, isNot(contains('WRONG-ACCEPTED')));
    }, timeout: const Timeout(Duration(minutes: 8)));
  });
}
