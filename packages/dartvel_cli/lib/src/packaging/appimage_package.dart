/// The AppImage writer: `dartvel build linux --format appimage`.
///
/// An AppImage is the project's type 2 runtime (an ELF program) with a
/// squashfs of an AppDir appended to it. Run, the runtime mounts the squashfs
/// with FUSE and starts `AppRun`; with `--appimage-extract-and-run` it unpacks
/// to a temporary folder instead, which is what a container without FUSE uses.
///
/// Written here: the AppDir, the desktop entry, the AppStream file and the
/// join. Taken from outside: the runtime (pinned by version and SHA-256 below)
/// and `mksquashfs` (squashfs-tools). Neither depends on the machine that
/// runs the application, so an arm64 AppImage is written on an x86-64 host.
///
/// Nothing is bundled beyond the application: a Flutter bundle uses the host's
/// GTK 3, as most Flutter AppImages do, and `dvElfNeedsOf` names the libraries.
///
/// Imports only `dart:` libraries.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package_model.dart';
import 'tarball_package.dart' show dvSha256Hex;

/// The AppImage type2-runtime release this library writes images with.
/// github.com/AppImage/type2-runtime/releases/tag/20251108. Each runtime file
/// was also checked against the detached signature the project publishes
/// (`runtime-<arch>.sig`, key 570C77ACEA40C0F1B758902CBF96CCA56490F695).
const String dvAppImageRuntimeVersion = '20251108';

/// SHA-256 of `runtime-x86_64` and `runtime-aarch64` in that release.
const Map<DVLinuxArch, String> dvAppImageRuntimeSha256 = <DVLinuxArch, String>{
  DVLinuxArch.x64: '2fca8b443c92510f1483a883f60061ad09b46b978b2631c807cd873a47ec260d',
  DVLinuxArch.arm64: '00cbdfcf917cc6c0ff6d3347d59e0ca1f7f45a6df1a428a0d6d8a78664d87444',
};

/// `<name>-<version>-<uname -m>.AppImage`.
String dvAppImageName(DVPackageSpec spec) => '${spec.name}-${spec.version}-${spec.arch.rpm}.AppImage';

String _cacheDirectory() {
  final String? base = Platform.environment['XDG_CACHE_HOME'];
  final String home = Platform.environment['HOME'] ?? '.';
  return '${base != null && base.isNotEmpty ? base : '$home/.cache'}/dartvel/appimage-runtime/$dvAppImageRuntimeVersion';
}

/// The runtime for [arch], verified against the pinned SHA-256.
///
/// Read from [runtimeDirectory] when given (it must hold `runtime-<arch>`),
/// otherwise from `~/.cache/dartvel/appimage-runtime/<release>/`, downloaded
/// there once with curl. A file whose digest differs is never used: it is
/// refused, and a downloaded one is deleted.
List<int> dvAppImageRuntime(DVLinuxArch arch, {String? runtimeDirectory}) {
  final String name = 'runtime-${arch.rpm}';
  final String directory = runtimeDirectory ?? _cacheDirectory();
  final File file = File('$directory/$name');
  if (!file.existsSync()) {
    if (runtimeDirectory != null) {
      throw StateError('$name is not in $runtimeDirectory.');
    }
    Directory(directory).createSync(recursive: true);
    final String partial = '${file.path}.partial.$pid';
    final ProcessResult fetched = Process.runSync('curl', <String>[
      '-fsSL',
      '--retry',
      '3',
      '-o',
      partial,
      'https://github.com/AppImage/type2-runtime/releases/download/$dvAppImageRuntimeVersion/$name',
    ]);
    if (fetched.exitCode != 0) {
      File(partial).existsSync() ? File(partial).deleteSync() : null;
      throw StateError('Could not download the AppImage runtime $name ($dvAppImageRuntimeVersion): ${fetched.stderr}'.trim());
    }
    File(partial).renameSync(file.path);
  }
  final List<int> bytes = file.readAsBytesSync();
  final String digest = dvSha256Hex(bytes);
  if (digest != dvAppImageRuntimeSha256[arch]) {
    if (runtimeDirectory == null) file.deleteSync();
    throw StateError(
      '$name has SHA-256 $digest, not the pinned ${dvAppImageRuntimeSha256[arch]} of release $dvAppImageRuntimeVersion; it was not used.',
    );
  }
  return bytes;
}

/// `gh-releases-zsync|owner|repo|latest|<name>-*-<arch>.AppImage.zsync`, the
/// string AppImageUpdate reads to find a newer file on GitHub releases.
String dvAppImageUpdateInformation({
  required String owner,
  required String repository,
  required String name,
  required DVLinuxArch arch,
}) => 'gh-releases-zsync|$owner|$repository|latest|$name-*-${arch.rpm}.AppImage.zsync';

/// Writes [info] into the runtime's `.upd_info` section (1024 bytes, zero
/// padded), which `--appimage-updateinformation` prints.
List<int> dvEmbedUpdateInformation(List<int> runtime, String info) {
  final Uint8List bytes = Uint8List.fromList(runtime);
  final ByteData data = ByteData.sublistView(bytes);
  final int sectionTable = data.getUint64(0x28, Endian.little);
  final int sectionSize = data.getUint16(0x3a, Endian.little);
  final int sectionCount = data.getUint16(0x3c, Endian.little);
  final int namesIndex = data.getUint16(0x3e, Endian.little);
  final int namesOffset = data.getUint64(sectionTable + namesIndex * sectionSize + 24, Endian.little);
  for (int i = 0; i < sectionCount; i++) {
    final int at = sectionTable + i * sectionSize;
    int end = namesOffset + data.getUint32(at, Endian.little);
    final int start = end;
    while (bytes[end] != 0) {
      end++;
    }
    if (ascii.decode(bytes.sublist(start, end)) != '.upd_info') continue;
    final int offset = data.getUint64(at + 24, Endian.little);
    final int size = data.getUint64(at + 32, Endian.little);
    final List<int> text = utf8.encode(info);
    if (text.length >= size) {
      throw FormatException('The update information is ${text.length} bytes and the runtime has room for ${size - 1}.');
    }
    bytes.fillRange(offset, offset + size, 0);
    bytes.setRange(offset, offset + text.length, text);
    return bytes;
  }
  throw StateError('This runtime has no .upd_info section to write the update information into.');
}

String _xml(String text) => text
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');

String _base(String path) => path.substring(path.lastIndexOf('/') + 1);

String _stem(String file) {
  final int dot = file.lastIndexOf('.');
  return dot > 0 ? file.substring(0, dot) : file;
}

/// `AppRun`: finds itself, puts the image's `usr` on the search paths and
/// starts the application. The library path is set only when the image carries
/// libraries directly under `usr/lib`, so a command line program does not hand
/// its own libraries to every tool it starts.
String dvAppRunScript(DVPackageSpec spec) {
  final String main = spec.mainExecutable ?? '/usr/bin/${spec.name}';
  final bool libraries = spec.entries.any(
    (DVPackageEntry e) =>
        e.kind == DVEntryKind.file && RegExp(r'^/usr/lib/[^/]+\.so(\.\d+)*$').hasMatch(e.path),
  );
  return <String>[
    '#!/bin/sh',
    'HERE="\$(dirname "\$(readlink -f "\$0")")"',
    'export APPDIR="\${APPDIR:-\$HERE}"',
    'export PATH="\$HERE/usr/bin\${PATH:+:\$PATH}"',
    if (libraries) 'export LD_LIBRARY_PATH="\$HERE/usr/lib\${LD_LIBRARY_PATH:+:\$LD_LIBRARY_PATH}"',
    'export XDG_DATA_DIRS="\$HERE/usr/share:\${XDG_DATA_DIRS:-/usr/local/share:/usr/share}"',
    'exec "\$HERE$main" "\$@"',
    '',
  ].join('\n');
}

/// The desktop entry at the root of the AppDir: the application's own when it
/// has one (icon name fixed to the file placed beside it), otherwise a
/// terminal entry for a command line program.
String dvAppImageDesktop(DVPackageSpec spec, {required String iconName}) {
  final DVPackageEntry? own = spec.desktopFile == null
      ? null
      : spec.entries.where((DVPackageEntry e) => e.path == spec.desktopFile).firstOrNull;
  final String main = _base(spec.mainExecutable ?? '/usr/bin/${spec.name}');
  List<String> lines = own != null
      ? const LineSplitter().convert(utf8.decode(own.read()))
      : <String>[
          '[Desktop Entry]',
          'Type=Application',
          'Name=${spec.name}',
          'Comment=${spec.summary.replaceAll(RegExp(r'[\r\n]+'), ' ')}',
          'Exec=$main',
          'Terminal=true',
          'Categories=Development;',
        ];
  lines = <String>[
    for (final String line in lines)
      if (!line.startsWith('Icon=') && !line.startsWith('X-AppImage-Version=')) line,
  ];
  final int header = lines.indexOf('[Desktop Entry]');
  lines.insertAll(header + 1, <String>['Icon=$iconName', 'X-AppImage-Version=${spec.version}']);
  return '${lines.join('\n')}\n';
}

/// AppStream metadata for a graphical application with an id, or null.
String? dvAppImageMetainfo(DVPackageSpec spec, {required String displayName, required int epoch}) {
  final String? id = spec.appId;
  if (id == null || spec.kind != DVPackageKind.gui) return null;
  final DateTime date = DateTime.fromMillisecondsSinceEpoch(epoch * 1000, isUtc: true);
  final String day =
      '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
  final List<String> paragraphs = spec.description
      .trim()
      .split(RegExp(r'\n\s*\n'))
      .map((String p) => p.trim().replaceAll(RegExp(r'\s*\n\s*'), ' '))
      .where((String p) => p.isNotEmpty)
      .toList();
  return <String>[
    '<?xml version="1.0" encoding="UTF-8"?>',
    '<component type="desktop-application">',
    '  <id>${_xml(id)}</id>',
    '  <metadata_license>CC0-1.0</metadata_license>',
    if (spec.license != null) '  <project_license>${_xml(spec.license!)}</project_license>',
    '  <name>${_xml(displayName)}</name>',
    '  <summary>${_xml(spec.summary)}</summary>',
    '  <description>',
    for (final String p in paragraphs) '    <p>${_xml(p)}</p>',
    '  </description>',
    '  <launchable type="desktop-id">${_xml(id)}.desktop</launchable>',
    if (spec.homepage != null) '  <url type="homepage">${_xml(spec.homepage!)}</url>',
    '  <provides>',
    '    <binary>${_xml(_base(spec.mainExecutable ?? '/usr/bin/${spec.name}'))}</binary>',
    '  </provides>',
    '  <releases>',
    '    <release version="${_xml(spec.version)}" date="$day"/>',
    '  </releases>',
    '</component>',
    '',
  ].join('\n');
}

/// Everything in the AppDir, by absolute path inside it.
List<DVPackageEntry> dvAppDirEntries(DVPackageSpec spec) {
  final int epoch = spec.sourceDateEpoch ?? DateTime.now().millisecondsSinceEpoch ~/ 1000;
  final DVPackageEntry? ownIcon = spec.iconFile == null
      ? null
      : spec.entries.where((DVPackageEntry e) => e.path == spec.iconFile).firstOrNull;
  final String iconName = ownIcon == null ? spec.name : _stem(_base(spec.iconFile!));
  final String iconFile = ownIcon == null ? '$iconName.png' : _base(spec.iconFile!);
  final List<int> iconBytes = ownIcon?.read() ?? dvPlaceholderIcon();
  final String desktop = dvAppImageDesktop(spec, iconName: iconName);
  final String displayName =
      RegExp(r'^Name=(.*)$', multiLine: true).firstMatch(desktop)?.group(1) ?? spec.name;
  final String? metainfo = dvAppImageMetainfo(spec, displayName: displayName, epoch: epoch);
  return <DVPackageEntry>[
    DVPackageEntry.generated('/AppRun', utf8.encode(dvAppRunScript(spec)), mode: 493),
    DVPackageEntry.generated('/${spec.appId ?? spec.name}.desktop', utf8.encode(desktop)),
    DVPackageEntry.generated('/$iconFile', iconBytes),
    DVPackageEntry.symlink('/.DirIcon', iconFile),
    ...spec.entries,
    if (metainfo != null) ...<DVPackageEntry>[
      const DVPackageEntry.directory('/usr/share/metainfo'),
      DVPackageEntry.generated('/usr/share/metainfo/${spec.appId}.appdata.xml', utf8.encode(metainfo)),
    ],
  ];
}

/// A plain 256 px PNG for a program that has no icon of its own: AppImage
/// desktop integration wants one, and a missing icon shows as a broken image.
List<int> dvPlaceholderIcon() {
  const int size = 256;
  final BytesBuilder raw = BytesBuilder();
  for (int y = 0; y < size; y++) {
    raw.addByte(0);
    for (int x = 0; x < size; x++) {
      final bool mark = x > 64 && x < 192 && y > 64 && y < 192;
      raw.add(mark ? <int>[0x4f, 0x8c, 0xff] : <int>[0x16, 0x1b, 0x2a]);
    }
  }
  final BytesBuilder png = BytesBuilder()..add(<int>[0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]);
  void chunk(String type, List<int> body) {
    final ByteData length = ByteData(4)..setUint32(0, body.length);
    png.add(length.buffer.asUint8List());
    final List<int> typed = <int>[...ascii.encode(type), ...body];
    png.add(typed);
    final ByteData crc = ByteData(4)..setUint32(0, _crc32(typed));
    png.add(crc.buffer.asUint8List());
  }

  final ByteData header = ByteData(13)
    ..setUint32(0, size)
    ..setUint32(4, size)
    ..setUint8(8, 8)
    ..setUint8(9, 2);
  chunk('IHDR', header.buffer.asUint8List());
  chunk('IDAT', ZLibCodec(level: 9).encode(raw.toBytes()));
  chunk('IEND', const <int>[]);
  return png.toBytes();
}

int _crc32(List<int> bytes) {
  int crc = 0xffffffff;
  for (final int byte in bytes) {
    crc ^= byte;
    for (int i = 0; i < 8; i++) {
      crc = (crc & 1) != 0 ? (crc >> 1) ^ 0xedb88320 : crc >> 1;
    }
  }
  return crc ^ 0xffffffff;
}

/// Writes `<name>-<version>-<arch>.AppImage` into [outputDirectory] and
/// returns its path. [runtimeDirectory] reads the runtime from a folder
/// instead of the cache; [updateInformation] is embedded as AppImageUpdate
/// information (see [dvAppImageUpdateInformation]).
String dvWriteAppImage(
  DVPackageSpec spec,
  String outputDirectory, {
  String? runtimeDirectory,
  String? updateInformation,
}) {
  final int epoch = spec.sourceDateEpoch ?? DateTime.now().millisecondsSinceEpoch ~/ 1000;
  List<int> runtime = dvAppImageRuntime(spec.arch, runtimeDirectory: runtimeDirectory);
  if (updateInformation != null) runtime = dvEmbedUpdateInformation(runtime, updateInformation);

  final Directory stage = Directory.systemTemp.createTempSync('appdir.');
  try {
    _stage(dvAppDirEntries(spec), stage.path);
    final String squashfs = '${stage.path}.squashfs';
    try {
      _mksquashfs(stage.path, squashfs, epoch);
      final Directory directory = Directory(outputDirectory)..createSync(recursive: true);
      final String path = '${directory.path}/${dvAppImageName(spec)}';
      final BytesBuilder image = BytesBuilder()
        ..add(runtime)
        ..add(File(squashfs).readAsBytesSync());
      File(path).writeAsBytesSync(image.toBytes());
      Process.runSync('chmod', <String>['755', path]);
      return path;
    } finally {
      final File temporary = File(squashfs);
      if (temporary.existsSync()) temporary.deleteSync();
    }
  } finally {
    stage.deleteSync(recursive: true);
  }
}

/// Writes the AppDir to disk with its modes (done with `chmod` in batches:
/// `dart:io` cannot set them).
void _stage(List<DVPackageEntry> entries, String root) {
  final Map<int, List<String>> byMode = <int, List<String>>{};
  for (final DVPackageEntry entry in entries) {
    final String path = '$root${entry.path}';
    switch (entry.kind) {
      case DVEntryKind.directory:
        Directory(path).createSync(recursive: true);
        byMode.putIfAbsent(entry.mode, () => <String>[]).add(path);
      case DVEntryKind.symlink:
        Directory(path.substring(0, path.lastIndexOf('/'))).createSync(recursive: true);
        Link(path).createSync(entry.linkTarget!);
      case DVEntryKind.file:
        Directory(path.substring(0, path.lastIndexOf('/'))).createSync(recursive: true);
        File(path).writeAsBytesSync(entry.read());
        byMode.putIfAbsent(entry.mode, () => <String>[]).add(path);
    }
  }
  byMode.putIfAbsent(493, () => <String>[]).add(root);
  for (final MapEntry<int, List<String>> group in byMode.entries) {
    final String mode = group.key.toRadixString(8);
    for (int i = 0; i < group.value.length; i += 200) {
      final ProcessResult result = Process.runSync('chmod', <String>[mode, ...group.value.skip(i).take(200)]);
      if (result.exitCode != 0) throw StateError('chmod failed: ${result.stderr}');
    }
  }
}

void _mksquashfs(String source, String output, int epoch) {
  ProcessResult run(String timeOption) => Process.runSync('mksquashfs', <String>[
    source,
    output,
    '-noappend',
    '-quiet',
    '-no-progress',
    '-comp',
    'zstd',
    '-Xcompression-level',
    '19',
    '-all-root',
    '-no-xattrs',
    '-mkfs-time',
    '$epoch',
    timeOption,
    '$epoch',
  ]);
  ProcessResult result;
  try {
    result = run('-inode-time');
    // squashfs-tools before 4.7 spells it -all-time.
    if (result.exitCode != 0 && '${result.stderr}${result.stdout}'.contains('inode-time')) {
      result = run('-all-time');
    }
  } on ProcessException {
    throw StateError('mksquashfs is needed to write an AppImage. Install squashfs-tools (apt install squashfs-tools).');
  }
  if (result.exitCode != 0) {
    throw StateError('mksquashfs failed (${result.exitCode}): ${result.stderr}${result.stdout}');
  }
}
