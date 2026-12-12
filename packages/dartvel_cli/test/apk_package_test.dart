// The Alpine .apk writer. What goes wrong here is silent: a version that sorts
// wrong means `apk upgrade` never offers a release, a datahash that is not the
// data stream's makes apk refuse the package on the user's machine, and a
// dependency that was guessed installs and then fails to start. So the layout
// is asserted byte by byte, the signature is verified with openssl, and the
// package is installed, upgraded and removed by apk itself in a container.
import 'dart:convert';
import 'dart:io';

import 'package:dartvel_cli/src/packaging/apk_package.dart';
import 'package:dartvel_cli/src/packaging/package_model.dart';
import 'package:test/test.dart';

import 'support/package_fixtures.dart';

const DVElfNeeds _glibcCli = DVElfNeeds(
  sonames: <String>['ld-linux-x86-64.so.2', 'libc.so.6', 'libdl.so.2', 'libgcc_s.so.1', 'libm.so.6', 'libpthread.so.0'],
  glibcFloor: '2.34',
);

DVPackageSpec _withNeeds(
  DVPackageSpec base,
  DVElfNeeds needs, {
  List<DVPackageEntry>? entries,
  List<String> extraDepends = const <String>[],
}) => DVPackageSpec(
  extraDepends: extraDepends,
  name: base.name,
  version: base.version,
  release: base.release,
  arch: base.arch,
  maintainer: base.maintainer,
  summary: base.summary,
  description: base.description,
  homepage: base.homepage,
  license: base.license,
  entries: entries ?? base.entries,
  needs: needs,
  kind: base.kind,
  mainExecutable: base.mainExecutable,
  desktopFile: base.desktopFile,
  iconFile: base.iconFile,
  appId: base.appId,
  sourceDateEpoch: base.sourceDateEpoch,
);

/// The gzip members of an apk, each decompressed, with its compressed bytes.
List<({List<int> gz, List<int> tar})> _members(List<int> bytes) {
  final List<int> starts = <int>[
    for (int i = 0; i + 2 < bytes.length; i++)
      if (bytes[i] == 0x1f && bytes[i + 1] == 0x8b && bytes[i + 2] == 8) i,
  ];
  final List<({List<int> gz, List<int> tar})> found = <({List<int> gz, List<int> tar})>[];
  int begin = 0;
  for (final int next in <int>[...starts.skip(1), bytes.length]) {
    try {
      final List<int> gz = bytes.sublist(begin, next);
      found.add((gz: gz, tar: GZipCodec().decode(gz)));
      begin = next;
    } on Object {
      // not a member boundary: a gzip magic inside compressed data
    }
  }
  return found;
}

/// Entries of a tar: name, type, content, and pax records.
List<({String name, String type, List<int> content, Map<String, String> pax, String link})> _entries(List<int> tar) {
  final List<({String name, String type, List<int> content, Map<String, String> pax, String link})> out =
      <({String name, String type, List<int> content, Map<String, String> pax, String link})>[];
  Map<String, String> pending = <String, String>{};
  int at = 0;
  while (at + 512 <= tar.length) {
    final List<int> header = tar.sublist(at, at + 512);
    if (header.every((int b) => b == 0)) break;
    String field(int from, int length) => latin1.decode(header.sublist(from, from + length)).split('\u0000').first;
    final int size = int.parse(field(124, 12).trim().isEmpty ? '0' : field(124, 12).trim(), radix: 8);
    final List<int> content = tar.sublist(at + 512, at + 512 + size);
    final String type = field(156, 1);
    if (type == 'x') {
      pending = <String, String>{
        for (final String record in utf8.decode(content).split('\n'))
          if (record.contains('=')) record.substring(record.indexOf(' ') + 1, record.indexOf('=')): record.substring(record.indexOf('=') + 1),
      };
    } else {
      final String prefix = field(345, 155);
      out.add((
        name: prefix.isEmpty ? field(0, 100) : '$prefix/${field(0, 100)}',
        type: type,
        content: content,
        pax: pending,
        link: field(157, 100),
      ));
      pending = <String, String>{};
    }
    at += 512 + ((size + 511) ~/ 512) * 512;
  }
  return out;
}

bool _tool(String name) => Process.runSync('which', <String>[name]).exitCode == 0;

void main() {
  group('dvApkVersion', () {
    test('a release is pkgver with revision r0 for the first packaging', () {
      expect(dvApkVersion('3.50.4', 1), '3.50.4-r0');
      expect(dvApkVersion('v3.50.4', 1), '3.50.4-r0');
    });
    test('a packaging fix raises only the revision', () {
      expect(dvApkVersion('3.50.4', 3), '3.50.4-r2');
    });
    test('a pre-release uses an Alpine suffix, which sorts below the release', () {
      expect(dvApkVersion('3.51.0-beta.1', 1), '3.51.0_beta1-r0');
      expect(dvApkVersion('3.51.0-rc.2', 1), '3.51.0_rc2-r0');
      expect(dvApkVersion('3.51.0-alpha.3', 1), '3.51.0_alpha3-r0');
    });
    test('a build number becomes _p, which sorts above the plain release', () {
      expect(dvApkVersion('1.0.0+7', 1), '1.0.0_p7-r0');
    });
    test('a pre-release name Alpine has no suffix for is refused, not mis-ordered', () {
      expect(() => dvApkVersion('3.51.0-nightly.5', 1), throwsFormatException);
      expect(() => dvApkVersion('latest', 1), throwsFormatException);
    });
  });

  group('dvApkDepends', () {
    test('a glibc command line tool needs gcompat and libgcc', () {
      expect(dvApkDepends(_withNeeds(helloCliSpec(), _glibcCli)), <String>['gcompat', 'libgcc']);
    });
    test('a glibc graphical bundle is refused: its libraries would be musl builds', () {
      expect(
        () => dvApkDepends(_withNeeds(
          helloGuiSpec(),
          const DVElfNeeds(sonames: <String>['libc.so.6', 'libgtk-3.so.0'], glibcFloor: '2.34'),
        )),
        throwsA(isA<FormatException>().having((FormatException e) => e.message, 'message', contains('musl'))),
      );
    });
    test('a library nobody mapped is refused by name', () {
      expect(
        () => dvApkDepends(_withNeeds(
          helloCliSpec(),
          const DVElfNeeds(sonames: <String>['libc.so.6', 'libmystery.so.9'], glibcFloor: '2.34'),
        )),
        throwsA(isA<FormatException>().having((FormatException e) => e.message, 'message', contains('libmystery.so.9'))),
      );
    });
    test('a musl binary depends on the sonames it loads, the way abuild records them', () {
      expect(
        dvApkDepends(_withNeeds(
          helloGuiSpec(),
          const DVElfNeeds(sonames: <String>['libc.musl-x86_64.so.1', 'libgtk-3.so.0'], glibcFloor: null),
        )),
        <String>['so:libc.musl-x86_64.so.1', 'so:libgtk-3.so.0'],
      );
    });
    test('hand-declared dependencies are added as written', () {
      expect(
        dvApkDepends(_withNeeds(helloCliSpec(), _glibcCli, extraDepends: <String>['git'])),
        <String>['gcompat', 'libgcc', 'git'],
      );
    });
  });

  group('dvApkPkginfo', () {
    final String info = dvApkPkginfo(_withNeeds(helloCliSpec(), _glibcCli), dataHash: 'ab' * 32);
    test('names the package, its version, arch and installed size', () {
      expect(info, contains('pkgname = hello-dv\n'));
      expect(info, contains('pkgver = 1.2.3-r0\n'));
      expect(info, contains('arch = x86_64\n'));
      expect(info, contains('builddate = 1765400000\n'));
      expect(info, contains('license = FSL-1.1-MIT\n'));
      expect(info, contains('url = https://dartvel.dev\n'));
      expect(info, contains('pkgdesc = Prints a greeting\n'));
      expect(info, matches(RegExp(r'size = \d+\n')));
    });
    test('arm64 is aarch64', () {
      expect(dvApkPkginfo(_withNeeds(helloCliSpec(arch: DVLinuxArch.arm64), _glibcCli), dataHash: 'ab' * 32), contains('arch = aarch64\n'));
    });
    test('depends and command provides, and datahash last', () {
      expect(info, contains('depend = gcompat\ndepend = libgcc\n'));
      expect(info, contains('provides = cmd:hello-dv=1.2.3-r0\n'));
      expect(info, contains('provides = cmd:hello=1.2.3-r0\n'));
      expect(info.trimRight().split('\n').last, 'datahash = ${'ab' * 32}');
    });
    test('the description stays on one line', () {
      expect(dvApkPkginfo(_withNeeds(helloCliSpec(), _glibcCli), dataHash: 'ab' * 32).split('\n').where((String l) => l.startsWith('pkgdesc')).length, 1);
    });
  });

  group('digests', () {
    test('SHA-1 and SHA-256 match the standard vectors', () {
      expect(dvApkSha1Hex(utf8.encode('abc')), 'a9993e364706816aba3e25717850c26c9cd0d89d');
      expect(dvApkSha1Hex(<int>[]), 'da39a3ee5e6b4b0d3255bfef95601890afd80709');
      expect(dvApkSha256Hex(utf8.encode('abc')), 'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad');
      expect(dvApkSha256Hex(<int>[]), 'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855');
    });
    test('agree with the system tools on data longer than a block', () {
      final List<int> data = List<int>.generate(70001, (int i) => i * 13 % 251);
      final Directory dir = Directory.systemTemp.createTempSync('apkdigest');
      addTearDown(() => dir.deleteSync(recursive: true));
      final File file = File('${dir.path}/blob')..writeAsBytesSync(data);
      final String sha1 = (Process.runSync('sha1sum', <String>[file.path]).stdout as String).split(' ').first;
      final String sha256 = (Process.runSync('sha256sum', <String>[file.path]).stdout as String).split(' ').first;
      expect(dvApkSha1Hex(data), sha1);
      expect(dvApkSha256Hex(data), sha256);
    });
  });

  group('written package', () {
    late Directory out;
    setUp(() => out = Directory.systemTemp.createTempSync('apk_test'));
    tearDown(() => out.deleteSync(recursive: true));
    final DVPackageSpec spec = _withNeeds(helloCliSpec(), _glibcCli);

    test('is named name-pkgver.apk, in a directory for its architecture', () {
      expect(dvWriteApk(spec, out.path).replaceFirst(out.path, ''), '/x86_64/hello-dv-1.2.3-r0.apk');
      expect(dvWriteApk(_withNeeds(helloCliSpec(arch: DVLinuxArch.arm64), _glibcCli), out.path).replaceFirst(out.path, ''), '/aarch64/hello-dv-1.2.3-r0.apk');
    });

    test('unsigned: two gzip members, control then data, and no end blocks in the control tar', () {
      final List<int> bytes = File(dvWriteApk(spec, out.path)).readAsBytesSync();
      final List<({List<int> gz, List<int> tar})> members = _members(bytes);
      expect(members, hasLength(2));
      final List<int> control = members[0].tar;
      expect(_entries(control).map((e) => e.name), <String>['.PKGINFO']);
      // The last block of a control stream is the file's own padding: a zero
      // end-of-archive pair would end the stream and apk reads the next member as data.
      expect(control.length % 512, 0);
      final int lastContentBlock = 512 + ((_entries(control).single.content.length + 511) ~/ 512) * 512;
      expect(control.length, lastContentBlock);
    });

    test('datahash in .PKGINFO is the SHA-256 of the data gzip member', () {
      final List<({List<int> gz, List<int> tar})> members = _members(File(dvWriteApk(spec, out.path)).readAsBytesSync());
      final String info = utf8.decode(_entries(members[0].tar).single.content);
      expect(info, contains('datahash = ${dvApkSha256Hex(members[1].gz)}\n'));
    });

    test('data tar: paths without ./, directories end in /, root owner, symlink target kept', () {
      final List<({List<int> gz, List<int> tar})> members = _members(File(dvWriteApk(spec, out.path)).readAsBytesSync());
      final entries = _entries(members[1].tar);
      expect(entries.map((e) => e.name), contains('usr/bin/hello-dv'));
      expect(entries.map((e) => e.name), contains('usr/bin/'));
      expect(entries.any((e) => e.name.startsWith('./') || e.name.startsWith('/')), isFalse);
      final link = entries.firstWhere((e) => e.name == 'usr/bin/hello');
      expect(link.type, '2');
      expect(link.link, 'hello-dv');
    });

    test('each file and symlink carries APK-TOOLS.checksum.SHA1, which apk audit compares', () {
      final entries = _entries(_members(File(dvWriteApk(spec, out.path)).readAsBytesSync())[1].tar);
      final script = entries.firstWhere((e) => e.name == 'usr/bin/hello-dv');
      expect(script.pax['APK-TOOLS.checksum.SHA1'], dvApkSha1Hex(script.content));
      final link = entries.firstWhere((e) => e.name == 'usr/bin/hello');
      expect(link.pax['APK-TOOLS.checksum.SHA1'], dvApkSha1Hex(utf8.encode('hello-dv')));
    });

    test('a file whose directories are not listed gets them, because apk refuses it otherwise', () {
      final DVPackageSpec bare = _withNeeds(
        helloCliSpec(),
        _glibcCli,
        entries: <DVPackageEntry>[DVPackageEntry.generated('/usr/lib/x/y/z.txt', utf8.encode('z'))],
      );
      final entries = _entries(_members(File(dvWriteApk(bare, out.path)).readAsBytesSync())[1].tar);
      expect(entries.map((e) => e.name), <String>['usr/', 'usr/lib/', 'usr/lib/x/', 'usr/lib/x/y/', 'usr/lib/x/y/z.txt']);
    });

    test('a path longer than a tar name field is written whole', () {
      final String deep = '/usr/lib/hello-dv/${List<String>.filled(8, 'a_long_directory_name').join('/')}/file.txt';
      final DVPackageSpec long = _withNeeds(
        helloCliSpec(),
        _glibcCli,
        entries: <DVPackageEntry>[DVPackageEntry.generated(deep, utf8.encode('x'))],
      );
      final entries = _entries(_members(File(dvWriteApk(long, out.path)).readAsBytesSync())[1].tar);
      expect(entries.where((e) => e.type == '0').single.name, deep.substring(1));
    });

    test('building twice gives the same bytes', () {
      final String path = dvWriteApk(spec, out.path);
      final List<int> first = File(path).readAsBytesSync();
      File(path).deleteSync();
      expect(File(dvWriteApk(spec, out.path)).readAsBytesSync(), first);
    });
  });

  group('signature', () {
    late Directory out;
    setUp(() => out = Directory.systemTemp.createTempSync('apk_sign'));
    tearDown(() => out.deleteSync(recursive: true));

    test('is a first member named .SIGN.RSA.<key file>, an RSA-SHA1 signature of the control member', () {
      if (!_tool('openssl')) {
        markTestSkipped('openssl is not installed');
        return;
      }
      final String key = '${out.path}/dartvel.rsa';
      expect(Process.runSync('openssl', <String>['genrsa', '-out', key, '2048']).exitCode, 0);
      final String pub = '${out.path}/dartvel.rsa.pub';
      expect(Process.runSync('openssl', <String>['rsa', '-in', key, '-pubout', '-out', pub]).exitCode, 0);
      final String path = dvWriteApk(
        _withNeeds(helloCliSpec(), _glibcCli),
        out.path,
        signingKeyPath: key,
        signingKeyName: 'dartvel@apk.dartvel.dev-1234abcd.rsa.pub',
      );
      final List<({List<int> gz, List<int> tar})> members = _members(File(path).readAsBytesSync());
      expect(members, hasLength(3));
      final signature = _entries(members[0].tar).single;
      expect(signature.name, '.SIGN.RSA.dartvel@apk.dartvel.dev-1234abcd.rsa.pub');
      // Signature and control are streams without end blocks, as abuild writes them.
      expect(members[0].tar.length, 512 + ((signature.content.length + 511) ~/ 512) * 512);
      File('${out.path}/sig').writeAsBytesSync(signature.content);
      File('${out.path}/control.gz').writeAsBytesSync(members[1].gz);
      final ProcessResult verify = Process.runSync('openssl', <String>[
        'dgst', '-sha1', '-verify', pub, '-signature', '${out.path}/sig', '${out.path}/control.gz',
      ]);
      expect(verify.stdout, contains('Verified OK'), reason: '${verify.stderr}');
      // And it fails for other bytes.
      File('${out.path}/control.gz').writeAsBytesSync(<int>[...members[1].gz, 0]);
      expect(
        Process.runSync('openssl', <String>['dgst', '-sha1', '-verify', pub, '-signature', '${out.path}/sig', '${out.path}/control.gz']).stdout,
        isNot(contains('Verified OK')),
      );
    });

    test('signing keeps every byte of a data member that holds a gzip magic inside it', () {
      if (!_tool('openssl')) {
        markTestSkipped('openssl is not installed');
        return;
      }
      final String key = '${out.path}/dartvel.rsa';
      expect(Process.runSync('openssl', <String>['genrsa', '-out', key, '2048']).exitCode, 0);
      // A real package, with its data member swapped for a stored (uncompressed) stream whose
      // bytes include 1f 8b 08: a release binary's compressed data holds such a run about once
      // in sixteen megabytes, and the member scan took the run for the start of another stream
      // and dropped the rest of the data (an aarch64 CLI package came out truncated, BAD archive).
      final List<int> original = File(dvWriteApk(_withNeeds(helloCliSpec(), _glibcCli), out.path)).readAsBytesSync();
      final List<({List<int> gz, List<int> tar})> parts = _members(original);
      final List<int> payload = List<int>.filled(200000, 0x41);
      payload.setRange(100000, 100003, <int>[0x1f, 0x8b, 0x08]);
      final List<int> data = GZipCodec(level: 0).encode(payload);
      final String path = '${out.path}/stored.apk';
      File(path).writeAsBytesSync(<int>[...parts[0].gz, ...data]);
      dvApkSignFile(path, privateKeyPath: key, keyName: 'dartvel@apk.dartvel.dev-1234abcd.rsa.pub');
      final List<int> signed = File(path).readAsBytesSync();
      expect(signed.sublist(signed.length - parts[0].gz.length - data.length), <int>[...parts[0].gz, ...data]);
    });

    test('a key name that is not a plain file name is refused', () {
      expect(
        () => dvWriteApk(_withNeeds(helloCliSpec(), _glibcCli), out.path, signingKeyPath: '/nonexistent', signingKeyName: '../evil'),
        throwsFormatException,
      );
    });
  });

  group('alpine container', () {
    const String image = 'alpine:3.21';
    bool ready() =>
        dockerAvailable() && (Process.runSync('docker', <String>['image', 'inspect', image]).exitCode == 0);

    test('apk installs it only with the key, upgrades, verifies, removes; the pre-release sorts below', () async {
      if (!ready() || !_tool('openssl')) {
        markTestSkipped('needs docker with $image present, and openssl');
        return;
      }
      final Directory work = Directory.systemTemp.createTempSync('apk_container')..createSync();
      addTearDown(() => work.deleteSync(recursive: true));
      final String key = '${work.path}/k.rsa';
      Process.runSync('openssl', <String>['genrsa', '-out', key, '2048']);
      Process.runSync('openssl', <String>['rsa', '-in', key, '-pubout', '-out', '${work.path}/k.rsa.pub']);
      const String keyName = 'dartvel-test-1234abcd.rsa.pub';
      String build(String version, {int release = 1}) => dvWriteApk(
        _withNeeds(helloCliSpec(version: version, release: release), _glibcCli),
        work.path,
        signingKeyPath: key,
        signingKeyName: keyName,
      );
      build('1.2.3');
      build('1.2.4');
      build('1.3.0-beta.1');
      build('1.3.0');
      File('${work.path}/run.sh').writeAsStringSync('''
set -u
cd /w/x86_64
apk add --no-cache gcompat libgcc >/dev/null 2>&1
rm -rf /etc/apk/keys/$keyName
echo "== without the key"; apk add ./hello-dv-1.2.3-r0.apk 2>&1 | tail -2; echo "rc=\$?"; apk info -e hello-dv || echo "not installed"
cp ../k.rsa.pub /etc/apk/keys/$keyName
echo "== with the key"; apk add ./hello-dv-1.2.3-r0.apk 2>&1 | tail -2
apk info -e hello-dv; apk info -a hello-dv | head -30
echo "== verify"; apk verify ./hello-dv-1.2.3-r0.apk
echo "== run"; hello-dv; hello
echo "== audit"; apk audit --system | head
echo "== upgrade"; apk add ./hello-dv-1.2.4-r0.apk 2>&1 | tail -2; hello-dv
echo "== version order"; apk version -t 1.3.0_beta1-r0 1.3.0-r0; apk version -t 1.2.3-r0 1.2.3-r1
echo "== remove"; apk del hello-dv 2>&1 | tail -1; apk info -e hello-dv || echo "removed"; ls /usr/bin/hello-dv 2>&1 | tail -1
''');
      final ProcessResult result = Process.runSync('docker', <String>[
        'run', '--rm', '-v', '${work.path}:/w:ro', image, 'sh', '/w/run.sh',
      ]);
      final String log = '${result.stdout}${result.stderr}';
      stdout.writeln(log);
      expect(log, contains('UNTRUSTED signature'));
      expect(log, contains('not installed'));
      expect(log, contains('Hello from Dartvel 1.2.3'));
      expect(log, contains('Hello from Dartvel 1.2.4'));
      expect(log, contains('== version order\n<\n<\n'), reason: 'apk version -t prints < when the left version is older: the pre-release, and r0 against r1');
      expect(log, contains('== audit\n== upgrade'), reason: 'apk audit lists nothing when every file matches its recorded checksum');
      expect(log, contains('removed'));
    }, timeout: const Timeout(Duration(minutes: 5)));
  });
}
