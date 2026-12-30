/// Writes the AUR package for a release: `PKGBUILD` and `.SRCINFO` for
/// `dartvel-bin`.
///
///     dart tool/ci/aur_package.dart <version> <SHA256SUMS> <LICENSE> <output directory>
///         [--release N] [--arch x86_64,aarch64]
///
/// The AUR holds recipes, not binaries: `yay -S dartvel-bin` downloads the
/// release binary from GitHub on the user's machine, checks it against the
/// digest written here and packages it. So the digests come from the release's
/// own SHA256SUMS, the same file the Homebrew formula and the npm launcher
/// read, and an architecture the release does not carry is refused rather than
/// dropped.
///
/// Arch has no standard identifier for the Functional Source License, so the
/// package declares `LicenseRef-FSL-1.1-MIT` and installs the licence text at
/// the tag into `/usr/share/licenses/dartvel-bin/`, which is what Arch asks of
/// any licence its `licenses` package does not carry.
///
/// Imports only `dart:` libraries (and the packaging library, which does too).
// ignore_for_file: avoid_relative_lib_imports
library;

import 'dart:io';

import '../../packages/dartvel_cli/lib/src/packaging/pacman_package.dart' show dvPacmanVersion, dvSha256Hex;

const String _repository = 'https://github.com/Danroyal001/dartvel_dev';
const String _rawRepository = 'https://raw.githubusercontent.com/Danroyal001/dartvel_dev';
const String _description =
    'Dartvel command line: a full-stack platform for Flutter (prebuilt release binary)';
const String _maintainer = 'SigmaDev Digital Ltd <danroyaleffiong@gmail.com>';

/// Arch architecture to the release asset that holds its binary.
const Map<String, String> aurAssets = <String, String>{
  'x86_64': 'dartvel-linux-amd64',
  'aarch64': 'dartvel-linux-arm64',
};

/// What a recipe is written from.
class AurRelease {
  const AurRelease({
    required this.version,
    required this.sha256ByArchitecture,
    required this.licenseSha256,
    this.release = 1,
  });

  /// The release as tagged, without the leading `v` (`3.50.4`).
  final String version;

  /// `pkgrel`: bump it to republish the recipe for the same release.
  final int release;

  /// SHA-256 of each architecture's release asset, by Arch architecture.
  final Map<String, String> sha256ByArchitecture;

  /// SHA-256 of the LICENSE file at the release tag.
  final String licenseSha256;

  List<String> get architectures => sha256ByArchitecture.keys.toList();

  String get pkgver => dvPacmanVersion(version);
}

/// The digests of [architectures] from a `sha256sum` file. Each architecture's
/// asset must be in it with a 64-hex-digit digest.
Map<String, String> parseSha256Sums(String text, {required List<String> architectures}) {
  final Map<String, String> byAsset = <String, String>{};
  for (final String line in text.split('\n')) {
    final RegExpMatch? match = RegExp(r'^(\S+)\s+\*?(\S+)$').firstMatch(line.trim());
    if (match != null) byAsset[match.group(2)!] = match.group(1)!;
  }
  final Map<String, String> result = <String, String>{};
  for (final String architecture in architectures) {
    final String? asset = aurAssets[architecture];
    if (asset == null) throw FormatException('Arch architecture "$architecture" has no Dartvel release binary.');
    final String? digest = byAsset[asset];
    if (digest == null) {
      throw FormatException('SHA256SUMS does not list $asset, which the $architecture package needs.');
    }
    if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(digest)) {
      throw FormatException('The digest for $asset is not 64 hexadecimal digits.');
    }
    result[architecture] = digest;
  }
  return result;
}

String _sourceUrl(String architecture, {required String tag}) =>
    '$_repository/releases/download/v$tag/${aurAssets[architecture]}';

/// The `PKGBUILD`.
String aurPkgbuild(AurRelease release) {
  final List<String> arches = release.architectures;
  final StringBuffer out = StringBuffer()
    ..writeln('# Maintainer: $_maintainer')
    ..writeln('# Written by tool/ci/aur_package.dart from the v${release.version} release; do not edit by hand.')
    ..writeln('pkgname=dartvel-bin')
    ..writeln('_tag=${release.version}')
    ..writeln('pkgver=${release.pkgver}')
    ..writeln('pkgrel=${release.release}')
    ..writeln("pkgdesc='$_description'")
    ..writeln('arch=(${arches.map((String a) => "'$a'").join(' ')})')
    ..writeln("url='https://dartvel.dev'")
    ..writeln("license=('LicenseRef-FSL-1.1-MIT')")
    ..writeln("depends=('glibc>=2.34' 'gcc-libs')")
    ..writeln("provides=('dartvel')")
    ..writeln("conflicts=('dartvel')")
    ..writeln("options=('!strip' '!debug')")
    ..writeln('source=("LICENSE-\$pkgver::$_rawRepository/v\${_tag}/LICENSE")')
    ..writeln("sha256sums=('${release.licenseSha256}')");
  for (final String arch in arches) {
    out
      ..writeln(
        'source_$arch=("dartvel-\$pkgver-$arch::$_repository/releases/download/v\${_tag}/${aurAssets[arch]}")',
      )
      ..writeln("sha256sums_$arch=('${release.sha256ByArchitecture[arch]}')");
  }
  out
    ..writeln()
    ..writeln('package() {')
    ..writeln(r'  install -Dm755 "$srcdir/dartvel-$pkgver-$CARCH" "$pkgdir/usr/bin/dartvel"')
    ..writeln(r'  install -Dm644 "$srcdir/LICENSE-$pkgver" "$pkgdir/usr/share/licenses/$pkgname/LICENSE"')
    ..writeln('}');
  return out.toString();
}

/// The `.SRCINFO`, the same facts with the variables expanded, which the AUR
/// reads instead of running the PKGBUILD.
String aurSrcinfo(AurRelease release) {
  final String tag = release.version;
  final StringBuffer out = StringBuffer()
    ..writeln('pkgbase = dartvel-bin')
    ..writeln('\tpkgdesc = $_description')
    ..writeln('\tpkgver = ${release.pkgver}')
    ..writeln('\tpkgrel = ${release.release}')
    ..writeln('\turl = https://dartvel.dev');
  for (final String arch in release.architectures) {
    out.writeln('\tarch = $arch');
  }
  out
    ..writeln('\tlicense = LicenseRef-FSL-1.1-MIT')
    ..writeln('\tdepends = glibc>=2.34')
    ..writeln('\tdepends = gcc-libs')
    ..writeln('\tprovides = dartvel')
    ..writeln('\tconflicts = dartvel')
    ..writeln('\toptions = !strip')
    ..writeln('\toptions = !debug')
    ..writeln('\tsource = LICENSE-${release.pkgver}::$_rawRepository/v$tag/LICENSE')
    ..writeln('\tsha256sums = ${release.licenseSha256}');
  for (final String arch in release.architectures) {
    out
      ..writeln('\tsource_$arch = dartvel-${release.pkgver}-$arch::${_sourceUrl(arch, tag: tag)}')
      ..writeln('\tsha256sums_$arch = ${release.sha256ByArchitecture[arch]}');
  }
  out
    ..writeln()
    ..writeln('pkgname = dartvel-bin');
  return out.toString();
}

/// SHA-256 of the file at [path], as hex.
String sha256OfFile(String path) => dvSha256Hex(File(path).readAsBytesSync());

void main(List<String> arguments) => exitCode = _run(arguments);

int _run(List<String> arguments) {
  final List<String> positional = <String>[];
  int release = 1;
  List<String> architectures = aurAssets.keys.toList();
  for (int i = 0; i < arguments.length; i++) {
    switch (arguments[i]) {
      case '--release':
        release = int.parse(arguments[++i]);
      case '--arch':
        architectures = arguments[++i].split(',');
      default:
        positional.add(arguments[i]);
    }
  }
  if (positional.length != 4) {
    stderr.writeln(
      'usage: aur_package.dart <version> <SHA256SUMS> <LICENSE> <output directory> [--release N] [--arch x86_64,aarch64]',
    );
    return 2;
  }
  final File sums = File(positional[1]);
  final File license = File(positional[2]);
  if (!sums.existsSync() || !license.existsSync()) {
    stderr.writeln('${sums.existsSync() ? license.path : sums.path} is not there');
    return 1;
  }
  final AurRelease recipe;
  try {
    recipe = AurRelease(
      version: positional[0].replaceFirst(RegExp(r'^v'), ''),
      release: release,
      sha256ByArchitecture: parseSha256Sums(sums.readAsStringSync(), architectures: architectures),
      licenseSha256: sha256OfFile(license.path),
    );
  } on FormatException catch (error) {
    stderr.writeln(error.message);
    return 1;
  }
  final Directory output = Directory(positional[3])..createSync(recursive: true);
  File('${output.path}/PKGBUILD').writeAsStringSync(aurPkgbuild(recipe));
  File('${output.path}/.SRCINFO').writeAsStringSync(aurSrcinfo(recipe));
  stdout.writeln('Wrote ${output.path}/PKGBUILD and .SRCINFO for dartvel-bin ${recipe.pkgver}-${recipe.release}.');
  return 0;
}
