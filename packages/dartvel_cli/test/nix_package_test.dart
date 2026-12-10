// The Nix writer: a flake and a derivation for `dartvel build linux --format
// nix`. A wrong value here is silent: a hash that does not match makes
// `nix build` fail on the user's machine, a missing library makes the program
// start and then die, and an "unfree" refusal leaves `nix run` unusable. So
// the text is checked, and the real thing is built in a nixos/nix container.
import 'dart:convert';
import 'dart:io';

import 'package:dartvel_cli/src/packaging/nix_package.dart';
import 'package:dartvel_cli/src/packaging/package_model.dart';
import 'package:test/test.dart';

import 'support/package_fixtures.dart';

void main() {
  group('dvSha256', () {
    test('matches the FIPS 180-4 vectors', () {
      expect(
        dvSha256Hex(<int>[]),
        'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855',
      );
      expect(
        dvSha256Hex(utf8.encode('abc')),
        'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
      );
      expect(
        dvSha256Hex(utf8.encode('abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq')),
        '248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1',
      );
    });

    test('agrees with sha256sum on a file longer than one block', () {
      final List<int> data = List<int>.generate(100000, (int i) => i * 13 % 251);
      final Directory dir = Directory.systemTemp.createTempSync('sha');
      addTearDown(() => dir.deleteSync(recursive: true));
      final File file = File('${dir.path}/blob')..writeAsBytesSync(data);
      final ProcessResult result = Process.runSync('sha256sum', <String>[file.path]);
      if (result.exitCode != 0) {
        markTestSkipped('sha256sum is not installed');
        return;
      }
      expect(dvSha256Hex(data), (result.stdout as String).split(' ').first);
    });

    test('the SRI form is sha256- and base64 of the digest', () {
      expect(dvNixSri(utf8.encode('abc')), 'sha256-ungWv48Bz+pBQUDeXa4iI7ADYaOWF3qctBD/YfIAFa0=');
    });
  });

  group('dvNixLibraries', () {
    test('glibc libraries need nothing, the compiler runtime comes from stdenv', () {
      expect(
        dvNixLibraries(const DVElfNeeds(sonames: <String>['libc.so.6', 'libm.so.6', 'libgcc_s.so.1'], glibcFloor: '2.34')),
        <String>['stdenv.cc.cc.lib'],
      );
    });
    test('maps GTK libraries to the nixpkgs attributes and drops duplicates', () {
      expect(
        dvNixLibraries(const DVElfNeeds(
          sonames: <String>['libgtk-3.so.0', 'libgdk-3.so.0', 'libglib-2.0.so.0', 'libX11.so.6'],
          glibcFloor: null,
        )),
        <String>['glib', 'gtk3', 'xorg.libX11'],
      );
    });
    test('a library nobody mapped is refused, naming it', () {
      expect(
        () => dvNixLibraries(const DVElfNeeds(sonames: <String>['libmystery.so.9'], glibcFloor: null)),
        throwsA(isA<FormatException>().having((FormatException e) => e.message, 'message', contains('libmystery.so.9'))),
      );
    });
  });

  group('dvNixStubPayloadLine', () {
    test('reads where the embedded archive starts from the launcher itself', () {
      const String stub = '#!/bin/sh\nset -e\n  tail -n +15 "\$0" | tar -xzf - -C "\$tmp"\n';
      expect(dvNixStubPayloadLine(stub), 15);
    });
    test('is null for an ordinary script', () {
      expect(dvNixStubPayloadLine('#!/bin/sh\necho hi\n'), isNull);
    });
  });

  group('dvWriteNix', () {
    late Directory out;
    setUp(() => out = Directory.systemTemp.createTempSync('nix_test'));
    tearDown(() => out.deleteSync(recursive: true));

    test('writes a flake, a derivation, the sources and the payload', () {
      final String path = dvWriteNix(helloCliSpec(), out.path);
      expect(path, '${out.path}/hello-dv-1.2.3-nix');
      for (final String file in <String>['flake.nix', 'default.nix', 'sources.json', 'hello-dv-1.2.3-x86_64-linux.tar.gz']) {
        expect(File('$path/$file').existsSync(), isTrue, reason: file);
      }
    });

    test('sources.json pins the payload by its real SRI hash', () {
      final String path = dvWriteNix(helloCliSpec(), out.path);
      final Map<String, Object?> sources = jsonDecode(File('$path/sources.json').readAsStringSync()) as Map<String, Object?>;
      final Map<String, Object?> entry = (sources['systems']! as Map<String, Object?>)['x86_64-linux']! as Map<String, Object?>;
      expect(entry['file'], 'hello-dv-1.2.3-x86_64-linux.tar.gz');
      expect(entry['hash'], dvNixSri(File('$path/hello-dv-1.2.3-x86_64-linux.tar.gz').readAsBytesSync()));
      expect(entry['url'], isNull);
      expect(sources['version'], '1.2.3');
    });

    test('the payload holds the install tree with modes and the symlink', () {
      final String path = dvWriteNix(helloCliSpec(), out.path);
      final String listing = Process.runSync('tar', <String>['-tvzf', '$path/hello-dv-1.2.3-x86_64-linux.tar.gz']).stdout as String;
      expect(listing, matches(RegExp(r'-rwxr-xr-x root/root\s+\d+ \S+ \S+ \./usr/bin/hello-dv\n')));
      expect(listing, contains('./usr/bin/hello -> hello-dv'));
    });

    test('a release url, when given, replaces the local file as the source', () {
      final String path = dvWriteNix(helloCliSpec(), out.path, urlBase: 'https://example.test/rel/v1.2.3');
      final Map<String, Object?> sources = jsonDecode(File('$path/sources.json').readAsStringSync()) as Map<String, Object?>;
      final Map<String, Object?> entry = (sources['systems']! as Map<String, Object?>)['x86_64-linux']! as Map<String, Object?>;
      expect(entry['url'], 'https://example.test/rel/v1.2.3/hello-dv-1.2.3-x86_64-linux.tar.gz');
    });

    test('a second architecture is added to the same flake, and the first is kept', () {
      dvWriteNix(helloCliSpec(), out.path);
      final String path = dvWriteNix(helloCliSpec(arch: DVLinuxArch.arm64), out.path);
      final Map<String, Object?> sources = jsonDecode(File('$path/sources.json').readAsStringSync()) as Map<String, Object?>;
      expect((sources['systems']! as Map<String, Object?>).keys.toList()..sort(), <String>['aarch64-linux', 'x86_64-linux']);
      final String flake = File('$path/flake.nix').readAsStringSync();
      expect(flake, contains('"x86_64-linux"'));
      expect(flake, contains('"aarch64-linux"'));
    });

    test('building twice gives the same bytes', () {
      final String path = dvWriteNix(helloCliSpec(), out.path);
      final Map<String, List<int>> first = <String, List<int>>{
        for (final FileSystemEntity f in Directory(path).listSync()) f.path: File(f.path).readAsBytesSync(),
      };
      dvWriteNix(helloCliSpec(), out.path);
      for (final MapEntry<String, List<int>> e in first.entries) {
        expect(File(e.key).readAsBytesSync(), e.value, reason: e.key);
      }
    });

    test('the flake allows exactly this unfree package and no other', () {
      final String path = dvWriteNix(helloCliSpec(), out.path);
      final String flake = File('$path/flake.nix').readAsStringSync();
      expect(flake, contains('allowUnfreePredicate'));
      expect(flake, contains('lib.getName pkg == "hello-dv"'));
      expect(flake, isNot(contains('allowUnfree = true')));
    });

    test('the derivation declares its licence as unfree and names the main program', () {
      final String path = dvWriteNix(helloCliSpec(), out.path);
      final String derivation = File('$path/default.nix').readAsStringSync();
      expect(derivation, contains('shortName = "FSL-1.1-MIT"'));
      expect(derivation, contains('free = false'));
      expect(derivation, contains('mainProgram = "hello-dv"'));
      expect(derivation, contains('autoPatchelfHook'));
      expect(derivation, contains('homepage = "https://dartvel.dev"'));
    });

    test('a launcher that unpacks itself at first run is unpacked at build time instead', () {
      final Directory dir = Directory.systemTemp.createTempSync('stub');
      addTearDown(() => dir.deleteSync(recursive: true));
      final File stub = File('${dir.path}/dartvel-linux-amd64')
        ..writeAsStringSync('#!/bin/sh\nset -e\ntail -n +15 "\$0" | tar -xzf - -C "\$tmp"\nexec "\$dir/bin/dartvel" "\$@"\n');
      final DVPackageSpec spec = DVPackageSpec(
        name: 'dartvel',
        version: '3.50.4',
        arch: DVLinuxArch.x64,
        maintainer: 'Dartvel <x@dartvel.dev>',
        summary: 's',
        description: 'd',
        kind: DVPackageKind.cli,
        mainExecutable: '/usr/bin/dartvel',
        needs: const DVElfNeeds(sonames: <String>['libgcc_s.so.1'], glibcFloor: '2.34'),
        sourceDateEpoch: 1765400000,
        entries: <DVPackageEntry>[
          const DVPackageEntry.directory('/usr'),
          const DVPackageEntry.directory('/usr/bin'),
          DVPackageEntry.file('/usr/bin/dartvel', source: stub.path, mode: 493),
        ],
      );
      final String derivation = File('${dvWriteNix(spec, out.path)}/default.nix').readAsStringSync();
      expect(derivation, contains('tail -n +15 usr/bin/dartvel | tar -xzf - -C "\$out/lib/dartvel"'));
      expect(derivation, contains('ln -s "\$out/lib/dartvel/bin/dartvel" "\$out/bin/dartvel"'));
      expect(derivation, contains('stdenv.cc.cc.lib'));
    });

    test('an ordinary script is installed as it is', () {
      final String path = dvWriteNix(helloCliSpec(), out.path);
      expect(File('$path/default.nix').readAsStringSync(), isNot(contains('tail -n +')));
    });

    test('a graphical application is wrapped for GTK', () {
      final String path = dvWriteNix(helloGuiSpec(), out.path);
      expect(File('$path/default.nix').readAsStringSync(), contains('wrapGAppsHook3'));
      expect(File('$path/default.nix').readAsStringSync(), isNot(contains('--set-default')));
    });

    test('an install path that would break out of a Nix string is refused', () {
      final DVPackageSpec spec = DVPackageSpec(
        name: 'x1',
        version: '1.0.0',
        arch: DVLinuxArch.x64,
        maintainer: 'a <a@b.c>',
        summary: 's',
        description: 'd',
        entries: <DVPackageEntry>[DVPackageEntry.generated("/usr/bin/it's \${x}", utf8.encode('x'))],
      );
      expect(() => dvWriteNix(spec, out.path), throwsFormatException);
    });
  });

  group('real nix', () {
    test('nix build and nix run in a nixos/nix container print the greeting', () {
      final bool haveImage = dockerAvailable() &&
          (Process.runSync('docker', <String>['image', 'inspect', 'nixos/nix']).exitCode == 0);
      if (!haveImage) {
        markTestSkipped('needs docker and the nixos/nix image (not pulled by the test)');
        return;
      }
      final Directory out = Directory.systemTemp.createTempSync('nix_real');
      addTearDown(() => out.deleteSync(recursive: true));
      final String path = dvWriteNix(helloCliSpec(), out.path);
      final ProcessResult result = Process.runSync('docker', <String>[
        'run', '--rm', '-v', '$path:/work:ro', '-v', 'dv-nix-store:/nix', 'nixos/nix',
        'sh', '-c',
        'cp -r /work /tmp/flake && cd /tmp/flake && nix --extra-experimental-features "nix-command flakes" build --no-link --print-out-paths path:. && '
            'nix --extra-experimental-features "nix-command flakes" run path:. -- ',
      ]);
      expect(result.exitCode, 0, reason: '${result.stdout}\n${result.stderr}');
      expect(result.stdout, contains('Hello from Dartvel 1.2.3'));
    }, timeout: const Timeout(Duration(minutes: 15)));
  });
}
