/// The Flatpak writer: `dartvel build linux --format flatpak`.
///
/// Flatpak builds an application from a manifest inside a runtime, so this
/// writes what `flatpak-builder` needs rather than a finished bundle:
///
///     <name>-<version>-flatpak/
///       <appId>.yml                    the manifest
///       <appId>.desktop                launcher entry, Icon= pointing at the app id
///       <appId>.<png|svg>              icon, named after the app id (Flatpak exports only those)
///       <appId>.metainfo.xml           AppStream metadata
///       <name>-<version>-<arch>.tar.gz the install tree (one per architecture)
///       flatpak-sources.json           which architectures are in the manifest
///
/// A second architecture written into the same directory is added to the
/// manifest and the first is kept. The release script then runs
/// `flatpak-builder` with [dvFlatpakBuilderArguments] into our own signed
/// ostree repository, and publishes [dvFlatpakRepoFile] and [dvFlatpakRefFile].
///
/// Imports only `dart:` libraries.
library;

import 'dart:convert';
import 'dart:io';

import 'archive.dart';
import 'nix_package.dart' show dvSha256Hex;
import 'package_model.dart';

/// The GNOME runtime branch applications are built against. A Flutter Linux
/// application is a GTK 3 program, and `org.gnome.Platform` carries GTK.
const String dvFlatpakRuntimeVersion = '51';

/// `org.gnome.Platform`, not `org.freedesktop.Platform`, because GTK is in the former.
const String dvFlatpakRuntime = 'org.gnome.Platform';
const String dvFlatpakSdk = 'org.gnome.Sdk';

/// A command line tool needs no GTK, so it runs on the much smaller
/// freedesktop runtime (org.freedesktop.Platform) instead of the GNOME one.
const String dvFlatpakCliRuntime = 'org.freedesktop.Platform';
const String dvFlatpakCliSdk = 'org.freedesktop.Sdk';
const String dvFlatpakCliRuntimeVersion = '25.08';

/// The branch our own remote publishes.
const String dvFlatpakBranch = 'stable';

/// The application id (`dev.dartvel.Shop`), which Flatpak uses as the name of
/// everything it exports. Refused when absent or not reverse-DNS, because
/// inventing one would put the application under someone else's namespace.
String dvFlatpakAppId(DVPackageSpec spec) {
  final String? id = spec.appId;
  if (id == null) {
    throw const FormatException(
      'A Flatpak needs an application id such as dev.dartvel.Shop. Set it with dartvel.package.appId in pubspec.yaml.',
    );
  }
  if (!RegExp(r'^[A-Za-z_][A-Za-z0-9_-]*(\.[A-Za-z_][A-Za-z0-9_-]*){2,}$').hasMatch(id)) {
    throw FormatException('"$id" is not a Flatpak application id: three or more dot-separated words, such as dev.dartvel.Shop.');
  }
  return id;
}

/// [original] with `Icon=` set to [appId], the only icon name Flatpak exports.
String dvFlatpakDesktopEntry(String original, {required String appId}) {
  final List<String> lines = original.split('\n');
  bool replaced = false;
  for (int i = 0; i < lines.length; i++) {
    if (lines[i].startsWith('Icon=')) {
      lines[i] = 'Icon=$appId';
      replaced = true;
    }
  }
  if (!replaced) {
    final int end = lines.lastIndexWhere((String line) => line.trim().isNotEmpty);
    lines.insert(end + 1, 'Icon=$appId');
  }
  final String text = lines.join('\n');
  return text.endsWith('\n') ? text : '$text\n';
}

String _xml(String text) => text
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');

String _date(DVPackageSpec spec) {
  final DateTime when = spec.sourceDateEpoch == null
      ? DateTime.now().toUtc()
      : DateTime.fromMillisecondsSinceEpoch(spec.sourceDateEpoch! * 1000, isUtc: true);
  return '${when.year.toString().padLeft(4, '0')}-${when.month.toString().padLeft(2, '0')}-${when.day.toString().padLeft(2, '0')}';
}

/// AppStream metadata. The project licence is the source-available FSL, which
/// AppStream spells as a `LicenseRef-proprietary` with the licence's address,
/// because it is not an OSI open source licence and claiming one would be wrong.
String dvFlatpakMetainfo(DVPackageSpec spec, {String? date}) {
  final String id = dvFlatpakAppId(spec);
  final StringBuffer out = StringBuffer()
    ..writeln('<?xml version="1.0" encoding="UTF-8"?>')
    ..writeln('<component type="${spec.kind == DVPackageKind.cli ? 'console-application' : 'desktop-application'}">')
    ..writeln('  <id>$id</id>')
    ..writeln('  <metadata_license>CC0-1.0</metadata_license>');
  if (spec.license != null) {
    out.writeln(
      spec.license!.startsWith('FSL-')
          ? '  <project_license>LicenseRef-proprietary=https://fsl.software</project_license>'
          : '  <project_license>${_xml(spec.license!)}</project_license>',
    );
  }
  out
    ..writeln('  <name>${_xml(spec.name)}</name>')
    ..writeln('  <summary>${_xml(spec.summary)}</summary>')
    ..writeln('  <description>');
  for (final String paragraph in spec.description.trim().split(RegExp(r'\n\s*\n'))) {
    out.writeln('    <p>${_xml(paragraph.replaceAll('\n', ' ').trim())}</p>');
  }
  out.writeln('  </description>');
  if (spec.homepage != null) out.writeln('  <url type="homepage">${_xml(spec.homepage!)}</url>');
  if (spec.kind != DVPackageKind.cli) out.writeln('  <launchable type="desktop-id">$id.desktop</launchable>');
  out
    ..writeln('  <content_rating type="oars-1.1"/>')
    ..writeln('  <releases>')
    ..writeln('    <release version="${_xml(spec.version)}" date="${date ?? _date(spec)}"/>')
    ..writeln('  </releases>')
    ..writeln('</component>');
  return out.toString();
}

String _flatpakKey(List<int> key) => base64.encode(key);

void _requireTrailingSlash(String url) {
  if (!url.endsWith('/')) {
    throw FormatException('"$url" must end with a slash: ostree resolves repository paths against it.');
  }
}

/// The `.flatpakrepo` file a user adds our remote with
/// (`flatpak remote-add dartvel https://flatpak.dartvel.dev/dartvel.flatpakrepo`).
/// [gpgKey] is the repository's public key as binary (dearmored) data.
String dvFlatpakRepoFile({required String url, required List<int> gpgKey, String title = 'Dartvel', String homepage = 'https://dartvel.dev'}) {
  _requireTrailingSlash(url);
  return '[Flatpak Repo]\n'
      'Title=$title\n'
      'Url=$url\n'
      'Homepage=$homepage\n'
      'Comment=Applications built with Dartvel\n'
      'DefaultBranch=$dvFlatpakBranch\n'
      'GPGKey=${_flatpakKey(gpgKey)}\n';
}

/// The `.flatpakref` file that installs one application and adds the remote.
String dvFlatpakRefFile({
  required String appId,
  required String title,
  required String url,
  required List<int> gpgKey,
  String remoteName = 'dartvel',
  String runtimeRepo = 'https://dl.flathub.org/repo/flathub.flatpakrepo',
}) {
  _requireTrailingSlash(url);
  return '[Flatpak Ref]\n'
      'Title=$title\n'
      'Name=$appId\n'
      'Branch=$dvFlatpakBranch\n'
      'Url=$url\n'
      'SuggestRemoteName=$remoteName\n'
      'IsRuntime=false\n'
      'RuntimeRepo=$runtimeRepo\n'
      'GPGKey=${_flatpakKey(gpgKey)}\n';
}

/// The arguments the release script gives `flatpak-builder`: build into
/// [repo] on the [branch] our remote serves, signed with [gpgKey] from
/// [gpgHome] when given. The signing key's passphrase is never an argument:
/// the key's gpg-agent holds it (see docs/packaging/flatpak.md).
List<String> dvFlatpakBuilderArguments({
  required DVLinuxArch arch,
  required String repo,
  required String buildDirectory,
  required String manifest,
  String? gpgKey,
  String? gpgHome,
}) => <String>[
  '--arch=${arch.rpm}',
  '--repo=$repo',
  '--default-branch=$dvFlatpakBranch',
  '--force-clean',
  if (gpgKey != null) '--gpg-sign=$gpgKey',
  if (gpgKey != null && gpgHome != null) '--gpg-homedir=$gpgHome',
  buildDirectory,
  manifest,
];

String _command(DVPackageSpec spec) {
  final String? main = spec.mainExecutable;
  if (main == null) return spec.name;
  final String base = main.split('/').last;
  if (main.startsWith('/usr/bin/')) return base;
  for (final DVPackageEntry entry in spec.entries) {
    if (entry.kind == DVEntryKind.symlink && entry.path.startsWith('/usr/bin/') && (entry.linkTarget ?? '').endsWith('/$base')) {
      return entry.path.split('/').last;
    }
  }
  return base;
}

({String directory, String extension}) _iconTarget(DVPackageSpec spec) {
  final String path = spec.iconFile ?? '';
  final String extension = path.toLowerCase().endsWith('.svg') ? 'svg' : 'png';
  final RegExpMatch? size = RegExp(r'/icons/hicolor/([^/]+)/apps/').firstMatch(path);
  return (directory: extension == 'svg' ? 'scalable' : (size?[1] ?? '256x256'), extension: extension);
}

String _yamlString(String text) => '"${text.replaceAll(r'\', r'\\').replaceAll('"', r'\"')}"';

/// Writes (or updates) `<name>-<version>-flatpak/` under [outputDirectory] and
/// returns its path. [urlBase], when given, is where the payloads will be
/// uploaded; without it the manifest reads them from beside itself.
///
/// A command line tool is refused unless [allowCommandLine]: its job is to
/// drive compilers and SDKs on the host, which a sandbox keeps out of reach.
String dvWriteFlatpak(DVPackageSpec spec, String outputDirectory, {String? urlBase, bool allowCommandLine = false}) {
  if (spec.kind == DVPackageKind.cli && !allowCommandLine) {
    throw const FormatException(
      'A Flatpak runs in a sandbox that cannot reach the compilers, SDKs and project files a command line tool drives, '
      'so --format flatpak is for graphical and server applications. Pass allowCommandLine only for a tool that needs none of them.',
    );
  }
  final String appId = dvFlatpakAppId(spec);
  final int epoch = spec.sourceDateEpoch ?? DateTime.now().millisecondsSinceEpoch ~/ 1000;
  final Directory directory = Directory('$outputDirectory/${spec.name}-${spec.version}-flatpak')..createSync(recursive: true);
  final String arch = spec.arch.rpm;
  final String payloadName = '${spec.name}-${spec.version}-$arch.tar.gz';

  // The desktop entry, icon and metadata are exported under the app id, so
  // they are installed from beside the manifest and left out of the payload.
  final Set<String> exported = <String>{
    if (spec.desktopFile != null) spec.desktopFile!,
    if (spec.iconFile != null) spec.iconFile!,
  };
  final List<DVPackageEntry> installed = <DVPackageEntry>[
    for (final DVPackageEntry entry in spec.entries)
      if (!exported.contains(entry.path)) entry,
  ];
  final List<int> payload = dvTarGz(installed, epoch: epoch);
  File('${directory.path}/$payloadName').writeAsBytesSync(payload);

  final DVPackageEntry? desktop = _entryAt(spec, spec.desktopFile);
  if (desktop != null) {
    File('${directory.path}/$appId.desktop').writeAsStringSync(
      dvFlatpakDesktopEntry(utf8.decode(desktop.read()), appId: appId),
    );
  }
  final DVPackageEntry? icon = _entryAt(spec, spec.iconFile);
  final ({String directory, String extension}) iconTarget = _iconTarget(spec);
  if (icon != null) File('${directory.path}/$appId.${iconTarget.extension}').writeAsBytesSync(icon.read());
  File('${directory.path}/$appId.metainfo.xml').writeAsStringSync(dvFlatpakMetainfo(spec));

  final File sourcesFile = File('${directory.path}/flatpak-sources.json');
  final Map<String, Object?> arches = <String, Object?>{};
  if (sourcesFile.existsSync()) {
    final Object? existing = jsonDecode(sourcesFile.readAsStringSync());
    if (existing is Map<String, Object?> && existing['version'] == spec.version && existing['arches'] is Map<String, Object?>) {
      arches.addAll(existing['arches']! as Map<String, Object?>);
    }
  }
  arches[arch] = <String, Object?>{
    'file': payloadName,
    'sha256': dvSha256Hex(payload),
    if (urlBase != null) 'url': '${urlBase.replaceFirst(RegExp(r'/+$'), '')}/$payloadName',
  };
  final List<String> names = arches.keys.toList()..sort();
  final Map<String, Object?> record = <String, Object?>{
    'version': spec.version,
    'arches': <String, Object?>{for (final String key in names) key: arches[key]},
  };
  sourcesFile.writeAsStringSync('${const JsonEncoder.withIndent('  ').convert(record)}\n');

  File('${directory.path}/$appId.yml').writeAsStringSync(
    _manifest(spec, appId, record['arches']! as Map<String, Object?>, iconTarget, desktop != null, icon != null),
  );
  return directory.path;
}

DVPackageEntry? _entryAt(DVPackageSpec spec, String? path) {
  if (path == null) return null;
  for (final DVPackageEntry entry in spec.entries) {
    if (entry.path == path && entry.kind == DVEntryKind.file) return entry;
  }
  return null;
}

String _manifest(
  DVPackageSpec spec,
  String appId,
  Map<String, Object?> arches,
  ({String directory, String extension}) iconTarget,
  bool hasDesktop,
  bool hasIcon,
) {
  final bool windowed = spec.kind == DVPackageKind.gui;
  final StringBuffer out = StringBuffer()
    ..writeln('# Written by `dartvel build linux --format flatpak`; rebuilt with every release.')
    ..writeln('app-id: $appId')
    ..writeln('runtime: ${spec.kind == DVPackageKind.cli ? dvFlatpakCliRuntime : dvFlatpakRuntime}')
    ..writeln('runtime-version: ${_yamlString(spec.kind == DVPackageKind.cli ? dvFlatpakCliRuntimeVersion : dvFlatpakRuntimeVersion)}')
    ..writeln('sdk: ${spec.kind == DVPackageKind.cli ? dvFlatpakCliSdk : dvFlatpakSdk}')
    ..writeln('command: ${_command(spec)}')
    ..writeln('finish-args:');
  if (windowed) {
    out
      ..writeln('  - --share=ipc')
      ..writeln('  - --socket=wayland')
      ..writeln('  - --socket=fallback-x11')
      ..writeln('  - --device=dri');
  }
  out.writeln('  - --share=network');
  if (spec.kind == DVPackageKind.cli) {
    out
      ..writeln('  # A command line tool: it works on the files of the project it is run in.')
      ..writeln('  - --filesystem=home');
  }
  out
    ..writeln('modules:')
    ..writeln('  - name: ${spec.name}')
    ..writeln('    buildsystem: simple')
    ..writeln('    build-commands:')
    ..writeln('      - cp -a --no-preserve=ownership usr/. /app/');
  if (hasDesktop) {
    out.writeln('      - install -Dm644 $appId.desktop /app/share/applications/$appId.desktop');
  }
  if (hasIcon) {
    out.writeln(
      '      - install -Dm644 $appId.${iconTarget.extension} /app/share/icons/hicolor/${iconTarget.directory}/apps/$appId.${iconTarget.extension}',
    );
  }
  out
    ..writeln('      - install -Dm644 $appId.metainfo.xml /app/share/metainfo/$appId.metainfo.xml')
    ..writeln('    sources:');
  for (final MapEntry<String, Object?> arch in arches.entries) {
    final Map<String, Object?> source = arch.value! as Map<String, Object?>;
    out.writeln('      - type: archive');
    if (source['url'] != null) {
      out.writeln('        url: ${source['url']}');
    } else {
      out.writeln('        path: ${source['file']}');
    }
    out
      ..writeln('        sha256: ${source['sha256']}')
      ..writeln('        strip-components: 0')
      ..writeln('        only-arches: [${arch.key}]');
  }
  if (hasDesktop) out.writeln('      - type: file\n        path: $appId.desktop');
  if (hasIcon) out.writeln('      - type: file\n        path: $appId.${iconTarget.extension}');
  out.writeln('      - type: file\n        path: $appId.metainfo.xml');
  return out.toString();
}
