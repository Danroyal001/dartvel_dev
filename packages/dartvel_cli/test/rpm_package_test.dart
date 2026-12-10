// The pure-Dart .rpm writer (lib/src/packaging/rpm_package.dart).
//
// A wrong value here does not throw. A header whose digest is off is refused by
// `rpm -K`, a payload in a different order from the file list fails halfway
// through `dnf install`, and a version that sorts below the last one means
// `dnf upgrade` never offers the release. So the package is read back by a
// reader written from the RPM file format (lead, two headers, a cpio payload),
// and the last group hands the same files to a real `rpm` and `dnf` in Fedora
// and Amazon Linux containers.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dartvel_cli/src/packaging/package_model.dart';
import 'package:dartvel_cli/src/packaging/rpm_package.dart';
import 'package:test/test.dart';

const int _epoch = 1765411200; // 2025-12-11 00:00:00 UTC, any fixed instant

// ---------------------------------------------------------------------------
// A reader for what the writer produces.
// ---------------------------------------------------------------------------

class _Tag {
  _Tag(this.type, this.count, this.value);
  final int type;
  final int count;
  final Object value;
}

class _Header {
  _Header(this.tags, this.raw, this.nindex, this.dataLength, this.regionTag, this.trailerOffset);
  final Map<int, _Tag> tags;

  /// Magic, intro, index and data, exactly as written.
  final Uint8List raw;
  final int nindex;
  final int dataLength;
  final int regionTag;
  final int trailerOffset;

  Object? operator [](int tag) => tags[tag]?.value;
  String string(int tag) => tags[tag]!.value as String;
  List<int> ints(int tag) => (tags[tag]?.value as List<int>?) ?? <int>[];
  List<String> strings(int tag) => (tags[tag]?.value as List<String>?) ?? <String>[];
}

class _CpioEntry {
  _CpioEntry(this.path, this.inode, this.mode, this.nlink, this.mtime, this.data);
  final String path;
  final int inode;
  final int mode;
  final int nlink;
  final int mtime;
  final List<int> data;
}

class _Rpm {
  _Rpm(this.lead, this.signature, this.header, this.payload, this.headerStart, this.payloadStart);
  final Uint8List lead;
  final _Header signature;
  final _Header header;
  final Uint8List payload;
  final int headerStart;
  final int payloadStart;
}

int _u32(Uint8List b, int at) => ByteData.sublistView(b).getUint32(at);
int _i32(Uint8List b, int at) => ByteData.sublistView(b).getInt32(at);
int _u16(Uint8List b, int at) => ByteData.sublistView(b).getUint16(at);

_Header _readHeader(Uint8List all, int start) {
  expect(all.sublist(start, start + 8), <int>[0x8e, 0xad, 0xe8, 0x01, 0, 0, 0, 0], reason: 'header magic at $start');
  final int nindex = _u32(all, start + 8);
  final int dataLength = _u32(all, start + 12);
  final int indexAt = start + 16;
  final int dataAt = indexAt + nindex * 16;
  final Map<int, _Tag> tags = <int, _Tag>{};
  int regionTag = 0;
  int trailerOffset = 0;
  int previousTag = -1;
  for (int i = 0; i < nindex; i++) {
    final int at = indexAt + i * 16;
    final int tag = _u32(all, at);
    final int type = _u32(all, at + 4);
    final int offset = _u32(all, at + 8);
    final int count = _u32(all, at + 12);
    if (i == 0 && (tag == 62 || tag == 63)) {
      regionTag = tag;
      expect(type, 7);
      expect(count, 16);
      final int trailerAt = dataAt + offset;
      expect(trailerAt + 16, dataAt + dataLength, reason: 'the trailer is the last 16 bytes of the data');
      expect(_u32(all, trailerAt), tag);
      expect(_u32(all, trailerAt + 4), 7);
      expect(_u32(all, trailerAt + 12), 16);
      trailerOffset = _i32(all, trailerAt + 8);
    } else {
      expect(tag, greaterThan(previousTag), reason: 'index entries ascend by tag');
      previousTag = tag;
    }
    final int valueAt = dataAt + offset;
    Object value;
    switch (type) {
      case 3:
        expect(offset % 2, 0, reason: 'int16 alignment for tag $tag');
        value = <int>[for (int k = 0; k < count; k++) _u16(all, valueAt + 2 * k)];
      case 4:
        expect(offset % 4, 0, reason: 'int32 alignment for tag $tag');
        value = <int>[for (int k = 0; k < count; k++) _u32(all, valueAt + 4 * k)];
      case 5:
        expect(offset % 8, 0, reason: 'int64 alignment for tag $tag');
        value = <int>[for (int k = 0; k < count; k++) ByteData.sublistView(all).getUint64(valueAt + 8 * k)];
      case 6:
      case 9:
        final int end = all.indexOf(0, valueAt);
        value = utf8.decode(all.sublist(valueAt, end));
      case 7:
        value = Uint8List.fromList(all.sublist(valueAt, valueAt + count));
      case 8:
        final List<String> items = <String>[];
        int cursor = valueAt;
        for (int k = 0; k < count; k++) {
          final int end = all.indexOf(0, cursor);
          items.add(utf8.decode(all.sublist(cursor, end)));
          cursor = end + 1;
        }
        value = items;
      default:
        fail('unexpected type $type for tag $tag');
    }
    tags[tag] = _Tag(type, count, value);
  }
  return _Header(tags, Uint8List.fromList(all.sublist(start, dataAt + dataLength)), nindex, dataLength, regionTag, trailerOffset);
}

_Rpm _readRpm(Uint8List bytes) {
  final Uint8List lead = Uint8List.fromList(bytes.sublist(0, 96));
  final _Header signature = _readHeader(bytes, 96);
  final int afterSignature = 96 + signature.raw.length;
  final int headerStart = (afterSignature + 7) & ~7;
  for (int i = afterSignature; i < headerStart; i++) {
    expect(bytes[i], 0, reason: 'signature padding is zero');
  }
  final _Header header = _readHeader(bytes, headerStart);
  final int payloadStart = headerStart + header.raw.length;
  return _Rpm(lead, signature, header, Uint8List.fromList(bytes.sublist(payloadStart)), headerStart, payloadStart);
}

List<_CpioEntry> _readCpio(List<int> gzipped) {
  final Uint8List cpio = Uint8List.fromList(gzip.decode(gzipped));
  final List<_CpioEntry> entries = <_CpioEntry>[];
  int at = 0;
  int field(int index) => int.parse(ascii.decode(cpio.sublist(at + 6 + index * 8, at + 14 + index * 8)), radix: 16);
  while (true) {
    expect(ascii.decode(cpio.sublist(at, at + 6)), '070701', reason: 'newc magic at $at');
    final int inode = field(0);
    final int mode = field(1);
    final int nlink = field(4);
    final int mtime = field(5);
    final int size = field(6);
    final int nameSize = field(11);
    final String name = ascii.decode(cpio.sublist(at + 110, at + 110 + nameSize - 1));
    int dataAt = at + 110 + nameSize;
    dataAt = (dataAt + 3) & ~3;
    if (name == 'TRAILER!!!') {
      expect(dataAt, cpio.length, reason: 'nothing after the trailer');
      break;
    }
    entries.add(_CpioEntry(name, inode, mode, nlink, mtime, cpio.sublist(dataAt, dataAt + size)));
    at = (dataAt + size + 3) & ~3;
  }
  return entries;
}

// ---------------------------------------------------------------------------
// Fixtures.
// ---------------------------------------------------------------------------

DVPackageSpec _hello({
  List<String> extraDepends = const <String>[],
  DVElfNeeds needs = const DVElfNeeds(sonames: <String>['libgcc_s.so.1'], glibcFloor: '2.34'),
  String version = '1.2.3',
  int release = 1,
  DVLinuxArch arch = DVLinuxArch.x64,
}) {
  return DVPackageSpec(
    name: 'hello-dv',
    version: version,
    release: release,
    arch: arch,
    maintainer: 'Dartvel Packager <packager@example.com>',
    summary: 'Prints a greeting',
    description: 'First paragraph of the long description.\n\nSecond paragraph, after a blank line.',
    homepage: 'https://dartvel.dev',
    license: 'FSL-1.1-MIT',
    needs: needs,
    extraDepends: extraDepends,
    sourceDateEpoch: _epoch,
    entries: <DVPackageEntry>[
      const DVPackageEntry.directory('/usr/lib/hello-dv'),
      DVPackageEntry.generated('/usr/lib/hello-dv/hello-dv', utf8.encode(_scriptFor(version)), mode: 493),
      const DVPackageEntry.symlink('/usr/bin/hello-dv', '../lib/hello-dv/hello-dv'),
      DVPackageEntry.generated('/usr/share/doc/hello-dv/copyright', utf8.encode('Copyright 2026 Example\nLicense: FSL-1.1-MIT\n')),
    ],
  );
}

String _scriptFor(String version) => '#!/bin/sh\necho "hello from dartvel $version"\n';

final String _script = _scriptFor('1.2.3');

Directory _scratch(String label) => Directory.systemTemp.createTempSync('rpm_package_test_$label');

void main() {
  group('digests', () {
    test('md5, sha1 and sha256 agree with the published vectors', () {
      expect(dvDigestHex('md5', ascii.encode('abc')), '900150983cd24fb0d6963f7d28e17f72');
      expect(dvDigestHex('sha1', ascii.encode('abc')), 'a9993e364706816aba3e25717850c26c9cd0d89d');
      expect(
        dvDigestHex('sha256', ascii.encode('abc')),
        'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
      );
    });

    test('they hold across the block boundary and for the empty input', () {
      expect(dvDigestHex('sha256', <int>[]), 'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855');
      expect(dvDigestHex('md5', <int>[]), 'd41d8cd98f00b204e9800998ecf8427e');
      expect(
        dvDigestHex('sha256', ascii.encode('abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq')),
        '248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1',
      );
      expect(
        dvDigestHex('sha1', ascii.encode('abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq')),
        '84983e441c3bd26ebaae4aa1f95129e5e54670f1',
      );
      expect(dvDigestHex('md5', List<int>.filled(1000, 0x61)), 'cabe45dcc9ae5b66ba86600cca6b8ba8');
      expect(dvDigestHex('sha256', List<int>.filled(1000, 0x61)), '41edece42d63e8d9bf515a9ba6932e1c20cbc9f5a5d134645adb5db1b9737ea3');
    });
  });

  group('dvRpmVersion', () {
    test('a release keeps its version and takes the revision as the release', () {
      expect(dvRpmVersion('3.50.4', 1), (version: '3.50.4', release: '1'));
      expect(dvRpmVersion('3.50.4', 2), (version: '3.50.4', release: '2'));
    });

    test('a pre-release sorts below its release, so it takes a tilde', () {
      expect(dvRpmVersion('3.51.0-beta.1', 1), (version: '3.51.0~beta.1', release: '1'));
    });

    test('a version that is not a version is refused', () {
      expect(() => dvRpmVersion('latest', 1), throwsFormatException);
      expect(() => dvRpmVersion('3.50', 1), throwsFormatException);
    });

    test('a version with characters rpm forbids is refused rather than written', () {
      expect(() => dvRpmVersion('3.50.4-1_x', 1), throwsFormatException);
    });
  });

  group('dvRpmFileName', () {
    test('is name-version-release.arch.rpm with rpm architecture names', () {
      expect(dvRpmFileName(_hello()), 'hello-dv-1.2.3-1.x86_64.rpm');
      expect(dvRpmFileName(_hello(arch: DVLinuxArch.arm64, release: 3)), 'hello-dv-1.2.3-3.aarch64.rpm');
    });
  });

  group('dvRpmRequires', () {
    test('asks for the sonames and the glibc floor the binaries use, and the loader', () {
      final List<String> requires = dvRpmRequires(_hello());
      expect(requires, contains('libgcc_s.so.1()(64bit)'));
      expect(requires, contains('libc.so.6(GLIBC_2.34)(64bit)'));
      expect(requires, contains('rtld(GNU_HASH)'));
    });

    test('no glibc floor means no glibc requirement', () {
      final List<String> requires = dvRpmRequires(
        _hello(needs: const DVElfNeeds(sonames: <String>[], glibcFloor: null)),
      );
      expect(requires.where((String r) => r.startsWith('libc.so.6')), isEmpty);
    });

    test('hand-declared Debian names map to the sonames they provide', () {
      final List<String> requires = dvRpmRequires(
        _hello(extraDepends: <String>['libgtk-3-0', 'libstdc++6']),
      );
      expect(requires, contains('libgtk-3.so.0()(64bit)'));
      expect(requires, contains('libstdc++.so.6()(64bit)'));
    });

    test('programs a package runs keep their name', () {
      final List<String> requires = dvRpmRequires(_hello(extraDepends: <String>['tar', 'gzip']));
      expect(requires, containsAll(<String>['tar', 'gzip']));
    });

    test('an unknown Debian name is refused, naming it and the way out', () {
      expect(
        () => dvRpmRequires(_hello(extraDepends: <String>['libfoo-bar9'])),
        throwsA(
          isA<FormatException>().having(
            (FormatException e) => e.message,
            'message',
            allOf(contains('libfoo-bar9'), contains('soname')),
          ),
        ),
      );
    });

    test('a Debian version constraint is refused, not silently dropped', () {
      expect(
        () => dvRpmRequires(_hello(extraDepends: <String>['libgtk-3-0 (>= 3.24)'])),
        throwsFormatException,
      );
    });
  });

  group('directories the system already owns', () {
    // Fedora's filesystem package owns /usr/bin as 0555; a package that also
    // owns it at 0755 cannot be installed ("file /usr/bin conflicts with
    // package filesystem"), found installing the first real package.
    test('are not in the file list, and a directory of the package\'s own is', () {
      final DVPackageSpec base = _hello();
      final DVPackageSpec spec = DVPackageSpec(
        name: base.name,
        version: base.version,
        arch: base.arch,
        maintainer: base.maintainer,
        summary: base.summary,
        description: base.description,
        sourceDateEpoch: _epoch,
        entries: <DVPackageEntry>[
          const DVPackageEntry.directory('/usr'),
          const DVPackageEntry.directory('/usr/bin'),
          const DVPackageEntry.directory('/usr/lib'),
          const DVPackageEntry.directory('/usr/share'),
          const DVPackageEntry.directory('/usr/share/doc'),
          const DVPackageEntry.directory('/usr/share/applications'),
          const DVPackageEntry.directory('/usr/share/icons/hicolor/256x256/apps'),
          const DVPackageEntry.directory('/usr/share/doc/hello-dv'),
          ...base.entries,
        ],
      );
      final Directory dir = _scratch('owned');
      addTearDown(() => dir.deleteSync(recursive: true));
      final _Header h = _readRpm(File(dvWriteRpm(spec, dir.path)).readAsBytesSync()).header;
      final List<String> dirs = h.strings(1118);
      final List<String> bases = h.strings(1117);
      final List<int> dirIndex = h.ints(1116);
      final Set<String> paths = <String>{for (int i = 0; i < bases.length; i++) '${dirs[dirIndex[i]]}${bases[i]}'};
      for (final String system in <String>['/usr', '/usr/bin', '/usr/lib', '/usr/share', '/usr/share/doc', '/usr/share/applications', '/usr/share/icons/hicolor/256x256/apps']) {
        expect(paths, isNot(contains(system)), reason: '$system belongs to the filesystem package');
      }
      expect(paths, containsAll(<String>['/usr/lib/hello-dv', '/usr/share/doc/hello-dv', '/usr/bin/hello-dv']));
    });
  });

  group('the written package', () {
    late Directory out;
    late String path;
    late _Rpm rpm;
    late Uint8List bytes;

    setUpAll(() {
      out = _scratch('read');
      path = dvWriteRpm(_hello(), out.path);
      bytes = File(path).readAsBytesSync();
      rpm = _readRpm(bytes);
    });
    tearDownAll(() => out.deleteSync(recursive: true));

    test('lands in the output directory under the rpm file name', () {
      expect(path, '${out.path}/hello-dv-1.2.3-1.x86_64.rpm');
    });

    test('the lead says binary package, x86_64, linux, and names it', () {
      expect(<int>[...rpm.lead.sublist(0, 4)], <int>[0xed, 0xab, 0xee, 0xdb]);
      expect(rpm.lead[4], 3);
      expect(rpm.lead[5], 0);
      expect(_u16(rpm.lead, 6), 0, reason: 'binary, not source');
      expect(_u16(rpm.lead, 8), 1, reason: 'x86_64');
      expect(ascii.decode(rpm.lead.sublist(10, 10 + 'hello-dv-1.2.3-1'.length)), 'hello-dv-1.2.3-1');
      expect(rpm.lead[10 + 'hello-dv-1.2.3-1'.length], 0);
      expect(_u16(rpm.lead, 76), 1, reason: 'linux');
      expect(_u16(rpm.lead, 78), 5, reason: 'header-style signature');
    });

    test('the lead of an aarch64 package says aarch64', () {
      final Directory arm = _scratch('arm');
      addTearDown(() => arm.deleteSync(recursive: true));
      final _Rpm armRpm = _readRpm(File(dvWriteRpm(_hello(arch: DVLinuxArch.arm64), arm.path)).readAsBytesSync());
      expect(_u16(armRpm.lead, 8), 19);
      expect(armRpm.header.string(1022), 'aarch64');
    });

    test('both headers carry a region whose trailer counts every entry', () {
      expect(rpm.signature.regionTag, 62);
      expect(rpm.header.regionTag, 63);
      expect(rpm.signature.trailerOffset, -rpm.signature.nindex * 16);
      expect(rpm.header.trailerOffset, -rpm.header.nindex * 16);
    });

    test('the main header starts on an 8-byte boundary after the signature', () {
      expect(rpm.headerStart % 8, 0);
    });

    test('identity tags carry what the spec says', () {
      final _Header h = rpm.header;
      expect(h.string(1000), 'hello-dv');
      expect(h.string(1001), '1.2.3');
      expect(h.string(1002), '1');
      expect(h.string(1004), 'Prints a greeting');
      expect(h.string(1005), contains('Second paragraph'));
      expect(h.string(1014), 'FSL-1.1-MIT');
      expect(h.string(1015), 'Dartvel Packager <packager@example.com>');
      expect(h.string(1016), 'Development/Tools');
      expect(h.string(1020), 'https://dartvel.dev');
      expect(h.string(1021), 'linux');
      expect(h.string(1022), 'x86_64');
      expect(h.ints(1006), <int>[_epoch], reason: 'build time is the fixed epoch');
      expect(h.string(1124), 'cpio');
      expect(h.string(1125), 'gzip');
      expect(h.string(1126), '9');
      expect(h.strings(100), <String>['C'], reason: 'the i18n table the summary strings refer to');
    });

    test('a pre-release is written with the tilde version', () {
      final Directory pre = _scratch('pre');
      addTearDown(() => pre.deleteSync(recursive: true));
      final _Rpm preRpm = _readRpm(File(dvWriteRpm(_hello(version: '3.51.0-beta.1', release: 2), pre.path)).readAsBytesSync());
      expect(preRpm.header.string(1001), '3.51.0~beta.1');
      expect(preRpm.header.string(1002), '2');
      expect(File('${pre.path}/hello-dv-3.51.0~beta.1-2.x86_64.rpm').existsSync(), isTrue);
    });

    test('the file list is sorted by path, split into directories and base names', () {
      final _Header h = rpm.header;
      final List<String> dirs = h.strings(1118);
      final List<String> bases = h.strings(1117);
      final List<int> dirIndex = h.ints(1116);
      final List<String> paths = <String>[for (int i = 0; i < bases.length; i++) '${dirs[dirIndex[i]]}${bases[i]}'];
      expect(paths, <String>[
        '/usr/bin/hello-dv',
        '/usr/lib/hello-dv',
        '/usr/lib/hello-dv/hello-dv',
        '/usr/share/doc/hello-dv/copyright',
      ]);
      expect(dirs.every((String d) => d.endsWith('/')), isTrue);
      expect(dirs.toSet().length, dirs.length, reason: 'each directory is listed once');
    });

    test('modes, sizes, digests and link targets describe each entry', () {
      final _Header h = rpm.header;
      final List<int> modes = h.ints(1030);
      final List<int> sizes = h.ints(1028);
      final List<String> digests = h.strings(1035);
      final List<String> links = h.strings(1036);
      // Order: bin link, lib dir, lib script, doc copyright.
      expect(modes, <int>[0xA1FF, 0x41ED, 0x81ED, 0x81A4]);
      expect(sizes[0], '../lib/hello-dv/hello-dv'.length);
      expect(sizes[1], 0);
      expect(sizes[2], _script.length);
      expect(digests[0], '');
      expect(digests[1], '');
      expect(digests[2], dvDigestHex('sha256', utf8.encode(_script)));
      expect(digests[3], dvDigestHex('sha256', utf8.encode('Copyright 2026 Example\nLicense: FSL-1.1-MIT\n')));
      expect(links, <String>['../lib/hello-dv/hello-dv', '', '', '']);
      expect(h.ints(5011), <int>[8], reason: 'digest algorithm sha256');
      expect(h.ints(1009), <int>[_script.length + 'Copyright 2026 Example\nLicense: FSL-1.1-MIT\n'.length + sizes[0]]);
    });

    test('every file is owned by root and has its own inode', () {
      final _Header h = rpm.header;
      expect(h.strings(1039).toSet(), <String>{'root'});
      expect(h.strings(1040).toSet(), <String>{'root'});
      expect(h.ints(1096).toSet().length, 4);
      expect(h.ints(1095).toSet().length, 1);
      expect(h.ints(1037), everyElement(0));
      expect(h.ints(1045), everyElement(0xffffffff), reason: 'verify everything with rpm -V');
      expect(h.ints(1034), everyElement(_epoch));
    });

    test('requires are sorted and carry the rpmlib features the format needs', () {
      final _Header h = rpm.header;
      final List<String> names = h.strings(1049);
      final List<String> versions = h.strings(1050);
      final List<int> flags = h.ints(1048);
      expect(<String>[...names]..sort(), names);
      expect(names, containsAll(<String>['libgcc_s.so.1()(64bit)', 'libc.so.6(GLIBC_2.34)(64bit)', 'rtld(GNU_HASH)']));
      final int digestsAt = names.indexOf('rpmlib(FileDigests)');
      expect(digestsAt, greaterThan(-1));
      expect(versions[digestsAt], '4.6.0-1');
      expect(flags[digestsAt] & 0x01000000, 0x01000000, reason: 'marked as an rpmlib capability');
      expect(flags[digestsAt] & 0x0a, 0x0a, reason: 'less than or equal');
      expect(names, contains('rpmlib(CompressedFileNames)'));
      expect(names, contains('rpmlib(PayloadFilesHavePrefix)'));
      expect(names.length, versions.length);
      expect(names.length, flags.length);
    });

    test('it provides itself by name and by name with architecture', () {
      final _Header h = rpm.header;
      expect(h.strings(1047), <String>['hello-dv', 'hello-dv(x86-64)']);
      expect(h.strings(1113), <String>['1.2.3-1', '1.2.3-1']);
      expect(h.ints(1112), <int>[8, 8]);
    });

    test('the payload lists the same files in the same order, each carrying its index', () {
      final List<_CpioEntry> payload = _readCpio(rpm.payload);
      expect(<String>[for (final _CpioEntry e in payload) e.path], <String>[
        './usr/bin/hello-dv',
        './usr/lib/hello-dv',
        './usr/lib/hello-dv/hello-dv',
        './usr/share/doc/hello-dv/copyright',
      ]);
      expect(<int>[for (final _CpioEntry e in payload) e.mode], rpm.header.ints(1030));
      expect(utf8.decode(payload[0].data), '../lib/hello-dv/hello-dv', reason: 'a symlink carries its target');
      expect(payload[1].data, isEmpty);
      expect(utf8.decode(payload[2].data), _script);
      expect(<int>[for (final _CpioEntry e in payload) e.mtime], everyElement(_epoch));
      expect(<int>[for (final _CpioEntry e in payload) e.inode], <int>[0, 1, 2, 3], reason: 'the position in the file list');
    });

    test('the signature header says how big and how intact the rest is', () {
      final _Header s = rpm.signature;
      final Uint8List headerBytes = rpm.header.raw;
      expect(s.ints(1000), <int>[headerBytes.length + rpm.payload.length]);
      expect(s.ints(1007), <int>[Uint8List.fromList(gzip.decode(rpm.payload)).length], reason: 'uncompressed payload size');
      expect(
        dvHex(s[1004]! as Uint8List),
        dvDigestHex('md5', <int>[...headerBytes, ...rpm.payload]),
        reason: 'md5 of header and payload',
      );
      expect(s.string(269), dvDigestHex('sha1', headerBytes), reason: 'sha1 of the whole header, magic included');
      expect(s.string(273), dvDigestHex('sha256', headerBytes), reason: 'sha256 of the whole header, magic included');
    });

    test('the payload digest is the sha256 of the compressed payload, which rpm 6 insists on', () {
      expect(rpm.header.strings(5092), <String>[dvDigestHex('sha256', rpm.payload)]);
      expect(rpm.header.ints(5093), <int>[8]);
    });

    test('writing twice gives the same bytes', () {
      final Directory again = _scratch('again');
      addTearDown(() => again.deleteSync(recursive: true));
      final Uint8List second = File(dvWriteRpm(_hello(), again.path)).readAsBytesSync();
      expect(second, bytes);
    });

    test('a different release changes the file', () {
      final Directory other = _scratch('other');
      addTearDown(() => other.deleteSync(recursive: true));
      final Uint8List changed = File(dvWriteRpm(_hello(release: 2), other.path)).readAsBytesSync();
      expect(changed, isNot(bytes));
    });
  });

  group('real files', () {
    test('a file entry is read from its source and its digest matches the content', () {
      final Directory work = _scratch('source');
      addTearDown(() => work.deleteSync(recursive: true));
      final File binary = File('${work.path}/tool')..writeAsBytesSync(List<int>.generate(70000, (int i) => i % 251));
      final DVPackageSpec spec = DVPackageSpec(
        name: 'big-file',
        version: '0.0.1',
        arch: DVLinuxArch.arm64,
        maintainer: 'A <a@example.com>',
        summary: 'A file bigger than a cpio block',
        description: 'Text.',
        sourceDateEpoch: _epoch,
        entries: <DVPackageEntry>[DVPackageEntry.file('/usr/bin/tool', source: binary.path, mode: 493)],
      );
      final _Rpm rpm = _readRpm(File(dvWriteRpm(spec, work.path)).readAsBytesSync());
      expect(rpm.header.strings(1035), <String>[dvDigestHex('sha256', binary.readAsBytesSync())]);
      expect(rpm.header.ints(1028), <int>[70000]);
      expect(_readCpio(rpm.payload).single.data, binary.readAsBytesSync());
    });

    test('a path that is not absolute is refused', () {
      final Directory work = _scratch('bad');
      addTearDown(() => work.deleteSync(recursive: true));
      final DVPackageSpec spec = DVPackageSpec(
        name: 'bad-path',
        version: '0.0.1',
        arch: DVLinuxArch.x64,
        maintainer: 'A <a@example.com>',
        summary: 's',
        description: 'd',
        sourceDateEpoch: _epoch,
        entries: <DVPackageEntry>[DVPackageEntry.generated('usr/bin/x', <int>[1])],
      );
      expect(() => dvWriteRpm(spec, work.path), throwsFormatException);
    });
  });

  _inDistributions();
}

// ---------------------------------------------------------------------------
// A real rpm and a real dnf.
// ---------------------------------------------------------------------------

/// The container images the packages are installed in. Fedora carries rpm 6,
/// which refuses a package with no payload digest; Amazon Linux 2023 carries
/// rpm 4.16, which is what RHEL-family and older systems still run.
const List<String> _images = <String>['fedora:latest', 'amazonlinux:2023'];

/// Where the released Dartvel CLI binary for linux-amd64 is looked for. The
/// real-binary half of the test is skipped when it is not there.
String get _cliBinary =>
    Platform.environment['DARTVEL_RPM_TEST_CLI'] ??
    '${Platform.environment['HOME']}/wt-scratch-apt/dl/dartvel-linux-amd64';

String? _dockerProblem(String image) {
  try {
    if (Process.runSync('docker', <String>['version', '--format', '{{.Server.Version}}']).exitCode != 0) {
      return 'docker is not running';
    }
    if (Process.runSync('docker', <String>['image', 'inspect', image]).exitCode != 0) {
      return '$image is not pulled (docker pull $image)';
    }
  } on ProcessException {
    return 'docker is not installed';
  }
  return null;
}

/// Installed, run, verified, upgraded and removed, the way a user does it.
const String _containerScript = r'''
set -eu
cd /rpms
echo "== $(rpm --version) on $(. /etc/os-release; echo "$PRETTY_NAME")"
rpm -qpi hello-dv-1.2.3-1.x86_64.rpm
rpm -qpl hello-dv-1.2.3-1.x86_64.rpm
rpm -qp --requires hello-dv-1.2.3-1.x86_64.rpm
rpm -qp --provides hello-dv-1.2.3-1.x86_64.rpm
verdict=$(rpm -K hello-dv-1.2.3-1.x86_64.rpm || true)
echo "rpm -K: $verdict"
case "$verdict" in
  *DIGESTS*) echo "the digests are bad"; exit 1 ;;
  *digests*) ;;
  *) echo "rpm -K gave no verdict on the digests"; exit 1 ;;
esac
dnf install -y --disablerepo='*' ./hello-dv-1.2.3-1.x86_64.rpm
test "$(hello-dv)" = "hello from dartvel 1.2.3"
rpm -V hello-dv
echo "== upgrade"
dnf install -y --disablerepo='*' ./hello-dv-1.2.4-1.x86_64.rpm
rpm -q hello-dv | grep -q 1.2.4
test "$(hello-dv)" = "hello from dartvel 1.2.4"
rpm -V hello-dv
echo "== remove"
dnf remove -y hello-dv
if rpm -q hello-dv; then echo "still installed"; exit 1; fi
test ! -e /usr/bin/hello-dv
test ! -e /usr/lib/hello-dv
if [ -e /rpms/dartvel-3.50.4-1.x86_64.rpm ]; then
  echo "== the Dartvel CLI"
  rpm -qp --requires dartvel-3.50.4-1.x86_64.rpm
  # With the distribution repositories on: a minimal image has no tar, and
  # the package must pull it in.
  dnf install -y ./dartvel-3.50.4-1.x86_64.rpm
  dartvel --version | tee /tmp/version
  grep -q 'Dartvel CLI' /tmp/version
  rpm -V dartvel
  dnf remove -y dartvel
  test ! -e /usr/bin/dartvel
fi
echo ALL-OK
''';

void _inDistributions() {
  group('in real distributions', tags: 'docker', () {
    late Directory rpms;

    setUpAll(() {
      rpms = _scratch('docker');
      dvWriteRpm(_hello(version: '1.2.3'), rpms.path);
      dvWriteRpm(_hello(version: '1.2.4'), rpms.path);
      final File cli = File(_cliBinary);
      if (cli.existsSync()) {
        dvWriteRpm(
          DVPackageSpec(
            name: 'dartvel',
            version: '3.50.4',
            arch: DVLinuxArch.x64,
            maintainer: 'Dartvel <packager@example.com>',
            summary: 'The Dartvel command line',
            description: 'Dartvel builds Flutter applications.',
            homepage: 'https://dartvel.dev',
            license: 'FSL-1.1-MIT',
            sourceDateEpoch: _epoch,
            needs: const DVElfNeeds(sonames: <String>['libgcc_s.so.1'], glibcFloor: '2.34'),
            extraDepends: const <String>['tar', 'gzip'],
            entries: <DVPackageEntry>[DVPackageEntry.file('/usr/bin/dartvel', source: cli.path, mode: 493)],
          ),
          rpms.path,
        );
      }
    });
    tearDownAll(() => rpms.deleteSync(recursive: true));

    for (final String image in _images) {
      test(
        'dnf installs, upgrades and removes it on $image',
        () async {
          // The script is the second line of docker's own command, so the
          // package directory is the only thing the container is given.
          final Process process = await Process.start('docker', <String>[
            'run', '--rm', '-i', '-v', '${rpms.path}:/rpms:ro', image, 'sh', '-s', //
          ]);
          process.stdin.write(_containerScript);
          await process.stdin.close();
          final Future<String> out = utf8.decoder.bind(process.stdout).join();
          final Future<String> err = utf8.decoder.bind(process.stderr).join();
          final int code = await process.exitCode;
          final String transcript = '${await out}\n${await err}';
          expect(code, 0, reason: transcript);
          expect(transcript, contains('ALL-OK'));
        },
        skip: _dockerProblem(image),
        timeout: const Timeout(Duration(minutes: 8)),
      );
    }
  });
}
