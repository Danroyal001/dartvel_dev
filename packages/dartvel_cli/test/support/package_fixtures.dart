// Package specs the format writers' tests build artifacts from.
import 'dart:convert';
import 'dart:io';

import 'package:dartvel_cli/src/packaging/package_model.dart';

/// A command line tool: `/usr/bin/hello-dv` (a shell script that prints
/// "Hello from Dartvel 1.2.3"), a symlink `/usr/bin/hello`, a generated
/// copyright file.
DVPackageSpec helloCliSpec({
  DVLinuxArch arch = DVLinuxArch.x64,
  String version = '1.2.3',
  int release = 1,
}) => DVPackageSpec(
  name: 'hello-dv',
  version: version,
  release: release,
  arch: arch,
  maintainer: 'Dartvel Test <test@dartvel.dev>',
  summary: 'Prints a greeting',
  description: 'A test package.\n\nIt prints a greeting and exits.',
  homepage: 'https://dartvel.dev',
  license: 'FSL-1.1-MIT',
  kind: DVPackageKind.cli,
  mainExecutable: '/usr/bin/hello-dv',
  sourceDateEpoch: 1765400000,
  entries: <DVPackageEntry>[
    const DVPackageEntry.directory('/usr'),
    const DVPackageEntry.directory('/usr/bin'),
    DVPackageEntry.generated(
      '/usr/bin/hello-dv',
      utf8.encode('#!/bin/sh\necho "Hello from Dartvel $version"\n'),
      mode: 493,
    ),
    const DVPackageEntry.symlink('/usr/bin/hello', 'hello-dv'),
    const DVPackageEntry.directory('/usr/share'),
    const DVPackageEntry.directory('/usr/share/doc'),
    const DVPackageEntry.directory('/usr/share/doc/hello-dv'),
    DVPackageEntry.generated('/usr/share/doc/hello-dv/copyright', utf8.encode('FSL-1.1-MIT\n')),
  ],
);

/// A graphical application laid out the way a Flutter Linux bundle is
/// packaged: the bundle under `/usr/lib/<name>/`, a launcher symlink in
/// `/usr/bin`, a desktop entry and a 256 px icon. The "executable" is a shell
/// script so a container can run it without a display.
DVPackageSpec helloGuiSpec({DVLinuxArch arch = DVLinuxArch.x64, String version = '1.2.3'}) {
  final List<int> png = base64.decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
  );
  return DVPackageSpec(
    name: 'hello-gui',
    version: version,
    arch: arch,
    maintainer: 'Dartvel Test <test@dartvel.dev>',
    summary: 'A graphical greeting',
    description: 'A test application with a window.',
    homepage: 'https://dartvel.dev',
    license: 'FSL-1.1-MIT',
    kind: DVPackageKind.gui,
    appId: 'dev.dartvel.HelloGui',
    mainExecutable: '/usr/lib/hello-gui/hello_gui',
    desktopFile: '/usr/share/applications/dev.dartvel.HelloGui.desktop',
    iconFile: '/usr/share/icons/hicolor/256x256/apps/hello-gui.png',
    sourceDateEpoch: 1765400000,
    entries: <DVPackageEntry>[
      const DVPackageEntry.directory('/usr'),
      const DVPackageEntry.directory('/usr/lib'),
      const DVPackageEntry.directory('/usr/lib/hello-gui'),
      DVPackageEntry.generated(
        '/usr/lib/hello-gui/hello_gui',
        utf8.encode('#!/bin/sh\necho "Hello window"\n'),
        mode: 493,
      ),
      const DVPackageEntry.directory('/usr/lib/hello-gui/data'),
      DVPackageEntry.generated('/usr/lib/hello-gui/data/asset.txt', utf8.encode('asset\n')),
      const DVPackageEntry.directory('/usr/bin'),
      const DVPackageEntry.symlink('/usr/bin/hello_gui', '../lib/hello-gui/hello_gui'),
      const DVPackageEntry.directory('/usr/share'),
      const DVPackageEntry.directory('/usr/share/applications'),
      DVPackageEntry.generated(
        '/usr/share/applications/dev.dartvel.HelloGui.desktop',
        utf8.encode(
          '[Desktop Entry]\nType=Application\nName=Hello GUI\nExec=hello_gui %U\nIcon=hello-gui\nTerminal=false\nCategories=Utility;\n',
        ),
      ),
      const DVPackageEntry.directory('/usr/share/icons'),
      const DVPackageEntry.directory('/usr/share/icons/hicolor'),
      const DVPackageEntry.directory('/usr/share/icons/hicolor/256x256'),
      const DVPackageEntry.directory('/usr/share/icons/hicolor/256x256/apps'),
      DVPackageEntry.generated('/usr/share/icons/hicolor/256x256/apps/hello-gui.png', png),
    ],
  );
}

/// The real Dartvel CLI release binary for container checks, from
/// `DARTVEL_RELEASE_BINARY` (a path to dartvel-linux-amd64 or -arm64), or null.
String? realReleaseBinary() {
  final String? path = Platform.environment['DARTVEL_RELEASE_BINARY'];
  return path != null && File(path).existsSync() ? path : null;
}

/// Whether `docker` answers on this machine.
bool dockerAvailable() => Process.runSync('docker', <String>['info']).exitCode == 0;
