/// What the built binaries need from the machine they run on, read from the
/// ELF files: the shared libraries they load and the newest glibc symbol
/// version they use. Read here rather than by `readelf` or `ldd` because
/// neither runs a foreign architecture's binary and `readelf` is not on every
/// build machine; an arm64 package is built, and read, on an amd64 host.
///
/// Handles little-endian ELF64 (x86-64 and aarch64), the two Linux targets.
/// Imports only `dart:` libraries.
library;

import 'dart:io';
import 'dart:typed_data';

import 'package_model.dart';

/// What one ELF file declares.
class DVElfInfo {
  const DVElfInfo({required this.needed, required this.versions, this.machine = 0});

  /// `e_machine`: 62 is x86-64, 183 is aarch64.
  final int machine;

  /// `DT_NEEDED`: the sonames it loads.
  final List<String> needed;

  /// Symbol versions it requires from other libraries (`GLIBC_2.34`).
  final List<String> versions;
}

/// Reads [path], or null when it is not a little-endian ELF64 file.
DVElfInfo? dvReadElf(String path) {
  final Uint8List bytes;
  try {
    bytes = File(path).readAsBytesSync();
  } on FileSystemException {
    return null;
  }
  if (bytes.length < 64 || bytes[0] != 0x7f || bytes[1] != 0x45 || bytes[2] != 0x4c || bytes[3] != 0x46) return null;
  if (bytes[4] != 2 || bytes[5] != 1) return null; // ELFCLASS64, little endian
  final ByteData data = ByteData.sublistView(bytes);
  final int sectionTable = data.getUint64(0x28, Endian.little);
  final int sectionSize = data.getUint16(0x3a, Endian.little);
  final int sectionCount = data.getUint16(0x3c, Endian.little);
  final int machine = data.getUint16(18, Endian.little);
  if (sectionTable == 0 || sectionCount == 0) {
    return DVElfInfo(needed: const <String>[], versions: const <String>[], machine: machine);
  }
  if (sectionTable + sectionCount * sectionSize > bytes.length) return null;

  ({int type, int offset, int size, int link}) section(int index) {
    final int at = sectionTable + index * sectionSize;
    return (
      type: data.getUint32(at + 4, Endian.little),
      offset: data.getUint64(at + 24, Endian.little),
      size: data.getUint64(at + 32, Endian.little),
      link: data.getUint32(at + 40, Endian.little),
    );
  }

  String text(int stringTable, int offset) {
    final ({int type, int offset, int size, int link}) table = section(stringTable);
    int end = table.offset + offset;
    while (end < bytes.length && bytes[end] != 0) {
      end++;
    }
    return String.fromCharCodes(bytes.sublist(table.offset + offset, end));
  }

  const int dynamic = 6;
  const int verneed = 0x6ffffffe;
  final List<String> needed = <String>[];
  final List<String> versions = <String>[];
  for (int index = 0; index < sectionCount; index++) {
    final ({int type, int offset, int size, int link}) s = section(index);
    if (s.type == dynamic) {
      for (int at = s.offset; at + 16 <= s.offset + s.size; at += 16) {
        final int tag = data.getUint64(at, Endian.little);
        if (tag == 0) break;
        if (tag == 1) needed.add(text(s.link, data.getUint64(at + 8, Endian.little)));
      }
    } else if (s.type == verneed) {
      int entry = s.offset;
      while (entry + 16 <= bytes.length) {
        final int count = data.getUint16(entry + 2, Endian.little);
        final int aux = data.getUint32(entry + 8, Endian.little);
        final int next = data.getUint32(entry + 12, Endian.little);
        int auxAt = entry + aux;
        for (int i = 0; i < count; i++) {
          versions.add(text(s.link, data.getUint32(auxAt + 8, Endian.little)));
          final int auxNext = data.getUint32(auxAt + 12, Endian.little);
          if (auxNext == 0) break;
          auxAt += auxNext;
        }
        if (next == 0) break;
        entry += next;
      }
    }
  }
  return DVElfInfo(needed: needed, versions: versions, machine: machine);
}

/// The highest `GLIBC_x.y` in [versions] as `x.y`, compared numerically
/// (2.9 is older than 2.18), or null when none is a glibc version.
String? dvGlibcFloor(Iterable<String> versions) {
  List<int>? best;
  for (final String version in versions) {
    final RegExpMatch? match = RegExp(r'^GLIBC_(\d+(?:\.\d+)*)$').firstMatch(version);
    if (match == null) continue;
    final List<int> parts = match[1]!.split('.').map(int.parse).toList();
    if (best == null || _compare(parts, best) > 0) best = parts;
  }
  return best?.join('.');
}

int _compare(List<int> a, List<int> b) {
  for (int i = 0; i < a.length || i < b.length; i++) {
    final int left = i < a.length ? a[i] : 0;
    final int right = i < b.length ? b[i] : 0;
    if (left != right) return left.compareTo(right);
  }
  return 0;
}

/// Everything [files] need, minus the libraries the package [carried] itself
/// (by soname). Files that are not ELF are skipped.
DVElfNeeds dvElfNeedsOf(Iterable<String> files, {Set<String> carried = const <String>{}}) {
  final Set<String> sonames = <String>{};
  final List<String> versions = <String>[];
  for (final String file in files) {
    final DVElfInfo? info = dvReadElf(file);
    if (info == null) continue;
    sonames.addAll(info.needed.where((String soname) => !carried.contains(soname)));
    versions.addAll(info.versions);
  }
  return DVElfNeeds(sonames: sonames.toList()..sort(), glibcFloor: dvGlibcFloor(versions));
}

/// The ELF machine number of [arch].
int dvElfMachineOf(DVLinuxArch arch) => switch (arch) {
  DVLinuxArch.x64 => 62,
  DVLinuxArch.arm64 => 183,
};

/// The files in [files] that are ELF programs or libraries for a different
/// architecture than [arch]. An empty list is what a package for [arch]
/// needs: a package labelled arm64 that carries an x86-64 launcher installs
/// and then cannot start, and nothing else catches it before a user does.
List<String> dvWrongArchitecture(Iterable<String> files, DVLinuxArch arch) => <String>[
  for (final String file in files)
    if (dvReadElf(file) case final DVElfInfo info when info.machine != dvElfMachineOf(arch)) file,
];
