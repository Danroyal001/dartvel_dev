/// Writes an `.rpm` from a [DVPackageSpec], in Dart, with no `rpmbuild`.
///
/// `dartvel build linux --format rpm` has to work on any machine that can build
/// the application, and `rpmbuild` exists only where an RPM distribution put
/// it. The format is small enough to write directly: a 96-byte lead, a
/// signature header, the package header, and a gzip-compressed cpio archive of
/// the files. Both headers are tag tables (index entries followed by a data
/// store) in network byte order.
///
/// The package is written unsigned. `rpm --addsign` (or `rpmsign`) adds the
/// signature afterwards: it rewrites the signature header and keeps the main
/// header and the payload as they are, which is why the main header is the one
/// the digests in the signature header cover.
///
/// Imports only `dart:` libraries, so a script under `tool/ci/` can use it
/// with `dart tool/ci/<name>.dart` and no package resolution.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package_model.dart';

// ---------------------------------------------------------------------------
// Versions and requirements.
// ---------------------------------------------------------------------------

/// The rpm version and release for a project version.
///
/// A release keeps its version. A pre-release (`3.51.0-beta.1`) takes a tilde
/// (`3.51.0~beta.1`), which rpm (4.10 and later) sorts below `3.51.0`, so the
/// release replaces the beta on upgrade. [release] is the packaging revision.
({String version, String release}) dvRpmVersion(String projectVersion, int release) {
  final RegExpMatch? match = RegExp(
    r'^v?(\d+\.\d+\.\d+)(?:-([0-9A-Za-z][0-9A-Za-z.-]*))?$',
  ).firstMatch(projectVersion.trim());
  if (match == null) {
    throw FormatException(
      '"$projectVersion" is not a version of the form 3.50.4 or 3.51.0-beta.1.',
      projectVersion,
    );
  }
  if (release < 1) {
    throw FormatException('The package release is 1 or more, not $release.');
  }
  final String core = match.group(1)!;
  final String? pre = match.group(2);
  return (
    version: pre == null ? core : '$core~${pre.replaceAll('-', '.')}',
    release: '$release',
  );
}

/// `<name>-<version>-<release>.<arch>.rpm`, with rpm's own architecture names.
String dvRpmFileName(DVPackageSpec spec) {
  final ({String version, String release}) v = dvRpmVersion(spec.version, spec.release);
  return '${spec.name}-${v.version}-${v.release}.${spec.arch.rpm}.rpm';
}

/// The shared libraries a few well-known Debian packages provide, as the
/// sonames rpm resolves them by. Hand-declared `dartvel.package.depends` are
/// Debian names; anything outside this table has no safe guess.
const Map<String, String> _debianToSoname = <String, String>{
  'libc6': 'libc.so.6',
  'libgcc-s1': 'libgcc_s.so.1',
  'libstdc++6': 'libstdc++.so.6',
  'libgtk-3-0': 'libgtk-3.so.0',
  'libgtk-3-0t64': 'libgtk-3.so.0',
  'libglib2.0-0': 'libglib-2.0.so.0',
  'libglib2.0-0t64': 'libglib-2.0.so.0',
  'libx11-6': 'libX11.so.6',
  'libepoxy0': 'libepoxy.so.0',
  'libcairo2': 'libcairo.so.2',
  'libpango-1.0-0': 'libpango-1.0.so.0',
  'libgdk-pixbuf-2.0-0': 'libgdk_pixbuf-2.0.so.0',
  'libatk1.0-0': 'libatk-1.0.so.0',
  'libfontconfig1': 'libfontconfig.so.1',
  'libsqlite3-0': 'libsqlite3.so.0',
  'libssl3': 'libssl.so.3',
  'zlib1g': 'libz.so.1',
};

/// Debian packages that are the same name in rpm, for programs a package runs
/// (the self-extracting CLI calls `tar` and `gzip`).
const Set<String> _sameNameInRpm = <String>{
  'tar',
  'gzip',
  'coreutils',
  'git',
  'curl',
  'unzip',
  'xz-utils',
  'cmake',
  'clang',
  'ninja-build',
  'pkg-config',
};

/// What the package asks of the system, as rpm names it: the sonames the
/// binaries load, the glibc symbol version they use, and the dynamic loader's
/// GNU hash support. Sorted, without duplicates.
List<String> dvRpmRequires(DVPackageSpec spec) {
  final Set<String> names = <String>{
    for (final String soname in spec.needs.sonames) '$soname()(64bit)',
    if (spec.needs.glibcFloor != null) 'libc.so.6(GLIBC_${spec.needs.glibcFloor})(64bit)',
    'rtld(GNU_HASH)',
  };
  for (final String declared in spec.extraDepends) {
    final String name = declared.trim();
    if (!RegExp(r'^[a-z0-9][a-z0-9+.-]*$').hasMatch(name)) {
      throw FormatException(
        'The dependency "$declared" is not a bare Debian package name. A version '
        'constraint or an alternative cannot be turned into an rpm requirement; '
        'declare the shared library it provides as a soname requirement instead.',
        declared,
      );
    }
    if (_sameNameInRpm.contains(name)) {
      names.add(name);
      continue;
    }
    final String? soname = _debianToSoname[name];
    if (soname == null) {
      throw FormatException(
        'The Debian package "$name" has no known rpm equivalent. Declare the '
        'shared library it provides as a soname requirement instead, which every '
        'format can resolve.',
        declared,
      );
    }
    names.add('$soname()(64bit)');
  }
  return names.toList()..sort();
}

// ---------------------------------------------------------------------------
// Digests. rpm wants sha256 per file, and md5, sha1 and sha256 over the
// package; `dart:io` has none of them, and this library imports nothing else.
// ---------------------------------------------------------------------------

/// Lowercase hex of [bytes].
String dvHex(List<int> bytes) {
  final StringBuffer out = StringBuffer();
  for (final int b in bytes) {
    out.write(b.toRadixString(16).padLeft(2, '0'));
  }
  return out.toString();
}

/// The digest of [data] as lowercase hex. [algorithm] is `md5`, `sha1` or `sha256`.
String dvDigestHex(String algorithm, List<int> data) => dvHex(switch (algorithm) {
  'md5' => _md5(data),
  'sha1' => _sha1(data),
  'sha256' => _sha256(data),
  _ => throw ArgumentError.value(algorithm, 'algorithm', 'md5, sha1 or sha256'),
});

const int _mask32 = 0xffffffff;

int _rotl(int x, int n) => ((x << n) | (x >> (32 - n))) & _mask32;
int _rotr(int x, int n) => ((x >> n) | (x << (32 - n))) & _mask32;

/// [data] followed by the 0x80 byte, zeros and the bit length in 8 bytes, to a
/// multiple of 64 bytes.
Uint8List _padded(List<int> data, {required bool bigEndianLength}) {
  final int padding = (55 - data.length) % 64;
  final Uint8List out = Uint8List(data.length + 1 + padding + 8);
  out.setRange(0, data.length, data);
  out[data.length] = 0x80;
  final ByteData view = ByteData.sublistView(out);
  final int bits = data.length * 8;
  view.setUint64(out.length - 8, bits, bigEndianLength ? Endian.big : Endian.little);
  return out;
}

const List<int> _sha256K = <int>[
  0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
  0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
  0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
  0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
  0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
  0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
  0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
  0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
];

Uint8List _sha256(List<int> data) {
  final List<int> h = <int>[
    0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, 0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19,
  ];
  final Uint8List message = _padded(data, bigEndianLength: true);
  final ByteData view = ByteData.sublistView(message);
  final List<int> w = List<int>.filled(64, 0);
  for (int block = 0; block < message.length; block += 64) {
    for (int i = 0; i < 16; i++) {
      w[i] = view.getUint32(block + i * 4);
    }
    for (int i = 16; i < 64; i++) {
      final int s0 = _rotr(w[i - 15], 7) ^ _rotr(w[i - 15], 18) ^ (w[i - 15] >> 3);
      final int s1 = _rotr(w[i - 2], 17) ^ _rotr(w[i - 2], 19) ^ (w[i - 2] >> 10);
      w[i] = (w[i - 16] + s0 + w[i - 7] + s1) & _mask32;
    }
    int a = h[0], b = h[1], c = h[2], d = h[3], e = h[4], f = h[5], g = h[6], hh = h[7];
    for (int i = 0; i < 64; i++) {
      final int s1 = _rotr(e, 6) ^ _rotr(e, 11) ^ _rotr(e, 25);
      final int choose = (e & f) ^ ((~e & _mask32) & g);
      final int t1 = (hh + s1 + choose + _sha256K[i] + w[i]) & _mask32;
      final int s0 = _rotr(a, 2) ^ _rotr(a, 13) ^ _rotr(a, 22);
      final int majority = (a & b) ^ (a & c) ^ (b & c);
      final int t2 = (s0 + majority) & _mask32;
      hh = g;
      g = f;
      f = e;
      e = (d + t1) & _mask32;
      d = c;
      c = b;
      b = a;
      a = (t1 + t2) & _mask32;
    }
    h[0] = (h[0] + a) & _mask32;
    h[1] = (h[1] + b) & _mask32;
    h[2] = (h[2] + c) & _mask32;
    h[3] = (h[3] + d) & _mask32;
    h[4] = (h[4] + e) & _mask32;
    h[5] = (h[5] + f) & _mask32;
    h[6] = (h[6] + g) & _mask32;
    h[7] = (h[7] + hh) & _mask32;
  }
  final Uint8List out = Uint8List(32);
  final ByteData outView = ByteData.sublistView(out);
  for (int i = 0; i < 8; i++) {
    outView.setUint32(i * 4, h[i]);
  }
  return out;
}

Uint8List _sha1(List<int> data) {
  final List<int> h = <int>[0x67452301, 0xefcdab89, 0x98badcfe, 0x10325476, 0xc3d2e1f0];
  final Uint8List message = _padded(data, bigEndianLength: true);
  final ByteData view = ByteData.sublistView(message);
  final List<int> w = List<int>.filled(80, 0);
  for (int block = 0; block < message.length; block += 64) {
    for (int i = 0; i < 16; i++) {
      w[i] = view.getUint32(block + i * 4);
    }
    for (int i = 16; i < 80; i++) {
      w[i] = _rotl(w[i - 3] ^ w[i - 8] ^ w[i - 14] ^ w[i - 16], 1);
    }
    int a = h[0], b = h[1], c = h[2], d = h[3], e = h[4];
    for (int i = 0; i < 80; i++) {
      final int f;
      final int k;
      if (i < 20) {
        f = (b & c) | ((~b & _mask32) & d);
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
      final int temp = (_rotl(a, 5) + f + e + k + w[i]) & _mask32;
      e = d;
      d = c;
      c = _rotl(b, 30);
      b = a;
      a = temp;
    }
    h[0] = (h[0] + a) & _mask32;
    h[1] = (h[1] + b) & _mask32;
    h[2] = (h[2] + c) & _mask32;
    h[3] = (h[3] + d) & _mask32;
    h[4] = (h[4] + e) & _mask32;
  }
  final Uint8List out = Uint8List(20);
  final ByteData outView = ByteData.sublistView(out);
  for (int i = 0; i < 5; i++) {
    outView.setUint32(i * 4, h[i]);
  }
  return out;
}

const List<int> _md5Shifts = <int>[
  7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22,
  5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20,
  4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23,
  6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21,
];

final List<int> _md5K = <int>[
  for (int i = 0; i < 64; i++) (math.sin(i + 1.0).abs() * 4294967296.0).floor(),
];

Uint8List _md5(List<int> data) {
  int a0 = 0x67452301, b0 = 0xefcdab89, c0 = 0x98badcfe, d0 = 0x10325476;
  final Uint8List message = _padded(data, bigEndianLength: false);
  final ByteData view = ByteData.sublistView(message);
  final List<int> m = List<int>.filled(16, 0);
  for (int block = 0; block < message.length; block += 64) {
    for (int i = 0; i < 16; i++) {
      m[i] = view.getUint32(block + i * 4, Endian.little);
    }
    int a = a0, b = b0, c = c0, d = d0;
    for (int i = 0; i < 64; i++) {
      int f;
      int g;
      if (i < 16) {
        f = (b & c) | ((~b & _mask32) & d);
        g = i;
      } else if (i < 32) {
        f = (d & b) | ((~d & _mask32) & c);
        g = (5 * i + 1) % 16;
      } else if (i < 48) {
        f = b ^ c ^ d;
        g = (3 * i + 5) % 16;
      } else {
        f = c ^ (b | (~d & _mask32));
        g = (7 * i) % 16;
      }
      f = (f + a + _md5K[i] + m[g]) & _mask32;
      a = d;
      d = c;
      c = b;
      b = (b + _rotl(f, _md5Shifts[i])) & _mask32;
    }
    a0 = (a0 + a) & _mask32;
    b0 = (b0 + b) & _mask32;
    c0 = (c0 + c) & _mask32;
    d0 = (d0 + d) & _mask32;
  }
  final Uint8List out = Uint8List(16);
  final ByteData outView = ByteData.sublistView(out);
  outView.setUint32(0, a0, Endian.little);
  outView.setUint32(4, b0, Endian.little);
  outView.setUint32(8, c0, Endian.little);
  outView.setUint32(12, d0, Endian.little);
  return out;
}

// ---------------------------------------------------------------------------
// Headers.
// ---------------------------------------------------------------------------

const int _typeInt16 = 3;
const int _typeInt32 = 4;
const int _typeString = 6;
const int _typeBin = 7;
const int _typeStringArray = 8;
const int _typeI18nString = 9;

/// One tag and its encoded value.
class _Item {
  _Item(this.type, this.count, this.bytes);
  final int type;
  final int count;
  final Uint8List bytes;

  int get alignment => switch (type) {
    _typeInt16 => 2,
    _typeInt32 => 4,
    _ => 1,
  };
}

/// A header under construction: tags in any order, written in ascending order
/// behind a region tag whose trailer lets rpm check the whole table.
class _Header {
  final Map<int, _Item> _items = <int, _Item>{};

  void string(int tag, String value) =>
      _items[tag] = _Item(_typeString, 1, Uint8List.fromList(<int>[...utf8.encode(value), 0]));

  void i18n(int tag, String value) =>
      _items[tag] = _Item(_typeI18nString, 1, Uint8List.fromList(<int>[...utf8.encode(value), 0]));

  void strings(int tag, List<String> values) {
    final BytesBuilder bytes = BytesBuilder();
    for (final String value in values) {
      bytes
        ..add(utf8.encode(value))
        ..addByte(0);
    }
    _items[tag] = _Item(_typeStringArray, values.length, bytes.toBytes());
  }

  void int16s(int tag, List<int> values) {
    final ByteData data = ByteData(values.length * 2);
    for (int i = 0; i < values.length; i++) {
      data.setUint16(i * 2, values[i]);
    }
    _items[tag] = _Item(_typeInt16, values.length, data.buffer.asUint8List());
  }

  void int32s(int tag, List<int> values) {
    final ByteData data = ByteData(values.length * 4);
    for (int i = 0; i < values.length; i++) {
      data.setUint32(i * 4, values[i]);
    }
    _items[tag] = _Item(_typeInt32, values.length, data.buffer.asUint8List());
  }

  void bin(int tag, List<int> value) =>
      _items[tag] = _Item(_typeBin, value.length, Uint8List.fromList(value));

  /// The header as it is written: the 8-byte magic, the counts, the index and
  /// the data store, ending with the region trailer.
  Uint8List build(int regionTag) {
    final List<int> tags = _items.keys.toList()..sort();
    final BytesBuilder data = BytesBuilder();
    final List<int> offsets = <int>[];
    for (final int tag in tags) {
      final _Item item = _items[tag]!;
      while (data.length % item.alignment != 0) {
        data.addByte(0);
      }
      offsets.add(data.length);
      data.add(item.bytes);
    }
    final int regionOffset = data.length;
    final int entries = tags.length + 1;
    final ByteData trailer = ByteData(16)
      ..setUint32(0, regionTag)
      ..setUint32(4, _typeBin)
      ..setInt32(8, -entries * 16)
      ..setUint32(12, 16);
    data.add(trailer.buffer.asUint8List());

    final BytesBuilder out = BytesBuilder()
      ..add(const <int>[0x8e, 0xad, 0xe8, 0x01, 0, 0, 0, 0]);
    final ByteData counts = ByteData(8)
      ..setUint32(0, entries)
      ..setUint32(4, data.length);
    out.add(counts.buffer.asUint8List());
    void entry(int tag, int type, int offset, int count) {
      final ByteData index = ByteData(16)
        ..setUint32(0, tag)
        ..setUint32(4, type)
        ..setUint32(8, offset)
        ..setUint32(12, count);
      out.add(index.buffer.asUint8List());
    }

    entry(regionTag, _typeBin, regionOffset, 16);
    for (int i = 0; i < tags.length; i++) {
      final _Item item = _items[tags[i]]!;
      entry(tags[i], item.type, offsets[i], item.count);
    }
    out.add(data.toBytes());
    return out.toBytes();
  }
}

// Tags, by their numbers in rpm's tag table.
const int _tagI18nTable = 100;
const int _tagName = 1000;
const int _tagVersion = 1001;
const int _tagRelease = 1002;
const int _tagSummary = 1004;
const int _tagDescription = 1005;
const int _tagBuildTime = 1006;
const int _tagBuildHost = 1007;
const int _tagSize = 1009;
const int _tagLicense = 1014;
const int _tagPackager = 1015;
const int _tagGroup = 1016;
const int _tagUrl = 1020;
const int _tagOs = 1021;
const int _tagArch = 1022;
const int _tagFileSizes = 1028;
const int _tagFileModes = 1030;
const int _tagFileRdevs = 1033;
const int _tagFileMtimes = 1034;
const int _tagFileDigests = 1035;
const int _tagFileLinkTos = 1036;
const int _tagFileFlags = 1037;
const int _tagFileUserName = 1039;
const int _tagFileGroupName = 1040;
const int _tagSourceRpm = 1044;
const int _tagFileVerifyFlags = 1045;
const int _tagProvideName = 1047;
const int _tagRequireFlags = 1048;
const int _tagRequireName = 1049;
const int _tagRequireVersion = 1050;
const int _tagRpmVersion = 1064;
const int _tagFileDevices = 1095;
const int _tagFileInodes = 1096;
const int _tagFileLangs = 1097;
const int _tagProvideFlags = 1112;
const int _tagProvideVersion = 1113;
const int _tagDirIndexes = 1116;
const int _tagBaseNames = 1117;
const int _tagDirNames = 1118;
const int _tagPayloadFormat = 1124;
const int _tagPayloadCompressor = 1125;
const int _tagPayloadFlags = 1126;
const int _tagFileDigestAlgo = 5011;
const int _tagPayloadDigest = 5092;
const int _tagPayloadDigestAlgo = 5093;
const int _tagEncoding = 5062;

const int _sigSha1 = 269;
const int _sigSha256 = 273;
const int _sigSize = 1000;
const int _sigMd5 = 1004;
const int _sigPayloadSize = 1007;

const int _regionImmutable = 63;
const int _regionSignatures = 62;

/// RPMSENSE_EQUAL, and an rpmlib capability that is less than or equal.
const int _senseEqual = 0x08;
const int _senseRpmlibLessEqual = 0x0100000a;

const int _digestAlgoSha256 = 8;

const String _rpmVersion = '4.18.0';

// ---------------------------------------------------------------------------
// The files.
// ---------------------------------------------------------------------------

/// What one entry is, once checked and given its place in the file list.
class _File {
  _File(this.entry, this.dirname, this.basename, this.mode, this.size, this.digest, this.content);
  final DVPackageEntry entry;
  final String dirname;
  final String basename;
  final int mode;
  final int size;
  final String digest;
  final List<int> content;
}

const int _typeDirectory = 0x4000;
const int _typeRegular = 0x8000;
const int _typeSymlink = 0xA000;

/// Directories the distribution's own packages own (Fedora's and SUSE's
/// `filesystem`), with the modes they give them: /usr/bin is 0555 there, so a
/// package that lists it at 0755 conflicts with `filesystem` and cannot be
/// installed (found installing the first real package). A package owns the
/// directories that are its own (`/usr/lib/<name>`, `/usr/share/doc/<name>`),
/// never these. Files below them still install; rpm creates a missing parent
/// without owning it.
bool dvRpmSystemDirectory(String path) {
  const Set<String> exact = <String>{
    '/usr', '/usr/bin', '/usr/sbin', '/usr/lib', '/usr/lib64', '/usr/libexec', '/usr/include',
    '/usr/share', '/usr/share/doc', '/usr/share/applications', '/usr/share/icons',
    '/usr/share/icons/hicolor', '/usr/share/mime', '/usr/share/mime/packages', '/usr/share/metainfo',
    '/usr/share/man', '/usr/share/licenses', '/usr/share/pixmaps', '/usr/share/bash-completion',
    '/usr/share/bash-completion/completions', '/usr/share/zsh', '/usr/share/zsh/site-functions',
    '/usr/local', '/opt', '/etc', '/var', '/var/lib', '/var/log', '/var/cache', '/lib', '/bin', '/sbin',
  };
  if (exact.contains(path)) return true;
  // hicolor's size and category directories (256x256, 256x256/apps, scalable/apps)
  // and the man sections.
  return RegExp(r'^/usr/share/icons/hicolor/[^/]+(/[^/]+)?$').hasMatch(path) ||
      RegExp(r'^/usr/share/man/man[0-9]$').hasMatch(path);
}

List<_File> _files(DVPackageSpec spec) {
  final List<DVPackageEntry> sorted = <DVPackageEntry>[
    for (final DVPackageEntry entry in spec.entries)
      if (!(entry.kind == DVEntryKind.directory && dvRpmSystemDirectory(entry.path))) entry,
  ]
    ..sort((DVPackageEntry a, DVPackageEntry b) => a.path.compareTo(b.path));
  final List<_File> files = <_File>[];
  String? previous;
  for (final DVPackageEntry entry in sorted) {
    final String path = entry.path;
    if (!path.startsWith('/') ||
        path.length < 2 ||
        path.endsWith('/') ||
        path.contains('//') ||
        path.split('/').contains('..') ||
        path.split('/').contains('.')) {
      throw FormatException(
        'A package path is absolute, without a trailing slash, "." or "..": "$path".',
        path,
      );
    }
    if (path == previous) {
      throw FormatException('The package lists "$path" twice.', path);
    }
    previous = path;
    final int slash = path.lastIndexOf('/');
    final String dirname = path.substring(0, slash + 1);
    final String basename = path.substring(slash + 1);
    switch (entry.kind) {
      case DVEntryKind.file:
        final List<int> content = entry.read();
        if (content.length > 0x7fffffff) {
          throw FormatException('"$path" is over 2 GB, which this writer does not carry.', path);
        }
        files.add(_File(entry, dirname, basename, _typeRegular | (entry.mode & 0xfff), content.length,
            dvDigestHex('sha256', content), content));
      case DVEntryKind.directory:
        files.add(_File(entry, dirname, basename, _typeDirectory | (entry.mode & 0xfff), 0, '', const <int>[]));
      case DVEntryKind.symlink:
        final List<int> target = utf8.encode(entry.linkTarget!);
        files.add(_File(entry, dirname, basename, _typeSymlink | 0x1ff, target.length, '', target));
    }
  }
  return files;
}

/// The cpio "newc" archive rpm uses for its payload: each file's index in the
/// file list stands in the inode field, which is how rpm matches an archive
/// member to the header's file list.
Uint8List _cpio(List<_File> files, int mtime) {
  final BytesBuilder out = BytesBuilder();
  void member(String name, int index, int mode, int nlink, List<int> content) {
    final List<int> nameBytes = <int>[...ascii.encode(name), 0];
    String hex(int value) => value.toRadixString(16).padLeft(8, '0');
    out
      ..add(ascii.encode('070701'))
      ..add(ascii.encode(<String>[
        hex(index), // inode: the file's position in the list
        hex(mode),
        hex(0), // uid
        hex(0), // gid
        hex(nlink),
        hex(mtime),
        hex(content.length),
        hex(0), // device major
        hex(0), // device minor
        hex(0), // rdev major
        hex(0), // rdev minor
        hex(nameBytes.length),
        hex(0), // checksum, unused in newc
      ].join()))
      ..add(nameBytes);
    while (out.length % 4 != 0) {
      out.addByte(0);
    }
    out.add(content);
    while (out.length % 4 != 0) {
      out.addByte(0);
    }
  }

  for (int i = 0; i < files.length; i++) {
    final _File file = files[i];
    member('.${file.entry.path}', i, file.mode, file.entry.kind == DVEntryKind.directory ? 2 : 1, file.content);
  }
  member('TRAILER!!!', 0, 0, 1, const <int>[]);
  return out.toBytes();
}

// ---------------------------------------------------------------------------
// The package.
// ---------------------------------------------------------------------------

Uint8List _lead(DVPackageSpec spec, String nameVersionRelease) {
  final ByteData lead = ByteData(96)
    ..setUint32(0, 0xedabeedb)
    ..setUint8(4, 3)
    ..setUint8(5, 0)
    ..setUint16(6, 0) // binary package
    ..setUint16(8, spec.arch == DVLinuxArch.arm64 ? 19 : 1)
    ..setUint16(76, 1) // linux
    ..setUint16(78, 5); // the signature is a header
  final List<int> name = ascii.encode(nameVersionRelease.length > 65
      ? nameVersionRelease.substring(0, 65)
      : nameVersionRelease);
  for (int i = 0; i < name.length; i++) {
    lead.setUint8(10 + i, name[i]);
  }
  return lead.buffer.asUint8List();
}

String _group(String section) => switch (section) {
  'devel' => 'Development/Tools',
  _ => section,
};

/// The unsigned package as bytes.
Uint8List dvBuildRpm(DVPackageSpec spec) {
  final ({String version, String release}) v = dvRpmVersion(spec.version, spec.release);
  if (!RegExp(r'^[a-z0-9][a-z0-9+._-]*$').hasMatch(spec.name)) {
    throw FormatException('"${spec.name}" is not a package name rpm accepts.', spec.name);
  }
  final int epoch = spec.sourceDateEpoch ?? DateTime.now().millisecondsSinceEpoch ~/ 1000;
  final List<_File> files = _files(spec);
  final String versionRelease = '${v.version}-${v.release}';

  final Uint8List cpio = _cpio(files, epoch);
  final Uint8List payload = Uint8List.fromList(GZipCodec(level: 9).encode(cpio));

  // The package header.
  final _Header header = _Header()
    ..strings(_tagPayloadDigest, <String>[dvDigestHex('sha256', payload)])
    ..int32s(_tagPayloadDigestAlgo, <int>[_digestAlgoSha256])
    ..strings(_tagI18nTable, <String>['C'])
    ..string(_tagName, spec.name)
    ..string(_tagVersion, v.version)
    ..string(_tagRelease, v.release)
    ..i18n(_tagSummary, spec.summary.replaceAll(RegExp(r'\s*[\r\n]+\s*'), ' ').trim())
    ..i18n(_tagDescription, spec.description.trim())
    ..int32s(_tagBuildTime, <int>[epoch])
    ..string(_tagBuildHost, 'dartvel')
    ..int32s(_tagSize, <int>[files.fold<int>(0, (int total, _File f) => total + f.size)])
    ..i18n(_tagGroup, _group(spec.section))
    ..string(_tagOs, 'linux')
    ..string(_tagArch, spec.arch.rpm)
    ..string(_tagSourceRpm, '(none)')
    ..string(_tagRpmVersion, _rpmVersion)
    ..string(_tagEncoding, 'utf-8')
    ..string(_tagPayloadFormat, 'cpio')
    ..string(_tagPayloadCompressor, 'gzip')
    ..string(_tagPayloadFlags, '9');
  if (spec.license != null) header.string(_tagLicense, spec.license!);
  header.string(_tagPackager, spec.maintainer);
  if (spec.homepage != null) header.string(_tagUrl, spec.homepage!);

  if (files.isNotEmpty) {
    final List<String> dirnames = <String>[];
    final Map<String, int> dirIndex = <String, int>{};
    for (final _File f in files) {
      dirIndex.putIfAbsent(f.dirname, () {
        dirnames.add(f.dirname);
        return dirnames.length - 1;
      });
    }
    header
      ..int32s(_tagFileSizes, <int>[for (final _File f in files) f.size])
      ..int16s(_tagFileModes, <int>[for (final _File f in files) f.mode])
      ..int16s(_tagFileRdevs, List<int>.filled(files.length, 0))
      ..int32s(_tagFileMtimes, List<int>.filled(files.length, epoch))
      ..strings(_tagFileDigests, <String>[for (final _File f in files) f.digest])
      ..strings(_tagFileLinkTos, <String>[
        for (final _File f in files) f.entry.kind == DVEntryKind.symlink ? f.entry.linkTarget! : '',
      ])
      ..int32s(_tagFileFlags, List<int>.filled(files.length, 0))
      ..strings(_tagFileUserName, List<String>.filled(files.length, 'root'))
      ..strings(_tagFileGroupName, List<String>.filled(files.length, 'root'))
      ..int32s(_tagFileVerifyFlags, List<int>.filled(files.length, 0xffffffff))
      ..int32s(_tagFileDevices, List<int>.filled(files.length, 1))
      ..int32s(_tagFileInodes, <int>[for (int i = 0; i < files.length; i++) i + 1])
      ..strings(_tagFileLangs, List<String>.filled(files.length, ''))
      ..int32s(_tagDirIndexes, <int>[for (final _File f in files) dirIndex[f.dirname]!])
      ..strings(_tagBaseNames, <String>[for (final _File f in files) f.basename])
      ..strings(_tagDirNames, dirnames)
      ..int32s(_tagFileDigestAlgo, <int>[_digestAlgoSha256]);
  }

  // What it provides: itself, by name and by name with architecture.
  final String archCapability = spec.arch == DVLinuxArch.arm64 ? 'aarch-64' : 'x86-64';
  header
    ..strings(_tagProvideName, <String>[spec.name, '${spec.name}($archCapability)'])
    ..int32s(_tagProvideFlags, <int>[_senseEqual, _senseEqual])
    ..strings(_tagProvideVersion, <String>[versionRelease, versionRelease]);

  // What it needs, by name so a binary search over the set finds each.
  final List<({String name, String version, int flags})> requires = <({String name, String version, int flags})>[
    for (final String name in dvRpmRequires(spec)) (name: name, version: '', flags: 0),
    (name: 'rpmlib(CompressedFileNames)', version: '3.0.4-1', flags: _senseRpmlibLessEqual),
    (name: 'rpmlib(FileDigests)', version: '4.6.0-1', flags: _senseRpmlibLessEqual),
    (name: 'rpmlib(PayloadFilesHavePrefix)', version: '4.0-1', flags: _senseRpmlibLessEqual),
  ]..sort((a, b) => a.name.compareTo(b.name));
  header
    ..int32s(_tagRequireFlags, <int>[for (final r in requires) r.flags])
    ..strings(_tagRequireName, <String>[for (final r in requires) r.name])
    ..strings(_tagRequireVersion, <String>[for (final r in requires) r.version]);

  final Uint8List headerBytes = header.build(_regionImmutable);

  // The signature header: sizes and digests of what follows it.
  final int bodySize = headerBytes.length + payload.length;
  if (bodySize > 0x7fffffff || cpio.length > 0x7fffffff) {
    throw const FormatException('The package is over 2 GB, which this writer does not carry.');
  }
  final _Header signature = _Header()
    ..string(_sigSha1, dvDigestHex('sha1', headerBytes))
    ..string(_sigSha256, dvDigestHex('sha256', headerBytes))
    ..int32s(_sigSize, <int>[bodySize])
    ..bin(_sigMd5, _md5(<int>[...headerBytes, ...payload]))
    ..int32s(_sigPayloadSize, <int>[cpio.length]);
  final Uint8List signatureBytes = signature.build(_regionSignatures);

  final BytesBuilder out = BytesBuilder()
    ..add(_lead(spec, '${spec.name}-$versionRelease'))
    ..add(signatureBytes);
  while (out.length % 8 != 0) {
    out.addByte(0);
  }
  out
    ..add(headerBytes)
    ..add(payload);
  return out.toBytes();
}

/// Writes the unsigned package into [outputDirectory] (created if needed) and
/// returns its path, `<outputDirectory>/<name>-<version>-<release>.<arch>.rpm`.
String dvWriteRpm(DVPackageSpec spec, String outputDirectory) {
  final Uint8List bytes = dvBuildRpm(spec);
  final Directory directory = Directory(outputDirectory)..createSync(recursive: true);
  final File file = File('${directory.path}/${dvRpmFileName(spec)}');
  file.writeAsBytesSync(bytes);
  return file.path;
}
