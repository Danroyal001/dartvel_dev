/// `dartvel build linux --format docker-distroless` (and `web-server`): an
/// image context a plain `docker build` turns into an image.
///
/// The context is a directory: a Dockerfile, `rootfs.tar` (the application's
/// layer) and a `.dockerignore`. The Dockerfile has no `RUN` step. That is
/// what lets an arm64 image be built on an amd64 machine with no emulation
/// (`docker build --platform linux/arm64` pulls the arm64 base and adds a
/// layer; nothing is executed), and it is why the non-root user is a numeric
/// `USER 10001:10001` rather than an account created in the image.
///
/// The base is `gcr.io/distroless/cc-debian12`: glibc, libgcc_s and
/// libstdc++, no shell, no package manager. `cc` and not `base`, because the
/// Dartvel CLI's `libdartvel_client.so` links `libgcc_s.so.1`, which only `cc`
/// carries. Because there is no `/bin/sh`, a self-extracting launcher (the CLI
/// release asset: a shell stub followed by a gzip tar) is unpacked here, at
/// build time, and the image runs the extracted ELF launcher directly.
///
/// Other bases (Alpine, Debian slim) are not written; the same context with
/// another `BASE` and a few `RUN` lines is what a community writer would add.
///
/// Imports only `dart:` libraries.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'archive.dart';
import 'deb_package.dart' show dvDebName;
import 'elf_needs.dart';
import 'package_model.dart';

/// The base image, as a reference a registry can resolve.
const String dvDistrolessBase = 'gcr.io/distroless/cc-debian12';

/// The user the image runs as. Numeric because nothing in the image creates
/// an account: a layer cannot edit the base's /etc/passwd without replacing it.
const int dvImageUid = 10001;

/// The port a server listens on inside the image (`DARTVEL_PORT`).
const int dvImagePort = 8080;

/// A legal image tag for a project version: `+` is not allowed in a tag, so a
/// build number after it follows an underscore (`1.0.0+7` is `1.0.0_7`).
String dvDockerTag(String projectVersion) {
  final String text = projectVersion.trim().replaceFirst(RegExp(r'^v'), '');
  if (!RegExp(r'^\d+\.\d+\.\d+(-[0-9A-Za-z.-]+)?(\+[0-9A-Za-z.]+)?$').hasMatch(text)) {
    throw FormatException('"$projectVersion" is not a version (major.minor.patch, optionally -pre-release and +build).');
  }
  return text.replaceAll('+', '_');
}

/// The files a self-extracting launcher carries, as package entries at
/// absolute paths (`/bin/dartvel`, `/lib/libdartvel_client.so`), or null when
/// [file] is not such a launcher.
///
/// The launcher is what `dart build cli` output is packed into for a release:
/// a `#!/bin/sh` stub containing `tail -n +N "$0" | tar -xzf -`, followed by
/// the gzip tar. N is read from the stub itself, so a stub that changes its
/// own length still unpacks.
List<DVPackageEntry>? dvExtractSelfExtracting(List<int> file) {
  if (file.length < 64 || file[0] != 0x23 || file[1] != 0x21) return null; // "#!"
  final String head = latin1.decode(file.sublist(0, file.length < 8192 ? file.length : 8192));
  if (!head.startsWith('#!/bin/sh')) return null;
  final RegExpMatch? start = RegExp(r'tail -n \+(\d+) "\$0" \| tar -xzf -').firstMatch(head);
  if (start == null) return null;
  final int line = int.parse(start[1]!);
  int offset = 0;
  for (int skipped = 1; skipped < line; skipped++) {
    final int newline = file.indexOf(10, offset);
    if (newline < 0) return null;
    offset = newline + 1;
  }
  final List<int> tar;
  try {
    tar = gzip.decode(file.sublist(offset));
  } on FormatException {
    return null;
  }
  return _readTar(tar);
}

/// The members of a ustar/pax tar. Reads what `tar` writes for a bundle of
/// files, directories and symlinks; hard links and devices are not part of one.
List<DVPackageEntry> _readTar(List<int> tar) {
  final Uint8List bytes = Uint8List.fromList(tar);
  final List<DVPackageEntry> entries = <DVPackageEntry>[];
  String? paxPath;
  String? paxLink;
  String? longName;
  int at = 0;
  String field(int from, int length) {
    int end = from;
    while (end < from + length && bytes[end] != 0) {
      end++;
    }
    return utf8.decode(bytes.sublist(from, end), allowMalformed: true);
  }

  int number(int from, int length) => int.tryParse(field(from, length).trim(), radix: 8) ?? 0;

  while (at + 512 <= bytes.length) {
    if (bytes.sublist(at, at + 512).every((int b) => b == 0)) break;
    final String type = String.fromCharCode(bytes[at + 156] == 0 ? 0x30 : bytes[at + 156]);
    final int size = number(at + 124, 12);
    final int mode = number(at + 100, 8);
    final String prefix = field(at + 345, 155);
    String name = prefix.isEmpty ? field(at, 100) : '$prefix/${field(at, 100)}';
    final String link = field(at + 157, 100);
    final int body = at + 512;
    at = body + ((size + 511) ~/ 512) * 512;
    if (type == 'x') {
      for (final String record in utf8.decode(bytes.sublist(body, body + size), allowMalformed: true).split('\n')) {
        final int space = record.indexOf(' ');
        if (space < 0) continue;
        final String pair = record.substring(space + 1);
        if (pair.startsWith('path=')) paxPath = pair.substring(5);
        if (pair.startsWith('linkpath=')) paxLink = pair.substring(9);
      }
      continue;
    }
    if (type == 'L') {
      longName = utf8.decode(bytes.sublist(body, body + size - 1), allowMalformed: true);
      continue;
    }
    if (type == 'g') continue;
    name = paxPath ?? longName ?? name;
    final String target = paxLink ?? link;
    paxPath = paxLink = longName = null;
    String path = name.replaceFirst(RegExp(r'^\./'), '');
    if (path.endsWith('/')) path = path.substring(0, path.length - 1);
    if (path.isEmpty || path == '.') continue;
    path = '/$path';
    switch (type) {
      case '5':
        entries.add(DVPackageEntry.directory(path, mode: mode & 0xfff));
      case '2':
        entries.add(DVPackageEntry.symlink(path, target));
      case '0':
        entries.add(DVPackageEntry.generated(path, Uint8List.sublistView(bytes, body, body + size), mode: mode & 0xfff));
      default:
        throw FormatException('The launcher archive holds $path of tar type "$type", which an image layer does not carry.');
    }
  }
  return entries;
}

/// [tar] with the owner of every entry at or under one of [owners] rewritten
/// (path as the tar writes it, `./home/app`) to [uid]:[uid], the checksum
/// recomputed. [dvTar] writes root:root and has no owner field to set.
List<int> _chown(List<int> tar, Set<String> owners, int uid) {
  final Uint8List bytes = Uint8List.fromList(tar);
  void put(int offset, String text) {
    final List<int> encoded = ascii.encode(text);
    bytes.setRange(offset, offset + encoded.length, encoded);
  }

  int at = 0;
  while (at + 512 <= bytes.length && !bytes.sublist(at, at + 512).every((int b) => b == 0)) {
    final int size = int.tryParse(ascii.decode(bytes.sublist(at + 124, at + 135)).trim(), radix: 8) ?? 0;
    int end = at;
    while (end < at + 100 && bytes[end] != 0) {
      end++;
    }
    final String name = utf8.decode(bytes.sublist(at, end), allowMalformed: true).replaceFirst(RegExp(r'/$'), '');
    final bool ours = owners.any((String root) => name == root || name.startsWith('$root/'));
    if (ours && bytes[at + 156] != 0x78) {
      final String octal = uid.toRadixString(8).padLeft(7, '0');
      put(at + 108, '$octal\u0000');
      put(at + 116, '$octal\u0000');
      put(at + 265, 'app'.padRight(32, '\u0000'));
      put(at + 297, 'app'.padRight(32, '\u0000'));
      put(at + 148, '        ');
      int sum = 0;
      for (int i = at; i < at + 512; i++) {
        sum += bytes[i];
      }
      put(at + 148, '${sum.toRadixString(8).padLeft(6, '0')}\u0000 ');
    }
    at += 512 + ((size + 511) ~/ 512) * 512;
  }
  return bytes;
}

String _quote(String value) => '"${value.replaceAll(r'\', r'\\').replaceAll('"', r'\"').replaceAll('\n', ' ')}"';

/// Writes the image context for [spec] under [outputDirectory] and returns its
/// path. Build it with `docker build --platform linux/<arch> <path>`.
///
/// [source] and [revision] fill the `org.opencontainers.image.source` and
/// `.revision` labels when given. [healthPath] is the path the application
/// answers 200 on; it is recorded as a label for an orchestrator to probe,
/// because the image holds no shell or HTTP client to run a `HEALTHCHECK` with.
String dvWriteDockerDistroless(
  DVPackageSpec spec,
  String outputDirectory, {
  String? source,
  String? revision,
  String healthPath = '/api/health',
}) {
  if (spec.kind == DVPackageKind.gui) {
    throw const FormatException(
      'A graphical application cannot be put in an image: an image has no display for its window. '
      'Build it as --format deb, rpm, snap, appimage or flatpak, or build its web-server target for an image.',
    );
  }
  final String? main = spec.mainExecutable;
  if (main == null) {
    throw const FormatException('The package names no main executable, so an image has nothing to run.');
  }
  final String name = dvDebName(spec.name);
  final int epoch = spec.sourceDateEpoch ?? DateTime.now().millisecondsSinceEpoch ~/ 1000;
  final bool server = spec.kind == DVPackageKind.server;

  // The files, with a self-extracting launcher unpacked: nothing in the image
  // can run a shell stub.
  final Map<String, DVPackageEntry> byPath = <String, DVPackageEntry>{};
  String entrypoint = main;
  for (final DVPackageEntry entry in spec.entries) {
    if (entry.kind == DVEntryKind.file && entry.path == main) {
      final List<DVPackageEntry>? bundle = dvExtractSelfExtracting(entry.read());
      if (bundle != null) {
        final List<DVPackageEntry> programs = <DVPackageEntry>[
          for (final DVPackageEntry file in bundle)
            if (file.kind == DVEntryKind.file && file.path.startsWith('/bin/') && file.mode & 0x49 != 0) file,
        ];
        if (programs.length != 1) {
          throw FormatException('The launcher unpacks to ${programs.length} programs under bin/; an image needs exactly one to run.');
        }
        final String root = '/opt/$name';
        byPath[root] = DVPackageEntry.directory(root);
        for (final DVPackageEntry file in bundle) {
          byPath['$root${file.path}'] = switch (file.kind) {
            DVEntryKind.file => DVPackageEntry.generated('$root${file.path}', file.read(), mode: file.mode),
            DVEntryKind.directory => DVPackageEntry.directory('$root${file.path}', mode: file.mode),
            DVEntryKind.symlink => DVPackageEntry.symlink('$root${file.path}', file.linkTarget!),
          };
        }
        entrypoint = '$root${programs.single.path}';
        byPath[main] = DVPackageEntry.symlink(main, entrypoint);
        continue;
      }
    }
    byPath[entry.path] = entry;
  }

  // Programs for the other architecture build and push and then fail on every
  // host they are pulled to, so they are refused here, by path.
  final Directory scratch = Directory.systemTemp.createTempSync('dartvel_image_arch');
  try {
    final List<String> elf = <String>[];
    final Map<String, String> original = <String, String>{};
    for (final DVPackageEntry entry in byPath.values) {
      if (entry.kind != DVEntryKind.file) continue;
      final List<int> content = entry.read();
      if (content.length < 4 || content[0] != 0x7f || content[1] != 0x45 || content[2] != 0x4c || content[3] != 0x46) continue;
      final File copy = File('${scratch.path}/${elf.length}')..writeAsBytesSync(content);
      elf.add(copy.path);
      original[copy.path] = entry.path;
    }
    final List<String> wrong = dvWrongArchitecture(elf, spec.arch);
    if (wrong.isNotEmpty) {
      throw FormatException(
        'The image is for ${spec.arch.cli}, but ${wrong.map((String path) => original[path]).join(', ')} '
        '${wrong.length == 1 ? 'is not a program' : 'are not programs'} for ${spec.arch.cli}. '
        'Build ${spec.arch.cli} binaries on an ${spec.arch.cli} machine, or on one with a true cross toolchain.',
      );
    }
  } finally {
    scratch.deleteSync(recursive: true);
  }

  byPath['/home/app'] = const DVPackageEntry.directory('/home/app', mode: 448);
  if (server) byPath['/data'] = const DVPackageEntry.directory('/data', mode: 448);

  // Every parent directory present, parents first.
  for (final String path in byPath.keys.toList()) {
    String parent = path;
    while ((parent = parent.substring(0, parent.lastIndexOf('/'))).isNotEmpty) {
      byPath.putIfAbsent(parent, () => DVPackageEntry.directory(parent));
    }
  }
  final List<String> paths = byPath.keys.toList()..sort();
  final List<DVPackageEntry> layer = <DVPackageEntry>[for (final String path in paths) byPath[path]!];
  final List<int> rootfs = _chown(
    dvTar(layer, epoch: epoch),
    <String>{'./home/app', if (server) './data'},
    dvImageUid,
  );

  final List<String> lines = <String>[
    '# Written by dartvel build --format docker-distroless. Build for one architecture with',
    '#   docker build --platform linux/${spec.arch.snap} .',
    '# There is no RUN step: nothing is executed while building, so any platform builds anywhere.',
    'ARG BASE=$dvDistrolessBase',
    r'FROM ${BASE}',
    'LABEL org.opencontainers.image.title=${_quote(spec.name)}',
    'LABEL org.opencontainers.image.description=${_quote(spec.summary)}',
    'LABEL org.opencontainers.image.version=${_quote(spec.version)}',
    if (spec.license != null) 'LABEL org.opencontainers.image.licenses=${_quote(spec.license!)}',
    if (spec.homepage != null) 'LABEL org.opencontainers.image.url=${_quote(spec.homepage!)}',
    if (source != null) 'LABEL org.opencontainers.image.source=${_quote(source)}',
    if (revision != null) 'LABEL org.opencontainers.image.revision=${_quote(revision)}',
    if (server) 'LABEL dev.dartvel.health-path=${_quote(healthPath)}',
    'ADD rootfs.tar /',
    'ENV HOME=/home/app',
    if (server) 'ENV DARTVEL_PORT=$dvImagePort',
    if (server) 'ENV DARTVEL_DATA_DIR=/data',
    if (server) 'EXPOSE $dvImagePort',
    if (server) 'VOLUME ["/data"]',
    'USER $dvImageUid:$dvImageUid',
    'WORKDIR /home/app',
    'ENTRYPOINT [${jsonEncode(entrypoint)}]',
  ];
  final String dockerfile = '${lines.join('\n')}\n';

  final Directory context = Directory(
    '$outputDirectory/$name-${dvDockerTag(spec.version)}-${spec.arch.deb}-distroless',
  )..createSync(recursive: true);
  File('${context.path}/Dockerfile').writeAsStringSync(dockerfile);
  File('${context.path}/rootfs.tar').writeAsBytesSync(rootfs);
  File('${context.path}/.dockerignore').writeAsStringSync('*\n!rootfs.tar\n');
  return context.path;
}
