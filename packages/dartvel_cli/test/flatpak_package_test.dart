// The Flatpak writer: a manifest, the files Flatpak exports (desktop entry,
// icon, appstream metadata) and the text of our own remote's .flatpakrepo and
// .flatpakref. A wrong value is silent: an icon not named after the app id is
// never shown, a desktop file not named after the app id is never listed, and
// a remote whose key is not the repository's refuses every install. So the
// pure text is asserted here and the real thing is built in a container.
import 'dart:convert';
import 'dart:io';

import 'package:dartvel_cli/src/packaging/flatpak_package.dart';
import 'package:dartvel_cli/src/packaging/package_model.dart';
import 'package:test/test.dart';

import 'support/package_fixtures.dart';

void main() {
  group('dvFlatpakAppId', () {
    test('is the spec app id when it is reverse-DNS', () {
      expect(dvFlatpakAppId(helloGuiSpec()), 'dev.dartvel.HelloGui');
    });
    test('refuses a spec without one, saying how to set it', () {
      expect(
        () => dvFlatpakAppId(helloCliSpec()),
        throwsA(isA<FormatException>().having((FormatException e) => e.message, 'message', contains('appId'))),
      );
    });
    test('refuses an id that Flatpak would reject', () {
      final DVPackageSpec spec = const DVPackageSpec(
        name: 'x1', version: '1.0.0', arch: DVLinuxArch.x64, maintainer: 'a <a@b.c>', summary: 's', description: 'd',
        appId: 'nodots', entries: <DVPackageEntry>[],
      );
      expect(() => dvFlatpakAppId(spec), throwsFormatException);
    });
  });

  group('dvFlatpakDesktopEntry', () {
    test('points Icon at the app id and keeps Exec', () {
      final String entry = dvFlatpakDesktopEntry(
        '[Desktop Entry]\nType=Application\nName=Hello\nExec=hello_gui %U\nIcon=hello-gui\n',
        appId: 'dev.dartvel.HelloGui',
      );
      expect(entry, contains('Icon=dev.dartvel.HelloGui\n'));
      expect(entry, contains('Exec=hello_gui %U\n'));
      expect(entry, isNot(contains('Icon=hello-gui')));
    });
    test('adds the Icon line when there is none', () {
      final String entry = dvFlatpakDesktopEntry('[Desktop Entry]\nType=Application\nName=Hello\nExec=x\n', appId: 'a.b.C');
      expect(entry, contains('Icon=a.b.C\n'));
    });
  });

  group('dvFlatpakMetainfo', () {
    final String xml = dvFlatpakMetainfo(helloGuiSpec(), date: '2026-12-10');
    test('names the component after the app id and launches its desktop file', () {
      expect(xml, contains('<id>dev.dartvel.HelloGui</id>'));
      expect(xml, contains('<launchable type="desktop-id">dev.dartvel.HelloGui.desktop</launchable>'));
      expect(xml, contains('<release version="1.2.3" date="2026-12-10"/>'));
    });
    test('declares a proprietary-style licence for the source-available FSL, not an open source one', () {
      expect(xml, contains('<project_license>LicenseRef-proprietary=https://fsl.software</project_license>'));
      expect(xml, contains('<metadata_license>CC0-1.0</metadata_license>'));
    });
    test('escapes markup in the summary', () {
      final DVPackageSpec spec = const DVPackageSpec(
        name: 'x1', version: '1.0.0', arch: DVLinuxArch.x64, maintainer: 'a <a@b.c>', summary: 'Tom & <Jerry>',
        description: 'd', appId: 'a.b.C', entries: <DVPackageEntry>[],
      );
      expect(dvFlatpakMetainfo(spec, date: '2026-12-10'), contains('<summary>Tom &amp; &lt;Jerry&gt;</summary>'));
    });
  });

  group('dvFlatpakRepoFile and dvFlatpakRefFile', () {
    test('the repo file names the url, the title and the key', () {
      final String text = dvFlatpakRepoFile(url: 'https://flatpak.dartvel.dev/repo/', gpgKey: <int>[1, 2, 3, 250]);
      expect(text, startsWith('[Flatpak Repo]\n'));
      expect(text, contains('Url=https://flatpak.dartvel.dev/repo/\n'));
      expect(text, contains('Title=Dartvel\n'));
      expect(text, contains('GPGKey=${base64.encode(<int>[1, 2, 3, 250])}\n'));
      expect(text, endsWith('\n'));
    });
    test('the ref file names the app, the branch, the remote and the runtime repo', () {
      final String text = dvFlatpakRefFile(
        appId: 'dev.dartvel.HelloGui',
        title: 'Hello GUI',
        url: 'https://flatpak.dartvel.dev/repo/',
        gpgKey: <int>[9, 9],
      );
      expect(text, startsWith('[Flatpak Ref]\n'));
      expect(text, contains('Name=dev.dartvel.HelloGui\n'));
      expect(text, contains('Branch=stable\n'));
      expect(text, contains('Url=https://flatpak.dartvel.dev/repo/\n'));
      expect(text, contains('IsRuntime=false\n'));
      expect(text, contains('RuntimeRepo=https://dl.flathub.org/repo/flathub.flatpakrepo\n'));
      expect(text, contains('GPGKey=${base64.encode(<int>[9, 9])}\n'));
    });
    test('a key line is one line (no wrapping), which the format requires', () {
      final String text = dvFlatpakRepoFile(url: 'https://x/', gpgKey: List<int>.filled(3000, 7));
      expect(text.split('\n').where((String l) => l.startsWith('GPGKey=')).length, 1);
    });
    test('a url without a trailing slash is refused: ostree resolves paths against it', () {
      expect(() => dvFlatpakRepoFile(url: 'https://x/repo', gpgKey: <int>[1]), throwsFormatException);
    });
  });

  group('dvFlatpakBuilderArguments', () {
    test('builds into a repo, signs with the named key and names the arch and branch', () {
      final List<String> args = dvFlatpakBuilderArguments(
        arch: DVLinuxArch.arm64,
        repo: '/r',
        buildDirectory: '/b',
        manifest: '/m/dev.dartvel.HelloGui.yml',
        gpgKey: '90E541549E54A48B5834D976C249694E4FABD2A8',
        gpgHome: '/g',
      );
      expect(args, containsAllInOrder(<String>['--arch=aarch64', '--repo=/r', '--default-branch=stable']));
      expect(args, contains('--gpg-sign=90E541549E54A48B5834D976C249694E4FABD2A8'));
      expect(args, contains('--gpg-homedir=/g'));
      expect(args.last, '/m/dev.dartvel.HelloGui.yml');
      expect(args, contains('--force-clean'));
    });
    test('without a key it does not sign (a local test build)', () {
      final List<String> args = dvFlatpakBuilderArguments(
        arch: DVLinuxArch.x64, repo: '/r', buildDirectory: '/b', manifest: '/m.yml',
      );
      expect(args.where((String a) => a.startsWith('--gpg')), isEmpty);
    });
  });

  group('dvWriteFlatpak', () {
    late Directory out;
    setUp(() => out = Directory.systemTemp.createTempSync('flatpak_test'));
    tearDown(() => out.deleteSync(recursive: true));

    test('writes the manifest, desktop file, icon, metainfo and payload', () {
      final String path = dvWriteFlatpak(helloGuiSpec(), out.path);
      expect(path, '${out.path}/hello-gui-1.2.3-flatpak');
      for (final String file in <String>[
        'dev.dartvel.HelloGui.yml',
        'dev.dartvel.HelloGui.desktop',
        'dev.dartvel.HelloGui.png',
        'dev.dartvel.HelloGui.metainfo.xml',
        'hello-gui-1.2.3-x86_64.tar.gz',
      ]) {
        expect(File('$path/$file').existsSync(), isTrue, reason: file);
      }
    });

    test('the payload leaves out the files Flatpak exports under another name', () {
      final String path = dvWriteFlatpak(helloGuiSpec(), out.path);
      final String listing = Process.runSync('tar', <String>['-tzf', '$path/hello-gui-1.2.3-x86_64.tar.gz']).stdout as String;
      expect(listing, contains('./usr/lib/hello-gui/hello_gui'));
      expect(listing, isNot(contains('applications/dev.dartvel.HelloGui.desktop')));
      expect(listing, isNot(contains('hello-gui.png')));
    });

    test('the manifest runs the right command on a GNOME runtime with a pinned payload', () {
      final String path = dvWriteFlatpak(helloGuiSpec(), out.path);
      final String manifest = File('$path/dev.dartvel.HelloGui.yml').readAsStringSync();
      expect(manifest, contains('app-id: dev.dartvel.HelloGui\n'));
      expect(manifest, contains('runtime: org.gnome.Platform\n'));
      expect(manifest, contains('runtime-version: "$dvFlatpakRuntimeVersion"\n'));
      expect(manifest, contains('sdk: org.gnome.Sdk\n'));
      expect(manifest, contains('command: hello_gui\n'));
      expect(manifest, contains('- --socket=wayland\n'));
      expect(manifest, contains('- --socket=fallback-x11\n'));
      expect(manifest, contains('- --device=dri\n'));
      expect(manifest, contains('- --share=ipc\n'));
      expect(manifest, contains('only-arches: [x86_64]\n'));
      final String sha = RegExp(r'sha256: ([0-9a-f]{64})').firstMatch(manifest)![1]!;
      final ProcessResult sum = Process.runSync('sha256sum', <String>['$path/hello-gui-1.2.3-x86_64.tar.gz']);
      if (sum.exitCode == 0) expect(sha, (sum.stdout as String).split(' ').first);
      expect(manifest, contains('install -Dm644 dev.dartvel.HelloGui.desktop /app/share/applications/dev.dartvel.HelloGui.desktop'));
      expect(manifest, contains('/app/share/icons/hicolor/256x256/apps/dev.dartvel.HelloGui.png'));
      expect(manifest, contains('/app/share/metainfo/dev.dartvel.HelloGui.metainfo.xml'));
    });

    test('the exported desktop file points at the exported icon', () {
      final String path = dvWriteFlatpak(helloGuiSpec(), out.path);
      expect(File('$path/dev.dartvel.HelloGui.desktop').readAsStringSync(), contains('Icon=dev.dartvel.HelloGui\n'));
    });

    test('a second architecture is added to the same manifest, and the first is kept', () {
      dvWriteFlatpak(helloGuiSpec(), out.path);
      final String path = dvWriteFlatpak(helloGuiSpec(arch: DVLinuxArch.arm64), out.path);
      final String manifest = File('$path/dev.dartvel.HelloGui.yml').readAsStringSync();
      expect(manifest, contains('only-arches: [x86_64]'));
      expect(manifest, contains('only-arches: [aarch64]'));
      expect(File('$path/hello-gui-1.2.3-aarch64.tar.gz').existsSync(), isTrue);
    });

    test('a release url replaces the local path when given', () {
      final String path = dvWriteFlatpak(helloGuiSpec(), out.path, urlBase: 'https://example.test/v1.2.3/');
      final String manifest = File('$path/dev.dartvel.HelloGui.yml').readAsStringSync();
      expect(manifest, contains('url: https://example.test/v1.2.3/hello-gui-1.2.3-x86_64.tar.gz\n'));
      expect(manifest, isNot(contains('path: hello-gui-1.2.3-x86_64.tar.gz')));
    });

    test('building twice gives the same bytes', () {
      final String path = dvWriteFlatpak(helloGuiSpec(), out.path);
      final Map<String, List<int>> first = <String, List<int>>{
        for (final FileSystemEntity f in Directory(path).listSync()) f.path: File(f.path).readAsBytesSync(),
      };
      dvWriteFlatpak(helloGuiSpec(), out.path);
      for (final MapEntry<String, List<int>> e in first.entries) {
        expect(File(e.key).readAsBytesSync(), e.value, reason: e.key);
      }
    });

    test('a server application gets the network and no window', () {
      final DVPackageSpec spec = DVPackageSpec(
        name: 'shop', version: '1.0.0', arch: DVLinuxArch.x64, maintainer: 'a <a@b.c>', summary: 's', description: 'd',
        kind: DVPackageKind.server, appId: 'dev.dartvel.Shop', mainExecutable: '/usr/bin/shop', sourceDateEpoch: 1,
        entries: <DVPackageEntry>[
          const DVPackageEntry.directory('/usr'),
          const DVPackageEntry.directory('/usr/bin'),
          DVPackageEntry.generated('/usr/bin/shop', utf8.encode('#!/bin/sh\n'), mode: 493),
        ],
      );
      final String manifest = File('${dvWriteFlatpak(spec, out.path)}/dev.dartvel.Shop.yml').readAsStringSync();
      expect(manifest, contains('- --share=network\n'));
      expect(manifest, isNot(contains('--socket=wayland')));
      expect(manifest, isNot(contains('--device=dri')));
    });

    test('a command line tool can be written on request, with the home folder and no window', () {
      final DVPackageSpec cli = DVPackageSpec(
        name: 'tool', version: '1.0.0', arch: DVLinuxArch.x64, maintainer: 'a <a@b.c>', summary: 's', description: 'd',
        kind: DVPackageKind.cli, appId: 'dev.dartvel.Tool', mainExecutable: '/usr/bin/tool', sourceDateEpoch: 1,
        entries: <DVPackageEntry>[DVPackageEntry.generated('/usr/bin/tool', utf8.encode('#!/bin/sh\n'), mode: 493)],
      );
      final String manifest = File('${dvWriteFlatpak(cli, out.path, allowCommandLine: true)}/dev.dartvel.Tool.yml').readAsStringSync();
      expect(manifest, contains('- --filesystem=home\n'));
      expect(manifest, isNot(contains('--socket=wayland')));
    });

    test('a command line tool runs on the freedesktop runtime: it needs no GTK, so the runtime is a third of the size', () {
      final DVPackageSpec cli = DVPackageSpec(
        name: 'tool', version: '1.0.0', arch: DVLinuxArch.x64, maintainer: 'a <a@b.c>', summary: 's', description: 'd',
        kind: DVPackageKind.cli, appId: 'dev.dartvel.Tool', mainExecutable: '/usr/bin/tool', sourceDateEpoch: 1,
        entries: <DVPackageEntry>[DVPackageEntry.generated('/usr/bin/tool', utf8.encode('#!/bin/sh\n'), mode: 493)],
      );
      final String manifest = File('${dvWriteFlatpak(cli, out.path, allowCommandLine: true)}/dev.dartvel.Tool.yml').readAsStringSync();
      expect(manifest, contains('runtime: $dvFlatpakCliRuntime\n'));
      expect(manifest, contains('runtime-version: "$dvFlatpakCliRuntimeVersion"\n'));
      expect(manifest, contains('sdk: $dvFlatpakCliSdk\n'));
      expect(manifest, isNot(contains('org.gnome')));
    });

    test('a command line tool is described to AppStream as a console application with no launcher', () {
      final DVPackageSpec cli = DVPackageSpec(
        name: 'tool', version: '1.0.0', arch: DVLinuxArch.x64, maintainer: 'a <a@b.c>', summary: 's', description: 'd',
        kind: DVPackageKind.cli, appId: 'dev.dartvel.Tool', mainExecutable: '/usr/bin/tool', sourceDateEpoch: 1,
        entries: <DVPackageEntry>[DVPackageEntry.generated('/usr/bin/tool', utf8.encode('#!/bin/sh\n'), mode: 493)],
      );
      final String metainfo = dvFlatpakMetainfo(cli, date: '2026-12-11');
      expect(metainfo, contains('<component type="console-application">'));
      expect(metainfo, isNot(contains('<launchable')));
    });

    test('a command line tool is refused: a sandbox cannot run the host toolchain it exists to drive', () {
      expect(
        () => dvWriteFlatpak(helloCliSpec(), out.path),
        throwsA(isA<FormatException>().having((FormatException e) => e.message, 'message', contains('sandbox'))),
      );
    });
  });
}
