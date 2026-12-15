/// `dartvel build linux --format deb|rpm|snap|...` and the same on
/// `web-server`: reads the project, plans the package from what the build
/// wrote, and runs the format's writer.
///
/// The packaging itself is in `src/packaging/` (imports only `dart:`); this is
/// the part that knows about a Dartvel project.
library;

import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

import '../config/dartvel_section.dart';
import 'server_binary.dart' show dvHostServerLibrary, dvLocateServerLibrary;
import '../packaging/deb_package.dart' show dvDebName;
import '../packaging/formats.dart';
import '../packaging/linux_package.dart';
import '../packaging/package_model.dart';

/// Whether [format] is one of the Linux package formats.
bool dvIsLinuxPackageFormat(String? format) => format != null && dvPackageFormat(format) != null;

/// Why `--format [format]` cannot be built here, or null.
///
/// Refused before anything is generated: a build that cannot finish is never
/// started. [requestedArch] is what `--arch` said (null when it was not
/// given); nothing here cross-compiles (a Flutter Linux build and the server
/// binary's native library are both built for the machine they run on), so an
/// architecture other than [host] is a build for another machine.
String? dvLinuxPackageProblem({
  required String platform,
  required String? format,
  required String? requestedArch,
  required String profile,
  required DVLinuxArch host,
}) {
  if (!dvIsLinuxPackageFormat(format)) return null;
  if (platform != 'linux' && platform != 'web-server') {
    return '--format $format is a Linux package: build it with dartvel build linux --format $format '
        '(a desktop app) or dartvel build web-server --format $format (a server).';
  }
  if (profile != 'release') {
    return '--format $format packages a release build. Leave --profile at release: '
        'a $profile build installed from a package would ship a debug app.';
  }
  if (requestedArch != null) {
    final DVLinuxArch? arch = DVLinuxArch.parse(requestedArch);
    if (arch == null) {
      return '--arch $requestedArch is not a Linux package architecture; use x64 or arm64.';
    }
    if (arch != host) {
      return '--arch ${arch.cli} was asked for on a ${host.cli} machine. A Linux bundle and the server '
          "binary's native library are built for the machine they are built on, so build the "
          '${arch.cli} package on a ${arch.cli} machine (or with --cloud).';
    }
  }
  return null;
}

/// What [dvBuildLinuxPackage] made.
class DVLinuxPackageResult {
  const DVLinuxPackageResult.built(String this.path) : problem = null;
  const DVLinuxPackageResult.failed(String this.problem) : path = null;

  /// The artifact, or null.
  final String? path;

  /// Why there is none.
  final String? problem;
}

/// Packages what `dartvel build <platform>` just wrote, as [format], into
/// `build/packages/`.
DVLinuxPackageResult dvBuildLinuxPackage({
  required String root,
  required String platform,
  required String format,
  required DVLinuxArch arch,
  String? buildName,
  String? serverLibrary,
}) {
  final DVPackageFormat? writer = dvPackageFormat(format);
  if (writer == null) {
    return DVLinuxPackageResult.failed('--format $format is not a package format (${dvPackageFormatNames().join(', ')}).');
  }
  try {
    final File pubspecFile = File(p.join(root, 'pubspec.yaml'));
    final Object? document = loadYaml(pubspecFile.readAsStringSync());
    if (document is! Map) return const DVLinuxPackageResult.failed('pubspec.yaml is not a map.');
    final DVPackageConfig config = dvPackageConfigOf(
      pubspec: _plain(document),
      dartvel: dvDartvelSection(root).values,
      buildName: buildName,
    );
    final int epoch = _epochOf(root);
    final DVPackageSpec spec;
    if (platform == 'linux') {
      final String bundle = p.join(root, 'build', 'linux', arch.cli, 'release', 'bundle');
      if (!Directory(bundle).existsSync()) {
        return DVLinuxPackageResult.failed('There is no $bundle: run dartvel build linux first.');
      }
      spec = dvPlanBundlePackage(
        config: config,
        bundleDirectory: bundle,
        executableName: config.name,
        arch: arch,
        sourceDateEpoch: epoch,
      );
    } else {
      final String binary = p.join(root, 'build', 'server');
      if (!File(binary).existsSync()) {
        return const DVLinuxPackageResult.failed(
          'There is no build/server: the web-server build did not write the executable (see the warning above it).',
        );
      }
      // The server carries dartvel_shelf's native library inside itself and
      // writes it out at start, so no ELF header of build/server names what it
      // needs: the library's own needs (glibc 2.34, libgcc_s) are the package's.
      // Read from the library the build used, never assumed.
      String? library = serverLibrary;
      if (library == null) {
        final host = dvHostServerLibrary();
        final found = dvLocateServerLibrary(root, subdir: host.subdir, name: host.name);
        if (found.file == null) {
          return DVLinuxPackageResult.failed(
            "Cannot tell what the server's native library needs, so its dependencies would be a guess: ${found.problem}",
          );
        }
        library = found.file!.path;
      }
      spec = dvPlanBinaryPackage(
        config: config,
        binaryPath: binary,
        kind: DVPackageKind.server,
        arch: arch,
        needsFrom: <String>[binary, library],
        sourceDateEpoch: epoch,
      );
    }
    if (!writer.architectures.contains(arch)) {
      return DVLinuxPackageResult.failed('--format $format is not written for ${arch.cli} yet.');
    }
    final String path = writer.write(spec, p.join(root, 'build', 'packages'));
    return DVLinuxPackageResult.built(path);
  } on FormatException catch (error) {
    return DVLinuxPackageResult.failed(error.message);
  } on UnimplementedError catch (error) {
    return DVLinuxPackageResult.failed('${error.message}');
  } on FileSystemException catch (error) {
    return DVLinuxPackageResult.failed('${error.message}: ${error.path}');
  }
}

/// The pubspec's own modification time as the packages' fixed time, so
/// packaging the same build twice writes the same bytes. `SOURCE_DATE_EPOCH`
/// wins when set, as reproducible-builds tooling expects.
int _epochOf(String root) {
  final String? fromEnvironment = Platform.environment['SOURCE_DATE_EPOCH'];
  final int? parsed = fromEnvironment == null ? null : int.tryParse(fromEnvironment);
  if (parsed != null) return parsed;
  return File(p.join(root, 'pubspec.yaml')).lastModifiedSync().millisecondsSinceEpoch ~/ 1000;
}

Map<Object?, Object?> _plain(Map<Object?, Object?> map) => <Object?, Object?>{
  for (final MapEntry<Object?, Object?> e in map.entries) e.key: _plainValue(e.value),
};

Object? _plainValue(Object? value) {
  if (value is Map) return _plain(value.cast<Object?, Object?>());
  if (value is List) return <Object?>[for (final Object? item in value) _plainValue(item)];
  return value;
}

/// The package name a format derives for [pubspecName] (Debian's rules, which
/// are the strictest of them).
String dvLinuxPackageName(String pubspecName) => dvDebName(pubspecName.toLowerCase().replaceAll('_', '-'));
