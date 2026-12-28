# Tarball (`--format tarball`)

`dartvel build linux --format tarball` writes `<name>-<version>-linux-<arch>.tar.gz` and a `SHA256SUMS`
file beside it. `<arch>` is the word `uname -m` prints (`x86_64`, `aarch64`). It is the format for a
distribution no other format reaches, and the one the `curl | sh` installer downloads.

## Contents

```
<name>-<version>-linux-<arch>/
  install.sh      copies payload/ under a prefix
  uninstall.sh    removes exactly what install.sh copied
  LICENSE         the package's copyright file, or the licence name and homepage
  README
  payload/        the application's files as they sit under /usr: bin/, lib/, share/
```

Files outside `/usr` are refused, because a tarball installs under one prefix. A symlink written as an
absolute path inside `/usr` is stored relative, so it survives another prefix; one pointing outside `/usr`
is refused.

## Installing from the archive

```sh
tar xzf dartvel-3.50.4-linux-x86_64.tar.gz
cd dartvel-3.50.4-linux-x86_64
./install.sh                          # ~/.local, no root
sudo PREFIX=/usr/local ./install.sh   # system-wide
```

`PREFIX` chooses the folder (default `/usr/local` as root, `~/.local` otherwise) and `DESTDIR` stages the
files for a package build. The installer is POSIX `sh`, so it runs under dash and busybox ash. It records
every file and every folder it created in `<prefix>/share/<name>/install-manifest` and copies
`uninstall.sh` there:

```sh
~/.local/share/dartvel/uninstall.sh
```

Removal deletes the recorded files, then the folders the install created, and nothing else: a folder that
still holds another file stays. Installing again over an install is allowed and does not lose track of the
folders the first install created.

## The one-line installer

`tool/linux-packages/install.sh`, served as `https://dl.dartvel.dev/install.sh` and attached to every
GitHub release beside the binaries (`tool/release_linux_packages.sh`, `.github/workflows/cli-release.yml`):

```sh
curl -fsSL https://dl.dartvel.dev/install.sh | sh
curl -fsSL https://dl.dartvel.dev/install.sh | sh -s -- --version 3.50.4
curl -fsSL https://dl.dartvel.dev/install.sh | sh -s -- --system     # /usr/local
curl -fsSL https://dl.dartvel.dev/install.sh | sh -s -- --uninstall
```
On a fresh Debian or Ubuntu server it also provisions the machine, as root, from a project already on it
(its `pubspec.yaml` and `.env`):

```sh
curl -fsSL https://dl.dartvel.dev/install.sh | sh -s -- --provision production --project /srv/shop
```

`--provision ENV` checks the folder has a `pubspec.yaml` before downloading anything, installs the CLI as
above, then runs `dartvel infra provision ENV --local` there with the CLI it installed: Caddy, the nftables
firewall, the database server and the application's role when `DATABASE_URL` names localhost, and the
service units (see `dartvel.infra` in the deploying docs). Run it again after changing the manifest; a
machine that already matches is left alone. `uname -m` of `x86_64`/`amd64` installs the x86_64 build and
`aarch64`/`arm64` the aarch64 build (`packages/dartvel_cli/test/linux_installer_test.dart`).

It detects `x86_64` or `aarch64` from `uname -m`, downloads the tarball, `SHA256SUMS` and
`SHA256SUMS.asc`, fetches the release key, and refuses to go on unless:

1. the key at `https://dl.dartvel.dev/dartvel.asc` has the Dartvel release key fingerprint
   `90E5 4154 9E54 A48B 5834 D976 C249 694E 4FAB D2A8`, embedded in the script and compared after the key is
   imported;
2. `SHA256SUMS.asc` is a valid signature of `SHA256SUMS` by that key;
3. `SHA256SUMS` has a line for the tarball and the download matches it.

Without gpg it stops and names `--no-verify`. With `--no-verify` the signature is skipped and the output
says so; the checksum is still checked, but it only catches a damaged download, not a tampered server. It
needs `curl` or `wget` and `sha256sum`, `shasum` or `openssl`. `DARTVEL_DL_URL` and
`DARTVEL_KEY_FINGERPRINT` point it at a mirror that signs with its own key; the script prints a note when
the fingerprint is not the pinned one.

The server layout it expects: `/latest` (the version, one line), `/dartvel.asc`, and
`/releases/v<version>/{dartvel-<version>-linux-<arch>.tar.gz, SHA256SUMS, SHA256SUMS.asc}`. The hosting of
`dl.dartvel.dev` is not set up yet (see the repository hosting notes); until it is, the installer works
against any directory served with that layout.

## Checked

Verified with a real shell on the build host (dash): extract, `install.sh` with `PREFIX`, run the program and
its symlink, `DESTDIR`, install twice, `uninstall.sh`, a payload with no `share/`, default `~/.local`, an
unwritable prefix. Verified against a real local HTTP release server, with a freshly generated gpg key:
install of the latest and of a named version, `--prefix` and `--uninstall`, refusal of a tarball changed
after signing, of a `SHA256SUMS` with no line for the tarball, of a signature by another key, of a key with
the wrong fingerprint, of a missing gpg without `--no-verify`, of an unsupported architecture, and the
`wget` path. The installer's refusals were checked to fail when the check is removed.

Not verified: busybox ash, Alpine, Fedora and Amazon Linux shells and `tar` (no container was run for this
format: the box was short of disk when the checks were due); `shellcheck` (not installed on the build host);
the installer against the real `dl.dartvel.dev` and the real release key (neither is published yet).
