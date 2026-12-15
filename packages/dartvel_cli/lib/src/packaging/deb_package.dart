/// The Debian package writer: `dartvel build linux --format deb`.
///
/// A .deb is an ar archive of `debian-binary`, `control.tar.gz` and
/// `data.tar.gz`. Written here, in Dart, so a build machine needs no dpkg.
/// Imports only `dart:` libraries.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'archive.dart';
import 'package_model.dart';

/// The Debian version of a project version: `3.50.4` -> `3.50.4-1`.
/// A pre-release uses `~` so it sorts below its release (`3.51.0~beta.1-1`
/// is older than `3.51.0-1`), which a hyphen would not do.
String dvDebVersion(String projectVersion, int revision) {
  final String text = projectVersion.trim().replaceFirst(RegExp(r'^v'), '');
  final RegExpMatch? match = RegExp(
    r'^(\d+)\.(\d+)\.(\d+)(?:-([0-9A-Za-z.-]+))?(?:\+([0-9A-Za-z.]+))?$',
  ).firstMatch(text);
  if (match == null) {
    throw FormatException('"$projectVersion" is not a version (major.minor.patch, optionally -pre-release and +build).');
  }
  final String upstream = '${match[1]}.${match[2]}.${match[3]}'
      '${match[4] == null ? '' : '~${match[4]}'}${match[5] == null ? '' : '+${match[5]}'}';
  return '$upstream-$revision';
}

/// A legal Debian package name from a pubspec name: lowercase, `_` becomes `-`.
String dvDebName(String pubspecName) {
  final String name = pubspecName.trim().toLowerCase().replaceAll('_', '-');
  if (!RegExp(r'^[a-z0-9][a-z0-9+.-]+$').hasMatch(name)) {
    throw FormatException('"$pubspecName" cannot be a Debian package name (two or more of a-z, 0-9, + - .; starting with a letter or digit).');
  }
  return name;
}

/// Debian package for each shared library a binary is linked against.
/// A soname missing from here is refused: guessing a dependency produces a
/// package that installs and then fails to start.
const Map<String, String> dvDebLibraryPackages = <String, String>{
  'libgcc_s.so.1': 'libgcc-s1',
  'libstdc++.so.6': 'libstdc++6',
  'libz.so.1': 'zlib1g',
  'libgtk-3.so.0': 'libgtk-3-0',
  'libgdk-3.so.0': 'libgtk-3-0',
  'libglib-2.0.so.0': 'libglib2.0-0',
  'libgobject-2.0.so.0': 'libglib2.0-0',
  'libgio-2.0.so.0': 'libglib2.0-0',
  'libgmodule-2.0.so.0': 'libglib2.0-0',
  'libcairo.so.2': 'libcairo2',
  'libpango-1.0.so.0': 'libpango-1.0-0',
  'libpangocairo-1.0.so.0': 'libpangocairo-1.0-0',
  'libatk-1.0.so.0': 'libatk1.0-0',
  'libgdk_pixbuf-2.0.so.0': 'libgdk-pixbuf-2.0-0',
  'libepoxy.so.0': 'libepoxy0',
  'libX11.so.6': 'libx11-6',
  'libfontconfig.so.1': 'libfontconfig1',
  'libfreetype.so.6': 'libfreetype6',
  'libharfbuzz.so.0': 'libharfbuzz0b',
  'libsecret-1.so.0': 'libsecret-1-0',
  'libssl.so.3': 'libssl3',
  'libcrypto.so.3': 'libssl3',
  'libsqlite3.so.0': 'libsqlite3-0',
  'libasound.so.2': 'libasound2',
};

/// The libc entries are dependencies of every package through `libc6`, so
/// they never get a line of their own.
const Set<String> dvGlibcSonames = <String>{
  'libc.so.6',
  'libm.so.6',
  'libdl.so.2',
  'libpthread.so.0',
  'librt.so.1',
  'libutil.so.1',
  'libresolv.so.2',
  'ld-linux-x86-64.so.2',
  'ld-linux-aarch64.so.1',
};

List<String> dvDebDepends(DVPackageSpec spec) {
  final List<String> depends = <String>[];
  if (spec.needs.glibcFloor != null || spec.needs.sonames.any(dvGlibcSonames.contains)) {
    depends.add(spec.needs.glibcFloor == null ? 'libc6' : 'libc6 (>= ${spec.needs.glibcFloor})');
  }
  for (final String soname in spec.needs.sonames) {
    if (dvGlibcSonames.contains(soname)) continue;
    final String? package = dvDebLibraryPackages[soname];
    if (package == null) {
      throw FormatException(
        '$soname is linked by the application and Dartvel does not know which Debian package provides it. '
        'Declare it under dartvel.package.depends in pubspec.yaml (for example libfoo1), or bundle the library.',
      );
    }
    if (!depends.contains(package)) depends.add(package);
  }
  for (final String extra in spec.extraDepends) {
    if (!depends.contains(extra)) depends.add(extra);
  }
  return depends;
}

/// The `control` file.
String dvDebControl(DVPackageSpec spec) {
  final List<String> depends = dvDebDepends(spec);
  final StringBuffer out = StringBuffer()
    ..writeln('Package: ${dvDebName(spec.name)}')
    ..writeln('Version: ${dvDebVersion(spec.version, spec.release)}')
    ..writeln('Architecture: ${spec.arch.deb}')
    ..writeln('Maintainer: ${spec.maintainer}')
    ..writeln('Installed-Size: ${(spec.installedSize / 1024).ceil()}');
  if (depends.isNotEmpty) out.writeln('Depends: ${depends.join(', ')}');
  if (spec.suggests.isNotEmpty) out.writeln('Suggests: ${spec.suggests.join(', ')}');
  out
    ..writeln('Section: ${spec.section}')
    ..writeln('Priority: optional');
  if (spec.homepage != null) out.writeln('Homepage: ${spec.homepage}');
  out.writeln('Description: ${spec.summary}');
  for (final String line in spec.description.trim().split('\n')) {
    out.writeln(line.trim().isEmpty ? ' .' : ' ${line.trimRight()}');
  }
  return out.toString();
}

/// The `md5sums` file dpkg verifies installed files against (`debsums`).
String _md5sums(DVPackageSpec spec, List<String> digests) {
  final StringBuffer out = StringBuffer();
  int i = 0;
  for (final DVPackageEntry entry in spec.entries) {
    if (entry.kind != DVEntryKind.file) continue;
    out.writeln('${digests[i++]}  ${entry.path.substring(1)}');
  }
  return out.toString();
}

/// Writes `<name>_<version>_<arch>.deb` into [outputDirectory] and returns its path.
String dvWriteDeb(DVPackageSpec spec, String outputDirectory) {
  final int epoch = spec.sourceDateEpoch ?? DateTime.now().millisecondsSinceEpoch ~/ 1000;
  final String control = dvDebControl(spec);
  final List<String> digests = <String>[
    for (final DVPackageEntry entry in spec.entries)
      if (entry.kind == DVEntryKind.file) _md5(entry.read()),
  ];
  final List<DVPackageEntry> controlEntries = <DVPackageEntry>[
    const DVPackageEntry.directory(''),
    DVPackageEntry.generated('/control', utf8.encode(control)),
    DVPackageEntry.generated('/md5sums', utf8.encode(_md5sums(spec, digests))),
  ];
  final List<int> controlTar = dvTarGz(controlEntries, epoch: epoch);
  final List<int> dataTar = dvTarGz(spec.entries, epoch: epoch);
  final List<int> deb = dvAr(<MapEntry<String, List<int>>>[
    MapEntry<String, List<int>>('debian-binary', ascii.encode('2.0\n')),
    MapEntry<String, List<int>>('control.tar.gz', controlTar),
    MapEntry<String, List<int>>('data.tar.gz', dataTar),
  ], epoch: epoch);
  final Directory directory = Directory(outputDirectory)..createSync(recursive: true);
  final String path =
      '${directory.path}/${dvDebName(spec.name)}_${dvDebVersion(spec.version, spec.release)}_${spec.arch.deb}.deb';
  File(path).writeAsBytesSync(deb);
  return path;
}

/// MD5 of [bytes] as hex, by the `md5sum` of coreutils when present and by an
/// in-process implementation otherwise. dpkg's `md5sums` file is a checksum
/// for `debsums`, not a security control, so MD5 is what the format asks for.
String _md5(List<int> bytes) => dvMd5Hex(bytes);

/// MD5, written out (RFC 1321). `dart:io` has no digests and the packaging
/// library imports nothing else.
String dvMd5Hex(List<int> message) {
  const List<int> shifts = <int>[
    7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22,
    5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20,
    4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23,
    6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21,
  ];
  final List<int> k = List<int>.generate(
    64,
    (int i) => (4294967296 * _sinAbs(i + 1)).floor() & 0xffffffff,
  );
  int a0 = 0x67452301, b0 = 0xefcdab89, c0 = 0x98badcfe, d0 = 0x10325476;
  final int bitLength = message.length * 8;
  final List<int> padded = <int>[...message, 0x80];
  while (padded.length % 64 != 56) {
    padded.add(0);
  }
  for (int i = 0; i < 8; i++) {
    padded.add((bitLength >> (8 * i)) & 0xff);
  }
  int rotl(int x, int c) => ((x << c) | (x >> (32 - c))) & 0xffffffff;
  for (int offset = 0; offset < padded.length; offset += 64) {
    final List<int> m = List<int>.generate(
      16,
      (int i) =>
          padded[offset + i * 4] |
          (padded[offset + i * 4 + 1] << 8) |
          (padded[offset + i * 4 + 2] << 16) |
          (padded[offset + i * 4 + 3] << 24),
    );
    int a = a0, b = b0, c = c0, d = d0;
    for (int i = 0; i < 64; i++) {
      int f, g;
      if (i < 16) {
        f = (b & c) | (~b & d);
        g = i;
      } else if (i < 32) {
        f = (d & b) | (~d & c);
        g = (5 * i + 1) % 16;
      } else if (i < 48) {
        f = b ^ c ^ d;
        g = (3 * i + 5) % 16;
      } else {
        f = c ^ (b | (~d & 0xffffffff));
        g = (7 * i) % 16;
      }
      f = (f + a + k[i] + m[g]) & 0xffffffff;
      a = d;
      d = c;
      c = b;
      b = (b + rotl(f, shifts[i])) & 0xffffffff;
    }
    a0 = (a0 + a) & 0xffffffff;
    b0 = (b0 + b) & 0xffffffff;
    c0 = (c0 + c) & 0xffffffff;
    d0 = (d0 + d) & 0xffffffff;
  }
  String le(int x) => <int>[x & 0xff, (x >> 8) & 0xff, (x >> 16) & 0xff, (x >> 24) & 0xff]
      .map((int b) => b.toRadixString(16).padLeft(2, '0'))
      .join();
  return le(a0) + le(b0) + le(c0) + le(d0);
}

double _sinAbs(int i) => _sin(i.toDouble()).abs();

/// sin(x) by `dart:math` would be an import; the constant table of MD5 is
/// floor(2^32 * abs(sin(i + 1))), so the standard library is the right tool.
double _sin(double x) => math.sin(x);
