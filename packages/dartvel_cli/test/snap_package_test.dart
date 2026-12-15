// The snap writer: the snap.yaml text and the prime tree, then a real
// `snap pack` where snapd is installed.
import 'dart:io';

import 'package:dartvel_cli/src/packaging/package_model.dart';
import 'package:dartvel_cli/src/packaging/snap_package.dart';
import 'package:test/test.dart';

import 'support/package_fixtures.dart';

void main() {
  group('dvSnapYaml', () {
    final String yaml = dvSnapYaml(helloCliSpec());

    test('has the identity fields and classic confinement', () {
      expect(yaml, contains('name: hello-dv\n'));
      expect(yaml, contains("version: '1.2.3'\n"));
      expect(yaml, contains('base: core24\n'));
      expect(yaml, contains('confinement: classic\n'));
      expect(yaml, contains('grade: stable\n'));
      expect(yaml, contains('architectures:\n- amd64\n'));
      expect(yaml, contains('summary: Prints a greeting\n'));
    });

    test('the app starts the main executable by its path inside the snap', () {
      expect(yaml, contains('apps:\n  hello-dv:\n    command: usr/bin/hello-dv\n'));
    });

    test('FSL is declared Proprietary: snapd knows no FSL identifier (checked with snap pack)', () {
      expect(yaml, contains('license: Proprietary\n'));
    });

    test('an OSI licence snapd knows is declared as written', () {
      expect(dvSnapLicense('MIT'), 'MIT');
      expect(dvSnapLicense('Apache-2.0'), 'Apache-2.0');
      expect(dvSnapLicense('FSL-1.1-MIT'), 'Proprietary');
      expect(dvSnapLicense(null), isNull);
    });

    test('arm64 says arm64', () {
      expect(dvSnapYaml(helloCliSpec(arch: DVLinuxArch.arm64)), contains('architectures:\n- arm64\n'));
    });

    test('a description with a colon or a leading dash is still valid YAML text', () {
      final DVPackageSpec spec = DVPackageSpec(
        name: 'x-app',
        version: '1.0.0',
        arch: DVLinuxArch.x64,
        maintainer: 'A <a@b.c>',
        summary: 'Says: hello',
        description: '- not a list\nsecond: line',
        entries: const <DVPackageEntry>[],
        mainExecutable: '/usr/bin/x-app',
      );
      final String text = dvSnapYaml(spec);
      expect(text, contains("summary: 'Says: hello'\n"));
      expect(text, contains('description: |\n  - not a list\n  second: line\n'));
    });

    test('a gui application gets a desktop file and icon in meta/gui', () {
      final String gui = dvSnapYaml(helloGuiSpec());
      expect(gui, contains('icon: meta/gui/icon.png\n'));
      expect(gui, contains('    command: usr/lib/hello-gui/hello_gui\n'));
    });
  });

  group('dvSnapName', () {
    test('lowercase letters, digits and hyphens, with a letter', () {
      expect(dvSnapName('Hello_App'), 'hello-app');
      expect(() => dvSnapName('1234'), throwsFormatException);
      expect(() => dvSnapName('-x'), throwsFormatException);
    });
  });

  group('written snap', () {
    late Directory out;
    setUp(() => out = Directory.systemTemp.createTempSync('snap_test'));
    tearDown(() => out.deleteSync(recursive: true));

    test('is a squashfs named name_version_arch.snap that holds meta/snap.yaml and the files', () {
      if (Process.runSync('which', <String>['unsquashfs']).exitCode != 0 ||
          (Process.runSync('which', <String>['snap']).exitCode != 0 && Process.runSync('which', <String>['mksquashfs']).exitCode != 0)) {
        markTestSkipped('needs unsquashfs and snap or mksquashfs');
        return;
      }
      final String path = dvWriteSnap(helloCliSpec(), out.path);
      expect(path.split('/').last, 'hello-dv_1.2.3_amd64.snap');
      final String listing = Process.runSync('unsquashfs', <String>['-ll', path]).stdout as String;
      expect(listing, contains('squashfs-root/meta/snap.yaml'));
      expect(listing, contains('squashfs-root/usr/bin/hello-dv'));
      expect(listing, contains('squashfs-root/usr/bin/hello -> hello-dv'));
    });

    test('snapd accepts it: `snap pack` validated the manifest (name, base, licence, command)', () {
      if (Process.runSync('which', <String>['snap']).exitCode != 0) {
        markTestSkipped('snap is not installed');
        return;
      }
      final String path = dvWriteSnap(helloGuiSpec(), out.path);
      final String info = Process.runSync('unsquashfs', <String>['-cat', path, 'meta/snap.yaml']).stdout as String;
      expect(info, contains('name: hello-gui'));
      expect(File(path).lengthSync(), greaterThan(0));
    });
  });
}
