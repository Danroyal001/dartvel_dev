/// What every Linux package format is built from.
///
/// `dartvel build linux --format deb|snap|rpm` (and `web-server`) stage the
/// built application as a [DVPackageSpec]: who it is, what it installs and what
/// it needs. Each format writer takes the same spec, so a fact (the version,
/// the licence, the architecture) is decided once and cannot differ between a
/// .deb and an .rpm of the same release. Arch (pacman) and Alpine (apk) are the
/// next writers; they need nothing here that is not already here.
///
/// Imports only `dart:` libraries, so `dart tool/ci/<name>.dart` can use it
/// without resolving a package.
library;

import 'dart:io';

/// The CPU architectures a Linux package is built for, named as Dartvel names
/// them (`--arch x64|arm64`, the same words `dartvel build` already uses).
enum DVLinuxArch {
  x64('x64', deb: 'amd64', rpm: 'x86_64', snap: 'amd64'),
  arm64('arm64', deb: 'arm64', rpm: 'aarch64', snap: 'arm64');

  const DVLinuxArch(this.cli, {required this.deb, required this.rpm, required this.snap});

  /// The word `--arch` takes.
  final String cli;

  /// Debian's name for it.
  final String deb;

  /// RPM's name for it (`%{_arch}`).
  final String rpm;

  /// Snap's name for it.
  final String snap;

  /// Accepts the spellings people reach for: `x64`, `x86_64`, `amd64`, `arm64`,
  /// `aarch64`. Null for anything else.
  static DVLinuxArch? parse(String? text) => switch (text?.trim().toLowerCase()) {
    'x64' || 'x86_64' || 'amd64' => x64,
    'arm64' || 'aarch64' => arm64,
    _ => null,
  };

  /// The architecture this Dart VM runs on.
  static DVLinuxArch get host {
    final String version = Platform.version;
    return version.contains('arm64') || version.contains('aarch64') ? arm64 : x64;
  }
}

/// What the application is, which decides what a format adds around it: a
/// launcher entry and an icon (gui), a service (server) or nothing (cli).
enum DVPackageKind { cli, server, gui }

enum DVEntryKind { file, directory, symlink }

/// One thing a package puts on the installed system.
class DVPackageEntry {
  /// A regular file copied from [source] on the build machine.
  const DVPackageEntry.file(this.path, {required String this.source, this.mode = 420})
    : kind = DVEntryKind.file,
      linkTarget = null,
      bytes = null;

  /// A regular file whose content is [bytes] (a generated .desktop, a
  /// copyright file).
  const DVPackageEntry.generated(this.path, List<int> this.bytes, {this.mode = 420})
    : kind = DVEntryKind.file,
      linkTarget = null,
      source = null;

  const DVPackageEntry.directory(this.path, {this.mode = 493})
    : kind = DVEntryKind.directory,
      linkTarget = null,
      source = null,
      bytes = null;

  const DVPackageEntry.symlink(this.path, String this.linkTarget)
    : kind = DVEntryKind.symlink,
      mode = 511,
      source = null,
      bytes = null;

  /// Absolute install path, such as `/usr/bin/dartvel`. Never ends in `/`.
  final String path;
  final DVEntryKind kind;

  /// Permission bits as a number (0755 is 493, 0644 is 420).
  final int mode;

  /// The build-machine file a [DVEntryKind.file] is read from, or null.
  final String? source;

  /// The content of a generated file, or null.
  final List<int>? bytes;

  /// Where a [DVEntryKind.symlink] points.
  final String? linkTarget;

  /// The file's content, from [bytes] or read from [source].
  List<int> read() => bytes ?? File(source!).readAsBytesSync();

  /// How many bytes it occupies once installed.
  int get size => kind == DVEntryKind.file ? (bytes?.length ?? File(source!).lengthSync()) : 0;
}

/// What the built binaries need from the system they are installed on:
/// the shared libraries they link and the newest glibc symbol version they use
/// (see `elf_needs.dart`). Formats turn this into their own requirement syntax.
class DVElfNeeds {
  const DVElfNeeds({required this.sonames, required this.glibcFloor});

  /// Sonames the binaries load that the package does not carry itself,
  /// such as `libgtk-3.so.0`. Sorted.
  final List<String> sonames;

  /// The newest `GLIBC_x.y` any binary uses, as `x.y`, or null when none uses glibc.
  final String? glibcFloor;
}

/// A package, described once for every format.
class DVPackageSpec {
  const DVPackageSpec({
    required this.name,
    required this.version,
    required this.arch,
    required this.maintainer,
    required this.summary,
    required this.description,
    required this.entries,
    this.release = 1,
    this.homepage,
    this.license,
    this.needs = const DVElfNeeds(sonames: <String>[], glibcFloor: null),
    this.extraDepends = const <String>[],
    this.suggests = const <String>[],
    this.section = 'devel',
    this.sourceDateEpoch,
    this.kind = DVPackageKind.cli,
    this.mainExecutable,
    this.desktopFile,
    this.iconFile,
    this.appId,
  });

  /// Lowercase letters, digits and `-`, `+`, `.`; starts with a letter or digit.
  final String name;

  /// The upstream version as the project writes it (`3.50.4`, `3.51.0-beta.1`).
  /// Each format maps it to its own ordering rules.
  final String version;

  /// Packaging revision of the same upstream version; bump it to republish a
  /// packaging fix without a new upstream release.
  final int release;
  final DVLinuxArch arch;

  /// `Name <address>`.
  final String maintainer;

  /// One line, no trailing full stop.
  final String summary;

  /// Plain paragraphs separated by a blank line.
  final String description;
  final String? homepage;

  /// SPDX expression, such as `FSL-1.1-MIT`.
  final String? license;

  /// Everything it installs, parents before children.
  final List<DVPackageEntry> entries;

  /// Libraries and glibc it needs, from the binaries themselves.
  final DVElfNeeds needs;

  /// Dependencies the project declared by hand (`dartvel.package.depends`),
  /// as Debian package names. The rpm writer maps what it can and refuses the rest.
  final List<String> extraDepends;

  /// Programs that help but are not needed.
  final List<String> suggests;

  /// Debian section / RPM group.
  final String section;

  /// Fixed modification time for every file (seconds), so building twice gives
  /// the same bytes. Defaults to the build time when null.
  final int? sourceDateEpoch;

  /// What the application is.
  final DVPackageKind kind;

  /// Install path of the program a user starts (`/usr/bin/dartvel`, or the
  /// executable inside `/usr/lib/<name>/`). Null only for a package with no program.
  final String? mainExecutable;

  /// Install path of the launcher entry (`/usr/share/applications/<id>.desktop`), for a gui application.
  final String? desktopFile;

  /// Install path of the icon (a 256 px PNG or an SVG), for a gui application.
  final String? iconFile;

  /// Reverse-DNS application id (`dev.dartvel.Shop`) for formats that need one (Flatpak, AppStream).
  final String? appId;

  /// Total installed size in bytes.
  int get installedSize => entries.fold(0, (int sum, DVPackageEntry e) => sum + e.size);
}
