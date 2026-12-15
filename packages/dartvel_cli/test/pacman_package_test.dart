// The Arch Linux package writer (--format pacman).
//
// What a wrong answer costs: a pre-release that sorts above its release means
// `pacman -Syu` never offers the release; a dependency guessed wrong installs
// and then fails to start; an .MTREE that disagrees with the files makes
// `pacman -Qk` report a fresh install as damaged. None of these throws, so each
// is asserted, and the real package is installed, upgraded, checked and removed
// in an Arch container where docker is available.
import 'dart:convert';
import 'dart:io';

import 'package:dartvel_cli/src/packaging/package_model.dart';
import 'package:dartvel_cli/src/packaging/pacman_package.dart';
import 'package:test/test.dart';

import 'support/package_fixtures.dart';

const String _image = 'archlinux:latest';

bool _imagePresent() =>
    dockerAvailable() && Process.runSync('docker', <String>['image', 'inspect', _image]).exitCode == 0;

/// Runs [script] in a throwaway Arch container with [directory] mounted at /work.
ProcessResult _arch(String directory, String script, {String user = 'root'}) => Process.runSync('docker', <String>[
  'run',
  '--rm',
  '--user',
  user,
  '-v',
  '$directory:/work',
  '-w',
  '/work',
  _image,
  'bash',
  '-ec',
  script,
]);

void main() {
  group('dvPacmanVersion', () {
    test('a release is the version as written', () {
      expect(dvPacmanVersion('3.50.4'), '3.50.4');
      expect(dvPacmanVersion('v3.50.4'), '3.50.4');
    });
    test('a pre-release loses its hyphen (pacman versions have none) and keeps its words', () {
      expect(dvPacmanVersion('3.51.0-beta.1'), '3.51.0beta.1');
      expect(dvPacmanVersion('3.51.0-rc.2'), '3.51.0rc.2');
    });
    test('a build number is kept', () {
      expect(dvPacmanVersion('1.0.0+7'), '1.0.0+7');
    });
    test('text that is not a version is refused', () {
      expect(() => dvPacmanVersion('latest'), throwsFormatException);
      expect(() => dvPacmanVersion('3.50'), throwsFormatException);
    });
  });

  group('dvPacmanName', () {
    test('lowercases and turns underscores into hyphens', () {
      expect(dvPacmanName('My_App'), 'my-app');
    });
    test('refuses what pacman rejects', () {
      expect(() => dvPacmanName('-x'), throwsFormatException);
      expect(() => dvPacmanName('has space'), throwsFormatException);
    });
  });

  group('dvPacmanDepends', () {
    DVPackageSpec withNeeds(List<String> sonames, String? floor, {List<String> extra = const <String>[]}) => DVPackageSpec(
      name: 'x',
      version: '1.0.0',
      arch: DVLinuxArch.x64,
      maintainer: 'A <a@b.c>',
      summary: 's',
      description: 'd',
      entries: const <DVPackageEntry>[],
      needs: DVElfNeeds(sonames: sonames, glibcFloor: floor),
      extraDepends: extra,
    );
    test('glibc floor and the libraries the binaries link', () {
      expect(
        dvPacmanDepends(withNeeds(<String>['libc.so.6', 'libgcc_s.so.1', 'libm.so.6'], '2.34')),
        <String>['glibc>=2.34', 'gcc-libs'],
      );
    });
    test('a graphical bundle maps to Arch package names, once each', () {
      expect(
        dvPacmanDepends(withNeeds(<String>['libgtk-3.so.0', 'libgdk-3.so.0', 'libglib-2.0.so.0', 'libgobject-2.0.so.0'], '2.35')),
        <String>['glibc>=2.35', 'gtk3', 'glib2'],
      );
    });
    test('the tar and gzip a self-extracting launcher needs keep their names', () {
      expect(
        dvPacmanDepends(withNeeds(<String>['libc.so.6'], '2.34', extra: <String>['tar', 'gzip'])),
        <String>['glibc>=2.34', 'tar', 'gzip'],
      );
    });
    test('a library nobody mapped is refused, naming it', () {
      expect(
        () => dvPacmanDepends(withNeeds(<String>['libmystery.so.9'], null)),
        throwsA(isA<FormatException>().having((FormatException e) => e.message, 'message', contains('libmystery.so.9'))),
      );
    });
    test('hand-declared Debian names are translated, unknown ones refused', () {
      expect(dvPacmanDepends(withNeeds(<String>[], null, extra: <String>['git', 'libgtk-3-0'])), <String>['git', 'gtk3']);
      expect(() => dvPacmanDepends(withNeeds(<String>[], null, extra: <String>['libwhat0'])), throwsFormatException);
    });
  });

  group('dvSha256Hex', () {
    test('matches the published vectors', () {
      expect(dvSha256Hex(<int>[]), 'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855');
      expect(dvSha256Hex(utf8.encode('abc')), 'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad');
      expect(
        dvSha256Hex(utf8.encode('abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq')),
        '248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1',
      );
    });
    test('agrees with sha256sum on a blob longer than one block', () {
      final List<int> data = List<int>.generate(100003, (int i) => i * 13 % 251);
      final Directory dir = Directory.systemTemp.createTempSync('sha');
      addTearDown(() => dir.deleteSync(recursive: true));
      final File file = File('${dir.path}/blob')..writeAsBytesSync(data);
      final ProcessResult result = Process.runSync('sha256sum', <String>[file.path]);
      if (result.exitCode != 0) {
        markTestSkipped('sha256sum is not installed');
        return;
      }
      expect(dvSha256Hex(data), (result.stdout as String).split(' ').first);
    });
  });

  group('dvPacmanPkginfo', () {
    final DVPackageSpec spec = helloCliSpec();
    final String info = dvPacmanPkginfo(spec);
    test('names, versions and sizes the way makepkg writes them', () {
      expect(info, contains('pkgname = hello-dv\n'));
      expect(info, contains('pkgbase = hello-dv\n'));
      expect(info, contains('xdata = pkgtype=pkg\n'));
      expect(info, contains('pkgver = 1.2.3-1\n'));
      expect(info, contains('pkgdesc = Prints a greeting\n'));
      expect(info, contains('url = https://dartvel.dev\n'));
      expect(info, contains('builddate = 1765400000\n'));
      expect(info, contains('packager = Dartvel Test <test@dartvel.dev>\n'));
      expect(info, contains('size = ${spec.installedSize}\n'));
      expect(info, contains('arch = x86_64\n'));
      expect(info, endsWith('\n'));
    });
    test('a licence Arch does not ship is a LicenseRef, a common one stays itself', () {
      expect(info, contains('license = LicenseRef-FSL-1.1-MIT\n'));
      final DVPackageSpec mit = DVPackageSpec(
        name: 'm',
        version: '1.0.0',
        arch: DVLinuxArch.arm64,
        maintainer: 'A <a@b.c>',
        summary: 's',
        description: 'd',
        license: 'MIT',
        entries: const <DVPackageEntry>[],
      );
      final String mitInfo = dvPacmanPkginfo(mit);
      expect(mitInfo, contains('license = MIT\n'));
      expect(mitInfo, contains('arch = aarch64\n'));
    });
    test('a pre-release gets the pre-release version and the release counter', () {
      expect(
        dvPacmanPkginfo(helloCliSpec(version: '3.51.0-beta.1', release: 3)),
        contains('pkgver = 3.51.0beta.1-3\n'),
      );
    });
    test('optional programs are optdepend lines, translated', () {
      final DVPackageSpec spec = DVPackageSpec(
        name: 'm',
        version: '1.0.0',
        arch: DVLinuxArch.x64,
        maintainer: 'A <a@b.c>',
        summary: 's',
        description: 'd',
        entries: const <DVPackageEntry>[],
        suggests: const <String>['git', 'build-essential'],
      );
      final String info = dvPacmanPkginfo(spec);
      expect(info, contains('optdepend = git\n'));
      expect(info, contains('optdepend = base-devel\n'));
    });
  });

  group('dvPacmanMtree', () {
    final DVPackageSpec spec = helloCliSpec();
    final String mtree = dvPacmanMtree(spec.entries, epoch: 1765400000, extraFiles: <String, List<int>>{
      '.PKGINFO': utf8.encode('pkgname = hello-dv\n'),
    });
    test('starts with the mtree magic and a /set line', () {
      expect(mtree, startsWith('#mtree\n/set type=file uid=0 gid=0 mode=644\n'));
    });
    test('lists a file with its size and both digests', () {
      final List<int> script = spec.entries.firstWhere((DVPackageEntry e) => e.path == '/usr/bin/hello-dv').read();
      final String line = mtree.split('\n').firstWhere((String l) => l.startsWith('./usr/bin/hello-dv '));
      expect(line, contains('mode=755'));
      expect(line, contains('size=${script.length}'));
      expect(line, contains('sha256digest=${dvSha256Hex(script)}'));
      expect(line, matches(RegExp(r'md5digest=[0-9a-f]{32}')));
      expect(line, contains('time=1765400000.0'));
    });
    test('lists directories and symlinks as such', () {
      expect(mtree, contains('./usr type=dir mode=755 time=1765400000.0\n'));
      expect(mtree, contains('./usr/bin/hello type=link mode=777 time=1765400000.0 link=hello-dv\n'));
    });
    test('lists the package metadata files that are not in the entries', () {
      expect(mtree, contains('./.PKGINFO '));
    });
    test('a space in a name is escaped the way mtree writes it', () {
      final String text = dvPacmanMtree(
        <DVPackageEntry>[DVPackageEntry.generated('/usr/share/a b.txt', utf8.encode('x'))],
        epoch: 1,
      );
      expect(text, contains('./usr/share/a\\040b.txt '));
    });
  });

  group('written package', () {
    late Directory out;
    setUp(() => out = Directory.systemTemp.createTempSync('pacman_test'));
    tearDown(() => out.deleteSync(recursive: true));

    test('is named name-version-release-arch.pkg.tar.zst', () {
      final String path = dvWritePacman(helloCliSpec(), out.path);
      expect(path.split('/').last, 'hello-dv-1.2.3-1-x86_64.pkg.tar.zst');
      expect(File(path).existsSync(), isTrue);
    });

    test('arm64 is aarch64', () {
      final String path = dvWritePacman(helloCliSpec(arch: DVLinuxArch.arm64), out.path);
      expect(path.split('/').last, 'hello-dv-1.2.3-1-aarch64.pkg.tar.zst');
    });

    test('building twice gives the same bytes', () {
      final String path = dvWritePacman(helloCliSpec(), out.path);
      final List<int> first = File(path).readAsBytesSync();
      File(path).deleteSync();
      expect(File(dvWritePacman(helloCliSpec(), out.path)).readAsBytesSync(), first);
    });

    test('tar layout: metadata first, no ./ prefix, root owned, fixed time', () {
      if (Process.runSync('which', <String>['zstd']).exitCode != 0) {
        markTestSkipped('zstd is not installed');
        return;
      }
      final String path = dvWritePacman(helloCliSpec(), out.path);
      final ProcessResult listing = Process.runSync('tar', <String>['--zstd', '-tvf', path, '--full-time']);
      expect(listing.exitCode, 0, reason: '${listing.stderr}');
      final List<String> lines = (listing.stdout as String).trim().split('\n');
      expect(lines.first, contains(' .PKGINFO'));
      expect(lines[1], contains(' .BUILDINFO'));
      expect(lines[2], contains(' .MTREE'));
      expect(listing.stdout, isNot(contains(' ./')));
      expect(listing.stdout, contains(' usr/bin/hello-dv'));
      expect(listing.stdout, matches(RegExp(r'-rwxr-xr-x root/root\s+\d+ 2025-12-10 \S+ usr/bin/hello-dv')));
      expect(listing.stdout, contains('usr/bin/hello -> hello-dv'));
      final ProcessResult mtree = Process.runSync('sh', <String>['-c', 'tar --zstd -xOf "$path" .MTREE | gzip -dc']);
      expect(mtree.exitCode, 0, reason: '${mtree.stderr}');
      expect(mtree.stdout, startsWith('#mtree\n'));
    });

    test('a graphical bundle keeps its tree', () {
      if (Process.runSync('which', <String>['zstd']).exitCode != 0) {
        markTestSkipped('zstd is not installed');
        return;
      }
      final String path = dvWritePacman(helloGuiSpec(), out.path);
      final String listing = Process.runSync('tar', <String>['--zstd', '-tf', path]).stdout as String;
      expect(listing, contains('usr/lib/hello-gui/hello_gui\n'));
      expect(listing, contains('usr/share/applications/dev.dartvel.HelloGui.desktop\n'));
      expect(listing, contains('usr/share/icons/hicolor/256x256/apps/hello-gui.png\n'));
    });
  });

  group('in an Arch container', () {
    late Directory work;
    setUp(() => work = Directory.systemTemp.createTempSync('pacman_arch'));
    tearDown(() => work.deleteSync(recursive: true));

    test('pacman -U installs it, -Qk finds it intact, an upgrade and -R work', () {
      if (!_imagePresent()) {
        markTestSkipped('needs docker and the $_image image');
        return;
      }
      final String v1 = dvWritePacman(helloCliSpec(version: '1.2.3'), work.path);
      final String v2 = dvWritePacman(helloCliSpec(version: '1.3.0'), work.path);
      final ProcessResult result = _arch(work.path, '''
sed -i '/^NoExtract/d' /etc/pacman.conf
pacman -U --noconfirm /work/${v1.split('/').last} >/dev/null
hello-dv
hello
pacman -Q hello-dv
pacman -Qi hello-dv | grep -E '^(Name|Version|Architecture|Licenses|Depends On|Packager)'
pacman -Ql hello-dv
pacman -Qk hello-dv
pacman -Qkk hello-dv
pacman -U --noconfirm /work/${v2.split('/').last} >/dev/null
hello-dv
pacman -Q hello-dv
pacman -R --noconfirm hello-dv >/dev/null
! pacman -Q hello-dv
test ! -e /usr/bin/hello-dv
''');
      expect(result.exitCode, 0, reason: '${result.stdout}\n${result.stderr}');
      final String log = result.stdout as String;
      expect(log, contains('Hello from Dartvel 1.2.3'));
      expect(log, contains('hello-dv 1.2.3-1'));
      expect(log, contains('hello-dv: 8 total files, 0 missing files'));
      expect(log, contains('hello-dv: 8 total files, 0 altered files'));
      expect(log, contains('Hello from Dartvel 1.3.0'));
      expect(log, contains('hello-dv 1.3.0-1'));
    }, timeout: const Timeout(Duration(minutes: 5)));

    test('a pre-release sorts below its release under pacman\'s own vercmp', () {
      if (!_imagePresent()) {
        markTestSkipped('needs docker and the $_image image');
        return;
      }
      final String beta = '${dvPacmanVersion('3.51.0-beta.1')}-1';
      final String rc = '${dvPacmanVersion('3.51.0-rc.1')}-1';
      final ProcessResult result = _arch(work.path, '''
echo "beta<release: \$(vercmp $beta 3.51.0-1)"
echo "beta<rc: \$(vercmp $beta $rc)"
echo "release<next: \$(vercmp 3.51.0-1 3.51.1-1)"
echo "double digit: \$(vercmp 3.50.10-1 3.50.9-1)"
echo "revision: \$(vercmp 3.51.0-2 3.51.0-1)"
''');
      expect(result.exitCode, 0, reason: '${result.stderr}');
      final String log = result.stdout as String;
      expect(log, contains('beta<release: -1'));
      expect(log, contains('beta<rc: -1'));
      expect(log, contains('release<next: -1'));
      expect(log, contains('double digit: 1'));
      expect(log, contains('revision: 1'));
    }, timeout: const Timeout(Duration(minutes: 2)));

    test('the real Dartvel release binary installs and runs', () {
      final String? binary = realReleaseBinary();
      if (!_imagePresent() || binary == null) {
        markTestSkipped('needs docker, the $_image image and DARTVEL_RELEASE_BINARY');
        return;
      }
      final DVPackageSpec spec = DVPackageSpec(
        name: 'dartvel',
        version: '3.50.4',
        arch: DVLinuxArch.x64,
        maintainer: 'Dartvel Test <test@dartvel.dev>',
        summary: 'Dartvel command line',
        description: 'Dartvel builds apps.',
        homepage: 'https://dartvel.dev',
        license: 'FSL-1.1-MIT',
        needs: const DVElfNeeds(sonames: <String>['libgcc_s.so.1'], glibcFloor: '2.34'),
        sourceDateEpoch: 1765400000,
        entries: <DVPackageEntry>[
          const DVPackageEntry.directory('/usr'),
          const DVPackageEntry.directory('/usr/bin'),
          DVPackageEntry.file('/usr/bin/dartvel', source: binary, mode: 493),
        ],
      );
      final String pkg = dvWritePacman(spec, work.path);
      final ProcessResult result = _arch(work.path, '''
sed -i '/^NoExtract/d' /etc/pacman.conf
pacman -U --noconfirm /work/${pkg.split('/').last} >/dev/null
useradd -m tester
su tester -c 'dartvel --version'
pacman -Qkk dartvel
pacman -R --noconfirm dartvel >/dev/null
''');
      expect(result.exitCode, 0, reason: '${result.stdout}\n${result.stderr}');
      expect(result.stdout, contains('Dartvel CLI'));
      expect(result.stdout, contains('dartvel: 3 total files, 0 altered files'));
    }, timeout: const Timeout(Duration(minutes: 5)));
  });
}
