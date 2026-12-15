# Alpine packages (`--format apk`)

`dartvel build linux --format apk` writes an Alpine package, `<name>-<version>-r<n>.apk`, into
`<output>/<x86_64|aarch64>/` (the layout of an Alpine repository: the file name does not say the architecture).
The writer is `lib/src/packaging/apk_package.dart`, in Dart, so the build machine needs no `abuild` and no Alpine.
Signing needs `openssl`.

## What the package is

An apk (apk-tools 2.x, the format Alpine 3.x ships) is two or three gzip streams one after the other:

1. the signature: a tar with one file, `.SIGN.RSA.<key file name>`, the RSA-SHA1 signature of the control stream;
2. the control: a tar with `.PKGINFO`, which carries `datahash`, the SHA-256 of the data stream;
3. the data: a tar of the files, each file and symlink with the SHA-1 apk audits against.

The signature and control tars have no end-of-archive blocks (a zero block would end the tar, and apk would read the
next stream as part of it). The layout was compared with a package `abuild 3.14.1` built in `alpine:3.21`: same stream
order, same gzip header, same tar layout for the three members. Two differences are deliberate: no `ctime`/`atime` pax
records (apk does not read them) and parent directories are added when the application's file list lacks them, because
apk refuses a file whose directory is not in the archive (`no dirent in archive`).

An unsigned package is refused by apk unless it is given `--allow-untrusted`. A package carries a signature when
the build is given a key: `dvWriteApk(spec, dir, signingKeyPath: ..., signingKeyName: ...)`, or later, for a
repository tool, `dvApkSignFile(path, privateKeyPath: ..., keyName: ...)`. The key name is the file name the
public key is installed under in `/etc/apk/keys`, for example `dartvel@apk.dartvel.dev-6b1b0059.rsa.pub`.
Install it once:

```sh
wget -O /etc/apk/keys/dartvel@apk.dartvel.dev-6b1b0059.rsa.pub https://apk.dartvel.dev/keys/dartvel@apk.dartvel.dev-6b1b0059.rsa.pub
```

The signed repository at `apk.dartvel.dev` (APKINDEX signed with the same key) is the release tooling's job, not the
build's.

## Versions

`3.50.4` is `3.50.4-r0`; the packaging revision counts from `r0`, Alpine's convention (release 1 is `r0`, release 3 is
`r2`). A pre-release is an Alpine suffix that sorts below the release: `3.51.0-beta.1` is `3.51.0_beta1-r0`, and `alpha`,
`pre` and `rc` work the same way. A build number `+7` is `_p7`, which sorts above the release. A pre-release name with no
Alpine suffix (`nightly`) is refused instead of being mapped to something that would sort wrongly. Checked with
`apk version -t` in the container: `1.3.0_beta1-r0 < 1.3.0-r0`, and `1.2.3-r0 < 1.2.3-r1`.

## glibc and musl: what runs on Alpine

Alpine uses musl. Dartvel's release binaries are built on Debian-family machines against glibc (the CLI needs
`GLIBC_2.34`, `libgcc_s.so.1` and the glibc loader). The two cases are decided by what the binaries link:

- **A glibc command line tool or server (the Dartvel CLI, a `web-server` binary).** Verified: it runs on Alpine 3.21
  through `gcompat`. The package depends on `gcompat` and `libgcc`, which `apk add` installs. In `alpine:3.21`, `dartvel
  --version`, `--help`, `doctor` and `update --check` ran (amd64), with `gcompat` and with `libc6-compat`.
  What this does not prove: `gcompat` is a shim for the C library, so a program that uses a glibc feature it lacks may
  fail at run time, and only the commands above were run, not a full `dartvel build`.
- **A glibc graphical application (a Flutter Linux bundle).** Refused with an explanation. `gcompat` lets a glibc
  program start, but the toolkit libraries Alpine installs (GTK and the rest) are musl builds and a glibc program cannot
  load them. This needs a musl build, that is a build on Alpine (or in an Alpine container). That is a separate piece
  of work: the toolchain on Alpine (`clang`, `cmake`, `ninja`, `gtk+3.0-dev`, a Flutter SDK for musl) and a CI runner that
  produces `linux-musl` bundles, plus a `dartvel_shelf` native library built for musl. Not built here.
- **A binary built on Alpine (musl).** Verified with a small musl program: the package depends on the sonames it
  loads (`so:libc.musl-x86_64.so.1`, `so:libgtk-3.so.0`, ...), the way `abuild` records them, and `apk add` resolves them.
  The dependency list for a musl build is therefore the sonames themselves.

A glibc binary linking a library Dartvel has no Alpine package for (anything beyond `libgcc_s`, `libstdc++`, `libz`) is
refused naming the library; declare it under `dartvel.package.depends` in `pubspec.yaml`.

The published `dartvel-linux-arm64` release asset of 3.50.4 contains an x86-64 launcher inside its arm64 bundle (found
while reading the bundle's ELF headers). The build refuses a package whose binaries are for another architecture
(`dvWrongArchitecture`), so an arm64 apk of that asset is not produced until the release is rebuilt natively.

## Verified and not verified

Verified in `alpine:3.21` (apk-tools 2.14.13, amd64): install with the key; install refused without it (`UNTRUSTED
signature`); `apk info`, `apk verify` (OK), `apk audit --system` (no changes: every checksum matches); run the program;
upgrade from `-r0` of an older version by `apk add ./newer.apk`; `apk del` (the files are gone); paths longer than a tar
name field (a ustar prefix split and a pax `path` record); the real CLI release binary with its `gcompat` and `libgcc`
dependencies installed from the Alpine repositories; a musl program with `so:` dependencies.

Not verified: running an aarch64 package (this machine has no qemu user emulation; the aarch64 packages were built and
their structure read back, nothing more); Alpine 3.22 and edge (only 3.21 was available locally); apk-tools 3 (the
`apk3` index and package format is different and is not written).
