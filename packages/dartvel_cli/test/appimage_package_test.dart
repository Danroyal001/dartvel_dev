// The AppImage writer: an ELF runtime followed by a squashfs of an AppDir.
// The runtime is the project's own type 2 build, pinned by version and digest.
// What matters is that the file runs, so the tests run it (without FUSE, with
// --appimage-extract-and-run) as well as reading its parts.
import 'dart:convert';
import 'dart:io';

import 'package:dartvel_cli/src/packaging/appimage_package.dart';
import 'package:dartvel_cli/src/packaging/elf_needs.dart';
import 'package:dartvel_cli/src/packaging/package_model.dart';
import 'package:dartvel_cli/src/packaging/tarball_package.dart';
import 'package:test/test.dart';

import 'support/package_fixtures.dart';

bool _have(String program) => Process.runSync('which', <String>[program]).exitCode == 0;

/// The real runtime for [arch], or null (and the test is skipped) when it is
/// neither cached nor downloadable here.
List<int>? _runtime(DVLinuxArch arch) {
  try {
    return dvAppImageRuntime(arch);
  } on Object {
    return null;
  }
}

void main() {
  late Directory work;
  setUp(() => work = Directory.systemTemp.createTempSync('appimage_test'));
  tearDown(() => work.deleteSync(recursive: true));

  group('the pinned runtime', () {
    test('names one release and one digest per architecture', () {
      expect(dvAppImageRuntimeVersion, matches(RegExp(r'^\d{8}$')));
      for (final DVLinuxArch arch in DVLinuxArch.values) {
        expect(dvAppImageRuntimeSha256[arch], matches(RegExp(r'^[0-9a-f]{64}$')));
      }
      expect(dvAppImageRuntimeSha256[DVLinuxArch.x64], isNot(dvAppImageRuntimeSha256[DVLinuxArch.arm64]));
    });

    test('a runtime whose digest is not the pinned one is refused, not used', () {
      final Directory dir = Directory('${work.path}/rt')..createSync();
      File('${dir.path}/runtime-x86_64').writeAsBytesSync(utf8.encode('not the runtime'));
      expect(
        () => dvAppImageRuntime(DVLinuxArch.x64, runtimeDirectory: dir.path),
        throwsA(isA<StateError>().having((e) => e.message, 'message', contains('runtime-x86_64'))),
      );
    });

    test('a runtime directory without the file says so', () {
      expect(
        () => dvAppImageRuntime(DVLinuxArch.arm64, runtimeDirectory: work.path),
        throwsA(isA<StateError>().having((e) => e.message, 'message', contains('runtime-aarch64'))),
      );
    });

    test('the cached or downloaded runtime is the verified type 2 ELF for its architecture', () {
      for (final DVLinuxArch arch in DVLinuxArch.values) {
        final List<int>? runtime = _runtime(arch);
        if (runtime == null) {
          markTestSkipped('the AppImage runtime is neither cached nor downloadable here');
          return;
        }
        expect(dvSha256Hex(runtime), dvAppImageRuntimeSha256[arch]);
        // ELF magic, then the AppImage type 2 marker "AI\x02" at offset 8.
        expect(runtime.sublist(0, 4), <int>[0x7f, 0x45, 0x4c, 0x46]);
        expect(runtime.sublist(8, 11), <int>[0x41, 0x49, 0x02]);
        final File file = File('${work.path}/rt-${arch.cli}')..writeAsBytesSync(runtime);
        expect(dvReadElf(file.path)!.machine, dvElfMachineOf(arch));
      }
    });
  });

  group('the AppDir', () {
    test('a command line tool gets AppRun, a desktop entry, an icon and its files under usr', () {
      final Map<String, DVPackageEntry> dir = <String, DVPackageEntry>{
        for (final DVPackageEntry e in dvAppDirEntries(helloCliSpec())) e.path: e,
      };
      expect(dir.keys, containsAll(<String>[
        '/AppRun',
        '/hello-dv.desktop',
        '/hello-dv.png',
        '/.DirIcon',
        '/usr/bin/hello-dv',
        '/usr/bin/hello',
        '/usr/share/doc/hello-dv/copyright',
      ]));
      expect(dir['/AppRun']!.mode, 493);
      expect(dir['/usr/bin/hello']!.linkTarget, 'hello-dv');
      final String desktop = utf8.decode(dir['/hello-dv.desktop']!.read());
      expect(desktop, contains('Exec=hello-dv\n'));
      expect(desktop, contains('Terminal=true\n'));
      expect(desktop, contains('Icon=hello-dv\n'));
      expect(desktop, contains('X-AppImage-Version=1.2.3\n'));
    });

    test('the generated icon is a real PNG', () {
      final DVPackageEntry icon = dvAppDirEntries(helloCliSpec()).firstWhere((DVPackageEntry e) => e.path == '/hello-dv.png');
      final List<int> bytes = icon.read();
      expect(bytes.sublist(0, 8), <int>[0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]);
      expect(ascii.decode(bytes.sublist(12, 16)), 'IHDR');
    });

    test('a graphical application keeps its own desktop entry, named by its id, and its own icon', () {
      final Map<String, DVPackageEntry> dir = <String, DVPackageEntry>{
        for (final DVPackageEntry e in dvAppDirEntries(helloGuiSpec())) e.path: e,
      };
      expect(dir.keys, containsAll(<String>[
        '/dev.dartvel.HelloGui.desktop',
        '/hello-gui.png',
        '/.DirIcon',
        '/usr/lib/hello-gui/hello_gui',
        '/usr/share/metainfo/dev.dartvel.HelloGui.appdata.xml',
      ]));
      final String desktop = utf8.decode(dir['/dev.dartvel.HelloGui.desktop']!.read());
      expect(desktop, contains('Name=Hello GUI\n'));
      expect(desktop, contains('Icon=hello-gui\n'));
      expect(desktop, isNot(contains('Terminal=true')));
      expect(desktop, contains('X-AppImage-Version=1.2.3\n'));
      final String metainfo = utf8.decode(dir['/usr/share/metainfo/dev.dartvel.HelloGui.appdata.xml']!.read());
      expect(metainfo, contains('<id>dev.dartvel.HelloGui</id>'));
      expect(metainfo, contains('<release version="1.2.3"'));
      expect(metainfo, contains('<project_license>FSL-1.1-MIT</project_license>'));
      expect(metainfo, contains('<launchable type="desktop-id">dev.dartvel.HelloGui.desktop</launchable>'));
    });

    test('AppRun runs the main executable from inside the mounted image', () {
      final String run = utf8.decode(dvAppDirEntries(helloGuiSpec()).firstWhere((DVPackageEntry e) => e.path == '/AppRun').read());
      expect(run, startsWith('#!/bin/sh\n'));
      expect(run, contains('"\$HERE/usr/lib/hello-gui/hello_gui" "\$@"'));
      expect(run, isNot(contains('LD_LIBRARY_PATH')), reason: 'no library sits directly in usr/lib, so none is added to the search path');
    });

    test('a library directly under usr/lib puts usr/lib on the library path', () {
      final DVPackageSpec base = helloGuiSpec();
      final DVPackageSpec spec = DVPackageSpec(
        name: base.name,
        version: base.version,
        arch: base.arch,
        maintainer: base.maintainer,
        summary: base.summary,
        description: base.description,
        kind: base.kind,
        mainExecutable: base.mainExecutable,
        entries: <DVPackageEntry>[...base.entries, DVPackageEntry.generated('/usr/lib/libfoo.so.1', utf8.encode('x'))],
      );
      final String run = utf8.decode(dvAppDirEntries(spec).firstWhere((DVPackageEntry e) => e.path == '/AppRun').read());
      expect(run, contains('LD_LIBRARY_PATH="\$HERE/usr/lib'));
    });

    test('text that would break XML or a desktop line is escaped, not passed through', () {
      final DVPackageSpec spec = DVPackageSpec(
        name: 'odd',
        version: '1.0.0',
        arch: DVLinuxArch.x64,
        maintainer: 'A <a@b.c>',
        summary: 'Fish & Chips <b>',
        description: 'Tom & Jerry\n\nSecond paragraph <x>',
        kind: DVPackageKind.gui,
        appId: 'dev.dartvel.Odd',
        mainExecutable: '/usr/bin/odd',
        desktopFile: '/usr/share/applications/dev.dartvel.Odd.desktop',
        iconFile: '/usr/share/icons/hicolor/256x256/apps/odd.png',
        entries: <DVPackageEntry>[
          DVPackageEntry.generated('/usr/bin/odd', utf8.encode('#!/bin/sh\n'), mode: 493),
          DVPackageEntry.generated('/usr/share/applications/dev.dartvel.Odd.desktop', utf8.encode('[Desktop Entry]\nName=Odd\nExec=odd\nIcon=odd\nType=Application\n')),
          DVPackageEntry.generated('/usr/share/icons/hicolor/256x256/apps/odd.png', helloGuiSpec().entries.last.read()),
        ],
      );
      final String metainfo = utf8.decode(dvAppDirEntries(spec).firstWhere((DVPackageEntry e) => e.path.endsWith('.appdata.xml')).read());
      expect(metainfo, contains('Fish &amp; Chips &lt;b&gt;'));
      expect(metainfo, contains('<p>Tom &amp; Jerry</p>'));
      expect(metainfo, contains('<p>Second paragraph &lt;x&gt;</p>'));
    });
  });

  group('dvAppImageName', () {
    test('is name-version-arch.AppImage with the uname -m word', () {
      expect(dvAppImageName(helloCliSpec()), 'hello-dv-1.2.3-x86_64.AppImage');
      expect(dvAppImageName(helloCliSpec(arch: DVLinuxArch.arm64)), 'hello-dv-1.2.3-aarch64.AppImage');
    });
  });

  group('update information', () {
    test('names the GitHub release and the zsync file for this architecture', () {
      expect(
        dvAppImageUpdateInformation(owner: 'Danroyal001', repository: 'dartvel_dev', name: 'dartvel', arch: DVLinuxArch.x64),
        'gh-releases-zsync|Danroyal001|dartvel_dev|latest|dartvel-*-x86_64.AppImage.zsync',
      );
    });

    test('is written into the runtime section, padded, and the runtime still starts with its ELF header', () {
      final List<int>? runtime = _runtime(DVLinuxArch.x64);
      if (runtime == null) {
        markTestSkipped('the AppImage runtime is neither cached nor downloadable here');
        return;
      }
      const String info = 'gh-releases-zsync|a|b|latest|c-*-x86_64.AppImage.zsync';
      final List<int> changed = dvEmbedUpdateInformation(runtime, info);
      expect(changed.length, runtime.length);
      expect(changed.sublist(0, 64), runtime.sublist(0, 64));
      final String text = latin1.decode(changed);
      expect(text, contains(info));
      expect(latin1.decode(runtime), isNot(contains(info)));
    });

    test('too long for the section is refused', () {
      final List<int>? runtime = _runtime(DVLinuxArch.x64);
      if (runtime == null) {
        markTestSkipped('the AppImage runtime is neither cached nor downloadable here');
        return;
      }
      expect(() => dvEmbedUpdateInformation(runtime, 'x' * 5000), throwsFormatException);
    });
  });

  group('written file', () {
    test('is runtime + squashfs, executable, and deterministic', () {
      if (!_have('mksquashfs') || _runtime(DVLinuxArch.x64) == null) {
        markTestSkipped('needs mksquashfs and the AppImage runtime');
        return;
      }
      final String path = dvWriteAppImage(helloCliSpec(), work.path);
      expect(path, '${work.path}/hello-dv-1.2.3-x86_64.AppImage');
      expect(File(path).statSync().mode & 0x49, 0x49, reason: 'executable by owner, group and others');
      final List<int> bytes = File(path).readAsBytesSync();
      final int offset = _runtime(DVLinuxArch.x64)!.length;
      expect(ascii.decode(bytes.sublist(offset, offset + 4)), 'hsqs');
      File(path).deleteSync();
      expect(File(dvWriteAppImage(helloCliSpec(), work.path)).readAsBytesSync(), bytes);
    });

    test('an arm64 AppImage is built on any host and carries the arm64 runtime', () {
      if (!_have('mksquashfs') || _runtime(DVLinuxArch.arm64) == null) {
        markTestSkipped('needs mksquashfs and the AppImage runtime');
        return;
      }
      final String path = dvWriteAppImage(helloCliSpec(arch: DVLinuxArch.arm64), work.path);
      expect(path.endsWith('hello-dv-1.2.3-aarch64.AppImage'), isTrue);
      expect(dvReadElf(path)!.machine, 183);
    });

    test('squashfs lists the AppDir and AppRun, run from the extracted tree, prints the greeting', () {
      if (!_have('mksquashfs') || !_have('unsquashfs') || _runtime(DVLinuxArch.x64) == null) {
        markTestSkipped('needs squashfs-tools and the AppImage runtime');
        return;
      }
      final String path = dvWriteAppImage(helloCliSpec(), work.path);
      final int offset = _runtime(DVLinuxArch.x64)!.length;
      final String listing = Process.runSync('unsquashfs', <String>['-o', '$offset', '-ll', path]).stdout as String;
      expect(listing, contains('squashfs-root/AppRun'));
      expect(listing, contains('squashfs-root/usr/bin/hello -> hello-dv'));
      expect(listing, contains('squashfs-root/.DirIcon'));
      final ProcessResult extract = Process.runSync('unsquashfs', <String>['-o', '$offset', '-d', '${work.path}/tree', path]);
      expect(extract.exitCode, 0, reason: '${extract.stderr}');
      final ProcessResult run = Process.runSync('${work.path}/tree/AppRun', <String>[]);
      expect(run.stdout, contains('Hello from Dartvel 1.2.3'));
    });

    test('the file itself runs without FUSE: --appimage-extract-and-run, then --appimage-extract', () {
      if (!_have('mksquashfs') || _runtime(DVLinuxArch.x64) == null || DVLinuxArch.host != DVLinuxArch.x64) {
        markTestSkipped('needs mksquashfs, the runtime and an x86-64 host');
        return;
      }
      final String path = dvWriteAppImage(helloCliSpec(), work.path);
      final ProcessResult run = Process.runSync(path, <String>['--appimage-extract-and-run'], environment: <String, String>{'PATH': Platform.environment['PATH']!, 'HOME': work.path, 'TMPDIR': work.path});
      expect(run.exitCode, 0, reason: '${run.stdout}${run.stderr}');
      expect(run.stdout, contains('Hello from Dartvel 1.2.3'));
      final ProcessResult extract = Process.runSync(path, <String>['--appimage-extract'], workingDirectory: work.path);
      expect(extract.exitCode, 0, reason: '${extract.stdout}${extract.stderr}');
      expect(File('${work.path}/squashfs-root/AppRun').existsSync(), isTrue);
      expect(Process.runSync('${work.path}/squashfs-root/AppRun', <String>[]).stdout, contains('Hello from Dartvel 1.2.3'));
    });

    test('the file reports the update information it was given', () {
      if (!_have('mksquashfs') || _runtime(DVLinuxArch.x64) == null || DVLinuxArch.host != DVLinuxArch.x64) {
        markTestSkipped('needs mksquashfs, the runtime and an x86-64 host');
        return;
      }
      const String info = 'gh-releases-zsync|Danroyal001|dartvel_dev|latest|hello-dv-*-x86_64.AppImage.zsync';
      final String path = dvWriteAppImage(helloCliSpec(), work.path, updateInformation: info);
      final ProcessResult result = Process.runSync(path, <String>['--appimage-updateinformation']);
      expect(result.exitCode, 0, reason: '${result.stdout}${result.stderr}');
      expect((result.stdout as String).trim(), info);
    });

    test('a spec for a graphical application builds and its desktop entry validates', () {
      if (!_have('mksquashfs') || _runtime(DVLinuxArch.x64) == null) {
        markTestSkipped('needs mksquashfs and the AppImage runtime');
        return;
      }
      final String path = dvWriteAppImage(helloGuiSpec(), work.path);
      final int offset = _runtime(DVLinuxArch.x64)!.length;
      expect(Process.runSync('unsquashfs', <String>['-o', '$offset', '-d', '${work.path}/gui', path]).exitCode, 0);
      expect(File('${work.path}/gui/dev.dartvel.HelloGui.desktop').existsSync(), isTrue);
      expect(File('${work.path}/gui/hello-gui.png').existsSync(), isTrue);
      if (_have('desktop-file-validate')) {
        final ProcessResult v = Process.runSync('desktop-file-validate', <String>['${work.path}/gui/dev.dartvel.HelloGui.desktop']);
        expect(v.exitCode, 0, reason: '${v.stdout}${v.stderr}');
      }
    });
  });

  group('in a clean container, with no FUSE', () {
    test('debian-slim runs the AppImage by extracting it', () {
      if (!dockerAvailable() || !_have('mksquashfs') || _runtime(DVLinuxArch.x64) == null) {
        markTestSkipped('needs docker, mksquashfs and the AppImage runtime');
        return;
      }
      final ProcessResult images = Process.runSync('docker', <String>['image', 'inspect', 'debian:stable-slim']);
      if (images.exitCode != 0) {
        markTestSkipped('debian:stable-slim is not pulled');
        return;
      }
      final String path = dvWriteAppImage(helloCliSpec(), work.path);
      final ProcessResult run = Process.runSync('docker', <String>[
        'run', '--rm', '-v', '${work.path}:/w:ro', 'debian:stable-slim', 'sh', '-c',
        'cd /tmp && cp /w/hello-dv-1.2.3-x86_64.AppImage x && ./x --appimage-extract-and-run && ./x --appimage-extract >/dev/null && ./squashfs-root/AppRun',
      ]);
      expect(run.exitCode, 0, reason: '${run.stdout}${run.stderr}');
      expect('Hello from Dartvel 1.2.3'.allMatches(run.stdout as String).length, 2);
      expect(path, isNotEmpty);
    });
  });
}
