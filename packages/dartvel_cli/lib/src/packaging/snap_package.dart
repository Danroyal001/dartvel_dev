/// The snap writer: `dartvel build linux --format snap`.
///
/// A snap is a squashfs of the application with `meta/snap.yaml` describing
/// it. Dartvel applications are packaged with classic confinement: a
/// development tool has to run the host's Flutter, Dart, git and compilers and
/// write anywhere in the user's project, which a strict snap cannot do (no
/// access to dotfiles such as `~/.dartvel` or `~/.pub-cache`, no way to run
/// host programs). A classic snap is granted by the Snap Store after a manual
/// request on forum.snapcraft.io, per snap name; until then it installs with
/// `snap install --dangerous --classic`.
///
/// Imports only `dart:` libraries.
library;

import 'dart:convert';
import 'dart:io';

import 'package_model.dart';

/// A legal snap name: lowercase letters, digits and single hyphens, at least
/// one letter, not starting or ending with a hyphen.
String dvSnapName(String pubspecName) {
  final String name = pubspecName.trim().toLowerCase().replaceAll('_', '-');
  if (!RegExp(r'^[a-z0-9]+(-[a-z0-9]+)*$').hasMatch(name) || !RegExp('[a-z]').hasMatch(name) || name.length > 40) {
    throw FormatException('"$pubspecName" cannot be a snap name (lowercase letters, digits and single hyphens, with a letter, up to 40).');
  }
  return name;
}

/// Quotes [value] for a one-line YAML scalar when it needs it.
String _scalar(String value) {
  final bool plain = RegExp(r'^[A-Za-z0-9][A-Za-z0-9 ._/+()-]*$').hasMatch(value) &&
      !value.contains(': ') &&
      !RegExp(r'^(true|false|null|yes|no|on|off|[0-9.]+)$', caseSensitive: false).hasMatch(value);
  return plain ? value : "'${value.replaceAll("'", "''")}'";
}

String _block(String value) => value.trim().split('\n').map((String line) => '  ${line.trimRight()}').join('\n');

/// `meta/snap.yaml` for [spec].
String dvSnapYaml(DVPackageSpec spec) {
  final String name = dvSnapName(spec.name);
  final String? executable = spec.mainExecutable;
  final StringBuffer out = StringBuffer()
    ..writeln('name: $name')
    ..writeln("version: '${spec.version}'")
    ..writeln('summary: ${_scalar(spec.summary)}')
    ..writeln('description: |')
    ..writeln(_block(spec.description))
    ..writeln('base: core24')
    ..writeln('confinement: classic')
    ..writeln('grade: stable')
    ..writeln('architectures:')
    ..writeln('- ${spec.arch.snap}');
  final String? license = dvSnapLicense(spec.license);
  if (license != null) out.writeln('license: $license');
  if (spec.iconFile != null) out.writeln('icon: meta/gui/icon.png');
  if (executable != null) {
    out
      ..writeln('apps:')
      ..writeln('  $name:')
      ..writeln('    command: ${executable.substring(1)}');
  }
  return out.toString();
}

/// Writes `<name>_<version>_<arch>.snap` into [outputDirectory].
///
/// The tree is packed by `snap pack` (snapd checks the manifest as the store
/// does) where snapd is installed, and by `mksquashfs` with the same options
/// otherwise.
String dvWriteSnap(DVPackageSpec spec, String outputDirectory) {
  final String name = dvSnapName(spec.name);
  final Directory work = Directory.systemTemp.createTempSync('dartvel_snap');
  try {
    final Directory prime = Directory('${work.path}/prime')..createSync();
    for (final DVPackageEntry entry in spec.entries) {
      final String target = '${prime.path}${entry.path}';
      switch (entry.kind) {
        case DVEntryKind.directory:
          Directory(target).createSync(recursive: true);
        case DVEntryKind.symlink:
          Directory(target.substring(0, target.lastIndexOf('/'))).createSync(recursive: true);
          Link(target).createSync(entry.linkTarget!);
        case DVEntryKind.file:
          Directory(target.substring(0, target.lastIndexOf('/'))).createSync(recursive: true);
          File(target).writeAsBytesSync(entry.read());
          Process.runSync('chmod', <String>[(entry.mode & 511).toRadixString(8), target]);
      }
    }
    Directory('${prime.path}/meta/gui').createSync(recursive: true);
    File('${prime.path}/meta/snap.yaml').writeAsStringSync(dvSnapYaml(spec));
    if (spec.desktopFile != null && spec.mainExecutable != null) {
      final String desktop = _snapDesktop(File('${prime.path}${spec.desktopFile}').readAsStringSync(), name);
      File('${prime.path}/meta/gui/$name.desktop').writeAsStringSync(desktop);
    }
    if (spec.iconFile != null) {
      File('${prime.path}${spec.iconFile}').copySync('${prime.path}/meta/gui/icon.png');
    }
    final Directory out = Directory(outputDirectory)..createSync(recursive: true);
    final String path = '${out.path}/${name}_${spec.version}_${spec.arch.snap}.snap';
    if (File(path).existsSync()) File(path).deleteSync();
    final bool haveSnap = Process.runSync('which', <String>['snap']).exitCode == 0;
    final ProcessResult packed = haveSnap
        ? Process.runSync('snap', <String>['pack', '--filename=${path.split('/').last}', prime.path, out.path])
        : Process.runSync('mksquashfs', <String>[
            prime.path,
            path,
            '-noappend',
            '-comp',
            'xz',
            '-no-xattrs',
            '-no-fragments',
            '-all-root',
            '-mkfs-time',
            '${spec.sourceDateEpoch ?? DateTime.now().millisecondsSinceEpoch ~/ 1000}',
          ]);
    if (packed.exitCode != 0 || !File(path).existsSync()) {
      throw FormatException('${haveSnap ? 'snap pack' : 'mksquashfs'} failed: ${utf8.decode(utf8.encode('${packed.stderr}${packed.stdout}'))}');
    }
    return path;
  } finally {
    work.deleteSync(recursive: true);
  }
}

/// The desktop entry as snapd wants it: `Exec` names the snap's app, the icon
/// is the one inside the snap.
String _snapDesktop(String entry, String snapName) => <String>[
  for (final String line in const LineSplitter().convert(entry))
    if (line.startsWith('Exec='))
      'Exec=$snapName${line.contains(' %') ? ' ${line.substring(line.indexOf(' %') + 1)}' : ''}'
    else if (line.startsWith('Icon='))
      r'Icon=${SNAP}/meta/gui/icon.png'
    else
      line,
  '',
].join('\n');

/// Licences `snap pack` accepts as SPDX identifiers (snapd carries its own
/// list). Anything else is declared `Proprietary`, the one other value the
/// store takes: snapd rejects `FSL-1.1-MIT` and any `LicenseRef-` as unknown
/// (checked with `snap pack`), so a source-available licence is not
/// expressible. The snap's description and the repository carry the real one.
const Set<String> _snapdLicenses = <String>{
  'MIT', 'Apache-2.0', 'BSD-2-Clause', 'BSD-3-Clause', 'ISC', 'MPL-2.0', 'GPL-2.0-only', 'GPL-2.0-or-later',
  'GPL-3.0-only', 'GPL-3.0-or-later', 'LGPL-2.1-only', 'LGPL-3.0-only', 'AGPL-3.0-only', 'Unlicense', '0BSD', 'Zlib',
};

String? dvSnapLicense(String? spdx) {
  if (spdx == null) return null;
  return _snapdLicenses.contains(spdx) ? spdx : 'Proprietary';
}
