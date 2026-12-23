// How a built Dartvel application becomes a package spec: where its files
// install, what it depends on, and which mistakes are refused instead of
// producing a package that installs and then does not start.
import 'dart:io';

import 'package:dartvel_cli/src/packaging/linux_package.dart';
import 'package:dartvel_cli/src/packaging/package_model.dart';
import 'package:test/test.dart';

/// A tiny Flutter-bundle-shaped directory: the executable, data, a library,
/// the desktop entry and an icon, as `dartvel build linux` leaves them.
Directory _bundle({bool desktop = true}) {
  final Directory dir = Directory.systemTemp.createTempSync('bundle');
  File('${dir.path}/shop')
    ..writeAsStringSync('#!/bin/sh\necho shop\n')
    ..createSync();
  Process.runSync('chmod', <String>['755', '${dir.path}/shop']);
  Directory('${dir.path}/data/flutter_assets').createSync(recursive: true);
  File('${dir.path}/data/flutter_assets/AssetManifest.json').writeAsStringSync('{}');
  Directory('${dir.path}/lib').createSync();
  File('${dir.path}/lib/libapp.so').writeAsBytesSync(<int>[1, 2, 3]);
  if (desktop) {
    File('${dir.path}/shop.desktop').writeAsStringSync(
      '[Desktop Entry]\nType=Application\nName=Shop\nIcon=shop\nExec=shop %U\nTerminal=false\n',
    );
    Directory('${dir.path}/share/icons/hicolor/256x256/apps').createSync(recursive: true);
    File('${dir.path}/share/icons/hicolor/256x256/apps/shop.png').writeAsBytesSync(<int>[137, 80, 78, 71]);
    Directory('${dir.path}/share/mime/packages').createSync(recursive: true);
    File('${dir.path}/share/mime/packages/shop.xml').writeAsStringSync('<mime-info/>');
  }
  return dir;
}

DVPackageConfig _config({String? maintainer = 'Shop Team <shop@example.com>'}) => DVPackageConfig(
  name: 'shop',
  version: '2.4.1',
  description: 'A shop.',
  maintainer: maintainer,
);

void main() {
  group('dvPackageConfigOf', () {
    test('reads pubspec and dartvel.package', () {
      final DVPackageConfig config = dvPackageConfigOf(
        pubspec: <Object?, Object?>{'name': 'my_shop', 'version': '2.4.1+9', 'description': 'Sells things.'},
        dartvel: <Object?, Object?>{
          'package': <Object?, Object?>{
            'maintainer': 'Ada <ada@example.com>',
            'license': 'MIT',
            'homepage': 'https://example.com',
            'depends': <Object?>['git'],
            'appId': 'com.example.Shop',
            'release': 3,
          },
        },
      );
      expect(config.name, 'my_shop');
      expect(config.version, '2.4.1');
      expect(config.maintainer, 'Ada <ada@example.com>');
      expect(config.license, 'MIT');
      expect(config.depends, <String>['git']);
      expect(config.appId, 'com.example.Shop');
      expect(config.release, 3);
    });

    test('--build-name wins over the pubspec version', () {
      final DVPackageConfig config = dvPackageConfigOf(
        pubspec: <Object?, Object?>{'name': 'a_b', 'version': '1.0.0+1', 'description': 'x'},
        dartvel: const <Object?, Object?>{},
        buildName: '1.1.0',
      );
      expect(config.version, '1.1.0');
    });

    test('a missing version is refused, naming the file to fix', () {
      expect(
        () => dvPackageConfigOf(
          pubspec: <Object?, Object?>{'name': 'a_b', 'description': 'x'},
          dartvel: const <Object?, Object?>{},
        ),
        throwsA(isA<FormatException>().having((e) => e.message, 'message', contains('pubspec.yaml'))),
      );
    });

    test('with no dartvel.package.appId, the application id is the package id', () {
      final DVPackageConfig config = dvPackageConfigOf(
        pubspec: <Object?, Object?>{'name': 'my_shop', 'version': '1.0.0', 'description': 'x'},
        dartvel: <Object?, Object?>{
          'app': <Object?, Object?>{'id': 'digital.sigmadev.my_shop'},
        },
      );
      expect(config.appId, 'digital.sigmadev.my_shop');
    });

    test('an app id that is not reverse DNS is refused', () {
      expect(
        () => dvPackageConfigOf(
          pubspec: <Object?, Object?>{'name': 'a_b', 'version': '1.0.0', 'description': 'x'},
          dartvel: <Object?, Object?>{
            'package': <Object?, Object?>{'appId': 'shop'},
          },
        ),
        throwsFormatException,
      );
    });
  });

  group('dvPlanBundlePackage', () {
    late Directory bundle;
    setUp(() => bundle = _bundle());
    tearDown(() => bundle.deleteSync(recursive: true));

    DVPackageSpec plan({DVPackageConfig? config}) => dvPlanBundlePackage(
      config: config ?? _config(),
      bundleDirectory: bundle.path,
      executableName: 'shop',
      arch: DVLinuxArch.host,
      sourceDateEpoch: 1765400000,
    );

    test('installs the bundle under /usr/lib/<name> with a launcher in /usr/bin', () {
      final DVPackageSpec spec = plan();
      final Map<String, DVPackageEntry> byPath = <String, DVPackageEntry>{
        for (final DVPackageEntry e in spec.entries) e.path: e,
      };
      expect(byPath['/usr/lib/shop/shop']!.mode & 0x49, 0x49, reason: 'keeps its executable bit');
      expect(byPath['/usr/lib/shop/data/flutter_assets/AssetManifest.json'], isNotNull);
      expect(byPath['/usr/lib/shop/lib/libapp.so'], isNotNull);
      expect(byPath['/usr/bin/shop']!.kind, DVEntryKind.symlink);
      expect(byPath['/usr/bin/shop']!.linkTarget, '../lib/shop/shop');
      expect(spec.mainExecutable, '/usr/lib/shop/shop');
      expect(spec.kind, DVPackageKind.gui);
    });

    test('moves the desktop entry, icon and mime info to /usr/share, not under the app', () {
      final DVPackageSpec spec = plan();
      final Set<String> paths = <String>{for (final DVPackageEntry e in spec.entries) e.path};
      expect(spec.desktopFile, '/usr/share/applications/dev.dartvel.Shop.desktop');
      expect(paths, contains('/usr/share/applications/dev.dartvel.Shop.desktop'));
      expect(paths, contains('/usr/share/icons/hicolor/256x256/apps/shop.png'));
      expect(paths, contains('/usr/share/mime/packages/shop.xml'));
      expect(paths, isNot(contains('/usr/lib/shop/shop.desktop')));
      expect(paths.any((String p) => p.startsWith('/usr/lib/shop/share/')), isFalse);
      expect(spec.iconFile, '/usr/share/icons/hicolor/256x256/apps/shop.png');
    });

    test('every file has its parent directories listed before it', () {
      final DVPackageSpec spec = plan();
      final Set<String> seen = <String>{};
      for (final DVPackageEntry e in spec.entries) {
        final String parent = e.path.substring(0, e.path.lastIndexOf('/'));
        if (parent.isNotEmpty) expect(seen, contains(parent), reason: '${e.path} before $parent');
        if (e.kind == DVEntryKind.directory) seen.add(e.path);
      }
    });

    test('ships a copyright file naming the licence', () {
      final DVPackageSpec spec = plan(
        config: DVPackageConfig(
          name: 'shop',
          version: '2.4.1',
          description: 'A shop.',
          maintainer: 'Shop Team <shop@example.com>',
          license: 'MIT',
        ),
      );
      final DVPackageEntry copyright = spec.entries.firstWhere((DVPackageEntry e) => e.path == '/usr/share/doc/shop/copyright');
      expect(String.fromCharCodes(copyright.read()), contains('MIT'));
    });

    test('refuses a package with no maintainer, saying where to set it', () {
      expect(
        () => plan(config: _config(maintainer: null)),
        throwsA(isA<FormatException>().having((e) => e.message, 'message', contains('dartvel.package.maintainer'))),
      );
    });

    test('refuses a bundle that was built for the other architecture', () {
      final DVLinuxArch other = DVLinuxArch.host == DVLinuxArch.x64 ? DVLinuxArch.arm64 : DVLinuxArch.x64;
      final File elf = File('/bin/ls');
      elf.copySync('${bundle.path}/lib/libother.so');
      expect(
        () => dvPlanBundlePackage(
          config: _config(),
          bundleDirectory: bundle.path,
          executableName: 'shop',
          arch: other,
        ),
        throwsA(isA<FormatException>().having((e) => e.message, 'message', contains('libother.so'))),
      );
    });

    test('a bundle with no executable of that name is refused', () {
      expect(
        () => dvPlanBundlePackage(
          config: _config(),
          bundleDirectory: bundle.path,
          executableName: 'nothing',
          arch: DVLinuxArch.host,
        ),
        throwsFormatException,
      );
    });
  });

  group('dvPlanBinaryPackage', () {
    test('a server binary installs as /usr/bin/<name> and is a server', () {
      final Directory dir = Directory.systemTemp.createTempSync('server');
      addTearDown(() => dir.deleteSync(recursive: true));
      final File binary = File('${dir.path}/server')..writeAsStringSync('#!/bin/sh\n');
      final DVPackageSpec spec = dvPlanBinaryPackage(
        config: _config(),
        binaryPath: binary.path,
        kind: DVPackageKind.server,
        arch: DVLinuxArch.host,
      );
      expect(spec.kind, DVPackageKind.server);
      expect(spec.mainExecutable, '/usr/bin/shop');
      final DVPackageEntry installed = spec.entries.firstWhere((DVPackageEntry e) => e.path == '/usr/bin/shop');
      expect(installed.mode, 493);
      expect(installed.source, binary.path);
    });

    test('needsFrom decides the dependencies (a launcher script has none of its own)', () {
      final Directory dir = Directory.systemTemp.createTempSync('cli');
      addTearDown(() => dir.deleteSync(recursive: true));
      final File launcher = File('${dir.path}/dartvel')..writeAsStringSync('#!/bin/sh\n');
      final String ls = File('/bin/ls').resolveSymbolicLinksSync();
      final DVPackageSpec spec = dvPlanBinaryPackage(
        config: _config(),
        binaryPath: launcher.path,
        kind: DVPackageKind.cli,
        arch: DVLinuxArch.host,
        needsFrom: <String>[ls],
      );
      expect(spec.needs.glibcFloor, isNotNull);
      expect(spec.needs.sonames, contains('libc.so.6'));
    });
  });
}
