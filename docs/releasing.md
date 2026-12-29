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

## The type-flow stage inside the Linux CLI

On Linux the server compile runs gen_kernel, and a release binary carries its own gen_kernel whose type-flow stage is the Rust port (`rust/dartvel_tfa`, see `rust/README.md`, "The type-flow stage"). Every Linux binary build does this before `dart build cli`, beside the syntax helper step:

```sh
cd packages/dartvel_cli
# the Dart applications are built with (Flutter's), and dart-lang/sdk at the commit in its revision file
dart run tool/embed_rust_type_flow.dart --dart <flutter>/bin/cache/dart-sdk/bin/dart --sdk-source <dart-lang/sdk checkout>
dart build cli --target bin/dartvel.dart
git checkout -- lib/src/build/tfa_carried.g.dart   # never commit the embedded stage
```

- The driver is an AOT snapshot and runs only on the runtime of the Dart that compiled it, so it must be compiled by the Dart applications build with (3.14.2 for Flutter 3.50.2), not the Dart that builds the CLI. The tool refuses an `--sdk-source` checkout at another commit than the one the SDK names in its `revision` file (for 3.14.2 that is the tag 3.14.2). A CLI meeting an SDK of another version uses the SDK's gen_kernel and says so.
- arm64, cross-built on the x86-64 server: add `--target-arch arm64 --rust-target aarch64-unknown-linux-gnu` (the driver is then compiled for arm64 and not run before it ships).
- A binary built without the step still works: it carries no stage and compiles with the SDK's gen_kernel. `rust_type_flow_test` fails if a stage is committed.
- It is off by default. Check a built binary: build any web-server project with `DARTVEL_TFA=rust`; the build prints `Type-flow stage: Rust (dartvel_tfa).`, and `ls ~/.dartvel/native/` shows `dartvel_tfa-<digest>/`. Without it the build prints `Type-flow stage: the SDK's gen_kernel (off; DARTVEL_TFA=rust turns it on).`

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

### The Linux release binaries (amd64 and arm64)

Each `dartvel-linux-<arch>` asset is one file: a shell launcher plus the
`dart build cli` bundle (`bin/dartvel`, `lib/*.so`), written by
`dart tool/ci/self_extracting_cli.dart <version> <amd64|arm64> <bundle-dir> <out>`.

- amd64: the steps above (`dart run tool/embed_syntax_helper.dart`, then
  `dart run tool/embed_rust_type_flow.dart ...`, then `dart build cli --target
  bin/dartvel.dart`), packed with the tool.
- arm64 (cross-built on the x86-64 server, run before release): embed the helper
  for the target (`dart run tool/embed_syntax_helper.dart --rust-target
  aarch64-unknown-linux-gnu`; needs the rustup target and `aarch64-linux-gnu-gcc`),
  then `dart build cli --target bin/dartvel.dart --target-os linux --target-arch arm64`.
  Its libraries are aarch64 but `dart build` writes the host's launcher as
  `bin/dartvel` (an x86-64 `dartcliruntime`), which is why the 3.50.5 asset could not
  start on arm64. Replace `bin/dartvel` with `bin/dartcliruntime` from the Dart SDK
  archive for linux-arm64 **of the same revision as the SDK that built the bundle**
  (`dart-sdk/revision` in `dartsdk-linux-arm64-release.zip` at
  `https://storage.googleapis.com/dart-archive/channels/stable/release/<dart version>/sdk/`),
  then pack. Check it by running it: `docker run --rm --platform linux/arm64 -v
  <dir>:/d:ro debian:stable-slim /d/dartvel-linux-arm64 --version` (needs
  `docker run --privileged tonistiigi/binfmt --install arm64` once; undo with
  `--uninstall qemu-aarch64`). 3.50.6 was the first release with a working arm64 asset.
- Always `file -b` the launcher after unpacking: the architecture must match the name.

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

## The Dartvel TUI (`dartvel-tui`)

Plain `dartvel` on an interactive terminal opens `dartvel-tui` when it is
installed. The TUI is `apps/dartvel_tui`, an ordinary Dartvel application,
built for the terminal by `dartvel build linux-cli`. That target is paid and
lives in the private `dartvel_enterprise`, so the TUI is built by our release
on our own server, which has that checkout (owner decision, 3 Dec 2026,
`docs/design/cli-in-dartvel.md`): no deploy key or CI access to the private
repository is added, and no workflow here builds it.

On the release server, after the CLI binaries are in `dist/`:

```sh
dart tool/release_tui.dart --dry-run      # prints the plan; exit 69 without ~/dartvel_enterprise
dart tool/release_tui.dart                # writes dist/dartvel-tui-linux-<arch>.tar.gz, adds it to SHA256SUMS
dart tool/ci/release_manifest.dart <version> > dist/latest.json
```

It copies the app to a temporary directory, adds `dartvel_targets_pro` from
the local checkout to the copy only (the public source never names the
private package), runs `dartvel build linux-cli`, and packs `build/terminal`
with a `bin/dartvel-tui` launcher. Attach the archive to the `v<version>`
GitHub release with the CLI binaries. The terminal embedder builds for Linux
only, and it has no AOT mode yet, so the bundle is a JIT one.
