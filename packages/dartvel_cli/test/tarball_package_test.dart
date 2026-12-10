// The tarball writer: the universal fallback, `<name>-<version>-linux-<arch>.tar.gz`
// with an install.sh that copies it under a prefix. What matters is what a
// user ends up with, so the tests extract the archive and run the installer
// with a real shell, then uninstall and check nothing is left behind.
import 'dart:convert';
import 'dart:io';

import 'package:dartvel_cli/src/packaging/package_model.dart';
import 'package:dartvel_cli/src/packaging/tarball_package.dart';
import 'package:test/test.dart';

import 'support/package_fixtures.dart';

String _tar(List<String> args) {
  final ProcessResult result = Process.runSync('tar', args);
  expect(result.exitCode, 0, reason: '${result.stderr}');
  return result.stdout as String;
}

ProcessResult _sh(String script, List<String> args, {Map<String, String> environment = const <String, String>{}, String? cwd}) =>
    Process.runSync('sh', <String>[script, ...args], environment: environment, workingDirectory: cwd);

void main() {
  bareShareTest();
  late Directory work;
  setUp(() => work = Directory.systemTemp.createTempSync('tarball_test'));
  tearDown(() => work.deleteSync(recursive: true));

  group('dvSha256Hex', () {
    test('matches the FIPS 180 vectors', () {
      expect(dvSha256Hex(<int>[]), 'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855');
      expect(dvSha256Hex(utf8.encode('abc')), 'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad');
      expect(
        dvSha256Hex(utf8.encode('abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq')),
        '248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1',
      );
    });
    test('agrees with sha256sum on a file longer than one block', () {
      final List<int> data = List<int>.generate(200003, (int i) => i * 13 % 251);
      final File file = File('${work.path}/blob')..writeAsBytesSync(data);
      final ProcessResult result = Process.runSync('sha256sum', <String>[file.path]);
      if (result.exitCode != 0) {
        markTestSkipped('sha256sum is not installed');
        return;
      }
      expect(dvSha256Hex(data), (result.stdout as String).split(' ').first);
    });
  });

  group('dvTarballName', () {
    test('uses the uname -m word for the architecture', () {
      expect(dvTarballName(helloCliSpec()), 'hello-dv-1.2.3-linux-x86_64.tar.gz');
      expect(dvTarballName(helloCliSpec(arch: DVLinuxArch.arm64)), 'hello-dv-1.2.3-linux-aarch64.tar.gz');
    });
  });

  group('written archive', () {
    test('has one top directory, the payload relative to /usr, and the helper files', () {
      final String path = dvWriteTarball(helloCliSpec(), work.path);
      expect(path, '${work.path}/hello-dv-1.2.3-linux-x86_64.tar.gz');
      final List<String> names = _tar(<String>['tzf', path]).trim().split('\n');
      const String top = 'hello-dv-1.2.3-linux-x86_64';
      expect(names, containsAll(<String>[
        '$top/install.sh',
        '$top/uninstall.sh',
        '$top/LICENSE',
        '$top/README',
        '$top/payload/bin/hello-dv',
        '$top/payload/bin/hello',
        '$top/payload/share/doc/hello-dv/copyright',
      ]));
      expect(names.every((String n) => n.startsWith('$top/') || n == '$top/'), isTrue, reason: names.join('\n'));
      final String listing = _tar(<String>['tvzf', path]);
      expect(listing, matches(RegExp(r'-rwxr-xr-x \S+ +\d+ .* hello-dv-1.2.3-linux-x86_64/payload/bin/hello-dv\n')));
      expect(listing, contains('payload/bin/hello -> hello-dv'));
      expect(listing, contains('-rwxr-xr-x'));
    });

    test('SHA256SUMS beside it holds the archive digest in sha256sum format', () {
      final String path = dvWriteTarball(helloCliSpec(), work.path);
      final String sums = File('${work.path}/SHA256SUMS').readAsStringSync();
      expect(sums, '${dvSha256Hex(File(path).readAsBytesSync())}  hello-dv-1.2.3-linux-x86_64.tar.gz\n');
      final ProcessResult check = Process.runSync('sha256sum', <String>['-c', 'SHA256SUMS'], workingDirectory: work.path);
      if (check.exitCode == 127) return;
      expect(check.exitCode, 0, reason: '${check.stdout}${check.stderr}');
    });

    test('a second archive adds its line and keeps the first', () {
      dvWriteTarball(helloCliSpec(), work.path);
      dvWriteTarball(helloCliSpec(arch: DVLinuxArch.arm64), work.path);
      final List<String> lines = File('${work.path}/SHA256SUMS').readAsLinesSync();
      expect(lines.length, 2);
      expect(lines.any((String l) => l.endsWith('hello-dv-1.2.3-linux-aarch64.tar.gz')), isTrue);
      expect(lines.any((String l) => l.endsWith('hello-dv-1.2.3-linux-x86_64.tar.gz')), isTrue);
    });

    test('building twice gives the same bytes', () {
      final String path = dvWriteTarball(helloCliSpec(), work.path);
      final List<int> first = File(path).readAsBytesSync();
      File(path).deleteSync();
      expect(File(dvWriteTarball(helloCliSpec(), work.path)).readAsBytesSync(), first);
    });

    test('refuses a file that is not under /usr, saying why', () {
      final DVPackageSpec spec = DVPackageSpec(
        name: 'odd',
        version: '1.0.0',
        arch: DVLinuxArch.x64,
        maintainer: 'A <a@b.c>',
        summary: 's',
        description: 'd',
        entries: <DVPackageEntry>[DVPackageEntry.generated('/etc/odd.conf', utf8.encode('x'))],
      );
      expect(
        () => dvWriteTarball(spec, work.path),
        throwsA(isA<FormatException>().having((e) => e.message, 'message', contains('/etc/odd.conf'))),
      );
    });

    test('an absolute link inside /usr becomes relative, so it survives another prefix', () {
      final DVPackageSpec spec = DVPackageSpec(
        name: 'links',
        version: '1.0.0',
        arch: DVLinuxArch.x64,
        maintainer: 'A <a@b.c>',
        summary: 's',
        description: 'd',
        entries: <DVPackageEntry>[
          DVPackageEntry.generated('/usr/lib/links/run', utf8.encode('#!/bin/sh\n'), mode: 493),
          const DVPackageEntry.symlink('/usr/bin/links', '/usr/lib/links/run'),
        ],
      );
      final String path = dvWriteTarball(spec, work.path);
      expect(_tar(<String>['tvzf', path]), contains('payload/bin/links -> ../lib/links/run'));
    });

    test('LICENSE is the package copyright file when there is one, otherwise names the licence', () {
      final String path = dvWriteTarball(helloCliSpec(), work.path);
      final Directory out = Directory('${work.path}/x')..createSync();
      _tar(<String>['xzf', path, '-C', out.path]);
      expect(File('${out.path}/hello-dv-1.2.3-linux-x86_64/LICENSE').readAsStringSync(), contains('FSL-1.1-MIT'));
    });

    test('a graphical application keeps its desktop entry and icon', () {
      final String path = dvWriteTarball(helloGuiSpec(), work.path);
      final List<String> names = _tar(<String>['tzf', path]).trim().split('\n');
      expect(names, contains('hello-gui-1.2.3-linux-x86_64/payload/share/applications/dev.dartvel.HelloGui.desktop'));
      expect(names, contains('hello-gui-1.2.3-linux-x86_64/payload/share/icons/hicolor/256x256/apps/hello-gui.png'));
      expect(names, contains('hello-gui-1.2.3-linux-x86_64/payload/lib/hello-gui/hello_gui'));
    });
  });

  group('install.sh in the archive', () {
    late String root;
    setUp(() {
      final String path = dvWriteTarball(helloCliSpec(), work.path);
      final Directory out = Directory('${work.path}/extract')..createSync();
      _tar(<String>['xzf', path, '-C', out.path]);
      root = '${out.path}/hello-dv-1.2.3-linux-x86_64';
    });

    test('copies the payload under PREFIX, the program runs, and the symlink works', () {
      final String prefix = '${work.path}/prefix';
      final ProcessResult result = _sh('$root/install.sh', <String>[], environment: <String, String>{'PREFIX': prefix});
      expect(result.exitCode, 0, reason: '${result.stdout}${result.stderr}');
      expect(File('$prefix/bin/hello-dv').existsSync(), isTrue);
      expect(Link('$prefix/bin/hello').targetSync(), 'hello-dv');
      expect(Process.runSync('$prefix/bin/hello', <String>[]).stdout, contains('Hello from Dartvel 1.2.3'));
      expect(File('$prefix/share/hello-dv/install-manifest').existsSync(), isTrue);
    });

    test('DESTDIR stages the install without touching the real prefix', () {
      final String stage = '${work.path}/stage';
      final ProcessResult result = _sh('$root/install.sh', <String>[], environment: <String, String>{'PREFIX': '/opt/zz', 'DESTDIR': stage});
      expect(result.exitCode, 0, reason: '${result.stdout}${result.stderr}');
      expect(File('$stage/opt/zz/bin/hello-dv').existsSync(), isTrue);
      expect(Directory('/opt/zz').existsSync(), isFalse);
    });

    test('uninstall removes what install added, directories it created, and nothing else', () {
      final String prefix = '${work.path}/prefix';
      Directory('$prefix/bin').createSync(recursive: true);
      File('$prefix/bin/keep-me').writeAsStringSync('mine');
      expect(_sh('$root/install.sh', <String>[], environment: <String, String>{'PREFIX': prefix}).exitCode, 0);
      final ProcessResult gone = _sh('$prefix/share/hello-dv/uninstall.sh', <String>[]);
      expect(gone.exitCode, 0, reason: '${gone.stdout}${gone.stderr}');
      expect(File('$prefix/bin/hello-dv').existsSync(), isFalse);
      expect(Link('$prefix/bin/hello').existsSync(), isFalse);
      expect(File('$prefix/bin/keep-me').existsSync(), isTrue);
      expect(Directory('$prefix/share').existsSync(), isFalse, reason: 'a directory the install created is removed again');
    });

    test('installing twice, then uninstalling, leaves nothing', () {
      final String prefix = '${work.path}/prefix';
      for (int i = 0; i < 2; i++) {
        expect(_sh('$root/install.sh', <String>[], environment: <String, String>{'PREFIX': prefix}).exitCode, 0);
      }
      expect(_sh('$root/uninstall.sh', <String>[], environment: <String, String>{'PREFIX': prefix}).exitCode, 0);
      expect(Directory(prefix).existsSync() ? Directory(prefix).listSync() : <FileSystemEntity>[], isEmpty);
    });

    test('with no PREFIX a normal user gets ~/.local', () {
      final String home = '${work.path}/home';
      Directory(home).createSync();
      final ProcessResult result = _sh('$root/install.sh', <String>[], environment: <String, String>{'HOME': home, 'PATH': Platform.environment['PATH']!});
      if (result.exitCode != 0 && (Process.runSync('id', <String>['-u']).stdout as String).trim() == '0') {
        markTestSkipped('running as root: the default prefix is /usr/local');
        return;
      }
      expect(result.exitCode, 0, reason: '${result.stdout}${result.stderr}');
      expect(File('$home/.local/bin/hello-dv').existsSync(), isTrue);
      expect(result.stdout, contains('PATH'));
    });

    test('says what is wrong when the prefix cannot be written', () {
      final ProcessResult result = _sh('$root/install.sh', <String>[], environment: <String, String>{'PREFIX': '/proc/nope'});
      expect(result.exitCode, isNot(0));
      expect(result.stderr, contains('/proc/nope'));
    });
  });
}

void bareShareTest() {
  test('a payload with no share folder still leaves nothing behind once uninstalled', () {
    final Directory work = Directory.systemTemp.createTempSync('tarball_bare');
    addTearDown(() => work.deleteSync(recursive: true));
    final DVPackageSpec spec = DVPackageSpec(
      name: 'bare',
      version: '1.0.0',
      arch: DVLinuxArch.x64,
      maintainer: 'A <a@b.c>',
      summary: 's',
      description: 'd',
      entries: <DVPackageEntry>[DVPackageEntry.generated('/usr/bin/bare', utf8.encode('#!/bin/sh\n'), mode: 493)],
    );
    final String path = dvWriteTarball(spec, work.path);
    final Directory out = Directory('${work.path}/x')..createSync();
    _tar(<String>['xzf', path, '-C', out.path]);
    final String prefix = '${work.path}/p';
    final String root = '${out.path}/bare-1.0.0-linux-x86_64';
    expect(_sh('$root/install.sh', <String>[], environment: <String, String>{'PREFIX': prefix}).exitCode, 0);
    expect(_sh('$prefix/share/bare/uninstall.sh', <String>[]).exitCode, 0);
    expect(Directory(prefix).listSync(), isEmpty);
  });
}
