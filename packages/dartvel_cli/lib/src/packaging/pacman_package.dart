/// The Arch Linux package writer: `dartvel build linux --format pacman`.
///
/// A pacman package is a tar compressed with zstd that begins with three
/// metadata files: `.PKGINFO` (what pacman reads to install it), `.BUILDINFO`
/// and `.MTREE` (a gzipped mtree listing every file with its size and digests,
/// which `pacman -Qk` checks an installed package against). Written here, in
/// Dart, so a build machine needs neither makepkg nor an Arch install; only
/// the `zstd` program, which every distribution carries, for the compression.
///
/// Imports only `dart:` libraries and the packaging library.
library;

import 'dart:convert';
import 'dart:io';

import 'archive.dart';
import 'deb_package.dart' show dvDebLibraryPackages, dvGlibcSonames, dvMd5Hex;
import 'package_model.dart';

/// The pacman version of a project version, without the release counter:
/// `3.50.4` stays `3.50.4`. A pacman version cannot contain a hyphen, so a
/// pre-release is joined to its release number by its words
/// (`3.51.0-beta.1` becomes `3.51.0beta.1`), which pacman's `vercmp` orders
/// below `3.51.0` as it orders `1.0rc1` below `1.0`.
String dvPacmanVersion(String projectVersion) {
  final String text = projectVersion.trim().replaceFirst(RegExp(r'^v'), '');
  final RegExpMatch? match = RegExp(
    r'^(\d+)\.(\d+)\.(\d+)(?:-([0-9A-Za-z.-]+))?(?:\+([0-9A-Za-z.]+))?$',
  ).firstMatch(text);
  if (match == null) {
    throw FormatException('"$projectVersion" is not a version (major.minor.patch, optionally -pre-release and +build).');
  }
  final String pre = match[4] == null ? '' : match[4]!.replaceAll('-', '.');
  return '${match[1]}.${match[2]}.${match[3]}$pre${match[5] == null ? '' : '+${match[5]}'}';
}

/// A legal pacman package name from a pubspec name: lowercase, `_` becomes `-`.
String dvPacmanName(String pubspecName) {
  final String name = pubspecName.trim().toLowerCase().replaceAll('_', '-');
  if (!RegExp(r'^[a-z0-9@+][a-z0-9@.+-]*$').hasMatch(name)) {
    throw FormatException(
      '"$pubspecName" cannot be a pacman package name (a-z, 0-9, @ . + -; not starting with a hyphen or a dot).',
    );
  }
  return name;
}

/// Arch package for each shared library, keyed by soname. Anything missing is
/// refused: a guessed dependency installs and then fails to start.
const Map<String, String> dvPacmanLibraryPackages = <String, String>{
  'libgcc_s.so.1': 'gcc-libs',
  'libstdc++.so.6': 'gcc-libs',
  'libz.so.1': 'zlib',
  'libgtk-3.so.0': 'gtk3',
  'libgdk-3.so.0': 'gtk3',
  'libglib-2.0.so.0': 'glib2',
  'libgobject-2.0.so.0': 'glib2',
  'libgio-2.0.so.0': 'glib2',
  'libgmodule-2.0.so.0': 'glib2',
  'libcairo.so.2': 'cairo',
  'libpango-1.0.so.0': 'pango',
  'libpangocairo-1.0.so.0': 'pango',
  'libatk-1.0.so.0': 'at-spi2-core',
  'libgdk_pixbuf-2.0.so.0': 'gdk-pixbuf2',
  'libepoxy.so.0': 'libepoxy',
  'libX11.so.6': 'libx11',
  'libfontconfig.so.1': 'fontconfig',
  'libfreetype.so.6': 'freetype2',
  'libharfbuzz.so.0': 'harfbuzz',
  'libsecret-1.so.0': 'libsecret',
  'libssl.so.3': 'openssl',
  'libcrypto.so.3': 'openssl',
  'libsqlite3.so.0': 'sqlite',
  'libasound.so.2': 'alsa-lib',
};

/// Programs a project may name in `dartvel.package.depends` (as Debian names)
/// that are not libraries, with their Arch names.
const Map<String, String> _programNames = <String, String>{
  'git': 'git',
  'tar': 'tar',
  'gzip': 'gzip',
  'curl': 'curl',
  'wget': 'wget',
  'unzip': 'unzip',
  'zip': 'zip',
  'xz-utils': 'xz',
  'clang': 'clang',
  'cmake': 'cmake',
  'ninja-build': 'ninja',
  'pkg-config': 'pkgconf',
  'build-essential': 'base-devel',
  'ca-certificates': 'ca-certificates',
  'openssh-client': 'openssh',
  'nodejs': 'nodejs',
};

String _archFromDebian(String debianName) {
  final String? program = _programNames[debianName];
  if (program != null) return program;
  for (final MapEntry<String, String> library in dvDebLibraryPackages.entries) {
    if (library.value == debianName) {
      final String? arch = dvPacmanLibraryPackages[library.key];
      if (arch != null) return arch;
    }
  }
  throw FormatException(
    '"$debianName" is declared as a dependency and Dartvel does not know its Arch name. '
    'Declare a package every distribution names alike, or bundle what it provides.',
  );
}

/// The `depend` lines: the glibc floor, then the packages the linked
/// libraries come from, then what the project declared.
List<String> dvPacmanDepends(DVPackageSpec spec) {
  final List<String> depends = <String>[];
  if (spec.needs.glibcFloor != null || spec.needs.sonames.any(dvGlibcSonames.contains)) {
    depends.add(spec.needs.glibcFloor == null ? 'glibc' : 'glibc>=${spec.needs.glibcFloor}');
  }
  for (final String soname in spec.needs.sonames) {
    if (dvGlibcSonames.contains(soname)) continue;
    final String? package = dvPacmanLibraryPackages[soname];
    if (package == null) {
      throw FormatException(
        '$soname is linked by the application and Dartvel does not know which Arch package provides it. '
        'Declare it under dartvel.package.depends in pubspec.yaml, or bundle the library.',
      );
    }
    if (!depends.contains(package)) depends.add(package);
  }
  for (final String extra in spec.extraDepends) {
    final String package = _archFromDebian(extra);
    if (!depends.contains(package)) depends.add(package);
  }
  return depends;
}

/// Licences Arch's `licenses` package ships the text of. Any other is written
/// as a `LicenseRef-` and the text travels in `/usr/share/licenses/<name>/`.
const Set<String> _commonLicenses = <String>{
  'MIT', 'Apache-2.0', 'BSD-2-Clause', 'BSD-3-Clause', 'ISC', 'MPL-2.0', 'Unlicense', '0BSD', 'CC0-1.0', 'Zlib',
  'GPL-2.0-only', 'GPL-2.0-or-later', 'GPL-3.0-only', 'GPL-3.0-or-later', 'LGPL-2.1-only', 'LGPL-2.1-or-later',
  'LGPL-3.0-only', 'LGPL-3.0-or-later', 'AGPL-3.0-only', 'AGPL-3.0-or-later',
};

String _licenseLine(String? license) {
  if (license == null || license.trim().isEmpty) return 'custom';
  final String text = license.trim();
  if (_commonLicenses.contains(text) || text.startsWith('LicenseRef-')) return text;
  return 'LicenseRef-$text';
}

String _oneLine(String text) => text.replaceAll(RegExp(r'\s*[\r\n]+\s*'), ' ').trim();

/// `.PKGINFO`.
String dvPacmanPkginfo(DVPackageSpec spec) {
  final String name = dvPacmanName(spec.name);
  final int epoch = spec.sourceDateEpoch ?? DateTime.now().millisecondsSinceEpoch ~/ 1000;
  final StringBuffer out = StringBuffer()
    ..writeln('# Generated by dartvel')
    ..writeln('pkgname = $name')
    ..writeln('pkgbase = $name')
    ..writeln('xdata = pkgtype=pkg')
    ..writeln('pkgver = ${dvPacmanVersion(spec.version)}-${spec.release}')
    ..writeln('pkgdesc = ${_oneLine(spec.summary)}');
  if (spec.homepage != null) out.writeln('url = ${spec.homepage}');
  out
    ..writeln('builddate = $epoch')
    ..writeln('packager = ${_oneLine(spec.maintainer)}')
    ..writeln('size = ${spec.installedSize}')
    ..writeln('arch = ${spec.arch.rpm}')
    ..writeln('license = ${_licenseLine(spec.license)}');
  for (final String depend in dvPacmanDepends(spec)) {
    out.writeln('depend = $depend');
  }
  // Suggestions are hints, so one with no Arch name is left out rather than
  // refusing the package (a dependency with no name is refused above).
  for (final String suggested in spec.suggests) {
    try {
      out.writeln('optdepend = ${_archFromDebian(suggested)}');
    } on FormatException {
      continue;
    }
  }
  return out.toString();
}

/// `.BUILDINFO`, the minimum pacman tooling reads.
String dvPacmanBuildinfo(DVPackageSpec spec) {
  final String name = dvPacmanName(spec.name);
  final int epoch = spec.sourceDateEpoch ?? DateTime.now().millisecondsSinceEpoch ~/ 1000;
  return 'format = 2\n'
      'pkgname = $name\n'
      'pkgbase = $name\n'
      'pkgver = ${dvPacmanVersion(spec.version)}-${spec.release}\n'
      'pkgarch = ${spec.arch.rpm}\n'
      'packager = ${_oneLine(spec.maintainer)}\n'
      'builddate = $epoch\n'
      'buildtool = dartvel\n';
}

String _mtreePath(String path) {
  final StringBuffer out = StringBuffer('.');
  for (final int byte in utf8.encode(path.startsWith('/') ? path : '/$path')) {
    final bool plain = byte > 32 && byte < 127 && byte != 0x5c && byte != 0x23 && byte != 0x2a && byte != 0x3f && byte != 0x5b;
    out.write(plain ? String.fromCharCode(byte) : '\\${byte.toRadixString(8).padLeft(3, '0')}');
  }
  return out.toString();
}

/// The mtree `.MTREE` holds: every file, directory and link with its mode,
/// time and (for files) size, MD5 and SHA-256. [extraFiles] are the package's
/// own metadata files (`.PKGINFO`, `.BUILDINFO`), listed before [entries].
String dvPacmanMtree(
  List<DVPackageEntry> entries, {
  required int epoch,
  Map<String, List<int>> extraFiles = const <String, List<int>>{},
}) {
  final StringBuffer out = StringBuffer('#mtree\n/set type=file uid=0 gid=0 mode=644\n');
  void file(String path, List<int> bytes, int mode) {
    out.write('${_mtreePath(path)} time=$epoch.0');
    if (mode != 420) out.write(' mode=${mode.toRadixString(8)}');
    out.writeln(' size=${bytes.length} md5digest=${dvMd5Hex(bytes)} sha256digest=${dvSha256Hex(bytes)}');
  }

  for (final MapEntry<String, List<int>> extra in extraFiles.entries) {
    file(extra.key, extra.value, 420);
  }
  for (final DVPackageEntry entry in entries) {
    switch (entry.kind) {
      case DVEntryKind.directory:
        out.writeln('${_mtreePath(entry.path)} type=dir mode=${(entry.mode & 4095).toRadixString(8)} time=$epoch.0');
      case DVEntryKind.symlink:
        out.writeln(
          '${_mtreePath(entry.path)} type=link mode=${(entry.mode & 4095).toRadixString(8)} time=$epoch.0 '
          'link=${_mtreePath(entry.linkTarget!).substring(1).replaceFirst(RegExp(r'^/'), '')}',
        );
      case DVEntryKind.file:
        file(entry.path, entry.read(), entry.mode & 4095);
    }
  }
  return out.toString();
}

/// Writes `<name>-<version>-<release>-<arch>.pkg.tar.zst` into
/// [outputDirectory] and returns its path. Needs the `zstd` program; where it
/// is absent the package is written as `.pkg.tar.xz` with `xz`, which pacman
/// installs the same way, and where neither exists the build says so.
String dvWritePacman(DVPackageSpec spec, String outputDirectory) {
  final int epoch = spec.sourceDateEpoch ?? DateTime.now().millisecondsSinceEpoch ~/ 1000;
  final String name = dvPacmanName(spec.name);
  final List<int> pkginfo = utf8.encode(dvPacmanPkginfo(spec));
  final List<int> buildinfo = utf8.encode(dvPacmanBuildinfo(spec));
  final List<int> mtree = dvGzip(utf8.encode(
    dvPacmanMtree(
      spec.entries,
      epoch: epoch,
      extraFiles: <String, List<int>>{'.BUILDINFO': buildinfo, '.PKGINFO': pkginfo},
    ),
  ));
  final List<int> tar = dvTar(<DVPackageEntry>[
    DVPackageEntry.generated('/.PKGINFO', pkginfo),
    DVPackageEntry.generated('/.BUILDINFO', buildinfo),
    DVPackageEntry.generated('/.MTREE', mtree),
    ...spec.entries,
  ], epoch: epoch, dotPrefix: false);

  final Directory directory = Directory(outputDirectory)..createSync(recursive: true);
  final bool hasZstd = _runs('zstd');
  if (!hasZstd && !_runs('xz')) {
    throw StateError('Writing a pacman package needs the zstd program (or xz); install zstd and build again.');
  }
  final String extension = hasZstd ? 'zst' : 'xz';
  final String path =
      '${directory.path}/$name-${dvPacmanVersion(spec.version)}-${spec.release}-${spec.arch.rpm}.pkg.tar.$extension';
  final Directory scratch = Directory.systemTemp.createTempSync('dartvel_pacman');
  try {
    final File raw = File('${scratch.path}/package.tar')..writeAsBytesSync(tar);
    final ProcessResult result = hasZstd
        ? Process.runSync('zstd', <String>['-q', '-19', '-T1', '-f', '-o', path, raw.path])
        : Process.runSync('sh', <String>['-c', 'xz -9e -c "${raw.path}" > "$path"']);
    if (result.exitCode != 0) {
      throw StateError('Compressing the package failed: ${result.stderr}');
    }
  } finally {
    scratch.deleteSync(recursive: true);
  }
  return path;
}

bool _runs(String program) {
  try {
    return Process.runSync(program, <String>['--version']).exitCode == 0;
  } on ProcessException {
    return false;
  }
}

/// SHA-256 of [message] as hex (FIPS 180-4). `dart:io` has no digests and the
/// packaging library imports nothing else.
String dvSha256Hex(List<int> message) {
  const List<int> k = <int>[
    0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
    0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
    0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
    0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
    0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
    0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
    0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
    0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
  ];
  final List<int> h = <int>[
    0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, 0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19,
  ];
  final int bitLength = message.length * 8;
  final List<int> padded = <int>[...message, 0x80];
  while (padded.length % 64 != 56) {
    padded.add(0);
  }
  for (int i = 7; i >= 0; i--) {
    padded.add((bitLength >> (8 * i)) & 0xff);
  }
  int rotr(int x, int n) => ((x >> n) | (x << (32 - n))) & 0xffffffff;
  final List<int> w = List<int>.filled(64, 0);
  for (int offset = 0; offset < padded.length; offset += 64) {
    for (int i = 0; i < 16; i++) {
      w[i] = (padded[offset + i * 4] << 24) |
          (padded[offset + i * 4 + 1] << 16) |
          (padded[offset + i * 4 + 2] << 8) |
          padded[offset + i * 4 + 3];
    }
    for (int i = 16; i < 64; i++) {
      final int s0 = rotr(w[i - 15], 7) ^ rotr(w[i - 15], 18) ^ (w[i - 15] >> 3);
      final int s1 = rotr(w[i - 2], 17) ^ rotr(w[i - 2], 19) ^ (w[i - 2] >> 10);
      w[i] = (w[i - 16] + s0 + w[i - 7] + s1) & 0xffffffff;
    }
    int a = h[0], b = h[1], c = h[2], d = h[3], e = h[4], f = h[5], g = h[6], hh = h[7];
    for (int i = 0; i < 64; i++) {
      final int s1 = rotr(e, 6) ^ rotr(e, 11) ^ rotr(e, 25);
      final int ch = (e & f) ^ (~e & 0xffffffff & g);
      final int t1 = (hh + s1 + ch + k[i] + w[i]) & 0xffffffff;
      final int s0 = rotr(a, 2) ^ rotr(a, 13) ^ rotr(a, 22);
      final int maj = (a & b) ^ (a & c) ^ (b & c);
      final int t2 = (s0 + maj) & 0xffffffff;
      hh = g;
      g = f;
      f = e;
      e = (d + t1) & 0xffffffff;
      d = c;
      c = b;
      b = a;
      a = (t1 + t2) & 0xffffffff;
    }
    h[0] = (h[0] + a) & 0xffffffff;
    h[1] = (h[1] + b) & 0xffffffff;
    h[2] = (h[2] + c) & 0xffffffff;
    h[3] = (h[3] + d) & 0xffffffff;
    h[4] = (h[4] + e) & 0xffffffff;
    h[5] = (h[5] + f) & 0xffffffff;
    h[6] = (h[6] + g) & 0xffffffff;
    h[7] = (h[7] + hh) & 0xffffffff;
  }
  return h.map((int word) => word.toRadixString(16).padLeft(8, '0')).join();
}
