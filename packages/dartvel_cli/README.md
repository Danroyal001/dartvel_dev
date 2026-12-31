# dartvel_cli

The `dartvel` command for [Dartvel](https://dartvel.dev), a full-stack
application platform built around Flutter.

It is the one code generator (`dartvel routes`), the development server with
hot reload across the Flutter app and its backend, the build for every target
Dartvel supports, deployment to web hosts and app stores, and the tools around
a running application: database migrations, queues, cache, logs, a task runner
and a cross-platform shell.

This package is the command. The framework an application imports is
[`dartvel_core`](https://pub.dev/packages/dartvel_core) and
[`dartvel_flutter`](https://pub.dev/packages/dartvel_flutter), or all of it at
once through [`dartvel_dev`](https://pub.dev/packages/dartvel_dev).

## Install

Install the CLI from pub.dev, or as a self-contained executable with the Dart
runtime and the Rust server library linked into it, which needs neither Dart
nor Flutter to run. Building an application still needs Flutter, for whichever
target you are building.

### From pub

With the Dart SDK installed (it ships with Flutter):

```sh
dart pub global activate dartvel_cli
dartvel --help
```

Activate `dartvel_cli`, the command. Activating `dartvel_dev` instead succeeds
and then every run fails, because `dartvel_dev` is the package an application
depends on, it depends on Flutter, and pub does not run a global command from a
package that does. Pub puts `dartvel` in `~/.pub-cache/bin`; add that to your
PATH if your shell cannot find it.

### Homebrew

```sh
brew install Danroyal001/dartvel_dev/dartvel_dev
```

The [tap](https://github.com/Danroyal001/homebrew-dartvel_dev) installs the
same prebuilt binary. It is bumped after a release, so it can trail npm.

### Linux packages

Dartvel runs its own signed repositories, so the CLI updates with the system's
package manager:

```sh
# Debian, Ubuntu
sudo install -d -m 0755 /usr/share/keyrings
curl -fsSL https://apt.dartvel.dev/dartvel.gpg | sudo tee /usr/share/keyrings/dartvel.gpg >/dev/null
curl -fsSL https://apt.dartvel.dev/dartvel.sources | sudo tee /etc/apt/sources.list.d/dartvel.sources >/dev/null
sudo apt update && sudo apt install dartvel

# Fedora, RHEL and clones, Amazon Linux 2023
sudo curl -fsSL https://rpm.dartvel.dev/dartvel.repo -o /etc/yum.repos.d/dartvel.repo
sudo dnf install dartvel
```

Arch (pacman), Alpine (apk), openSUSE, the tarball installer and the AppImage are
in [docs/linux-package-repositories.md](../../docs/linux-package-repositories.md).
The packages need glibc 2.34 or newer (Debian 12, Ubuntu 22.04, Fedora 35 and
later).

### GitHub releases

Each release at
[github.com/Danroyal001/dartvel_dev/releases](https://github.com/Danroyal001/dartvel_dev/releases)
carries one binary per platform, with `SHA256SUMS` and `latest.json`:

| Asset | Platform |
|---|---|
| `dartvel-linux-amd64` | Linux x64 |
| `dartvel-linux-arm64` | Linux arm64 |
| `dartvel-darwin-amd64` | macOS Intel |
| `dartvel-darwin-arm64` | macOS Apple silicon |
| `dartvel-windows-amd64.exe` | Windows x64 |

There is no Windows on ARM build; the x64 one runs under emulation.

```sh
curl -LO https://github.com/Danroyal001/dartvel_dev/releases/download/v0.11.5/dartvel-linux-amd64
mkdir -p ~/.dartvel/bin
mv dartvel-linux-amd64 ~/.dartvel/bin/dartvel
chmod +x ~/.dartvel/bin/dartvel
~/.dartvel/bin/dartvel ensure-path   # adds ~/.dartvel/bin to your PATH
```

**For 0.11.5, only the Linux binaries are attached until the CI release
workflow has run.** Until then, npm on macOS or Windows fails on the download
and prints the release URL. Use the per-project route below on those hosts,
using Dart 3.14 or newer.

### From pub, per project

With the Dart SDK installed, the CLI can run from a project's own
dependencies. `dartvel create` already writes this:

```yaml
dev_dependencies:
  dartvel_cli: ^3.47.0
```

```sh
dart run dartvel_cli:dartvel --help
dart run dartvel_cli:dartvel dev
```

The first `dart run` compiles the CLI, so it is slower than the binary.

`dartvel --version` prints the CLI version with the Dart, Flutter and
Shorebird it finds, so a missing toolchain shows up before a build fails on it.

### npm

```sh
npm install -g dartvel_dev      # or: npm install -g dartvel_cli
dartvel --help

npx dartvel_dev --help          # without installing
```

`dartvel_cli` on npm is an alias that forwards to `dartvel_dev`. The first time
it runs, the launcher downloads the binary for your platform from the GitHub
release of the same version, checks it against that release's `SHA256SUMS`,
and keeps it beside the package. Node 18 or newer.

## Quick start

```sh
dartvel create my_app          # alias: new
# or: dartvel create my_site --template site   (a website: blog and the other content modules, a home page, a menu, sign in)
# or: dartvel create my_app --template blank   (a page with only its title, no sample content)
cd my_app
dartvel dev                    # generate, run the app and the backend, hot reload
dartvel build web              # production web build in build/web
dartvel deploy --target web --provider firebase-hosting
```

`--template` is `app` (one page and a sample backend function), `site` (a
website) or `blank` (a page with only its title: no sample text, page states or
backend functions). On an interactive terminal with no `--template`,
`dartvel create` asks which one; with no terminal it starts from `app`.

`dartvel create` writes the project's real production address as
`dartvel.prodBackendHost`: `https://<domain>` with `--domain`, or the
organisation read back with `--org` (`--org dev.acme` is
`https://acme.dev`). A web-server binary serves the app and its API on one
origin, and the sitemap, canonical links and og:url use this address unless
`dartvel.seo.siteUrl` says otherwise. With neither flag and no `domain:` or
`org:` in `~/.dartvel/config.yaml`, an interactive run asks for the domain
and a run with no terminal stops with exit 64, writing nothing.

`dartvel dev` and `dartvel build` run the generator first, so you do not need
to run `dartvel routes` yourself. Run it when you want the generated client
(`lib/dartvel_client/`) refreshed without starting anything, for example so
the analyzer sees a new page.

To add Dartvel to a Flutter project that already exists, use `dartvel init`
rather than `create`. See [example/README.md](example/README.md) for a full
session: a new app, a page, a data model, the dev server and a web build.

## Coding agents

`create` and `init` also set the project up for whichever coding agent you open
it in, from one generated block:

| File | Read by |
|---|---|
| `AGENTS.md` | Codex, OpenCode, Devin, ChatGPT, and anything else that reads `AGENTS.md` |
| `CLAUDE.md` | Claude Code |
| `GEMINI.md` | Gemini CLI |
| `AGENT.md` | agents that read the singular name |
| `CONVENTIONS.md` | aider, and tools that read a conventions file |
| `.cursorrules`, `.cursor/rules/dartvel.mdc` | Cursor |
| `.windsurfrules` | Windsurf |
| `.clinerules` | Cline |
| `.kiro/steering/dartvel.md` | Kiro |
| `.github/copilot-instructions.md` | GitHub Copilot, and ChatGPT in a repository |
| `.aider.conf.yml` | aider, told which files to read |

Codex, OpenCode and Devin get no file of their own: they read the project
root's `AGENTS.md`, and four more copies would be four more files that can
disagree with it.

Everything between `<!-- dartvel:begin agents -->` and
`<!-- dartvel:end agents -->` is Dartvel's, and `dartvel dev` replaces it so it
matches the Dartvel version installed. Everything outside the markers belongs
to you and is never read again, and a file that had no block gains one below
its existing text. The rules come from [`docs/agents/rules.md`](docs/agents/rules.md),
which ships with the CLI, so a published Dartvel carries the rules that version
had.

## Commands

`dartvel --help` lists every command, and `dartvel help <command>` (or
`dartvel <command> --help`) shows its options.

On an interactive terminal, plain `dartvel` opens the Dartvel TUI when
`dartvel-tui` is installed: the project's routes, data models and build
targets, with doctor, generate, build and dev a keypress away. It is a
separate download (`dartvel-tui-linux-<arch>.tar.gz` on the GitHub release;
put `bin/dartvel-tui` on PATH, or unpack it to `~/.dartvel/toolchains/dartvel-tui`),
so the `dartvel` that CI and servers run carries no Flutter engine. Without a
terminal, or without `dartvel-tui`, `dartvel` prints the help as it always
has. `dartvel --tui` asks for the TUI explicitly, and says how to get it
(exit 69) when it is missing.

### Projects

| Command | What it does |
|---|---|
| `create [dir]` | Scaffold a new project. Alias `new`. `--dv` writes the pages, backend functions and `main` as `.dv` files. Refuses to write over a project it did not create. Also writes the coding-agent files: `AGENTS.md`, `CLAUDE.md`, `GEMINI.md`, `CONVENTIONS.md`, the Cursor, Windsurf, Cline, Kiro and Copilot files, and `.aider.conf.yml`. |
| `init` | Add Dartvel to an existing project: the dependency and the `dartvel:` key, then the same coding-agent files. `--dry-run`, `--yes`. |
| `doctor` | Check the environment and the project. `--target <t>` checks one build target's toolchain. |
| `upgrade --plan` | Report what upgrading this project to this CLI's release changes. Writes nothing. |
| `upgrade --project` | Move the Dartvel packages in `pubspec.yaml`, and in the project's local modules, to this CLI's release and resolve them. How a project on 0.13.x moves to 3.47 and later. Also adds material_ui/cupertino_ui and rewrites flutter/material and flutter/cupertino imports with `dart fix --code=migrate_design_widgets`. |
| `migrate-code` | Rewrite deprecated Dartvel names. A dry run unless `--apply`. |
| `update` | Update the CLI itself. `--check` reports without installing. |
| `version` | Print the CLI version. |
| `ensure-path` | Add the `dartvel` binary's directory to your PATH. |

### Develop

| Command | What it does |
|---|---|
| `dev` | Run the app, the backend and Studio with hot reload: a page edit reloads the Flutter app, a backend function body edit reloads into the running backend (same process and port), and a change to the routes or the set of functions restarts the backend. Aliases `run`, `start`. Prints QR and pairing links for development builds and Dartvel Preview (`dartvel-preview://open`). Refreshes each coding-agent file's Dartvel block first, so the rules an agent reads match the version installed. `--release` refreshes it too. |
| `routes` | Run the generator: routes, the typed client, models, backend glue. |
| `dv build\|analyze\|to-dart\|lsp` | The `.dv` language: write the `.dart` file for each `.dv` file, run `dart analyze` with errors at `.dv` lines, leave `.dv`, or serve editors. See [The .dv language](#the-dv-language). |
| `generate page\|model\|form\|backend-function <name>` | Write a starter file. `generate --check` fails when generated output is stale. |
| `test` | Run `dart test` or `flutter test`, with `--watch`, sharding and golden updates. |
| `dev --release` | Serve the existing production build locally on port 8080. Build first with `dartvel build web` or `dartvel build web-server`; use `--host` and `--port` to change the bind address. |
| `inspect` | Print the project graph: `routes`, `models`, `functions`, `jobs`, `schedules` and more. `--json`. |
| `explain <code>` | Explain a diagnostic such as `DV-WINDOW-004`, or every code in a family. |
| `docs` | Build a documentation site for the application from its project graph. |
| `mcp` | Serve the project-graph inspectors to a coding agent over MCP. |
| `ai context\|doctor\|generate` | AI helpers. |
| `devtools` | Generate the devtools metadata pages. |

### Build

| Command | What it does |
|---|---|
| `build [platform]` | Build one target, or every target this host can build. See below. |
| `prerender` | Prerender routes to static HTML, with `sitemap.xml` and `robots.txt`. |
| `capture` | Photograph what a build rendered and fail on a blank one (`pages`, `firefox`, `pty`, `studio`, `pwa-sync`, `verify`). |
| `artifact split\|join` | Split a large artifact into committable chunks, or rejoin them. |
| `engine plan\|verify` | Resolve and verify a from-source Flutter engine build. |
| `webos verify-package` | Check an assembled webOS package. |

### Deploy and operate

| Command | What it does |
|---|---|
| `deploy --preview` | Create or redeploy an isolated branch deployment; `--from-pr N` associates a pull request. Use `--list`, `--open`, `--destroy` or `--sweep` to manage it. Requires a hosting adapter; none ships yet. `--logs [--follow]` reports that log retrieval is not supported yet. |
| `deploy` | Ship a web build or a server (`--provider`), or an app to a store (`--store`). |
| `key` | The application key (`generate`, `rotate`, `status`), and credentials kept in Dartvel Cloud (`cloud`). |
| `admin grant\|revoke\|list\|setup-code` | Say who may open Studio on a deployed application; `setup-code` prints a fresh one-time code to claim it at `<mount>/setup`. `admin generate` and `devtools` are deprecated (removed after 3.53): their views are Studio screens. |
| `updates release\|patch\|rollback` | Over-the-air updates through Shorebird, or a patch source you host. |
| `infra plan\|provision\|check` | Provision and check the hosts declared under `dartvel.infra`. |
| `compatibility-check` | Check the build's protocol against the clients an environment still serves. |
| `logs`, `traces`, `metrics` | Read a running server's recent logs, trace spans and `/metrics`. |
| `analyze performance` | Performance measurements from a running application. |

### Data and application services

| Command | What it does |
|---|---|
| `db migrate\|push\|pull\|seed` | Schema migrations and seeding. `migrate --plan` classifies each change without applying it. |
| `queue work\|failed\|retry\|flush` | Work and inspect job queues. |
| `cache clear\|inspect\|purge\|revalidate` | Inspect and revalidate the cache. |
| `privacy check\|export\|erase\|retention` | Subject paths, retention, and a subject's export or erasure. |
| `flags list\|prune` | Declared feature flags, and the ones past their expiry with the code still reading them. |
| `i18n extract\|check` | Collect translatable strings and check locale catalogues. |
| `import openapi\|postman` | Generate models and a typed client from an OpenAPI document or a Postman export. |
| `add <source>` | Mount a Dartvel app or automatically wrap a Dart, npm, C, Rust, WebAssembly, Maven/jar, Swift/pod, OpenAPI or GraphQL source as a pinned module. PyPI, Go and .proto are planned. |
| `modules list\|manifest\|pin\|publish` | Inspect, pin, sign and publish modules. |
| `plugin add\|list\|remove` | Manage Dartvel plugins. |

### Scripts

| Command | What it does |
|---|---|
| `task <name>` | Run a task declared under `dartvel.tasks`. `--list` shows them. |
| `sh <command>` | Run a command with Dartvel's escaping, environment and glob handling, the same on every OS. |
| `spec status` | Summarise which parts of the specification are built. |

A pure-Dart project gets its own command-line program the same way: private
`@DVCommand` functions, `void main() => DV.run();` in `lib/main.dart`
(importing `package:dartvel_core/dv.dart`), and `dartvel routes`. Parsing,
`--help` and argument types come from each function's signature; named
parameters are options, a named `List<String>` an option given any number of
times, and `@DVCommand.option(help:, allowed:, negatable:, hidden:, abbr:,
aliases:, valueHelp:, allowedHelp:, splitCommas:, name:)` says more about
one. A `DVCommandLine? line` parameter tells a command which options were
given and the words as typed. `@DVCommand(name: 'db seed')` is a subcommand,
`@DVCommand(aliases:, hidden:)` names and hides one, and
`@DVCommand.group(name: 'db', description: ...)` on a library describes its
group. Compile `lib/dartvel_client/main.g.dart`, which `dartvel routes`
writes (`bin/<name>.dart` can be
`export 'package:<name>/dartvel_client/main.g.dart';`). The Dartvel CLI's
own commands are written this way, all but `build`, `deploy`, `preview` and
`metrics`.

## Building

```sh
dartvel build                        # every target this host can build
dartvel build web
dartvel build web-server             # one executable: backend, web app and Studio
dartvel build android --format aab   # the App Bundle Google Play takes
dartvel build ios --format ipa       # the IPA App Store Connect takes
dartvel build android --profile development   # a build `dartvel dev` pairs with (or apps/dartvel_preview for universal preview)
```

`--profile` is `development` (Flutter debug, with dev-client pairing on
Android, iOS, macOS, Linux and Windows; used by project builds and Dartvel Preview),
`profile`, or `release` (the default).

When the app does not compile, `dartvel build` ends with the compiler's own
errors (file, line, message and the source line) under "The app does not
compile"; a web build's whole Flutter log is in `build/flutter_web_build.log`.

Targets: `web`, `web-server`, `android`, `fireos`, `ios`, `macos`, `windows`,
`linux`, `tvos`, `tizen` (alias `tpk`), `sony-elinux` (with `--format bundle|iso|img`)
and `webos`. These are free.

Not all of these build today. `web`, `web-server`, `linux`, `android`,
`fireos`, `windows`, `macos` and `ios` build and have been checked; `tvos` is
verified for the simulator only; `tizen` needs Tizen Studio installed by hand;
`webos` skips because LG's toolchain bundles a Dart too old for Dartvel. The
per-target evidence is in
[docs/build-targets.md](https://github.com/Danroyal001/dartvel_dev/blob/main/docs/build-targets.md).

#### Paid targets

`visionos`, `horizon`, `chrome-extension`, `firefox-extension`, `vscode`,
`telegram`, the terminal targets (`linux-cli`, `macos-cli`, `windows-cli`,
`fuchsia-cli`, each also `-tui`) and `fuchsia` are included in every Dartvel
Cloud plan and are not part of the free install. So are the runtime APIs that
go with them: `DV.Platform.telegram`, Telegram sign-in and Stars, the XR
runtime behind `DV.Window`, `DVTerminalSurface` and `DVBrowserExtension` now
live in the private `dartvel_runtimes_pro` package. On a free install
`dartvel build visionos` says so and exits 69; nothing is built and nothing is
sent anywhere. To build one:

- on Dartvel Cloud: `dartvel build visionos --cloud`;
- on your machine: `dartvel targets add pro`, which adds the private
  `dartvel_targets_pro` package to the project as a dev dependency and
  `dartvel_runtimes_pro` as a dependency (they need the repository access a
  Cloud plan grants; `dartvel targets add runtimes` adds only the runtimes). `dartvel build <target>` then
  runs through that package. It adds build steps only: nothing from it, and no
  licence key, reaches the application you ship.

`dartvel targets` lists what this install can build. Dartvel 0.11.5 and
earlier built these targets in the open and remain MIT licensed.

#### Build targets from a package

A target the CLI does not build itself is a `DVBuildTarget` from
`package:dartvel_cli/build_targets.dart`. A package declares its targets in a
`dartvel_targets.yaml` at its root:

```yaml
executable: dartvel_targets   # bin/dartvel_targets.dart
targets: [hologram]
```

and its executable registers them and runs the CLI:

```dart
import 'package:dartvel_cli/build_targets.dart';

Future<void> main(List<String> arguments) =>
    dvRunWithTargets(arguments, <DVBuildTarget>[HologramTarget()]);
```

`dartvel build hologram` in a project that depends on the package finds it
through `.dart_tool/package_config.json` and runs the build through that
executable. A target either builds itself or rides a free platform's pipeline
with `context.buildPlatform('android', variant: DVPlatformVariant(...))`,
adding Flutter arguments, leaving out steps (kiosk, home widgets, purchases,
the dev client) and running `prepare`/`finish` hooks around the Flutter build.
A free target's name cannot be registered.

#### Runtimes from a package

The runtime APIs behind the paid targets (the Telegram Mini App host and its
sign-in, the XR runtime behind `DV.Window`, the terminal surface and the
browser-extension runtime) are not in the free packages either; they plug into
public extension points (`DVPlatformHost`, `DVWindowSpaceBackend`,
`DVAttachedSurface`, `AuthProvider`, `DVStoreAdapter`). A package that provides
runtimes carries a `dartvel_runtimes.yaml`, read like `dartvel_targets.yaml`:

```yaml
runtimes: [telegram]
client:
  import: package:acme_runtimes/acme_runtimes.dart
  install: dvInstallAcmeRuntimes      # void Function(Map<String, Object?> sections)
  terminal_surface: AcmeTerminal.attach()   # for a terminal-only build
server:
  import: package:acme_runtimes/server.dart
  auth_providers:
    telegram: acmeTelegramAuthProvider()
```

The generated client imports `client.import` and calls `client.install` at
startup with the `dartvel:` sections that configure runtimes (`telegram`); the
generated backend installs the provider named for a configured section.
`dartvel.telegram` in `pubspec.yaml` with no package providing it stops
generation with exit 69 and says how to get one. `dartvel targets add runtimes`
adds the paid `dartvel_runtimes_pro` package as a dependency; `add pro` adds it
with `dartvel_targets_pro`. A section that configures a runtime holds public
metadata only: a key that reads as a secret (`botToken`) is refused.

A build checks host support and the tools it needs before generating
anything, so it never starts something it cannot finish. Flutter has no
desktop cross-compilation: Windows builds need Windows and Apple targets need
macOS, and `dartvel build` skips what the host cannot build. Tools Dartvel can
fetch unattended (embedder forks, the webOS CLI, Linux desktop dependencies)
are installed under `~/.dartvel/toolchains/` after a prompt, or without one in
CI; `--auto-install` and `--no-auto-install` override that. Licence-gated SDKs
(Xcode, Visual Studio, the Android SDK, Tizen Studio) are never installed for
you; the build prints what to install instead.

`--cloud` sends the build to Dartvel Cloud, which needs a paid plan and a token
(`--cloud-token` or `DARTVEL_CLOUD_TOKEN`).

### Android release builds

Applications using `DVBox.video`, `DVBox.audio` or `DVBox.camera` get generated
Media3/CameraX Java and dependencies during `dartvel build android`. These live in
the ephemeral Android scaffold; edit the Dart application instead. The build
removes unused media classes on subsequent runs. Android adapter contracts
are unit-tested; hardware and background-control verification is pending.
Apple native media generation is not implemented.

A release build of `android` or `fireos` (and of the paid `horizon`) is signed with your own
key and is refused, before anything is generated, when there is none. Dartvel
never signs a release with the debug key. Keep the key out of the repository
and point at it one of two ways:

```yaml
dartvel:
  android:
    signing:
      keyProperties: ../secrets/key.properties   # storeFile (relative to this file), storePassword, keyAlias, keyPassword
    internet: true           # INTERNET in the main manifest (the default)
    allowBackup: false       # the default
    cleartextHosts: []       # hosts a release may reach over plain HTTP
```

or the variables `DARTVEL_ANDROID_KEYSTORE`, `DARTVEL_ANDROID_KEYSTORE_PASSWORD`
and `DARTVEL_ANDROID_KEY_ALIAS` (plus `DARTVEL_ANDROID_KEY_PASSWORD` when it
differs), as a CI secret store sets them. `android/key.properties`, Flutter's
own convention, is read last. The key reaches Gradle through the environment
only.

The generated Android project also gets, on every build: `INTERNET` in the
main manifest (Flutter declares it only for debug and profile), backup off
with rules that stop device-to-device transfer too (with `allowBackup: true`
the databases, the session token and the offline store are still excluded),
cleartext refused through a network security config except to
`cleartextHosts` (debug and profile also reach localhost and the emulator
host), and an R8 rule keeping the `dev.dartvel` classes Dart calls over JNI.
Debug and profile builds are otherwise unchanged.

Its `gradle.properties` also gets `org.gradle.caching=true` and
`org.gradle.parallel=true`, unless the project names them already. The
`android/` folder is regenerated, but Gradle's build cache lives in
`~/.gradle/caches`, so a fresh checkout of an app built before takes every
task whose inputs are byte-identical from there. A `dartvel create` app
from a fresh checkout, all three ABIs: 223 to 288 s and 613 to 764 CPU
seconds before, 74 to 93 s and 174 CPU seconds after, with the same APK
contents (`libapp.so` identical; only `libdartjni.so`'s build ID differs
between checkouts).

`dartvel build android --arch arm` (or `arm64`, `x64`) builds that one ABI
(`--target-platform android-<arch>`); with `--split-per-abi` that is one APK
instead of three. The `armeabi-v7a` APK it writes has the same contents as
the one an all-ABI build writes. Every plugin's native libraries (`libdartjni.so` and the
rest) are packed for that ABI only too, so the APK claims no ABI it has no
`libflutter.so` for. Without `--arch` every ABI is built and packed.

### Repeat web builds

`dartvel build web` and `web-server` keep Flutter's web output and each route's
semantics capture in `.dartvel/cache`, keyed by the contents of everything that
can change them (sources, assets, path dependencies, flags, Flutter and Dartvel
versions). An unchanged rebuild reuses both; an edit that leaves the compiled
app the same (a backend function) recompiles Flutter but reuses the captures.
The web-server backend compile is kept the same way, under its own inputs
(the generated backend, `lib/`, path dependencies, the lock, the defines and
the Dart SDK) and not the web output, so a page edit reuses it; it also
starts beside Flutter's compile rather than after it. Image variants are kept
by the content of their source in `.dart_tool/dartvel_image_variants`, and
the brotli encodings of the web files by content in
`~/.dartvel/cache/asset_encodings`, shared by every project on the machine;
Flutter's engine files are encoded there while Flutter compiles, and a
web-server build's own web output is encoded there on two isolates while the
semantics read runs (and again once the routes manifest is written), so the
pack finds it done. Every file a browser downloads is kept at brotli's
highest level; the routes manifest, which only the binary reads and which a
page edit rewrites, at brotli 9 (4.5 s instead of 76.5 s on dartvel.dev's
16.5 MB, for 1.51 MB instead of 1.15 MB in the binary). Each route's SSR-first document and the data-page theme
are kept by content too (`documents/` in the app's shared build cache), under
the route's capture files, the fonts, the pubspec and a hash of the Dartvel
code that lays them out (the sources of every package dartvel_cli depends
on, from the project's package graph; an installed executable by its bytes;
nothing is kept when the CLI runs from its sources with neither). A warm
rebuild of dartvel.dev uses about half the CPU and half the memory it did;
`docs/build-performance.md` has the measurements.
Flutter's web compile and the backend compile are each keyed on the Dart
their entry reaches (`import`, `export`, `part`, every conditional URI),
not on all of `lib/`: a backend function edit keeps the web compile, a page
edit keeps the backend compile, and an edit to the contents of declared
assets only (no font, nothing added or removed) restores the last web output
and writes the new files over it. The backend's front end runs
incrementally from the last build's kernel (`frontend_server`, told which
files changed), and only the global AOT transformations and `gen_snapshot`
run in full; the program is byte for byte the from-source compile's. Each
step prints which inputs sent it running, and `build/dartvel_build_changes.json`
lists the steps kept or run and the routes whose server documents changed.
`--no-cache` neither reads nor writes any of these; use it when a prerendered
page reads changing external data or the clock. Native targets are always
built. Set `SOURCE_DATE_EPOCH` to make two builds of the same sources
byte-identical (it fixes the service worker's build id).

The semantics read keeps several browser windows open (three quarters of the
cores, at most eight; `--capture-jobs N`), boots the app once in each and
moves it from route to route through a hook the app installs only in a
browser under automation. A route that redirects, and an app without the
hook, are loaded afresh; `--no-capture-in-app` loads every route afresh.
The read also keeps no more windows open than fit in the memory the build may
use: `MemAvailable`, or the build's cgroup limit (a systemd scope, a
container) less what it holds besides page cache, with 1.5 GB kept back and
700 MB counted a window.

A read that comes back short is read again before the accessibility gate
judges it. Short means nothing was drawn, or no level 1 heading anywhere in
what was (an h1 that is there with no text is data, not a short read): on a
loaded machine a read can catch the header and footer before the page
itself arrives. That route is read up to twice more, each time in a fresh
window that boots the app again, waiting two and then three times as long
for the tree to hold still and also for the app to say it has nothing left
to draw (the capture hook's `idle()`). Each retry is logged with the route.
A route still short after both retries is written as it is, and the capture
count and the gate fail the build on it exactly as before.
The build cache never stores a short capture, and a stored one with no page
body is read as a miss and the route read again, so one bad read is not
replayed on later builds as "unchanged, reused".

Every build ends with a table of where its time went, also written to
`build/dartvel_build_timings.json`: generation, Flutter's compile (dart2js,
Flutter's own dart2wasm module and the deferred-loading split apart), image
variants, fonts, the semantics and SSR-first layout read (with its median and
slowest routes and how many app boots), the document writes, the routes
manifest, Studio, docs, minify, and the backend wait and pack. Phases marked
`(beside)` ran beside another and are not added to the total.

A WebAssembly release build asks Flutter for its own one-module dart2wasm at
`-O0` (no binaryen), because the deferred-loading compile replaces it, and
gives the deferred compile the `-O2` Flutter's module had: its command is
argument for argument what it was, and dart2js stays at `-O4`. Should the
split fail, an optimised one-module compile replaces the `-O0` module. A
JavaScript-only build (`dartvel.web.wasm: false`) skips Flutter's wasm dry
run. After the read, each route's SSR-first document and the theme for data
pages are laid out on every core instead of one. Subset and WOFF2 fonts are
kept by content (and by the font-subset binary that made them) in
`~/.dartvel/cache/web_fonts/<version>`, shared by every project and trimmed to
128 MB.

A route's capture is reused while nothing it could have read has changed:
it is keyed by every file of the web output except the app's code files
(`main.dart.js` and its parts, `main.dart.wasm`, `main.dart.mjs`, the deferred
modules), the route, the capture version and the browser, and keeps the code
files its tab fetched from boot to the end of its read with their hashes.
An edit to one page changes that page's module (and `main.dart.js`), not
`main.dart.wasm`, so only the routes whose tab ran that code are read again.
While the capture reads, links preload nothing (a preload fetches another
page's code without running it). A change to anything else in the output
re-reads every route, except Flutter's bootstrap's hashes of the app's code
files and what the build writes after the read (the routes manifest, the
service worker's file list, the link-preview cards), which no page loads.
On dartvel.dev a one-sentence page edit reads 3 of 81 routes again (39 s
instead of about 5 minutes), and they come out byte-identical to a fresh
read. To turn a framework feature off in production without
a rebuild, use the server's runtime off switches (`DARTVEL_OFF`).

### File types the app opens

`dartvel.fileAssociations` (or the same field of a Dart config class) is
registered by every build: web manifest `file_handlers`, a Linux and Sony eLinux
desktop entry with a shared-mime-info package, a per-user Windows registry
script beside the binary (no MSIX), macOS and iOS document types, Android
intent filters, Tizen app controls. Per-type `icon`s are written for the web,
Linux and Windows (`.ico`). On a desktop the files take effect once installed:
on Linux the `.desktop` file into `applications/` and the bundle's `share/` into
the data directory, followed by `update-mime-database`; on Windows the `.reg`
script.

### Drag and drop on phones

`dartvel build android` writes `DartvelDragDrop.java` (a `View.OnDragListener`
on the activity's window, reached from Dart over JNI) beside the capture
provider, and `dartvel build ios` writes `DartvelDragDrop.swift`
(`UIDropInteraction` and `UIDragInteraction` on the Flutter view) and adds it
to Runner's Sources. Both are generated output, like the rest of the native
folders. The Java is compiled against `android.jar` in the tests and the
Swift is checked as generated text; neither has been run on a device.

## Deploying

```sh
dartvel deploy --target web --provider vercel      # also firebase-hosting, netlify, cloudflare
dartvel deploy --target server                     # builds web-server; ship build/server yourself
dartvel deploy --provider server                   # builds web-server and installs it under dartvel.deploy.server
dartvel deploy --provider server --rollback        # back to the release that served before (or --to <stamp>)
dartvel deploy --dev                               # a fast development build on the development server
dartvel deploy --dev --watch                       # ...and again after every edit
dartvel deploy --functions --function-target cloud-run   # one artifact per backend function in build/deploy
dartvel deploy --store play --dry-run              # also appstore, testflight, firebase-app-distribution
```

### To a server: `--provider server` and `--dev`

Both install `build/server` the same way, on this machine or on a host over
ssh: a new directory under `<root>/releases/`, the binary and its SHA-256 in
it, `<root>/current` switched to it by a rename, the service restarted, then
the health path and every route the build reported changed
(`build/dartvel_build_changes.json`) requested. A binary identical to the live
one is not installed or restarted. Over ssh the new release starts as a copy
of the live binary and rsync (when installed) sends only the blocks that
differ. The newest `keep` releases stay.

**Automatic rollback (`--provider server`).** A production deploy is gated
and undone by itself when it fails:

1. The live release is asked its health path, the routes in `routes:` and
   the routes the build reported changed: that is the baseline.
2. With Dartvel running the binary (no `restart`), the new release is first
   started on `trialPort` (default `port + 1`) beside the live one and asked
   the same routes. A route that answered before and now answers 5xx, 404 or
   nothing refuses the deploy there: the new release never takes a request,
   the live one is never restarted, and its output is kept in
   `<root>/trial.log`.
3. `current` is switched and the service restarted, and the live address is
   watched for `watch` (default 10s). A route that regressed, or an error
   rate or p95 latency worse than the baseline (one percentage point, +20%,
   latency under 250 ms counted as equal), switches `current` back to the
   release it replaced and restarts that one. The deploy fails and says
   which route or number tripped.
4. Every release gets a provenance record (`releases/<stamp>/release.json`:
   commit, SHA-256, who released it) and `<root>/history.json` records what
   served when.

`dartvel deploy --provider server --rollback` goes back by that history to
the release that served before the current one, and `--to <stamp>` to a
named one; it builds nothing, refuses a release that was itself rolled back
from, and checks the health path afterwards. `rollback: false` turns the
gates off: a release that fails its checks stays live and the deploy fails
(fix forward). A development deploy (`--dev`) works that way unless it sets
`rollback: true`.

The switch is a restart. With one process and no proxy in front, requests
during it fail; behind the Caddy `dartvel infra provision` installs
(`lb_try_duration 5s`), they wait for the new process instead, and with
`services.backend.instances` above one the other instances keep serving.
Under a `restart` command there is no trial (a service started its own way
has credentials and an environment Dartvel cannot copy into one): the new
release is still watched after the switch and rolled back if it fails.

```yaml
dartvel:
  deploy:
    server:                        # dartvel deploy --provider server
      root: /srv/shop              # releases/, current, data/ (DARTVEL_DATA_DIR)
      host: deploy@shop.example    # optional: over ssh; leave out for this machine
      sshPort: 22                  # optional
      url: https://shop.example    # where it answers (required with host)
      health: /api/health          # default /
      restart: sudo systemctl restart shop   # optional, see below
      keep: 5                      # default 5
      rollback: true               # default true; false = fix forward
      trialPort: 8081              # default port + 1; trial: false for none
      watch: 10s                   # how long the new release is watched
      routes: [/, /pricing]        # asked of every release, besides health
    dev:                           # dartvel deploy --dev; every key optional
      port: 8088                   # default 8088
      root: .dartvel/dev-deploy    # default, inside the project
```

With no `restart`, Dartvel runs the binary itself: it stops the one it
started last by the pid in `<root>/server.pid` (only if that process is still
this root's server), and starts `current/server` with `DARTVEL_PORT`,
`DARTVEL_DATA_DIR=<root>/data` and `DARTVEL_ENVIRONMENT`, its output in
`<root>/server.log`. Production refuses a binary whose build report says it is
a development build.

`--dev` builds `dartvel build web-server --profile development`: the
JavaScript app alone (dart2js at its release setting, which measured faster
than its debug mode; no WebAssembly), no page
capture (pages are drawn by the app, so there is no server-rendered text for
crawlers; `dartvel build --profile development --prerender` reads them), no static-path resolvers (model pages render on request instead
of being listed), the web files kept with gzip rather than brotli. The backend is compiled as for
release, incrementally. It needs no configuration: `dartvel deploy --dev`
serves the app at http://127.0.0.1:8088.

`--watch` (with `--dev` or `--provider server`) builds and deploys again
after every edit, one at a time: edits made during a deploy go in the next
one. What the build writes, generated code, the native folders and what the
project's `.gitignore` leaves out are not edits, nor is a save that leaves
the bytes as they were. Each build reruns only the steps whose inputs
changed, so a backend edit recompiles the backend alone and an asset edit
compiles nothing.

`--target` defaults to `all`, which builds every platform the host can. Name
the target you mean. With no `--provider` the command builds and stops, and
you deploy from `build/` yourself. Secrets declared as required for the
`--environment` (default `production`) must resolve before anything ships.

Stores are declared under `dartvel.deploy.stores.<store>` in `pubspec.yaml`
and deploy an artifact you built first (`dartvel build android --format aab`,
`dartvel build ios --format ipa`).

## Configuration

The CLI reads the `dartvel:` section of the project's `pubspec.yaml`. Every key
is optional; `dartvel create` writes the common ones.

```yaml
dartvel:
  pagesDir: lib/pages
  backendDir: lib/backend
  backendPort: 3000
  devBackendHost: http://localhost:3000
  prodBackendHost: https://api.example.com
  apiBasePath: /api
  envFiles: [.env, .env.local]
  ota: false
  transitions:
    default: fade
    durationMs: 200
    curve: easeInOut
  seo:
    siteName: My app
    defaultTitle: Welcome
    defaultDescription: A Dartvel application
```

| Key | Default | Meaning |
|---|---|---|
| `pagesDir` | `lib/pages` | Where file-based pages live. |
| `modelsDir` | `lib/models` | Where data models live. |
| `backendDir` | `lib/backend` | Where backend functions live. |
| `componentsDir`, `stylesDir`, `servicesDir` | `lib/components`, `lib/styles`, `lib/services` | Other source folders the generator reads. |
| `backendHost` | `0.0.0.0` | Address the development backend binds to. |
| `backendPort` | `3000` | Port of the development backend. |
| `devBackendHost` | `http://localhost:<backendPort>` | Backend URL the app calls in development. |
| `prodBackendHost` | empty | Backend URL the app calls in a release build. A `web-server` build calls its own origin instead. |
| `apiBasePath` | `/api` | Path prefix for backend functions. |
| `envFiles` | `[.env, .env.local]` | Environment files loaded, in order. `PUBLIC_` variables reach the client. |
| `seo` | empty | `siteName`, `defaultTitle`, `defaultDescription`, `defaultImage`, `twitterHandle`, and `card`: the link-preview card every page gets (`false`, or `layout`, `scheme`, `headline`, `subline`, `eyebrow`, `image`, `logo`, `background`, `foreground`, `accent`, `font`, `headlineSize`, `padding`; a page's `@DVPage(card:)` wins field by field). |
| `transitions` | `fade`, `220`, `easeInOut` | Default page transition: `default`, `durationMs`, `curve`. Off for a reader who asked for reduced motion. |
| `motion` | framework defaults | App-wide motion: `enabled` (false turns every motion modifier off), `hoverLift` (3), `pressScale` (0.98), `tiltDegrees` (4), `perspective` (1000), `durationMs` (200), `revealStepMs` (70), `focusRingColor` (`#RRGGBB`). Written into `DVMotion.app` at startup; a page overrides it with `.motion(const DVMotion(...))`. |
| `routingNormalizeTrailingSlash` | `true` | Treat `/about/` as `/about`. |
| `notFoundRedirect` | empty | Where an unknown route redirects. |
| `startRoutes` | empty | The page an installed target opens on, e.g. `{linux: /editor}`. The web opens at its address. |
| `plugins` | `[]` | Enabled Dartvel plugins. |
| `ota` | `false` | Over-the-air updates. |
| `platforms` | empty | Each platform's own settings, under its name. `platforms.web.document` takes `head`, `bodyStart` and `bodyEnd`: lists of `html:` or `file: html/...` entries the build writes into every page (see the root README, "Your own HTML on every page"). The older top-level `web`, `android`, `ios`, `macos`, `windows` and `linux` keys are read as the same objects; where both set a key, `platforms` wins, and the build notes the old key's new home. Its keys are the platforms the project builds for; the older list form (`platforms: [web, android]`, which `dartvel create` writes) still works, and Studio turns it into the map, keeping every target, when it first saves a setting. |

Other sections are read by the commands that need them, for example
`tasks` (`dartvel task`), `database` (`provider`, `path`; used by `dartvel db`),
`deploy.stores` (`dartvel deploy --store`), `admin` (`enabled`, `path`, the
Studio mount, `/__studio` by default), `terminal` (link the terminal backend
into desktop builds), `modules`, `deviceProfiles` and `infra`.

```yaml
dartvel:
  tasks:
    lint: dart analyze
    gen: dartvel routes
```

## Code generation

Dartvel has one generator and it is this CLI. `dartvel routes` writes the
whole client under `lib/dartvel_client/`, including the
`dartvel_client.dart` barrel every page imports, and `dartvel dev` and
`dartvel build` run it before anything else. Output is byte-identical for
identical inputs, so `dartvel generate --check` can fail CI when committed
output is stale.

`dartvel_generator`'s `build_runner` builders are retired: they still run and
warn on every build, and are removed in a later release. Do not add
`build_runner` to an application for Dartvel's sake. `dartvel build` and
`dartvel dev` still run it, after Dartvel's own generation, when a project
declares it for another package's builders.

Routes are typed. Navigate with the generated `DVRoutes` members rather than
path strings:

```dart
context.navigateToPage(DVRoutes.about);
```

## The .dv language

`.dv` is Dart with optional semicolons, `data class`, tagged unions, union
types (`typedef Id = int | String`) and `as?`. Each `.dv` file becomes a
plain `.dart` file beside it, written by the same generator before anything
else runs, so pages, data models and backend functions can be `.dv` files and
every Dart tool only sees Dart. Errors point at `.dv` lines. A Dart file
renamed to `.dv` is unchanged, and `dartvel dv to-dart` leaves `.dv` for good.

```dart
data class User(String name, {String? email})

typedef Id = int | String

String describe(Id id) => switch (id) {
  int n => 'number $n',
  String s => 'name $s',
}
```

The language guide is `docs/dv/README.md` in the repository; the VS Code
extension is `tool/dv_vscode/`.

## doctor

```sh
dartvel doctor
dartvel doctor --target tizen
dartvel doctor --target android,ios
dartvel doctor --modules
```

Plain `doctor` checks Dart, Flutter and Git, lists optional tools (Shorebird,
Codemagic), checks the project (the `dartvel:` section, the Flutter
dependency, the configured pages, backend and models folders, `.env`, whether
a `pubspec_overrides.yaml` leaves out an override `pubspec.yaml` declares) and
then prints `flutter doctor`. `[+]` passed, `[!]` needs attention, `[-]` is
information: a project with no models has no models folder, and that is fine.

`--target` checks one embedded or TV target's toolchain (a paid target answers through its package, or says how to get it),
or, for `android` and `ios`, the deep-link verification files your declared
domains serve. `--modules` verifies every module pin against what the
application grants.

## Troubleshooting

**A package `pubspec.yaml` overrides resolves to another version.** pub reads
`dependency_overrides` from `pubspec_overrides.yaml` in place of the
pubspec's whenever that file names the key, so a file added to build against
a local Dartvel drops every override the application declared. `dartvel
build`, `dartvel dev` and `dartvel doctor` name the ones it leaves out, as the
pubspec declares them. Copy them into the file:

```yaml
# pubspec_overrides.yaml
dependency_overrides:
  dartvel_cli:
    path: ../dartvel_dev/packages/dartvel_cli
  image: 4.10.2 # the application's own, from pubspec.yaml
```

**`dartvel publish` is an unknown command.** It was removed in 0.6.0. Store
submission is `dartvel deploy --store play|appstore|testflight|firebase-app-distribution`,
and a `dartvel.publish:` block is refused, naming where each store moved under
`dartvel.deploy.stores`.

**`--release` or `--no-release` is a usage error on `build`.** Since 0.6.0 the
mode is `--profile development|profile|release`. `dartvel build dev-client` is
gone too: build `--profile development` for the platform instead.

**`dartvel create` refuses with `DV-ADOPT-005`.** The directory already holds a
`pubspec.yaml` that Dartvel did not write. Create into a new directory, or run
`dartvel init` to add Dartvel to that project.

**`flutter pub get failed` during `create`.** The scaffold is still written.
Fix what pub reports (usually network or an SDK older than Dart 3.14 /
Flutter 3.50) and run `flutter pub get` in the project.

**`dartvel build web` exits 1 with an accessibility finding.** A web build reads
each page's semantics tree and fails on a page a screen reader cannot use,
such as `page-heading` for a page with no level 1 heading. Give the page a
heading (`@DVPage(title: ..., showAppBar: true)` makes the bar title one, or
`DVText(...).semanticHeading(1)`), or record a
documented exception under `dartvel.accessibility.waivers` as a list of
`route`, `rule` and `reason`. The files in
`build/web` are already written when the audit runs. `--no-prerender` skips
the audit along with the prerendered HTML, for a build nobody will serve.

**A target is skipped.** The host cannot build it, or a tool is missing. Run
`dartvel doctor --target <target>`; the skip message names the tool.

**`Target of URI doesn't exist: '../dartvel_client/dartvel_client.dart'`.** The
client has not been generated yet. Run `dartvel routes`.

**npm says `HTTP 404` fetching the binary.** That release carries no binary for
your platform. The error prints the release page; see the 0.6.0 note under
Install.

**A diagnostic code you do not recognise.** `dartvel explain DV-GEN-001`, or a
family: `dartvel explain DV-KIOSK`.

## 0.6.0 breaking changes

- `dartvel publish` is removed; use `dartvel deploy --store`. Stores are
  declared under `dartvel.deploy.stores`.
- `--provider firebase` is refused; Firebase Hosting is
  `--provider firebase-hosting`.
- `dartvel build --profile development|profile|release` replaces `--release`,
  `--no-release` and the old boolean `--profile`. `build dev-client` is gone.
- `dartvel init` adopts an existing project and is no longer an alias of
  `create`.
- `dartvel create` refuses to scaffold over a project it did not create.

The full list is in the [changelog](CHANGELOG.md).

## The name

`dartvel` on pub.dev was taken on 2026-08-06 by an unrelated package, so the
published identifiers carry a suffix: `dartvel_cli` for this package and
`dartvel_dev` for the umbrella on pub.dev, npm and Homebrew. The command is
`dartvel` however you install it.

## Links

- [dartvel.dev](https://dartvel.dev)
- [Repository](https://github.com/Danroyal001/dartvel_dev) and
  [getting started](https://github.com/Danroyal001/dartvel_dev/blob/main/docs/getting-started.md)
- [Build targets and their evidence](https://github.com/Danroyal001/dartvel_dev/blob/main/docs/build-targets.md)
- [What is built, per spec section](https://github.com/Danroyal001/dartvel_dev/blob/main/docs/spec-status.json)
- [Releases](https://github.com/Danroyal001/dartvel_dev/releases)
- [Issues](https://github.com/Danroyal001/dartvel_dev/issues)

## First-party modules

`dartvel add <name>` adds a module Dartvel maintains itself: a hosted dependency at this CLI's version and a `package:` mount.

```bash
dartvel add meta-pixel          # DV.Modules.metaPixel
dartvel add google-analytics    # DV.Modules.googleAnalytics
dartvel add woocommerce         # DV.Modules.woocommerce
```

They live in [`modules/`](https://github.com/Danroyal001/dartvel_dev/tree/main/modules) of the Dartvel repository; each one's README lists its settings and the secrets the server's environment supplies.
