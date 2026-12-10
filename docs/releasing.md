# Releasing

## Windows and macOS binaries

The `codemagic.yaml` file defines three `cli-release-*` workflows that trigger on tags matching `v*`.
They mirror `.github/workflows/cli-release.yml` (Dart 3.14.0, Rust stable, `dart build cli --target bin/dartvel.dart`) but run on Codemagic's macOS and Windows runners.

| Workflow | Runner | Target binary | Build command |
|---|---|---|---|
| `cli-release-macos-arm64` | `mac_mini_m1` | `dartvel-macos-arm64` | `dart build cli --target bin/dartvel.dart` |
| `cli-release-macos-x64` | `mac_mini_m1` | `dartvel-macos-x64` | `dart build cli --target bin/dartvel.dart --target-arch x64` |
| `cli-release-windows-x64` | `windows_x2` | `dartvel-windows-x64.exe` | `dart build cli --target bin/dartvel.dart` |

Each workflow:
1. Installs the Dart SDK (3.13.4) and verifies `dart --version`.
2. Confirms Rust stable (`rustup` / `rustc`).
3. Runs `dart pub get` in `packages/dartvel_cli`.
4. Puts the Rust syntax helper inside the CLI with `dart run tool/embed_syntax_helper.dart` (`--rust-target x86_64-apple-darwin` for the macOS x64 binary), then builds the executable with `dart build cli --target bin/dartvel.dart`.
5. Stages the binary to `artifacts/` with the exact names above.
6. Runs the binary with `--version` and asserts the output contains `Dartvel CLI`.
7. Checks architecture with `file -b` (macOS) or verifies the `.exe` path (Windows): expects `arm64` / `x86_64` accordingly.
8. Uploads artifacts through Codemagic's artifact system.

No Linux steps are included in these workflows; Linux binaries remain built by hand or via `.github/workflows/cli-release.yml`.
No Codemagic credits are spent unless the workflow is triggered explicitly; the YAML is validated by parsing (`python3 -c "import yaml; yaml.safe_load(...)"`).

## The syntax helper inside the CLI

`dartvel build` and `dartvel doctor` check that a project's Dart sources parse. A release binary answers most of that with a Rust program (`rust/dartvel_syntax`, see `rust/README.md`) that it carries inside itself, because the CLI ships as one file and `dart build cli` cannot attach a second one.

Every binary build, on any runner or by hand, does this before `dart build cli`:

```sh
cd packages/dartvel_cli
dart pub get
dart run tool/embed_syntax_helper.dart          # cargo build --release in rust/, then writes the helper into a Dart source file
dart build cli --target bin/dartvel.dart
git checkout -- lib/src/analysis/syntax_helper_carried.g.dart   # never commit the embedded helper
```

- A cross-architecture build names the Rust target: `--rust-target aarch64-unknown-linux-gnu` beside `dart build cli --target-arch arm64` (it needs that target's linker), `--rust-target x86_64-apple-darwin` beside `--target-arch x64` on an Apple silicon Mac.
- A binary built without the step still works: it carries no helper and parses with the Dart analyzer, which is what `dart pub global activate dartvel_cli` and `dart run` always do. The package published to pub.dev must be the repository's file (no helper); `syntax_check_test` fails if a helper is committed.
- Check a built binary: run `dartvel doctor` in any project, then `ls ~/.dartvel/native/` shows `dartvel_syntax-<digest>`. `DARTVEL_SYNTAX_ENGINE=dart` turns the helper off for one run.

## Install channels: what a release must update

A Dartvel release is done when the CLI can be installed, at the new version, by
every route a user has. The first rows are done by `tool/publish.sh` and the
steps above; the rest by one script:

| Channel | Updated by |
|---|---|
| GitHub release (binaries, `SHA256SUMS`, `latest.json`) | the release steps above (tag `v<version>`) |
| pub.dev, npm | `tool/publish.sh` |
| Homebrew tap | `tool/ci/homebrew_formula.dart` |
| apt, dnf/yum/zypper, pacman, apk repositories; `dl.dartvel.dev` (tarball, AppImage, installer) | `tool/release_linux_packages.sh` |
| Snap Store | `tool/release_linux_packages.sh` (needs the owner's Snap Store login) |
| AUR `dartvel-bin` | `tool/release_linux_packages.sh` (needs an AUR account) |
| Container image `ghcr.io/danroyal001/dartvel` | `tool/release_linux_packages.sh` (needs a token with `write:packages`) |

```sh
tool/release_linux_packages.sh v3.50.4            # download, package, publish, upload
tool/release_linux_packages.sh v3.50.4 --check    # what each channel serves now
```

Run it on the server that holds the repository signing keys, after the GitHub
release carries both Linux binaries. It builds every package from those binaries
(`dartvel build linux --format ...` is the same code pointed at an app; the
CLI is packaged by `tool/ci/package_cli.dart`), publishes each repository to a
staging directory, verifies it and swaps it in atomically, and ends with a
summary of DONE, BLOCKED (an account step only the owner can take) or FAILED
per channel. The release is not done while a channel is FAILED, and a BLOCKED
one is reported to the owner with the exact step.

Two things stop an arm64 package today and must be fixed at the source, not
worked around: the published `dartvel-linux-arm64` asset has an x86-64
`bin/dartvel` launcher inside (only its libraries are aarch64), so it cannot
start on an arm64 machine, and the packager refuses to package it. The arm64
binary has to be built on an arm64 machine (or with a launcher of that
architecture), the same way for npm, Homebrew and every package.

### The signing keys: rotation and backup

The repositories are signed with one OpenPGP key (apt, rpm, pacman, the
`dl.dartvel.dev` checksums, the Flatpak remote) and one RSA key for apk.
Fingerprint, where the secret keys and their passphrase live
(`~/.config/dartvel-apt/gnupg`, `~/.config/dartvel-apk`,
`DARTVEL_APT_GPG_PASSPHRASE` in `~/.config/agent-secrets.env`, mode 600, never in
git), the expiry (2031-12-09) and how to renew or replace them are in
`docs/linux-package-repositories.md`. Renew a year before the expiry: an expired
key makes every client's update fail. The secret keys are not backed up off the
server, which is a gap; copy those two directories somewhere encrypted that is
not this machine.

### Snap Store and AUR: what only the owner can do

Neither can be finished without an account of his, and neither account exists in
`~/.config/agent-secrets.env` or in the shared Chrome's saved logins (searched
10 Dec 2026).

- **Snap Store.** Sign in at snapcraft.io with Google or Ubuntu One (on the
  CAPTCHA desk, https://captcha.sigmadev.digital). Then, on the server:
  `snapcraft login` (or `snapcraft export-login --snaps dartvel --channels stable creds`
  and keep the file in the secrets file as `SNAPCRAFT_STORE_CREDENTIALS`),
  `snapcraft register dartvel`, and post the classic-confinement request
  (docs/packaging/snap.md says what to write). `tool/release_linux_packages.sh`
  then uploads and releases each release. `snapcraft` is installed with
  `sudo snap install snapcraft --classic`.
- **AUR.** Register at https://aur.archlinux.org/register with an SSH public key,
  put the private key's path in `~/.config/agent-secrets.env` as
  `AUR_SSH_KEY_FILE`, and the script pushes `dartvel-bin`.
- **Container image.** `gh auth refresh -s write:packages` (a browser step),
  `docker login ghcr.io`, and make the `dartvel` package public once.
