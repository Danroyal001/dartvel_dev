/// From a built Dartvel application to the [DVPackageSpec] every Linux
/// package format is written from.
///
/// `dartvel build linux` leaves a Flutter bundle; `dartvel build web-server`
/// leaves one executable. Both become the same kind of description here:
/// where each file installs, what the binaries need, who maintains it. The
/// formats (`deb`, `rpm`, ...) then only differ in how they write it down.
///
/// Imports only `dart:` libraries.
library;

import 'dart:convert';
import 'dart:io';

import '../build/app_id.dart' show dvAppIdOf;
import 'elf_needs.dart';
import 'package_model.dart';

/// What `pubspec.yaml` and `dartvel.package` say about a package.
class DVPackageConfig {
  const DVPackageConfig({
    required this.name,
    required this.version,
    required this.description,
    this.maintainer,
    this.homepage,
    this.license,
    this.section = 'devel',
    this.depends = const <String>[],
    this.suggests = const <String>[],
    this.appId,
    this.release = 1,
    this.summary,
  });

  /// The pubspec name (`my_shop`); each format derives its own legal name.
  final String name;
  final String version;
  final String description;

  /// `Name <address>`; required by every format that has one.
  final String? maintainer;
  final String? homepage;

  /// SPDX expression.
  final String? license;
  final String section;
  final List<String> depends;
  final List<String> suggests;

  /// Reverse-DNS application id.
  final String? appId;
  final int release;

  /// One line; defaults to the first sentence of [description].
  final String? summary;
}

/// Reads the package facts from the parsed `pubspec.yaml` and its `dartvel:`
/// object. [buildName] (`--build-name`) overrides the pubspec version.
DVPackageConfig dvPackageConfigOf({
  required Map<Object?, Object?> pubspec,
  required Map<Object?, Object?> dartvel,
  String? buildName,
}) {
  final Object? declared = dartvel['package'];
  final Map<Object?, Object?> section = declared is Map ? declared.cast<Object?, Object?>() : const <Object?, Object?>{};
  String? text(String key) {
    final Object? value = section[key];
    return value is String && value.trim().isNotEmpty ? value.trim() : null;
  }

  List<String> list(String key) {
    final Object? value = section[key];
    return value is List ? <String>[for (final Object? item in value) '$item'] : const <String>[];
  }

  final Object? rawName = pubspec['name'];
  if (rawName is! String || rawName.isEmpty) {
    throw const FormatException('pubspec.yaml has no name.');
  }
  final String? versionText = buildName ?? (pubspec['version'] is String ? pubspec['version']! as String : null);
  if (versionText == null || versionText.trim().isEmpty) {
    throw const FormatException('pubspec.yaml has no version: a package needs one (or pass --build-name).');
  }
  final String version = versionText.trim().split('+').first;
  // dartvel.package.appId when the package needs its own, else the
  // application's one id (dartvel.app.id).
  final String? appId = text('appId') ?? dvAppIdOf(pubspec: pubspec, dartvel: dartvel).id;
  if (appId != null && !RegExp(r'^[A-Za-z][A-Za-z0-9_-]*(\.[A-Za-z][A-Za-z0-9_-]*){2,}$').hasMatch(appId)) {
    throw FormatException('dartvel.package.appId "$appId" is not a reverse-DNS id such as com.example.Shop.');
  }
  final Object? release = section['release'];
  final String description = pubspec['description'] is String ? (pubspec['description']! as String).trim() : rawName;
  return DVPackageConfig(
    name: rawName,
    version: version,
    description: text('description') ?? description,
    summary: text('summary'),
    maintainer: text('maintainer'),
    homepage: text('homepage') ?? (pubspec['homepage'] is String ? pubspec['homepage']! as String : null),
    license: text('license'),
    section: text('section') ?? 'devel',
    depends: list('depends'),
    suggests: list('suggests'),
    appId: appId,
    release: release is int && release > 0 ? release : 1,
  );
}

String _requireMaintainer(DVPackageConfig config) {
  final String? maintainer = config.maintainer;
  if (maintainer == null || !RegExp(r'^.+ <[^<>@\s]+@[^<>@\s]+>$').hasMatch(maintainer)) {
    throw const FormatException(
      'A package names who maintains it. Set dartvel.package.maintainer in pubspec.yaml '
      'to "Name <address@example.com>".',
    );
  }
  return maintainer;
}

String _summaryOf(DVPackageConfig config) {
  final String text = (config.summary ?? config.description).split(RegExp(r'\n|(?<=\.)\s')).first.trim();
  final String line = text.endsWith('.') ? text.substring(0, text.length - 1) : text;
  return line.length > 80 ? '${line.substring(0, 77)}...' : line;
}

String _pascal(String name) => name
    .split(RegExp(r'[_\-.]+'))
    .where((String part) => part.isNotEmpty)
    .map((String part) => part[0].toUpperCase() + part.substring(1))
    .join();

String _installName(String pubspecName) => pubspecName.toLowerCase().replaceAll('_', '-');

DVPackageEntry _copyright(DVPackageConfig config) => DVPackageEntry.generated(
  '/usr/share/doc/${_installName(config.name)}/copyright',
  utf8.encode(
    '${config.name} ${config.version}\n'
    '${config.maintainer == null ? '' : 'Maintainer: ${config.maintainer}\n'}'
    '${config.homepage == null ? '' : 'Homepage: ${config.homepage}\n'}'
    '${config.license == null ? 'All rights reserved.\n' : 'License: ${config.license}\n'}',
  ),
);

/// Adds every missing parent directory of every entry, parents first.
List<DVPackageEntry> dvWithParentDirectories(List<DVPackageEntry> entries) {
  final Set<String> declared = <String>{
    for (final DVPackageEntry e in entries)
      if (e.kind == DVEntryKind.directory) e.path,
  };
  final List<DVPackageEntry> out = <DVPackageEntry>[];
  void ensure(String directory) {
    if (directory.isEmpty || declared.contains(directory)) return;
    ensure(directory.substring(0, directory.lastIndexOf('/')));
    declared.add(directory);
    out.add(DVPackageEntry.directory(directory));
  }

  final List<DVPackageEntry> ordered = <DVPackageEntry>[...entries]
    ..sort((DVPackageEntry a, DVPackageEntry b) => a.path.compareTo(b.path));
  for (final DVPackageEntry entry in ordered) {
    ensure(entry.path.substring(0, entry.path.lastIndexOf('/')));
    if (entry.kind == DVEntryKind.directory) {
      if (out.every((DVPackageEntry e) => e.path != entry.path)) out.add(entry);
    } else {
      out.add(entry);
    }
  }
  return out;
}

int _modeOf(File file) => file.statSync().mode & 4095;

/// The spec for the Flutter bundle `dartvel build linux` wrote into
/// [bundleDirectory] (`build/linux/<arch>/release/bundle`).
///
/// The bundle goes under `/usr/lib/<name>/` whole, so the executable still
/// finds its `data/` and `lib/` beside it, with a launcher symlink in
/// `/usr/bin`. The desktop entry, icons and MIME info the build wrote inside
/// the bundle move to `/usr/share`, where a desktop looks for them.
DVPackageSpec dvPlanBundlePackage({
  required DVPackageConfig config,
  required String bundleDirectory,
  required String executableName,
  required DVLinuxArch arch,
  int? sourceDateEpoch,
}) {
  final String maintainer = _requireMaintainer(config);
  final Directory bundle = Directory(bundleDirectory);
  if (!File('${bundle.path}/$executableName').existsSync()) {
    throw FormatException('The bundle $bundleDirectory has no executable named $executableName.');
  }
  final String install = _installName(config.name);
  final String appId = config.appId ?? 'dev.dartvel.${_pascal(config.name)}';
  final String libraryDirectory = '/usr/lib/$install';
  final List<DVPackageEntry> entries = <DVPackageEntry>[];
  final List<String> binaries = <String>[];
  final Set<String> carried = <String>{};
  String? desktopFile;
  String? iconFile;

  final List<FileSystemEntity> found = bundle.listSync(recursive: true, followLinks: false)
    ..sort((FileSystemEntity a, FileSystemEntity b) => a.path.compareTo(b.path));
  for (final FileSystemEntity item in found) {
    final String relative = item.path.substring(bundle.path.length + 1);
    if (item is Directory) continue;
    if (item is Link) {
      final String target = item.targetSync();
      entries.add(DVPackageEntry.symlink('$libraryDirectory/$relative', target));
      continue;
    }
    final File file = item as File;
    if (relative == '$executableName.desktop') {
      desktopFile = '/usr/share/applications/$appId.desktop';
      entries.add(DVPackageEntry.file(desktopFile, source: file.path));
      continue;
    }
    if (relative.startsWith('share/')) {
      final String target = '/usr/$relative';
      // The 256 PNG when there is one (snap, AppImage and flatpak take one
      // file, and the bundle now carries every hicolor size from 16 up).
      if (RegExp(r'^share/icons/.+\.(png|svg)$').hasMatch(relative) && relative.contains('/apps/') &&
          (iconFile == null || (relative.contains('/256x256/') && !iconFile.contains('/256x256/')))) {
        iconFile = target;
      }
      entries.add(DVPackageEntry.file(target, source: file.path, mode: 420));
      continue;
    }
    entries.add(DVPackageEntry.file('$libraryDirectory/$relative', source: file.path, mode: _modeOf(file)));
    binaries.add(file.path);
    if (relative.endsWith('.so') || relative.contains('.so.')) carried.add(relative.split('/').last);
  }
  entries.add(DVPackageEntry.symlink('/usr/bin/$executableName', '../lib/$install/$executableName'));
  entries.add(_copyright(config));

  final List<String> wrong = dvWrongArchitecture(binaries, arch);
  if (wrong.isNotEmpty) {
    throw FormatException(
      'The bundle was not built for ${arch.cli}: ${wrong.map((String path) => path.substring(bundle.path.length + 1)).join(', ')}. '
      'Build it on a ${arch.cli} machine (a Flutter Linux build does not cross-compile).',
    );
  }
  return DVPackageSpec(
    name: install,
    version: config.version,
    release: config.release,
    arch: arch,
    maintainer: maintainer,
    summary: _summaryOf(config),
    description: config.description,
    homepage: config.homepage,
    license: config.license,
    section: config.section,
    entries: dvWithParentDirectories(entries),
    needs: dvElfNeedsOf(binaries, carried: carried),
    extraDepends: config.depends,
    suggests: config.suggests,
    sourceDateEpoch: sourceDateEpoch,
    kind: DVPackageKind.gui,
    mainExecutable: '$libraryDirectory/$executableName',
    desktopFile: desktopFile,
    iconFile: iconFile,
    appId: appId,
  );
}

/// The spec for one executable: the `build/server` a web-server build writes
/// (kind server) or a command line tool (kind cli, which Dartvel's own CLI
/// is). It installs as `/usr/bin/<name>`.
///
/// [needsFrom] names the ELF files whose needs the package has. By default
/// that is the binary itself; a launcher script that unpacks a bundle on first
/// run (the Dartvel CLI) passes the unpacked files.
DVPackageSpec dvPlanBinaryPackage({
  required DVPackageConfig config,
  required String binaryPath,
  required DVPackageKind kind,
  required DVLinuxArch arch,
  List<String>? needsFrom,
  int? sourceDateEpoch,
  String? commandName,
}) {
  final String maintainer = _requireMaintainer(config);
  final String install = _installName(config.name);
  final String command = commandName ?? install;
  final List<String> scan = needsFrom ?? <String>[binaryPath];
  final List<String> wrong = dvWrongArchitecture(scan, arch);
  if (wrong.isNotEmpty) {
    throw FormatException(
      'Not built for ${arch.cli}: ${wrong.join(', ')}. A package for ${arch.cli} must carry ${arch.cli} binaries.',
    );
  }
  return DVPackageSpec(
    name: install,
    version: config.version,
    release: config.release,
    arch: arch,
    maintainer: maintainer,
    summary: _summaryOf(config),
    description: config.description,
    homepage: config.homepage,
    license: config.license,
    section: config.section,
    entries: dvWithParentDirectories(<DVPackageEntry>[
      DVPackageEntry.file('/usr/bin/$command', source: binaryPath, mode: 493),
      _copyright(config),
    ]),
    needs: dvElfNeedsOf(scan),
    extraDepends: config.depends,
    suggests: config.suggests,
    sourceDateEpoch: sourceDateEpoch,
    kind: kind,
    mainExecutable: '/usr/bin/$command',
  );
}
