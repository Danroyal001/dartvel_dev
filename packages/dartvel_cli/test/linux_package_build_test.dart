// The glue between `dartvel build ... --format deb|rpm|...` and the writers:
// which requests are refused up front, and that a built project becomes the
// artifact in build/packages.
import 'dart:io';

import 'package:dartvel_cli/src/build/linux_package_build.dart';
import 'package:dartvel_cli/src/packaging/formats.dart';
import 'package:dartvel_cli/src/packaging/package_model.dart';
import 'package:test/test.dart';

void main() {
  group('dvLinuxPackageProblem', () {
    String? problem({
      String platform = 'linux',
      String format = 'deb',
      String? arch,
      String profile = 'release',
      DVLinuxArch host = DVLinuxArch.x64,
    }) => dvLinuxPackageProblem(platform: platform, format: format, requestedArch: arch, profile: profile, host: host);

    test('is fine for linux and web-server on this machine', () {
      expect(problem(), isNull);
      expect(problem(platform: 'web-server', format: 'tarball'), isNull);
      expect(problem(arch: 'x64'), isNull);
      expect(problem(arch: 'x86_64'), isNull);
    });

    test('a format that is not a Linux package is not this code\'s business', () {
      expect(problem(format: 'aab'), isNull);
      expect(dvIsLinuxPackageFormat('aab'), isFalse);
      expect(dvIsLinuxPackageFormat('deb'), isTrue);
      expect(dvIsLinuxPackageFormat('docker-distroless'), isTrue);
    });

    test('names the targets the formats belong to', () {
      expect(problem(platform: 'android'), contains('dartvel build linux'));
      expect(problem(platform: 'web'), contains('web-server'));
    });

    test('refuses another architecture than this machine (nothing here cross-compiles)', () {
      expect(problem(arch: 'arm64'), allOf(contains('arm64'), contains('machine')));
      expect(problem(arch: 'arm64', host: DVLinuxArch.arm64), isNull);
    });

    test('refuses an architecture that is not one', () {
      expect(problem(arch: 'riscv'), contains('x64'));
    });

    test('refuses a development build: packaging one ships a debug app', () {
      expect(problem(profile: 'development'), contains('release'));
    });
  });

  group('every registered format has a name --format can take', () {
    test('names are unique and lowercase', () {
      final List<String> names = dvPackageFormatNames();
      expect(names.toSet().length, names.length);
      for (final String name in names) {
        expect(name, matches(RegExp(r'^[a-z][a-z0-9-]*$')));
      }
      expect(names, containsAll(<String>['deb', 'rpm', 'snap', 'pacman', 'apk', 'appimage', 'tarball', 'nix', 'flatpak']));
    });
  });

  group('dvBuildLinuxPackage', () {
    late Directory project;
    setUp(() {
      project = Directory.systemTemp.createTempSync('pkgproject');
      File('${project.path}/pubspec.yaml').writeAsStringSync(
        'name: shop_server\nversion: 2.4.1+3\ndescription: A server.\n'
        'dartvel:\n  package:\n    maintainer: Shop Team <shop@example.com>\n    license: MIT\n',
      );
      Directory('${project.path}/build').createSync();
      File('${project.path}/build/server').writeAsStringSync('#!/bin/sh\necho up\n');
      Process.runSync('chmod', <String>['755', '${project.path}/build/server']);
    });
    tearDown(() => project.deleteSync(recursive: true));

    test('without the server library it is a problem, not a guess at the dependencies', () {
      final DVLinuxPackageResult result = dvBuildLinuxPackage(
        root: project.path,
        platform: 'web-server',
        format: 'deb',
        arch: DVLinuxArch.host,
      );
      expect(result.path, isNull);
      expect(result.problem, contains('native library'));
    });

    test('web-server becomes build/packages/<name>_<version>_<arch>.deb', () {
      final DVLinuxPackageResult result = dvBuildLinuxPackage(
        root: project.path,
        platform: 'web-server',
        format: 'deb',
        arch: DVLinuxArch.host,
        serverLibrary: '../dartvel_shelf/lib/native/linux-${DVLinuxArch.host.cli}/libdartvel_shelf.so',
      );
      expect(result.problem, isNull, reason: result.problem);
      expect(result.path, '${project.path}/build/packages/shop-server_2.4.1-1_${DVLinuxArch.host.deb}.deb');
      expect(File(result.path!).existsSync(), isTrue);
    });

    test('the server\'s embedded native library counts: its glibc and libgcc_s are the package\'s too', () {
      final String library = '../dartvel_shelf/lib/native/linux-${DVLinuxArch.host.cli}/libdartvel_shelf.so';
      if (!File(library).existsSync()) {
        markTestSkipped('run from packages/dartvel_cli with the repository checked out');
        return;
      }
      final DVLinuxPackageResult result = dvBuildLinuxPackage(
        root: project.path,
        platform: 'web-server',
        format: 'deb',
        arch: DVLinuxArch.host,
        serverLibrary: library,
      );
      expect(result.problem, isNull, reason: result.problem);
      final String control = Process.runSync('dpkg-deb', <String>['--field', result.path!, 'Depends']).stdout as String;
      expect(control, contains('libc6 (>= 2.34)'));
      expect(control, contains('libgcc-s1'));
    });

    test('a missing maintainer is a problem, not a stack trace', () {
      File('${project.path}/pubspec.yaml').writeAsStringSync('name: shop_server\nversion: 1.0.0\ndescription: x\n');
      final DVLinuxPackageResult result = dvBuildLinuxPackage(
        root: project.path,
        platform: 'web-server',
        format: 'deb',
        arch: DVLinuxArch.host,
        serverLibrary: '../dartvel_shelf/lib/native/linux-${DVLinuxArch.host.cli}/libdartvel_shelf.so',
      );
      expect(result.path, isNull);
      expect(result.problem, contains('dartvel.package.maintainer'));
    });

    test('nothing built yet is a problem that says what to run', () {
      File('${project.path}/build/server').deleteSync();
      final DVLinuxPackageResult result = dvBuildLinuxPackage(
        root: project.path,
        platform: 'web-server',
        format: 'deb',
        arch: DVLinuxArch.host,
      );
      expect(result.problem, contains('build/server'));
    });
  });
}
