// `--format docker-distroless`: an image context a plain `docker build` turns
// into an image, with no RUN step (so an arm64 image builds on an amd64
// machine without emulation), a non-root user, and no shell in the result.
//
// What a wrong answer costs, none of it loud: a launcher left as a shell
// script in an image that has no shell exits "no such file" at start; an
// arm64 image holding an x86-64 launcher builds, pushes and fails on every
// arm64 host; a layer owned by root makes a non-root server unable to write
// its data directory. Each is asserted, and the image is built and run for
// real where docker is available.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dartvel_cli/src/packaging/archive.dart';
import 'package:dartvel_cli/src/packaging/docker_package.dart';
import 'package:dartvel_cli/src/packaging/package_model.dart';
import 'package:test/test.dart';

import 'support/package_fixtures.dart';

/// A launcher the way `dart build cli` output is packed: a shell stub, then a
/// gzip tar of `bin/` and `lib/`. [launcher] is the content of bin/dartvel.
List<int> _selfExtracting(List<int> launcher, {String version = '9.9.9'}) {
  final List<int> bundle = dvTarGz(<DVPackageEntry>[
    const DVPackageEntry.directory('bin', mode: 493),
    DVPackageEntry.generated('bin/dartvel', launcher, mode: 493),
    const DVPackageEntry.directory('lib', mode: 493),
    const DVPackageEntry.generated('lib/libdartvel_client.so', <int>[1, 2, 3, 4]),
  ], epoch: 1, dotPrefix: false);
  final String stub = '#!/bin/sh\n'
      '# Dartvel CLI $version for linux-amd64.\n'
      'set -e\n'
      'dir="\${XDG_CACHE_HOME:-\$HOME/.cache}/dartvel/cli/$version"\n'
      'if [ ! -x "\$dir/bin/dartvel" ]; then\n'
      '  tmp="\$dir.partial.\$\$"\n'
      '  rm -rf "\$tmp"; mkdir -p "\$tmp"\n'
      '  tail -n +12 "\$0" | tar -xzf - -C "\$tmp"\n'
      '  rm -rf "\$dir"; mv "\$tmp" "\$dir"\n'
      'fi\n'
      'exec "\$dir/bin/dartvel" "\$@"\n';
  expect(stub.split('\n').length - 1, 11, reason: 'the stub is 11 lines, so the archive starts on line 12');
  return <int>[...utf8.encode(stub), ...bundle];
}

/// A 64-byte ELF64 little-endian header for [machine] (62 x86-64, 183 aarch64):
/// enough to be recognised as a program of that architecture.
List<int> _elfHeader(int machine) {
  final Uint8List bytes = Uint8List(64);
  bytes.setRange(0, 4, <int>[0x7f, 0x45, 0x4c, 0x46]);
  bytes[4] = 2;
  bytes[5] = 1;
  bytes[6] = 1;
  bytes[18] = machine & 0xff;
  bytes[19] = machine >> 8;
  return bytes;
}

DVPackageSpec _cliSpec(List<int> launcherFile, {DVLinuxArch arch = DVLinuxArch.x64}) => DVPackageSpec(
  name: 'dartvel',
  version: '9.9.9',
  arch: arch,
  maintainer: 'Dartvel Test <test@dartvel.dev>',
  summary: 'Dartvel command line',
  description: 'The command line.',
  homepage: 'https://dartvel.dev',
  license: 'FSL-1.1-MIT',
  kind: DVPackageKind.cli,
  mainExecutable: '/usr/bin/dartvel',
  sourceDateEpoch: 1765400000,
  entries: <DVPackageEntry>[
    const DVPackageEntry.directory('/usr'),
    const DVPackageEntry.directory('/usr/bin'),
    DVPackageEntry.generated('/usr/bin/dartvel', launcherFile, mode: 493),
  ],
);

String _tarList(String tarPath) => Process.runSync('tar', <String>['--numeric-owner', '-tvf', tarPath]).stdout as String;

void main() {
  late Directory out;
  setUp(() => out = Directory.systemTemp.createTempSync('docker_test'));
  tearDown(() => out.deleteSync(recursive: true));

  group('dvDockerTag', () {
    test('keeps a release as it is', () => expect(dvDockerTag('3.50.4'), '3.50.4'));
    test('a build number after + is not a legal tag character', () {
      expect(dvDockerTag('3.51.0-beta.1+7'), '3.51.0-beta.1_7');
    });
    test('refuses what is not a version', () {
      expect(() => dvDockerTag('latest'), throwsFormatException);
    });
  });

  group('dvExtractSelfExtracting', () {
    test('returns the bundle a launcher stub carries, with modes', () {
      final List<DVPackageEntry>? bundle = dvExtractSelfExtracting(_selfExtracting(<int>[0x7f, 0x45]));
      expect(bundle, isNotNull);
      final Map<String, DVPackageEntry> byPath = <String, DVPackageEntry>{for (final DVPackageEntry e in bundle!) e.path: e};
      expect(byPath['/bin/dartvel']!.mode & 0x1ff, 493);
      expect(byPath['/bin/dartvel']!.read(), <int>[0x7f, 0x45]);
      expect(byPath['/lib/libdartvel_client.so']!.read(), <int>[1, 2, 3, 4]);
    });
    test('a file that is not a launcher stub is not touched', () {
      expect(dvExtractSelfExtracting(utf8.encode('#!/bin/sh\necho hello\n')), isNull);
      expect(dvExtractSelfExtracting(_elfHeader(62)), isNull);
    });
  });

  group('the context', () {
    test('has a Dockerfile, the layer and an ignore file, and is named for the arch', () {
      final String context = dvWriteDockerDistroless(_cliSpec(_selfExtracting(_elfHeader(62))), out.path);
      expect(context.split('/').last, 'dartvel-9.9.9-amd64-distroless');
      expect(File('$context/Dockerfile').existsSync(), isTrue);
      expect(File('$context/rootfs.tar').existsSync(), isTrue);
      expect(File('$context/.dockerignore').existsSync(), isTrue);
    });

    test('the Dockerfile has no RUN, so a foreign-arch image needs no emulation', () {
      final String context = dvWriteDockerDistroless(_cliSpec(_selfExtracting(_elfHeader(62))), out.path);
      final String dockerfile = File('$context/Dockerfile').readAsStringSync();
      expect(dockerfile, isNot(matches(RegExp(r'^\s*RUN\b', multiLine: true))));
      expect(dockerfile, contains('ARG BASE=gcr.io/distroless/cc-debian12'));
      expect(dockerfile, contains('FROM \${BASE}'));
      expect(dockerfile, contains('ADD rootfs.tar /'));
      expect(dockerfile, contains('USER 10001:10001'));
      expect(dockerfile, contains('ENV HOME=/home/app'));
      expect(dockerfile, contains('ENTRYPOINT ["/opt/dartvel/bin/dartvel"]'));
      expect(dockerfile, contains('org.opencontainers.image.title="dartvel"'));
      expect(dockerfile, contains('org.opencontainers.image.version="9.9.9"'));
      expect(dockerfile, contains('org.opencontainers.image.licenses="FSL-1.1-MIT"'));
      expect(dockerfile, contains('org.opencontainers.image.url="https://dartvel.dev"'));
      // A command line tool listens on nothing.
      expect(dockerfile, isNot(contains('EXPOSE')));
    });

    test('a healthcheck is never written: the base has no shell or wget to run one', () {
      final String context = dvWriteDockerDistroless(_cliSpec(_selfExtracting(_elfHeader(62))), out.path);
      expect(File('$context/Dockerfile').readAsStringSync(), isNot(contains('HEALTHCHECK')));
    });

    test('building twice gives the same bytes', () {
      final DVPackageSpec spec = _cliSpec(_selfExtracting(_elfHeader(62)));
      final String first = dvWriteDockerDistroless(spec, '${out.path}/a');
      final String second = dvWriteDockerDistroless(spec, '${out.path}/b');
      expect(File('$second/rootfs.tar').readAsBytesSync(), File('$first/rootfs.tar').readAsBytesSync());
      expect(File('$second/Dockerfile').readAsStringSync(), File('$first/Dockerfile').readAsStringSync());
    });

    test('the launcher is pre-extracted: no shell stub in the layer, the ELF is the entrypoint', () {
      final String context = dvWriteDockerDistroless(_cliSpec(_selfExtracting(_elfHeader(62))), out.path);
      final String listing = _tarList('$context/rootfs.tar');
      expect(listing, contains('opt/dartvel/bin/dartvel'));
      expect(listing, contains('opt/dartvel/lib/libdartvel_client.so'));
      expect(listing, matches(RegExp(r'lrwxrwxrwx .*usr/bin/dartvel -> /opt/dartvel/bin/dartvel')));
      final Directory root = Directory('${out.path}/root')..createSync();
      Process.runSync('tar', <String>['-xf', '$context/rootfs.tar', '-C', root.path]);
      final List<int> head = File('${root.path}/opt/dartvel/bin/dartvel').readAsBytesSync();
      expect(utf8.decode(head.take(2).toList(), allowMalformed: true), isNot('#!'));
    });

    test('the home directory belongs to the user the image runs as, not to root', () {
      final String context = dvWriteDockerDistroless(_cliSpec(_selfExtracting(_elfHeader(62))), out.path);
      expect(_tarList('$context/rootfs.tar'), matches(RegExp(r'drwx------ 10001/10001 .* \./home/app/')));
      expect(_tarList('$context/rootfs.tar'), matches(RegExp(r'-rwxr-xr-x 0/0 .* \./opt/dartvel/bin/dartvel')));
    });

    test('an image holding a launcher for the other architecture is refused', () {
      expect(
        () => dvWriteDockerDistroless(_cliSpec(_selfExtracting(_elfHeader(62)), arch: DVLinuxArch.arm64), out.path),
        throwsA(isA<FormatException>().having((e) => e.message, 'message', allOf(contains('arm64'), contains('bin/dartvel')))),
      );
      // And the right one passes.
      expect(
        () => dvWriteDockerDistroless(_cliSpec(_selfExtracting(_elfHeader(183)), arch: DVLinuxArch.arm64), out.path),
        returnsNormally,
      );
    });

    test('a graphical application is refused: an image has no display to give it', () {
      expect(
        () => dvWriteDockerDistroless(helloGuiSpec(), out.path),
        throwsA(isA<FormatException>().having((e) => e.message, 'message', contains('display'))),
      );
    });
  });

  group('a server', () {
    DVPackageSpec server() => DVPackageSpec(
      name: 'shop',
      version: '1.0.0',
      arch: DVLinuxArch.x64,
      maintainer: 'Dartvel Test <test@dartvel.dev>',
      summary: 'A shop',
      description: 'A shop.',
      kind: DVPackageKind.server,
      mainExecutable: '/usr/bin/shop',
      sourceDateEpoch: 1765400000,
      entries: <DVPackageEntry>[
        const DVPackageEntry.directory('/usr'),
        const DVPackageEntry.directory('/usr/bin'),
        DVPackageEntry.generated('/usr/bin/shop', _elfHeader(62), mode: 493),
      ],
    );

    test('listens on 8080 on every address, keeps its data under /data, which it owns', () {
      final String context = dvWriteDockerDistroless(server(), out.path);
      final String dockerfile = File('$context/Dockerfile').readAsStringSync();
      expect(dockerfile, contains('ENV DARTVEL_PORT=8080'));
      expect(dockerfile, contains('ENV DARTVEL_DATA_DIR=/data'));
      expect(dockerfile, contains('EXPOSE 8080'));
      expect(dockerfile, contains('VOLUME ["/data"]'));
      expect(dockerfile, contains('ENTRYPOINT ["/usr/bin/shop"]'));
      expect(dockerfile, contains('dev.dartvel.health-path="/api/health"'));
      expect(_tarList('$context/rootfs.tar'), matches(RegExp(r'drwx------ 10001/10001 .* \./data/')));
    });

    test('the health path can be named, when the app moved its API base', () {
      final String context = dvWriteDockerDistroless(server(), out.path, healthPath: '/v1/health');
      expect(File('$context/Dockerfile').readAsStringSync(), contains('dev.dartvel.health-path="/v1/health"'));
    });

    test('an app that is not a bundle keeps its own executable as the entrypoint (no stub to extract)', () {
      final String context = dvWriteDockerDistroless(server(), out.path);
      expect(_tarList('$context/rootfs.tar'), isNot(contains('opt/')));
    });
  });

  group('built by docker', () {
    final String? real = realReleaseBinary();
    final bool docker = dockerAvailable();
    final bool baseHere = docker &&
        Process.runSync('docker', <String>['image', 'inspect', 'gcr.io/distroless/cc-debian12']).exitCode == 0;

    test('the real Dartvel CLI runs in the image as uid 10001, with no shell around', () {
      if (real == null || !baseHere) {
        markTestSkipped('needs docker, gcr.io/distroless/cc-debian12 and DARTVEL_RELEASE_BINARY');
        return;
      }
      final DVPackageSpec spec = DVPackageSpec(
        name: 'dartvel',
        version: '3.50.4',
        arch: DVLinuxArch.x64,
        maintainer: 'Dartvel Test <test@dartvel.dev>',
        summary: 'Dartvel command line',
        description: 'The command line.',
        license: 'FSL-1.1-MIT',
        kind: DVPackageKind.cli,
        mainExecutable: '/usr/bin/dartvel',
        sourceDateEpoch: 1765400000,
        entries: <DVPackageEntry>[
          const DVPackageEntry.directory('/usr'),
          const DVPackageEntry.directory('/usr/bin'),
          DVPackageEntry.file('/usr/bin/dartvel', source: real, mode: 493),
        ],
      );
      final String context = dvWriteDockerDistroless(spec, out.path);
      final ProcessResult build = Process.runSync('docker', <String>[
        'build', '--platform', 'linux/amd64', '-q', '-t', 'dartvel-docker-test:amd64', context,
      ]);
      expect(build.exitCode, 0, reason: '${build.stderr}');
      addTearDown(() => Process.runSync('docker', <String>['rmi', 'dartvel-docker-test:amd64']));
      final ProcessResult run = Process.runSync('docker', <String>['run', '--rm', 'dartvel-docker-test:amd64', '--version']);
      expect(run.exitCode, 0, reason: '${run.stderr}');
      expect(run.stdout, contains('Dartvel CLI'));
      final ProcessResult who = Process.runSync('docker', <String>[
        'image', 'inspect', 'dartvel-docker-test:amd64', '--format', '{{.Config.User}} {{.Architecture}}',
      ]);
      expect((who.stdout as String).trim(), '10001:10001 amd64');
      final ProcessResult shell = Process.runSync('docker', <String>[
        'run', '--rm', '--entrypoint', '/bin/sh', 'dartvel-docker-test:amd64', '-c', 'true',
      ]);
      expect(shell.exitCode, isNot(0), reason: 'there is no shell in a distroless image');
    }, timeout: const Timeout(Duration(minutes: 5)));

    final bool buildx = docker && Process.runSync('docker', <String>['buildx', 'version']).exitCode == 0;

    test('an arm64 image builds on this amd64 machine with no emulation', () {
      if (!baseHere || !buildx) {
        markTestSkipped('needs docker with buildx and gcr.io/distroless/cc-debian12 (the arm64 base is pulled by the build)');
        return;
      }
      final String context = dvWriteDockerDistroless(
        _cliSpec(_selfExtracting(_elfHeader(183)), arch: DVLinuxArch.arm64),
        out.path,
      );
      final ProcessResult build = Process.runSync('docker', <String>[
        'buildx', 'build', '--platform', 'linux/arm64', '--provenance=false', '--load', '-q', '-t', 'dartvel-docker-test:arm64', context,
      ]);
      expect(build.exitCode, 0, reason: '${build.stderr}');
      addTearDown(() => Process.runSync('docker', <String>['rmi', 'dartvel-docker-test:arm64']));
      final ProcessResult arch = Process.runSync('docker', <String>[
        'image', 'inspect', 'dartvel-docker-test:arm64', '--format', '{{.Architecture}}',
      ]);
      expect((arch.stdout as String).trim(), 'arm64');
    }, timeout: const Timeout(Duration(minutes: 5)));
  });
}
