// What the built binaries need from the machine they are installed on, read
// from the ELF files themselves. A package whose dependencies are guessed
// installs and then fails to start, so these are cross-checked against
// readelf where it exists.
import 'dart:io';

import 'package:dartvel_cli/src/packaging/elf_needs.dart';
import 'package:dartvel_cli/src/packaging/package_model.dart';
import 'package:test/test.dart';

void main() {
  machineTests();
  group('dvGlibcFloor', () {
    test('is the highest version, compared as numbers', () {
      expect(dvGlibcFloor(<String>['GLIBC_2.18', 'GLIBC_2.34', 'GLIBC_2.9', 'GLIBC_2.2.5']), '2.34');
      expect(dvGlibcFloor(<String>['GLIBC_2.9', 'GLIBC_2.18']), '2.18');
    });
    test('ignores GLIBC_PRIVATE and other libraries versions', () {
      expect(dvGlibcFloor(<String>['GLIBC_PRIVATE', 'GLIBC_2.17', 'GCC_3.0']), '2.17');
    });
    test('is null when nothing uses glibc', () {
      expect(dvGlibcFloor(<String>[]), isNull);
      expect(dvGlibcFloor(<String>['GCC_3.0']), isNull);
    });
  });

  group('dvReadElf', () {
    final File program = File('/bin/ls');

    test('a text file is not an ELF', () {
      final Directory dir = Directory.systemTemp.createTempSync('elf');
      addTearDown(() => dir.deleteSync(recursive: true));
      final File text = File('${dir.path}/a.txt')..writeAsStringSync('hello');
      expect(dvReadElf(text.path), isNull);
    });

    test('reads the libraries and glibc versions of a real program, as readelf does', () {
      if (!program.existsSync() || Process.runSync('which', <String>['readelf']).exitCode != 0) {
        markTestSkipped('needs /bin/ls and readelf');
        return;
      }
      final DVElfInfo? info = dvReadElf(program.resolveSymbolicLinksSync());
      expect(info, isNotNull);
      final String dynamic = Process.runSync('readelf', <String>['-d', program.resolveSymbolicLinksSync()]).stdout as String;
      final List<String> expected = <String>[
        for (final RegExpMatch m in RegExp(r'\(NEEDED\)\s+Shared library: \[(.+)\]').allMatches(dynamic)) m[1]!,
      ]..sort();
      expect(info!.needed.toList()..sort(), expected);
      expect(info.needed, contains('libc.so.6'));
      final String versions = Process.runSync('readelf', <String>['-V', program.resolveSymbolicLinksSync()]).stdout as String;
      final Set<String> glibc = <String>{
        for (final RegExpMatch m in RegExp(r'Name: (GLIBC_[0-9.]+)').allMatches(versions)) m[1]!,
      };
      expect(info.versions.where((String v) => v.startsWith('GLIBC_') && v != 'GLIBC_PRIVATE').toSet(), glibc);
    });
  });

  group('dvElfNeedsOf', () {
    test('drops a library the package carries itself', () {
      final Directory dir = Directory.systemTemp.createTempSync('elf');
      addTearDown(() => dir.deleteSync(recursive: true));
      final String ls = File('/bin/ls').resolveSymbolicLinksSync();
      final DVElfNeeds all = dvElfNeedsOf(<String>[ls]);
      expect(all.sonames, isNotEmpty);
      expect(all.glibcFloor, isNotNull);
      final String carried = all.sonames.first;
      final DVElfNeeds some = dvElfNeedsOf(<String>[ls], carried: <String>{carried});
      expect(some.sonames, isNot(contains(carried)));
      expect(some.glibcFloor, all.glibcFloor);
    });

    test('files that are not ELF are skipped, not an error', () {
      final Directory dir = Directory.systemTemp.createTempSync('elf');
      addTearDown(() => dir.deleteSync(recursive: true));
      final File text = File('${dir.path}/a.txt')..writeAsStringSync('hello');
      final DVElfNeeds none = dvElfNeedsOf(<String>[text.path]);
      expect(none.sonames, isEmpty);
      expect(none.glibcFloor, isNull);
    });
  });
}

void machineTests() {
  group('dvWrongArchitecture', () {
    test('a program for this machine passes, and is wrong for the other architecture', () {
      final String ls = File('/bin/ls').resolveSymbolicLinksSync();
      final DVLinuxArch host = DVLinuxArch.host;
      final DVLinuxArch other = host == DVLinuxArch.x64 ? DVLinuxArch.arm64 : DVLinuxArch.x64;
      expect(dvWrongArchitecture(<String>[ls], host), isEmpty);
      expect(dvWrongArchitecture(<String>[ls], other), <String>[ls]);
    });
    test('text files are not architecture-specific', () {
      final Directory dir = Directory.systemTemp.createTempSync('elf');
      addTearDown(() => dir.deleteSync(recursive: true));
      final File text = File('${dir.path}/a.sh')..writeAsStringSync('#!/bin/sh\n');
      expect(dvWrongArchitecture(<String>[text.path], DVLinuxArch.arm64), isEmpty);
    });
  });
}
