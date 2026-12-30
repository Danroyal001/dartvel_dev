// The .deb writer. A wrong value here is silent: a version that sorts below
// the last one means `apt upgrade` never offers the release; a missing
// dependency means the binary fails on a user's machine; a malformed archive
// is refused by dpkg only on the user's machine. So the archive is also read
// back by dpkg-deb where that exists.
import 'dart:convert';
import 'dart:io';

import 'package:dartvel_cli/src/packaging/deb_package.dart';
import 'package:dartvel_cli/src/packaging/package_model.dart';
import 'package:test/test.dart';

DVPackageSpec _spec({
  DVLinuxArch arch = DVLinuxArch.x64,
  String version = '3.50.4',
  DVElfNeeds needs = const DVElfNeeds(sonames: <String>['libgcc_s.so.1'], glibcFloor: '2.34'),
  List<DVPackageEntry>? entries,
  List<String> extraDepends = const <String>[],
}) => DVPackageSpec(
  name: 'dartvel',
  version: version,
  arch: arch,
  maintainer: 'SigmaDev Digital Ltd <danroyaleffiong@gmail.com>',
  summary: 'Dartvel command line',
  description: 'Dartvel builds apps.\n\nRunning it needs no Flutter.',
  homepage: 'https://dartvel.dev',
  license: 'FSL-1.1-MIT',
  needs: needs,
  extraDepends: extraDepends,
  entries:
      entries ??
      <DVPackageEntry>[
        const DVPackageEntry.directory('/usr'),
        const DVPackageEntry.directory('/usr/bin'),
        DVPackageEntry.generated('/usr/bin/dartvel', utf8.encode('#!/bin/sh\necho Dartvel CLI\n'), mode: 493),
        const DVPackageEntry.symlink('/usr/bin/dv', 'dartvel'),
      ],
  sourceDateEpoch: 1765400000,
);

void main() {
  md5Tests();
  group('dvDebVersion', () {
    test('a release becomes upstream plus revision 1', () {
      expect(dvDebVersion('3.50.4', 1), '3.50.4-1');
      expect(dvDebVersion('v3.50.4', 1), '3.50.4-1');
    });
    test('a packaging fix bumps only the revision', () {
      expect(dvDebVersion('3.50.4', 2), '3.50.4-2');
    });
    test('a pre-release sorts below its release (tilde, not hyphen)', () {
      expect(dvDebVersion('3.51.0-beta.1', 1), '3.51.0~beta.1-1');
    });
    test('a build number after + is kept out of the way of the hyphen', () {
      expect(dvDebVersion('1.0.0+7', 1), '1.0.0+7-1');
    });
    test('text that is not a version is refused', () {
      expect(() => dvDebVersion('latest', 1), throwsFormatException);
      expect(() => dvDebVersion('', 1), throwsFormatException);
      expect(() => dvDebVersion('3.50', 1), throwsFormatException);
    });
  });

  group('dvDebName', () {
    test('turns a pubspec name into a legal package name', () {
      expect(dvDebName('my_app'), 'my-app');
      expect(dvDebName('Shop.Admin'), 'shop.admin');
    });
    test('refuses what cannot be one', () {
      expect(() => dvDebName('_'), throwsFormatException);
      expect(() => dvDebName('x'), throwsFormatException);
    });
  });

  group('dvDebControl', () {
    final String control = dvDebControl(_spec());
    test('has the fields apt needs', () {
      expect(control, contains('Package: dartvel\n'));
      expect(control, contains('Version: 3.50.4-1\n'));
      expect(control, contains('Architecture: amd64\n'));
      expect(control, contains('Maintainer: SigmaDev Digital Ltd <danroyaleffiong@gmail.com>\n'));
      expect(control, contains('Homepage: https://dartvel.dev\n'));
      expect(control, contains('Section: devel\n'));
      expect(control, contains('Priority: optional\n'));
      expect(control, matches(RegExp(r'Installed-Size: \d+\n')));
      expect(control, endsWith('\n'));
    });
    test('arm64 is arm64', () {
      expect(dvDebControl(_spec(arch: DVLinuxArch.arm64)), contains('Architecture: arm64\n'));
    });
    test('depends on exactly what the binaries link', () {
      expect(control, contains('Depends: libc6 (>= 2.34), libgcc-s1\n'));
      expect(control, isNot(contains('flutter')));
    });
    test('a library nobody mapped is refused, not guessed', () {
      expect(
        () => dvDebControl(_spec(needs: const DVElfNeeds(sonames: <String>['libmystery.so.9'], glibcFloor: null))),
        throwsA(isA<FormatException>().having((e) => e.message, 'message', contains('libmystery.so.9'))),
      );
    });
    test('hand-declared dependencies are added as written', () {
      expect(dvDebControl(_spec(extraDepends: <String>['git'])), contains('Depends: libc6 (>= 2.34), libgcc-s1, git\n'));
    });
    test('long description: continuation lines start with a space, blank is " ."', () {
      final List<String> lines = control.split('\n');
      final int at = lines.indexWhere((String l) => l.startsWith('Description:'));
      expect(lines[at], 'Description: Dartvel command line');
      expect(lines[at + 1], ' Dartvel builds apps.');
      expect(lines[at + 2], ' .');
      expect(lines[at + 3], ' Running it needs no Flutter.');
      expect(control, isNot(contains('\n\n')));
    });
  });

  group('written archive', () {
    late Directory out;
    setUp(() => out = Directory.systemTemp.createTempSync('deb_test'));
    tearDown(() => out.deleteSync(recursive: true));

    test('is named name_version_arch.deb and starts as an ar archive', () {
      final String path = dvWriteDeb(_spec(), out.path);
      expect(path.split('/').last, 'dartvel_3.50.4-1_amd64.deb');
      final List<int> bytes = File(path).readAsBytesSync();
      expect(ascii.decode(bytes.sublist(0, 8)), '!<arch>\n');
      expect(ascii.decode(bytes.sublist(8, 8 + 16)).trim(), 'debian-binary');
    });

    test('building twice gives the same bytes', () {
      final String a = dvWriteDeb(_spec(), out.path);
      final List<int> first = File(a).readAsBytesSync();
      File(a).deleteSync();
      final List<int> second = File(dvWriteDeb(_spec(), out.path)).readAsBytesSync();
      expect(second, first);
    });

    test('dpkg-deb reads it back: control, contents, modes and the symlink', () {
      if (Process.runSync('which', <String>['dpkg-deb']).exitCode != 0) {
        markTestSkipped('dpkg-deb is not installed');
        return;
      }
      final String path = dvWriteDeb(_spec(), out.path);
      final String info = Process.runSync('dpkg-deb', <String>['--info', path]).stdout as String;
      expect(info, contains('Package: dartvel'));
      expect(info, contains('Version: 3.50.4-1'));
      expect(info, contains('Depends: libc6 (>= 2.34), libgcc-s1'));
      final String contents = Process.runSync('dpkg-deb', <String>['--contents', path]).stdout as String;
      expect(contents, matches(RegExp(r'-rwxr-xr-x root/root\s+\d+ \S+ \S+ \./usr/bin/dartvel\n')));
      expect(contents, matches(RegExp(r'lrwxrwxrwx root/root\s+0 \S+ \S+ \./usr/bin/dv -> dartvel\n')));
      final Directory root = Directory('${out.path}/root')..createSync();
      final ProcessResult extract = Process.runSync('dpkg-deb', <String>['-x', path, root.path]);
      expect(extract.exitCode, 0, reason: '${extract.stderr}');
      expect(File('${root.path}/usr/bin/dartvel').readAsStringSync(), contains('Dartvel CLI'));
      final ProcessResult run = Process.runSync('${root.path}/usr/bin/dartvel', <String>[]);
      expect(run.stdout, contains('Dartvel CLI'));
    });

    test('a path longer than a tar header holds is still written whole', () {
      if (Process.runSync('which', <String>['dpkg-deb']).exitCode != 0) {
        markTestSkipped('dpkg-deb is not installed');
        return;
      }
      final String deep = '/usr/lib/dartvel/${List<String>.filled(12, 'a_long_directory_name').join('/')}/file.txt';
      final String path = dvWriteDeb(
        _spec(entries: <DVPackageEntry>[DVPackageEntry.generated(deep, utf8.encode('x'))]),
        out.path,
      );
      final String contents = Process.runSync('dpkg-deb', <String>['--contents', path]).stdout as String;
      expect(contents, contains('.$deep'));
    });
  });
}

void md5Tests() {
  group('dvMd5Hex', () {
    test('matches the RFC 1321 vectors', () {
      expect(dvMd5Hex(<int>[]), 'd41d8cd98f00b204e9800998ecf8427e');
      expect(dvMd5Hex(utf8.encode('abc')), '900150983cd24fb0d6963f7d28e17f72');
      expect(
        dvMd5Hex(utf8.encode('12345678901234567890123456789012345678901234567890123456789012345678901234567890')),
        '57edf4a22be3c955ac49da2e2107b67a',
      );
    });
    test('agrees with md5sum on a file longer than one block', () {
      final List<int> data = List<int>.generate(100000, (int i) => i * 7 % 251);
      final Directory dir = Directory.systemTemp.createTempSync('md5');
      addTearDown(() => dir.deleteSync(recursive: true));
      final File file = File('${dir.path}/blob')..writeAsBytesSync(data);
      final ProcessResult result = Process.runSync('md5sum', <String>[file.path]);
      if (result.exitCode != 0) {
        markTestSkipped('md5sum is not installed');
        return;
      }
      expect(dvMd5Hex(data), (result.stdout as String).split(' ').first);
    });
  });
}
