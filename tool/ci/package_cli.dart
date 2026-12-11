/// Packages the Dartvel CLI release binaries in every Linux format.
///
///     dart tool/ci/package_cli.dart --version 3.50.4 --assets dist --out dist/packages
///
/// Reads `dartvel-linux-amd64` and `dartvel-linux-arm64` from --assets (the
/// files a GitHub release carries), checks each against `SHA256SUMS`, and
/// writes one package per format and architecture to `<out>/<format>/`. This
/// is `dartvel build linux --format <name>` pointed at the CLI itself: the
/// same writers, the same spec, so the CLI is packaged by the code every
/// Dartvel app is packaged by.
///
/// The release binary is a self-extracting launcher; what the CLI needs from
/// the system (glibc, libgcc_s) is read from the bundle inside it. A binary
/// whose bundle is for another architecture than its name says is refused for
/// that architecture, and the run says so and exits non-zero.
///
/// Imports `dart:` libraries and the packaging library only.
library;

import 'dart:io';

import '../../packages/dartvel_cli/lib/src/packaging/elf_needs.dart';
import '../../packages/dartvel_cli/lib/src/packaging/formats.dart';
import '../../packages/dartvel_cli/lib/src/packaging/flatpak_package.dart' show dvWriteFlatpak;
import '../../packages/dartvel_cli/lib/src/packaging/linux_package.dart';
import '../../packages/dartvel_cli/lib/src/packaging/nix_package.dart' show dvWriteNix;
import '../../packages/dartvel_cli/lib/src/packaging/package_model.dart';

const String _description =
    'Dartvel is a batteries-included, AI-native full-stack application platform built around Flutter. '
    'This package is its command line: create, build, run and deploy Dartvel apps.\n\n'
    'Running the command does not need Flutter or Dart. Building an app does need Flutter, '
    'for whichever target you build; Dartvel installs the toolchains it needs under ~/.dartvel '
    'when you ask it to.';

/// Where the archive starts in the self-extracting launcher: the launcher
/// says `tail -n +N "$0" | tar -xzf -`.
int stubPayloadLine(String stub) {
  final RegExpMatch? match = RegExp(r'tail -n \+(\d+) "\$0"').firstMatch(stub);
  if (match == null) {
    throw const FormatException('The release binary is not the self-extracting launcher this tool knows (no tail -n +N on the file itself).');
  }
  return int.parse(match[1]!);
}

/// Extracts the bundle the launcher carries into [target] and returns its ELF files.
List<String> extractBundle(File launcher, Directory target) {
  final String head = String.fromCharCodes(launcher.openSync().readSync(4096));
  final int line = stubPayloadLine(head);
  final ProcessResult result = Process.runSync('sh', <String>[
    '-c',
    'tail -n +$line "\$1" | tar -xzf - -C "\$2"',
    'sh',
    launcher.path,
    target.path,
  ]);
  if (result.exitCode != 0) throw FormatException('Could not unpack ${launcher.path}: ${result.stderr}');
  return <String>[
    for (final FileSystemEntity e in target.listSync(recursive: true))
      if (e is File && dvReadElf(e.path) != null) e.path,
  ];
}

String _sha256(String path) {
  final ProcessResult result = Process.runSync('sha256sum', <String>[path]);
  if (result.exitCode != 0) throw StateError('sha256sum failed for $path');
  return (result.stdout as String).split(' ').first;
}

int main(List<String> arguments) {
  String? version;
  String assets = 'dist';
  String out = 'dist/packages';
  String license = 'LICENSE';
  List<String>? only;
  for (int i = 0; i < arguments.length; i++) {
    switch (arguments[i]) {
      case '--version':
        version = arguments[++i].replaceFirst(RegExp('^v'), '');
      case '--assets':
        assets = arguments[++i];
      case '--out':
        out = arguments[++i];
      case '--license-file':
        license = arguments[++i];
      case '--formats':
        only = arguments[++i].split(',');
      default:
        stderr.writeln('unknown argument ${arguments[i]}');
        return 2;
    }
  }
  if (version == null) {
    stderr.writeln('usage: package_cli.dart --version X.Y.Z [--assets dir] [--out dir] [--formats deb,rpm,...] [--license-file path]');
    return 2;
  }
  final File sums = File('$assets/SHA256SUMS');
  if (!sums.existsSync()) {
    stderr.writeln('$assets/SHA256SUMS is not there; packages are only built from a verified release.');
    return 1;
  }
  final Map<String, String> digests = <String, String>{
    for (final String line in sums.readAsLinesSync())
      if (RegExp(r'^([0-9a-f]{64})\s+\*?(\S+)$').firstMatch(line.trim()) case final RegExpMatch m) m[2]!: m[1]!,
  };
  final List<String> formats = only ?? <String>[
    for (final String name in dvPackageFormatNames())
      name,
  ];
  final DVPackageConfig config = DVPackageConfig(
    name: 'dartvel',
    version: version,
    description: _description,
    summary: 'Dartvel command line',
    maintainer: 'Daniel Effiong <danroyaleffiong@gmail.com>',
    homepage: 'https://dartvel.dev',
    license: 'FSL-1.1-MIT',
    // The launcher unpacks its bundle with tar and gzip on first run; a minimal
    // image (Amazon Linux's) has no tar.
    depends: const <String>['tar', 'gzip'],
    suggests: const <String>['git', 'build-essential', 'clang', 'cmake', 'ninja-build', 'pkg-config', 'libgtk-3-dev'],
  );

  final List<String> failures = <String>[];
  final List<String> built = <String>[];
  for (final DVLinuxArch arch in DVLinuxArch.values) {
    final String asset = 'dartvel-linux-${arch.deb}';
    final File binary = File('$assets/$asset');
    if (!binary.existsSync()) {
      failures.add('$asset: not in $assets');
      continue;
    }
    if (digests[asset] != _sha256(binary.path)) {
      failures.add('$asset: does not match SHA256SUMS; refusing to package it');
      continue;
    }
    final Directory work = Directory.systemTemp.createTempSync('dartvel_cli_pkg');
    try {
      final List<String> elves = extractBundle(binary, work);
      final List<String> wrong = dvWrongArchitecture(elves, arch);
      if (wrong.isNotEmpty) {
        failures.add(
          '$asset: the bundle inside it is not ${arch.cli}: ${wrong.map((String p) => p.split('/').last).join(', ')} '
          '(machine ${dvReadElf(wrong.first)?.machine}). Not packaged for ${arch.cli}; the release must be rebuilt on a ${arch.cli} machine.',
        );
        continue;
      }
      DVPackageSpec spec = dvPlanBinaryPackage(
        config: config,
        binaryPath: binary.path,
        kind: DVPackageKind.cli,
        arch: arch,
        needsFrom: elves,
        commandName: 'dartvel',
        sourceDateEpoch: int.tryParse(Platform.environment['SOURCE_DATE_EPOCH'] ?? '') ?? binary.lastModifiedSync().millisecondsSinceEpoch ~/ 1000,
      );
      final File licenseFile = File(license);
      if (licenseFile.existsSync()) {
        spec = DVPackageSpec(
          name: spec.name,
          version: spec.version,
          release: spec.release,
          arch: spec.arch,
          maintainer: spec.maintainer,
          summary: spec.summary,
          description: spec.description,
          homepage: spec.homepage,
          license: spec.license,
          needs: spec.needs,
          extraDepends: spec.extraDepends,
          suggests: spec.suggests,
          section: spec.section,
          sourceDateEpoch: spec.sourceDateEpoch,
          kind: spec.kind,
          mainExecutable: spec.mainExecutable,
          entries: dvWithParentDirectories(<DVPackageEntry>[
            ...spec.entries,
            DVPackageEntry.file('/usr/share/doc/dartvel/LICENSE', source: licenseFile.path),
          ]),
        );
      }
      for (final String name in formats) {
        final DVPackageFormat? format = dvPackageFormat(name);
        if (format == null) {
          failures.add('--formats $name: no such format');
          continue;
        }
        try {
          // The Nix flake downloads its payload from the download site, so its sources.json
          // carries the address the payload is published at (tool/ci/dl_repository.dart).
          final String path = name == 'nix'
              ? dvWriteNix(spec, '$out/$name', urlBase: 'https://dl.dartvel.dev/releases/v$version')
              // The CLI is a command line tool, which Flatpak refuses unless asked (docs/packaging/flatpak.md):
              // ours gets the home folder and the network, on the freedesktop runtime.
              : name == 'flatpak'
                  ? dvWriteFlatpak(_withAppId(spec, 'dev.dartvel.Dartvel'), '$out/$name', allowCommandLine: true)
                  : format.write(spec, '$out/$name');
          built.add(path);
          stdout.writeln('built $path');
        } on Object catch (error) {
          failures.add('${arch.cli} $name: $error');
        }
      }
    } finally {
      work.deleteSync(recursive: true);
    }
  }
  stdout.writeln('\n${built.length} package(s) written.');
  for (final String failure in failures) {
    stderr.writeln('NOT BUILT  $failure');
  }
  return failures.isEmpty ? 0 : 1;
}

/// [spec] with an application id, which only the Flatpak needs: the other
/// formats are written from the spec as it was, so an id here would change them
/// (an AppImage grows an AppStream file when it has one).
DVPackageSpec _withAppId(DVPackageSpec spec, String appId) => DVPackageSpec(
      name: spec.name,
      version: spec.version,
      release: spec.release,
      arch: spec.arch,
      maintainer: spec.maintainer,
      summary: spec.summary,
      description: spec.description,
      homepage: spec.homepage,
      license: spec.license,
      needs: spec.needs,
      extraDepends: spec.extraDepends,
      suggests: spec.suggests,
      section: spec.section,
      sourceDateEpoch: spec.sourceDateEpoch,
      kind: spec.kind,
      mainExecutable: spec.mainExecutable,
      desktopFile: spec.desktopFile,
      iconFile: spec.iconFile,
      entries: spec.entries,
      appId: appId,
    );
