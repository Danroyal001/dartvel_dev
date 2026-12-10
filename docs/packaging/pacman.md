# Arch Linux: `--format pacman` and the AUR

`dartvel build linux --format pacman` (and `dartvel build web-server --format pacman`)
writes `<name>-<version>-<release>-<arch>.pkg.tar.zst` for Arch Linux and its
derivatives (Manjaro, EndeavourOS, Garuda, Arch Linux ARM). `--arch x64` gives
`x86_64`, `--arch arm64` gives `aarch64`.

The writer is `packages/dartvel_cli/lib/src/packaging/pacman_package.dart`. It
needs no makepkg and no Arch install: it writes the tar itself, and compresses
it with the `zstd` program (falling back to `xz`, which pacman installs the same
way, when only that exists; with neither the build stops and says so).

## What is in the package

- `.PKGINFO`: name, version, description, URL, build date, packager, installed
  size, architecture, licence and `depend` lines.
- `.BUILDINFO`: the minimum pacman tooling reads.
- `.MTREE`: a gzipped mtree with each file's mode, size, MD5 and SHA-256. It is
  what `pacman -Qk` and `pacman -Qkk` check an installed package against.
- The files, owned by root, every time set to `SOURCE_DATE_EPOCH`-style fixed
  time, so building twice gives the same bytes.

### Version

`3.50.4` is pacman version `3.50.4-1` (the second number is the packaging
release; bump it to republish a fix without a new upstream release). Pacman
versions have no hyphen, so a pre-release `3.51.0-beta.1` is written
`3.51.0beta.1`, which pacman's `vercmp` orders below `3.51.0` (checked, see
below), and `3.50.10` orders above `3.50.9`.

### Dependencies

Read from the ELF files the package carries, never guessed: `glibc>=<newest
GLIBC symbol version used>` and one Arch package per library the binaries link
(`libgcc_s.so.1` is `gcc-libs`, `libgtk-3.so.0` is `gtk3`, and so on; the table
is `dvPacmanLibraryPackages`). A library missing from the table stops the build
naming it, so the author can declare it under `dartvel.package.depends` or
bundle it. Hand-declared dependencies are Debian names and are translated; one
Dartvel does not know is refused rather than passed through.

### Licence

Arch has no standard identifier for the Functional Source License. The package
declares `LicenseRef-FSL-1.1-MIT`, and Arch expects the licence text to travel
in the package at `/usr/share/licenses/<name>/LICENSE`: the package planner
adds that entry; the writer writes whatever entries it is given.

## Install and update

From our own repository (signed with the same key as the other repositories;
see `docs/linux-package-repositories.md`):

    sudo pacman-key --recv-keys <fingerprint>   # or --add dartvel.asc
    sudo pacman-key --lsign-key <fingerprint>
    # /etc/pacman.conf
    [dartvel]
    SigLevel = Required DatabaseOptional
    Server = https://arch.dartvel.dev/$arch
    sudo pacman -Syu dartvel

Directly from a file: `sudo pacman -U dartvel-3.50.4-1-x86_64.pkg.tar.zst`.
An update is `sudo pacman -Syu`.

## The AUR

`dartvel-bin` is a recipe, not a binary: `yay -S dartvel-bin` downloads the
release binary from GitHub on the user's machine, checks its SHA-256 against
the digest in the PKGBUILD and packages it.

- `dart tool/ci/aur_package.dart <version> <SHA256SUMS> <LICENSE> <outdir>
  [--arch x86_64,aarch64] [--release N]` writes `PKGBUILD` and `.SRCINFO` from
  the release's own `SHA256SUMS` (an architecture the release does not carry is
  refused) and the LICENSE file at the tag.
- `tool/ci/aur_publish.sh <version> [--dry-run]` fetches those two files for the
  tag, writes the recipe, commits it to
  `ssh://aur@aur.archlinux.org/dartvel-bin.git` as Danroyal001 and pushes.
  `--dry-run` prints the two files and stops; it needs no account.
- **Account gate.** A real run needs an AUR account with an SSH public key
  registered at https://aur.archlinux.org/register, and the private key's path
  as `AUR_SSH_KEY_FILE` in `~/.config/agent-secrets.env`. No such account or key
  exists on this server today (no `AUR_*` entry, no AUR key in `~/.ssh`), so the
  script stops with that message and exit code 3, and pushes nothing.

## Verified, and not

Verified in a clean `archlinux:latest` container (run for real, in the test
suite and by hand):

- `pacman -U` of a package from the writer installs, the program runs,
  `pacman -Q`, `-Qi`, `-Ql` read it, `pacman -Qkk` reports every file intact
  (8 of 8, 0 altered, so the MTREE agrees with the files), an upgrade with
  `pacman -U` of a higher version works, and `pacman -R` removes it all.
- The real Dartvel CLI release binary (v3.50.4 amd64) packaged by the writer
  installs, `dartvel --version` prints `Dartvel CLI: 3.50.4`, `-Qkk` is clean.
- `vercmp`: `3.51.0beta.1-1 < 3.51.0rc.1-1 < 3.51.0-1 < 3.51.1-1`,
  `3.50.10-1 > 3.50.9-1`, `3.51.0-2 > 3.51.0-1`.
- `makepkg` as a non-root user on the generated PKGBUILD: `.SRCINFO` equals
  `makepkg --printsrcinfo` byte for byte, the sources download and their SHA-256
  is validated ("Passed"), the package builds, installs, `dartvel --version`
  runs, the licence is at `/usr/share/licenses/dartvel-bin/LICENSE`, and a
  PKGBUILD with a wrong digest is refused.

Not verified:

- aarch64: the package structure and `.PKGINFO` are checked (`arch = aarch64`);
  pacman on x86_64 refuses it with "does not have a valid architecture", as it
  should. It was not installed or run on an aarch64 machine.
- Pushing to the AUR (no account).
- Signing the package and the repository database: done at release time by the
  repository tooling, not by this writer.
- **Release defect found while checking arm64:** in the published v3.50.4
  `dartvel-linux-arm64` asset the launcher `bin/dartvel` inside the bundle is an
  x86-64 ELF (the two libraries are aarch64). Every channel that installs that
  asset on an aarch64 machine, this one included, installs a program that
  cannot start. `dvWrongArchitecture` in `elf_needs.dart` finds it; the arm64
  release has to be built on an arm64 host (or with an arm64 launcher), and
  `--arch aarch64` in `aur_package.dart` should be left out until it is.
