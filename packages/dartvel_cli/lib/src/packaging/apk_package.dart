/// The Alpine package writer: `dartvel build linux --format apk`.
///
/// An .apk (apk-tools 2.x, which Alpine 3.x ships) is two or three gzip
/// streams written one after the other:
///
///  1. the signature: a tar holding one file, `.SIGN.RSA.<key file name>`, the
///     RSA-SHA1 signature of the control stream's bytes (left out when the
///     package is unsigned; apk refuses an unsigned package unless told
///     `--allow-untrusted`);
///  2. the control: a tar holding `.PKGINFO`, which names the package and
///     carries `datahash`, the SHA-256 of the data stream;
///  3. the data: a tar of the files, whose entries carry the SHA-1 of their
///     content in a pax record that `apk audit` compares against.
///
/// The signature and control tars have no end-of-archive blocks: a zero block
/// would end the tar and apk would read the next stream as part of it. The
/// layout was compared with a package built by `abuild` in alpine:3.21.
///
/// The Dartvel CLI release binary is built against glibc and Alpine is musl.
/// What that means for a package is decided by [dvApkDepends] and written up in
/// docs/packaging/apk.md.
///
/// Imports only `dart:` libraries.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'archive.dart' show dvGzip;
import 'deb_package.dart' show dvDebName, dvGlibcSonames;
import 'package_model.dart';

/// The Alpine version of a project version: `3.50.4` -> `3.50.4-r0`.
///
/// A pre-release becomes an Alpine suffix (`_alpha`, `_beta`, `_pre`, `_rc`),
/// all of which sort below the release; a build number (`+7`) becomes `_p7`,
/// which sorts above it. A pre-release name Alpine has no suffix for is
/// refused rather than mapped to something that would sort wrongly. The
/// packaging revision counts from `r0`, Alpine's convention, so release 1 is r0.
String dvApkVersion(String projectVersion, int release) {
  final String text = projectVersion.trim().replaceFirst(RegExp(r'^v'), '');
  final RegExpMatch? match = RegExp(
    r'^(\d+)\.(\d+)\.(\d+)(?:-([0-9A-Za-z.-]+))?(?:\+([0-9A-Za-z.]+))?$',
  ).firstMatch(text);
  if (match == null) {
    throw FormatException('"$projectVersion" is not a version (major.minor.patch, optionally -pre-release and +build).');
  }
  final StringBuffer version = StringBuffer('${match[1]}.${match[2]}.${match[3]}');
  final String? pre = match[4];
  if (pre != null) {
    final RegExpMatch? suffix = RegExp(r'^(alpha|beta|pre|rc)\.?(\d*)$').firstMatch(pre);
    if (suffix == null) {
      throw FormatException(
        'The pre-release "$pre" has no Alpine version suffix (alpha, beta, pre or rc, optionally with a number), '
        'so it would sort wrongly. Rename it or release without the pre-release part.',
      );
    }
    version.write('_${suffix[1]}${suffix[2]}');
  }
  final String? build = match[5];
  if (build != null) {
    if (!RegExp(r'^\d+$').hasMatch(build)) {
      throw FormatException('The build number "$build" must be digits for an Alpine version (+7 becomes _p7).');
    }
    version.write('_p$build');
  }
  return '$version-r${release - 1}';
}

/// Alpine packages for the shared libraries a glibc binary links, when it runs
/// on Alpine through gcompat. Only libraries that do not themselves need a
/// graphical stack: see [dvApkDepends].
const Map<String, String> dvApkGlibcLibraryPackages = <String, String>{
  'libgcc_s.so.1': 'libgcc',
  'libstdc++.so.6': 'libstdc++',
  'libz.so.1': 'zlib',
};

/// What an Alpine package of [spec] depends on.
///
/// A binary built on Alpine links musl (`libc.musl-<arch>.so.1`) and apk
/// resolves each soname it loads by name, as `abuild` records them: `so:`
/// dependencies. A binary built against glibc cannot do that, because Alpine
/// has no glibc: it runs through gcompat, which supplies the glibc loader and
/// symbols, so the package depends on `gcompat` and on the few libraries a
/// self-contained binary links (libgcc). A glibc graphical application is
/// refused, because gcompat is a shim for the C library only: the toolkit
/// libraries Alpine installs (GTK and the rest) are musl builds, and a glibc
/// program cannot load them. That needs a build on Alpine.
List<String> dvApkDepends(DVPackageSpec spec) {
  final List<String> sonames = spec.needs.sonames;
  final List<String> depends = <String>[];
  void add(String name) {
    if (!depends.contains(name)) depends.add(name);
  }

  if (sonames.any((String s) => s.startsWith('libc.musl-'))) {
    for (final String soname in sonames) {
      add('so:$soname');
    }
  } else {
    final bool glibc = spec.needs.glibcFloor != null || sonames.any(dvGlibcSonames.contains);
    if (glibc && spec.kind == DVPackageKind.gui) {
      throw FormatException(
        '${spec.name} is a graphical application built against glibc, and Alpine is musl: gcompat lets a glibc program '
        'run but cannot load the musl-built GTK and system libraries Alpine installs. Build it on Alpine (a musl build) '
        'to make an apk of it.',
      );
    }
    if (glibc) add('gcompat');
    for (final String soname in sonames) {
      if (dvGlibcSonames.contains(soname)) continue;
      final String? package = dvApkGlibcLibraryPackages[soname];
      if (package == null) {
        throw FormatException(
          '$soname is linked by the application and Dartvel does not know which Alpine package provides it for a glibc '
          'binary. Declare it under dartvel.package.depends in pubspec.yaml, or build on Alpine so the dependency is the '
          'soname itself.',
        );
      }
      add(package);
    }
  }
  for (final String extra in spec.extraDepends) {
    add(extra);
  }
  return depends;
}

/// `.PKGINFO`, in the order abuild writes it, with `datahash` last.
String dvApkPkginfo(DVPackageSpec spec, {required String dataHash}) {
  final int epoch = spec.sourceDateEpoch ?? DateTime.now().millisecondsSinceEpoch ~/ 1000;
  final String name = dvDebName(spec.name);
  final String version = dvApkVersion(spec.version, spec.release);
  final StringBuffer out = StringBuffer()
    ..writeln('pkgname = $name')
    ..writeln('pkgver = $version')
    ..writeln('pkgdesc = ${spec.summary.replaceAll(RegExp(r'\s+'), ' ').trim()}');
  if (spec.homepage != null) out.writeln('url = ${spec.homepage}');
  out
    ..writeln('builddate = $epoch')
    ..writeln('packager = ${spec.maintainer}')
    ..writeln('size = ${spec.installedSize}')
    ..writeln('arch = ${spec.arch.rpm}')
    ..writeln('origin = $name');
  if (spec.license != null) out.writeln('license = ${spec.license}');
  for (final String depend in dvApkDepends(spec)) {
    out.writeln('depend = $depend');
  }
  for (final DVPackageEntry entry in spec.entries) {
    if (entry.kind == DVEntryKind.directory) continue;
    final RegExpMatch? command = RegExp(r'^/(?:usr/)?s?bin/([^/]+)$').firstMatch(entry.path);
    if (command != null) out.writeln('provides = cmd:${command[1]}=$version');
  }
  out.writeln('datahash = $dataHash');
  return out.toString();
}

/// `<outputDirectory>/<x86_64|aarch64>/<name>-<pkgver>.apk`, the layout of an Alpine
/// repository (the file name does not say the architecture), created if missing.
///
/// With [signingKeyPath] (an RSA private key, PEM) and [signingKeyName] (the
/// file name the public key is installed under in `/etc/apk/keys`, such as
/// `dartvel@apk.dartvel.dev-6b1b0059.rsa.pub`) the package carries the
/// signature member; without them it is unsigned and apk refuses it unless
/// told `--allow-untrusted`. Repository tooling signs later with [dvApkSign].
String dvWriteApk(
  DVPackageSpec spec,
  String outputDirectory, {
  String? signingKeyPath,
  String? signingKeyName,
}) {
  if ((signingKeyPath == null) != (signingKeyName == null)) {
    throw ArgumentError('signingKeyPath and signingKeyName go together.');
  }
  if (signingKeyName != null && !RegExp(r'^[A-Za-z0-9][A-Za-z0-9@._+-]*$').hasMatch(signingKeyName)) {
    throw FormatException('"$signingKeyName" is not a plain file name for a key in /etc/apk/keys.');
  }
  final int epoch = spec.sourceDateEpoch ?? DateTime.now().millisecondsSinceEpoch ~/ 1000;
  final List<int> data = dvGzip(_dataTar(_withParentDirectories(spec.entries), epoch));
  final String info = dvApkPkginfo(spec, dataHash: dvApkSha256Hex(data));
  final List<int> control = dvGzip(_tarStream(<_TarFile>[_TarFile('.PKGINFO', utf8.encode(info))], epoch));
  final BytesBuilder apk = BytesBuilder();
  if (signingKeyPath != null) {
    final List<int> signature = dvApkSign(control, privateKeyPath: signingKeyPath);
    apk.add(dvGzip(_tarStream(<_TarFile>[_TarFile('.SIGN.RSA.$signingKeyName', signature)], epoch)));
  }
  apk.add(control);
  apk.add(data);
  final Directory directory = Directory(outputDirectory)..createSync(recursive: true);
  // Alpine repositories keep one directory per architecture, because the file
  // name does not carry it: two architectures of a release would overwrite each other.
  final Directory archDirectory = Directory('${directory.path}/${spec.arch.rpm}')..createSync(recursive: true);
  final String path = '${archDirectory.path}/${dvDebName(spec.name)}-${dvApkVersion(spec.version, spec.release)}.apk';
  File(path).writeAsBytesSync(apk.toBytes());
  return path;
}

/// The RSA-SHA1 signature of [controlStream] (the control gzip member's bytes)
/// by the private key at [privateKeyPath], made with `openssl`, which is on
/// every build machine that has a signing key.
List<int> dvApkSign(List<int> controlStream, {required String privateKeyPath}) {
  final Directory work = Directory.systemTemp.createTempSync('apk_sign');
  try {
    final File input = File('${work.path}/control.gz')..writeAsBytesSync(controlStream);
    final String output = '${work.path}/signature';
    final ProcessResult result = Process.runSync('openssl', <String>[
      'dgst', '-sha1', '-sign', privateKeyPath, '-out', output, input.path,
    ]);
    if (result.exitCode != 0) {
      throw StateError('openssl could not sign with $privateKeyPath: ${result.stderr}');
    }
    return File(output).readAsBytesSync();
  } finally {
    work.deleteSync(recursive: true);
  }
}

/// Signs the unsigned package at [apkPath] in place (or replaces the signature
/// of a signed one): what a repository tool does to packages that were built
/// without a key.
void dvApkSignFile(String apkPath, {required String privateKeyPath, required String keyName}) {
  if (!RegExp(r'^[A-Za-z0-9][A-Za-z0-9@._+-]*$').hasMatch(keyName)) {
    throw FormatException('"$keyName" is not a plain file name for a key in /etc/apk/keys.');
  }
  final Uint8List bytes = File(apkPath).readAsBytesSync();
  final List<List<int>> members = _gzipMembers(bytes);
  if (members.length < 2) throw FormatException('$apkPath is not an apk: it has fewer than two gzip streams.');
  final bool signed = _firstEntryName(members.first).startsWith('.SIGN.');
  final List<List<int>> rest = signed ? members.sublist(1) : members;
  final int epoch = _firstEntryMtime(rest.first);
  final List<int> signature = dvApkSign(rest.first, privateKeyPath: privateKeyPath);
  final BytesBuilder out = BytesBuilder()
    ..add(dvGzip(_tarStream(<_TarFile>[_TarFile('.SIGN.RSA.$keyName', signature)], epoch)));
  for (final List<int> member in rest) {
    out.add(member);
  }
  File(apkPath).writeAsBytesSync(out.toBytes());
}

/// The gzip members of [bytes]: a candidate start is a gzip magic, and counts
/// as a boundary only when the bytes before it decode as a whole stream.
List<List<int>> _gzipMembers(Uint8List bytes) {
  final List<int> starts = <int>[
    for (int i = 0; i + 2 < bytes.length; i++)
      if (bytes[i] == 0x1f && bytes[i + 1] == 0x8b && bytes[i + 2] == 8) i,
  ];
  final List<List<int>> members = <List<int>>[];
  int begin = 0;
  for (final int next in <int>[...starts.skip(1), bytes.length]) {
    final List<int> candidate = bytes.sublist(begin, next);
    if (!_isWholeGzipStream(candidate)) continue;
    members.add(candidate);
    begin = next;
  }
  return members;
}

/// Whether [candidate] is exactly one gzip stream. Decoding is not enough: dart:io's decoder
/// accepts a stream cut short and returns what it had read, so a gzip magic that happens to sit
/// inside compressed data made the part before it look like a whole member and the rest of the
/// data was dropped. A whole stream ends with the CRC-32 and the length of what it decoded to.
bool _isWholeGzipStream(List<int> candidate) {
  if (candidate.length < 18) return false;
  final List<int> decoded;
  try {
    decoded = GZipCodec().decode(candidate);
  } on Object {
    return false;
  }
  final int end = candidate.length;
  int little(int at) => candidate[at] | (candidate[at + 1] << 8) | (candidate[at + 2] << 16) | (candidate[at + 3] << 24);
  return little(end - 8) == _crc32(decoded) && little(end - 4) == (decoded.length & 0xffffffff);
}

final List<int> _crcTable = <int>[
  for (int n = 0; n < 256; n++)
    () {
      int c = n;
      for (int k = 0; k < 8; k++) {
        c = (c & 1) != 0 ? 0xedb88320 ^ (c >> 1) : c >> 1;
      }
      return c;
    }(),
];

int _crc32(List<int> data) {
  int c = 0xffffffff;
  for (final int byte in data) {
    c = _crcTable[(c ^ byte) & 0xff] ^ (c >> 8);
  }
  return c ^ 0xffffffff;
}

String _firstEntryName(List<int> member) {
  final List<int> tar = GZipCodec().decode(member);
  return latin1.decode(tar.sublist(0, 100)).split('\u0000').first;
}

int _firstEntryMtime(List<int> member) {
  final List<int> tar = GZipCodec().decode(member);
  return int.parse(latin1.decode(tar.sublist(136, 147)).trim(), radix: 8);
}

// -- tar ----------------------------------------------------------------------

/// [entries] with a directory entry added for every parent that has none, ahead
/// of its first child. apk refuses a file whose directory is not in the archive
/// ("no dirent in archive"), where dpkg and rpm would create it.
List<DVPackageEntry> _withParentDirectories(List<DVPackageEntry> entries) {
  final Set<String> seen = <String>{
    for (final DVPackageEntry entry in entries)
      if (entry.kind == DVEntryKind.directory) entry.path,
  };
  final List<DVPackageEntry> out = <DVPackageEntry>[];
  for (final DVPackageEntry entry in entries) {
    final List<String> parts = entry.path.split('/')..removeWhere((String part) => part.isEmpty);
    String path = '';
    for (final String part in parts.take(parts.length - 1)) {
      path = '$path/$part';
      if (seen.add(path)) out.add(DVPackageEntry.directory(path));
    }
    out.add(entry);
  }
  return out;
}

class _TarFile {
  _TarFile(this.name, this.content);
  final String name;
  final List<int> content;
}

/// A tar stream of whole files with no end-of-archive blocks, as the signature
/// and control members of an apk are.
List<int> _tarStream(List<_TarFile> files, int epoch) {
  final BytesBuilder out = BytesBuilder();
  for (final _TarFile file in files) {
    out.add(_header(name: file.name, size: file.content.length, mode: 420, type: '0', epoch: epoch));
    out.add(file.content);
    out.add(Uint8List((512 - file.content.length % 512) % 512));
  }
  return out.toBytes();
}

/// The data member's tar: paths without `./`, directories with a trailing `/`,
/// a pax record with the SHA-1 apk audits against on files and symlinks, and
/// the two end-of-archive blocks.
List<int> _dataTar(List<DVPackageEntry> entries, int epoch) {
  final BytesBuilder out = BytesBuilder();
  for (final DVPackageEntry entry in entries) {
    String name = entry.path.startsWith('/') ? entry.path.substring(1) : entry.path;
    if (entry.kind == DVEntryKind.directory) name = '$name/';
    final List<int> content = entry.kind == DVEntryKind.file ? entry.read() : const <int>[];
    final String link = entry.kind == DVEntryKind.symlink ? entry.linkTarget! : '';
    final Map<String, String> pax = <String, String>{};
    if (entry.kind == DVEntryKind.file) pax['APK-TOOLS.checksum.SHA1'] = dvApkSha1Hex(content);
    if (entry.kind == DVEntryKind.symlink) pax['APK-TOOLS.checksum.SHA1'] = dvApkSha1Hex(utf8.encode(link));
    final ({String name, String prefix})? split = _splitName(name);
    if (split == null) pax['path'] = name;
    if (utf8.encode(link).length > 100) pax['linkpath'] = link;
    if (pax.isNotEmpty) {
      final List<int> body = _paxBody(pax);
      out.add(_header(name: 'PaxHeaders/${_basename(name)}', size: body.length, mode: 420, type: 'x', epoch: epoch));
      out.add(body);
      out.add(Uint8List((512 - body.length % 512) % 512));
    }
    out.add(_header(
      name: split?.name ?? _clip(name, 100),
      prefix: split?.prefix ?? '',
      size: content.length,
      mode: entry.mode,
      type: switch (entry.kind) {
        DVEntryKind.file => '0',
        DVEntryKind.directory => '5',
        DVEntryKind.symlink => '2',
      },
      link: _clip(link, 100),
      epoch: epoch,
    ));
    out.add(content);
    out.add(Uint8List((512 - content.length % 512) % 512));
  }
  out.add(Uint8List(1024));
  return out.toBytes();
}

String _basename(String name) {
  final String trimmed = name.endsWith('/') ? name.substring(0, name.length - 1) : name;
  return _clip(trimmed.substring(trimmed.lastIndexOf('/') + 1), 80);
}

/// ustar's name and prefix fields for [name], or null when no split at a `/`
/// makes both fit (a pax `path` record carries it then).
({String name, String prefix})? _splitName(String name) {
  if (utf8.encode(name).length <= 100) return (name: name, prefix: '');
  final String body = name.endsWith('/') ? name.substring(0, name.length - 1) : name;
  final String tail = name.endsWith('/') ? '/' : '';
  for (int slash = body.indexOf('/'); slash != -1; slash = body.indexOf('/', slash + 1)) {
    final String prefix = body.substring(0, slash);
    final String rest = '${body.substring(slash + 1)}$tail';
    if (utf8.encode(prefix).length <= 155 && utf8.encode(rest).length <= 100) return (name: rest, prefix: prefix);
  }
  return null;
}

List<int> _paxBody(Map<String, String> fields) {
  final BytesBuilder body = BytesBuilder();
  for (final MapEntry<String, String> field in fields.entries) {
    final List<int> rest = utf8.encode(' ${field.key}=${field.value}\n');
    int total = rest.length + 1;
    while ('$total'.length + rest.length != total) {
      total = '$total'.length + rest.length;
    }
    body.add(utf8.encode('$total'));
    body.add(rest);
  }
  return body.toBytes();
}

String _clip(String text, int bytes) {
  final List<int> encoded = utf8.encode(text);
  return encoded.length <= bytes ? text : utf8.decode(encoded.sublist(0, bytes), allowMalformed: true);
}

List<int> _header({
  required String name,
  required int size,
  required int mode,
  required String type,
  required int epoch,
  String prefix = '',
  String link = '',
}) {
  final Uint8List block = Uint8List(512);
  void put(int offset, String text) {
    final List<int> bytes = utf8.encode(text);
    block.setRange(offset, offset + bytes.length, bytes);
  }

  String octal(int value, int width) => value.toRadixString(8).padLeft(width - 1, '0');
  put(0, name);
  put(100, octal(mode & 4095, 8));
  put(108, octal(0, 8));
  put(116, octal(0, 8));
  put(124, octal(size, 12));
  put(136, octal(epoch, 12));
  put(156, type);
  put(157, link);
  put(257, 'ustar');
  put(263, '00');
  put(265, 'root');
  put(297, 'root');
  put(345, prefix);
  put(148, '        ');
  final int sum = block.fold(0, (int total, int byte) => total + byte);
  put(148, '${sum.toRadixString(8).padLeft(6, '0')}\u0000 ');
  return block;
}

// -- digests ------------------------------------------------------------------

/// SHA-1 as hex. `dart:io` has no digests and the packaging library imports
/// nothing else; apk checksums files with SHA-1, so the format asks for it.
String dvApkSha1Hex(List<int> message) {
  int rotl(int x, int c) => ((x << c) | (x >> (32 - c))) & 0xffffffff;
  int h0 = 0x67452301, h1 = 0xefcdab89, h2 = 0x98badcfe, h3 = 0x10325476, h4 = 0xc3d2e1f0;
  final List<int> padded = _padded(message, bigEndianLength: true);
  final List<int> w = List<int>.filled(80, 0);
  for (int offset = 0; offset < padded.length; offset += 64) {
    for (int i = 0; i < 16; i++) {
      w[i] = (padded[offset + i * 4] << 24) |
          (padded[offset + i * 4 + 1] << 16) |
          (padded[offset + i * 4 + 2] << 8) |
          padded[offset + i * 4 + 3];
    }
    for (int i = 16; i < 80; i++) {
      w[i] = rotl(w[i - 3] ^ w[i - 8] ^ w[i - 14] ^ w[i - 16], 1);
    }
    int a = h0, b = h1, c = h2, d = h3, e = h4;
    for (int i = 0; i < 80; i++) {
      int f, k;
      if (i < 20) {
        f = (b & c) | (~b & 0xffffffff & d);
        k = 0x5a827999;
      } else if (i < 40) {
        f = b ^ c ^ d;
        k = 0x6ed9eba1;
      } else if (i < 60) {
        f = (b & c) | (b & d) | (c & d);
        k = 0x8f1bbcdc;
      } else {
        f = b ^ c ^ d;
        k = 0xca62c1d6;
      }
      final int temp = (rotl(a, 5) + f + e + k + w[i]) & 0xffffffff;
      e = d;
      d = c;
      c = rotl(b, 30);
      b = a;
      a = temp;
    }
    h0 = (h0 + a) & 0xffffffff;
    h1 = (h1 + b) & 0xffffffff;
    h2 = (h2 + c) & 0xffffffff;
    h3 = (h3 + d) & 0xffffffff;
    h4 = (h4 + e) & 0xffffffff;
  }
  return <int>[h0, h1, h2, h3, h4].map(_hex32).join();
}

/// SHA-256 as hex, for `datahash`.
String dvApkSha256Hex(List<int> message) {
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
  int rotr(int x, int c) => ((x >> c) | (x << (32 - c))) & 0xffffffff;
  final List<int> h = <int>[
    0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, 0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19,
  ];
  final List<int> padded = _padded(message, bigEndianLength: true);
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
  return h.map(_hex32).join();
}

String _hex32(int value) => value.toRadixString(16).padLeft(8, '0');

List<int> _padded(List<int> message, {required bool bigEndianLength}) {
  final int bits = message.length * 8;
  final List<int> padded = <int>[...message, 0x80];
  while (padded.length % 64 != 56) {
    padded.add(0);
  }
  for (int i = 7; i >= 0; i--) {
    padded.add((bits >> (8 * i)) & 0xff);
  }
  return padded;
}
