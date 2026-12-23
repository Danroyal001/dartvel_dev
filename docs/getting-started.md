# Getting started

Every command on this page was run against a fresh project before it was
written. Where something is unfinished, it says so rather than being left out.

Dartvel is released software. Some parts are partial or only designed; read
[the status section of the README](../README.md#status-read-this-first) to tell which before
you depend on one.

---

## Prerequisites

- **Flutter 3.47 or newer, with Dart ≥ 3.13.** One floor, declared by every
  Dartvel package and by `dartvel_mix`, Dartvel's fork of `mix`.

  Parts of Dartvel would resolve on an older Dart — the backend packages only
  need 3.9, which is what `code_assets` requires — but declaring that
  separately is how a target gets measured against the wrong number, so
  Dartvel declares one. If your Dart is below 3.13, `pub get` says so directly
  instead of failing later on a transitive package you did not choose.
- **Rust and `cbindgen`** if you want the native backend runtime. Without them
  the native asset build skips with a message and the rest still works.
- Platform toolchains only for the platforms you build. `dartvel doctor`
  reports what is missing before you need it. `dartvel doctor --conventions`
  checks DV-CONV-0xx rules; `dartvel build --strict` treats warnings as errors.

---

## Create a project

```bash
dartvel create hello_dartvel
```

As with `flutter create`, the folder names the project: this makes
`hello_dartvel/` and a package called `hello_dartvel`. `dartvel create .` uses
the current folder. With no folder, `dartvel create` asks whether the current
folder is the one: press Enter to use it, or type a name to create that folder
instead. Where there is no terminal to ask at, the current folder is used.

`new` is an alias. `init` does the same in a folder with no project in it. In
an existing Flutter project it adds Dartvel instead, the dependency and the
`dartvel:` key and nothing else, and `dartvel init --dry-run` shows what it
would change first.

Flags for `create`:

| Flag | Default | Effect |
|---|---|---|
| `--project-name` | the folder's name | Package name, when it should differ from the folder's |
| `--domain` | asked | Your web domain (`sigmadev.digital`); the app id becomes `digital.sigmadev.<name>` |
| `--org` | from `--domain` | Organisation, reverse-domain (`digital.sigmadev`), instead of `--domain` |
| `--[no-]web` | on | Include web |
| `--[no-]mobile` | on | Include Android and iOS |
| `--[no-]desktop` | on | Include Linux, macOS, Windows |
| `--[no-]ssr` | — | Enable SSR/SSG features |

The application id goes into `pubspec.yaml` as `dartvel.app.id`. App stores
know an app by that id for good, so `dartvel create` never writes `com.example`:
it uses `--domain`/`--org`, else `domain:` (or `org:`) in `~/.dartvel/config.yaml`,
else it asks. With no terminal to ask at and nothing given, it stops and writes
nothing. `dartvel build` refuses native targets while the id is missing or a
placeholder, and writes it into every generated native folder (Android
`applicationId` and `namespace`, Apple bundle ids camel-cased as Flutter makes
them, Linux, Windows, Tizen and webOS ids). `dartvel doctor` reports it.

It scaffolds a Flutter project with Dartvel configuration, writes `.env` and `.env.example`,
and runs `flutter pub get`. Native platform folders (`android/`, `ios/`, `web/`, `linux/`,
`windows/`, `macos/`) are ephemeral build outputs: `dartvel create` writes none of them,
and `.gitignore` ignores them. When you run `dartvel build <platform>` or `dartvel dev`/`run`
for a device, Dartvel auto-generates the missing platform scaffold quietly and applies launcher
identity, splash screens, deep links, and other native configuration from your `pubspec.yaml`.

## What you get

```text
lib/
  main.dart
  pages/
    index.dart
    index.loading.dart
    index.error.dart
  models/
  backend/
    functions/
      health.get.dart
      contact.dart
  components/
  styles/
  services/
assets/
test/
  widget_test.dart
```

Configuration lives in `pubspec.yaml` under `dartvel:`:

```yaml
dartvel:
  backendHost: 0.0.0.0
  backendPort: 3000
  devBackendHost: http://localhost:3000
  prodBackendHost: https://api.hello-dartvel.com
  pagesDir: lib/pages
  backendDir: lib/backend
```

`pagesDir` and `backendDir` are defaults, not requirements — point them
elsewhere and generation follows.

An application serving more than one customer configures tenancy in the same
place:

```yaml
dartvel:
  tenancy:
    isolation: shared-database   # or schema-per-tenant, database-per-tenant
    source: subdomain            # or header, path-prefix, query-parameter
    header: X-Tenant             # when source is header
    queryParameter: tenant       # when source is query-parameter
    ignoredHostLabels: [www]     # www.example.com is the site, not a tenant
    require: true                # refuse a request that names no tenant
```

Every key is optional and the defaults are the ones above. A value Dartvel
does not implement fails the build rather than being ignored: a misspelled
`isolation` left on the floor would run the shared-database default while the
pubspec says otherwise, and every query would still return rows.

Under `database-per-tenant` the application also has to say how to open one
tenant's database, with `DV.Database.configureTenantDatabases(...)`, since the
build cannot know. Which models carry a tenant is per model, with
`@DVModel(tenantScoped: true)` — a table deliberately shared between tenants,
a currency list or a country table, would be broken by a predicate it never
asked for.

An application's name and icon are said once, under `dartvel.pwa`, and every
build uses them:

- web: the manifest and icons;
- Android and Fire OS: the launcher label and the `ic_launcher` icon at every density;
- iOS: `CFBundleDisplayName` and every icon in `AppIcon.appiconset`, flattened onto
  `backgroundColor` because the App Store refuses transparency;
- macOS: `CFBundleName` (menu bar and Dock), `CFBundleDisplayName` and the app icon set;
- Windows: the window title, the version resource's name and `app_icon.ico`;
- Linux: the window title, and the desktop entry's `Name` and `Icon` (installed under the
  bundle's `share/icons`), unless `dartvel.desktop` names its own.

The embedded TV targets (Tizen, webOS, eLinux, tvOS, Fuchsia) do not take them yet.

```yaml
dartvel:
  pwa:
    name: EatingToday Kitchen   # the full name
    shortName: EatingToday      # what a launcher shows; default: name
    icon: assets/icon.png       # default: assets/icon.png (web/ is build output)
```

With neither set, the native folders are left as `flutter create` wrote them.

Every platform shows something before an application's first frame, and the
files `flutter create` writes make it white. `dartvel build` writes a splash
instead, with nothing configured, and this is how to say what it looks like:

```yaml
dartvel:
  splash:
    color: "#0A0D13"            # default: pwa.backgroundColor, then #FFFFFF
    darkColor: "#0A0D13"        # default: color if one is declared, then #121212
    image: assets/splash.png    # default: the project icon, if it has one
    darkImage: assets/splash-dark.png
    imageWidth: 120             # logical pixels; default reads the image as 4x
    android12Image: assets/a12.png  # Android 12+ draws this in its own splash
    overwrite: false            # replace a launch screen designed by hand
    enabled: true
```

Images are PNG. On the web the splash is in `index.html` and in every
prerendered page, painted before any script runs and removed on the first
frame. On Android it is the launch background and the Android 12 splash; on
iOS the launch storyboard; on macOS the view's colour until it draws. Dartvel
replaces those files only while they are still Flutter's templates or carry
its `dartvel:splash` marker, so a launch screen you designed stays yours
unless `overwrite` says otherwise. Per-target detail is in
[build-targets.md](build-targets.md#launch-splash).

On the web, `DVImageView` fetches an image at the width its slot needs, the
way a `srcset` does: its laid-out width times the screen's pixel ratio,
snapped to a fixed set of widths, so a phone downloads the 640-pixel file
rather than the 3840. And a link that preloads a page prefetches that same
file for the visitor's screen.

```yaml
dartvel:
  images:
    widths: [640, 750, 828, 1080, 1200, 1920, 2048, 3840]  # default: Next.js's, plus 16 to 384
    quality: 75                  # JPEG quality, 1 to 100
    remoteHosts:                 # a web server resizes images from these, and only these
      - cdn.example.com
      - "*.images.example.net"   # its subdomains, not images.example.net itself
```

`dartvel build web` writes every raster image declared under
`flutter.assets` at each of those widths narrower than the image, into
`assets/_dartvel/img/<width>/`, so a static host needs no server to serve
them; an image narrower than a slot is used as it is, never enlarged. A
`dartvel build web-server` also answers `/_dartvel/image?src=&w=&q=`, which
resizes an image from one of the `remoteHosts` on its first request and keeps
it. The limits are deliberate:

- A width outside the list is refused, so the number of files per image is
  the length of the list, and nobody else chooses how much resizing the
  server does.
- A host not in `remoteHosts` is refused before anything is fetched, and a
  redirect from an allowed one is not followed. An endpoint that fetches any
  address it is given reaches whatever the server can reach.
- WebP only replaces PNG. The encoder writes lossless WebP, which is smaller
  than a PNG and larger than a JPEG of a photograph, so a JPEG stays a JPEG.
  A GIF is served as it is: resizing it would keep one frame of an animation.
- A static build has no server, so a remote image there is fetched as it is.
- Only `DVImageView` does this. `Image.asset` and `Image.network` fetch what
  they are given.

---

## Generate

```bash
dartvel routes
```

This writes `lib/dartvel_client/`: the router, the typed backend client,
configuration, environment access, and generated model helpers.

**Generated output is not meant to be committed.** The scaffold's `.gitignore`
excludes it. Anyone cloning your project runs generation before the app will
compile — including your CI.

`dartvel build <target>` runs generation for you, so `routes` is only needed
when you want the client refreshed without a build.

---

## Add a page

Routing is file-based. Create `lib/pages/about.dart`:

```dart
import 'package:flutter/widgets.dart';

import '../dartvel_client/dartvel_client.dart';

@DVPage(title: 'About')
@pragma('vm:entry-point')
Widget _aboutPage(BuildContext context) => DVBox.list([
      const DVText('About this app'),
    ]);
```

Run `dartvel routes` and `/about` exists.

Two rules that will otherwise cost you an afternoon:

- **The annotated function is private.** `_aboutPage`, not `aboutPage`.
  Dartvel generates the public API from it, and a public annotated input is a
  hard error with a rename message.
- **Do not build a `Scaffold`.** `@DVPage` owns the page shell. Put
  `showAppBar`, `title`, `centerTitle` and the rest on the annotation.

The body can be an expression or a block. The generated `index.dart` keeps its
annotated input to one line and calls a public helper, which is a style choice
rather than a requirement.

Dynamic segments come from the filename: `lib/pages/users/[id].dart` becomes
`/users/:id`.

---

## Add a model

```dart
@DVModel()
class const _User({
  required final String slug,
  required final String name,
  required final bool published,
});
```

Private again, and for the same reason: `_User` generates the public `User`,
and application code uses `User` — never `_User`.

That gives you `User.Form(...)`, `User.List(...)`, `User.Table(...)` and
`User.Page(...)`, plus schema, CRUD, validation, serialization and equality.

---

## Add a backend function

`lib/backend/functions/greet.get.dart`:

```dart
import 'package:dartvel_core/dartvel.dart';

@DVBackendFunction()
Future<String> _getGreeting(String name) async => 'Hello, $name';
```

Call it from a page as `await getGreeting(name: 'Ada')`. The generated client
takes every argument by name, whatever order the function declares them in.
The filename decides the route, `GET /api/greet`; the annotation decides the
rest, and `@DVBackendFunction(rawPath: '/greet')` serves it at a path of its
own instead.

The same rule applies: the annotated function is private.

---

## Run and build

```bash
dartvel dev                 # development server
dartvel build web
dartvel build linux
dartvel doctor --target macos
```

`dartvel build` checks host support and toolchains **before** doing any
generation work, and skips a target the host cannot build rather than failing
the whole run. Missing tools are named; Dartvel offers to install the ones it
can fetch unattended and prints instructions for the licence-gated ones — it
will never silently install Xcode, Visual Studio, the Android SDK or Tizen
Studio.

Per-target status, evidence, and setup: [build-targets.md](build-targets.md).

---

## Import one thing

```dart
import 'package:hello_dartvel/dartvel_client/dartvel_client.dart';
```

That barrel exports Dartvel core, the Flutter primitives, generated functions,
routes, configuration, environment access and model helpers. Import it rather
than the generated files beside it — those are implementation detail and their
names are not a stable surface.

---

## What is not finished

Being specific, because a getting-started guide that oversells is worse than
none:

- **Not every build target is proven the same way.** Some are built and
  inspected, some are run and photographed in CI, and Fuchsia does not build.
  [build-targets.md](build-targets.md) has the status and evidence per target;
  an inspected artifact proves the build compiles and links, not that the
  application starts.
- **`dartvel build webos` skips.** LG's `flutter-webos` bundles Dart 3.10.9,
  below the 3.13 floor, so it cannot resolve a Dartvel project. CI assembles a
  webOS package from stock Flutter and LG's ARM engine instead, and it renders
  on ARM under emulation and in a Wayland window. It has not been run on a
  television.
- **`dartvel build sony-elinux` builds release bundles only**, assembled from
  the Linux desktop release build and Sony's embedder rather than through
  `flutter-elinux`, and it skips when those embedder artifacts are not
  installed. CI runs debug and release bundles on a virtual device.
- **Fuchsia** is blocked: its embedder's Flutter is older than Dart 3.4 and
  cannot resolve Dartvel's example.
- **Terminal rendering** (`dartvel build linux-cli`) runs the example in a
  pseudo-terminal in CI through the `dartvel_cli_flt` embedder. It does not
  fall back to a desktop build: a `-cli` binary that contained a GUI would be
  the opposite of what the suffix promises.
- **HTTP/3 is implemented and verified against a live server**, alongside
  HTTP/2. Early Hints arrive over HTTP/2 only — no Rust crate surfaces 1xx
  responses over HTTP/3, which is a crate gap rather than a protocol limit.
- Several provider integrations are partial. `docs/spec-status.json` records
  every specification section with what is present and what is absent, and
  `dart run tool/spec_status_check.dart` fails if a claim cites evidence that
  does not exist.

---

## Where to look next

| | |
|---|---|
| Per-target build status and evidence | [build-targets.md](build-targets.md) |
| Outbound HTTP, protocols, early hints | [http-transport.md](http-transport.md) |
| The full design specification | [../NEW_SPEC.md](../NEW_SPEC.md) |
| What is built, per spec section | `docs/spec-status.json` |

`NEW_SPEC.md` is a **design specification, not a description of what ships
today**. Where it and the code disagree, the code wins.

Page and backend middleware belongs on the declaration:
`@DVPage(middleware: [DVMiddlewares.auth])` and
`@DVBackendFunction(middleware: [DVMiddlewares.rateLimit])`.
The ordered list runs before the page or function. The old `@DVUseMiddleware`
annotation remains a deprecated alias; `dartvel doctor --conventions` reports it.

The application entry imports its generated client and starts Dartvel:

```dart
import 'dartvel_client/dartvel_client.dart';

void main() => DV.run();
```

Pure Dartvel apps omit `@DVAppRoot`. The generated root uses the generated router
and Dartvel theme. Launch opens `lib/pages/index.dart`; a root `_guard.dart` can
redirect it. `DV.run()` takes nothing: the process's arguments reach it through the entry `dartvel build` generates.

Declare startup work in a separate file, using a private function:

```dart
@DVBoot()
void _configure(DVBoot boot) {
  DV.Notifications.mail.useProvider(DVMemoryMailProvider());
}
```

Boot hooks run in every entry their code can run in, not only the app: the app
before its root, and the web server, a worker and a cron process after providers
and modules are up and before they serve. They run in file path and declaration
order, once per process, and nothing about them waits for a UI.

A hook in a file that imports Flutter (or the client barrel) can only run in the
app, so the server leaves it out. Put work a server or a headless application
needs in a file that imports only `package:dartvel_core`. `entries:` narrows a
hook further:

```dart
@DVBoot(entries: {DVEntryKind.server})
void _warmIndex(DVBoot boot) => DV.global<SearchIndex>(SearchIndex.open());
```

A hook that names `server` from a file importing Flutter is refused at generation
(`DV-RUN-008`).

An existing Flutter host can declare `@DVAppRoot()` on a private function taking
`BuildContext` and `DVAppParts`; use `parts.router` in its MaterialApp, CupertinoApp
or WidgetsApp.

Run `dart run dartvel_cli:dartvel doctor --conventions` in application CI after
client generation. It exits nonzero for violations. Keep build warnings visible;
use `dartvel build web --strict` to refuse them during a build.
