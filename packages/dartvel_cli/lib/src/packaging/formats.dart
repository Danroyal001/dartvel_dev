/// Every package format `dartvel build <target> --format <name>` can write.
///
/// One entry per format: its name, which build targets it applies to, and the
/// writer, which takes the [DVPackageSpec] every format is built from and
/// returns the path of the artifact it wrote. Adding a format is adding a row
/// here and a file beside this one; nothing else in the build changes.
library;

import 'deb_package.dart';
import 'package_model.dart';
import 'rpm_package.dart';
import 'pacman_package.dart';
import 'apk_package.dart';
import 'appimage_package.dart';
import 'tarball_package.dart';
import 'nix_package.dart';
import 'flatpak_package.dart';
import 'docker_package.dart';
import 'snap_package.dart';

typedef DVPackageWriter = String Function(DVPackageSpec spec, String outputDirectory);

class DVPackageFormat {
  const DVPackageFormat(this.name, this.summary, this.write, {this.architectures = DVLinuxArch.values});

  /// The word `--format` takes.
  final String name;

  /// One line for `--help`.
  final String summary;
  final DVPackageWriter write;

  /// Architectures the format can be written for.
  final List<DVLinuxArch> architectures;
}

/// The formats, in the order `--help` lists them.
final List<DVPackageFormat> dvPackageFormats = <DVPackageFormat>[
  const DVPackageFormat('deb', 'Debian, Ubuntu and derivatives (apt): a .deb.', dvWriteDeb),
  const DVPackageFormat('rpm', 'Fedora, RHEL and clones, Amazon Linux, openSUSE (dnf, yum, zypper): an .rpm.', dvWriteRpm),
  const DVPackageFormat('snap', 'Any distribution with snapd: a classic .snap.', dvWriteSnap),
  const DVPackageFormat('pacman', 'Arch Linux and derivatives: a .pkg.tar.zst (and a PKGBUILD).', dvWritePacman),
  const DVPackageFormat('apk', 'Alpine Linux: an .apk.', dvWriteApk),
  const DVPackageFormat('appimage', 'Any distribution: one runnable .AppImage file.', dvWriteAppImage),
  const DVPackageFormat('tarball', 'Any distribution: a .tar.gz with install.sh and checksums.', dvWriteTarball),
  const DVPackageFormat('nix', 'Nix and NixOS: a flake and derivation.', dvWriteNix),
  const DVPackageFormat('flatpak', 'Any distribution with Flatpak: a manifest and a bundle.', dvWriteFlatpak),
  const DVPackageFormat('docker-distroless', 'An OCI image on distroless.', dvWriteDockerDistroless),
];

/// The format named [name], or null.
DVPackageFormat? dvPackageFormat(String name) {
  for (final DVPackageFormat format in dvPackageFormats) {
    if (format.name == name) return format;
  }
  return null;
}

/// The names `--format` accepts for a Linux package.
List<String> dvPackageFormatNames() => <String>[for (final DVPackageFormat f in dvPackageFormats) f.name];
