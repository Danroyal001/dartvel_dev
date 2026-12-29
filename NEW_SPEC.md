# Dartvel Specification

This is the design of the whole platform. Parts of it are built and parts are
not yet. Each section that describes a surface opens with two labels:
stability says how much its shape can still change, and status says how much
of it exists in code. The labels are recorded in `docs/spec-status.json` with
the files that prove them, and `dart run tool/spec_status_check.dart` fails
when a cited file is missing or a label here disagrees with the index.
Specification Status, near the end, explains both labels.

Last checked against `main` on 2026-09-17.

# Dartvel: The Complete Vision

> **Flutter's Laravel, Flutter's Expo, Flutter's Next.js, Flutter's Hasura.**
>
> A batteries-included, AI-native, full-stack platform for building Flutter applications.

Flutter remains the rendering engine.

Dartvel becomes the platform. 

---

# Philosophy

Developers should primarily write:

* Pages
* Models
* Backend Functions
* UI
* Business Logic

Everything else should be generated.

---

# Design Goals

* Dart-first
* AI-first
* Convention over configuration
* Zero boilerplate
* End-to-end type safety
* Batteries included
* Compile-time generation
* Production ready
* Native performance
* Flutter compatible

A Dartvel application is a normal Flutter and Dart application. Every Flutter
and Dart feature works exactly as it does without Dartvel, every Dartvel
feature works beside it, and **an application never carries a subsystem it did
not use**. There is no profile to choose, no compatibility mode, and nothing to
eject from, because nothing was taken away. Adoption says what that costs to
make true for a project that already exists.

---

# Project Structure

Stability: `Contract` · Status: `Partial`

```text
lib/
  pages/
  models/
  backend/
  components/
  styles/
  services/
  main.dart
```

`main.dart` is one line in every Dartvel application, on every target (see
*Application Entry*):

```dart
void main() => DV.run();
```

These paths are the defaults. Projects may override them under the `dartvel:`
key in `pubspec.yaml` (`pagesDir`, `modelsDir`, `backendDir`, `componentsDir`,
`stylesDir`, `servicesDir`), including glob patterns for file groups,
directories, and subdirectories. Glob patterns are designed and not built:
today each key takes one directory. The `dartvel:` key may also point to a
Dart config file:

```yaml
dartvel: dartvel_config.dart
```

That file must expose a public class extending `DartvelConfig`. The class name
must start with an uppercase letter and must not start with `_`, so the CLI can
import it. YAML config is internally normalized into the same strongly typed
config shape.

## Application id

An application has one id, `dartvel.app.id`, a reverse-domain name such as
`digital.sigmadev.shop`. App stores tie an application to its id for good, so
it is declared once and every platform is built with it:

```yaml
dartvel:
  app:
    id: digital.sigmadev.shop
```

- Without `id`, `dartvel.app.domain` (`sigmadev.digital`) reversed plus the
  package name is the id, and then the older `dartvel.org` plus the package
  name. There is no default.
- `dartvel build` refuses every installed target (android, fireos, ios, macos,
  linux, windows, tizen, webos, tvos, sony-elinux) before generating anything
  while the id is missing, malformed or a template placeholder (`com.example`,
  `org.example`, `com.yourcompany`, `io.flutter`, `com.flutter.app` and the
  like), with the fix in the message. Web and the server carry no id.
- The native folders are generated, so the build writes the id into them
  every time: Android `applicationId` and `namespace` (moving the activity's
  package with it), the Apple bundle ids (camel-cased where the id has `_`, as
  `flutter create` makes them; tests and extensions keep their suffix), Linux
  and eLinux `APPLICATION_ID`, the Windows company, Tizen's package and app id,
  and webOS's (lowercase, `-` for `_`). A Linux package uses it unless
  `dartvel.package.appId` names another.
- `dartvel create` never writes `com.example`. It takes `--domain` or `--org`,
  else `domain:`/`org:` in the developer's `~/.dartvel/config.yaml`, else asks;
  with nobody to ask it writes nothing and exits 64.
- `dartvel doctor` reports the id, and any committed native folder still
  carrying a placeholder.

No controllers.

No repositories.

No DTOs.

No hand-maintained route maps. Pages are routes by file, routes declared in
code generate the same typed map (Routing: Config routes), and both are
checked against each other at build time.

No signal folders.

---

# Application Entry

Stability: `Draft` · Status: `Partial`

The generated Flutter application entry, boot hooks and optional Flutter host root are built. Server/headless entries and the complete shutdown sequence remain designed.

Every Dartvel process starts in one function:

```dart
// lib/main.dart
import 'package:my_app/dartvel_client/dartvel_client.dart';

void main() => DV.run();
```

That line is the same in a phone app, a desktop app, a web build, a terminal
build, a pure Dart server or CLI, and a television. It does not grow. Whatever
an application needs to customize — its root widget, the work it does at boot —
is declared elsewhere (see *Customizing boot*), so that the entries Dartvel
generates and which never pass through `main` boot exactly the same way.

## One name, and why it is `run`

`DV.run` starts more than an app. It starts a server, a queue worker, a cron
process, a command-line tool, a headless home-widget refresh, a background job
woken by a push message, and — compiled rather than executed — the firmware of
a microcontroller. Most of those have no widgets, so naming the function after `runApp` would describe the
one case in which it is least needed.

There is no `DV.runApp`, `DV.runServer` or `DV.runHeadless`. One function reads
what kind of process it is in and boots that. A second name for the same job is
how two boot paths start to disagree.

Flutter's own `runApp` keeps working — see *Plain `runApp` still works*.

## Signature

```dart
static Future<void> run([List<String> args = const <String>[]]);
```

- `args` is the process's command line. On the web, and on targets with no
  command line, it is omitted.
- The future completes when the process is shutting down: when the last window
  closes under the exit policy, when a server is asked to stop, when a command
  or a headless entry finishes. A `main` that does not await it is fine; the
  process lives as long as the platform keeps it.
- Calling `DV.run` twice in one isolate is `DV-RUN-002`, and the second call
  does nothing.
- This replaces the earlier `DV.run(Widget app)`, a thin wrapper around
  `runApp`. The old signature is removed rather than
  deprecated; `dartvel migrate-code` rewrites `DV.run(MyApp())` and
  `runApp(...)` into `DV.run()` plus an `@DVAppRoot` holding the old root.

## What entered the process

The first thing `DV.run` decides is **what kind of process this is**. The
answer is a `DVEntry`, readable for the life of the process:

```dart
DV.Platform.entry          // DVEntry
DV.Platform.args           // List<String>, as passed to DV.run

sealed class DVEntry {
  const factory DVEntry.app() = DVAppEntry;                 // a GUI
  const factory DVEntry.terminal() = DVTerminalEntry;       // cells, not pixels
  const factory DVEntry.server(DVServerRole role) = DVServerEntry;
  const factory DVEntry.command(String name) = DVCommandEntry;   // @DVCommand
  const factory DVEntry.homeWidget(DVHomeWidgetRequest request) = DVHomeWidgetEntry;
  const factory DVEntry.background(DVBackgroundTask task) = DVBackgroundEntry;
  const factory DVEntry.push(DVPushDelivery delivery) = DVPushEntry;
  const factory DVEntry.worker(String task) = DVWorkerEntry;     // DV.Workers
  const factory DVEntry.embedded(String project) = DVEmbeddedEntry; // brownfield
  const factory DVEntry.test() = DVTestEntry;
}

enum DVServerRole { all, web, worker, cron }
```

It is resolved from four inputs, in this order, and never guessed:

1. **The entry point that was called.** Dartvel generates one entry function per
   headless surface (*Generated entry points*, below). Each passes its own
   `DVEntry` to the runtime, so a widget refresh can never be mistaken for an
   app launch.
2. **The build.** The target and presentation are compiled in
   (`DARTVEL_PLATFORM`, already stamped for `visionos`; the `-cli`/`-tui`
   suffix; a backend build). A terminal-only build cannot resolve to `app`,
   because it contains no GUI backend.
3. **The environment.** `DARTVEL_ROLE` selects a server's role, as *Deployment*
   already specifies.
4. **The arguments.** `--tui` in a dual-mode build, a command name in a CLI, a
   deep link or file path on desktop.

Application code rarely reads `DV.Platform.entry`. It exists so a boot hook can
skip work an entry does not need, and so diagnostics can say which entry
produced them.

## The boot sequence

`DV.run` is what drives `DV.lifecycle.app`. Each phase is a state transition, so
Studio, the CLI and `dartvel inspect` see the same boot the application does.

| Phase | Lifecycle state | What happens | Entries |
|---|---|---|---|
| 0 | `uninitialized` | nothing has run | — |
| 1 | `initializing` | guarded zone; `FlutterError.onError` and `PlatformDispatcher.onError`; isolate error listener; log sinks; generated configuration; secrets resolver; the device application key; the kiosk watchdog, armed here because it must catch a hang in everything after it | all |
| 2 | `initializing` | **surface selection**: single-instance check (a second desktop launch forwards its arguments to the first and exits here, before Flutter is initialized, so it costs milliseconds); GUI or terminal for a dual-mode build, including the no-display prompt | `app`, `terminal` |
| 3 | `booting` | providers the project declared (auth, cache store, database, queues, storage, push); modules mounted in dependency order, each through its `DVModuleLifecycle`; the offline store opened; declared kiosk policy applied | all, filtered by usage |
| 4 | `booting` | the application's `@DVBoot` functions, in declaration order | per their declared entries |
| 5 | `booting` | the surface comes up: the root widget for `app`/`terminal`; declared kiosk windows; workspace restore; the listener for `server`; the job for a headless entry | per entry |
| 6 | `ready` | `app`: the first frame of the first route has been presented. `server`: the listener accepts. Headless: the result has been written | per entry |
| 7 | `ready`, then app states | deferred start-up work, never awaited by the first frame: crash report from the previous run sent; protocol handshake; flag rule sync; OTA check; offline replay; push token refresh | client entries |
| 8 | `shuttingDown` → `stopped` | logs and spans flushed; stores closed; the single-instance lock released; a server drains in-flight requests and stops its queue worker cleanly | all |

Three rules hold the sequence together:

- **Nothing before `ready` waits on the network.** A protocol handshake, a flag
  sync, an OTA check and a token refresh are all phase 7. A launch that blocks
  on a server is a launch that hangs in a lift. `dartvel analyze` reports a
  `@DVBoot` function that awaits a network call before the first frame
  (`DV-RUN-007`).
- **Usage decides what boots, per entry.** The preprocessor already strips
  subsystems a project never uses (*Adoption*). `DV.run` extends that per entry:
  a home-widget refresh opens the shared store and the offline store and nothing
  else; it does not mount the router, open windows, start model sync or check
  for updates. A boot that does less is a boot that fits inside the time
  Android and iOS give a background task.
- **Failure has a page, not a red screen.** A boot phase that throws moves the
  lifecycle to `failed`. An `app` entry renders the generated boot-failure page
  (*Error, Empty, and Loading States*) with a retry; a `server` exits non-zero
  with the phase that failed; a headless entry records the failure and leaves
  the previous frame in place. Each reports `DV-RUN-004` naming the phase.

## Customizing boot

`main` never grows, because the generated entry points cannot see what is
written in it. Customization is declared, like everything else, as a private
generation input that the generator wires into **every** entry.

### Work at boot

```dart
@DVBoot()
Future<void> _registerPayments(DVBoot boot) async {
  DV.global<PaymentGateway>(
    PaystackGateway(secret: DV.Secrets.get('PAYSTACK_SECRET')),
  );
}

@DVBoot(entries: <DVEntryKind>{DVEntryKind.app, DVEntryKind.homeWidget})
void _registerClock(DVBoot boot) => DV.global<Clock>(SystemClock());
```

- Runs in phase 4, after providers and modules, before the surface comes up.
- `entries:` limits which entries run it. The default is every entry the
  function's code can run in: a boot function that touches a backend-scoped
  secret is server-only by construction, the same reachability rule
  `DV-SECRETS-001` uses.
- Several `@DVBoot` functions run in declaration order across files, sorted by
  path, so the order is stable and reviewable.
- A boot function sees what its own file imports, the client barrel included:
  it may call the application's generated functions and data models, and what
  analyses clean in its file builds for every target.
- `DV.lifecycle.app.listen(...)` keeps working for code that would rather
  observe. `@DVBoot` exists because a listener registered in `main` is never
  registered in a generated entry.

### The root widget

Dartvel builds the root itself: a `MaterialApp.router` over the generated
router, with the theme from *Theme* tokens (`dartvelDefaultTheme` until tokens
are declared), the locale from `DV.I18n`, and the title from `dartvel.pwa.name`.
Pure Dartvel apps omit `@DVAppRoot`. The annotation is optional and exists for an existing Flutter application bundling its MaterialApp, CupertinoApp or WidgetsApp. Such a host declares it once:

```dart
@DVAppRoot()
Widget _appRoot(BuildContext context, DVAppParts parts) => MaterialApp.router(
      title: 'Acme',
      theme: AcmeTheme.light,
      darkTheme: AcmeTheme.dark,
      routerConfig: parts.router,
      locale: parts.locale,
      localizationsDelegates: parts.localizationsDelegates,
    );
```

`DVAppParts` carries what the root must not drop: the router, the locale and
its delegates, the theme mode, and the builder Dartvel wraps around every route
(boot-failure page, offline banner, background-task tray, Studio's editor
overlay where mounted). A root that ignores `parts.router` is a build error
(`DV-RUN-006`), because an application whose root does not use the generated
router has every route generated and none reachable.

The same `@DVAppRoot` is used by snapshot-rendered home widgets, so a widget
picks up the application's theme rather than Flutter's default.

## Plain `runApp` still works

A Dartvel application is a normal Flutter application, so this keeps working:

```dart
void main() => runApp(MyApp());   // MyApp uses createDartvelRouter()
```

What it cannot have is the work that must happen before the first frame. The
first time the generated router builds while `DV.lifecycle.app` is still
`uninitialized`, Dartvel performs the parts of phases 1 and 3 that are safe to
do late — logging, configuration, secrets, providers, modules, `@DVBoot`
functions — moves the lifecycle to `ready`, and reports **once**
(`DV-RUN-001`) which features are inactive and why:

- crash capture before the first frame (errors raised earlier are Flutter's
  default handling);
- the single-instance lock and argument forwarding;
- workspace restore before the first frame, and declared kiosk windows at boot;
- dual-mode terminal selection;
- the watchdog's start-up arm.

Nothing fails. The features above report their own degradation codes when used,
as every other unavailable capability does.

`dartvel doctor` suggests the one-line change, and `dartvel migrate-code`
offers a printed-then-applied rewrite of the common shape
(`runApp(createDartvelApp())` → `DV.run()` plus an `@DVAppRoot` holding the
old `MaterialApp`). It is never applied on `dartvel init`: adoption writes
nothing over a project's own code.

## Generated entry points

A process started by the operating system for a reason other than "the user
opened the app" does not enter through `main`. Dartvel generates the entry
functions those starts need, into `dartvel_client`, one per surface the project
uses:

```dart
// generated — dartvel_client/entries.g.dart
@pragma('vm:entry-point')
Future<void> dartvelHomeWidgetEntry(List<String> args) =>
    DVRuntime.enter(DVEntry.homeWidget(DVHomeWidgetRequest.fromArgs(args)));

@pragma('vm:entry-point')
Future<void> dartvelBackgroundEntry(List<String> args) => ...;

@pragma('vm:entry-point')
Future<void> dartvelPushEntry(List<String> args) => ...;
```

`DVRuntime.enter` is the body of `DV.run` with the entry already decided; it is
the framework's and not in the application barrel. A generated entry and `main`
therefore cannot boot differently: there is one sequence, entered from more
than one door.

| Entry | Generated when the project uses | Started by |
|---|---|---|
| `dartvelHomeWidgetEntry` | `@DVHomeWidget` | a widget refresh (Android receiver/WorkManager, iOS background refresh, Windows widget provider) |
| `dartvelBackgroundEntry` | `@DVClientCron`, offline models, OTA prefetch | WorkManager, `BGTaskScheduler`, a desktop or embedded timer |
| `dartvelPushEntry` | push with data messages | FCM data message, APNs background notification, Web Push in a service worker |
| `dartvelWorkerEntry` | `DV.Workers` | the worker pool, per isolate or web worker |
| `dartvelEmbeddedEntry_<project>` | `--brownfield` | the host application |

Entries for surfaces a project does not use are not generated, and the native
glue that would start them is not written.


## End to end, per target

The table is the contract. Each row says which entries a target has, what
`DV.run` brings up for an `app` entry, and the label it carries.

| Target | Entries | `app` surface | Label |
|---|---|---|---|
| Android, Fire OS | app, homeWidget, background, push, worker, embedded | `FlutterActivity`, engine group shared with headless entries | `Supported with limitations` |
| iOS, iPadOS | app, background, push, worker, embedded; home widgets produced by the app (below) | `FlutterAppDelegate` | `Supported with limitations` |
| macOS, Windows, Linux | app, terminal (opt-in), background (while running), worker, embedded | native window; single-instance; tray-resident exit policy | `Supported with limitations` |
| Web (JS, wasm), static and web-server | app, push (service worker), worker | `<flutter-view>`, path URL strategy, takeover from server HTML | `Supported with limitations` |
| Browser extensions | app (popup, options, side panel), background | extension page | `Experimental` |
| VS Code | app (webview) | `VSCodeWebViewHelper` | `Experimental` |
| `<desktop>-cli`/`-tui`, `fuchsia-cli` | terminal, worker | terminal embedder | `Experimental` |
| Server, CLI (pure Dart) | server, command, worker | none — no UI runtime linked | `Supported` |
| Tizen, webOS, tvOS | app, worker | vendor embedder, remote-key mapping | `Experimental` |
| Sony eLinux bundle and images | app, background, worker | DRM/EGL fullscreen, systemd supervision | `Experimental` |
| Horizon OS, visionOS, Android XR | app (panels), plus Android's entries on Horizon | as the base platform | `Experimental` |
| Wear OS | app, homeWidget (Tiles), background, push | `FlutterActivity` | `Experimental` |
| watchOS | complications only (below) | none — no Flutter embedder | `Unsupported` → complications |
| Microcontrollers (`mcu`) | app, compiled to firmware — see *Microcontrollers* | LVGL display, drawn by generated firmware | `Partial` |

### Android and Fire OS

- **App.** `MainActivity` is the `FlutterActivity` Flutter generates. Its engine
  is created from a `FlutterEngineGroup` that the generated `Application` class
  owns, so a headless entry that already ran in the process (a widget refresh,
  a push) and the app share the group: the second engine costs a few megabytes
  rather than a whole engine, and the shared store, the offline store and the
  device key are already open.
- **Process started without an activity.** Android starts the process for a
  broadcast receiver, a `WorkManager` job or an FCM service with no activity.
  The generated Java/Kotlin glue starts an engine from the group at the right
  generated entry, passes the request as arguments, waits for the entry's
  future, and returns. `main` is never called, and no window is created.
- **Budget.** A `WorkManager` worker has minutes; a broadcast receiver has
  seconds. Receivers never run Dart directly; they enqueue unique work, so a
  slow boot is a late widget, never an ANR.
- **Lifecycle.** `AppLifecycleListener` maps to `backgrounded`, `suspended`,
  `resuming`. The process being killed in the background is not
  `shuttingDown`; nothing can run then, which is why log files and the offline
  queue are written as they go rather than at exit.
- **Deep links** arrive as the initial route, before the first frame, through
  the generated router; middleware runs before presentation as for any route.

### iOS and iPadOS

- **App.** `FlutterAppDelegate`, with the engine created by the generated
  delegate subclass so it can also start headless engines.
- **Background.** `BGTaskScheduler` refresh and processing tasks launch the
  app's own process; the generated Swift handler starts an engine at
  `dartvelBackgroundEntry` and completes the task when the future does. The
  system decides when, and may never; *Scheduling* already says so, and
  `DV.Schedules.capability(...)` reports it.
- **Push.** A background (content-available) notification starts the same way
  at `dartvelPushEntry`. A *notification service extension* is a separate
  process with a small memory limit and no Flutter engine; Dartvel does not run
  Dart there. Rich-notification mutation, where used, is generated Swift.
- **Home widgets** run in a WidgetKit extension that cannot host Flutter. The
  app produces their frames; see *Home Widgets*.
- **Scenes.** A second `UIScene` (iPad multi-window) is another engine in the
  group entering as `app` with its route; it does not boot the process again.

### macOS, Windows, Linux

- **Arguments are routed, not parsed by the application.** A deep link, a
  `dartvel://` URL, a file opened through a file association, or `--tui` reach
  `DV.run()` through the entry `dartvel build` generates, which keeps the
  process's arguments; `DV.run` turns a link or a file into
  `DV.Window.open(..., external)` after `ready`, so it is idempotent by URL as
  *Multi-Window* specifies.
- **Single instance** (`windowing.singleInstance`, default on) is checked by
  the **generated native runner** (C++ on Windows and Linux, Swift on macOS)
  before the Flutter engine starts: on desktop the runner starts the engine
  before Dart's `main` runs, so a check in Dart could not exit "before Flutter
  is initialized". A second launch forwards its arguments to the running
  process and exits in milliseconds; `DV.run` receives forwarded arguments and
  the lock state in phase 2. Without `DV.run` the forwarded arguments are not
  routed, and `DV-RUN-001` says so.
- **Exit policy.** Under `exit: explicit` (tray-resident) closing the last
  window hides it; `DV.run`'s future completes only on application quit.
- **Launch at login** passes `--dartvel-launched-at-login`, so an application
  can start minimized to the tray; the flag is reported by
  `DV.Platform.launchedAtLogin` and never reaches page code as an argument.
- **Background** on desktop means "while the process runs" (*Scheduling*); no
  launch agent or service is installed.

### Web — static, web-server, PWA

- **Runtime off switches.** The web-server binary reads `DARTVEL_OFF` once at
  start (process environment, then systemd credential, then `.env`): names
  separated by commas and/or white space, any case. Switches:
  `page-scroll-button`, `ssr-first`, `analytics`, `module:<id>` (a mounted
  module by its `dartvel.modules` id) and `cache-warm`. It logs which are on
  and every unknown name. The server applies them to the shell every page is
  rendered from (`DVOffSwitches.document`), so whole, streamed, refused and
  not-found pages and an `.html` file asked for by name all carry them:
  `ssr-first` serves the shell a `ssrFirst: false` build writes
  (`dvWithoutSsrFirst`; captured pages keep their layout markup inside the
  clipped `.dv-fallback` box), and the client switches (`page-scroll-button`,
  `analytics`, `module:*`) go in one `<meta name="dartvel-off">` tag that
  `DVOffSwitches.current` reads once in a browser. Nothing off, or only
  server switches off, adds no tag. A native client has nothing off.
  `DVPageScrollFrame` builds no button and registers no jump frame when
  `page-scroll-button` is off. Analytics modules check
  `DVOffSwitches.current.moduleOff(id, groups: [analytics])` in their start
  function; switched off they subscribe to nothing, report themselves
  unconfigured whatever is configured later, and refuse to forward on the
  backend.
- **Rendered-page cache warm.** After `serve()` binds, it renders every
  static route `dvMayCacheRenderedPage` allows into the rendered-page cache,
  sequentially with a short delay, stopping when the server stops: once with
  no Accept-Language and, when the pages declare a default locale through
  their alternates, once with it, on the host the manifest's `siteUrl`
  names. It logs the count and the time. `cache-warm` turns it off. The
  cache key holds the URL and only `host`, `x-forwarded-host`,
  `accept-language`, `x-dartvel-theme`, `x-dartvel-locale`, `sec-gpc`, the
  tenant header (all headers when an application resolver picks the
  tenant); per-visitor headers no longer split entries.
- `main()` takes no arguments: `void main() => DV.run();`.
- Phase 1 sets the path URL strategy before the router exists, so a reload at
  `/users/42` is `/users/42` and not `/#/users/42` — the canonical-URL rule
  *Routing* depends on.
- **Takeover from server HTML.** A static or web-server page already contains
  the route's HTML, its semantic fallback and, where used, its server state.
  `DV.run` reads that embedded state in phase 5, so the first Flutter frame is
  the same page with the same data and the route's data is not fetched twice.
  `ready` is when Flutter has taken over; the fallback and the splash are
  removed then, not before.
- **The splash until the app's first frame.** Until the app has loaded, a
  page shows the splash: the logo, a pulsing "Loading…" line
  (`dartvel.splash.loadingText`) and a loading bar that follows the real
  downloads (`dartvel.splash.progress`), at every window width, with nothing
  laid over them. They are removed by the framework's internal
  `dartvel-first-frame` DOM event, which fires after Flutter's
  `waitUntilFirstFrameRasterized` completes and a fresh post-layout frame has
  rasterized, so the app is on screen before the splash goes and there is no
  blank gap; scroll metrics listeners have painted their initial scrollbar
  thumbs by then. Earlier batched timings do not release it. Flutter's own
  `flutter-first-frame` callback is insufficient: it also fires for a
  deferred frame, before anything has reached the screen.
  On the web, the router holds that engine frame while the initial route
  resolves; the page loader retains the hold until its data and deferred code
  have loaded and the content (or error page) has laid out, so the splash gives
  way to the finished page, never to a loading shell. Disposal releases the
  hold too, so a replaced pending page cannot block the application.
  A generated page whose deferred library is already loaded draws its body
  synchronously, without inserting another loading frame for a completed
  future. Resetting deferred pages clears that readiness along with the cache.
  Its UI-only route data completes synchronously too, so the outer route loader
  cannot replace an already-loaded page with a waiting frame on rebuild.
  The splash and loading bar stay above a pending Flutter view until raster
  readiness, the bar above the splash. Their working scripts raise them; when
  inline scripts are blocked, base stacking still lets the rendered app cover
  them, and the no-script browser retains its readable document.
  A browser with no script gets the page's document; screen readers read the
  document.
  *Removed:* 0.13.22 to 0.13.24 captured a picture of each public route at
  `dartvel.web.firstFrame.widths` and showed it, with an invisible text layer,
  before the app loaded. It looked finished but did nothing when pressed, and
  visitors took the site for broken, so it was removed from the framework. A
  pubspec that still sets `dartvel.web.firstFrame` (true, false or a map)
  builds, with one warning that the key is ignored and can be deleted.
- **SSR-first (on by default since 3.47.11; `dartvel.web.ssrFirst: false`
  opts out).** `dartvel.web.ssrFirst` shows each page's
  server-rendered document (the `.dv-fallback` block both the static build
  and the web server write, through the one render path) as the page from
  the first paint, instead of the splash. The build writes a style and a
  handover script into the shell's head; a page made from that shell carries
  its document first in the body, so the browser never paints the splash
  over it, and a page with no document keeps the splash. The document is its
  own fixed scroller above the Flutter view and below the loading bar, in
  the splash's colours (`splash.color`/`splash.darkColor`, so the app's
  page colours, light and dark), with links in `splash.progressColor` where
  that reads at 4.5:1. Its links are normal navigations; selection, find,
  Tab and screen readers work on it while the engine boots. At
  `dartvel-first-frame` the script waits for a selection inside it to end
  (at most 10 s), reveals the section at the top of the screen if the reader
  had scrolled (the find runtime then scrolls the app there), moves focus
  off it, fades it out over 200 ms (none with reduced motion) and marks
  `<html data-dv-app>`, which puts it back in the clipped box for find,
  crawlers and print. On by default since 3.47.11; with it off every page is byte for
  byte what it was.
  Its fields are real inputs over the boxes the app paints for them, typable
  from the first paint. Just before the app says it has drawn, it carries
  what was typed into each of its own fields of the same name (the semantics
  label the build wrote as `data-dv-field`; by order when no name matches and
  both pages have the same fields), as typing (formatters and `onChanged`
  run), with the caret or selection, and moves focus to the field the
  visitor was typing in; the handover script leaves that document field
  focused (letting go after 3 s if no app field took the keyboard) and every
  keystroke landing in it meanwhile follows into the app's field, so nothing
  is lost and typing never waits. A field never touched keeps the app's
  value. While a field typed in (or focused) has no app field of its name
  yet -- a form built after the first frame, such as a sign-in form shown
  once the session check is done -- the handover waits, the document staying
  the page, until the field is there, the address changes, or
  `dvSsrFieldHold` (6 s) passes; the app focusing its own view or semantics behind the
  document meanwhile gives the keyboard back to the document field. Once
  the app is running, focus that leaves its view for something outside it (a
  document field tapped before the handover, a platform view, another
  window) is not pulled back by the app (`DVKeyboardScroll` takes the keys
  only while the view has the platform's focus), so a field tapped between
  the app starting and the handover takes typing. With
  SSR-first, a `DVPageData.document` whose every block is already in the
  route's laid-out capture (link addresses included) is served as that
  capture under the data's head. A data document with no capture of its own (a
  parameterised route's, written from the data) is wrapped in `.dvt` and
  laid out by the theme the web-server build writes into the shell
  (`<style id="dv-ssr-theme">`, `dvSsrFirstTheme`): from every captured
  route, the usual font, size, weight, letter spacing and colours (light
  and dark) of each heading level, paragraph, list item and link, the
  column's left edge and right gutter and the first block's top at each
  captured width (linear between widths), and the median space after each
  kind of block, gated like the layout (screen, scripting, before
  `data-dv-app`). A `role="button"` pressed before the handover is marked
  `aria-busy` and pressed again on the app's semantics button of the same
  name once `data-dv-app` is set. The document keeps taking presses during
  the fade: links navigate, buttons queue, any other press is replayed on the
  element at that point (the app's semantics node) after `data-dv-app`; keys
  typed while focus is between the document field and the app's text input
  are typed into the app's field.
- **The time of day on a server-rendered page (`DVClock`).** The document is
  a build-time capture, so a page that read `DateTime.now()` served the
  build's hour while the visitor's app drew its own, and the two disagreed at
  the handover. `DVClock.now()` is one fixed instant
  (`DVClock.renderInstant`) in the capture (`window.__dvCapture`) and in the
  frame the app hands over in, and the real time after the handover
  (`dvFirstFrameShown`); off the web it is real from the first frame.
  `DVClockBuilder` rebuilds on going live and on each `tick`. What a page
  lays out or colours from the time belongs to the theme or the page's data.
- **SSR-first in the app's own look.** With `ssrFirst` on, the document is
  laid out the way the app's first frame draws the page, so the handover
  changes nothing a visitor can see. How: the build's capture already runs
  the app in Chrome for every public route. After the semantics tree
  settles it asks the app, through the capture hook
  (`globalThis.__dartvelCapture.snapshot()`, installed only under
  automation), for a paint snapshot -- `dvPaintSnapshot` in dartvel_flutter
  walks the laid-out render tree and reports every paragraph (its text,
  box, alignment, line height and each run's font family, size, weight,
  slope, colour, letter spacing and decoration), every filled or bordered
  box (colour, gradient, radii, border, shadow), every image (its source,
  box and fit) and whether each sits in the page's scroller or is pinned
  like an app bar -- and reads each link, button and field's box from the
  semantics host. It does that at each width of `dartvel.web.ssrFirst.widths`
  (default 360, 390, 768, 1024, 1366, 1920), in light and dark. The
  document itself is always read at one size, 1280 x 1024
  (`dvSemanticsReadViewport`), so what a narrow screen folds into a menu (a
  docs side menu, header links) is in every page's document and is placed
  as a real link at the widths that paint it; after the layout capture the
  tab goes back to that size before the next route is read.
  `dvSsrFirstLayout` (dartvel_core) then keeps the document exactly as it is
  -- the same headings, links, fields and order, so find, selection, Tab and
  screen readers read what they read before -- and adds three things: each
  painted run of text inside it gets an id, each link, button and field
  gets an id, and a stylesheet places each of them at its captured box in
  its captured style. Between two captured widths every box moves linearly
  (`calc(Apx + Bvw)`), which is exact for the left-aligned, centred,
  right-aligned and fluid layouts a page is built from; something on screen
  at one width and not the next switches at the midpoint. Boxes, images,
  icons and painted text that is not part of the document (decoration) are
  drawn by an `aria-hidden` layer of empty elements (text through CSS
  `content`, so it is not selectable, findable or indexed twice). Text the
  document carries that the app does not paint (a button's label for a
  screen reader) is kept for readers and hidden from the eye. A control
  whose text matched nothing painted at any width, while words are painted
  in its box (its name is not the words it paints), carries those words as
  an `aria-hidden` span of its own (`dvo`, shown only while laid out), so
  find and selection reach the words on screen and a screen reader hears
  the name once. Text in a control laid out at a width takes only words
  painted over that control's box at that width. The semantics host clips
  a box to the screen, so a box that ends at the screen's bottom or right
  edge reaches past it (by the most the control is long that way at any
  width or screen height, else a screen) and, once matched, grows to hold
  the words it took. Text with no box of its own there (a heading) leaves
  words painted in a control's reach that are that control's own words to
  it. A paragraph
  with links in its line (`<p>words <a>link</a> words</p>`, what the build
  writes for a sentence laid out with `DVWidgetSpan`) is placed as one
  block: the app paints its words as one paragraph with a gap for each link
  (a placeholder, not in the paragraph's text) and each link's words in
  that gap, so the document's paragraph takes that paragraph's box, line
  height and wrapping, and its links flow inline in it in their own style
  (colour, underline) with no box of their own. Find and a selection run
  across the links, and the line breaks fall where the browser wraps the
  same words at the same width, as for any other paragraph. The snapshot
  counts a paragraph's lines by line box (`BoxHeightStyle.max`), so a link
  taller than the text, or a larger run, is not read as a line of its own. The fonts are
  the app's own files from FontManifest.json, by the family names the
  snapshot reports (a missing family falls back to Roboto, as the engine
  does), with `font-display:swap`: every box is fixed, so a late font can
  only redraw glyphs in place, never move anything. Everything is generated
  at build time into the route's captured HTML, so `dartvel build web`
  writes it and the web-server binary serves it from the same manifest
  through `dvRenderRoutePage` -- one render path, nothing new at request
  time. It is gated on `@media screen and (scripting:enabled)`, on CSS
  nesting and on `html:not([data-dv-app])`: print, a browser with scripting
  off, an older browser and the page after the handover all get the
  reading column as before. A page with no capture (a data-model page the
  server writes from its document) keeps the reading column.
  *Why this and not the primitives:* deriving CSS from `DVBox`/`DVModifier`
  would cover only what is written with them, miss theme resolution,
  `Text` defaults, Material's own surfaces and every third-party widget, and
  would need a CSS re-implementation of Flutter's layout. The render tree
  after layout is the answer itself, for every widget, and the capture that
  produces it already exists.
  *Screen height.* Each width is also read at a screen a quarter taller
  (light only: the layout does not change with the scheme). A box that moves
  or grows between the two -- a hero the height of the screen, what follows
  it, a bar pinned to the bottom -- gets a `dvh` term
  (`calc(Apx + Bvw + Cdvh)`), so the document fits a screen of any height as
  the app does; one that does not is written as before.
  *Pinned and scrolled.* The document scrolls only what the app scrolls.
  The snapshot reports the region the app scrolls the page in (`pg`): the
  whole screen when the page shell scrolls the page with its layout, the
  space between a header and a bottom bar when the layout gives the page an
  `Expanded` and the page scrolls there. The shell's own scroll view counts
  only while it scrolls, so a header, a bottom bar or a rail outside that
  region is pinned (`position: fixed`) as the app keeps it, and stacked over
  everything that scrolls whatever its paint order: in the app the region
  clips the page, so nothing scrolled is ever drawn over them. Each pinned
  solid background that reaches outside the region (the screen's) is drawn
  again on the bands outside it, in its place in the paint order, so behind a
  translucent header or around a header's words there is the background, as
  in the app, and never a row scrolled under it. The
  document's scroll height ends with the page's last row above a bottom bar,
  where the app's scroll ends, and `scroll-padding` keeps an anchor, a find
  match or a focused link clear of what is pinned above and below. The page
  still scrolls as the document itself, so find, selection, Tab, screen
  readers, back/forward and anchors work as on any page. A header the app
  scrolls with the page (a layout with no `Expanded`) scrolls with it here
  too.
  *Paint the render tree cannot say.* A `CustomPainter` and a `ShaderMask`
  are code: the snapshot sees their box, not what they drew. Three DV
  primitives draw the common cases from values it can read, and the document
  draws them in CSS: `DVRadialGradient` (an elliptical radial gradient sized
  to the box, CSS's `radial-gradient(60% 80% at 85% 0%, ...)`, usable
  wherever a `Gradient` is), `DVGradientPainter` (gradients stacked over a
  box, as a `CustomPaint` painter; any painter can implement
  `DVDescribedPainter` to say which gradients it draws, and
  `DVDescribedShape` to say the outline they fill, as SVG path data the
  document clips the box to) and
  `DVGradientSpan` in a `DVGradientText` (text filled with a gradient that
  runs along its line pieces laid end to end, which the document draws as
  its own text with `background-clip: text`, still selectable and findable).
  A text field's border and fill, which Material paints itself, are worked
  out from its `InputDecoration` and the theme as `InputDecorator` does.
  Linear gradients keep their angle and stops on a box of any shape, radial
  ones their radius.
  *Tab.* A link or field the document keeps only for readers (a closed
  menu's) shows itself where the reader can see it when the keyboard
  reaches it, so no Tab stop is invisible.
  *The first paint.* The splash style paints the page canvas
  (`html{background}`) in the splash colours, light and dark, so nothing
  before the body is the browser's white. With SSR-first the head also adds
  a render-blocking `<link rel="expect" blocking="render">` naming
  `#dv-first-screen`, an empty `aria-hidden` element the layout writes
  after the document and before the stylesheet for below the fold: the
  browser paints nothing until the first screen and its styles are parsed,
  so the first frame is the first screen in place, never the bare canvas or
  half a page. The link is written by a script with this page's own URL,
  because under `<base href="/">` a bare `#id` names the site root and is
  ignored on every other route. A page with no layout is held until it is
  parsed; a browser without `blocking` paints as before, on the app's
  colour. Fallback font families are named only when the app bundles them:
  Flutter on the web never draws with the visitor's system fonts, and the
  theme's platform list (Material's Linux list on a Linux build box) cost a
  font lookup each before the first paint.
  *Limits:* a width far from a captured one where the layout is not linear,
  painters that are not described, other shaders, blurs, and a slot the
  server fills with longer text than the build's.
- **The splash and its bar on a device too.** On Android, iOS, macOS, Windows
  and Linux the launch screen the platform draws stays up until Flutter's first
  frame, and nothing can move on it. `DV.run` draws the application's own
  splash -- the launch screen's colours and picture, at the width the launch
  screen draws it, carried in the generated code -- with the loading bar along
  the top in `dartvel.splash.progressColor`, filled as the boot steps finish
  (the steps that run, plus one share for the application's first frame), and
  then the application replaces it. A screen reader hears "Loading" and how
  far it is. Not for an embedded entry, whose host shows its own, and not with
  `splash.progress: false` or `splash.enabled: false`, where the launch screen
  stays until the first frame as before.
- **WebAssembly.** Web builds are `flutter build web --wasm` unless
  `dartvel.web.wasm: false`: dart2wasm and skwasm in Chromium with WasmGC,
  Safari 26.2+ (and every iOS browser on that WebKit) and Firefox 147+, and the
  dart2js/CanvasKit app elsewhere, from one build. `dartvel.web.wasm:
  {safari: false, firefox: false}` (either key alone) leaves those on dart2js.
  A value the build cannot read fails it before generation. The build passes
  Flutter 3.50's `--enable-wasm-deferred-loading` (never `--web-content-hash`,
  which Flutter refuses with it), so each page is modules of its own beside
  `main.dart.wasm`, and runs Flutter verbose (log in
  `build/flutter_web_build.log`; when the app does not compile, the build
  prints the compiler's own errors, file, line, message and the source line,
  last, under "The app does not compile"). Right after the build config in
  `flutter_bootstrap.js` it adds loader options (`dvBootstrapWithLoaderConfig`,
  marked `/* dartvel: loader config */`): the wasm allow list (WebKit behind a
  26.2 version gate of Dartvel's own, as flutter.js has none; Gecko, which
  flutter.js gates below 147 itself) and a `wasmDeferredModulesLoader` that
  fetches and instantiates each module once, from beside the app: every page
  names the shared modules it needs as well as its own, and a link that
  preloads its page asks again, so a module already loaded (or loading) is
  reused, and one that failed is tried again on the next ask. The
  application's own allow-list entries and loader win. Which modules each
  deferred import needs is worked out without dart2wasm's `--deferred-map`,
  which `flutter build web` cannot pass (its one channel, extra front-end
  options, reaches dart2js too): the build asks for `--source-maps`, and a
  module belongs to the imports whose dart2js parts (dart2js's table in
  `main.dart.js`) hold every library of it that `main.dart.js` does not; the
  compiler's source maps, the `//# sourceMappingURL` lines and the wasm
  `sourceMappingURL` sections are then deleted. Links that come on
  screen while the page scrolls wait until it has been still for 250 ms, then
  preload one at a time, each checked again first: a cold scroll down a long
  list of links no longer instantiates a module per link mid-scroll. A link's
  own text shows the pointer, not the selection I-beam. Studio's modules (those
  only its screens' import needs) are moved out of the web root like its
  dart2js parts and served only with the grant; when none can be told apart,
  the wasm app is left out of the build. The splash, the renderer hints and
  each route's module preloads decide whether the loader will run the wasm app
  by one test (`dvWasmAppRunsHereJs`: the loader's engine test, the two version
  gates, flutter.js's own feature bytes) with the engines the bootstrap allows;
  a web-server binary reads them from `dartvel_prefetch.json`'s `wasmEngines`.
  The shell preloads `main.dart.mjs` and `main.dart.wasm` where that test
  passes and `main.dart.js` elsewhere;
  dart2js part preloads are not written for a wasm build. The renderer hints
  preload skwasm (or `skwasm_heavy`) or CanvasKit by the loader's tests, from
  gstatic or the application's `canvasKitBaseUrl`.
- **Deprecated JS interop.** The dart2js app is built with
  `--no-deprecated-js-interop` (Flutter's `deprecatedJsInterop`), so
  `dart:html`, `dart:js` and `dart:js_util` are a compile error there as they
  always are in the wasm app, and conditional imports on them resolve to
  false. `dartvel.web.deprecatedJsInterop: true` leaves the compiler default;
  any other value fails the build before generation.
- **Cross-origin isolation.** skwasm renders on a worker only on a
  cross-origin isolated page. For a wasm build the web-server binary and the
  release preview send `Cross-Origin-Opener-Policy: same-origin` and
  `Cross-Origin-Embedder-Policy: credentialless` unless the build finds what
  they break: a script or iframe from another site in `web/index.html`, a
  platform view in `lib/`, or a dependency known to open a popup on, or embed,
  another site. COOP severs `window.opener` between the page and a popup on
  another site; COEP loads other sites' subresources without credentials and
  refuses their iframes unless they opt in. `dartvel.web.crossOriginIsolated`
  set to true or false decides outright. Static hosts (`.htaccess`, `_headers`)
  do not send them yet.
- **Content-Security-Policy for pages.** `dartvel.security.pageCsp` is the
  policy the web-server binary sends with its own HTML pages (a response whose
  handler set its own policy keeps it; JSON, files and other types get none).
  The source `'inline-scripts'` in it is replaced, page by page, with the
  `sha256-` hash of every inline script that page carries (scripts with `src`
  and data blocks such as JSON-LD are left out), worked out from the HTML being
  sent: a whole page is read for it, a streamed one from its first part plus
  the shell it is built from, as built and as minified. A page with no inline
  script drops the token; it is never widened to `'unsafe-inline'`. So a
  build whose splash or hand-over scripts change is never refused by a list
  made for the build before (a proxy that pinned the hashes kept one site from
  starting for a day, 9 Nov 2026). Without the key no page policy is sent.
  `dartvel.security.csp` stays the per-route policy for `DVMiddlewares.csp`.
- **Service worker** registration is phase 7. The service worker is generated
  JavaScript (`push`, `notificationclick`, precache), not a Dart entry; a push
  that must run Dart while no tab is open is out of reach on the web and
  `DV.Schedules.capability` says so.
- **Multi-view** (brownfield on the web): each host element is a view of one
  engine, entering as `embedded`; `DV.run` is called once per engine, not per
  element.

#### The project's own HTML on every page

`dartvel.platforms` groups each platform's settings under its name; the older
top-level keys (`web`, `android`, `ios`, `macos`, `windows`, `linux`) are read
as the same objects, the `platforms` home winning key by key, and the build
notes an old key's new home. The map's keys are the platforms the project builds for;
the older list of targets (`platforms: [web, android]`) is the same declaration
with nothing set, still accepted, and read by `dvPlatformTargets` either way. `platforms.web.document` takes three lists,
`head` (inside `<head>`, after the shell's tags), `bodyStart` (right after
`<body>` opens) and `bodyEnd` (right before `</body>` closes, after the page's
own document), of entries that are exactly one of `html:` (inline) or
`file:` (a file under `html/`; not `web/`, which is generated build output and ignored by git). The Dart config class
field is `DartvelConfig.platforms` (`DVPlatformSettings`, `DVWebSettings`,
`DVWebDocumentSlots`, `DVHtmlSnippet.html` / `.file`), round-tripping with the
YAML through one parser; a file is a `DVWebFileRef`, and `dartvel routes`
generates `DVWebFile` (`lib/dartvel_client/web_files.g.dart`) with a value per
HTML file under `html/`.

- **One render path.** The build writes the snippets into `build/web/index.html`
  after the capture and the versioning, between `<!-- dartvel:head -->`,
  `<!-- dartvel:body-start -->` and `<!-- dartvel:body-end -->` markers. Every
  page — prerendered, rendered on request, not-found, offline, Studio — is made
  from that shell, so each carries them in its server-rendered document, and
  the takeover neither removes nor re-runs them. Content Dartvel puts at the
  end of the body goes before the body-end region; the minifier copies the
  regions verbatim.
- **Refused HTML.** A snippet that would break the page fails the build before
  Flutter compiles, naming the entry or file: an element left open (a raw-text
  element or comment swallows the page; a div in `bodyStart` takes the app
  inside it), a closing tag with nothing open, `<html>`/`<head>`/`<body>`, an
  element a head cannot hold, a `<title>` or `<meta name="description">`
  (each page's own). Studio applies the same checks as the HTML is typed.
- **Content-Security-Policy.** With `dartvel.security.pageCsp`, the generated
  policy gains each snippet's third-party https origins by directive
  (`script-src`, `style-src`, `frame-src`, `img-src`, `media-src`). Inline
  scripts are covered per page when the policy has `'inline-scripts'`; without
  it each inline snippet script's hash is added to `script-src`, unless
  `script-src` relies on `'unsafe-inline'`, which a hash would switch off.
- **Studio.** The Platforms screen (`<mount>/platforms`, Web at
  `<mount>/platforms/web`) reads and writes the same object through
  `GET /api/platforms` and `PUT /api/platforms/web/document`: into
  `pubspec.yaml` at once on a development server (every other line kept, the
  old `dartvel.web.document` moved), otherwise held until the GitHub screen
  sends it as a `pubspec.yaml` change. Editing is the `Studio.editPlatforms`
  action, the first-run owner by default; a project configured in Dart is
  shown read-only with where to change it. The screen previews the edges of
  every page as the next build writes them.
- **App icon.** `<mount>/platforms/icon` shows the app icon as each platform
  shows it, from previews the build draws into its graph (`platforms.icon`:
  `config` and `previews`, each with `id`, `platform`, `shape`, `width`,
  `height` and the PNG) with the same code that draws the icons. `GET
  /api/platforms/icon` answers them with the settings; `GET
  /api/platforms/icon/<id>.png` is one picture, same-origin, for the
  server-rendered page's `<img>`, whose alt text and caption name the
  platform and shape. Read-only: the icon is changed in `dartvel.icon`.
- **Escape hatch.** The HTML runs with the page's full authority; the docs say
  so and Studio says so above the editor.
- **Not yet:** per-route additions (a route pattern with extra snippets), and
  Studio editing of the other platforms' settings.


### Browser extensions and VS Code

- Popup, options and side-panel pages are `app` entries with their own route.
- A Manifest V3 background service worker cannot host Flutter. When a project
  uses extension background work, the generator compiles `dartvelBackgroundEntry`
  with `dart2js` **without Flutter** into the background script, so the same
  `@DVBoot` functions and the same headless subsystems (storage, model sync,
  jobs) run there. Designed and unverified.
- VS Code's webview is an `app` entry; the extension host is TypeScript
  generated by the fork and is not a Dart entry.

### Terminal

- A `-cli`/`-tui` build resolves to `terminal` in phase 2 because it contains no
  GUI backend.
- A dual-mode build (`dartvel.terminal: true`) resolves in phase 2 too:
  `--tui` → terminal; otherwise GUI; no display available → the prompt from
  *Terminal Rendering*, asked before any engine is started. Doing this anywhere
  later would mean initializing a GUI that cannot open.
- `DV.Platform.surface` reports the result; `DV.Window.open` navigates, as that
  section specifies.

### Server and command-line programs

`DV.run` is in `dartvel_core`, so a project with no pages links no Flutter.
The server's `main` is generated and is the same line:

```dart
// generated backend entry
void main() => DV.run();
```

- **Role** comes from `DARTVEL_ROLE` (`web`, `worker`, `cron`; unset is `all`),
  so the same binary runs as the web process, a queue worker or the cron
  process, as *Deployment* already states.
- **Phase 3** opens the database (creating `dartvel_data/data.db` with every
  model's table on a first SQLite run), opens the configured cache store and
  refuses to start when it cannot (`DV-CACHE-004`), reads the webhook, tracing
  and logging configuration, and mounts the admin.
- **`ready`** is when the listener accepts, and it is what the deploy health
  gate in *Backend Release Management* waits for — not a process that exists.
- **`SIGTERM`/`SIGINT`** move to `shuttingDown`: stop accepting, drain in-flight
  requests up to a declared grace, let running jobs reach a checkpoint, flush,
  exit 0. A second signal exits immediately.
- **Commands.** A pure Dart project with `@DVCommand` functions gets a CLI from
  the same line: `DV.run()` dispatches `reindex acme --dry-run` to the
  typed command, with generated `--help`, and exits with the command's status.

**Prerequisite.** *Outbound HTTP* notes that "there is no backend `DV` facade
yet" and backend code writes `const DVHttp()`. `DV.run` needs that facade: one
`DV` in `dartvel_core` with every non-UI subsystem. Dart static members are not
inherited and two classes named `DV` clash when both are imported, so the
Flutter barrel hides core's `DV` and exports its own, a superset that delegates
to it. The application keeps importing one barrel and sees one `DV`.

### Television, embedded and kiosk

- **Sony eLinux images** start the bundle from a systemd unit at boot; `DV.run`
  arms the watchdog in phase 1, applies the declared kiosk policy in phase 3,
  and opens kiosk windows in phase 5, so there is no frame of unlocked UI.
  The restart-loop detection in *Kiosk Mode* reads the boot records phase 1
  writes.
- **Tizen and webOS** map the vendor application framework's lifecycle
  (pause/resume/terminate) onto `DVAppLifecycle`; remote keys are bound to the
  page's D-pad handling before the first frame.
- **tvOS** is iOS's sequence without widgets or push background.

### Headsets

Panels are ordinary `app` windows; volumes and immersive spaces are window
kinds (*XR*). `DV.run` adds nothing for them beyond the base platform's
sequence. On Horizon OS the Android entries apply unchanged.

### Watches

- **Wear OS** runs Flutter: the app is an `app` entry; **Tiles** are home
  widgets lowered to ProtoLayout (*Home Widgets*).
- **watchOS** has no Flutter embedder. Dartvel does not ship a watchOS app.
  Complications are WidgetKit, so the iPhone app produces their frames and the
  watch shows them, exactly as for iOS home widgets.

### Brownfield

The host owns the process, so it never calls `main`. It starts an engine at
`dartvelEmbeddedEntry_<project>`, which enters as `embedded`:

- no single-instance lock, no exit policy, no windows of its own;
- lifecycle follows the host's view lifecycle, delivered through the generated
  host API;
- each project in an engine group boots its own runtime in its own isolate,
  as *Brownfield* specifies; they share the engine machinery, not state.

### Development builds

A `--profile development` build compiles a generated profile-hooks file that
`DV.run` calls in phase 3: the dev menu and the pairing state. A release build
compiles the empty version of the same file, so nothing reachable from `DV.run`
imports `dev_client.dart` in release — the rule *Dev Client* already depends
on.

### Tests

`DVTest` boots with `DVEntry.test()` and explicit fakes, running phases 1, 3
and 4 so `@DVBoot` functions are covered by tests. `DV.run` itself inside a test
binding is `DV-RUN-002`. `DVTest.boot(entry: DVEntry.homeWidget(...))` runs a
headless entry's sequence, which is how a widget's refresh is tested without a
device.


## Microcontrollers

Stability: `Draft` · Status: `Partial`

A microcontroller target runs **the application itself**, compiled rather than
executed. Dart's runtimes — the VM and AOT alike — need an operating system with
virtual memory and megabytes of RAM, and there is no Dart target for Cortex-M,
ESP32 or RISC-V microcontrollers, so `dartvel build mcu` does not ship a Dart
runtime to the board: it compiles the application's entry, pages and signals to
Rust firmware. A board that runs Linux (Cortex-A: a Raspberry Pi, an i.MX
module) is not a microcontroller; it is an embedded Linux target and `DV.run`
runs on it as it does on any desktop.

`main` is the same one line:

```dart
void main() => DV.run();
```

and on an `mcu` build that line becomes the firmware's `main`. The boot is the
sequence above, lowered to what a microcontroller has:

| Phase | On a microcontroller |
|---|---|
| 1 | hardware watchdog armed; log sink (serial/RTT) opened; generated configuration compiled in |
| 3 | board drivers and storage (flash key-value) brought up from the board profile |
| 4 | `@DVBoot` functions that the compiler can lower; any other is a build error |
| 5 | LVGL started; the first route's screen built |
| 6 | `ready` when the first frame has been flushed to the display |
| 8 | there is no shutdown; power loss is the only exit, so state is written as it changes |

The only entry is `app`. There is no home widget, push, background or worker
entry on a microcontroller, and asking for one is `DV-RUN-005`.

- **Pages are built entirely from Dartvel primitives** — `DVBox`, `DVText`,
  `DVModifier` and signals — and compile to Rust that draws with LVGL through
  Rust bindings (`esp-hal`/`esp-idf-svc` on ESP32, Embassy on nRF, RP and STM32).
  Routes become screens, signals become firmware state, derived signals become
  functions, and `onTap` becomes an LVGL event. Anything else in a page is a
  build error naming the file and line, never a blank screen.
- **Rust everywhere.** All firmware output is Rust; the first release of this
  target emitted C, and that output is retired (owner's decision, 12 Oct 2026).
  Custom drivers are Rust under `native/mcu/` and are linked through bindings,
  never edited into generated code.
- **Boards.** The first board is the ESP32-S3-BOX-3. A board is a profile (chip,
  display, touch, flash, pins) under `dartvel.mcu.board` in `pubspec.yaml`; the
  build checks the application against it before generating anything.
- **Firmware updates** are signed bundles delivered through the same channels
  and staged rollout as OTA patches.

```yaml
dartvel:
  mcu:
    board: esp32-s3-box-3   # the default
```

```bash
dartvel build mcu
dartvel doctor --target mcu
```

Under *Free and paid targets* this is a paid target, because it is not a
Flutter-supported platform.

| Code | Reason | Level |
|---|---|---|
| `DV-MCU-001` | code reachable from a page or `@DVBoot` function cannot be lowered to firmware (the call is named) | build `error` |
| `DV-MCU-002` | the board profile lacks a capability the application uses (display, touch, storage) | build `error` |
| `DV-MCU-003` | the firmware does not fit the board's flash or RAM; the largest screens are listed | build `error` |
| `DV-MCU-004` | a page uses a widget that is not a Dartvel primitive and cannot be drawn with LVGL | build `error` |


## Configuration

Almost everything `DV.run` does is configured by the section it belongs to
(windowing, kiosk, terminal, logging, crash reporting). It reads one block of
its own:

```yaml
dartvel:
  run:
    bootBudget: 800ms        # phases 1–5 for an app entry, on the target's reference device
    headlessBudget: 5s       # phases 1–6 for a headless entry
    shutdownGrace: 20s       # server drain
```

Budgets are measured on a named reference device per target (Android: a
2021 mid-range phone such as the Samsung Galaxy A52; desktop and server: the CI
runner; others listed in `docs/build-targets.md`), so a budget is a number
someone can reproduce.

## Diagnostics

| Code | Reason | Level |
|---|---|---|
| `DV-RUN-001` | the app started with Flutter's `runApp`; features that need work before the first frame are inactive (listed) | `info`, once |
| `DV-RUN-002` | `DV.run` was called again in an isolate that already ran it, or inside a test binding | `warning` |
| `DV-RUN-003` | boot exceeded its budget; the slowest phase and `@DVBoot` function are named | `warning` |
| `DV-RUN-004` | a boot phase failed; the lifecycle is `failed` and the phase is named | `error` |
| `DV-RUN-005` | an entry was requested that this target has no surface for | build `error` |
| `DV-RUN-006` | an `@DVAppRoot` does not use `parts.router` | build `error` |
| `DV-RUN-007` | a `@DVBoot` function awaits the network before the first frame | `warning` (analyze) |
| `DV-RUN-008` | a headless entry exceeded the platform's time limit and was stopped | `warning` |

## Deliberately absent

- **`DV.runApp`, `DV.runServer` or any second entry function.** One function
  reads what it is in.
- **Parameters on `DV.run` for the root widget or boot work.** Generated entry
  points never see `main`; customization that only `main` could see would make
  them boot differently.
- **Dartvel owning `main.dart`.** It is the application's file. Brownfield hosts
  and adopted projects own their entry, and a framework that regenerated it
  would be overwriting somebody's code.
- **A Dart runtime on a microcontroller.** The application is compiled to Rust
  firmware instead; covered above.
- **A boot that waits on the network.** Covered above.


# Configuration

Everything lives inside:

```yaml
pubspec.yaml
```

under

```yaml
dartvel:
```

or in the Dart config file that key can name instead (Project Structure).

That includes, among others:

* Auth and its providers (`auth`), permissions (`permissions`)
* Servers, deployment including store submission, and the admin mount (`infra`, `deploy`, `admin`)
* SEO (`seo`) and PWA (`pwa`)
* Multi-tenancy (`multiTenancy`)
* AI (`ai`), storage (`storage`) and the database (`database`)
* Modules (`module`, `modules`), secrets (`secrets`) and tasks (`tasks`)

Each section of this specification names the keys it reads.

---

# UI

Stability: `Contract` · Status: `Partial`

Two primitives. Dartvel keeps the primitive surface area small:

```dart
DVBox(...)
DVBox.list(...)

DVText(...)
```

Everything else is built from them, styled by chaining modifiers on the widget
itself (the `DVModifier` steps, written on `DVBox`, `DVText`, `DVChoice` and
`DVSwitch`):

```dart
DVText('Where voice mode sits').fontSize(17).fontWeight(.w700).color(ink)
DVBox(DVText('Open')).padding(12).rounded(8).tooltip('Open the report').onTap(open)
```

- Images: `DVBox(...).backgroundImage(...)`
- Cards: `DVBox(...).card()`
- Text inputs: `DVText(value).input(label: ...)`
- Buttons: `DVBox(...).onTap(...)`, or its alias `.onPressed(...)`
- One of a few values: `DVChoice<T>(options: ..., selected: ..., name: ..., onChanged: ...)`, chips that wrap, or `style: .menu` for a longer list
- On or off: `DVSwitch(label: ..., explanation: ..., value: ..., onChanged: ...)`, one row that is one control
- Gestures: `.onLongPress(...)`, `.onHold(onStart:, onEnd:)` (works while held), `.onDoubleTap(...)`, `.onSwipeLeft/Right/Up/Down(...)`, and `.onGesture(DVGesture(onStart:, onUpdate:, onEnd:))` for a custom drag, pinch or rotate. A long press is the action's (the tooltip then shows on hover and focus); each swipe is a fling faster than `dvSwipeVelocity` and is offered to a screen reader as the matching scroll action, so no gesture is touch-only.
- Rows: `DVBox.row(children)`
- Columns and lists: `DVBox.list(children)`
- Grids: `DVBox.grid(children)`, rows as tall as their tallest cell, never square cells that clip what is taller than it is wide
- Back: `DV.Navigation.onBack(() => closeDrawer())` lets Back close what is on top (a drawer, a sheet) before it navigates; the handler returns true when it handled Back, and the call returns the function that removes it. While a handler is registered the app claims Back from Android, which otherwise handles Back itself when there is no page to pop
- Masonry: `DVBox.masonry(children)`
- Two panes, one each side of a foldable's fold: `DVBox.twoPane([first, second])`
- Forms: `DVForm<T>` (Forms)
- Navigation: `DV.Navigation` and `DVNavLink` (Routing)

---

Collection layouts are modes on `DVBox`, not separate widgets.

## Static Layouts

Static content is passed as an exact `List<Widget>` to `DVBox.list`. The default
layout is vertical and maps to Flutter's `Column` for static content.

```dart
DVBox.list([
  DVText("One"),
  DVText("Two"),
  DVText("Three"),
])
```

Single-child boxes use `DVBox(widget)` so the public API stays strongly typed
without `dynamic`, `Object`, or `var`.

```dart
DVBox(DVText("Profile"))
```

Rows, grids, wraps, stacks, horizontally scrollable lists, and scrollable
regions are layout constructors for static children. `DVBox.row` is an inline,
non-scrollable row. Use `DVBox.horizontalScrollable` when the collection should
overflow horizontally:

```dart
DVBox.row([Avatar(user), DVText(user.name)])

DVBox.grid([PhotoCard(a), PhotoCard(b), PhotoCard(c)], columns: 3)

DVBox.wrapLine([Tag("Flutter"), Tag("Dart"), Tag("Rust")])

DVBox.stack([Background(), Avatar(), Badge()])

DVBox.horizontalScrollable([StoryCard(a), StoryCard(b), StoryCard(c)])

DVBox.list([...]).scrollable()
```

A scrollable vertical list -- `DVBox.scrollableList([...])` or
`DVBox.list([...]).scrollable()` -- builds, lays out and paints only the rows
near the screen and lets go of the ones scrolled far away, with nothing written
for it: no `ListView.builder`, no builder function. A page of a few hundred rows
costs what one screen of them costs. Cross-axis alignment and spacing are kept.
`DVBox.scrollableList([...], itemExtentBuilder: (index, dimensions) => 72)`
gives each row's height by its index among the children (Flutter 3.50's
`itemExtentBuilder` on separated lists), so a long jump or a scrollbar drag
places rows without building the ones before them. It is asked only about rows
and never past the end; the gaps between rows are `spacing` tall and Dartvel
answers for them.
A long list or grid that does not scroll by itself but sits inside a page that
does -- a catalogue of tools, a grid of products -- builds the same way: past
the first screenful (more than 24 items), each row stands in at an estimated
height and is built when the page scrolls within two screens of it.
Every row of such a list or grid has its own layer, as each row of a Flutter
`ListView` does, so a scroll moves the rows already built rather than painting
them again on every frame.
Two things that read a whole page still see every row: the build's page capture,
which marks each page before it loads (`window.__dvCapture`) so the HTML for
crawlers and readers without scripting has every row, and find in page, which
walks a lazy list a screen at a time when a match is in a row not yet built.
Tab and Shift+Tab reach every control in such a list too: before the focus
leaves a scrollable, or passes rows that are only standing in, the page shell
builds what is in the way -- the placeholders between the focus and the next
control, or the next screen of a list with no control left built in that
direction -- and then moves the focus in Flutter's own order, scrolling it into
view. A footer after a long lazy page is reached, and Shift+Tab goes back up
through rows the list had let go.
With `dartvel.web.lazyBackfill: true` the rest of a lazy list is also built on
the web while the page is idle (off by default since 3.47.9: on long lists it
kept the main thread busy and the heap high; without it a virtual cursor and
find after an in-app navigation reach what they reached in 3.47.8): once
the first frame is drawn and nothing is pending, animating or scrolling, the
placeholders still waiting are built a few at a time, and a scrollable list
grows its cache a couple of screens at a time until it covers the whole list.
The first frame is exactly as lazy as before; afterwards every row has its
semantics node and its text, so a screen reader reading line by line (a
virtual cursor) reaches the footer of a long page without scrolling, and the
browser's find, after a navigation inside the app, searches the whole page.
Off the web nothing is built ahead: there the platform's screen reader scrolls
a list when it reaches the end of what is built, and there is no browser find.

Explicit `DVBox.wrapLine([...])` or `.wrapLine()` is a layout mode for
collections. It is not the removed automatic wrapper behavior for arbitrary
widget composition. `wrap` remains a compatibility alias, but new code should
use `wrapLine`.

## Dynamic Collections

Runtime collections use `DVBox.builder`. The default is vertical. The vertical,
grid and horizontally scrollable layouts build items lazily through Flutter's
builder lists, and do so on demand once the box is `.scrollable()`; row, wrap,
stack and masonry build every item.

```dart
DVBox.builder(
  posts,
  (post) => PostCard(post),
)
```

`DVBox.builder(...)` returns a `DVBox` that is already a widget. A layout
method such as `.row()`, `.grid(...)`, `.wrapLine()`, `.masonry()`, `.stack()`
or `.horizontalScrollable()` changes its layout.

Builder collections support the same layout modes:

```dart
DVBox.builder(posts, (post) => PostCard(post)).grid(columns: 2)

DVBox.builder(tags, (tag) => TagChip(tag)).wrapLine()

DVBox.builder(photos, (photo) => PhotoCard(photo)).masonry()

DVBox.builder(stories, (story) => StoryCard(story)).horizontalScrollable()
```

## Generated Model Components

Generated model components are application components, not layout primitives.
They compose `DVBox`, `DVText`, and generated controls internally.

Annotated models are private generation inputs. `@DVModel() class _User ...`
generates the public `User` class in `dartvel_client`, and application code
imports that generated public class from `dartvel_client/dartvel_client.dart`.
The generated public class owns the model-aware static API:

```dart
User.Form();                                // a form that creates one
user.Form();                                // a form that edits that one
User.List(users, builder: (user) => UserCard(user));
User.Table(users);                          // a sortable table
User.Card(user);
User.Page.fromId(id);                       // also User.Page(...), .async, .signal
```

`User.List` is a lazy `DVBox.builder` list that falls back to `User.Card`
when no builder is given. The annotated `_User` class is not exported and
should not be referenced by application code. Do not generate or call extra
top-level model component wrappers; generated public model methods are the
only model component API.

Tables remain model-generated. `User.Table` renders a `DVTable` with one column
per field that is not sensitive: a header row, sorting on the columns whose
type has an order, arrow-key navigation between cells, and table semantics for
screen readers. Passing `builder:` renders a card grid instead. Filtering,
pagination, column resizing, virtualization and column management are designed
and not built.

`User.Grid()` and `User.Masonry()` are designed and not generated. Until they
are, a grid of records is `DVBox.builder(users, UserCard).grid(columns: 3)`
and masonry is the same builder with `.masonry()`.

This intentionally avoids `DVRow`, `DVColumn`, `DVGrid`, `DVList`,
`DVMasonry`, and `DVWrap`. `DVBox` is the universal layout primitive, `DVText`
is the universal text primitive, and higher-level CRUD experiences are generated
from models.

---

# Styling

Stability: `Contract` · Status: `Partial`

Styling is a `DVModifier`: an immutable chain of style, interaction and
accessibility settings that a `DVBox` or `DVText` applies. It is Dartvel's own
chain, rendered with Flutter widgets. The `mix` package is a declared
dependency of `dartvel_flutter`, and the primitives do not call it yet, so a
Mix modifier with no `DVModifier` counterpart is not available through the
chain.

**That dependency is meant to be the resolution engine, and closing the gap is
the plan.** The chain stays the public surface — `DVModifier` is a frozen
contract and does not move — and Mix resolves it underneath, which is what the
declared dependency was for. What the chain gains by it is the thing that
currently costs a `StatefulWidget` and a `WidgetStateProperty` every time:

```dart
const DVModifier()
    .padding(DVSpace.s4)
    .color(DVColor.primary)
    .onHovered((m) => m.color(DVColor.primaryStrong))
    .onDark((m) => m.color(DVColor.primaryDark))
    .onBreakpoint(DVBreakpoint.md, (m) => m.padding(DVSpace.s6));
```

## A scale is an API, a number is a suggestion

`padding(12)` takes a raw number, and a design system nothing enforces is a
suggestion. The scale-valued forms — `.padding(DVSpace.s4)`,
`.color(DVColor.primary)` — resolve from the theme, raw values keep working,
and the analyzer reports a raw value where a scale value exists, at `info`.
That is the whole of what makes a utility CSS framework a design system rather
than shorthand: the token is the call.

## Behaviour and appearance are separate layers

Focus, keyboard handling, selection state and semantics belong to a headless
behaviour layer; appearance belongs to the modifier chain. Dartvel's generated
components and Studio's builder both consume the behaviour layer, so a themed
component and a Studio-composed one are **the same widget** rather than two that
agree until one is changed.

## Tokens are one artifact, imported and exported

```bash
dartvel theme import tokens.json          # DTCG
dartvel theme import app.css --tailwind   # a v4 @theme block
dartvel theme export --dtcg
```

A team running a web front end and a Dartvel application hand-syncs two palettes
today, and nothing in the Flutter ecosystem reads a design-token file: the
Tailwind-shaped packages copy Tailwind's scales without reading a project's
config, and the shadcn-shaped ones theme through `ThemeExtension` with no import
path at all. Import and export together make the design system one artifact, and
they connect to Studio's Figma import, which is already built.

The chain goes on the widget. Every `DVModifier` step is also a method of
`DVBox`, `DVText`, `DVChoice` and `DVSwitch`, with the same parameters, and
each step applies to the modifier the widget already has -- so a chain on the
widget and the same chain on a `DVModifier` draw the same thing:

```dart
DVText('Save').fontSize(17).fontWeight(.w700).color(ink)
DVBox(DVText('Save')).padding(12).rounded(12).onTap(save)
```

A style used in more than one place is a `DVModifier` value, layered onto a
widget with `.modifier(...)` (or handed to the constructor), and the chain
carries on after it:

```dart
final primary = const DVModifier()
    .padding(12)
    .rounded(12);

DVText('Save').modifier(primary).onTap(save);
DVBox(DVText('Save'), primary);   // or as the constructor's second argument
```

Writing a one-off chain inside `DVText('...', DVModifier()...)` or
`.modifier(DVModifier()...)` is the old shape; the chain on the widget
replaces it.

`DVStyleModifier` is an alias of `DVModifier`, and `.styleModifier()` an alias
of `.modifier()`. Both are kept for code written before the rename, and
`dartvel migrate-code` rewrites them.

Fluent modifiers include

```dart
.padding()          // also paddingOnly, paddingSymmetric
.margin()           // also marginOnly for named outer edges
.color()            // text colour
.backgroundColor()
.gradient()
.border()
.rounded()
.shadow()
.width()
.height()
.opacity()
.rotate()           // degrees
.offset()           // dx, dy pixels after layout; slides with .animate()
.fill()             // takes the room a list or row leaves
.blur()
.card()
.input()
.onTap()            // alias: onPressed
.onLongPress()
.onDoubleTap()
.onSwipeLeft()      // also onSwipeRight, onSwipeUp, onSwipeDown
.onGesture()        // DVGesture: drag, pinch, rotate
.semanticLabel()
```

`merge` combines two modifiers, the argument winning where both set a value.
No manual `.wrap()`. Dartvel builds the wrapping widgets itself.

---

# Pages

Stability: `Contract` · Status: `Partial`

Pages are private generation inputs. A page input is a private function, with
either an expression body or a block body — the generator lowers the body into
the generated page either way:

```dart
@DVPage()
Widget _usersPage(
    BuildContext context
) => DVBox.list([
    DVText('Users'),
]);
```

A page needing statements writes them, and the body is lowered as it stands:

```dart
@DVPage()
@pragma('vm:entry-point')
Widget _usersPage(BuildContext context) {
    final users = context.signal(<User>[]);
    if (users.value.isEmpty) {
        return DVText('Nobody here yet');
    }
    return DVBox.list([
        for (final user in users.value) DVText(user.name),
    ]);
}
```

`@DVPage()` alone is enough for page functions. Using both `@DVPage()` and
`@DVFunctionalWidget(pageScrollToTop: true)`, and `pageScrollToTop: true` on a
DVClassWidget or DartvelLayout, give a long page a round "To the bottom / Back
to top" button at its bottom right, in the app theme: an attribute, not a
widget the app nests its page in. The generated class (or the class's element)
puts the framework's frame round what it builds; a page under 400 px of
scrolling shows no button. The button sits at the bottom right of the scroll
view it moves, never over what is below that view: a bottom navigation bar or
tab bar keeps every tab uncovered, and the button stays above the safe area
(the home indicator), with nothing for the app to say.

Every page keeps its content inside the safe area with nothing added: clear of
the status bar, a notch or camera cutout, the navigation or gesture bar and,
on the web, the browser's `env(safe-area-inset-*)` (every page document asks
for `viewport-fit=cover`, and `DV.run` hands the browser's insets to the app, since Flutter's web engine
reports none). The page's background still paints edge to edge; its text,
lists, side indexes, footers and the loading bar stay inside. Inside a page,
`MediaQuery.sizeOf` and `context.screen.size` are the page's safe box, with
no padding left to subtract, so a page that sizes itself from the screen (a
letter index of equal cells, a hero as tall as the screen) fits without
reading an inset; the whole window is still `DV.Platform.screen.size` and
`DV.Platform.screen.safeAreaBounds`. Sheets and dialogs the app opens over a
page see the same insets. `@DVPage(safeArea: false)` opts one page out, for
intentional full-bleed content such as a camera view or a map: it is laid out
from the top-left of the window and reads the real insets from `MediaQuery`.
A page needs no `SafeArea` of its own; one left in does nothing more.

Every page scrolls with nothing added. The page shell is the page's scroll view:
a page taller than the screen scrolls by mouse wheel, trackpad, touch (with the
platform's physics), keyboard (Page Up/Down, Space and Shift+Space, Home/End,
the arrows when nothing is focused), the scrollbar, and focus traversal, which
scrolls a focused control into view. A screen reader sees one scroll container,
the browser's find reaches the whole page, and a page shorter than the screen is
still laid out at the screen's height, so centred content stays centred.

The page scrollbar is left out where scrolling is a finger's: Android, iOS, a
browser whose main pointer is touch (an iPad reports macOS), and any screen as
narrow as a phone (under 782 logical pixels). Desktop keeps it, in any window
from 782 wide.

A layout with a fixed header writes no scroll code either. `DartvelLayout` has
two optional getters, `header` and `footer`; when either is set the framework
draws the header fixed at the top and scrolls the page and then the footer
beneath it, with the footer at the bottom of the screen on a short page.
`build`, when the layout overrides it, wraps the page between them (its default
is the page itself). A page inside that scrolls itself is not scrolled twice.

There is never a scroll inside a scroll. The shell reads the page's own layout
each time it is laid out and steps aside, laying the page out at the screen's
height exactly as before, when the page scrolls itself (a
`SingleChildScrollView`, a `ListView`, a `CustomScrollView`, a scrollable
`DVBox` list, a `PageView`) or fills the screen (an `Expanded`, `Flexible` or
`Spacer` in a column, a `Scaffold`, a stretched row, `SizedBox.expand`, an
expanding `Stack`, a platform view such as a map). A page that shows a spinner
and then a list changes over by itself. The same holds whatever the layout
does with the page: when a layout fills the screen itself (the page area an
`Expanded` over a bottom bar, a sidebar beside it) and the shell steps aside
for it, a page in that area that does not scroll by itself still scrolls in
its own space, with the back-to-top button at that space's bottom right,
above the bar. The generated router puts the page in a scroll view of its own
under the layouts (`DVPageBody`), which steps aside wherever the shell
scrolls the page, so there is still one scroll view and one scroll container
for a screen reader. `@DVPage(scroll: false)` turns the
shell's scrolling off for a page that must never scroll, such as a kiosk screen
sized to its display. Long `DVBox` lists in a page the shell scrolls build their
rows as they come near the screen, as they do in any scroll view.

Back and forward in a browser rebuild a page; the shell puts it back where the
reader left it, per history entry, as a browser does with a document, and a new
visit starts at the top. When the app takes over from the server-rendered
document it keeps that document's scroll position: every page document records
`window.__dvScrollY` as the reader scrolls it, until the engine's view is in, and
the shell waits up to ten seconds for a late page (a deferred library, its data)
to be long enough, leaving a reader who scrolled first where they are. The back-to-top button moves
whichever scroll view is the page's, the shell's or the page's own, and is drawn
by the shell outside the scroll view so it never scrolls away.

`@DVFunctionalWidget()` remains valid; Dartvel treats them the same for pages
and performs the generated wrapping internally.

`@DVPage` handles routing, transitions, and the unified Material/Cupertino page
scaffold. Page bodies return Dartvel content directly, usually `DVBox`,
`DVBox.list`, or `DVText`; application page code should not create `Scaffold`
or `CupertinoPageScaffold` manually.

Page shell options are configured on the annotation with const values:

```dart
@DVPage(
    title: 'Settings',
    shell: DVPageShellMode.adaptive,
    showAppBar: true,
    safeArea: true,
    centerTitle: true,
    backgroundColor: 0xFFFFFFFF,
    appBarBackgroundColor: 0xFFF8FAFC,
    extendBody: false,
    resizeToAvoidBottomInset: true,
    selectable: true,
)
Widget _settingsPage(BuildContext context) {
    return DVBox.list([
        DVText('Settings'),
    ]);
}
```

The annotation also takes `path`, `policy`, `mfa` and `sitemap`. App bar
actions, a leading widget and the rest of the Material and Cupertino scaffold
options are designed and not yet on the annotation.

`resizeToAvoidBottomInset` decides what the on-screen keyboard does to the
page, on both shells. `true` (the default) shrinks the page to the room above
the keyboard. `false` leaves the page its box, on every frame of the
keyboard's slide: the room above the navigation bar is kept while the keyboard
covers the bar, so nothing on the page's bottom edge moves. Inside the page,
`MediaQuery.viewInsetsOf(context).bottom` is then how far the keyboard reaches
up the page, measured from the page's own bottom edge, and no navigation bar is
left under it. A column whose list fills the room over a box that tall ends
exactly at the keyboard, while a dock or a bottom bar stays where it was behind
it. A home screen or a chat with its own bottom bar takes `false`.

`DVPageShellMode` supports `adaptive`, `material`, `cupertino`, and `none`.
`adaptive` renders Cupertino page chrome on iOS/macOS and Material page chrome
elsewhere. `scaffold: false` or `shell: DVPageShellMode.none` disables the
generated shell for advanced embedding.

If a page source explicitly returns a `Scaffold` or `CupertinoPageScaffold`,
the generator does not wrap that page with the default `DVPage` shell unless
`@DVPage(scaffold: true)` is set explicitly. This keeps legacy/manual shell
pages working, while Dartvel-authored pages should move scaffold properties to
`@DVPage(...)` and return content only.

### Selection, typing and the page's own keys

Every page is selectable by default (`selectable: true`), scrolls from the
keyboard, and answers a remote's D-pad. Three rules keep those from getting in
the way:

- **Typing keys belong to the text field.** While a text field has focus,
  Space, Enter, the arrows, Home, End and the page keys are the field's: they
  type, move the caret, and Enter submits the form. The page's keyboard
  scrolling and D-pad handling stand aside.
- **A sidebar is one column for selection.** Wrap a sidebar, rail or list pane
  beside scrolling content in `DVSelectionColumn`. A drag across a line of the
  content then selects that line; without it, Flutter's selection reaches a
  lower sidebar item first and selects nothing. Text inside the column stays
  selectable, and a drag from the column into the content selects both in
  order. Studio's rail and panels use it.
- **The selection area is rebuilt whole when the browser's own menu is
  switched** (`DVBrowserMenu.nativeMenuOn`); the page keeps its state.
- **The browser sees what is selected.** On the web, whatever the reader
  selects -- by drag, double-click or triple-click -- is also the document's
  selection, held in a one-pixel clipped element kept from screen readers, so
  `window.getSelection()`, the browser's own Copy and anything that reads the
  selection get the same text Flutter copies. Flutter's handles and menu are
  unchanged, a text field being typed in keeps its caret, and leaving the page
  or clearing the selection clears it.
- **A run of clicks is counted as the browser counts it.** Flutter ends a run
  after 300 ms between clicks, the browser after the system's double-click
  time; on the web a double- or triple-click the browser counted selects the
  word or paragraph under it even when Flutter saw single clicks.

---

# Routing

Stability: `Contract` · Status: `Partial`

Pages Router.

```
pages/index.dart
```

The generated router imports each `@DVPage` page as a Dart deferred library.
The generated `dartvel_client/dartvel_client.dart` barrel exposes generated page
wrappers, and route tables instantiate those wrappers instead of importing page
source files eagerly. On web this allows large applications to load each page
bundle when the route is first visited rather than loading every page in the
initial bundle.

Application code should import one generated entrypoint:

```dart
import 'package:my_app/dartvel_client/dartvel_client.dart';
```

That barrel exports Dartvel core, Dartvel Flutter primitives, generated
functions, routes, configuration, environment access, and generated model
helpers.

↓

```
/
```

```
pages/users.dart
```

↓

```
/users
```

```
pages/users/[id].dart
```

↓

```
/users/:id
```

Navigation is strongly typed. Every route is a member of the generated
`DVRoutes` class, and a route with parameters is a function taking them as
named `String` arguments. A detail page beside its list, like
`users/[id].dart` beside `users.dart`, takes its parameters onto the end of
the name.

```dart
context.navigateToPage(DVRoutes.users);

// For routes with parameters
context.navigateToPage(DVRoutes.usersId(id: '1'));

// A query is still a route. Both halves are generated targets, so either
// page moving is a compile error; /sign-in?from=/account written out as one
// literal holds two paths and neither is checked.
context.navigateToPage(
  DVRoutes.signin.withQuery(<String, String>{'from': DVRoutes.account.path}),
);
```

A module's pages are typed the same way, through `DV.Modules.<id>Routes`,
which the generated barrel exports.

Example:

```dart
DVBox(DVText('Navigate to users')).onPressed(DV.Navigation.to(DVRoutes.users));

// For routes with parameters
DVBox(DVText('Navigate to user 1')).onPressed(DV.Navigation.to(DVRoutes.usersId(id: '1')));
```

## Routing engine

The generated router targets **`go_router`** as its runtime engine. This is a
deliberate, load-bearing choice, not an incidental dependency:

- Type safety and code generation are Dartvel's responsibility, not the
  router's. Dartvel emits the strongly typed `DVRoutes` surface, so
  `go_router`'s own (stringly-typed by default) API is never exposed to
  application code, and a second code generator such as `auto_route`'s
  `build_runner` pass is intentionally avoided — it would compete with Dartvel's
  generator over the same concern.
- Dartvel is URL-first. Static web generation, web-server rendering, and
  `sitemap.xml` all require that every route map to exactly one canonical URL.
  `go_router`'s URL-as-source-of-truth model is the correct foundation for that;
  deep links resolve to paths directly with no separate mapping layer.

`go_router` is an implementation detail behind the generated navigation surface.
Application code must use `DV.Navigation`, `DVRoutes`, and `.navigateToPage(...)`
rather than importing or calling `go_router` directly, so the engine can evolve
(for example, generating onto `StatefulShellRoute` for nested-stack navigation)
without breaking application code.

### Start routes

`dartvel.startRoutes` maps an installed target (`linux`, `windows`, `macos`,
`android`, `ios`, `fuchsia`) to the page it opens on, so one project can be a
website that opens on its home page and a desktop app that opens on its
editor. A browser opens where its address says, so the web is not a key. A
route that is not a page fails the build, naming it.

## Config routes

Pages are routes by file. Routes can also be declared in code, the way a team
coming from `go_router` or `auto_route` already writes them, and the two mix
in one application: one router, one typed `DVRoutes`, one `DV.Navigation`.

A file route suits a page that is mostly its own content. A config route
suits a screen that already exists as a widget taking constructor arguments,
a tab shell, or a section whose guard and nesting read better as a tree than
as folders. Neither is the legacy one.

### Where config lives

In `lib/routes.dart`, which declares a public top-level `routes`:

```dart
// lib/routes.dart
import 'package:my_app/dartvel_client/dartvel_client.dart';

import 'screens/settings_screen.dart';
import 'screens/order_screen.dart';

final List<DVRouteNode> routes = <DVRouteNode>[
  DVRoute(
    path: '/settings',
    title: 'Settings',
    builder: (context, state) => const SettingsScreen(),
  ),
  DVRoute(
    path: '/orders',
    builder: (context, state) => const OrdersScreen(),
    routes: <DVRouteNode>[
      DVRoute(
        path: ':id',
        name: 'order',
        builder: (context, state) => OrderScreen(id: state.params['id']!),
      ),
    ],
  ),
  DVShellRoute(
    redirect: (context, state) =>
        DV.Auth.currentUser == null ? DVRoutes.login : null,
    builder: (context, state, child) => AdminFrame(child: child),
    routes: <DVRouteNode>[
      DVRoute(path: '/admin/reports', builder: (context, state) => const Reports()),
    ],
  ),
];
```

`dartvel.routes: lib/app/routes.dart` in `pubspec.yaml` moves it. There is
no annotation, no second generator and no `build_runner`: `dartvel routes`
reads the file lexically, as it reads pages, and the generated router imports
it. A project without the file has no config routes and pays nothing.

The path is written once, in `path:`, and nowhere else. The CLI reads it to
generate the typed target, so it must be a plain string literal; anything
else is `DV-ROUTE-003`, because a route the build cannot read is a route with
no target, no conflict check and no sitemap entry.

| Type | `go_router` counterpart | What it is |
|---|---|---|
| `DVRoute` | `GoRoute` | a path and the widget it shows, with optional `name`, `title`, `redirect`, `transition`, `preview` and child `routes` |
| `DVShellRoute` | `ShellRoute` | a frame around its child routes, which render in a nested navigator |
| `DVStatefulShellRoute` + `DVShellBranch` | `StatefulShellRoute.indexedStack` + `StatefulShellBranch` | tabs, each branch keeping its own stack; the builder receives a `DVShellNavigation` with `currentIndex` and `goBranch(i)` |
| `DVGoRoutes` | a `List<RouteBase>` | an existing application's `go_router` routes, mounted as they are |
| `DVRouteState` | `GoRouterState` | `uri`, `path`, `pattern`, `params` and `query` of the match |

Builders take `(BuildContext, DVRouteState)`, and a redirect returns a
`DVRouteTarget?` — a typed target rather than a string — possibly
asynchronously.

### Typed navigation

Every config route gets a member on the same generated `DVRoutes` the pages
do. Its name comes from the path with the parameters dropped, as a page's does
(`/settings` is `DVRoutes.settings`, `/team/:member` alone is
`DVRoutes.team(member: ...)`), and `name:` replaces it. A config route that
collides with another -- `/orders` and `/orders/:id` both reduce to `orders`
-- is `DV-ROUTE-002` until one says `name:`, because the file that declares
it is the place to choose; the `/orders/:id` above is
`DVRoutes.order(id: '42')`. A page has no `name:`, so a page beside its list
takes its parameters on the end instead (Tabs, below). `name:` is an
identifier, not a path, so it repeats nothing.

```dart
DVBox(DVText('Settings')).onPressed(DV.Navigation.to(DVRoutes.settings));
DVNavLink(to: DVRoutes.order(id: '42'), child: DVText('Order 42'));
```

There is no second navigation API for config routes. `DV.Navigation.to`,
`navigate`, `push`, `back`, `DVNavLink` and `context.navigateToPage` take a
`DVRouteTarget` and do not know which source a route came from.

### How the two merge

The CLI generates one `GoRouter`. Its route list is every generated route —
pages, model pages, module mounts, account pages — and every config route,
ordered by one rule regardless of source: **at the first segment where two
routes that could match the same URL differ, a static segment is matched
before a parameter, and a parameter before a catch-all.** `/users/new` is
reached before `/users/:id` whether either is a file or a config route, and
whichever was declared first. `go_router` on its own matches in list order,
so a parameter route listed first makes the static one unreachable without a
word; Next.js and Expo Router rank routes for the same reason. Routes that
cannot match the same URL keep their declared order.

A shell, and a route with children, moves as one group, because a router
cannot match half a shell first. When two groups would each have to come
before the other, the build fails with `DV-ROUTE-004` naming both pairs.

What a config route is given, and what it is not:

- **Given**: the route state (`context.dvParams`, `context.dvQuery`), the page
  lifecycle (`context.lifecycle.page`), the project's SEO defaults with the
  route's `title:`, and the project's page transition unless `transition:`
  says otherwise.
- **Not given**: `DVPageShell`, `_layout.dart` wrappers, `.loading.dart` and
  `.error.dart` siblings, or a deferred library. Those belong to a page file
  and its folder. A config route's screen brings its own scaffold, a
  `DVShellRoute` is its layout, and it is compiled into the bundle the routes
  file is in. A screen worth splitting out of that bundle is either a page, or
  a builder over a `deferred` import in `routes.dart`.

### Conflicts

A route has one source. Declaring the same path twice is a build error,
never a precedence rule, for the reason Adoption gives: the route that lost
would stop being reachable and nobody would notice.

- `DV-ROUTE-001`: a config route has the same shape as a page, a model's
  generated page, a mounted module's route, or another config route.
  `/users/:id` and `/users/:slug` are the same shape. Both sources are named.
- `DV-ROUTE-002`: two routes generate the same `DVRoutes` member. The fix is
  `name:` on the config route.
- `DV-ROUTE-003`: the routes file has a route the build cannot read: a `path:`
  or `name:` that is not a plain literal, a spread or collection `if` in a
  route list, or a `dartvel.routes` pointing at a file that does not exist,
  or one with no top-level `routes`.
- `DV-ROUTE-004`: routes that cannot be ordered so that each is reachable.

A `GoRoute` inside `DVGoRoutes` that repeats a page's path is `DV-ADOPT-002`,
as a host router's always was.

### Guards and redirects

`redirect:` on a `DVRoute`, `DVShellRoute` or `DVStatefulShellRoute` runs
before the route activates, and on a parent it runs for every route under it,
as in `go_router`. It returns the target to send the visitor to, or null to
let the route through.

The application-wide guard, `lib/pages/_guard.dart`, applies to config
routes too. It protects the application rather than a folder of it, and a
config route slipping past the guard a team wrote for every page is a public
page nobody decided to make. A guard in a subfolder of `lib/pages` belongs to
that folder and does not. The root guard runs first, then the route's own
redirects from the outside in.

A config route behind any redirect is listed in `dartvelGuardedRoutes`, so it
is left out of `sitemap.xml`, and its link preview is a sign-in card: its
`title:` and that it needs signing in, never the screen the redirect protects.

### Nesting

`routes:` under a `DVRoute` nests with a relative path (`':id'` under
`'/orders'` is `/orders/:id`), and the child is pushed on top of its parent,
so back from an order goes to the order list. Routes under a `DVShellRoute`
or a `DVShellBranch` are written absolute and render inside the shell's
builder. Shells nest. Each branch of a `DVStatefulShellRoute` may name its
`initialLocation` as a `DVRouteTarget`.

A route pushed over its parent takes the platform's push transition unless it
names a `transition:` of its own, because that page is what carries the iOS
edge swipe back; the custom transition page every other route gets has no
gesture at all.

### Tabs: a stack per tab

Multiple navigation stacks that keep their state are what `go_router` users
ask for most (go_router #99126, #99124), and `StatefulShellRoute` is the
answer. Both sources reach it:

- **Config**: `DVStatefulShellRoute` with a `DVShellBranch` per tab.
- **Files**: a `_layout.dart` whose class extends `DartvelTabsLayout` makes its
  folder tabs. The layout names the pages that open each tab, in order, by
  their typed targets, and builds the frame around `shell`:

```dart
// lib/pages/(tabs)/_layout.dart -- (tabs) is a route group, so it adds nothing
// to the paths below it.
class const LibraryTabs({super.key, required super.shell})
    extends DartvelTabsLayout {
  static const List<DVRouteTarget> tabs = <DVRouteTarget>[
    DVRoutes.library,
    DVRoutes.saved,
  ];

  @override
  Widget build(BuildContext context) => Scaffold(
        body: shell,
        bottomNavigationBar: NavigationBar(
          selectedIndex: shell.currentIndex,
          onDestinationSelected: shell.goBranch,
          destinations: const <Widget>[/* ... */],
        ),
      );
}
```

Every page in the folder belongs to the tab whose path it extends, and is
pushed over the page whose path it extends in turn: `library/[book].dart` is
pushed over `library/index.dart`, inside the Library tab. A tab that is not a
page in the folder, or a page that belongs to no tab, is `DV-ROUTE-005`. The
tabs layout is the shell; it is not also wrapped around each page, and layouts
above the folder still are.

Each tab keeps its stack and its widgets' state while another is on screen,
and back pops inside the tab on screen before anything else: the Android back
button through the router's delegate, and the iOS edge swipe through the
pushed page.

A detail page beside its list would reduce to the list's typed target
(`/library` and `/library/:book` are both `library`). The route with
parameters takes them on the end instead, `DVRoutes.libraryBook(book: ...)`,
where that used to stop the build. A config route says `name:` instead.

### Async guards

A redirect or a guard may be async, as a session check is. While the first
location of a launch, a deep link or a reload is still being decided,
`go_router` builds nothing (go_router #133746) and the screen is blank. The
generated router is a `DVRouter`, a `GoRouter` that paints `DVRoutePending`
there instead: the theme's page background and a progress indicator,
announced as loading. After that the router always has a page, and keeps it on
screen while the next location resolves.

### Deep links and web URLs

A config route is a URL like any page. It is in `dartvelRouteManifest`, so a
web build writes its `index.html` and prerenders it, the service worker
precaches it, `sitemap.xml` lists it unless it is guarded or parameterised, and
a deep link, an app link, a home-widget launch or a browser reload resolves it
through the same router. Browser back and forward move through it as through
any page.

Every site with a `sitemap.xml` (`dartvel.seo.siteUrl` set) also has a readable
`/sitemap` page, unless the application defines its own. It is a route like
`/404` and `/offline`, rendered through the one render path, and it reads the
site's own `sitemap.xml` (one source, so the two never disagree): an "XML
SITEMAP" label under a "Back to <site name>" link to the home page (a real link, so it works before the app loads), the site name as the page heading, its description, the number
of pages, then each page as a link with its last-modified date, in the app's
theme, light or dark. A long sitemap builds its rows as they scroll into view
(lazy lists); the build's capture still reads every row. `sitemap.xml` keeps its
XSL stylesheet and does not list `/sitemap` itself.

### DV.Navigation and DVNavLink

A link to a config route is a link: an anchor in the semantics tree, keyboard
focus, middle click to a new tab. The link is a semantics node of its own,
named by its own words: a link directly in a page body is never merged with the
paragraphs around it. A link inside a sentence (a `WidgetSpan` of a
`Text.rich`) is read in its place in the sentence, so the server-rendered
document says "on Our work." and not "on . Our work". A sentence with
several links places each with `DVWidgetSpan` instead of `WidgetSpan`:
two links never share a node, and Flutter reads a plain placeholder that
is a node after all of its paragraph's text, so "Our privacy policy,
terms and refund policy" came out as "Our , and" with the links after it. The
server-rendered document writes such a sentence as one paragraph with each
link in it, and a piece that starts with closing punctuation follows the one
before it directly: "Get a free quote. Our privacy policy, terms and
refund policy", never "free quote . Our privacy policy ,". Preload has nothing of its own to fetch —
there is no deferred library — so it is the web document prefetch every
route gets. Every route has a preview. An open route's preview builds its
screen for the location the link names, parameters included (`/orders/9`
previews `/orders/:id` with `id` = `9`). A guarded route -- a page under a
guard or with a policy, or a config route behind a redirect -- previews only
its public title and that it needs signing in, so a hover never shows a
signed-out reader what the guard protects. `preview: DVLinkPreview.none`
turns it off for a screen too heavy or too live to build on a hover; it is
the only way to turn it off.

**Every `DVNavLink` previews by default, with nothing to register or
configure** (resting pointer, keyboard focus, long press). A route with no
registered preview shows a card from its server-rendered title and
description (on the web; its address elsewhere). A link to another site
(`DVNavLink.external`, or a route another host of `dartvel.hosts` serves)
shows the site's title, description, site name, icon and share image, read by
the app's own server at `GET /_dartvel/link-preview?url=` -- a built-in of
every Dartvel `Router`, so every web-server binary and backend has it, and an
application route at the same path wins. The server refuses anything but
http(s), local and metadata names (`localhost`, `*.internal`, single-label and
numeric hosts) and any host with a loopback, private, CGNAT, link-local,
multicast, reserved or documentation address (IPv4 and IPv6, mapped and NAT64
forms included), checked before connecting and after each of at most three
redirects, and connects to the address it checked (no DNS rebinding). The
read has 5 seconds and 512 KB, only `text/html` is parsed, everything is
returned as plain text, results are cached a day (failures ten minutes) in
memory and `DV.Cache`, and one client can make it fetch 30 new pages a
minute. The image and icon are served from `GET
/_dartvel/link-preview/image?url=` -- only an address a preview offered, only
PNG, JPEG, GIF, WebP, AVIF or ICO bytes, with `nosniff` and a sandboxing CSP
-- so the page's own Content-Security-Policy and cross-origin isolation stay
untouched. A file (`.pdf`, `.vcf`, ...), `mailto:`, `tel:` and any other
scheme get a card naming what it is and its address, with no fetch. The plain
`web` target has no server, so a link to another site shows its address card.
The card is an enhancement only: the server-rendered document is unchanged,
and the card is excluded from the semantics tree as the page card is.

`DVNavLink.external`, and every other link that leaves the app (`DVLinkOpener.open`),
opens in the browser on the web and through the platform elsewhere: on Android
an ACTION_VIEW intent, so a web address opens the browser, `tel:` the dialer and
`mailto:` the mail app. Only http, https, mailto, tel, sms, smsto, geo and market
addresses are handed over; `intent:`, `file:` and `content:` ones are refused.
A platform without the `links.open` binding does nothing rather than throw.

### A Navigator 2.0 app

An app with its own `RouterDelegate` keeps it, and keeps its own route table.
`dartvelNavigator2_0Routes` returns every Dartvel route, mounted under `at`, as
entries for that table -- all of them, as a list to spread, not a lookup per
location:

```dart
late final List<DVNavigatorRoute> table = <DVNavigatorRoute>[
  DVNavigatorRoute('/settings', (Uri uri) => const MaterialPage(child: SettingsScreen())),
  ...dartvelNavigator2_0Routes(at: '/app', onLocationChanged: go),
];

// RouterDelegate.build:
Navigator(pages: [homePage, ...dvNavigatorPages(location, table)], onDidRemovePage: (_) {})
```

The delegate owns the location, the stack and the address bar. The first entry
that matches a location answers. Under a prefix a final `<at>/**` entry gives
an unknown path under the mount Dartvel's not-found page. Every Dartvel entry
builds the same page, keyed by the mount, so moving between Dartvel locations
keeps it; guards, parameters, the query and back behave as in a Dartvel app,
and navigation inside Dartvel is reported to `onLocationChanged`.

`MaterialApp.router` and `CupertinoApp.router` compose instead:
`dartvelRouterConfig(at: '/app', existing: yourConfig)` answers Dartvel's paths
and hands every other location to the app's own parser and delegate.

### Bringing an existing go_router app

Both directions work, so an application can adopt Dartvel without handing
over its router, or hand it over without rewriting its routes.

**Keep the host's router.** The generated client offers its routes — pages,
config routes and tabs — for the host's own `GoRouter`, as a sub-tree at the
root or under a prefix:

```dart
final GoRouter router = GoRouter(
  routes: <RouteBase>[
    ...hostRoutes,
    ...dartvelRoutes(at: '/app'),
  ],
);
DVNavigation.attach(router);
```

Under a prefix every Dartvel path moves: each route, each tab's initial
location, and every location a Dartvel redirect or guard returns, so a guard
written as `return '/login'` still lands on Dartvel's sign-in page.
`DV.Navigation`, `context.navigateToPage` and `DVNavLink` place a target under
the prefix when Dartvel serves its path and hand it to the host's router as it
is when not, so `DV.Navigation.navigate(DVRoutes.settings)` goes to
`/app/settings` and a target for the host's `/profile` goes to `/profile`. The
host keeps its own top-level redirect, error page and URL strategy;
`createDartvelRouter` sets its own only when it owns the router.

**Hand the router over.** An application that already has a `go_router` route
list mounts it into the generated router instead of rewriting it:

```dart
final List<DVRouteNode> routes = <DVRouteNode>[
  DVGoRoutes($appRoutes), // a List<RouteBase>, go_router_builder's included
  DVRoute(path: '/settings', builder: (context, state) => const SettingsScreen()),
];
```

Those routes keep their own builders, redirects and names, are not wrapped
and not reordered internally, and are reached the way they always were —
`context.go(...)` keeps working, because it is the same router. They get no
`DVRoutes` members: the CLI cannot read a list built somewhere else, and a
typed target guessed from half the information is worse than none. A route
moved from `DVGoRoutes` to `DVRoute` gains its target, so an application
migrates one route at a time, and the `DV-ADOPT-002` check covers the
remainder against pages meanwhile.

| Code | Meaning | Level |
|---|---|---|
| `DV-ROUTE-001` | a path is declared twice: by a page file and a config route, or by two config routes | build `error` |
| `DV-ROUTE-002` | two routes generate the same typed target in `DVRoutes` | build `error` |
| `DV-ROUTE-003` | the routes file declares a route the build cannot read | build `error` |
| `DV-ROUTE-004` | routes cannot be ordered so that every one is reachable | build `error` |
| `DV-ROUTE-005` | a tabs layout names a tab that is not a page in its folder, or a page in its folder belongs to no tab | build `error` |

---


# State

Stability: `Contract` · Status: `Partial`

Local

```dart
final counter =
    context.signal(0);
```

or

```dart
signal(context, 0);
```

Both take a Flutter `BuildContext` and live in `dartvel_flutter`.

## Signals outside Flutter

Stability: `Draft` · Status: `Designed`

Signals without a `BuildContext`, for pure Dart applications, are designed and
not built. There is no `DV.signal()` helper and no `DVContext.builder` yet.
`DVContext` exists in `dartvel_core` as the context a backend function and
`DV.transaction` receive. The design makes it a universal context object for
Flutter, server, CLI and web environments:

```dart
DVContext.builder((DVContext context) {
  final count = signal(context, 0);
  return DVText(count.value.toString());
});
```

`DVContext` mirrors useful `BuildContext` capabilities in Flutter apps and
exposes Dartvel-specific context for non-Flutter platforms. Unsupported
Flutter-only context operations fail clearly outside Flutter instead of silently
pretending to work.

## Global

Register

```dart
DV.global<Cart>(Cart());
```

Retrieve

```dart
DV.global<Cart>();              // no instance passed: a read
DV.global<Cart>(null, 'store'); // a read from a module's namespace
```

The signature is `T global<T>([T? instance, String namespace = ''])`. Passing an
instance registers it; passing none — or `null`, when a namespace argument
follows — reads. [Modules](#modules) uses the second form, which is the same
call rather than a different one.

Reactive

```dart
context.global<Cart>();
```

Models become reactive automatically

```dart
user.signal(context);
```

Collections too

```dart
users.signal(context);
```

Read-only

```dart
counter.read();
user.signal(context).read();
```

Internally powered by Riverpod, through `flutter_riverpod`.
Normal `signal()` tracks by parent widget or context. `DV.global` tracks by
data type, so each type must be unique. Setting the same type replaces the
previous value for that type.

---

# Models

Stability: `Contract` · Status: `Partial`

```dart
@DVModel()
class const _User({required final String name, required final String email});
```

Annotated models are private schema inputs by validation: `@DVModel() class
_User ...` generates the public `User` type. Generated static members such as
`User.Form()`, `user.Form()`, `User.List(...)`, `User.Table(...)`, and
`User.Page(...)`
belong to that generated public class.

Pages, functional widgets, backend functions, jobs, AI tools, and models are
private generation inputs. This is a hard generator rule:
`@DVModel() class User`, `@DVPage() Widget usersPage(...)`,
`@DVFunctionalWidget() Widget button(...)`, and
`@DVBackendFunction() Future<User> getUser(...)` must fail with clear rename
messages that instruct the developer to rename them to `_User`, `_usersPage`,
`_button`, and `_getUser`. Application
code references only the generated public API from
`dartvel_client/dartvel_client.dart`, such as `UsersPage`, `Button`,
`getUser`, and `User`.

Private `@DVPage`, `@DVFunctionalWidget`, `@DVBackendFunction` and
`@DVJob.handler()` function inputs take either body. The generator lowers the
body into the generated public code, so no source-local `part` file is needed
and the generated file reads as ordinary Dart:

```dart
@DVPage()
Widget _usersPage(BuildContext context) => DVBox.list([DVText('Users')]);

@DVFunctionalWidget()
Widget _featureCard(String title) => DVBox(DVText(title));

@DVBackendFunction()
Future<String> _getEcho(String input) async => 'Echo: $input';
```

Generated page and backend scaffolds use that shape. A lowered body is moved
into generated code, so it cannot reach a private top-level symbol in the file
it came from: the generator refuses one that does, naming the symbol, rather
than emitting generated code that does not compile. Public annotated functional
widget inputs always fail.

The generator reads a data model's `final` fields from primary constructors
and classic declarations, retaining their declared defaults. Adding
`final String storyJson = ''` lets records saved before the field existed
read missing or null story text as `''`. The same rule applies to numeric,
boolean, DateTime and enum defaults; existing non-null values are preserved.
A non-nullable field without a default fails with its data model, field and
record key named, so the application can backfill deliberately. Literal SQL
defaults also backfill added columns as described in [Database](#database).
A data model automatically generates:
* Database schema
* CRUD
* Validation
* Serialization
* `.copyWith`
* Forms, Pages, Lists, Tables, and generated components (`.Form`, `.Page`)
* APIs
* Queries
* Model sync and presence

Generated `==`, `hashCode` and `.merge` are designed and not built.

### Queries

A model is the query surface: `Order.where(...)`, `Order.orderBy(...)`,
`Order.query` and, for a soft-delete model, `Order.withDeleted` return an
immutable `DVQuery<Order>`. The lambda is typed (a misspelt field or a
comparison the field's type lacks is a compile error) and runs once, when the
query is built; a captured Dart value is a bound parameter. Nothing runs until
a terminal method: `all`, `first`, `firstOrNull`, `find`, `count`, `exists`,
`sum`, `avg`, `min`, `max`, or a page (`paginate`, `simplePaginate`,
`cursorPaginate`). The filter, order, paging and aggregate are the database's;
no row is loaded to be filtered in Dart.

```dart
await Order.where((order) => order.status.equals(.open)).count();
await Order.where((order) => order.isOverdue).sum((order) => order.cost);
```

Conditions combine with `&`, `|` and `~`; text fields have `contains`,
`startsWith` and `endsWith`; a field the model declares nullable has `isNull`
and `isNotNull`. Nulls sort as the smallest value on every engine. A model
field named `where`, `orderBy` or `query` is refused (`DV-QUERY-017`).

A model declares the rules its values meet, which fields no two records share,
the indexes it asks for and who may use its data beside its fields:

```dart
@DVModel(
  indexes: <DVIndex>[DVIndex(<String>['status', 'publishedAt'])],
  access: DVModelAccess(view: DVAccess.anyone, create: DVAccess.team),
)
class const _Article({
  required final String id,
  @DVModel.validate(minLength: 3, maxLength: 120)
  required final String title,
  @DVModel.uniqueField()
  @DVModel.validate(pattern: '[a-z0-9-]+')
  final String? slug,
});
```

These are read into the model's Studio spec, which Studio and the data API
check every write against, and they are exactly what Studio writes when a
model designed there is written out to source (Dartvel Studio). The generated
`save()` checks the value rules before it writes and throws
`DVModelRuleError`; uniqueness is checked on Studio's and the data API's
writes and by the unique index Studio asks the database for, and the
generated `save()` does not check it itself yet. A field that lists `rules:` (see [Validation](#validation)) gets the wider rule set, including `DVRule.unique(Model)`, checked by `save()` before it writes.

`access:` is the one answer to who may view, create, update and delete the
model's records, asked the same way by every surface that serves them: the
data API, the GraphQL fields the model generates and the model's pages. A
policy registered for `<Model>.<action>` decides first; without one the
declared access does (`viewAny` and `view` are its `view` rule; `team` is whoever
the application's `Studio.access` policy admits); with neither, GraphQL
refuses and a page is public unless its record is personal. A model's
protected fields are never revealed by its access, only by its
`viewSensitive` policy. So a model declaring `view: DVAccess.team` has no
public page.

---

# Record History and Optimistic Concurrency

Stability: `Draft` · Status: `Partial`

Offline-First Models answers what happens when a device that was disconnected
reconnects. Two people editing the same order on two desks, both online, is the
ordinary case, and it has the same shape: a write landing on a record that has
moved since it was read. This section answers it with the same vocabulary, and
keeps the record of what changed.

## One version, one conflict vocabulary

Every model carries a generated version. It is the same version offline replay
compares to decide whether a queued mutation is stale, so there is one notion
of "the row moved" rather than two that disagree at the edges.

Writes are checked against it by default:

```dart
final order = await Order.find(id);
await order.copyWith(quantity: 3).save();   // refused if the row moved
```

```dart
try {
  await order.save();
} on DVConflictError catch (conflict) {
  conflict.mine;    // what this session wrote
  conflict.theirs;  // what the row holds now
  conflict.base;    // what this session read
}
```

**Versioning is on by default, and opt-out.** A lost update is silent: the
second writer sees success, the first writer's change is gone, and nothing in
the system knows. Making the safe behaviour opt-in means every application has
it wrong until somebody notices in production. The cost is one integer column
and one predicate on update, which is the cheapest correctness in the
specification. `@DVModel(version: false)` exists for append-only tables where
writes never contend, and says so at the declaration.

`DVConflict` is the enum Offline-First Models already defines, with one member
added for the online case:

| Strategy | Resolution |
|---|---|
| `DVConflict.ask` | refuse the write and hand both versions to the caller — the online default |
| `lastWriteWins` | the later write by declared clock, whole model |
| `serverWins` | the local change is discarded and reported |
| `fieldMerge` | per field, the later write by declared clock |
| `DVConflict.resolver(fn)` | a typed resolver the application writes, given both versions |

The difference between online and offline is not the vocabulary; it is whether
anybody is there to ask. Online, the writer is present, so the default refuses
and lets them decide. Offline, nobody is present at the moment of the merge, so
a strategy has to decide in advance — which is why `DVConflict.ask` is not a
legal offline strategy and is refused at build time (`DV-HISTORY-002`).
The build-time check is not written yet. `DVOfflineStore` refuses
`DVConflict.ask` when it runs.

Generated forms know the outcome: a refused save reloads the record, shows what
changed underneath, and offers the merge rather than throwing the person's
typing away. That form behaviour is designed and not built. A generated form
saves at the version it read, and a save over a row that moved is refused
with `DVConflictError`.

## History

```dart
@DVModel(history: DVHistory(keep: Duration(days: 365)))
class _Order(
    String reference,
    int quantity,
);
```

```dart
await order.history();          // who changed what, when, in which transaction
await order.revert(to: entry);    // a reversible transaction, not a raw write
```

Each entry records the actor, the tenant, the transaction identifier, and the
fields that changed. It is written **in the same transaction as the change**,
because a change log that can miss entries when a separate write fails is not
a record of anything (`DV-HISTORY-005`).

**History is opt-in, and retention is declared with it.** A change log is a
second copy of the data with a different lifetime, so switching it on for every
model would double storage quietly and put values somewhere the application's
own retention rules were never applied. Retention is enforced by the generated
scheduled jobs the rest of the platform uses, not a new sweeper
(`DV-HISTORY-004`).

Volume has somewhere to go: history is stored in the application's database by
default and can be pointed at another adapter, ClickHouse among the databases
already supported, without changing what `order.history()` returns.

**Sensitive fields are recorded as changed, never as values.**
`@DVModel.sensitiveField()` excludes a field from logs, traces and analytics;
copying it into a history table would defeat that in the one place nobody
thinks to look. An entry says the field changed and by whom. The honest
consequence is that `revert` cannot restore one: it restores what it holds,
reports the fields it could not, and leaves them to be set deliberately
(`DV-HISTORY-003`).

## Soft delete

```dart
@DVModel(softDelete: true)
class _Invoice(
    String number,
);
```

```dart
await invoice.delete();     // marked, not removed
await Invoice.restore(id);
Invoice.find(id);           // excludes soft-deleted rows
Invoice.withDeleted.find(id);
```

Queries, model pages, tables, search indexes and sync all exclude soft-deleted
rows by default — Search already assumes this filter exists, and this is where
it is specified. Restoring is refused rather than forced when a unique field
has since been taken by a live record, because the alternative is two rows
claiming one invoice number (`DV-HISTORY-006`).

## Model observers

A model's lifecycle hooks are a member of the model, not a companion class:

```dart
final observation = Article.observe(
  saving: (Article article) => article.copyWith(title: article.title.trim()),
  creating: (Article article) => article.copyWith(slug: slugify(article.title)),
  deleting: (Article article) {
    if (article.pinned) throw const DVModelVetoed('Unpin it first.', status: 409);
  },
  created: (Article article) =>
      DV.Events.dispatch(ArticlePublished(article.id), afterCommit: true),
  afterCommit: true,
);
observation.cancel();   // removes every hook it registered
```

- **Before a write.** `saving` runs on every `save()`, then `creating` for a
  record that does not exist yet or `updating` for one that does. A before-hook
  returns `null` to keep the model or a replacement (usually `copyWith`) to
  write that one instead; the replacement keeps the version the original was
  read at, so conflict checks still apply. It refuses by throwing
  `DVModelVetoed`, a `DVRefusal` (422 by default), after which nothing is
  written and a backend function answers with it.
- **Before a delete or restore.** `deleting` (and `restoring`, for a model with
  `softDelete: true`) cannot change the model, only let it go ahead or throw.
- **After.** `created` or `updated`, then `saved`; `deleted`; `restored`. They
  run after the change is stored and published. A throwing after-hook fails the
  call but does not undo the write; inside `DV.transaction` the transaction's
  rollback does.
- **After commit.** With `afterCommit: true` the after-hooks wait for the open
  `DV.transaction` to commit and are dropped on rollback; with none open they
  run at once.
- **Order.** Observers run in registration order; each sees the replacement the
  one before returned. Register them in `@DVBoot`.
- Covers `save`, `destroy` and `restore` of database and offline models.

Not built: hooks for `Model.importCsv`, history `revert` and Studio or data API
writes (they write through the record layer, below the model), `forceDeleting`,
and observers declared on the model's source class.


## Studio

Studio inherits the application’s effective Material theme. New projects use
`dartvelDefaultTheme(.light)` and `dartvelDefaultTheme(.dark)`, shared with the
Dartvel site, including its bundled Manrope font. Full theme parity is still
partial: Studio’s custom color tokens and the visible server-rendered first
frame have not yet been migrated.

### It is part of the app, and it is reachable

Studio's screens are routes of the application, rendered by the same
`dvRenderRoutePage` as every public page, not a second Flutter application
beside it. `<mount>` is Pages, `<mount>/<screen>` is that screen and
`<mount>/<screen>/<object>` opens one thing inside it, so a screen can be
linked, bookmarked and reloaded. Each is also served as a document built from
the same data Studio's API reads, which is what a crawler, a printer and the
browser's own Ctrl+F read.

Every control in Studio is drawn from one of three widgets —
`DVStudioIconButton`, `DVStudioControl`, `DVStudioSwitch` — so the whole of it
answers the keyboard: each takes the focus, answers Enter *and* Space (the web
binds Enter to `ButtonActivateIntent` and every other platform to
`ActivateIntent`, so a control answering only one does nothing on the other),
declares its role and its name to a screen reader, and draws its own focus
ring. A control with nothing to do says so and is not a focus stop.

The sign-in page follows that contract too: its email and password fields
have accessible labels, Tab from the password reaches Sign in, and Enter
activates the focused action or submits the password field. Signing in
returns to the guarded deep link only after the server admits the account.

Data, Site map and Team also answer the readable `/data`, `/sitemap` and
`/team` paths beneath the configured mount. Existing `/models`, `/routes` and
`/access` addresses remain valid. A data record opens at
`<mount>/data/<model>/<record>`; selecting, saving and closing its form updates
the address. A missing model or record must not silently open another object.

### Undo over page documents

Studio's undo over page documents and this are the same mechanism seen twice:
a versioned record with entries that can be reverted in a reversible
transaction. Studio reads `history()` for any model with it enabled, so an
administrator can see who changed a price and put it back without SQL.

Studio has no history view yet. `model.history()` and `model.revert(to:)` are
generated and can be called from application code.

## Diagnostics

| Code | Reason | Level |
|---|---|---|
| `DV-HISTORY-001` | write refused: the record changed since it was read | `error` |
| `DV-HISTORY-002` | `DVConflict.ask` declared as an offline strategy, where nobody is present to ask | `error` |
| `DV-HISTORY-003` | revert could not restore a sensitive field; history records the change, not the value | `warning` |
| `DV-HISTORY-004` | history entries removed by the declared retention | `info` |
| `DV-HISTORY-005` | history entry could not be written; the transaction was rolled back | `error` |
| `DV-HISTORY-006` | restore refused: a unique field is held by a live record | `error` |

## Deliberately absent

- **A second conflict vocabulary.** `DVConflict` is Offline-First Models', with
  `ask` added for the case where somebody is present.
- **History on by default.** It is a copy of the data with its own retention;
  turning it on for a model is a decision with a storage bill.
- **Reverting someone else's concurrent change silently.** `revert` is a
  reversible transaction and takes the same version check as any other write.

---

# Forms

Stability: `Contract` · Status: `Partial`

Automatic

```dart
DVForm<User>()
```

With no record, the form starts from the model's generated default.

Editing

```dart
DVForm<User>(user, (edited) => save(edited))
```

Or on the data model, which builds the same `DVForm<User>` and takes no
callback at all:

```dart
User.Form()   // creates a record
user.Form()   // edits that record
```

Saving is what a form does, so neither asks the application to wire up its
own save, and whether this reader may create or edit is the policy's answer —
the same policy the page and the backend function ask. `DVForm<User>()` with
no record and no callback is display-only: it has nobody to hand the edited
record to, and shows no submit or reset controls. The automatic form renders
each field the model serializes as a text input (`DVText(value).input(...)`).

Manual

```dart
DVForm<User>.builder((controls) => someComposedWidget)
```

Editing

```dart
DVForm<User>.builder((controls) => someComposedWidget, user)
```

The builder receives the generated `UserFormControls`, typed as its base
`DVFormControls`:

- one getter per field that is not sensitive, such as `controls.email`, which
  reads the field's current value
- a validity getter for each `String` field, such as `controls.emailIsValid`.
  A field whose name contains `email` must contain `@`; any other must not be
  blank
- `controls.submit()` and `controls.reset()`

A sensitive field is left out of the controls unless it was opted back in with
`@DVModel.sensitiveField(showInForms: true)`.

## A half-filled form survives

Stability: `Draft` · Status: `Designed`

A long form loses everything to a crash, a dead battery, or a tab closed by
mistake, and the framework already has the place to keep it:

```dart
DVForm<Application>(autosave: true)
```

The draft goes to the shared store the page builder and window state already
use — local first, and synced under the user's own key where the model syncs,
so a form begun on a phone is finished on a laptop. It is a draft and never a
record: nothing is persisted to the model, no validation runs against it, and
no policy sees it, because a half-filled application is not an application.

Drafts expire, and sensitive fields are excluded from them by construction —
the same exclusion set that keeps them out of logs and AI context, for the same
reason. A recovered draft is offered rather than restored silently, since
someone who abandoned a form deliberately should not find it waiting.

None of this is built. `DVForm` takes no `autosave` argument yet.

## A form is driven from the keyboard

Stability: `Contract` · Status: `Shipped`

Nothing is added and nothing is wrapped. Every form Dartvel draws — the
automatic form, `DVForm.builder`, a generated model page's form, the auth
screens — is a keyboard form by construction:

- Tab and Shift+Tab walk the fields and the controls in the order the form is
  drawn. Enter in a single-line field moves to the next one; Enter in the last
  field submits. In a field drawn `.input(multiline: true)` Enter is a
  newline, because a paragraph of text does not want to save itself.
- Anything drawn with `.onTap()` or `.onPressed()` is a real control: it takes
  the focus, Enter or Space presses it, it announces itself as a button with
  the name it was given, and it draws a focus ring while it holds the focus.
  The ring is drawn by the control rather than taken from a theme, so it is
  there in an application that never installed Material widgets.
- On the web the semantics tree is built on every page, so its elements are
  focusable DOM. The browser's own focus ring and tap highlight on them are
  hidden after a pointer or touch and shown again while the user moves with
  the keyboard: a click never draws a box around a button's text, and a Tab
  always shows where focus is.
- A save the model refuses is shown on the form in a live region, written
  under the field it names, and given the focus. A person who pressed Enter
  and was refused is looking at a form that otherwise looks unchanged.

`DVFormScope` is the public piece of this, for inputs a form does not draw
itself. It holds the field order and the submit; an application that lays out
its own inputs inside one gets the same behaviour:

```dart
DVFormScope(
  onSubmit: save,
  child: DVBox.list(<Widget>[
    DVText(name).input(label: 'NAME'),
    DVText('Save').semanticButton().onTap(save),
  ]),
)
```

A field outside a scope behaves the way a lone text field always did.

## An obscured field can be read back

Stability: `Contract` · Status: `Shipped`

A field drawn `.input(obscureText: true)` — a password, or a
`@DVModel.sensitiveField()` a form lets a person set — starts with a Show
password control. Someone typing on a keyboard is the person most likely to
mistype and least able to reach for a mouse, and a field that cannot be read
back cannot be corrected without losing everything typed into it.

The control is a button, not an icon: Tab reaches it and Enter or Space
presses it. It is a toggle button in the ARIA sense: one name, "Show
password", which is also its tooltip, and a pressed state for whether the
value is showing (`aria-pressed` on the web, the platform's toggled state
elsewhere). It does not rename itself "Hide password" once pressed: a screen
reader would then read an instruction where it should read a state.

Every hidden field in every Dartvel app has the same control: a form's
password and sensitive fields, the prebuilt account pages, and Studio's
sign-in, first-run setup and record editor.

It works before Flutter has painted. A page's server-rendered document
carries its fields as labelled inputs, and a password input carries the same
eye -- `<button type="button" aria-pressed="false" aria-label="Show password"
title="Show password" data-dv-reveal>` -- which flips the field through one
small script element in the document, the same text beside every eye. Never an
inline `onclick`: a page's policy lists its inline scripts by hash
(`'inline-scripts'`) and no hash allows an inline event handler, so the eye
would be dead until Flutter took over. When the app takes over, each field picks up what was typed
into the document's input of the same label and whether its eye was pressed,
so nothing typed early is lost, and the document's input is emptied. With
scripting off the document's eye is not drawn, since it could not work;
signing in from the document alone also needs the app, because the auth
endpoints require the CSRF header its transport sends.

`DVVisibilityToggle` is the option, on the field and as a form-wide default:

```dart
DVText(password).input(
  label: 'PASSWORD',
  obscureText: true,
  visibilityToggle: .eye,                          // the default
)

DVText(key).input(
  label: 'UNLOCK KEY',
  obscureText: true,
  visibilityToggle: .none,                         // turned off
)

DVText(password).input(
  label: 'PASSWORD',
  obscureText: true,
  visibilityToggle: .custom((context, obscured, toggle) =>
      DVText(obscured ? 'Show' : 'Hide').semanticButton().onPressed(toggle)),
)
```

The custom builder is given whether the field is obscured and the way to
change that, so it cannot get the state wrong. Nothing draws on a field that
is not obscured: `.eye` is a promise about a password field, and a field
showing its text has nothing to reveal.

---

# Backend

Stability: `Contract` · Status: `Partial`

Backend code is ordinary Dart.

```dart
@DVBackendFunction()
Future<User> _getUser(String id) async => User.find(id);
```

Parameters are automatically validated by type, with automatic validation messages generated. The messages can be customized if needed. A parameter that is not there, or is not of its type, is a 422 with the parameter named: a missing `int`, `double`, `bool` or `DateTime` and a missing `String` are refused where they used to arrive as `0`, `false` and `""`, and `abc` for a number or `maybe` for a `bool` is refused rather than read as zero or false. A parameter the caller may leave out says so in Dart: `int? page` is null when it is not sent, and `int page = 1` is 1. A function lists further `rules:` for its inputs, and a parameter that is a data model is held to the model's own rules: see [Validation](#validation). Automatic request and response conversion.

Call it like

```dart
await getUser(id);
```

In frontend or backend code. Works the same.

No raw REST (but still available).

No controllers.

No routes.

No generated SDKs (but still available).

No manual openapi configs, they get auto-generated

Just typed functions.

## Returning a file

A function that returns a `DVExportResult` (or a `Future` of one) answers with
the file, not a JSON description of it:

```dart
@DVBackendFunction()
Future<DVExportResult> _articlesCsv() async =>
    Article.exportCsv(await Article.all(), fileName: 'articles.csv');
```

- The body is `bytes`, unchanged. A byte-order mark or binary data survives.
- `content-type` is the export's `contentType`.
- `content-disposition` is `attachment` with a quoted ASCII `filename` and a
  UTF-8 `filename*` (RFC 6266, RFC 8187). Control characters become `_`, so a
  name cannot end the header. The header is listed in
  `access-control-expose-headers` so a client on another origin can read it,
  and `x-content-type-options: nosniff` is set.
- `metadata` is not sent. It can name a tenant, and it stays on the server.

The generated client function takes no `fromJson` mapper and returns the
`DVExportResult` read back with `DVExportResult.fromHttpResponse`: the body,
the `content-type`, and the name from `content-disposition` (`filename*`
first, last path segment only), falling back to the route's last segment. A
response that is not 2xx throws `DVExportDownloadException` rather than
returning the error page as the file. The OpenAPI document describes the
response as `application/octet-stream` with a `Content-Disposition` header.

## Refusing a request

A function turns a request down with a reason by throwing `DVRefusal`:

```dart
@DVBackendFunction()
Future<String> _wallets(String address) async {
  if (address.startsWith('0x')) {
    throw const DVRefusal('That looks like an Ethereum address. Paste a TRON (TRC-20) one.');
  }
  return address;
}
```

- The route answers `DVRefusal.status` (422 by default; any 400 to 499, such
  as 409 for a conflict or 404 for something that is not there) with
  `content-type: application/json` and the body `{"error": message}`. A status
  outside 400 to 499 fails an assert while developing and answers 422.
- It runs the function's compensations, like any failure, and is not recorded
  as a server crash: the function decided, nothing broke.
- Anything else a function throws answers 500 with the body
  `Internal Server Error` and nothing from the exception, which can name a
  table, a path or a key. It is recorded with `DVServerCrashes`.

Every generated typed client function checks the answer before decoding it.
An answer that is not 2xx throws `DVBackendFunctionException` with
`statusCode` and `message` -- the server's `error` text when it sent one, as a
refusal always does -- and `isRefusal` for a 4xx. A failure is never returned
as the function's result: a `String` function used to return the error page's
text, and a `Map` function failed a runtime type check. `DVExportResult`
functions keep throwing `DVExportDownloadException`.

The other results that are not JSON keep their shapes: a `String` is sent as
`text/plain`, a `Stream<List<int>>` as raw bytes, and any other `Stream<T>` as
Server-Sent Events. A `Stream<DVExportResult>` is not a download yet.

Under the hood, `dartvel_shelf` runs the HTTP server in Rust, on Axum, Hyper
and Tokio, as a native library the Dart process loads. The Rust side owns the
connections, TLS, HTTP/2, body limits and timeouts, and hands each request to
the generated Dart router through an FFI callback. The generated backend then
parses the request, runs the middleware chain and calls the function.
Developers continue writing only Dart.

---


# Validation

Stability: `Draft` · Status: `Partial`

A data model declares the rules its values meet, a backend function declares
the rules its inputs meet, and both are the same rules, checked on the server
for every call whether or not the client checked first.

```dart
@DVModel()
class const _Member({
  required final String id,
  @DVModel.uniqueField()
  @DVModel.validate(
    label: 'email address',
    rules: [DVRule.required, DVRule.email, DVRule.max(120), DVRule.unique(Member)],
    messages: {'required': 'We need your email.'},
  )
  required final String email,
  @DVModel.validate(rules: [DVRule.between(18, 120)])
  final int age = 18,
});

@DVBackendFunction(rules: {
  'email': [DVRule.required, DVRule.email],
  'items.*.qty': [DVRule.min(1)],
})
Future<Order> _checkout(String email, List<Line> items, int page) async => ...;
```

## Rules

`DVRule` is the vocabulary. Built-in rules are constants and `const`
constructors, so an annotation can carry them:

| Kind | Rules |
|---|---|
| presence | `required`, `nullable`, `sometimes`, `bail`, `present`, `filled`, `prohibited`, `requiredIf`, `requiredUnless`, `requiredWith`, `requiredWithAll`, `requiredWithout`, `prohibitedIf`, `accepted`, `declined`, `given` (not null; an empty text passes) |
| types | `string`, `text` (text, or a number or bool read as text), `integer`, `numeric`, `boolean`, `flag` (a bool as the server reads one: also `yes`, `no`, `on`, `off`), `list`, `date`, `before`, `beforeOrEqual`, `after`, `afterOrEqual` |
| size | `min`, `max`, `between`, `size`, `digits`, `digitsBetween`, `multipleOf` (a number's size, a text's length, a list's count) |
| text | `email`, `url`, `uuid`, `ip`, `ipv4`, `ipv6`, `json`, `regex`, `notRegex`, `alpha`, `alphaNum`, `alphaDash`, `lowercase`, `uppercase`, `startsWith`, `endsWith` |
| sets and fields | `oneOf` (Laravel's `in`), `noneOf` (`not_in`), `distinct`, `confirmed`, `same`, `different` |
| the database | `unique(Model, {field, ignoreField})`, `exists(Model, {field})` |
| structure | `each([...])`, `nested({...})`, and wildcard paths (`items.*.sku`) |
| custom | a class extending `DVRule` and overriding `check` (may be async), `DVRule.custom((value, context) => message)`, `DVRule.when(condition, [...])`, and `DVRule.named('phone')` for a rule registered once with `DV.Validation.extend` |

Most rules skip an empty value (null, or text of only spaces), so an optional
field with a format rule can be left blank; the presence rules do not. A
numeric string is read as a number once the field also says `integer` or
`numeric`. `regex` has to match the whole text, as `@DVModel.validate(pattern:)`
does. `unique` and `exists` name a model, never a table: the generated model
registers how it is asked.

`email` is the one address check in the framework: the sign-up and
address-change endpoints and `dartvel.infra`'s ACME address ask the same
question (`dvIsEmailAddress`). It takes letters and digits in any script
(`élise@bücher.de`), needs a domain of at least two labels without leading,
trailing or doubled dots or hyphens, and refuses quoted local parts and
address literals; at most 64 before the `@` and 254 in all.

## Where the rules live

- **A model field:** `@DVModel.validate(rules:, label:, messages:)` beside the
  older `min`, `max`, `minLength`, `maxLength` and `pattern`, which mean what
  they meant. The generated `save()` checks the whole set before it writes and
  throws `DVModelRuleError` carrying every refused field. A model that
  declares only the older attributes keeps the `save()` it had.
- **A backend function:** `@DVBackendFunction(rules:, messages:, attributes:)`,
  by parameter name or a path into one. A key that names no parameter fails
  `dartvel build`. A parameter that is a data model is also held to that
  model's own rules, with nothing written twice. Every parameter is also held
  to its Dart type, with no rules written: `int` is `DVRule.integer`, `double`
  and `num` `DVRule.numeric`, `bool` `DVRule.flag` (`true`, `false`, `1`, `0`,
  `yes`, `no`, `on`, `off`), `DateTime` `DVRule.date`, `String` `DVRule.text`
  and `List<int>` (also `double`, `num`, `bool`, `DateTime`) a list each
  element of which is checked and named by its path (`ids.1`), so `?page=abc` is
  a 422 and no longer a page 0, and `?ids=1,x` names the element. A parameter
  that is neither nullable nor given a default has to be there: missing, null
  or (for a number, bool or date) blank is `required`, while an empty `String`
  is a value (`DVRule.given`) and a missing list is an empty one. A function
  that writes its own presence rule for a parameter (`required`, `nullable`,
  `sometimes`) is trusted, and the type's is not asked as well. The messages
  are the rules' own and are customised like any other (`'page.required'`).
  A nullable parameter that is left out arrives as `null`, and one with a
  default written as a literal arrives as that default.
- **Anything else:** `DV.Validation.validate(data, rules)` returns the error
  bag and the validated data; `check` throws instead.

## Errors

The bag is per field: `errors.has('email')`, `first`, `get`, `all`, `fields`,
`count`, with a list element or a nested key named by its path
(`items.1.sku`). A function that fails answers **422** with
`{"error": "<first message> (and N more errors)", "errors": {"field": ["message"]}}`,
so a client that knows nothing of validation still has a sentence. The
generated client function throws `DVValidationException`, a
`DVBackendFunctionException` that carries `errors`. `DVValidationFailed` is the
server's half and a `DVRefusal`, so a function may throw one itself.
`DVForm` shows each message under the input it is about, announces the
summary, and puts the focus on the first.

## Messages

`messages` override by `field.rule`, then `rule.type`, then `rule`;
`attributes` and `label` rename a field in a message. English is built in;
`DV.Validation.addMessages('fr', {...})` or an `I18n` catalogue with
`validation.<rule>` keys adds a language, and a route answers in the language
`Accept-Language` asks for among them.

## Built and not built

Built: everything above. Not built: Studio's and the data API's own checks
still cover only the five older attributes (a rule written with `rules:` is
checked on `save()` and on a request, not on a Studio write); the form values a
person is told about before they press Save (client-side, as they type); a
generated form for the no-script path showing the same messages (that section
is itself new work); builder forms (`DVForm.builder`) get the summary, not
per-field errors; build-time checks that a rule fits its field's type; rules
named in `DVPage`; and the 422 in the OpenAPI document.

---

# Streaming Functions

Stability: `Contract` · Status: `Partial`

Backend functions may return

```dart
Stream<T>
```

Example

```dart
@DVBackendFunction()
Stream<Message> _messages() => Message.stream();
```

The generated backend answers a streaming function with Server-Sent Events,
one `data:` event per value, each a JSON value, and the generated client reads that response
back into a `Stream<T>`. Server-Sent Events is the only streaming transport
built. A WebSocket transport and a polling fallback are designed and not
generated.

---

The wire format was designed as form-data for every call, with each field
packed as a binary flat buffer, so large bodies stream, the web can send them
and a typed value survives the trip. Part of that is built. The flat buffer
codec exists (`dvFlatEncode`, `dvFlatDecode`), and the generated backend
decodes a multipart field whose content type is the flat buffer type. The
generated client does not send one yet. It sends JSON for an ordinary call,
multipart form fields for a generated form, and urlencoded fields when the
caller asks for them, and the backend parses all three.

---

# Outbound HTTP

Stability: `Draft` · Status: `Partial`

Backend functions are how the world calls the application. This is how the
application calls the world — the payment gateway, the shipping API, the
partner's webhook endpoint — and it is the surface every third-party
integration in the specification is built on.

Without it each integration hand-rolls the same retry loop, and none of them
can be tested without a network. That is the actual cost: an integration you
cannot exercise offline is an integration whose failure path has never run.

## One client, the wire types it already has

```dart
final response = await DV.Http.get('https://api.example.com/v1/rates');
final created = await DV.Http.post(uri, json: <String, Object?>{'amount': 500});
```

`DV.Http` sends and receives the **same `Request`, `Response`, `Headers` and
`Body` types `package:dartvel_core/http.dart` already defines** for inbound
traffic. They are the WinterCG fetch types; a fetch type is the same type
whichever direction it travels, so there is no second `DVHttpResponse` to
learn and no conversion between an inbound body and an outbound one. A backend
function that proxies is one object handed along.

This is also why the name is `DV.Http` and not something that avoids the word:
the outbound client and the inbound wire types are deliberately the same
vocabulary, and calling one of them something else to keep them apart would
hide the fact that they are not apart.

## Hosts are declared, not concatenated

```yaml
dartvel:
  http:
    hosts:
      paystack:
        baseUrl: https://api.paystack.co
        auth: { bearer: PAYSTACK_SECRET_KEY }   # resolved through Secrets
        timeout: 10s
        retries: { attempts: 3, backoff: exponential, jitter: true }
        circuitBreaker: { failureRate: 0.5, window: 30s, cooldown: 60s }
        pool: { maxConcurrent: 8 }
```

```dart
final paystack = DV.Http.host('paystack');
final charge = await paystack.post('/transaction/initialize', json: body);
```

A declared host is the unit everything hangs off. Credentials resolve by name
through Secrets and are never interpolated into a URL or a header by
application code, which is how they end up in a log. Timeouts, retries,
breaker and pool are per host, because "the payment gateway is slow" and "the
geocoder is slow" call for different answers and a global setting gives them
the same one.

**Retries are idempotency-aware.** `GET`, `HEAD` and `PUT` retry by default;
`POST` does not, unless the call carries an idempotency key — retrying a
charge because a response was slow is how a customer gets billed twice. A
retried call sends the same key, so the server can collapse it.

The breaker is per host and reports rather than hides: an open breaker fails
fast with a typed error naming the host and the time it will retry, so the
caller's own degradation path runs instead of a queue of requests piling into
a service that is already down.

Every call propagates trace context automatically (Distributed Tracing), so an
outbound request is a span under the backend function that made it — which is
what turns "the checkout is slow" into "the gateway is slow".

## Testing is the point

```dart
DV.Test.fakeHttp(<String, DVHttpStub>{
  'paystack': DVHttpStub.json(<String, Object?>{'status': true}),
  'shipping': DVHttpStub.status(503),        // exercise the degradation path
  'geocoder': DVHttpStub.timeout(),
});
```

No network, no flake, and — the part that matters — the failure paths are as
easy to write as the happy one. An integration test that can only produce a
200 has tested the half that was never going to be the problem.

Fixtures can be recorded from a real call and replayed, so a stub stays honest
about the shape the service actually returns. Today fixtures are kept in
memory only: there is no file format for them and no command that captures
one. A test that reaches the network
without a fake fails rather than passing slowly: a suite whose result depends
on somebody else's uptime is not a suite.

## Where it runs

Backend by default. A client may call a third party directly — a mobile app
talking to a maps service — and the same API works there, with one rule
enforced at build time: a declared host whose `auth:` names a backend-scoped
secret cannot be used from client code. `dartvel routes` raises it as
`DV-HTTP-005` where it is introduced, before it can reach a bundle. The build
tells client code from backend code by directory (everything under `lib/`
outside the backend directory), and it reads only literal host names and URLs;
a URL assembled at runtime is caught by the runtime refusal instead.

Every provider adapter in this specification (mail, search, billing, storage,
AI, semantic search, webhooks, tax) is meant to be built on this client. So far
two things send through it: webhook deliveries, as undeclared destinations
pinned to the address their own check approved, and the breached-password
range check. The mail, search, billing, storage, AI and tax adapters still use
their own transports. Backend code writes `const DVHttp()`, because there is
no backend `DV` facade yet; *Application Entry* makes that facade a prerequisite
of `DV.run`, and this sentence goes when it is built. That is the
reason it is worth being a section rather than a utility: it is what makes
their behaviour under failure uniform, observable, and testable in one place
instead of eight.

## Diagnostics

| Code | Reason | Level |
|---|---|---|
| `DV-HTTP-001` | request to an undeclared host | build `error` |
| `DV-HTTP-002` | circuit breaker open; request failed fast | `warning` |
| `DV-HTTP-003` | non-idempotent request retried without an idempotency key | `warning` |
| `DV-HTTP-004` | a test reached the network with no fake configured | `error` |
| `DV-HTTP-005` | declared host used from client code with a backend-scoped secret | build `error` |

## Deliberately absent

- **A second HTTP surface.** `DV.Http` is the whole of it, and it uses the wire
  types that already exist rather than defining a parallel set.
- **A response cache.** Caching belongs to `DV.Cache` with its tags and
  invalidation; a second cache with its own expiry rules is how two answers to
  the same question start disagreeing.
- **Replacing `package:http` or `dio`.** An application may use either
  directly; they simply get none of the above.

---

# Scheduling

Stability: `Draft` · Status: `Partial`

Client schedules run through the generated `dartvelBackgroundEntry` (*Application Entry*), which boots only what a background task needs.

Backend

```dart
@DVBackendCron(...)
```

Client

```dart
@DVClientCron(...)
```

`dartvel inspect schedules` lists every `@DVBackendCron` and
`@DVClientCron` as the generated server and client register them (the same
reading, `BackendGenerator.cronSchedules`, not a second scan that could
disagree): the name, the expression, whether it runs on the server or in the
app, its catch-up setting, its file, and the next run on the clock the
scheduler ticks on. An expression that can never occur (`0 0 31 2 *`) says
`never` rather than a date. `--json` gives the same as a list with the next
run in ISO 8601.

## Whose midnight

A schedule written as `0 0 * * *` runs at midnight somewhere. For a
single-tenant application that is the server's midnight and nobody minds. For a
multi-tenant one it is wrong for almost everybody: a daily summary for a
customer in Lagos that arrives at their 01:00 is not a daily summary, and a
billing period that closes on the server's date closes on the wrong day for
half the world.

```dart
@DVBackendCron('0 0 * * *', timezone: DVCronTimezone.tenant)
```

`tenant` expands one schedule into one run per distinct tenant timezone, each
with its tenant already resolved, so the job body does not query for who it is
running for. `utc` is the default and stays the right answer for anything
whose meaning is not local — retention sweeps, index rebuilds, anything
comparing against a stored timestamp.

The timezone handling in this part, daylight saving included, is designed and
not built. `@DVBackendCron` and `@DVClientCron` take the cron
expression and `catchUp`, and no `timezone` argument or `DVCronTimezone`
exists yet. A backend occurrence is claimed by its instant in UTC.

Daylight saving is the part that has to be decided rather than left to a
library: a run at a local time that does not exist on the spring-forward date
runs once at the following hour, and one at a time that happens twice on the
autumn date runs once, on the first. Written down because "runs twice a year
on a Sunday in October" is a bug nobody reproduces.

Reports carry the same rule. A report grouped by day is grouped by the reader's
day, not the server's, since a dashboard whose Monday starts at 01:00 Monday is
a dashboard whose weekly totals never agree with anyone's.

## A client schedule is a request, not a guarantee

`@DVClientCron('*/5 * * * *')` reads like a promise, and on a phone it is
not one. iOS decides when a background refresh task runs and may decide never;
Android's WorkManager will not schedule periodic work more often than every
fifteen minutes and Doze defers it to a maintenance window; a browser throttles
timers in a background tab. Dartvel states what each target really does rather
than letting the annotation imply a clock it does not have.

**Lifetime.** A client schedule ticks while the application is showing a page
and stops with the last one, and coming back ticks once straight away — what
came due while the application was away is due now, not up to an interval from
now. Registering again replaces the previous registration rather than adding to
it, so a second router cannot double a schedule.

| Target | What "every 5 minutes" becomes |
|---|---|
| iOS | a `BGTaskScheduler` refresh request; the system chooses the moment and may skip it, each run is seconds long, and a user force-quit stops it until the app is opened again |
| Android | `WorkManager` periodic work, floor of 15 minutes, deferred to Doze maintenance windows and to whatever the OEM's battery policy adds |
| Web | while the tab is open; a background tab is throttled to roughly one wakeup a minute, and a closed tab runs nothing |
| macOS, Windows, Linux | while the application runs; App Nap and timer coalescing shift the wakeup, and nothing runs once it is closed |
| Embedded, TV, kiosk | while the application runs, which on a kiosk is usually always; a restart restarts the schedule |

Dartvel does not install a launch agent, a scheduled task, or a service to make
a closed desktop application tick. That is a system-level install with its own
consent and its own uninstall story, and a framework that did it quietly would
be leaving something behind on a machine after the application was gone.

**The capability is typed**, like every other platform difference:

```dart
final report = DV.Schedules.capability(Schedules.refreshDashboard);
report.granularity;      // the finest interval this target will honour
report.whenBackgrounded; // runs | deferred | suspended
report.whenTerminated;   // never | wakesOnSchedule
```

`dartvel doctor` reads the same report, so a schedule asking for something the
target will not do is a finding at build time rather than a bug report about a
feature that "sometimes does not run".

| Code | Reason | Level |
|---|---|---|
| `DV-CRON-001` | declared interval finer than the target's granularity; coalesced to it | `warning` (analyze) |
| `DV-CRON-002` | client schedule on a target that runs nothing in the background | `info` at boot |
| `DV-CRON-003` | a run was skipped because the previous one was still running | `debug` |
| `DV-CRON-004` | the platform refused to register background work (permission or battery policy) | `warning` |

Work that must happen on time happens on the server. `@DVBackendCron` runs on a
machine that is awake, and a schedule that matters to somebody else's data or
to a deadline belongs there; `@DVClientCron` is for refreshing what this device
is showing.

---

# Queues, Jobs, and Signals

Stability: `Contract` · Status: `Partial`

Dartvel has a durable background work layer inspired by Laravel queues and a
typed signal model inspired by Qt signals/slots, Dart streams, Riverpod, and
generated model sync delivery.

## Jobs

Jobs are ordinary typed Dart payloads. The generator discovers `@DVJob`
classes, generates readable dispatch helpers, and registers strongly typed
handlers. No job payload uses `dynamic`, `Object`, or untyped maps in public
APIs.

**A long job declares checkpoints, and a deploy resumes it.** A job that runs
for hours meets a deploy, a worker restart or a preemption eventually, and a job
system that restarts it from the beginning is a job system a team schedules
around rather than uses:

```dart
@DVJob.handler()
Future<void> _handleReindex(Reindex job, DVJobProgress progress) async {
  await for (final DVPage<Article> page in Article.pages(from: progress.cursor)) {
    await index(page);
    await progress.checkpoint(page.next);   // resumes here, not at the start
  }
}
```

This matters more to Dartvel than to most, not less: *Backend Release
Management* gates a release on work in flight, and a release gate that must wait
out an eight-hour job is a release gate nobody uses.

**A debounced job** collapses a burst into one run — the last dispatch within a
declared window wins — which is what an application otherwise hand-rolls with a
cache key and a timestamp, badly.

```dart
@DVJob(queue: 'mail', maxAttempts: 5, backoffSeconds: 60)
class _SendWelcomeEmail(String userId)

@DVJob.handler()
Future<void> _handleSendWelcomeEmail(SendWelcomeEmail job) async =>
    DV.Notifications.send(...);

await DV.Jobs.dispatch(SendWelcomeEmail(user.id));

// Or with the queue, priority, attempts and backoff the annotation declares,
// which plain DV.Jobs.dispatch cannot know:
await SendWelcomeEmail(userId: user.id).dispatch();
```

Job metadata is grouped under the job annotation: the handler is
`@DVJob.handler()`, not a standalone `@DVJobHandler`. That also leaves the
`DVJobHandler` typedef — the runtime handler function type — meaning what it
already means. Like private page and backend-function inputs, a private handler
takes either body and is lowered into the generated handler.

Queues support:
- named queues and generated queue constants
- priorities and delayed execution
- retries, exponential backoff, retry-until timestamps, and max attempts
- dead-letter queues with inspect, retry, discard, and replay commands
- worker scaling, concurrency limits, pause/resume, and graceful shutdown
- job uniqueness and idempotency keys
- scheduled jobs and cron-triggered jobs
- queued signal payloads
- typed progress events and cancellation tokens
- provider adapters for in-memory, database, Redis/Valkey, SQS, Pub/Sub,
  RabbitMQ, Kafka, and platform-native task schedulers where available

Built today: named queues with generated `DVJobQueues` constants, priorities,
max attempts, dead letters that the CLI lists, retries and flushes (and the
adapter can discard), a worker loop that stops cleanly, and the seven adapters
above other than platform-native schedulers. On the in-memory and the database
queues, which implement `DVScheduledQueueAdapter`:

- **delayed execution**: `dispatch(job, delay: Duration(minutes: 5))` or
  `runAt: DateTime(...)`, also on a generated `SendWelcomeEmail(...).dispatch(delay: ...)`;
- **an exponential backoff schedule**: the wait after the first failed attempt
  is the job's `backoff`, each further failure doubles it, up to an hour, and a
  zero backoff retries at once (the SQS and Pub/Sub adapters keep waiting out
  the backoff in the broker, as before);
- **retry-until timestamps**: `retryUntil:` dead-letters a failure past it, or
  one whose next attempt would start past it, whatever attempts are left;
- **uniqueness and idempotency keys**: `uniqueKey:` returns the job already
  waiting, running or waiting for a retry on that queue instead of queueing a
  second, and is released when the job completes or is dead-lettered. The
  database queue looks and then inserts, so two processes dispatching one key in
  the same instant can both get through: it is idempotent for a caller that
  retries, not a lock;
- **pause and resume**: `DVQueues().pause('mail')` holds a queue back in every
  process that shares its storage (the database queue keeps it in a table), and
  jobs can still be dispatched to it.

A dispatch that asks for any of the first four on another adapter throws
`UnsupportedError` and queues nothing, rather than run the job at once and
ignore it. Designed and not built: replay, concurrency limits, typed progress
events and cancellation tokens, checkpoints, debounced jobs, the same options on
the Redis, SQS, RabbitMQ, Pub/Sub and Kafka adapters, `pause` and `resume` as
CLI commands (the CLI's `failed`, `retry` and `flush` read only its own
process's queue), and the platform-native schedulers. Cron schedules are
Scheduling's `@DVBackendCron` and `@DVClientCron`, which call functions
rather than dispatch jobs.

CLI:

```bash
dartvel queue work
dartvel queue failed
dartvel queue retry <job-id>
dartvel queue flush --queue mail
```

Runtime guarantees:
- Jobs are persisted before `dispatch` returns unless the configured provider is
  explicitly in-memory/test.
- Failed jobs are never silently dropped.
- Retried jobs preserve the original payload and append attempt metadata.
- Job handlers run with observability trace context and tenant context.
- Unsupported providers fail validation during `dartvel build`.

## Signals

Signals are already part of Dartvel through `context.signal(...)`,
`signal(context, ...)`, reactive models, `DV.global`, and generated model
sync.
Dartvel should not introduce separate signal/event annotations for the common
case.

```dart
final counter = context.signal(0);
counter.value++;

final userSignal = user.signal(context);
final cart = context.global<Cart>();
```

Derived values come from operating on signals — there is no separate computed
construct:

```dart
final a = context.signal(1);
final b = context.signal(2);
final c = a + b;
```

`c` is a signal. Adding, subtracting, comparing or concatenating signals
produces a signal that tracks its sources and changes when they change, so a
derived value is simply a value and there is nothing extra to reach for.

Because the result is itself a signal, derivations compose:

```dart
final total = (price * quantity) + shipping;
final inStock = stock > 0;
final canShip = agreed & paid;
final fullName = firstName + ' ' + lastName;
```

An operand may be another signal or a plain value. Reactivity rides on the
sources: reading a source inside the derivation subscribes the element exactly
as it would in a build method, so a derived signal stays current without
subscription bookkeeping of its own.

---

For background work and cross-client delivery, signals are just typed job
payloads or model sync events:

```dart
await DV.Jobs.dispatch(
  UserCreated(user.id),
  queue: 'signals',
);
```

Signal guarantees:
- Signal values are exact typed Dart values.
- UI state uses `context.signal` / `signal(context, value)`.
- Model state uses generated reactive model signals.
- Background signal delivery uses `DV.Jobs`.
- Cross-client delivery uses generated model sync.
- Model lifecycle signals are generated for create, update, delete, restore
  and sync events (`DVModelChangeKind`). Attach and detach events are
  designed and not generated.
- Model sync applies auth, tenant filters, and policy checks before
  delivery.
- Signals can bridge to native platform events through generated FFI/ffigen or
  JNI/jnigen bindings only. No Flutter platform channels.

## Events and listeners

Signals are for state a screen reads. An **event** is for something that
happened, which other code wants to hear about without the code that caused it
knowing who. It is an ordinary Dart class (a class per event), a listener is a
function of that class, and `DV.Events` carries one to the other. There is no
event annotation and no standalone `DV.Signals`:

```dart
class const OrderPlaced(final String orderId) implements DVAfterCommitEvent;

DV.Events.listen<OrderPlaced>((OrderPlaced event) async {
  await reserveStock(event.orderId);
});

DV.Events.listen<OrderPlaced>(
  (OrderPlaced event) => DV.Notifications.mail.send(...),
  queue: 'mail',
  name: 'order-receipt',
  maxAttempts: 5,
);

await DV.Events.dispatch(OrderPlaced(order.id));
```

- **Typed.** A listener hears every event that is its type, so a listener for
  a base class or interface hears its subtypes and `listen<Object>` hears
  everything. `hasListeners<E>()` asks whether anything would.
- **Order.** Listeners run in descending `priority`, then in the order they
  were registered, each awaited. A listener that throws fails the dispatch.
  Returning `DV.Events.stop` keeps the later listeners from hearing the event.
- **Queued listeners are jobs, not a second queue.** With `queue:` dispatch
  enqueues one job per listener on `DV.Jobs`, with that queue's retries, backoff
  and dead letters, and the tenant of the dispatch. A queued listener needs a
  `name` that stays the same across releases (a durable queue stores which
  listener to run by name), is registered in every process that works the
  queue, and cannot stop propagation. The event is the job payload, so on a
  durable queue it must be a registered payload (a `@DVJob` class); the
  in-memory queue keeps the object. A durable queue given an event that is not
  a payload refuses at dispatch with a message saying so.
- **After commit.** An event dispatched with `afterCommit: true`, or one that
  implements `DVAfterCommitEvent`, is held while a `DV.transaction` (or the
  `DVContext` a backend function was handed, passed as `context:`) is open. It
  is delivered after the outermost transaction commits and dropped if it rolls
  back; with nothing open it is delivered at once. An ordinary event inside a
  transaction is delivered at once.
- **Groups.** A `DVEventSubscriber` registers several listeners in one
  `subscribe(events)`, and `DV.Events.subscribe(subscriber)` runs it.
  `listen` returns a subscription whose `cancel()` removes the listener.
- **Tests.** `DV.Test.fakeEvents()` records instead of delivering
  (`assertDispatched<E>(where:, times:)`, `assertNotDispatched<E>()`,
  `assertNothingDispatched()`, `dispatched`); `fakeEvents(callListeners: true)`
  records and still delivers; `DV.Test.resetEvents()` puts delivery back. An
  event held for a commit that never happens is not recorded.

Built: everything above, in `packages/dartvel_core/lib/src/events/events.dart`.
Not built: wildcard patterns over event *names* (events are types, so a
listener for `Object` or a base class is the wildcard), authentication events
(sign-in, failed sign-in, lockout), exception report and render hooks,
listener-level `afterCommit`, and discovering listeners from files (a listener
is registered by calling `listen`, normally in `@DVBoot`).

---

# Authorization

Stability: `Contract` · Status: `Partial`

Authentication identifies users. Authorization decides what they can do.

```dart
@DVPolicy(Post)
class PostPolicy {
  bool update(User user, Post post) => post.authorId == user.id;
}

await DV.Auth.authorize(user, DVPolicyAction.update, post);
final allowed = await DV.Auth.can(user, DVPolicyAction.delete, post);
```

Policy generation:
- `@DVPolicy(ModelType)` classes generate typed policy registries.
- Conventional policy methods include `viewAny`, `view`, `create`, `update`,
  `delete`, `restore`, `forceDelete`, `export`, and `impersonate`.
- Generated model components call policies automatically before rendering
  actions.
- Backend functions and model queries enforce policies even if UI guards are
  bypassed.
- Tenant scoping is part of policy evaluation, not a separate optional filter.

Policies apply to:
- pages
- backend functions
- model queries
- generated forms
- generated tables/lists
- storage objects
- model sync channels
- tenant boundaries

Usage:

```dart
@DVPage(policy: DVPolicies.viewAdmin)
Widget _adminPage(BuildContext context) => AdminDashboard();

@DVBackendFunction(policy: DVPolicies.refund)
Future<Refund> _refundOrder(Order order) async => Refund.create(order);
```

Generated UI can hide disabled actions, but backend enforcement is mandatory.
Unauthorized access returns typed errors with consistent HTTP status mapping and
structured observability events.

---

# Middleware

Stability: `Contract` · Status: `Partial`

Dartvel supports middleware for both pages and backend functions.

```dart
@DVPage(middleware: [DVMiddlewares.auth, DVMiddlewares.maintenance])
Widget _checkoutPage(BuildContext context) => Checkout.Page();

@DVBackendFunction(middleware: [DVMiddlewares.auth, DVMiddlewares.csrf, DVMiddlewares.rateLimit])
Future<Order> _createOrder(CreateOrderInput input) async => Order.create(input);
```

Middleware can be global, route/page scoped, layout scoped,
backend-function scoped, model scoped, or storage scoped. Middleware order is
deterministic and generated at build time.

Built-ins:
- auth and policy enforcement
- tenant resolution
- CORS and preflight handling
- CSRF validation
- rate limiting and throttling
- request logging and tracing context
- security headers and CSP
- body limits and upload limits
- compression
- locale detection
- idempotency keys
- cache tags and revalidation hints
- feature flags and experiments
- maintenance mode

Page middleware:
- runs before route activation
- can redirect, block, preload data, set SEO context, or defer route bundles
- supports generated loading/error states
- must not force eager imports of deferred `DVPage`s

Backend middleware:
- runs in the generated Dart backend, around the function call, after the Rust
  server has handed the request over
- receives typed request metadata and typed function metadata
- can short-circuit with typed responses
- must propagate trace IDs, tenant IDs, auth IDs, and idempotency IDs

Middleware must be typed and generated. Unsupported middleware configuration
fails validation during `dartvel build`.

## The rate limiter

Rate limiting is also a call, for what a route's middleware cannot reach: a
job, a form, an invite. `DV.RateLimiter` counts hits by a key the application
chooses over a sliding window:

```dart
final DVRateAttempt<void> sent = await DV.RateLimiter.attempt<void>(
  'invite:${user.id}', DVRateLimit.perHour(10), () => deliver(email));
if (!sent.allowed) throw DVRefusal('Try again later.', status: 429);

DV.RateLimiter.define('api', DVRateLimit.parse('60/minute'));   // named, shared
await DV.RateLimiter.availableIn('api:$key', DV.RateLimiter.named('api'));
```

`attempt`, `hit`, `attempts`, `tooManyAttempts`, `remaining`, `availableIn` and
`clear`. A refused attempt is not counted, so somebody who keeps asking is let
back in when the window slides rather than never; of simultaneous attempts in
one process exactly the limit gets through; a callback that throws still
counted. Hits are kept in the application's database where it has one, so the
count is the same in every process -- across processes an attempt landing
between another's check and its write can overshoot by the number of processes
racing, and a limit that must be exact belongs in a database transaction. The
sign-in limits use the same store. `@DVBackendFunction(rateLimit: '100/hour')`
is specified above and is not a parameter yet.

The `rateLimit` middleware key (`CommonMiddleware.rateLimit`) and the API keys'
rate plans (`DVApiKeys.rateLimit`) count in a `DVRateLimiter` too; there is
one limiter, not three. Each takes `limiter:` (hand it `DVRateLimiter.shared`
to count across every process; two middlewares with the same `name:` spend
one budget) and counts in its own limiter in memory otherwise. The middleware's
older `store:`, a cache that counts atomically such as Redis, is
`DVRateLimiter(counter: store)`: a fixed window, a counter per caller per
window, because a cache can add to a number atomically where it cannot keep a
list of times. Everything else is the sliding window above, in which a request
exactly one window old no longer counts. The memory store forgets a caller
once its window has passed, judged by that key's own window.

## Middleware an application writes

The built-in keys are a closed set. An application's own ("only an admin",
"stamp every response with the build") is defined once and named like a
built-in, with arguments:

```dart
// lib/backend/middleware/role.dart
@DVMiddleware.define('role')
Future<void> _role(DVMiddlewareCall call) async {
  if (call.data['role'] != call.argument(0)) {
    call.refuse(403, 'That needs the ${call.argument(0)} role.');
  }
  call.afterResponse((DVMiddlewareResponse response) {
    response.headers['x-checked-role'] = call.argument(0);
  });
}

// a backend function
@DVBackendFunction(
  middleware: [DVMiddlewares.auth, DVMiddlewares.use('role', args: ['admin'])],
)
Future<Order> _refund(String id) async => Order.refund(id);
```

- **One definition per file** under `lib/backend/middleware/`, on a private
  function taking one `DVMiddlewareCall`. The generated backend lowers it into
  a library of its own, registers it once, and calls
  `DVMiddlewareRegistry.verifyDefined` for every name a route uses before it
  serves, as it does for a policy: a route naming a middleware nobody defined
  fails `dartvel build`, and a stale generated file fails at start.
- **Request stage.** The call carries the request, the route's arguments
  (`call.arguments`, `call.argument(0)`) and a `data` map shared by every
  middleware on the route. `call.refuse(status, message)` stops the request
  before the function runs; throwing `DVRefusal` does the same. Any other
  exception is a 500, as it is in a function.
- **Response stage.** `call.afterResponse(hook)` runs `hook` after the function
  has answered, last registered first, with a `DVMiddlewareResponse` whose
  `status` and `headers` can change and whose body `replaceBody` can replace. A
  response nobody changed is sent as it was, so a stream is not buffered.
- **Arguments are string literals**, read at build time, so the order and the
  arguments of every route are fixed before anything runs.
- **Global, groups, aliases.** `pubspec.yaml` declares what the build expands:

  ```yaml
  dartvel:
    middleware:
      global: [requestLogging]           # first on every backend function
      groups:
        admin: [auth, "role:admin"]      # a group of one is an alias
        secure: ["@admin", securityHeaders]
  ```

  `DVMiddlewares.group('secure')` expands in place, in the group's order, and a
  group may name another. `DVMiddlewares.without(DVMiddlewares.requestLogging)`
  removes a key, a group's members or a middleware (`without(use('role'))`
  removes `role` whatever its arguments) wherever it came from. The order is
  the global list, then the route's own list as written, with a token that
  already appeared dropped, and it is the same on every build.
- **Pages** take groups and exclusions of the page keys (`auth`,
  `maintenance`). Application middleware on a page is refused at build time
  and the message says where to put it: it is server code and a page's
  middleware runs in the client's router.
- **Not built:** application middleware on a page, layout-scoped, model-scoped
  and storage-scoped middleware, and a middleware written as a class.
  `MiddlewareManager` had no caller anywhere; it is deprecated and the
  generated route is the one place a chain runs.

---


# Edge Security

Stability: `Draft` · Status: `Partial`

Middleware already carries rate limiting, CSRF, CORS, body limits and security
headers. They defend the requests an application meant to serve. This section
is about the surface it did not decide to expose: **APIs generates a public
GraphQL endpoint, a REST surface and an OpenAPI document from the models, and
all three are live from the first deploy.** A generated endpoint is not a
smaller attack surface than a hand-written one — it is a larger one, because
nobody chose each field, and because the schema tells an attacker what to ask
for.

Everything here is a typed diagnostic and a middleware, like the defences that
already exist. Dartvel is not a firewall vendor; what it has that a firewall
does not is the model graph, which is where the limits come from.

## Query cost is computed, not configured

A depth limit written as a number in a config file is a guess that ages badly:
it is too low for the one legitimate deep query and too high for the abusive
one. The generator knows the model graph, so it computes the cost of a query
against the shape of the schema it generated — list fields multiply by their
page size, a relation costs its target's cost, and a field that resolves
through a backend function costs what that function declares.

```yaml
dartvel:
  api:
    graphql:
      maxDepth: auto        # auto | <int> — auto is derived from the graph
      maxCost: auto
      introspection: development   # development | never | authenticated
```

A query over budget is **refused, not truncated**, with a typed error naming
the budget it exceeded and by how much (`DV-EDGE-001`). Returning a partial
result would be worse than refusing: a client cannot tell a trimmed answer from
a real one, and neither can a cache.

Introspection defaults to development only. It is the fastest way to learn a
schema, and the generated schema is the whole data model.

## Persisted queries, and why the application's own clients use them

An allow-list of known queries is the strongest defence there is — an endpoint
that only answers queries it has seen before cannot be asked a new expensive
one. It is also the defence teams never turn on, because by the time they want
it their clients send arbitrary documents and switching would break them.

So the generated clients send **persisted query hashes by default**, from the
first day, whether or not enforcement is on. The build extracts every query the
application can send, hashes it, and ships the manifest with the backend. That
makes the allow-list a switch rather than a migration:

```yaml
dartvel:
  api:
    graphql:
      persistedQueries: require   # off | prefer | require
```

`require` refuses an unknown document with `DV-EDGE-002`. A third-party
integration that needs ad-hoc queries gets a key whose scope permits them,
through the Platform API — which is the honest place for that decision,
because it is a decision about who, not about what.

## WAF rules are typed middleware over an adapter

Rules are declared and generated like every other middleware, so they are
reviewable in a diff and testable without a network:

```dart
const DVWafRule(
  name: 'block-admin-from-outside',
  paths: <String>['/admin/**'],
  methods: <String>['POST', 'PUT', 'DELETE'],
  from: DVWafSource.notIn(<String>['GB', 'IE']),
  action: DVWafAction.refuse,
);
```

Where a platform firewall exists — a CDN, a load balancer, a cloud WAF — an
adapter pushes the same rules to it, so they run before the request reaches the
application and cost nothing to refuse. Where one does not, the same rules run
as middleware. **The rule is written once and the adapter decides where it
executes**; an application that moves from a VPS to a CDN does not rewrite its
rules, and one that has no CDN is not undefended.

A rule that has matched nothing for ninety days, or that matches every request,
is reported by `dartvel analyze` the way a stale feature flag is
(`DV-EDGE-006`). A rule nobody can explain is a rule nobody dares delete.

## Bots and credentials

Bot protection is an adapter interface — Turnstile, hCaptcha, reCAPTCHA, a
private scorer — because captcha providers are a market with jurisdictional and
privacy trade-offs an application must be free to make, and because bundling
one would make Dartvel's sign-up form depend on somebody else's uptime. Three
providers come in the box -- Cloudflare Turnstile, hCaptcha and Google
reCAPTCHA (v2, or v3 with a score threshold) -- and none is on until
`dartvel.forms.challenge` names one, with its secret in an environment
variable (`DV-FORMS-002` refuses one written into `pubspec.yaml`). The forms
the framework draws have the challenge slot; which provider fills it is
configuration.

Every form also has spam protection that needs no provider and no setup
(`dartvel.forms`, on by default, `spamProtection: false` to opt a project out,
`DVFormSpamProtection(enabled: false)` for one form): a stamp of when the form
was drawn, signed with the application's signing keys and spent by the
submission it passes, refused when the form comes back faster than a person
could fill it (`minimumSeconds`, 2) or after `maximumAgeMinutes`; and a
honeypot in the server-rendered document that a person never sees, reaches
with Tab or hears from a screen reader and a password manager never fills.
A refusal says the same plain words whatever caught it, so a bot learns
nothing and a person who was quick is told to wait a moment and try again.
A used stamp is recorded where single-use links are spent (the database), so
it is used once across instances and restarts. The generated sign-up requires
proof of a browser; a backend function a public form submits to declares
`@DVBackendFunction(formProof: DVFormCheck.required)` and then refuses any
caller without it, so a script cannot skip the form; `DVFormCheck.off` leaves
an API call unchecked, and the default checks proof that is present.

Credential stuffing is defended in Authentication, where the credentials are:

- **Breached-password checks** on registration and password change, through a
  k-anonymity range query — the first five characters of the hash go to the
  service, the password and its full hash never leave the process. A match is
  refused with `DV-EDGE-004`, because a password known to be in a breach corpus
  is not a password.
- **Velocity limits** per account and per source, distinct from the global rate
  limit: a hundred failures spread across a hundred accounts from one source is
  the attack that a per-account limit cannot see, and a per-source limit alone
  punishes an office behind one address.
- Refusals are **the same shape and the same duration** whether the account
  exists or not. A faster "no such user" is an account-enumeration oracle.
- A locked sign-in **says it is a lock and how long it lasts**: the 429
  `too_many_attempts` carries `retryAfter` (seconds) and a `Retry-After`
  header, and `DVVelocityRefusal.message` reads "Too many tries. Wait 15
  minutes." The wait comes from the failures counted against the identifier
  that was submitted, so an address with no account is locked in the same
  words for the same time. The operator gets one `auth.locked` warning
  (`DV-EDGE-005`) when a lock begins, with the scope, the budget and the wait
  and never the address or the client address; `DVLockedOut` is still
  announced to listeners at every refused attempt.

## Scanning belongs in the gate, not in a report nobody reads

```bash
dartvel doctor --security
```

Dependency advisories, committed secrets, and licence obligations, as typed
findings in the same format as every other diagnostic, exiting non-zero in CI
(`DV-EDGE-007`). The point of putting it behind `doctor` rather than a separate
tool is that it is the command people already run, and a security check that
runs on a schedule nobody watches is a security check that runs never.

## Deliberately absent

- **A Dartvel WAF, bot scorer, or breach corpus.** Adapters over providers. The
  rules, the budgets and the diagnostics are Dartvel's; the intelligence is
  bought or borrowed, and stating that keeps the trust boundary honest.
- **Anomaly detection and "AI-powered" threat scoring.** A defence that cannot
  say why it refused a request cannot be reviewed, and an application owner who
  cannot explain a refusal to a customer will turn it off.
- **Truncating an over-budget query into a partial answer.** Refuse, and say
  what the budget was.

## Diagnostics

| Code | Reason | Level |
|---|---|---|
| `DV-EDGE-001` | a query exceeded the depth or cost budget and was refused | `warning` |
| `DV-EDGE-002` | a document not in the persisted-query manifest was refused | `warning` |
| `DV-EDGE-003` | a WAF rule matched and the request was refused | `info` |
| `DV-EDGE-004` | a credential was refused: the password appears in a breach corpus | `warning` |
| `DV-EDGE-005` | a velocity limit tripped for an account or a source | `warning` |
| `DV-EDGE-006` | a WAF rule matched everything, or nothing for ninety days | `warning` |
| `DV-EDGE-007` | a security scan found an advisory, a secret, or a licence problem | gate `error` |

---

# Authentication

Stability: `Contract` · Status: `Partial`

Like Firebase, WorkOS and Clerk.

```dart
DV.Auth.currentUser // Nullable, of type DVAuthUser?
```

```dart
DV.Auth.signInWithEmailAndPassword()

DV.Auth.signInWithProvider() // an OAuth 2 provider such as Google or GitHub

DV.Auth.signInWithRawOAuth()

DV.Auth.signInWithPasskey() // the passkey flow for the OS or browser

DV.Auth.signInWithBiometrics() // also signInWithFingerprint() and signInWithFaceRecognition()

DV.Auth.signInWithWeb3()

DV.Auth.signOut()

DV.Auth.signUp()
```

Every sign-in method except biometrics has a prebuilt page named after it,
with the first letter uppercase and `Page` added, such as `DV.Auth.SignInWithEmailAndPasswordPage()`
and `DV.Auth.SignInWithPasskeyPage()`. The account pages are generated as
routes: `/login`, `/sign-up`, `/verify-email` (where the link in a confirmation mail
lands, `DV.Auth.VerifyEmailPage()`), `/forgot-password` and `/reset-password`
(`DV.Auth.ForgotPasswordPage()` and `DV.Auth.ResetPasswordPage()`), and `/account/profile`, `/account/security`,
`/account/sessions` and `/account/delete`. `signInWithFingerprint()` and
`signInWithFaceRecognition()` call the same biometric flow as
`signInWithBiometrics()`, which the local provider answers through
`DV.Platform.biometrics`. That binding is not available on Android yet
(Platform).

**Which auth endpoints a server serves.** The pages and the API behind them
are configured apart, because an application with its own sign-in pages still
calls the endpoints:

```yaml
dartvel:
  auth: false          # no accounts: no account page and no /api/auth/* route
  # auth:
  #   signUp: false    # accounts exist, but nobody opens one through the API
  #   pages: false     # the application's own pages; every endpoint stays
```

- Nothing declared serves every page and every endpoint.
- `auth: false` is an application with no accounts. No account page is
  generated, every route under `<api>/auth/` answers 404, and the client does
  not ask for a session as it starts. Studio is unaffected: it signs its own
  people in on its own mount (`<studio>/api/auth/...`). `dartvel.telegram`
  with `auth: false` is refused, since Telegram sign-in is an account.
- `auth.signUp: false` keeps sign-in, sessions and the account endpoints and
  serves no `POST <api>/auth/sign-up` (404); the sign-up page is left out, and
  placing it at a path as well is refused naming both keys.
- `auth.pages: false` removes the pages only. It is not "no accounts": an
  application that has none says `auth: false`, or a public sign-up opens
  an account on it (it used to be the only switch, and it left every
  endpoint open).

`DVAuthAppearance` supplies the prebuilt pages' identity, generated from what
the application already declares, so the zero-config pages are the app's and
not Dartvel's: the name from `dartvel.pwa.shortName`, then `pwa.name`, then
`seo.siteName`, then the package name made readable; the icon from
`dartvel.pwa.icon` (a monogram of the name when there is none); the colour from
`dartvel.auth.brandPanelColor`, then `pwa.themeColor`, then the theme's
primary; the tagline from `dartvel.auth.tagline`; the description from
`dartvel.pwa.description`, then the pubspec `description` (scaffold
placeholders are ignored); a picture from `dartvel.auth.heroImage`. Dartvel
adds no copy of its own. The headings carry the name ("Sign in to Harvest",
"Create your Harvest account"). From 720 logical pixels the default frame is a
split hero (the brand fills one side, full height, in its colour); narrower,
the brand is a band above the form. Two hooks replace parts of it:
`brandPanelBuilder` (the brand side) and `frameBuilder` (the whole screen
around the framework's form). `dartvel.auth.landing` names a landing page:
a signed-out visitor at `/` behind a guard is sent there rather than to the
sign-in page; deeper links still go to sign in with `from`.
The Flutter forms use the app theme, next/done input actions, autofill,
pending indicators and announced errors; generated data-model forms await
their saves. Sign-up preserves the internal `from` destination. Interactive
server HTML forms and visual parity before Flutter loads remain unverified
and unimplemented in the existing semantics-fallback render contract.

Authentication is provider-backed. Applications configure a typed
`DVAuthProvider` implementation for their identity service; calling an auth
method without a configured provider fails with a clear configuration error.
`DVLocalAuthProvider` is available only as an explicit development/test
adapter and must not be mistaken for production authentication.

Providers

* Email
* Google
* Apple (designed: `DVOAuth2Config` has no Apple preset yet)
* GitHub
* Gitlab
* Bitbucket
* Microsoft
* Magic Links (`DVAuthTokens.issueMagicLink` / `redeemMagicLink`)
* OTP (`DVAuthTokens.issueOtp` / `redeemOtp`)
* LDAP
* SAML

Magic links and one-time codes are kept hashed in the application's database
wherever signed links keep their spent records there (`dv_auth_tokens`, beside
`dv_signed_route_uses`), so a code mailed by one instance is redeemed by
another, or by the same server after a restart, exactly once across all of
them, and wrong guesses count across instances. With no database each
`DVAuthTokens` keeps its own in memory. The generated server sweeps expired
rows with the spent links.

**E-mail verification at sign-up.** `dartvel.auth.emailVerification` says what
is asked of an address, and the answer is `optional` unless the project says
otherwise:

```yaml
dartvel:
  auth:
    emailVerification: optional   # off | optional | required
```

- `optional` mails the new address a signed, single-use link
  (`DV.FileStorage.signedRoute`, 24 hours) when mail and signing keys are
  configured, and tracks the account as unverified until it is followed.
  Nothing is blocked. `DVAuthUser.emailVerified` and the account answer carry
  the state, null where a provider cannot say (which is not false), and a
  backend function that wants a verified account says
  `await DV.Auth.requireVerifiedEmail();` (401 for nobody signed in, 403 for
  an unconfirmed account).
- `required` is that, and an unconfirmed account cannot sign in: sign-up
  answers 202 and issues no session, sign-in answers 403 `email_not_verified`
  after the password was right, and sign-up refuses before it creates anything
  where the mail cannot be sent, because an account nobody can confirm is a
  lock-out.
- `off` sends nothing, tracks nothing and serves no verification endpoint.
- The link opens `/verify-email`, which spends nothing: a mail scanner fetches
  every URL in a message, and a link it used up would be dead for the person.
  Only the page's button posts (`POST <api>/auth/verify-email`), and the post
  rotates the session when it carries that person's. A forged, edited,
  expired, spent, other-route's, deleted-account's or changed-address link is
  one answer. `POST <api>/auth/verify-email/resend` takes an address and
  answers 202 whether or not it has an account or is already verified, sends
  after answering so timing says nothing, and counts per address and per
  source.
- The link carries an opaque account id and a short fingerprint of the
  address, never the address. A changed address makes older links worthless,
  and the code that proves a changed address verifies it.
- Accounts that existed before verification was tracked read as unverified.
  Switching an existing application to `required` therefore asks every
  existing account to confirm once; the 403 on sign-in and the resend form on
  `/verify-email` are how.

**Password reset by an e-mailed link.** `dartvel.auth.passwordReset` is on
unless the project says `false`. The sign-in form's "Forgot your password?"
opens `/forgot-password`, which asks for an address and says the same thing
whatever it is; an account that has it is mailed a signed, single-use link
(one hour) to `/reset-password`.

- The page spends nothing when opened, for the reason the confirmation page
  does not, and its button posts the new password (`POST <api>/auth/password/reset`).
- A password the rules refuse -- too short, in a breach corpus -- is refused
  **before** the link is spent, so a typo is not a dead end; then the link is
  spent atomically (of any number of simultaneous posts one sets a password),
  then the password is set.
- Every session of the person ends, on every device, and none is issued: a
  reset that signed somebody in would hand a mailbox a way round a second
  factor, and signing in with the new password asks for one as always. The
  address is marked verified, since the link came from it.
- A link issued before the account's last password change is dead, by
  whatever route the password changed. Every way of being refused -- forged,
  edited, expired, spent, another route's link, an account that is gone, an
  address that changed -- is one answer.
- Asking is counted per address and per source, the same for an address that
  has no account, and the mail is sent after the answer, so neither the status,
  the body, the count nor the time says whether an address has an account.

**Authentication events.** Sign-up, sign-in, a lock-out, a password reset and a
confirmed address are announced through `DV.Events`, under the sealed
`DVAuthEvent`: `DVRegistered`, `DVLoggedIn`, `DVLoginFailed`, `DVLockedOut`,
`DVPasswordWasReset`, `DVEmailVerified`. A login is announced once a session
can act -- after the second factor where the account has one -- and a lock-out
at the attempt that is refused, before its password is tried, with when to come
back. An event carries ids, the address, the source and the time; it never
carries a password, a session token, a link or a code, and `DVLoginFailed`
never says whether an account has the address. A listener that throws is
logged by type and does not reach the person signing in.

Asking for a code that was sent: `DV.Auth.askForCode(context, ...)` (a modal)
and `DV.Auth.AskForCodePage(...)` take `sentBy`, a `DVNotificationChannel`
(`email` by default, or `sms`). On Android an e-mailed code field carries
Flutter 3.50's `AutofillHints.emailOTPCode`, so the mail app can offer the
code, and a texted one `oneTimeCode`; iOS and the web read only the first hint
and know only `oneTimeCode` (`autocomplete="one-time-code"`), so they keep it.
The account page's "Code from the e-mail" field is an e-mailed code.
The server-rendered document does not carry the hint yet: the build captures
fields from the semantics tree, which has no autofill hints, so a captured
`AskForCodePage` field goes out with no `autocomplete` (designed, not built).
`askForCode` also takes `barrierBuilder` (Flutter 3.50's
`RouteBarrierBuilder`) to draw the barrier behind the modal. What it draws is
only drawn: Dartvel keeps a clear barrier over it with the tap outside that
dismisses and the "Dismiss" label, so a barrier that replaces the default
outright still leaves the dialog dismissible and announced.

## Sign in with an external provider

`DVExternalSignIn` signs people in with an account another site keeps: any
OAuth 2.0 provider issuing authorization codes with PKCE `S256` (a partner's
WordPress, Google, GitHub). The application registers a `DVExternalProvider`
(id, button label, `DVOAuth2Config`, and how to read the user-info answer:
OpenID Connect standard claims by default) in a server `@DVBoot` step. The
generated server serves, whenever the application has accounts:

| Route | What it does |
|---|---|
| `GET /auth/external` | The providers, `[{id, label, start}]`, for a sign-in page. |
| `GET /auth/external/<id>/start?return=<path>` | 303 to the provider with state and PKCE; sets the state cookie. |
| `GET /auth/external/<id>/callback` | Exchanges the code, reads the person, signs in, 303 to the return path. |

The common providers are one line each, ready-made:
`DVExternalProvider.google(site: ...)`, and `.github`, `.gitlab` (with `host:`
for a self-managed one), `.bitbucket`, `.microsoft` (with `tenant:`),
`.linkedin`, `.slack` and `.x`. Each takes the application's public address,
registers `<site>/auth/external/<id>/callback` as its redirect, reads
`<ID>_CLIENT_ID` and `<ID>_CLIENT_SECRET` from `DVSecrets` unless they are
passed (a missing id is `DVSecretNotFoundException` at registration, not a
failed sign-in later), carries the endpoints its provider documents, and reads
that provider's own user answer: GitHub's numeric `id` and `login`,
Bitbucket's `uuid` and `display_name`, X's `data.id`. X wants a confidential
client's secret in a Basic header (`DVOAuth2ClientAuthentication.basic`), and
neither X nor Bitbucket gives an address, so a person new to the application
connects them from an account they already have. Facebook is not a preset: it
documents its token exchange as a GET, which this flow does not send.

They sit outside `apiBasePath` because the callback is a URL registered with
the provider and must not move with the API. The generated server keeps links
and pending starts in the application's database
(`dv_external_identities`, `dv_external_pending`) and counts starts in the
store the sign-in limits use.

Guards, each of which still ends in a signed-in browser when it is missing:

- **Login CSRF.** The state is random, carried in a `__Host-` (plain name on
  local http), `HttpOnly`, `SameSite=Lax` cookie for ten minutes, and in the
  redirect; both must match a pending row, which the callback deletes as it
  reads it. A callback without the cookie, from another browser, late, or
  replayed is refused before any code is exchanged.
- **The verifier stays on the server.** It is in the pending row, never in
  the cookie or the redirect.
- **Accounts are linked by subject, never by e-mail.** An address the provider
  never proved would hand its owner's account to whoever typed it there. An
  address a local account already has is refused (`email_in_use`); signed in,
  the same link connects the provider to the current account. A provider
  account linked to somebody else is refused (`linked_elsewhere`).
- **The session is the password sign-in's.** `DVAuthEndpoints.signInByRedirect`
  issues it with the same cookie rules, replaces a session the browser carried,
  announces `DVLoggedIn`, refuses a deleted account, and leaves an account with
  a second factor with a session that authenticates nothing until the factor
  is presented (redirected to the sign-in page with `second_factor=1`).
  `emailVerification: required` refuses an unconfirmed address as sign-in does.
- **Same-origin return only.** `return` must be a path beginning with one `/`.
- **Nothing echoed.** Errors are a 303 to the sign-in page (`/login`, or
  `DVExternalSignIn.useSignInPage`) with `external_error` = `cancelled`,
  `state_mismatch`, `provider_failed`, `provider_refused`, `email_in_use`, `provider_unavailable`,
  `linked_elsewhere`, `no_email`, `email_not_verified`, `account_deleted`,
  `not_configured` or `unavailable`; no token, code or provider message
  reaches the browser or a log line.
- **Starts are limited per source** (30 per 15 minutes by default), because
  each start writes a row.
- **No dead page.** A provider registered with an `availabilityUrl` is asked
  (GET, 3 s timeout, answer cached 10 minutes up and 1 minute down) before a
  start sends anybody to it; down, a hang or an error is
  `provider_unavailable`. `DVExternalSignIn.available(id)` and the list's
  `available` field let a sign-in page show a note in place of the button.

`DVExternalSignIn.onSignedIn` runs after every successful sign-in and before
the session is issued, with `accountCreated` and `newlyLinked`: the place to
make the application's own row and pick a role. Throwing
`DVExternalSignInRefusal('<code>')` refuses with that code.
`DVExternalSignIn.identitiesOf(userId)` and `unlink` serve an account page.

Not built: refresh tokens are not kept (the provider is asked who the person
is once, at sign-in), OpenID Connect ID tokens are not verified (user info is
read over the back channel instead), and the prebuilt sign-in page does not
draw the buttons yet; an application's own page links to
`DVExternalSignIn.startPath`.

---

# Sessions and Account Management

Stability: `Draft` · Status: `Partial`

Authentication says how somebody signs in. This says what exists afterwards:
the session that carries them, the second factor that protects it, and the
account page every application needs and nobody wants to write.

The gap is specific. Authentication lists passkeys, biometrics and OTP as
*sign-in methods*, which is a way in; it never says multi-factor is a *policy*
a route can require. And "session storage" appears in this specification
exactly once, as a SQLite detail — so the thing that carries every
authenticated request has a storage driver and no stated behaviour.

## Sessions

```dart
DV.Session.current;                  // DVSession? — this device's session
DV.Session.id;                       // opaque; rotated, never a user identifier
DV.Session.claims;                   // typed, server-issued; never client-written

await DV.Auth.sessions();            // List<DVSession> — every device, newest first
await DV.Auth.revoke(sessionId);     // one device
await DV.Auth.revokeOthers();        // everything except this one
```

A `DVSession` is a record of a device, not a cookie with a friendly name:

```dart
session.id;
session.createdAt; session.lastSeenAt;
session.device;        // model and OS, from the platform, never fingerprinted
session.location;      // coarse, from the request, and only if configured (not populated yet)
session.isCurrent;
session.mfaSatisfiedAt; // null until a second factor was presented
```

Signing out or revoking a device ends the session and keeps its record, so the
person can still be shown where they were signed in. Deleting the account does
not: when the account is removed (`POST /auth/account/delete`, or the sweep
that finishes a scheduled deletion), every session of it is erased from the
store, revoked or not, with the device, place and times each recorded
(`DVSessions.erase`, `DVSessionStore.deleteForUser` on every driver). During a
deletion's grace window the sessions are only revoked, because signing in
again cancels the deletion.

Drivers follow the pattern the rest of the platform uses — SQLite by default so
a new project needs no infrastructure, Redis or a database table when there is
more than one backend process, and the driver is configuration rather than
code. The memory, database and Redis drivers are built: `dartvel.sessions.driver`
names one (`memory`, `database` or `redis`, with `url: ${REDIS_URL}` read from
the environment and an optional `prefix`), the build refuses a block it cannot
honour (`DV-SESSION-005`, `006`), and a server whose store cannot be opened
does not start (`DV-SESSION-007`) rather than sign people out on sessions of
its own.
Server-rendered targets get a cookie whose attributes are not left to
the application: `HttpOnly`, `SameSite=Lax`, `Secure` outside development, and
a host-prefixed name (`__Host-`, or `__Secure-` for the session an application's
hosts share, below). These are not defaults to be overridden; a project that
wants `SameSite=None` is asking for a cross-site session, and that is a
deploy-time error naming the setting rather than a silently weaker cookie.
Today `DVSessionCookie` refuses it when the cookie is built; the deploy-time
gate is not written.

**One session across an application's hosts.** An application whose
`dartvel.hosts` serves several hosts is one application, and a person signed
in on one of them is signed in on all of them. A `__Host-` cookie cannot do
that — a browser locks it to the exact host — so when the declared hosts share
a registrable domain the cookie is `__Secure-dv_session` with
`Domain=<that domain>`, still `HttpOnly`, `Secure` and `SameSite=Lax`:

```yaml
dartvel:
  hosts:
    example.com: {}
    tools.example.com: { mount: /tools, siteUrl: https://tools.example.com }
    '*.tools.example.com': { mount: /tools/{label}, siteUrl: 'https://{label}.tools.example.com' }
  auth:
    # sessionScope: host          # a session per host instead
    # sessionDomain: example.com  # name the domain explicitly
```

- The domain is the hosts' registrable domain by the Public Suffix List (both
  sections), never "the last two labels". The default spans the hosts that
  share the primary host's registrable domain, when there are two or more of
  them or a wildcard; an application with one host keeps `__Host-` exactly.
- Only a host the application declares, under that domain, gets the shared
  cookie. A redirecting host and a host on another registrable domain keep a
  host-only cookie of their own.
- `sessionDomain` must be a parent of every declared host and not a public
  suffix; `sessionScope: host` with a `sessionDomain` is a contradiction. Each
  is refused by `dartvel routes` naming the setting and why, and the start of
  the generated backend checks the scope again (`DV-SESSION-003`).
- Where `dartvel.hosts` is declared, a state-changing request whose `Origin`
  is not the host it was made to, an https origin on one of the application's
  own hosts (any port), or an origin `dartvel.server.cors` names is refused
  with 403, on top of the CSRF token. An http origin is only ever the
  request's own host, on a deployment with no TLS or on this machine. A request with no `Origin` — a native client — is judged
  by its token and credentials, as before.
- Sign-out, revoking this device's session, account deletion and every refused
  session clear the shared cookie and any old `__Host-` cookie.
- Migration: on a spanned host the old `__Host-dv_session` is still read; the
  next response moves the same token to the shared cookie and clears the old
  one, so nobody is signed out by the upgrade. A sign-in on a spanned host
  clears the old cookie too. One edge remains: a `__Host-` cookie on a host
  the person has not visited since the upgrade is that host's own session
  until it is next visited or expires.
- Every host under the shared domain receives the cookie, including ones the
  application does not serve. Use `sessionScope: host` when anybody else runs
  a site under the same registrable domain.

**Who is signed in, from the first frame.** The generated runtime calls
`DV.Auth.restore()` as the app starts on every target: one `GET /auth/session`,
whose answer carries the session and the `user` it belongs to, so
`DV.Auth.currentUser` is the signed-in person after a reload in a browser as on
a device. `DV.Auth.user` is the same as a read-only signal
(`DV.Auth.user.watch(context)`), `DV.Auth.restored` is the answer to await and
`DV.Auth.restoring` says it is still on its way. A 401, or a server that cannot
be reached, leaves the app signed out without an error. The generated guards
wait for it, so a signed-in person reloading a guarded page is not sent to sign
in. A provider the application configured itself is not asked. It does not
depend on boot order: an application's `@DVBoot` runs before the session client
exists, and a `DV.Auth.restore()` called there is answered "nobody yet" without
that answer being kept, so the runtime's own call still asks the server. A
failure other than 401 is logged as a warning. The server-rendered HTML does
not yet reflect the signed-in state: until the answer arrives a page reads
`DV.Auth.restoring` to show neither state.

**Rotation is not optional.** The session identifier is reissued on sign-in, on
privilege change, and on second-factor completion. Fixation is the attack that
a stable identifier across a privilege boundary hands over for free, and it is
prevented here rather than documented as a risk.

Revocation is immediate rather than eventual. A revoked session fails its next
request, and on a device holding an offline-first cache it also clears the
models that session's policies gated — a signed-out device that still renders
the last screen is a data leak with a plausible explanation. The server half is
built, and signing out on the device empties every offline data model's copy
and queue. A revocation made elsewhere does not yet reach the device's copy.

## Values, flash data and old input

`DV.Session.current` is who is signed in. A request also has a session of
values, which is where the post-then-redirect flow leaves a message for the next
request. It follows a browser whether or not anyone is signed in, and it is not
a credential: it opens nothing but its own values.

```dart
await DV.Session.put('cart', {'items': 2});
final Map<String, Object?>? cart = await DV.Session.get('cart');

await DV.Session.flash('status', 'Profile saved.');   // the next request only

// A refused form post, before redirecting back:
await DV.Session.flashInput(input);                   // never a password
// The page it goes back to:
final String? typed = await DV.Session.old('email');
final DVErrorBag errors = await DV.Session.errors();
```

`get`, `put`, `has`, `all`, `pull`, `forget`, `flush`, `regenerate`, `flash`,
`flashNow`, `reflash`, `keep`, `flashInput`, `old`, `hasOld`, `errors`. A value
is JSON. Flash data lives for the request after the one that set it, whether or
not that request read it. Everything throws a `StateError` outside a request.

The values are kept in `DV.Cache` (a store the application can replace with
`DVSessionDataStore.current`), under an id the browser holds in `dv_data`
(`__Host-dv_data`, `Secure`, over https): `HttpOnly`, `SameSite=Lax`, 256 random
bits, issued only when something is stored. An id nobody stored is not adopted,
so a browser handed a chosen id cannot fill a session someone else will read;
`regenerate()` moves a session to a new id and retires the old one. Data lasts
`DVSessionData.lifetime` (two hours) after the last write. A generated route
that refuses a form-encoded post for validation flashes the post's input (minus
`DVSessionData.dontFlash`) and its errors on its own.

Built: all of the above, on the server. Not built: the same members on
`DV.Session` in the Flutter layer (a flash across in-app navigation), a
`DVForm` or server-rendered form that draws itself from `old()` and `errors()`
(the no-script form is itself unbuilt), a session id that follows a sign-in
without the application calling `regenerate()`, and clearing the session on
sign-out.

## Multi-factor as a policy

The second factor is declared where the risk is, not at sign-in:

```dart
@DVPage(path: '/billing', mfa: DVMfa.required)
Widget _billingPage(BuildContext context) => Billing.Page();

@DVBackendFunction(mfa: DVMfa.recent(Duration(minutes: 15)))
Future<void> _transferFunds(String to, int cents) async => Ledger.transfer(to, cents);
```

- `DVMfa.required` needs a second factor at some point in this session.
- `DVMfa.recent(...)` needs one within a window — step-up authentication, which
  is what a payout or a permission change actually wants. The session records
  `mfaSatisfiedAt`; the middleware compares it and challenges when it is stale.
- An unsatisfied requirement is not an error page. It suspends the call,
  presents the generated challenge, and resumes — the same shape a page
  middleware redirect already has, so application code does not handle it.

Enrollment is generated: TOTP with a QR code, passkeys through the method
Authentication already has, and recovery codes. TOTP and recovery codes are
built. Passkeys as a second factor are not. **Recovery codes are stored
only as salted hashes** — shown exactly once, used once, and excluded from
logs, traces, AI context and export by construction. They live in a store the
framework owns rather than on an application model, so they carry the
guarantees `@DVModel.sensitiveField()` gives a field without being one. A
recovery code in a support ticket is how accounts get taken over.

MFA policy is per-tenant configurable where Organizations exist: an
organization may require a second factor of its members, which is the form the
requirement actually takes in a business. Per-tenant policy is not built; it
waits on Organizations.

## Account management

The account page is a set of generated components, replaceable individually:

```dart
DV.Auth.ProfilePage();       // name, email with re-verification, avatar
DV.Auth.SecurityPage();      // password, MFA enrollment, recovery codes
DV.Auth.SessionsPage();      // every device, with revoke
DV.Auth.DeletePage();        // account deletion
```

They follow the existing `DV.Auth.<Name>Page()` convention, so they navigate
and are overridden like the sign-in pages already are.

Deletion is the one that matters and the one usually done wrong. It does not
delete a row. It invokes the erasure Data Compliance and Lifecycle defines —
the same cascade across models, relations, storage and search indexes, with the
same signed receipt — after a confirmation step and a grace period the project
configures. An account deletion that leaves the person's data in a search index
is not a deletion, and the only reason to build it twice would be to get it
wrong in a second place.

Email changes re-verify before they take effect, because an unverified change
is an account takeover with a password reset attached.

## Diagnostics

| Code | Reason | Level |
|---|---|---|
| `DV-SESSION-001` | multi-factor required by policy and not yet satisfied | `info` |
| `DV-SESSION-002` | session revoked elsewhere; this device was signed out | `info` |
| `DV-SESSION-003` | cookie configuration weaker than the deployment allows | gate `error` |
| `DV-SESSION-004` | recovery codes generated but never downloaded | `warning` |
| `DV-SESSION-005` | a `dartvel.sessions` block names a driver or key Dartvel does not have, or a Redis driver with no usable url | `error` |
| `DV-SESSION-006` | `dartvel.sessions.url` has a password written into pubspec.yaml rather than read from an environment variable | `error` |
| `DV-SESSION-007` | the session store could not be opened at startup: its url variable is unset or unusable, the server cannot be reached, or a database driver has no database | `error` |

## Deliberately absent

- **A second identity namespace.** Sessions live under `DV.Session` and
  `DV.Auth`; there is no `DV.Identity` and no `DV.Users`.
- **Device fingerprinting.** `session.device` is what the platform reports, not
  a derived identifier that follows somebody across sign-outs.
- **Being an identity provider.** Making the application one is Platform API's
  job; this section is about the application's own sessions.

---

# Theme

Stability: `Draft` · Status: `Partial`

Three lines about light, dark and system is a theme setting, not a theme. What
an application actually needs is a vocabulary its styling can refer to — colour,
type, spacing, radius, elevation and motion — bundled fonts that resolve per
platform, and somewhere for a tenant's branding to live that is not a rebuild.

Styling has `DVModifier` and no vocabulary for it to name, which is why every
padding in an application ends up a number, and why the number is different on
the fourth screen.

## Modes, which is what ships today

```dart
DV.Theme.mode;                    // ThemeMode: light | dark | system
DV.Theme.setMode(ThemeMode.dark);
DV.Theme.watch(context);          // the mode, rebuilding this widget on a change
```

`setMode` redraws the running application on the next frame: `DV.run` gives
the root the chosen mode as the platform brightness, so a `MaterialApp` on
`themeMode: .system` (the generated root, or an `@DVAppRoot` passing
`parts.themeMode`) changes theme without being rebuilt, and the route and
page state stay. The choice lasts for the run; an application that keeps it
across launches saves it and calls `setMode` from a `@DVBoot` function. The
server-rendered first frame follows the device's scheme.

Light is the fallback where the platform reports no system preference — an
embedded panel, a kiosk — and system is the default everywhere else. This much
is built.

## Project colours, which also ship

```yaml
dartvel:
  theme:
    light: { background: "#F6F8FE", surface: "#FFFFFF", sunken: "#EAF0FC", text: "#13235B", primary: "#2B4FBF" }
    dark:  { background: "#0D173D", surface: "#14214F", text: "#F2F5FF" }
```

The generated root paints `dartvelDefaultTheme` in these colours through
`dvProjectTheme(base, DVThemeColors(...))`, light, dark and the high-contrast
pair built from them. Every surface the framework draws for the project reads
them: pages, a link's preview card, menus, tooltips, Studio. The names are
`background`, `surface`, `sunken`, `text`, `muted`, `outline`, `primary` and
`onPrimary`; each is optional and a missing one keeps the default. A misspelt
name or a value that is not `#RRGGBB` stops the build (`DV-THEME-001`), since a
dropped colour silently leaves that surface in someone else's look. An app with
its own `@DVAppRoot` owns its theme and can start from `dvProjectTheme`.

Overlays carry the theme of the widget that opened them. A link's preview card
lives in the root overlay, above every theme set below the `MaterialApp` (a
module's, a page's), so it captures the link's themes and is drawn in them; a
card about another site shows that site's title and picture, never its
colours. Everything below is designed.

## Tokens

Stability: `Draft`

```dart
DVColor.surface; DVColor.onSurface; DVColor.accent; DVColor.danger;
DVText.body; DVText.heading1; DVText.caption;      // type roles, not sizes
DVSpace.xs; DVSpace.sm; DVSpace.md; DVSpace.lg;
DVRadius.sm; DVElevation.raised; DVMotion.standard;

DVBox.list([...]).padding(DVSpace.md).background(DVColor.surface)
```

Modifiers take tokens, and still take raw values — a one-off inset is a real
thing and a framework that forbids it produces a token named `space13`. What
raw values lose is the second half of every token's job: a token has a value
per mode, so `DVColor.surface` is already correct in dark and high contrast,
and `#FFFFFF` is correct in exactly one of them.

Each token resolves per mode — light, dark, high contrast — and the set is
declared in configuration, so it is one file rather than a constants class
somebody has to be told about:

```yaml
dartvel:
  theme:
    tokens:
      color:
        surface:   { light: '#FFFFFF', dark: '#101114', highContrast: '#000000' }
        accent:    { light: '#2C6BED', dark: '#5C8DFF' }
      space: { xs: 4, sm: 8, md: 16, lg: 24 }
    fonts:
      body:    { family: Inter, fallback: [system-ui, sans-serif], variable: true }
      mono:    { family: JetBrains Mono, fallback: [monospace] }
    dynamicColor: platform        # platform | off — Material You where offered
```

A missing token is a build error naming the token and the mode it is missing
in, not a transparent pixel at runtime.

**Fonts are bundled per target with a fallback chain**, and the chain is not
decoration: Flutter web cannot resolve the generic `monospace` family, so a
developer-facing site that names it renders every code sample in proportional
text. Declaring the family and its fallbacks is what makes that a build-time
concern instead of a bug report with a screenshot.

## Per-tenant branding

Notifications promises tenant branding and nothing defines it. A tenant's
tokens are a model — which settles every question at once. Studio edits them
because Studio edits models; they are versioned, they take Content Workflow's
review before publication, they reach devices as an OTA bundle, and they roll
back the way any bundle does.

A tenant overrides tokens, never structure. Overriding a colour is branding;
overriding a layout is a fork of the application with a customer's name on it,
and the first support request proves it.

## Icons and splash

One master asset per application generates the per-target set — every icon
density, adaptive icons, and the native splash for each platform. Hand-
maintained icon sets drift silently: nobody looks at the 48px Android icon
until it is the wrong one in a store listing.

The splash this generates is the one the launch screen shows before the first
frame, so an application does not open on white.

## Design-token import

Figma variables import into these tokens, and the import is checked rather than
one-way: `dartvel theme check` reports drift between the design file and the
committed tokens, in both directions. A design system that has diverged from
the application is the normal state of affairs, and the useful thing a tool can
do is say so on a schedule rather than silently overwrite one side.
The import and `dartvel theme check` are designed and not built.

## Diagnostics

| Code | Reason | Level |
|---|---|---|
| `DV-THEME-001` | token has no value for a configured mode | build `error` |
| `DV-THEME-002` | declared font family not bundled for this target | build `error` |
| `DV-THEME-003` | tenant override targets structure rather than tokens | `error` |
| `DV-THEME-004` | design tokens have drifted from the imported source | `warning` |

## Deliberately absent

- **A component library with opinions.** Tokens are a vocabulary; `DVBox` and
  `DVText` remain the primitives and the generated components remain
  restyleable.
- **A second styling namespace.** Tokens are values that modifiers take, not a
  parallel styling API beside `DVModifier`.
- **Per-window theme.** Multi-Window states the rule and this does not lift it.

---

# Platform

Stability: `Contract` · Status: `Partial`

`DV.Platform.entry` (the `DVEntry` this process was started as), `DV.Platform.args` (the arguments passed to `DV.run`) and `DV.Platform.launchedAtLogin` are set by *Application Entry*.

```dart
DV.Platform.*
```

Provides:
- Platform detection (DV.Platform.currentPlatform (enum))
- Screen size (DV.Platform.screen.size)
- Safe areas (DV.Platform.screen.safeAreaBounds)
- Breakpoints (DV.Platform.screen.breakPoints)
- Orientation (DV.Platform.deviceOrientation)
- Window (DV.Platform.window) - Window bounds, properties and functionalities for the app/site. Web uses browser APIs; native platforms use generated FFI/JNI bindings where supported.
- Device type (DV.Platform.type, a string: `phone`, `tablet`, `foldable`, `desktop`, `tv`, `watch` or `web`. Laptop, embedded display and watch-shape kinds are designed)
- Screen shape (DV.Platform.screen.shape, `DVScreenShape`: square, verticalRectangle, horizontalRectangle, round, custom)
- Display scaling (DV.Platform.screen.screenClass, .uiScale, .scaling): `DV.run` draws the whole app at a size that suits the screen, with nothing added. Phones, tablets and desktops (1440p and ultrawide monitors included) stay at 1 and the widget tree is untouched. A television (from the platform build or a TV browser's user agent) and a 4K panel at 1x are laid out as a 1280 x 720 screen drawn larger, so text reads from across a room; a watch is laid out 320 wide and drawn smaller, so phone-sized content fits. Taps, focus and semantics follow the transform. `DVScreenClass` is watch, phone, tablet, desktop, tv or billboard. Turn it off or fix it with `dartvel: display: scaling: off | 1.5` in pubspec.yaml or `DV.Platform.screen.scaling = const DVDisplayScaling.off()` in code; `dartvel: display: screen: billboard` declares signage that is not 4K, such as a 5760 x 1080 strip, which is then scaled by its height. A value the app would not understand fails the build.
- Full-screen and kiosk display control:
  - `DV.Platform.display.enterFullscreen()` // Where the platform supports it.
  - `DV.Platform.display.exitFullscreen()`
  - `DV.Platform.display.enableKiosk()` // enters fullscreen and enables kiosk-specific controls and configurable exit protection
  - `DV.Platform.display.disableKiosk()`
  - `DV.Platform.display.isFullscreen`
  - `DV.Platform.display.isKiosk` // .isFullscreen() will still return true so .isKiosk() checks if we're specifically in kiosk mode
  - Native implementations must be generated through FFI/ffigen or JNI/jnigen
    bindings named `display.enterFullscreen`, `display.exitFullscreen`,
    `display.enableKiosk`, and `display.disableKiosk`. Dartvel must not use
    Flutter platform channels for these APIs.
  - These four remain valid as sugar over `DV.Platform.display.kiosk`. The
    policy they obey — the two scopes, session reset, exit protection and what
    each target actually enforces — is specified in
    [Kiosk Mode](#kiosk-mode); a runtime call never changes policy, only
    state.

- Screen, battery and the phone's own apps. State is a signal a page reads; an action is one call that answers true when it happened and false where the platform cannot, never an exception in a tap handler. None needs an Android permission.
  - `DV.Platform.screen.keepAwake([on = true])`, `.keptAwake`: the screen stays on while the app is in front (`FLAG_KEEP_SCREEN_ON`, `isIdleTimerDisabled`, the Screen Wake Lock API, the freedesktop screensaver's `Inhibit`, `SetThreadExecutionState`, an IOKit assertion).
  - `DV.Platform.screen.orientation`: `value`, `changes`, `watch(context)` (portrait or landscape, from the app's own view), `lock(DVOrientationLock.portrait | .landscape | .any)`, `unlock()`, `locked`. Portrait and landscape follow the sensor either way up. A browser locks only in full screen or as an installed app.
  - `DV.Platform.screen.brightness()` (0 to 1, null where unknown) and `setBrightness(level)`, null giving it back to the system. On Android it is this app's window, never the phone's setting.
  - `DV.Platform.battery`: `level` (0 to 1, null where nothing reports, which is not empty), `state` (`DVBatteryState.unknown`, `charging`, `discharging`, `notCharging`, `full`), `isLow`, `changes`, `watch(context)`, `read()`. Read every 30 seconds while something watches it and never otherwise.
  - `DV.Platform.review.request()`: the App Store's rating sheet on iOS; on Android the app's Play listing (Google's in-app sheet needs the Play Core library and is designed, not built).
  - `DV.Platform.calendar.add(DVCalendarEvent(title:, start:, end:, allDay:, location:, notes:))`: the calendar's own new-event screen, filled in; the person saves it. Android `ACTION_INSERT`, iOS `EKEventEditViewController` (NSCalendarsUsageDescription added for code that calls it, needed before iOS 17), an `.ics` file on the web and desktops.
  - `DV.Platform.compose.mail(to:, cc:, bcc:, subject:, body:)` and `.sms(to:, body:)`: the person's own mail or messaging app with the message filled in (`mailto:`/`sms:`). Mail the application sends itself is `DV.Notifications.mail`.
  - `DV.Platform.secureStorage.set(name, value)`, `.get(name)`, `.delete(name)`: small secrets sealed (AES-GCM) under the app key the platform keyring holds, the name kept as a keyed hash. Where no keyring answers, `set` throws `DVAppKeyStoreUnavailable` rather than keep the value in plain text.
  - Bindings `screen.keepAwake`, `screen.lockOrientation`, `screen.brightness`, `screen.setBrightness`, `battery.read`, `review.request`, `calendar.add`; compose goes through `links.open`.
  - Background work is `@DVClientCron` (*Scheduling*). Running it while the app is closed (WorkManager, `BGTaskScheduler`) is designed and not built.

Native APIs, including:
- Android (DV.Platform.isAndroid)
- iOS (DV.Platform.isIOS)
- Windows (DV.Platform.isWindows)
- Linux (DV.Platform.isLinux)
- SONY E-Linux (DV.Platform.isSonyELinux)
- macOS (DV.Platform.isMacOS)
- Web (DV.Platform.isWeb)
- Fuchsia (DV.Platform.isFuchsia)
- Tizen (DV.Platform.isTizen)
- webOS (DV.Platform.isWebOS)
- Amazon (DV.Platform.isAmazon)
- TVs (DV.Platform.isTV, DV.Platform.isAndroidTV, DV.Platform.isAppleTV)
- Watches (DV.Platform.isWatch)
- Foldables (DV.Platform.isFoldable, DV.Platform.isDualFold, DV.Platform.isTriFold)
  - `context.screen.folds` lists each fold or hinge as a `DVFold` (bounds in window coordinates, `isVertical`, `occludes`, `state`), read from the display features Flutter reports, and rebuilds the widget when the device folds. `context.screen.isSpanned` and `context.screen.posture` (`flat`, `book`, `tabletop`) are read from the first fold. `DVBox.twoPane` lays one pane each side of it and never in a hinge that covers pixels.
  - Android foldables report their folds through Flutter today. Apple's iPhone Duo (iOS 27.1) exposes its fold as `UIView.reservedRegions(kind: .division)` and its hinge through `onHingeChange`; Dartvel binds those through FFI, never a platform channel, into the same display features, so an app written against `context.screen.folds` needs no change for it.
- Native APIs, Expo-style. (DV.Platform.*)
- Camera (`DV.Platform.camera` - deprecated alias `DV.Platform.camera`)
- Media and Files (`DV.Platform.fileStorage`): `DV.FileStorage` bound to the local adapter on the device's own disk, whatever the app's default adapter is, with the same calls (`put`, `get`, `delete`, `exists`, `list`).
  - App files live where each platform gives an app its own directory, with no permission: Android `<filesDir>/dartvel-files`; iOS `Documents`; macOS `~/Library/Application Support/<app>`; Windows `%LOCALAPPDATA%\<app>\Files`; Linux and embedded Linux `$XDG_DATA_HOME/<app>`; web the origin private file system. `.cache` is the same calls in the cache directory.
  - `pick(type:, multiple:)` opens the platform's file picker (choosing is the grant); `pickDirectory()` answers a folder as a storage with the same calls (desktop dialogs; Chromium `showDirectoryPicker`, read and write; a read-only folder input in other browsers).
  - Wider access is declared once under `dartvel.fileStorage` (`access: [photos, media, documents, allFiles]`, `reason`, `shareAppFiles`), or as `DVFileStorageConfig` in a Dart config, which serialises to the same map. The build writes it per platform: AndroidManifest permissions per API level, iOS/macOS Info.plist usage descriptions and file-sharing keys, macOS sandbox entitlements, all in marked blocks; Windows, Linux and the web need nothing. `requestAccess(kind)` asks at run time through the permissions binding and throws `DVFileAccessDenied` on a refusal.
  - `DV.Platform.files` is deprecated in favour of it and removed in the next release.
- Location (`DV.Platform.location`, deprecated alias `DV.Platform.location`, and `DV.Location` proxy)
- Bluetooth (`DV.Platform.bluetooth`, deprecated alias `DV.Platform.bluetooth`, and `DV.Bluetooth` proxy)
- NFC (`DV.Platform.nfc`, deprecated alias `DV.Platform.nfc`, and `DV.NFC` proxy)
- Clipboard (`DV.Platform.clipboard`, deprecated alias `DV.Platform.clipboard`, and `DV.Clipboard` proxy)
- Share (`DV.Platform.share`, deprecated alias `DV.Platform.share`, or `DV.Share` proxy)
- Installed apps (`DV.Platform.apps`, Android): `list({icons})` answers every app with a launcher activity as `DVInstalledApp` (`packageName`, `label`, `icon` as PNG bytes), sorted by name; `open`, `openSettings` and `uninstall` start the app, its system info page and the system's own uninstall confirmation. `icon(package)` draws one app's icon, so a launcher lists names with `list(icons: false)` at once and fills icons in after the first frame instead of drawing every icon before anything shows. `isDefaultLauncher()` says whether this app answers MAIN/HOME, and `requestDefaultLauncher()` asks the person to make it the home app: Android has no permission for that, so it opens the Home app settings (every phone has them; some vendors refuse the role question without showing anything), falling back to the role question, and the person decides. `homePresses` is a stream with one event each time the person presses Home and lands on this app as the home app (already in front, where a launcher closes its drawer and returns to its first page, or brought back from another app): Android hands that press over only as a new intent, so the MainActivity `dartvel.android.launcher: true` writes stamps the Home intent and the binding reads the stamp when the app resumes; elsewhere it is empty. `recentsPresses` has one event each time Recents is pressed while the home app is in front and the system shows nothing over it a moment later: phones whose own launcher hosts Recents (HiOS among them) do nothing when another app is the home app, and the press still arrives as the system's "recentapps" broadcast, which the same MainActivity stamps while visible; a press that opened the system's Recents is not an event. `defaultFor(DVAppRole)` answers the app the phone opens to call, text, browse, take a picture, email or show a place: the person's default, else the first app that answers; a launcher's dock comes from it, never from package names. Through JNI and PackageManager. Elsewhere `isSupported` is false and the calls throw `UnsupportedError`, never an empty list that reads as a device with no apps.
  - `dartvel.android.launcher: true` makes the app eligible as the phone's home screen: the build adds MAIN/HOME/DEFAULT to the launcher activity and the MAIN/LAUNCHER `<queries>` entry Android 11+ needs before an app can see others, and MAIN/HOME so it can tell whether another app is the home app, in marked blocks a later build replaces. It also makes a home app that behaves like one: both window themes show the phone's wallpaper and draw no background (no black window between pressing home and the first frame), Flutter's own MainActivity gets a transparent surface and keeps the app when Back reaches its first page (an edited MainActivity is reported, not rewritten), and Android TV lists it (LEANBACK_LAUNCHER, leanback and touchscreen not required, the icon as banner). Turning the setting off removes all of it.
  - The same MainActivity tells the app what the system tells a home app, as it happens, over the `dev.dartvel/system_keys` channel: `homePresses`, `recentsPresses` and `homeAppSignals` (Home, Back, pause, stop, user-leave hint, focus, and each close-system-dialogs broadcast with its reason). Nothing waits for a resume or is polled.
  - What every standard launcher (Pixel, Lawnchair, Nova) needs from its own process, written into the same MainActivity and asked over `dev.dartvel/home_app`: `shortcuts(package)` and `openShortcut` (LauncherApps; static and dynamic shortcuts, at most five, in the app's order; a `StateError` until the app is the home app), `packageChanges` (one `DVPackageChange` per PACKAGE_ADDED, REMOVED, REPLACED and CHANGED broadcast; an update is one `replaced`), `expandNotifications()` (StatusBarManager, with EXPAND_STATUS_BAR declared), `lockScreen()` (GLOBAL_ACTION_LOCK_SCREEN through the Recents service while it is on; false otherwise), and through JNI `closeApp(package)` (ActivityManager.killBackgroundProcesses with KILL_BACKGROUND_PROCESSES declared by `dartvel.android.launcher`; Android 14 and later restrict it to the caller's own processes, so it answers false there; it never stops a foreground app or one a foreground service keeps alive; `canClose` says whether the call exists), `closeAppReport(package)` (the same request, returning the phone's make, build id, SDK level, permission state, stopped flag and any error), `appState(package)`, `foregroundServiceApps` (from the badge service's foreground-service notifications) and `forceStop(package)` (the opt-in Recents service opens the App info page, presses Force stop and the dialog's button by resource id then English label, checks FLAG_STOPPED, and goes back; the service declares canRetrieveWindowContent and its description says so; untested on a device), `pickWallpaper()` (a chooser of everything that answers ACTION_SET_WALLPAPER) and `openSystemSettings(DVSystemSettingsPage)` (each page with fallbacks and the words a search matches). `dartvel.android.notificationBadges: true` adds `DartvelBadgeService`, a NotificationListenerService the person allows once (`openNotificationAccessSettings()`, `isNotificationAccessOn`); `notificationCounts` starts with what is showing and follows each change, leaving out ongoing notifications, group summaries and channels with badges off. Only counts leave it.
  - `dartvel.android.recentsService: true` adds an opt-in accessibility service (`DartvelRecentsService`, written by the build with its config, its Settings wording and its manifest entry). A home app cannot be the system's Recents provider; with the service turned on by the person in Accessibility settings (`openRecentsServiceSettings()`, `isRecentsServiceOn`), the Recents key, the Recents button or the system's Recents window opening brings the home app forward and `recentsPresses` fires. It requests window-state changes, clicks and key events only, never window content, and does nothing while the app is not the home app.
  - `dartvel.android.tv: true` lists the app on the Android TV and Google TV home row without making it a home app: the build adds a MAIN/LEANBACK_LAUNCHER filter beside the phone's LAUNCHER one, a 320x180 `android:banner` drawn from the app icon on the `dartvel.pwa` background (the launcher icon when the project has none; a banner the application names is kept), and declares `android.software.leanback` and `android.hardware.touchscreen` not required. With `dartvel.android.launcher` also on nothing is declared twice, and turning the setting off gives the manifest back as it was.
- Audio calls (`DV.Calls`): `DV.Calls.audio(iceServers:)` gives a `DVCall` for one one-to-one audio call over WebRTC. There is no signalling server in the framework: the caller's `offer()` opens the microphone and answers a complete SDP (every route gathered first, at most three seconds, so no trickle), the application carries it to the other side through its own backend functions or data models, that side's `answer(offer)` answers its SDP, and the caller's `accept(answer)` connects them. `state` is `idle`, `preparing`, `waiting`, `connecting`, `live`, `ended`, `failed` or `unavailable`; `changes` streams each move, `problem` says in plain words why a call is unavailable or failed, `connectedAt` is set once live, and `call.watch(context)` rebuilds a widget on every change. A data channel both sides open with the same id tells one side at once that the other hung up. `DV.Calls.available()` answers whether this device can call.
  - Web: `RTCPeerConnection` and `getUserMedia` (echo cancellation, noise suppression, auto gain), on a secure page only; the other side plays through a hidden audio element the backend makes and removes.
  - Android: `dartvel.calls: true` makes the build write a Java bridge (`dev.dartvel.jni.DartvelCalls`, reached over JNI with start, poll and drain, no callbacks into Dart), the WebRTC library (`io.getstream:stream-webrtc-android`) in a marked Gradle block, and RECORD_AUDIO, MODIFY_AUDIO_SETTINGS, INTERNET and an optional microphone feature in the manifest; all of it comes back out when the setting goes. The microphone is asked for through the permission activity every Android build has, the call runs in communication mode on the speaker with the hardware echo canceller and noise suppressor where the device has them, and a device without a microphone, or a refused permission, makes the call `unavailable` with the reason.
  - iOS, macOS, Windows and Linux are not built yet: `available()` is false and a call is `unavailable` with "Calls are not built for this device yet." That is a gap to close, not a limit of those platforms.
- Notifications (`DV.Platform.notifications` / `DV.Notifications` proxy) - device-local notifications; mail is `DV.Notifications.mail`
- Sensors (`DV.Platform.sensors`, deprecated alias `DV.Platform.sensors`, and `DV.Sensors` proxy)
- Biometrics (`DV.Platform.biometrics`, deprecated alias `DV.Platform.biometrics`, and `DV.Biometrics` proxy)
- Deep Links (`DV.Platform.deepLinks`, deprecated alias `DV.Platform.deepLinks`, and `DV.DeepLinks` proxy)
- Haptics (`DV.Platform.haptics`, deprecated alias `DV.Platform.haptics`, and `DV.Haptics` proxy)
- Contacts (`DV.Platform.contacts`, deprecated alias `DV.Platform.contacts`, and `DV.Contacts` proxy)
- Browser extension detection:
  - `DV.Platform.isChromiumExtension`
  - `DV.Platform.isFirefoxExtension`
- Browser extension APIs:
  - `DV.Platform.browserExtension.getManifest()`
  - `DV.Platform.browserExtension.sendMessage(...)`
  - `DV.Platform.browserExtension.tabsCreate(...)`
- Permissions, managed centrally through `pubspec.yaml`. (DV.Platform.*)

All under DV.Platform.*

Browser extension storage is not exposed through `DV.Platform.browserExtension`
to avoid duplicating storage APIs. Use `DV.FileStorage.*` for Chromium and
Firefox extension local storage behavior, with `DV.BlobStorage.*` as an alias.

---


# Database

Stability: `Contract` · Status: `Partial`

Operational database adapters:

* PostgreSQL, and its wire-compatible variants
* MySQL, and its wire-compatible variants
* SQLite, including Turso and other libSQL builds

Document databases are coming, **MongoDB first**, which reverses an earlier
decision that ruled them out. What that asks of the framework is set out in
Storage-Neutral Records: nothing Dartvel persists may depend on SQL being the
language its database speaks. ClickHouse and BigQuery stay sync destinations in
Change Data Capture and Warehouse Sync -- a place writes are copied to, not a
place the application reads from.

Automatic migrations.

A model's table is typed: `int` and `bool` are `BIGINT`, `double` is `DOUBLE
PRECISION`, a key is the primary key (unique per tenant on a tenant-scoped
table), and the indexes a model declares, its unique fields and its foreign
keys are created by `dartvel db migrate` and by a web-server binary's first
run. A number is a number to the database, so it orders and compares as one.
Migrations are declarative and roll forward: the schema is derived from the
models, a change is classified (see Schema Evolution), and a mistake is fixed
by the next release rather than by inverting the last.

Adding a data model field with a declared default preserves records saved
before that field existed. The generator keeps defaults from primary
constructor parameters, classic optional `this.field` parameters, and field
initializers. When a stored field is missing or null, the generated row reader
uses its declared default, including String, int, double, bool, DateTime and
enum fields. Existing non-null values, including zero, false and empty text,
are kept. This fallback is storage-neutral and does not require SQL DDL.

For literal text, numeric and boolean defaults, the generated SQL schema and
`ADD COLUMN` migration also carry a `DEFAULT`, so existing SQL rows are
backfilled by the database. Executable expressions such as DateTime
construction remain reader fallbacks; generation does not evaluate them.
Encrypted fields never put a plaintext default into SQL. A non-nullable field
without a declared default still refuses a missing or null stored value with
an error naming the data model, field and record key. Declare a default or
backfill those records deliberately; Dartvel does not invent their data.
Automatic CRUD.
Automatic relationships: a field named `<model>Id`, `<model>Key` or `<model>Slug`
that names a declared model is a relation. The model that holds the key gets a
typed predicate (`order.customer.equals(ada)`), a lazy `order.customer`, a
foreign key and an index; the model it points at gets `customer.orders`. A
relation by key field is never read as null when it was not loaded
(`DVRelationNotLoadedError`), and `include` loads one relation for a whole
result in one statement.

A relation can be reached through in a condition, as a path: `Order.where((o)
=> o.customer.region.equals('EU'))` is the orders whose customer is in the EU, in
one statement with the condition on the customer inside it. Every field of the
model pointed at is there, typed as its own (text, number, date, bool, enum,
nullable), and combines with the order's own fields and with other paths. An
order pointing at nobody is never picked by a path, whatever it says: "the
customer's name is not Ada" is a statement about a customer, and `~` over a
path does not turn the absent customer into a match. A customer that was
soft-deleted is not found through the order. Ordering by a field across a
relation, and comparing one with another field of the order, need a join and
are refused with a message saying so.

A field whose type is another data model is a relationship as well: the record
stores the related model's key, the database has a foreign key on it, and
reading the record loads the related model (`final Customer customer`,
`final Customer? seller`; several fields may point at one model). A model that
is a value with no life of its own, or one that must stay as it was when it was
written, says `@DVModel.embedded()` and is stored inside the record as before.
A list of models is embedded. `dartvel migrate-code` marks every existing
nested model field embedded, so nothing changes until a field is chosen to.
Automatic model sync.

Local development database:
- SQLite is built in as the default zero-config local database
- WAL mode is enabled where supported
- generated migrations work the same locally and in production
- tests can use in-memory SQLite
- local queues/cache/session storage can share SQLite when configured

This is inspired by Bun's built-in SQLite approach: the local database should be
fast, available by default, and require no separate service for common
development and test workflows.

**With no database configured at all, the in-memory adapter runs the SQL
Dartvel itself writes.** Every framework surface that persists through
`DV.Database` — Studio's page store, the database cache adapter, the database
queue adapter, Studio Pro's stores, and `DVTest.fakeDatabase()` — works on it,
so a freshly created project opens Studio and edits a page before anybody has
chosen a database. An in-memory adapter that cannot run the framework it ships
with is not a test double; it is a fake that agrees with nothing.

It interprets the statements the generated code emits: `CREATE TABLE` and
`DROP TABLE`, parameterised `INSERT`, `UPDATE ... WHERE` and `DELETE ...
WHERE`, and `SELECT` with `DISTINCT`, a column subset, aliases, `COUNT(*)`,
`ORDER BY` (with `NULLS FIRST` or `LAST`), `LIMIT` and `OFFSET`, and one
`COUNT`, `SUM`, `AVG`, `MIN` or `MAX`; a `WHERE` joins conditions with `AND`
and `OR` over the six comparisons (against a value or another column),
`IS NULL` and `IS NOT NULL`, `IN (...)`, `LIKE ... ESCAPE` and `NOT`, and a
comparison against null never matches, as in SQL.

Anything past that subset — a join, a subquery, `OR`, FTS5 `MATCH`, `ALTER
TABLE`, `CREATE INDEX` — needs a real adapter, and **fails loudly naming the
statement it refused** rather than approximating one. An adapter that guessed
at a query it had not parsed would be worse than one that cannot run it: wrong
rows look exactly like right ones, and the test that passes against them
proves nothing.

Automatic migrations stay automatic as a table grows, which is where the cost
of a change stops being obvious: see Schema Evolution for how each change is
classified and how a blocking one is choreographed rather than simply run.

---

# Storage-Neutral Records

Stability: `Draft` · Status: `Partial`

A model, a Studio page and a queued job are records: a key, some fields and a
version. Only the adapter underneath should know whether they sit in a SQL
table or a MongoDB collection. Today the framework writes SQL strings through
`DVDatabaseAdapter.query(sql)` in about forty places -- Studio's page and
workflow stores, `DVRecordTable` under every generated model, the cache and
queue adapters, auth, analytics -- and a document database can run none of
them.

## One set of operations, compiled per engine

`DVRecordAdapter` is the contract every engine implements:

| Operation | Meaning |
|---|---|
| `ensure(shape)` | the collection exists, with the fields and indexes named |
| `find(collection, where:, orderBy:, limit:, offset:, fields:)` | matching records |
| `count(collection, where:)` | how many match |
| `insert(collection, record)` | one new record |
| `update(collection, changes, where:)` | changes the matches; answers how many |
| `delete(collection, where:)` | removes the matches; answers how many |

`where` is a `DVFilter` tree, not a string: equality, the other comparisons,
null checks, `and` and `or`. A SQL engine compiles it to a parameterised
`WHERE`; a MongoDB engine to a filter document. An optimistic write is an
`update` whose filter names the version it read, and a count of nought is the
conflict, which both engines can answer.

## What stays SQL

`DV.Database.query(sql)` and `execute(sql)` remain for application code that
chooses SQL, and are documented as SQL-only. Framework code does not use them:
a surface that persists through a SQL string is a surface MongoDB cannot back.

## Order of work

1. `DVFilter`, `DVRecordAdapter`, and its SQL and in-memory engines.
2. Studio's page and workflow stores move onto it, since Studio is what a
   project on MongoDB opens first.
3. `DVRecordTable`, so generated models follow.
4. The remaining framework stores, area by area.
5. A MongoDB engine, run against a real MongoDB in CI.

---

# Schema Evolution

Stability: `Draft` · Status: `Partial`

Migrations alter a schema and Protocol Versioning and Client Compatibility
keeps old clients alive. Between the two sits the change that locks a
hundred-million-row table for forty minutes. Automatic migrations are only
automatic while the table is small; at scale the same one-line model edit is an
outage, and nothing in the specification told anyone which one they had just
written.

## Every change is classified

The migration planner classifies each change before it runs:

| Class | Meaning |
|---|---|
| `instant` | metadata only; the table is not rewritten and the lock is momentary |
| `online` | the table stays readable and writable throughout |
| `blocking` | readers or writers are held for the duration |

**The classification comes from the adapter, not the planner.** A planner with
the rules baked in would be wrong the day a database ships a new version, and
wrong for every adapter somebody else writes: adding a column with a default is
instant on PostgreSQL 11 and a rewrite on 10, and a new adapter cannot teach a
closed planner anything. `DVDatabaseAdapter.classify(change)` answers for the
server it is connected to, including its version.

What the shipped adapters report today:

| Change | PostgreSQL | MySQL 8 | SQLite / Turso | MongoDB | ClickHouse | BigQuery |
|---|---|---|---|---|---|---|
| add nullable column | instant | instant | instant | instant | instant | instant |
| add column with default | instant (11+) | instant | instant | instant | instant | blocking |
| add index | online (`CONCURRENTLY`) | online | blocking | online (4.2+) | online | instant |
| add `NOT NULL` | online (validated check, 12+) | blocking | blocking | n/a | n/a | blocking |
| change column type | blocking | blocking | blocking | n/a | blocking | blocking |
| rename column | instant | instant | instant | n/a | instant | blocking |
| drop column | instant | instant | blocking | instant | instant | blocking |

A rename is instant on the server and still breaking for a client, which is the
distinction the class alone does not carry: the cost of a change and its
compatibility are separate questions, answered here and in Protocol Versioning
respectively.

## Expand and contract

A `blocking` change is refused as written. The planner generates the safe
version of it instead, as five phases with a gate between each:

1. **Expand** — add the new column, table or index alongside the old shape.
   Nothing reads it yet.
2. **Dual-write** — generated model code writes both shapes. Reads stay on the
   old one.
3. **Backfill** — a resumable, rate-limited durable job copies the existing
   rows in chunks, with progress in Studio. It is an ordinary job on the
   existing queue machinery, so it survives a restart and can be paused.
4. **Verify** — every chunk is compared, and the switch is refused until they
   agree.
5. **Contract** — reads move to the new shape, dual-write stops, and the old
   column is dropped in a later release.

Each phase is a separate deploy. That is the point: a phase boundary is where
a rollback is still cheap, and an expand/contract compressed into one release
is the outage it was supposed to avoid.

## Verification, and why it is per chunk

The read switch requires three things at once: every chunk backfilled, every
chunk verified, and the dual-write discrepancy counter at zero for the whole
verification window.

Verification hashes each chunk on both shapes and compares the hashes — the
same chunks the backfill used, by the same job. Not `COUNT(*)`: counts agree
while values differ, which is the failure worth catching, and a single
whole-table hash can only say that something somewhere is wrong. A per-chunk
hash names the chunk, so the mismatch can be read, fixed and re-verified
without starting again (`DV-SCHEMA-004`).

## Throttling

A backfill competes with production traffic, so it is throttled against what
the database is doing rather than at a fixed speed — a fixed rows-per-second is
too slow on one deployment and an outage on another.

```yaml
dartvel:
  database:
    tier: standard        # small | standard | large; embedded targets declare
                          # this in the device profile instead
    backfill:
      targetReplicaLag: 5s
      maxWriteLatencyIncrease: 10%
```

| Tier | Starting rate |
|---|---|
| `small` | 500 rows/s |
| `standard` | 2,000 rows/s |
| `large` | 10,000 rows/s |

The starting rate is a starting point only. The job halves its rate when
replica lag or write latency crosses the budget and steps back up while they
stay under it, so a backfill finds the speed the database can actually take
and gives it back when traffic arrives.

## The deploy gate

```bash
dartvel db migrate --plan                        # classification per change
dartvel db migrate --dry-run --against snapshot  # rehearse on production shape
```

`--against snapshot` rehearses the plan against a snapshot of the production
schema and row counts, so the classification a developer sees is the one
production will apply, not the one their empty local database implies.

A `blocking` change reaching production is refused unless an explicit,
logged override accompanies it (`DV-SCHEMA-002`) — the same discipline as
`dartvel compatibility-check`, and for the same reason: sometimes the forty
minutes are worth it, at three in the morning, with everyone told. The gates
are sequenced with each other, too. A contract-breaking change raises the
protocol version in the release that expands, and the contract phase is refused
while any client inside the window still reads the old shape.

## Diagnostics

| Code | Reason | Level |
|---|---|---|
| `DV-SCHEMA-001` | a blocking change was written where an expand/contract plan exists | build `warning` |
| `DV-SCHEMA-002` | blocking migration against production without an override | gate `error` |
| `DV-SCHEMA-003` | backfill throttled below its floor for longer than the configured patience | `warning` |
| `DV-SCHEMA-004` | chunk verification mismatch; the read switch is refused | `error`, names the chunk |
| `DV-SCHEMA-005` | contract phase requested while clients inside the protocol window read the old shape | gate `error` |
| `DV-SCHEMA-006` | adapter cannot classify a change; treated as blocking | `warning` |
| `DV-SCHEMA-007` | dual-write discrepancy detected during verification | `error` |

`DV-SCHEMA-006` fails towards the expensive answer deliberately. An unknown
change treated as instant is an outage nobody predicted; treated as blocking it
is a plan somebody has to read.

---

# APIs

Stability: `Contract` · Status: `Shipped`

Generated automatically.

- RPC
- REST
- GraphQL
- OpenAPI and Swagger documentation

No manual endpoint creation, but available if needed.

---

# Platform API: Keys, Scopes and OAuth Provider

Stability: `Draft` · Status: `Partial`

APIs generates RPC, REST, GraphQL and OpenAPI for the application's own
clients, which are trusted: they ship with the application and authenticate as
a person. An application that is itself a platform has to let somebody else's
software in — with a key, a scope, a rate plan and an audit trail — and that is
a different problem with none of the same defaults.

## A scope is a set of policy actions

Scopes are not strings invented beside the API and compared by hand. They are
named sets of the actions authorization already defines, so the thing a key is
allowed to do is the thing a policy already decides:

```yaml
dartvel:
  platformApi:
    scopes:
      orders:read: [Order.view, Order.list]
      orders:write: [Order.create, Order.update]
      profile: [User.viewSelf]
```

A scope naming an action no policy defines fails the build, which is the
failure that otherwise appears as a partner's integration silently receiving
nothing (`DV-APIKEY-001`).

A third-party request runs the **same** generated request lifecycle as any
other call. Nothing forks: the key resolves to a principal at the
authentication stage, its scopes become the policy context at the
authorization stage, and every tenant filter, validation and audit step is the
one already there. A call outside its scopes is refused by the policy engine,
not by a gateway with its own opinion (`DV-APIKEY-002`).

## Keys

```dart
final key = await ApiKey.issue(
  organization: org,
  scopes: const ['orders:read'],
  expiresIn: const Duration(days: 90),
);
key.secret;   // shown once, at issue
```

Key material is stored hashed, like a password, with a short identifying
prefix in clear. A database that leaks does not leak working keys, and support
can still tell which key somebody means.

**Rotation overlaps rather than replaces.** Issuing a replacement leaves both
keys live until the old one expires, because rotating by replacement breaks
every caller at the moment of the swap and turns a routine hygiene task into an
outage nobody schedules. Revocation is the other operation and is immediate —
they are deliberately separate words (`DV-APIKEY-003`).

Rate plans per key ride the rate-limiting middleware that exists rather than a
second limiter, so a partner's quota is enforced in the same place as
everything else (`DV-APIKEY-006`).

## OAuth provider

Where partners need to act for the application's *users* rather than for
themselves, the application becomes an OAuth 2.1 / OIDC provider over
Authentication's existing session and token machinery — the same minting,
expiry and single-use guarantees, with generated consent screens naming the
scopes in the words the scope declaration gave them.

Machine-to-machine is part of this section, not a separate one: client
credentials is the same key and the same scope set with a grant instead of a
header. Splitting it would put two answers in the specification for "how does
another company's server call us", and they would drift.

An OAuth client asking for a scope the application does not define is refused
at registration, not at the first call (`DV-APIKEY-004`).

## The developer portal is a module

The portal — API reference from OpenAPI, the event catalogue, key management,
usage — is a Dartvel module the application mounts, and federated deployment is
its default:

```yaml
dartvel:
  modules:
    developers:
      source: { package: dartvel_developer_portal }
      mount: /developers
      deployment: federated
      auth: inherit
```

A module because that is what modules are: a full application boundary mounted
at a path the parent chooses, inheriting theme and auth, deployable separately.
Federated by default because a portal is public documentation with a login, its
traffic has nothing to do with the application's, and a partner reading
reference pages should not share a deployment with checkout.

It is opt-in. An application that is not a platform has no partners and should
not ship a portal to prove it.

## Diagnostics

| Code | Reason | Level |
|---|---|---|
| `DV-APIKEY-001` | a scope names a policy action that does not exist | `error` |
| `DV-APIKEY-002` | call refused: the key's scopes do not cover the action | `warning` |
| `DV-APIKEY-003` | rotation overlap expired; the previous key no longer authenticates | `info` |
| `DV-APIKEY-004` | an OAuth client registration asked for an undefined scope | `error` |
| `DV-APIKEY-005` | a key was issued with no expiry where the configuration requires one | `warning` |
| `DV-APIKEY-006` | a key exceeded its rate plan; the call was throttled | `warning` |

## Deliberately absent

- **A second authorization system.** Scopes name policy actions; `@DVPolicy`
  decides.
- **A gateway.** Third-party calls run the application's own request
  lifecycle; a parallel path would be a second place for tenant filters and
  audit to be wrong.
- **Dartvel as an identity provider.** The application becomes an OAuth
  provider for its own users. Running an IdP product is not a framework
  feature.

---

# Outbound Webhooks

Stability: `Draft` · Status: `Partial`

The security scope verifies webhooks the application *receives*. An
application that is a platform for its own customers has to *send* them, and
that is a queue, a signing scheme, a retry policy, a dead-letter list and a
delivery log — built badly once by every team that needs it, usually the week
after a customer asks why an event never arrived.

Subscriptions are generated models, so an endpoint belongs to a tenant, is
listed on a settings page and is authorized like any other row:

```dart
await DV.Webhooks.emit('order.shipped', order);
```

## The catalog is declared

```dart
@DVWebhookEvents()
abstract class _Events {
  @DVWebhookEvent(payload: Order)
  static const orderShipped = 'order.shipped';

  @DVWebhookEvent(payload: Order, on: DVModelLifecycle.created)
  static const orderCreated = 'order.created';
}
```

An event either comes from a model's lifecycle or is emitted explicitly; both
are declared in one place, and emitting a name that is not there is a build
error (`DV-WEBHOOK-006`). The same declaration generates the event catalog
the application publishes in its own API documentation, so the list a customer
reads cannot drift from the list the code can send.

Payload shape is versioned by the machinery Protocol Versioning and Client
Compatibility already defines. A subscription records the protocol version it
was created against, and a shape change that would break it is the same
build-time refusal a client-facing change is — a customer's endpoint is a
client, and it is the one client that cannot be asked to upgrade.

**Serialization honours `@DVModel.sensitiveField()` by construction.** A
sensitive field is absent from a delivery the way it is absent from a log,
and asking for one explicitly in a payload is a build error
(`DV-WEBHOOK-001`) rather than a runtime redaction somebody can configure
away. The endpoint at the other end belongs to somebody else; this is the one
serializer whose output the application cannot recall.

## Signing, and rotating without a gap

Each delivery carries a timestamp and an HMAC-SHA256 signature over
`timestamp.body`, with the key held in Secrets and Environments and scoped to
the subscription. Rotation sends **both** signatures for an overlap the
application configures, so a customer can switch keys without a window in
which every delivery fails verification (`DV-WEBHOOK-007`). A rotation that
requires simultaneous deployment on both sides is a rotation nobody performs.

The timestamp is in the signed material so a captured delivery cannot be
replayed a month later, and the documentation Dartvel generates for the
customer says to compare in constant time and to bound the age — the two
things a consumer implementation gets wrong.

A delivery carries four headers: `dartvel-webhook-id`, `dartvel-webhook-event`,
`dartvel-webhook-timestamp` and `dartvel-webhook-signature`. The signature
header lists `v1=` entries — one normally, two through a rotation overlap — so
a consumer verifies against whichever key it holds. The names are fixed here
because the consumer documentation has to describe what is actually sent.

## Standard envelopes and signatures

Dartvel's envelope and signature are the default, and stay the default: a
subscriber written against them keeps working. An application whose customers
already speak a standard picks it in `pubspec.yaml`, for every subscription:

```yaml
dartvel:
  webhooks:
    format: cloudevents     # dartvel (default) | cloudevents
    mode: structured        # cloudevents only: structured (default) | binary
    source: https://shop.example.com   # cloudevents only; default /<package name>
    signature: standard     # dartvel (default) | standard
```

- **CloudEvents 1.0.2.** Each delivery is an event whose `id` is the delivery
  id (stable across retries and replays), whose `type` is the event name and
  whose `time` is when it was emitted. Structured mode sends
  `application/cloudevents+json`, so every attribute sits inside the signed
  body; binary mode sends the data as the body and the attributes as
  percent-encoded `ce-` headers, which the body signature does not cover.
  `DVCloudEvent.fromHttp` reads either mode on the receiving side and refuses
  anything else — plain JSON, a batch, a missing `id`, `source` or `type`, a
  `specversion` other than 1.0, a header that is not valid UTF-8 —
  with `DV-WEBHOOK-008`.
- **Standard Webhooks.** `webhook-id`, `webhook-timestamp` and
  `webhook-signature`: HMAC-SHA256 over `id.timestamp.body` with the
  base64-decoded `whsec_` key, as space-delimited `v1,` entries, both keys
  through a rotation overlap. The id is signed, which Dartvel's own scheme
  does not do. A customer verifies with the official `standardwebhooks`
  library in their own language; `DVStandardWebhookSignature.verify` keeps the
  libraries' five-minute window and compares in constant time. A secret that
  does not hold a `whsec_` key fails the attempt without sending it.

Deliveries are stored in Dartvel's envelope and rendered in the configured
format when attempted, so a change of format reaches deliveries still waiting.
The block is read by `DVWebhooksConfig.read` at build time and again at
startup; a key or value it does not understand stops the build with
`DV-WEBHOOK-009`. A per-subscription choice is not offered yet: subscriptions
carry no delivery settings, and adding one is a change to the subscription
record.

## The event catalog is an AsyncAPI document

`dartvel build` writes an AsyncAPI 3.0.0 document for the declared events
into the client (`dartvelAsyncApiJson`), and the generated backend serves it
at `<apiBasePath>/asyncapi.json` beside `openapi.json`. It is read from the
`DVWebhookEvent('name')` declarations `emit` already checks, so the catalog a
customer reads and the events the code can send are one list. Each event is a
channel whose address is null (it is each subscriber's URL) and a `send`
operation with an HTTP `POST` binding; each message is described in the
configured envelope, with the configured signature headers. A declaration
whose name is not a string literal cannot be listed, so it stops the build
(`DV-WEBHOOK-010`) instead of leaving the document short. The data inside the
envelope has no schema yet, because a declaration names no payload type.

## Delivery is durable work, partitioned per endpoint

Deliveries ride `DV.Jobs` with the retry, backoff and dead-letter behaviour
that already exists. What this section adds is the partitioning:

- Ordering is per subscription. Two events for one endpoint arrive in the
  order they were emitted, and head-of-line blocking within that endpoint is
  the point rather than a defect.
- Concurrency and in-flight depth are per subscription too, so **a consumer
  that takes thirty seconds to answer delays its own deliveries and nobody
  else's**. Without that, one customer's degraded endpoint is an outage for
  every other customer's webhooks, which is the failure this design exists to
  prevent.
- Delivery is at-least-once and each carries a stable delivery id in a
  header, because the honest alternative — exactly-once across a network to
  somebody else's server — does not exist.

An endpoint that keeps failing is disabled rather than retried forever: after
the configured run of consecutive failures it is marked disabled, the owner is
notified through `DV.Notifications`, and its queue stops (`DV-WEBHOOK-003`).
Disabling is built. The notification is not: `DVWebhooks.onDisabled` is called,
and nothing connects it to `DV.Notifications` yet.
A dead endpoint that is retried indefinitely is a slow, permanent tax on the
queue and on the receiving host.

## The endpoint address is untrusted input

A subscription URL is supplied by a customer and fetched by the application's
own server, which is a server-side request forgery in every deployment that
does not think about it. **Dartvel resolves the host and refuses private,
loopback, link-local and cloud-metadata addresses** (`DV-WEBHOOK-002`), and
refuses a redirect that lands on one. `169.254.169.254` is not an edge case;
it is the first thing anyone tries.

```yaml
dartvel:
  webhooks:
    allowPrivateAddresses: false   # true only for a deployment with no metadata service
    retention: 30d
    disableAfter: 20
```

`DVWebhooksConfig.read` reads these with the envelope and signature keys
above; `maxAttempts` is read too.

## Retention and replay

Every delivery is recorded — the event, the endpoint, the attempt count, the
response status and the timing — and Studio's inspector shows them with the
payload, which is what turns "we never got it" into an answer. The records are
kept in `dv_webhook_deliveries` and the payloads in `dv_webhook_payloads`.
Studio has no delivery inspector yet. `purgeExpiredPayloads()` drops expired
payloads when it is called, and no scheduled job calls it; a replay past the
window is refused either way.

The **payload** is kept for `retention` and the **record** is kept
indefinitely. Replay works while the payload is there, and a replay requested
after retention is refused with `DV-WEBHOOK-005` rather than resent with an
empty body: a delivery whose payload is gone can be explained, and one that
arrives empty cannot be distinguished from a real event.

## Diagnostics

| Code | Reason | Level |
|---|---|---|
| `DV-WEBHOOK-001` | a payload names a field the model marks sensitive | build `error` |
| `DV-WEBHOOK-002` | endpoint resolved to a private, loopback, link-local or metadata address; refused | `warning` |
| `DV-WEBHOOK-003` | endpoint disabled after the configured run of failures | `warning` |
| `DV-WEBHOOK-004` | delivery exhausted its retries and moved to dead letters | `warning` |
| `DV-WEBHOOK-005` | replay requested after the payload retention window | `warning` |
| `DV-WEBHOOK-006` | an emitted event name is not in the declared catalog | build `error` |
| `DV-WEBHOOK-007` | signing key rotated; both signatures are sent until the overlap ends | `info` |
| `DV-WEBHOOK-008` | a received request is not a CloudEvent this receiver reads | runtime `error` |
| `DV-WEBHOOK-009` | `dartvel.webhooks` names a key or value Dartvel cannot honour | build `error` |
| `DV-WEBHOOK-010` | a `DVWebhookEvent` name is not a string literal, so the AsyncAPI document could not list it | build `error` |

## Deliberately absent

- **A second queue.** Deliveries are jobs. There is no webhook worker, no
  webhook broker and no `DV.Webhooks` scheduler beyond the emit call.
- **Exactly-once delivery.** At-least-once with a delivery id, and the
  documentation tells the consumer to deduplicate on it.
- **Consumer SDKs.** Dartvel generates the catalog and the verification
  instructions; a customer's language is their business.
- **Arbitrary transports.** HTTPS POST. A queue-to-queue integration is a
  different feature and would not share this section's answers.

---

# Model Sync and Presence

Stability: `Contract` · Status: `Partial`

Dartvel does not expose a separate `DV.Realtime` namespace. Do not add one.
Model sync and presence are generated capabilities built from models, signals,
and queues, not a separate realtime facade.

- model sync
- collection sync
- generated model subscriptions
- presence generated from authenticated model/session state, via
  `DVPresence` — channel membership keyed on identity rather than
  connection, tenant-scoped, expiring on silence because a crashed
  client never sends a departure
- collaborative editing through generated model operations
- reactive models
- WebSockets/SSE transport under the generated layer
- pub/sub rooms and topics as implementation details
- heartbeat and reconnect policies
- backpressure-aware streams
- horizontal fanout through Redis/Valkey, NATS, Kafka, or provider adapters
- no public `DV.Realtime`, `DVRealtime`, `@DVRealtime`, or realtime-specific
  namespace; generated clients expose model-aware APIs instead

```dart
final user = await User.find(id);
final userSignal = user.signal(context);

await user.sync();
await User.watch((users) {
  context.signal(users);
});
```

What is built is the generated half inside one process. Every generated model
publishes created, updated, deleted, restored and synced changes, and
`Model.changes`, `Model.allChanges`, `Model.watch`, `Model.syncPolicy` and
`user.sync()` are how an application reads and writes them. The hub
underneath is the framework's and is not in the barrel an application
imports. `DVPresence` keeps channel membership by identity, scoped by
tenant and expiring when heartbeats stop. The generated backend also serves
GraphQL subscriptions over Server-Sent Events.

Carrying a change between server instances is built for Redis (and Valkey)
and is the framework's own job. An application never writes that part and has
no object to implement: a model opted into syncing is read and written like any
other, and saving a record is what publishes the change.
`dartvel.sync.driver: redis` with `url: ${REDIS_URL}` is the whole of the
configuration. Every instance publishes the changes it makes to a channel and is
subscribed to everyone else's, so a save on one instance reaches the watchers of
all the others, in the tenant it was made in; presence travels the same way. An
instance does not hear itself, so nothing is delivered twice, and a message
that is not one of ours is ignored. A dropped connection is made again with
backoff and subscribed again; what was sent while it was away is not replayed,
because Redis pub/sub does not keep it, and a watcher that must be exact reads
the model again. A save is never failed because the carrier was down: the loss
is logged (`DV-SYNC-001`) and local watchers were already told. The build
refuses a block it cannot honour (`DV-SYNC-002`, `003`) and a server that
cannot reach its Redis does not start (`DV-SYNC-004`). The carriers are not in
the surface an application imports. Fanout through NATS or Kafka, a WebSocket
carrier to a device, backpressure and collaborative editing are designed and
not built, so a change made on one device still does not reach another.

| Code | Reason | Level |
|---|---|---|
| `DV-SYNC-001` | a model change could not be sent to the other instances; local watchers were told | `warning` |
| `DV-SYNC-002` | a `dartvel.sync` block names a driver or key Dartvel does not have, or a Redis driver with no usable url | `error` |
| `DV-SYNC-003` | `dartvel.sync.url` has a password written into pubspec.yaml rather than read from an environment variable | `error` |
| `DV-SYNC-004` | the sync carrier could not connect at startup: its url variable is unset or unusable, or the server cannot be reached | `error` |

---

# Offline-First Models

Stability: `Draft` · Status: `Partial`

Model Sync and Presence specifies the connected case. Devices are not reliably
connected: phones lose signal in lifts, on trains and in basements, and a kiosk
may run isolated for days. Without a framework answer every application
hand-rolls a cache, a queue and a merge — the highest-defect corner of mobile
work, and three chances to lose somebody's writes.

Offline behaviour is declared on the model and generated:

```dart
@DVModel(offline: DVConflict.lastWriteWins)
class _Order(
    String reference,
    int quantity,
);
```

Application code does not branch on connectivity. `Order.find`, `order.save`
and `Order.watch` read and write the same way in a tunnel as on Wi-Fi; what
changes is where the answer comes from and when the write reaches the server.

The declaration is generated, and it is the whole of what an application
writes. `order.save()` and `order.destroy()` write this device's copy at once
and queue the change; `Order.find` and `Order.all` read the device copy; and
`order.syncState` says where the record stands. The runtime sends the queue
by itself -- when the application starts, after each write, when
`DV.Platform.network` says the server can be reached again, and on a backoff
after a failed send -- to the generated backend, which applies it. The device
copy and the server side are each built from the table, key, columns,
sensitive set, versioning and soft-delete flag the model states once, so
neither can drift from the other or from the model, and the store, the queue
and the replay are the framework's and not in the barrel an application
imports. `DVConflict.ask` stops the build, because a write made with no
network has nobody to ask and would otherwise fail only on somebody's phone.

Every replayed mutation is put to the model's policy before anything is
written. Replay is the one write path where the server is handed a change
that nothing on the server decided to make: it was made on a device, possibly
days ago, possibly by somebody whose access has since been withdrawn, and it
names its own table and key. Applying it because it arrived is the same as
having no authorization on the route that carries it. The action is `create`,
`update` or `delete` as the stored row decides, asked the same way an online
write asks, and a policy that refuses or that cannot answer refuses the
write. The refusal is recorded against the mutation id, so a device resending
one it was refused does not get a second answer from a policy that has since
changed. The policy is asked about the record as the class a server-side
policy is written against, which the generated backend builds from the
record's values by the constructor the application wrote. What is not built
is `encrypt:`.

## Local-only models

An application with no backend -- a desktop song library, an imported Bible of
31,102 verses, a usage log -- has data that no server will ever hold. Declaring
it `offline:` would queue every save for a server that is not there, and the
bound above (`DV-OFFLINE-002`) would refuse the 10,001st write. It declares what
it is instead:

```dart
@DVModel(local: true)
class const _Song({
  required final String id,
  required final String title,
  required final int timesUsed,
});
```

A local model is a data model like any other: `Song.all`, `Song.find`,
`Song.where`, `Song.orderBy`, `Song.query` (with `count`, `first`, `paginate`),
`song.save()` and `song.destroy()`, `Song.watch`, forms and tables. What is
different is where the records are and what does not exist:

- The records are in the device's own database -- SQLite in the application's
  data directory, IndexedDB in a browser -- in a file of their own
  (`<app>.local.sqlite`, `DARTVEL_LOCAL_DIR` to move it), apart from the offline
  copies. Under `flutter test` they are in memory, as the offline store is.
- `save()` returns once the record is stored. There is no mutation log, no
  copy of a server's row and no applied-ids table, so there is no bound on how
  many records the model holds or how long they stay, and nothing waits to be
  sent. The device has one writer: saving a record built by hand replaces the
  one under its key, and nothing is checked against a version somebody else
  moved.
- The table is made the first time it is used, with a unique index on the key
  and the indexes the model declares (`indexes:`), so a lookup by key does not
  read the table. There is no migration, because there is no server schema.
- Signing out leaves it alone. An offline model is a copy and goes with the
  session; a local model is the only copy there is.
- The server build does not know it: no table in the generated schema, no data
  API, GraphQL or admin route, no replay route and no public pages, so a
  backend neither exposes nor reads it.

`local: true` with `offline:`, with `tenantScoped: true` (a tenant is a
server's idea), with `capture: true` (the capture log is the server's) or with
`generatePages: true` stops the build. Not built: a text search over a local
model's fields, relations between local models (a typed model field is stored
as JSON), `encrypt:`, and on the web a save rewrites the model's whole snapshot
in IndexedDB, so importing tens of thousands of records there is slow.

## The local store

The generated store is per target, and its schema comes from the same schema
diff that generates the server migration — not a second description of the same
model, which is how the two drift:

| Target | Store |
|---|---|
| Android, iOS, macOS, Windows, Linux, embedded, TV | SQLite through the adapter Dartvel already ships, WAL where supported |
| Web (JS and wasm) | IndexedDB |
| Any target with no writable storage | memory-backed, and it says so |

The memory-backed case is a declared degradation (`DV-OFFLINE-001`), not a
silent one: an application that cannot persist should know before somebody
closes the lid, and a kiosk with a read-only root is a real deployment.

A device holds only what its session may read. The local store is written
through the same policy engine and tenant scope as any query, so signing out
clears it, and a user cannot end up holding rows a server would have refused
them. Fields marked `@DVModel.sensitiveField()` are encrypted at rest with the
per-device application key from Secrets and Environments; `encrypt: true`
extends that to the whole model.

## The mutation log

Writes made offline append to a per-model mutation log and replay **in order**
through the existing sync transport when the device reconnects. There is no new
transport, no new namespace, and no second queue: replay is dispatched through
`DV.Jobs`/`DVQueues` like any other durable work, and reuses its retries,
backoff and dead letters.

```yaml
dartvel:
  offline:
    queue:
      maxMutations: 10000
      maxAge: 7d
```

The log is bounded, because an unbounded one on a device is a disk filling up
where nobody can see it. **At the bound, the next write is refused with a typed
failure; the oldest is never dropped.** Dropping the oldest keeps the app
feeling fine while silently discarding work somebody believed was saved, and no
later sync can recover it. A refusal is visible at the moment it happens, which
is when the application can tell the person and when they still remember what
they were doing (`DV-OFFLINE-002`).

A mutation the server rejects permanently — failed validation, refused
authorization — is not retried forever. It moves to the dead-letter list the
queue machinery already has, where `Order.pendingMutations` exposes it, so the
application can show the conflict and let somebody resolve it
(`DV-OFFLINE-003`).

## Conflicts

```dart
@DVModel(offline: DVOffline(strategy: DVConflict.fieldMerge))
class _Profile(
    String displayName,
    String bio,
);
```

| Strategy | Resolution |
|---|---|
| `lastWriteWins` | the later write by declared clock, whole model |
| `serverWins` | the local change is discarded and reported |
| `fieldMerge` | per field, the later write by declared clock |
| `DVConflict.resolver(fn)` | a typed resolver the application writes, given both versions |

The same enum answers the online case, where the writer is present to be
asked: see Record History and Optimistic Concurrency. `DVConflict.ask` is
that section's online default and is not legal as an offline strategy,
because offline there is nobody to ask (`DV-HISTORY-002`).

`fieldMerge` is per-field last-writer-wins, and it is deliberately not a CRDT.
A CRDT for collaborative text needs per-field merge state in both the stored
representation and the wire format, and shipping half of one would freeze a
format that the full version then has to break. Collaborative editing rides
generated model operations over live sync, where it already belongs; CRDT
merge, if it lands, extends `fieldMerge` later without changing what
applications wrote against it.

Clocks are declared rather than assumed: a device clock that is wrong by a day
would otherwise win every conflict for a day. The default is the server's
commit timestamp with a per-device monotonic counter for ordering local writes
between syncs, and skew beyond `offline.maxClockSkew` reports
`DV-OFFLINE-004`.

## What the application sees

```dart
final orders = Order.watch();          // local first, then live
order.syncState.listen((state) { });   // pending, syncing, synced, conflicted, rejected
Order.pendingMutations;                // what has not reached the server yet
```

Sync state is generated signals on the model, like every other reactive value
in Dartvel. There is no `DV.Offline` facade to consult, because the state
belongs to the data, not to a global.

## Diagnostics

| Code | Reason | Level |
|---|---|---|
| `DV-OFFLINE-001` | no writable storage; the store is memory-backed for this session | `warning` at boot, once |
| `DV-OFFLINE-002` | mutation log at its bound; the write was refused | `error`, surfaced to the application |
| `DV-OFFLINE-003` | mutation permanently rejected by the server; moved to dead letters | `warning` |
| `DV-OFFLINE-004` | device clock skew beyond the configured tolerance | `warning`, once per session |
| `DV-OFFLINE-005` | offline model has no conflict strategy for a field type it merges | build `error` |
| `DV-OFFLINE-006` | local store schema behind the protocol; store rebuilt from the server | `info` |

`DV-OFFLINE-006` is the tie to Protocol Versioning and Client Compatibility:
the local store is a client-side copy of a shape, so when the protocol moves
past what the device holds, the store is rebuilt rather than migrated in place.
Rebuilding is cheap and always correct; migrating a device database through a
schema change nobody can inspect is neither.

## Connectivity is a signal, and so is the clock

Application code does not branch on connectivity, but it does *show* it — the
offline banner, the queued-writes count, the "last synced" line. That reading
is a signal like any other:

```dart
DV.Platform.network.status   // online | offline | metered
DV.Platform.network.since    // when it last changed
```

`DV.Platform.network` is built. `status` is `online`, `metered`, `offline`
or `unknown`, `since` is when it last changed, `changes` is the stream and
`watch(context)` rebuilds a widget -- and `canReachTheServer` is the question
most call sites are really asking, which is true on a metered connection and
true when nothing has reported.

`unknown` is separate from `online` for the same reason `metered` is separate
from `offline`: assuming online is how the first write on a train is
attempted, fails, and is reported as an error rather than queued. It is still
treated as reachable, because refusing to try on a target whose binding is
not registered would strand every one of them, and a write's own failure is
what proves the server is gone.

Reporting is the platform binding's job and is not in the barrel an
application imports. The browser binding is built: `navigator.onLine` with
the `online` and `offline` events, and, where Chromium has
`navigator.connection`, data-saver or anything below 4g reported as metered,
with its `change` event catching a phone moving between Wi-Fi and mobile
data -- which fires no online or offline event at all. The other targets have
no binding yet and report `unknown`.

The clock correction exists too, as `DVOfflineClock`.

A signal rather than a callback or a plugin, so a banner is a widget that
rebuilds and not a listener an application has to remember to dispose. Metered
is separate from offline because they call for different behaviour: a sync may
proceed on a metered connection and a video prefetch should not.

The clock is the other thing a disconnected device cannot trust. A kiosk that
has been offline for a week, or a phone whose owner changed the date, will
stamp its queued mutations with a time the server disagrees with — and
last-write-wins resolves conflicts by comparing exactly those stamps. The
device records the offset between its clock and the server's at each sync and
stamps mutations with corrected time, so an unsynced clock changes which write
wins. The uncorrected value stays available; it is what the device's own user
sees on screen.

## Deliberately absent

- **A second realtime or offline namespace.** Replay rides model sync and the
  queue machinery. There is no `DV.Offline`, `DVOfflineManager`, or offline
  event system.
- **Offline authorization decisions.** A device enforces what it was told when
  it last synced and never invents a permission; a write that needed a check
  the device could not make is queued and decided by the server.
- **Background replay with no app.** Replay happens when the application runs;
  what a platform allows in the background is the client-schedule question, and
  it is answered there.

---

# Mail and Notifications

Stability: `Contract` · Status: `Partial`

Data pushes that run Dart arrive through the generated `dartvelPushEntry` (*Application Entry*).

Dartvel provides an application notification layer, not just low-level device
notification APIs.

```dart
await DV.Notifications.mail.send(
  DVMailMessage(
    from: DVMailAddress('support@example.com'),
    to: [DVMailAddress(user.email)],
    subject: 'Welcome',
    text: 'Thanks for joining',
  ),
);

await DV.Notifications.send(
  user.id,
  DVNotificationMessage(
    title: 'Order shipped',
    body: 'Your order is on the way',
    channels: [
      DVNotificationChannel.email,
      DVNotificationChannel.push,
      DVNotificationChannel.inApp,
    ],
  ),
);
```

Mail:
- typed `DVMailMessage`, `DVMailAddress`, copies (`cc`), blind copies
  (`bcc`), a `replyTo` address, attachments (`DVMailAttachment`: a file name,
  its bytes and a media type taken from the name unless given), headers, tags,
  and priority. A blind copy is a recipient of the envelope only and is named
  in no header; an attachment's name with a control character, a quote or a
  path separator is refused when the attachment is made. Every provider
  carries all of them: Resend, SendGrid, Postmark and SES in their JSON,
  Mailgun as multipart form data when there is a file, and SMTP as a
  `multipart/mixed` message with each file in base64
- templates for text, HTML, and Markdown
- localized templates
- queued sending by default
- provider adapters for SMTP, SES, SendGrid, Mailgun, Postmark, Resend, and
  local/test
- delivery receipts and bounce/complaint webhooks as typed backend functions
- per-tenant sender identities and DKIM/SPF validation checks

Channels:
- email
- in-app
- database notifications
- push
- web push fallback
- SMS
- model sync

Push providers:
- Firebase Cloud Messaging for Android and supported Flutter targets
- APNS for Apple platforms
- Web Push for browsers and browser extensions
- Windows notification platform
- macOS notification platform
- Linux desktop notification portals where available
- Amazon/Tizen/webOS notification capabilities where available
- local/test provider

Runtime behavior:
- `DV.Notifications.send(...)` chooses channels from user preferences,
  notification defaults, and provider availability. Push is preferred where
  available.
- Push delivery falls back to Web Push when a browser/web target cannot use a
  native push provider.
- In-app notifications are model sync signals plus durable inbox records.
- Notification delivery is queued and retryable.
- Provider failures emit observability events and can fall back to secondary
  providers.
- Notification permissions are declared in `pubspec.yaml` and validated at
  build time.
- The `Notification` class exists as a DVModel.

Native push registration and delivery adapters must use generated FFI/ffigen or
JNI/jnigen bindings where native code is required. Browser push uses generated
web bindings. Dartvel must not use Flutter platform channels for these APIs.

### Push on Android and the web

Push is declared once, in `pubspec.yaml`, and each target is wired by the build:

```yaml
dartvel:
  push:
    web:
      vapidPublicKey: BNc...        # the public half; the private key is a Secret
    android:
      fcm:                          # the four values the Firebase console shows
        projectId: my-project
        appId: "1:1234567890:android:abc123"
        apiKey: AIza...
        senderId: "1234567890"
```

**Sending** is the server's. `FirebasePushProvider.fromSecrets()` reads the
service-account key file from the `FCM_SERVICE_ACCOUNT_JSON` secret (the JSON,
or its base64), signs the RS256 assertion and exchanges it for a short-lived
access token itself, caches it until a minute before it expires, and retries
once with a fresh token on a 401. The key is read through `DV.Secrets`, so it is
redacted from any log line, and is in no exception message. It sends to a
registration token, to a topic (`sendTopic`) or as a data-only message
(`sendData`), and FCM's error codes come back as `DVPushProviderException`:
`UNREGISTERED` is `isUnregisteredToken` (drop the token), `QUOTA_EXCEEDED`,
`UNAVAILABLE` and `INTERNAL` are `isRetryable`. `WebPushProvider.fromSecrets()`
reads `VAPID_PRIVATE_KEY` and `VAPID_SUBJECT`; `dartvel push vapid-keys` makes
the pair. Neither private credential is ever in `pubspec.yaml`, and the config
parser refuses one that is.

**Receiving** is the device's, through one provider for both targets:

```dart
final String? token = await PushNotifications.getToken();   // FCM token, or the
                                                            // browser subscription
await PushNotifications.requestPermission();                // from a tap, never at launch
PushNotifications.onMessage.listen((PushNotification note) { ... });
PushNotifications.onMessageOpenedApp.listen((PushNotification note) { ... });
```

The token is what `DVNotificationRoutes.pushTokens` takes on Android and
`.webPushSubscriptions` takes on the web. The permission prompt is the
application's to ask for from a user action: starting the provider asks for
nothing, because a browser stops showing the prompt after a few dismissals and a
site that spends the first one at load has spent its only chance.

On Android, `dartvel build android` writes a Java `FirebaseMessagingService`
and a bridge Dart polls over JNI, the manifest entry, the Gradle dependency and
the four string resources Firebase initialises from (so there is no
`google-services.json`, no Gradle plugin, and nothing to edit in the generated
`android/`); `POST_NOTIFICATIONS` is declared for you. Messages are kept in
`SharedPreferences` until Dart asks, so one that woke the process with no engine
running is not lost. FCM needs Google Play services: the Fire OS and Horizon OS
builds strip it. On the web, the one generated service worker, which web and
web-server share, carries the `push` and `notificationclick` handlers: a push
while a window is visible is handed to the page, otherwise a notification is
shown (the rule that keeps a browser from revoking the subscription), and a
click opens only a page of the same origin. Topics are FCM's; Web Push has none,
and `subscribeToTopic` there says so.

Notification features:
- user notification preferences
- quiet hours
- templates
- localization
- delivery receipts
- retries
- queued delivery
- provider fallback
- unsubscribe management
- notification inboxes
- topic subscriptions
- device token registration
- token rotation and revocation
- per-channel rate limits
- tenant-aware branding


## Mail arrives as well as leaves

A reply-to address that reaches a backend function closes the loop an
application opens every time it sends something a person would naturally answer
— a support thread, a ticket comment, an approval request.

```dart
@DVInboundMail(address: 'support+*@example.com')
Future<void> _supportReply(DVInboundMessage message) async { ... }
```

The wildcard is what makes it useful: the local part carries the thread it
belongs to, so a reply lands on the right record without parsing quoted text.
It is an ordinary backend function — the same request lifecycle, the same
policies, the same durable-work options — reached through a provider's inbound
webhook, whose signature is verified before the message is trusted. Attachments
go through File Storage's validation rather than being taken on trust, because
an inbound mailbox is an upload endpoint that anyone on the internet can reach.

Inbound mail is designed and not built. There is no `@DVInboundMail`
annotation or `DVInboundMessage` type yet.

---

# File Storage

Stability: `Contract` · Status: `Partial`

Unified API, supports:

- S3 and S3-compatible stores such as MinIO (`S3FileStorageAdapter`)
- Cloudflare R2, through the S3 adapter
- Azure Blob (`AzureBlobFileStorageAdapter`)
- Google Cloud Storage (`GcsFileStorageAdapter`)
- The filesystem this process is standing on (`DVLocalFileStorageAdapter`)
- In-memory blobs (`DVMemoryFileStorageAdapter`, the default)

Local is not a lesser case reached some other way. On a server it is that
server's disk; on a device it is the file manager — the directories the
application owns, and what it may read and write there. A bucket is one more
adapter behind the same calls. A key is a path inside the root and often
comes from a request, so one that climbs out of the root is refused: a `../`
in a key cannot read or overwrite anything else the process can reach. On the
web there is no such filesystem, and the adapter says so rather than being
absent, so code that names it compiles for every target. A `put` is atomic:
the bytes are written to a temporary file in the same directory, flushed, and
renamed over the target, so a reader, or a crash in the middle of a save,
finds the old file or the new one and never half of either; a save that fails
leaves the old file as it was and no temporary file behind. (A temporary file
a crash did leave, named `.<name>.<id>.dvtmp`, is not listed as a stored file.)

Each adapter puts, gets, deletes, checks and lists objects. In CI the Azure
adapter runs against Azurite and the GCS adapter against fake-gcs-server, and
the in-memory one keeps plain byte lists.

`DV.FileStorage.*`

```dart
await DV.FileStorage.put("avatar.png", bytes);
final bytes = await DV.FileStorage.get("avatar.png");
await DV.FileStorage.delete("avatar.png");
```

Streams, designed and not built:
```dart
await DV.FileStorage.putStream("avatar.png", bytesStream);
final bytesStream = await DV.FileStorage.getStream("avatar.png");
```

`DV.FileStorage` is the canonical surface, and `DV.BlobStorage` is an alias
for it. `DV.Storage` is a third name for the same storage, deprecated: it keeps
working and is removed in the next minor. The framework's own code calls the
canonical name, and a test fails if anything under `lib/` reaches for the
deprecated one, because a framework that calls its own deprecated name teaches
every reader to call it too.

File Storage stores bytes. Images are bytes with a width, a format and a
size that decides whether a page is fast, and what Dartvel does with them is
Media Pipeline, immediately below.


---


# Media Pipeline

Stability: `Draft` · Status: `Partial`

File Storage stores bytes. An application has images, and an image is not a
file: it has a width the page needs, a format the browser will accept, and a
size that decides whether the page is fast. Monitoring has carried a
performance diagnostic for uncompressed large model images since before
anything could fix one.

Half of this exists and ships today. That half is the web, and it is written
first so the rest reads as what is missing rather than as a plan with a gap in
the middle.

An image comes from one of five sources, and `DVBox.image` draws each:
`DVImage.network(url)`, `DVImage.asset(key)`, `DVImage.file(path)` (not on
the web), `DVImage.stored(key)` (bytes in `DV.FileStorage`) and
`DVImage.memory(bytes)` (bytes the application already holds: an app icon the
system handed over, a photo just taken, a chart drawn in memory). A memory
image is kept as a `data:` URI, so it serialises like the others, `.bytes`
reads it back, and a rebuild reuses the picture Flutter already decoded. Empty
bytes are refused.

## What ships: image variants on the web

`dartvel build web` writes every declared raster asset at each configured
width narrower than the image, and `DVImageView` asks for the one its slot
needs — its laid-out width times the device pixel ratio, snapped to the
configured set — so a phone downloads the 640 and not the 3840. This is
NextFaster's `srcset` behaviour, arrived at from the same measurement.

```yaml
dartvel:
  images:
    widths: [16, 32, 48, 64, 96, 128, 256, 384, 640, 750, 828, 1080, 1200, 1920, 2048, 3840]
    quality: 75
    remoteHosts: ['images.example.com', '*.cdn.example.com']
```

- A **static** build writes variants to `assets/_dartvel/img/<width>/<path>`
  at build time, because a static host cannot run anything.
- A **web-server** build also answers `/_dartvel/image?src=&w=&q=`, resizing on
  first request and caching the result. It negotiates format from the request's
  `Accept`: a PNG or WebP source is served as WebP to a browser that says it
  takes one.
- A link that preloads fetches the variant for the **visitor's** pixel ratio
  and puts it in Flutter's image cache under the provider the widget will ask
  for, so the page paints it on its first frame and downloads it once.
- The address is computed in one place (`DVImageVariants`), because the
  widget, the prefetch and the server have to agree on it byte for byte: a
  prefetch of a nearly-identical URL is a second download, not a cache hit.

What the endpoint refuses is most of what it does: a width outside the
configured set, a path that leaves the site by `..` or by a link, a host the
application did not allow, a redirect from an allowed host to one it did not,
and a source over 25 MB. An animated GIF is served as it is — resizing one
keeps the first frame, which is a silent way to break an image.

Variants are written in the source's own format on a static build, so there is
no AVIF anywhere and no WebP without a server. That is the honest edge of the
shipped half.

## What is designed: media on model fields

An uploaded image is the case the shipped half does not cover, because a build
cannot resize a file that did not exist when it ran.

```dart
@DVModel()
class _Product(
    String name,
    @DVModel.imageField(
      variants: <int>[256, 640, 1280],
      formats: <DVImageFormat>[DVImageFormat.webp, DVImageFormat.avif],
      maxBytes: 10 * 1024 * 1024,
    )
    DVImage cover,
);
```

On upload, variant generation is a durable job through `DV.Jobs` — the same
machinery as search indexing, for the same reason: an encode is CPU that a
request should not wait on. Generated widgets and server rendering pick the
variant the way they already do for assets, so the two halves converge on one
selection rule rather than two.

Validation happens before the bytes are stored, and it reads the bytes:

- The declared format is checked by **decoding**, never by the extension or the
  client's `Content-Type`. Both are supplied by whoever is uploading.
- Dimension and byte ceilings are declared and enforced at the same point — a
  decompression bomb is a small file with an enormous decoded size.
- A scan hook (`DVUploadScanner`) runs before the file becomes readable, so an
  application can put a malware scanner in the path. Dartvel ships no scanner
  and never will; what it ships is the place to put one, and the guarantee that
  nothing is served before it answers.

A stored image is addressed by a **signed** transformation URL. The declared
assets are covered by an allowlist because the build knows them; an uploaded
one is not in any list, so the width, the format and the expiry are signed and
the endpoint verifies before it does any work. Otherwise the resizer is an open
one, and an open resizer is somebody else's CPU budget.

## Local by default, provider by adapter

Resizing happens locally: the build does it, the server does it, and neither
needs an account, a per-image fee, or a network. An application that would
rather offload to an image provider configures an adapter, and **the adapter
replaces URL construction, not the pipeline** — the same `DVImageVariants`
call produces the provider's URL, so the widget, the prefetch and the server
keep agreeing with each other. A provider that forked that agreement would
reintroduce the double download this whole design exists to avoid.

## Off the web

No target resizes at runtime except a web server. A device ships the variants
the build wrote for its device profile, and a slot asking for a width the
build did not write uses the image itself — which is what the shipped web half
already does, applied to the targets that have no server to ask.

That rule is what makes the embedded targets work rather than a special case
for them: a webOS television has no `ffmpeg`, no spare CPU and no business
decoding a 4K JPEG to make a thumbnail.

## Video is out of scope for v1, and this is why

Video is thumbnail extraction plus transcode profiles, and both need an
encoder. An encoder is a 30–100 MB native dependency that every Dartvel
application would carry to get it by default, a transcode is minutes of CPU
rather than milliseconds, and no embedded target can run one at all. So:

- Dartvel bundles **no** encoder, in v1 or later.
- Video, when it lands, is a `DVVideoEncoder` adapter — a local `ffmpeg` the
  developer installed, or a provider — with thumbnail extraction and named
  transcode profiles declared on the field the way image variants are.
- A media field declaring video with no encoder adapter configured is a build
  error (`DV-MEDIA-007`) rather than an upload that silently stores an
  unplayable file.

## Diagnostics

| Code | Reason | Level |
|---|---|---|
| `DV-MEDIA-001` | an image could not be decoded at build; no variants were written | `warning` |
| `DV-MEDIA-002` | a variant was requested at a width outside the configured set; refused | `info` |
| `DV-MEDIA-003` | a remote image host is not allowed, or a redirect left the allowed host | `warning` |
| `DV-MEDIA-004` | an upload's decoded format or dimensions do not match what it declared; rejected | `warning` |
| `DV-MEDIA-005` | the upload scan hook refused a file; it was never served | `warning` |
| `DV-MEDIA-006` | a signed transformation URL failed verification or had expired | `warning` |
| `DV-MEDIA-007` | a media field declares video and no encoder adapter is configured | build `error` |

`DV-MEDIA-002` and `DV-MEDIA-003` describe refusals the shipped server already
makes, which it answers today with a 400 and a sentence; the codes name them so
`dartvel explain` can, and the rest are registered meanings for the designed
half. `docs/spec-status.json` records which is which.

## Signed URLs, and the placeholder before the bytes

Two things ride the signing machinery above rather than needing their own.

A **temporary signed URL for any route**, not only for a stored file. An
email-verification link, a password reset, a preview of an unpublished page,
a one-time download: each is a route plus an expiry plus a signature, and the
alternative every application writes is a token model with its own table, its
own cleanup job and its own replay bug.

```dart
final String link = DV.FileStorage.signedRoute(
  DVRoutes.verifyEmail(token: id),
  expires: const Duration(hours: 24),
  once: true,
);
```

`once: true` is the part worth having in the framework: a link that may be
followed a second time is the difference between a reset flow and an account
takeover, and single use needs a record the application would otherwise keep
itself.

A **placeholder before the bytes arrive**. The build already computes each
image's variants; it also records a handful of bytes -- a blurhash, or a tiny
encoded thumbnail -- that the generated widget paints while the real file
loads. It costs nothing at runtime because it is computed at build, and it is
what stops a page reflowing as images land. The client image cache keys on the
same address `DVImageVariants` computes, so a prefetched variant and a rendered
one are one download, not two.

## Documents are previewed, not only stored

A PDF or an office file uploaded to a model field gets the same treatment an
image does: a first-page render as its poster, generated by the same durable
job, so a list of attachments shows what they are. The renderer is an adapter
-- Dartvel bundles no office suite, for the reason it bundles no encoder -- and
a file type with no adapter is stored and listed by name, which is the honest
degradation rather than a broken thumbnail.

## Documents on screen

`package:dartvel_documents` opens a document and draws its pages: a PDF
through PDFium, which its build hook bundles for each target (pinned by
release and sha256, downloaded once and cached), and a presentation or office
file by converting it to PDF with LibreOffice where the machine has it.
`DVDocuments.open(path)` answers with a `DVDocument` -- `pageCount`,
`pageSize(i)`, `renderPage(i, width:)` -- and `DVDocumentPage(document:, page:)`
draws a page at the pixel size it is shown at. Where a document cannot open
(no PDFium build for the target, the web for now, a presentation with no
LibreOffice) it throws `DVDocumentUnavailable` with the reason, never a blank
page. It is a package an application opts into, so an app that shows no
documents carries no PDF engine. Verified on Linux x64; the other targets
bundle PDFium and are not yet run.

## Deliberately absent

- **A bundled encoder.** Covered above.
- **A second job system for media.** Variant generation is durable work like
  any other.
- **Runtime resizing off a web server.** The build writes what a device needs.
- **A scanner.** The hook exists; the scanner is the application's.
- **Image editing.** Cropping, filters and focal points are an editor's job,
  not a storage pipeline's.

---

# Media Playback and Capture

Stability: `Draft` · Status: `Partial`

Media Pipeline processes files; playback and capture use the box modes below.
The shared controllers are implemented, while native platform coverage varies
and is recorded in the matrix and `docs/spec-status.json`. Television playback
remains a goal: on webOS and Tizen the application often *is* a media player.

## A player is a box mode

Per the two-primitive rule, playback is not a third primitive:

```dart
DVBox.video(
  DVMediaSource.url('https://cdn.example.com/launch.m3u8'),
  poster: product.video.poster,        // Media Pipeline's generated poster
  captions: DVCaptions.track('en'),    // i18n keys, not baked pixels
  controls: DVMediaControls.standard,
).aspectRatio(16 / 9)

DVBox.audio(DVMediaSource.asset(DVAudio.chime))
```

The box owns size, modifiers, gestures and semantics as it always does; the
source owns what is played. Playback state is a signal, so a play button, a
scrubber and a "now playing" row in another window are three readers of one
value rather than three listeners to be kept in step:

```dart
final player = DVBox.video(source).controller;
player.position;     // DVSignal<Duration>
player.state;        // DVSignal<DVPlaybackState>
player.buffered;     // DVSignal<List<DVRange>>
await player.seek(Duration(seconds: 30));
```

Adaptive streaming (HLS and DASH) is the default for a remote source, because
a fixed-bitrate file is the wrong answer on every network a television or a
phone actually sits on.

A YouTube or Vimeo page link is not a file any player can open, so
`DVBox.video(DVMediaSource.url(link))` with one draws that site's own player
instead (Shipped): a Play button that is the box's accessible name and
tooltip, then the site's player in a `credentialless` embedded frame
(YouTube's no-cookie host, Vimeo with `dnt=1`), so a cross-origin isolated
wasm page can show it and no video data loads before the press. Off the web
the press opens the video's page. `dvHostedVideoOf(link)` reads the link
(`watch?v=`, `youtu.be`, `shorts`, `embed`, `live`, a `t=` start). A
controller cannot drive another site's player, so a box given a
`controller:` keeps the media player.

## A chart is a box mode

Charts follow the same rule: `DVBox.chart(DVChart.bars(title: ..., points:
[DVChartPoint('Nov', 12)], format: ...))` (Shipped: bars only). Every bar is
a semantics node named "label: value" under the chart's title, so the figures
are in the server-rendered document, found by Ctrl+F and read by a screen
reader; a chart with no points says so. Line, area and pie charts are not
built.

## What playback drags in with it

The unglamorous half, which is the half applications are judged on:

- **Background audio and lock-screen controls.** Declared, not improvised:
  `DVMediaSession` publishes title, artwork and position to the OS's now-playing
  surface, and the transport controls it shows are wired to the same controller.
  On Linux that surface is MPRIS (`org.mpris.MediaPlayer2` on the session bus,
  claimed while something plays), which GNOME's and KDE's media controls, the
  lock screen, `playerctl` and a headset's buttons read.
- **Picture-in-picture** where the platform has it, reported where it does not.
- **Casting** — AirPlay and Chromecast — as adapters, so a route can hand off
  to a device without the application knowing which protocol answered.
- **Television transport controls.** Remote-control play/pause/seek keys map to
  the controller by default. This is the one that decides whether an
  application feels native on a television, and leaving it to each application
  is how it gets forgotten on the platform that needs it most.
- **Captions are i18n**, carrying catalog keys rather than burned-in text, so
  they localize like every other string and can be read by accessibility.

## Capture

```dart
final recording = await DV.Platform.media.recordAudio(
  format: DVAudioFormat.aac,
  maxDuration: Duration(minutes: 5),
);
final clip = await DV.Platform.media.recordVideo(quality: DVVideoQuality.hd720);
```

Capture is a platform capability behind generated bindings like every other —
permission through the existing runtime permission flow, a typed refusal when
the person says no, and a capability report rather than an assumption. What
comes back is a `DVFile`, so it flows straight into Media Pipeline's upload
validation and variant generation without an intermediate format.

### Choosing a camera, and the screen

```dart
final List<DVCameraDevice> found = await DV.Platform.media.cameras();
DVBox.camera(lens: found.last.lens, device: found.last.id);
DVBox.camera(lens: .screen); // the display, shared like a camera
```

### What the Android manifest declares, and why

The Android build reads the code under `lib/` and declares a permission only
for what that code can do (Shipped, 3.50.11). Google Play shows every line of
the manifest against the application, asks about the sensitive ones and flags
components guarded by permissions only the system holds, so a permission the
framework adds "in case" is a question the application's author has to
answer for code they never wrote.

| Permission | Declared when |
|---|---|
| `CAMERA` | a camera box, `recordVideo(...)`, or `camera` in `dartvel.android.permissions` |
| `RECORD_AUDIO` | the code can record video: `recordVideo(...)`, or a camera box with `controls: .standard` (the default; it has a record button), or `microphone` declared. `controls: .photo` (shutter, lens, flash) and `controls: .none` do not |
| `USE_BIOMETRIC` | the code uses `DV.Biometrics`, or `biometrics` is declared. Without it `canAuthenticate()` answers false |
| `INTERNET` | a player (`DVBox.video`/`.audio`), or the release build's own setting |
| `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_MEDIA_PLAYBACK`, `WAKE_LOCK` and the media service | a player opts into background playback: `background: DVBackgroundPlayback.audio`, or a `DVMediaSession` (lock-screen controls). A sound played in the foreground gets none of them |
| `VIBRATE` | always: haptics is bound on every build and is a normal permission |

Never declared, and removed when a library merges them in: components guarded
by system-only permissions. androidx.profileinstaller's
`ProfileInstallReceiver` (guarded by `DUMP`, used only by adb and benchmark
tools) is removed from every build; media3's `BluetoothValidationActivity`
(guarded by `BLUETOOTH_PRIVILEGED`) is removed unless the application is a
background player, which is what that activity lists it to Bluetooth as.

```dart
DVBox.camera(controls: .photo, onPhoto: keep); // CAMERA, no RECORD_AUDIO
```

A desktop has several cameras of one kind -- two webcams, a capture card -- so
a lens is not enough to say which. `DVCameraDevice` names each by the id the
backend opens and the name the system gives it. `DVCameraLens.screen` is the
display: previewed, photographed and recorded through the same calls, asking
for the `screen` permission (on the web and Wayland, the system's own share
prompt). Switching lens never lands on the screen.

### Recording what the application draws

```dart
final program = DVWidgetRecorder(quality: .hd720);
DVBox.recorded(recorder: program, child: live);
await program.start();                       // a private MP4 on stop()
await program.start(streamTo: rtmpIngestUrl); // or live, over RTMP
```

The frames are the subtree's own pixels, so a video, a camera and the text
over them are recorded as composed. Encoding is the target's `DVFrameEncoder`,
reported in `DV.Platform.media.recordingCapabilities`; a target without one
refuses with `DVRecordingUnavailable`. Linux encodes through GStreamer
(`appsrc` into H.264, then MP4 or FLV over RTMP).

## DRM

DRM is adapters, labelled per target, and deliberately not a promise: Widevine
on Android and web, FairPlay on Apple platforms, PlayReady on Tizen and webOS,
each behind `DVDrmAdapter`. A target with no adapter configured refuses to play
protected content with a typed error rather than showing a black rectangle,
which is the failure mode every DRM integration actually produces.

Dartvel ships no licence server and brokers no keys. That is a commercial
relationship between the application and its content provider.

## Platform matrix

| Target | Playback | Background audio | PiP | Casting | Label |
|---|---|---|---|---|---|
| Android | generated Media3 player + JNI adapter; device run unverified | generated session/focus; device run unverified | not exposed | no | `Experimental` |
| iOS / macOS | no native player/camera backend yet | no | no | no | `Designed` |
| Web | `<video>`/`<audio>` via generated bindings, MSE for adaptive | media session | yes | Cast only | `Supported with limitations` |
| Linux | GStreamer, CPU-copied video frames | process audio focus only | no | no | `Supported with limitations` |
| Windows | no native backend yet | no | no | no | `Designed` |
| Tizen / webOS | vendor player through the embedder fork | yes | vendor-dependent | no | `Experimental` |
| eLinux | GStreamer through the embedder fork | n/a | no | no | `Experimental` |
| Terminal | poster and metadata only | no | no | no | `Unsupported` → poster |

The television rows are `Experimental` for the reason that decides every
television row in this specification: the embedder forks pin a Flutter the
vendor's player integration has not been verified against, and until
`docs/build-targets.md` records a run on a device, a table is a plan.

Android's Media3/CameraX Java is generated by `dartvel build` only where the
application uses media; removing those calls removes the generated classes,
dependencies and media manifest entries. The camera adapter uses the same
`DVCameraBackend` contract as Linux and web, including physical device ids.
It does not offer screen capture. Native event decoding accepts both the
Android batch schema and the proposed Apple schema, with seek generations
preserved. Decoder tests do not verify an Apple backend: neither AVPlayer nor
AVFoundation generation is implemented. Android hardware playback, camera,
background controls and audio focus still require device verification;
widget recording/streaming remains Linux-only. APK compilation evidence is
recorded separately in `docs/build-targets.md`.

## Diagnostics

| Code | Reason | Level |
|---|---|---|
| `DV-MEDIA-101` | adaptive source on a target with no streaming support; fell back to progressive | `info` |
| `DV-MEDIA-102` | protected content with no DRM adapter configured for this target | `error` |
| `DV-MEDIA-103` | background audio requested without the platform capability declared | `warning` |
| `DV-MEDIA-104` | capture permission refused by the person using the application | `info` |
| `DV-MEDIA-105` | a camera did not open (busy or not ready); trying again | `info` |

## Deliberately absent

- **A media server, a transcoder, or a licence server.** Adapters over what the
  platform and the provider supply; Media Pipeline does what processing there
  is, and it says where that stops.
- **A second player namespace.** `DVBox.video` / `DVBox.audio` and
  `DV.Platform.media`; no `DV.Player`, no `DV.Video`.
- **Editing.** Trimming, filters and composition are an application concern
  built on capture output, not a framework surface.

---

# Cache

Stability: `Contract` · Status: `Partial`

Unified cache layer. `DV.Cache` is four calls an application reads and
writes with, `get`, `set`, `has` and `delete`, the same from a page and from a
backend function. Everything else is a named option on those four:

```dart
await DV.Cache.set('greeting', 'hello', ttl: const Duration(hours: 1), tags: ['home']);
final String? greeting = await DV.Cache.get<String>('greeting');
final bool cached = await DV.Cache.has('greeting');

// Compute on a miss; callers asking at once share one compute.
final List<String>? names = await DV.Cache.get<List<String>>(
  'products:names',
  compute: fetchProductNames,
  ttl: const Duration(minutes: 10),
  tags: ['products'],
  staleFor: const Duration(minutes: 10), // optional: serve stale, refresh behind
);

await DV.Cache.delete('greeting');                   // a key
await DV.Cache.delete(const DVCacheTag('products')); // every key tagged products
await DV.Cache.delete(DVCache.all);                  // every key
```

The time to live is named everywhere. Every call takes what it acts on first
and positionally: `get(key)`, `set(key, value)`, `has(key)` and
`delete(target)`, where the target is a `String` key, a `DVCacheTag` (a const
value naming a tag) or `DVCache.all` (a const sentinel, the same on
`DV.Cache` and on a view from `withAdapter`). Dart has no union type, so
`delete` takes an `Object`: the targets that are not keys are a sealed
`DVCacheTarget`, and anything that is neither a `String` nor one of them is
an `ArgumentError` naming its type, dropping nothing. `ttl:`, `tags:` and `staleFor:` on a `get` apply to what `compute:`
stores, and without a `compute:` they are an `ArgumentError` rather than
ignored.

The lock, housekeeping, tag inspection and installing the configured store
are the framework's (`DVCacheRuntime`, not in the application barrel). Work
only one process may do is a schedule, whose occurrences are claimed once
across cron processes; unique jobs are designed and not built.

The store `DV.Cache` uses is configuration. An application never constructs
a Redis client, and names its default store in pubspec.yaml:

```yaml
dartvel:
  cache:
    store: redis          # memory (default) | database | redis | memcached
    url: ${REDIS_URL}     # redis and memcached; an environment variable
    prefix: "shop:"       # redis and memcached; default "dartvel:"
```

- In-Memory
- Database (the database the deployment shares, `DATABASE_URL`)
- Memcache
- Redis (Or Valkey)
- Distributed cache (`DVDistributedCacheAdapter`, through `withAdapter`; not
  yet a `store:`)

The configured store is the default. `DV.Cache.withAdapter(adapter)` switches
store in code, returning a `DVCacheView` with the same four calls and options.
Every call goes to that adapter, never to the default store, and tags and the
shared compute are kept per adapter:

```dart
final DVCacheView sessions = DV.Cache.withAdapter(
  await DVRedisCacheAdapter.connect(DV.Secrets.get('SESSIONS_REDIS_URL')),
);
await sessions.set('visitor:42', 'signed in', ttl: const Duration(hours: 8));
```

The build reads the block and refuses one it cannot honour; the generated
server opens the store before it serves, works or ticks anything, and refuses
to start when it cannot rather than falling back to a cache of its own -- a
process that believes it shares a cache while every instance keeps its own
takes locks that lock nothing. A shared store that can count also carries the
rate limit.

On a device memory is the default store: `dartvel.cache` configures the
server, and a device never opens it. A device switches store in code with
`withAdapter`, to any adapter its platform can run. Sharing a cache with the
server is planned and not built: a device adapter that calls a generated
backend cache endpoint, every `get`, `set`, `has` and `delete` checked against
a policy under `DV.Auth.authorization`, scoped to the tenant, and never caching
a sensitive value across users.

Caches are per client by default and automatically prefixed by Dartvel. A
backend/global cache shared across clients is the framework's
(`DVCacheRuntime.global`) and not an application call: nothing configures one
yet, and on a server `DV.Cache` already is the shared store `dartvel.cache`
names.

Supports:
- model query cache
- backend function cache
- page/data cache
- route cache
- cache tags
- stale-while-revalidate
- tenant-aware cache keys
- cache locks
- stampede protection
- generated invalidation from model writes

Rules:
- Cache keys are strongly typed where generated from models/functions.
- Model writes emit invalidation signals for affected model, relation, tenant,
  and custom tags.
- Backend functions can opt into caching with annotations or generated config.
- Page data cache must respect auth, tenant, locale, and policy context.
- Stale-while-revalidate returns stale data only when the policy/auth/tenant
  scope still matches.
- Cache locks prevent stampedes around expensive model queries and backend
  functions.
- Distributed providers must implement atomic compare-and-set or explicit
  lock APIs before Dartvel enables stampede protection.
- A url carrying a password is read from the environment, never written into
  pubspec.yaml.

CLI:

```bash
dartvel cache clear
dartvel cache revalidate users
dartvel cache inspect users:list
```

## Diagnostics

| Code | Reason | Level |
|---|---|---|
| `DV-CACHE-001` | `dartvel.cache` names a store, or a key, the store does not have | build `error` |
| `DV-CACHE-002` | `dartvel.cache.url` is missing, is not a url for the store, or asks for TLS the client does not have | build `error` |
| `DV-CACHE-003` | `dartvel.cache.url` has a password written into pubspec.yaml rather than read from an environment variable | build `error` |
| `DV-CACHE-004` | the cache store could not be opened at startup: its url variable is unset or unusable, or the server cannot be reached | `error` |
| `DV-CACHE-005` | `store: database` in a process that shares no database | `error` |

---

# Multi-tenancy

Stability: `Contract` · Status: `Partial`

- Opt-in per model with `@DVModel(tenantScoped: true)`, which adds the tenant
  column and filters every read
- Shared database or Schema per tenant or Database per tenant
- Automatic tenant resolution
- Automatic filtering

```dart
DV.currentTenant // alias for DV.Tenants.currentTenant
```

---

# SEO

Stability: `Contract` · Status: `Shipped`

Global defaults

```yaml
dartvel:
  seo:
```

Per-page SEO is provided by generated/class page metadata and applied by the
generated router through `DartvelSeo`.

Supports:
- OpenGraph
- Twitter
- Structured data and content schema
- Meta tags
- Link-preview cards

## Link-preview cards

Every public route unfurls as a 1200×630 card the build draws for it: the
app's logo and name small at the top left, the page title (less the site name)
as a large balanced headline sized to fit, the first sentence of the
description under it, and a screenshot of the page on the right, framed and
bleeding off the edge, in the app's own theme and fonts. On by default; the
picture is `og:image`/`twitter:image` with `og:image:width`, `og:image:height`
and `og:image:alt`, and `twitter:card` is `summary_large_image`.

The card is drawn by the running app (`DVSeoCardView`), not by a template in
the build: while the SSR-first capture has the route open in Chrome, the build
photographs the page at 1280×800, asks the app through its capture hook what
the page's card is, and has the app draw it over the page at 1200×630. So a
card is a Flutter widget, and an application can replace it with its own.

A card is an SEO setting and resolves like every other one. `dartvel.seo.card`
is the global value (`false`, or a map of `layout`, `scheme`, `headline`,
`subline`, `eyebrow`, `image`, `logo`, `background`, `foreground`, `accent`,
`font`, `headlineSize`, `padding`); `@DVPage(card: DVSeoCard(...))` or a page's
own `buildWebSeo` is the page's. They merge field by field through
`SeoProps.merge`: the page's value wins, an unset one is the global value, then
the built-in default. `@DVPage(image:)` (or `SeoProps.imageUrl` from the page)
replaces the card with the page's own picture; `DVSeoCard(enabled: false)`
draws none and the page uses `dartvel.seo.image`. A custom design is
`DVSeoCard(builder: fn)` for one page or `DVSeoCardView.template = fn` (in a
`@DVBoot`) for all, `fn` being `Widget Function(BuildContext, DVSeoCardContent)`.

Cards are written to `og/<route>.<hash>.png`, a new address whenever a card
changes, so an unfurler's cache of the old picture is never shown. A card is
cached with its route's capture, so an unchanged page is not drawn again. A
data model page uses its record's featured image when it has one; a
parameterised route on a web-server build, which nothing captures, falls back
to that or to `dartvel.seo.image`.


## Open Graph images are rendered, not uploaded

A model page's social image is generated from a template — the record's title,
its featured image, the site's theme tokens — and cached like any other
variant. An application that requires an editor to upload a 1200×630 image per
record gets one for the first ten and none after, and the pages with none are
the ones shared as a bare URL.

The 3D and scene sections already produce a build-time poster for exactly this
slot, so a model with a 3D field has its Open Graph image without a second
mechanism.

## Machine readers get a document too

Crawlers are no longer the only non-human readers. A build writes `llms.txt`
describing what the application is and which routes carry content worth
reading, alongside the sitemap it already writes and from the same route
index. Model pages expose their structured data as the same typed JSON the AI
section uses, so an agent reading the site and a model calling the application
through WebMCP see one description rather than two that drift.

This costs nothing to keep true — it is the route index and the model graph
rendered once more — and the alternative is a hand-written file that describes
last year's routes.
---

# PWA

Stability: `Draft` · Status: `Shipped`

- Enabled by default.

Automatic:
* Manifest
* Service Worker
* Offline support
* Install prompts
* Icons
* Background sync
* Permission handling
* Web capabilities where supported, exposed through `DV.Platform`

Repeat visits load from the device, and a release always applies:

* The worker keeps the app's code, every deferred part, the fonts, the
  renderer (also when it comes from gstatic, kept by its versioned URL) and
  whatever the first, uncontrolled visit downloaded, which the page reports
  to it. Pages are network first, with the offline route as the fallback.
* The page asks for its boot files with `?v=<build>`. Every preload of the app's code,
  the splash script's included, names the same `?v=<build>` URL the loader
  fetches, so each file downloads once; a link to the page already open does
  not prefetch it again. A page of a newer build
  than the worker's is answered from the network and the worker replaces
  itself; an open tab of the previous build keeps its own cache; a page of
  the worker's build is answered from the cache with no network.
* Precaching never fails an install, and a release copies every file whose
  content hash did not change instead of downloading it again.
* `dartvel.pwa.enabled: false` opts out; `dartvel.pwa.precacheRoutes` (25 by
  default, `true` for all) bounds what a first visit saves.

Web fonts are part of the same budget. `dartvel build web` and `web-server`
serve static faces from a variable font of the same design when it covers
them, drop families nothing names, subset text fonts to Latin, common symbols
and the app's own text, write WOFF2 under content-hashed names, and serve
Roboto from the site so the engine fetches nothing from fonts.gstatic.com
unless a reader types a character the fonts lack (`dartvel.web.fonts`).

---

# Feature Flags and Staged Rollout

Stability: `Draft` · Status: `Partial`

A flag is a decision the application ships without having made: whether the
new checkout is on, which recommender runs, how many rows a list loads. It
exists so the decision can change without a release — and, when something is
wrong at two in the morning, so it can change in seconds rather than in a
store review.

Flags are declared, typed and dated. A bag of remote strings is what this
replaces.

```dart
@DVFlags()
abstract class _Flags {
  /// The rewritten checkout. Kill switch for the payments team.
  @DVFlag(owner: 'payments', expires: '2026-12-01')
  static const bool newCheckout = false;

  @DVFlag(owner: 'search', expires: '2026-11-01')
  static const String recommender = 'baseline';

  @DVFlag(owner: 'feed', expires: '2027-02-01')
  static const int pageSize = 20;
}
```

Each field becomes a generated `DVFeatureFlag<T>` member of `Flags`, carrying
its key, default, owner and expiry. A widget reads one as a signal through its
context — `context.flag(Flags.newCheckout)` — so it rebuilds when the rules
change under it, and a flag composes with the rest of the state layer without
a second mechanism: `context.flag(Flags.newCheckout) & user.isStaff` is a
signal too. The context is what makes it a signal: a static member has no
element to subscribe, so `Flags.newCheckout` on its own is the flag's
description, not its live value.

The declaration class is never referenced by application code, which the
analyzer reports as an unused class with unused fields. No placement of an
annotation clears the unused-field warning, so this example draws warnings a
real project has to live with until the generator emits a reference the
analyzer can see. That is an open problem in this section, not a convention to
copy.

The value written in Dart is the **default compiled into the binary**, not a
placeholder. It is what the flag answers before anything has synced, and it is
what every fallback below falls back to, which is why it is written where the
reviewer of the pull request can see it.

Flags carry `bool`, `String`, `int`, `double` and declared enums. They do not
carry maps or JSON: a flag holding a structure is configuration, Configuration
is already declared elsewhere, and the two drift the moment one of them is
edited in a console.

## Where a flag is evaluated

**On the client, from rules the client has synced.** The alternative — asking
the backend for each flag and caching the answer — is simpler to draw and
fails the two cases that decide whether flags are usable at all: the first
frame after a cold launch, and a device with no network.

The backend publishes one `DVFlagRules` document per environment: every flag
the deployment knows, its rules, and a `rulesVersion`. It travels on the
channel model sync already uses and lands in the same local store, so flag
rules are present exactly when synced models are, and a client that can read
its own data can answer its own flags.

Evaluation is a pure function of the rule set and an evaluation context —
identity, tenant, organization role, app version, platform, locale, and any
attributes the application declares. Given the same two inputs, a client and
the backend reach the same answer, which is the property that makes
client-side evaluation safe to reason about.

A read resolves in this order:

1. a local override, in a debug build only;
2. the synced rule set;
3. the default compiled into the build.

## Offline

A flag always has an answer, and the answer never becomes an error.

With no rule set yet synced — first launch, air-gapped device, a store on the
declared memory-backed degradation of `DV-OFFLINE-001`, which loses its
contents at every cold start — every flag answers with its compiled default
and `DV-FLAGS-001` says so once.

With a rule set synced and the network gone, the rules stay in force. **Stale
rules are used, not discarded.** A kill switch that expires back to "on"
because nobody could reach the server is worse than one that is a day out of
date, and discarding rules on a staleness deadline would turn a disabled
feature back on for precisely the users who are hardest to reach. `flags.maxAge`
therefore reports rather than expires: past it, `DV-FLAGS-009` fires on each
resolve attempt and the old answers keep being given.

Flag rules are not user data and hold no mutation log. Nothing is written
offline and replayed, so none of the conflict strategies in Offline-First
Models apply to them; a flag changed on the server while a client was offline
simply takes effect at the next sync.

## Staged rollout

```dart
DVFlagRollout.percentage(25, by: DVFlagSubject.user)
DVFlagRollout.percentage(10, by: DVFlagSubject.tenant)
DVFlagRollout.percentage(5, by: DVFlagSubject.device)
```

A subject's bucket is the first eight bytes of `SHA-256("$flagKey:$subjectId")`
modulo 10,000, and the flag is on when the bucket is below the threshold.
Three consequences follow from that arithmetic and they are the reasons for
it: the same person gets the same answer on every device and after every
reinstall without anything being stored; two flags at ten percent do not pick
the same tenth of the population, because the flag key is inside the hash; and
raising 10 to 20 never drops anyone who was already in.

A rollout whose subject is absent at evaluation — `by: DVFlagSubject.user`
while nobody is signed in — holds the flag at its default and reports
`DV-FLAGS-005`. It does not roll a die. A flag that flickers between two
frames is a bug report nobody can reproduce.

Rules also target directly: an app-version range, a platform, a tenant, an
organization role, a locale, or a declared attribute. Targeting composes with
a rollout — a percentage *within* a targeted population.

By default a changed rule takes effect as soon as it syncs, because a kill
switch that waits for a relaunch has not switched anything off. A flag whose
mid-session flip would strand somebody halfway through a flow declares
`settle: DVFlagSettle.onNextLaunch`, and its value is then pinned for the
process.

## On the backend

A backend function reads the same generated accessor. The evaluation context
is the request's own — the authenticated identity, `DV.currentTenant`, the
calling client's version — and the rules are the deployment's, never stale.

Client and server can disagree for the length of one sync, and the
specification says which wins rather than pretending they cannot: **the
client's answer decides what the client shows, the server's decides what the
server does.** Anything guarded on both sides must tolerate a client that is
briefly ahead or behind. When a disagreement is not tolerable — a flag gating
who may be charged — the guard belongs on the server and the client should
ask, which is a backend function and a `@DVPolicy`, not a flag.

A flag is never an authorization decision. Hiding a button is presentation;
who may act stays in `@DVPolicy`.

## Flags and OTA Updates

OTA Updates stages a *binary*: which code a device runs, gated on crash and
health signals. A flag stages *behaviour inside* a binary that every device
already has. The flag is the faster of the two by a wide margin — no patch to
download, no store, no restart — so a kill switch is the first response to an
incident and a rollback is the second.

The same health gates read both. A rollout whose cohort's crash rate crosses
the declared threshold is held, and `dartvel flags off` is what the gate
calls.

## Exposure

An exposure is recorded the first time a flag is resolved for a given
evaluation context in a session, as the Product Analytics event
`dartvel.flag_exposed` carrying the flag key, the value served, and the
`rulesVersion` that served it. Once per session, not per read: a flag read in
a build method would otherwise produce an event per frame.

Exposure is an analytics event and obeys consent like any other. Where consent
for the declared category is withheld, nothing is recorded and `DV-FLAGS-007`
reports the omission, because an experiment missing exposures from everyone
who refused tracking has a biased result, and the bias is invisible unless
something says it is there.

Dartvel assigns the cohort and records the exposure. It does not compute
significance; the events land in Product Analytics like the rest.

## Overrides

```bash
dartvel flags override newCheckout --on
dartvel flags override --clear
```

Overrides are for development and tests, are stored locally, and are compiled
out of release builds — a release binary has no code path that reads one. A
debug build running with an override in force reports `DV-FLAGS-008` at each
resolve, so a "it works on my machine" that is really "my override is on" is
visible in the log rather than in a post-mortem.

In tests, `DVFlags.withOverrides({...}, () async { ... })` scopes overrides to
the callback, and a test's flags never leak into the next one.

The scoped override and `DVFlags.setDebugOverride`, a process override in a
debug build, are built. `dartvel flags override` and overrides stored on disk
are not.

## CLI


```bash
dartvel flags list                       # every declared flag, rule and owner
dartvel flags status newCheckout
dartvel flags set newCheckout --on --environment production
dartvel flags rollout newCheckout --percentage 25 --by user
dartvel flags off newCheckout            # the kill switch, one word
dartvel flags prune                      # flags past their expiry
```

`list` and `prune` are built. `status`, `set`, `rollout` and `off` do not exist
yet. They need a published rule set per environment to change, and nothing
publishes `DVFlagRules` yet.

Flags are debt with an owner and a date on them. `expires:` is required, the
build warns past it with `DV-FLAGS-004`, and `dartvel flags prune` lists what
is due for deletion — with the code paths each flag still guards, from the
project graph.

## Studio

Studio shows each flag, who owns it, the rule in force per environment, the
rollout and its bucket count, and exposures over time. A rule changed in
Studio is a model write like any other, so Record History answers who turned
what off at 02:00 without a second audit trail.

What is built is a flags view for the running app (`DVStudioScreen(flags:)`).
It lists declared flags with type, owner, expiry, default and rule count,
explains who gets what and which rule decided, and applies a confirmed rule
change to that app only. It cannot publish to an environment and shows no
exposures over time.

## Diagnostics

| Code | Reason | Level |
|---|---|---|
| `DV-FLAGS-001` | no rule set has synced; flags answered with the defaults compiled into the build | `info` |
| `DV-FLAGS-002` | the synced rule set names a flag this build does not declare | `warning` |
| `DV-FLAGS-003` | the rule set is newer than this build understands; unreadable rules were skipped | `warning` |
| `DV-FLAGS-004` | a flag is past its declared expiry | `warning` |
| `DV-FLAGS-005` | a percentage rollout was evaluated with no subject identifier; the flag held its default | `error` |
| `DV-FLAGS-006` | a rule's value type differs from the flag's declared type; the flag held its default | `error` |
| `DV-FLAGS-007` | exposure not recorded: consent was withheld for the declared analytics category | `info` |
| `DV-FLAGS-008` | a local override is in force; this build is not answering from the rules | `warning` |
| `DV-FLAGS-009` | the rule set is older than `flags.maxAge` and is still in use | `warning` |

## Values, not only switches

A flag answers yes or no. A good deal of what ships beside flags is not a
switch — a page size, a retry budget, a banner's text, a JSON shape a client
reads — and an application with flags but no typed values grows a second
mechanism for those, usually a table somebody edits by hand.

```dart
context.flag(Flags.checkoutV2)     // bool
context.flag(Flags.pageSize)       // int
context.flag(Flags.supportHours)   // String
context.flag(Flags.pricingTiers)   // a typed JSON shape
```

There is no separate `DV.Config`: a value is a flag whose type is not `bool`,
declared in the same `@DVFlags` class and read the same way.

Declared, typed, owned, dated and targeted by exactly the machinery above, so
a value takes the same tenant, platform and percentage rules a flag does, is
read through the same offline-safe path, and is pruned by the same staleness
diagnostic. A typo is a compile error for the same reason.

This is not the console-edited key-value service the next section rules out.
The distinction is where the schema lives: a declared value has a type the
build knows and a Dart accessor the analyzer checks, and a change to it is a
change to a file somebody reviews. A service where a string appears because
somebody typed it into a box is the thing that makes the flag layer optional,
and it stays out.

## Deliberately absent

- **A remote configuration service.** Typed values are declared above and are
  part of this layer. What stays out is the other thing that wears the name: an
  untyped key-value store edited in a console, where a value exists because
  somebody typed it into a box. That is what would make the flag layer
  optional, and the difference is whether the schema is in the repository.
- **A per-read network call.** Every design that fetches a flag on demand has
  a story for the offline case, and the story is always a timeout in front of
  a frame.
- **Random assignment.** Bucketing is a hash of a stable identifier, so
  nothing is stored, nothing needs migrating, and nobody is reassigned by a
  reinstall.
- **A statistics engine.** Assignment and exposure are Dartvel's; reading the
  result is Product Analytics' and, past that, the reader's own tooling.
- **Flags that change schema, policy or pricing.** Schema Evolution, `@DVPolicy`
  and Billing each have an owner, and a flag that could silently overrule one
  of them would make all three unreadable.

---

# OTA Updates

Stability: `Contract` · Status: `Partial`

Dartvel patches Flutter code over the air with Shorebird's updater. The
releases and patches can live in two places. Shorebird's own service is one.
The other is a patch source the project hosts itself, which needs no Shorebird
account and costs nothing: the `dartvel build web-server` binary serves it when
`shorebird.yaml`'s `base_url` names that server.

```bash
dartvel updates release --patch-source https://app.example.com
dartvel updates patch --patch-source https://app.example.com --channel beta
dartvel updates rollback --patch-source https://app.example.com \
  --release-version 1.4.0 --patch-number 3
```

Without `--patch-source` the three commands run the `shorebird` CLI against
Shorebird's service, for Android and iOS by default, and `--dry-run` prints
the `shorebird` command instead. `dartvel updates push` is an alias for
`patch`. Arguments after `--` go to the build.

With `--patch-source`, `release` and `patch` build with Shorebird's Flutter at
the project's own Flutter version (installed after a prompt, or unattended in
CI) and publish into the patch source. The value is either the server's URL,
with `DARTVEL_UPDATES_TOKEN` set to the token the server was started with, or
a directory a patch source is served from. The commands refuse before
publishing anything when:

- the patch has no release made here, or was built by another engine than its
  release
- the URL is given without a token
- `shorebird.yaml` names Shorebird's service
- the pubspec does not bundle `shorebird.yaml`
- the release's Android manifest has no `INTERNET` permission

`--patch-source` is Android only today. The server side publishes and rolls
back only when it was started with `DARTVEL_UPDATES_TOKEN` and the request
carries it; devices check without one. Dartvel Cloud runs the same patch
source per project for teams that do not want to host it.

Runtime surface:

```dart
final update = await DV.Updates.check();
if (update.available) {
  await DV.Updates.apply();
}

// also: DV.Updates.lockVersion(), DV.Updates.unlockVersion(),
// DV.Updates.skipImmediateNextVersion(), DV.Updates.rollback()
```

The generated runtime registers `updates.check`, `updates.apply` and
`updates.rollback` against the Shorebird updater's C API over FFI, looked up in
the process on Android and iOS. `apply` installs the patch for the next
launch. On an engine without the updater nothing is registered, and
`DV.Updates.check()` throws with the reason. Dartvel does not use Flutter
platform channels for OTA APIs.

`check()` makes one decision from every rule that has a say, and names the
rule that held an update back (`DVUpdateHold`): the channel's offer, this
device's bucket in a staged rollout (`DVUpdates.identifyDevice`), a pinned
version, a skipped version, and a kiosk's maintenance window. A required update
(a minimum supported version) skips the rollout, the window and the skip.

Page documents from Dartvel Studio travel as data in a `DVPageBundle`, applied
with `applyPages`, and need none of the Shorebird machinery.

## Built and verified

The OTA updates workflow releases and patches the example into its running
web-server binary, and on an Android emulator the release checks and applies
through `DV.Updates` and is running the patch after a relaunch.

A patch applied on iOS has not been verified. CI checks that a Shorebird iOS
device release exports the updater symbols and carries `shorebird.yaml`.
The only iOS device a runner has is a simulator, and the updater runs only in
release, which simulators do not build. `--patch-source` for iOS is refused
because a Shorebird iOS patch has to be linked against the release snapshot
before it is diffed, and that step is not built.

## Designed

Supports, as the contract:
- channels (built)
- staged rollouts (built)
- forced update prompts
- minimum supported app versions (built as `required`)
- rollback (built)
- update health checks
- release notes
- environment targeting
- CI integration
- patch provenance metadata
- crash/health rollback gates
- tenant or cohort targeting where allowed by the store/runtime
- offline update state reporting
- generated update UI primitives built from `DVBox` and `DVText`

Server-side code is versioned separately from client OTA patches. A release/tag
must still create a matching backup branch.

Release safety, designed and not built yet:
- `dartvel updates patch` refuses to run from a dirty worktree unless
  `--allow-dirty` is passed.
- every OTA patch records the Git commit SHA, Dartvel version, Flutter version,
  Shorebird version, and target channel
- release/tag publishing must create the matching backup branch before or
  immediately after the tag/release is pushed
- if the intended tag already exists, Dartvel increments the patch version and
  creates a new tag/release/backup branch instead of reusing the old name

---

# Protocol Versioning and Client Compatibility

Stability: `Draft` · Status: `Partial`

The backend deploys daily; installed binaries live for weeks. Migrations handle
schema change on the server, OTA handles code change on the client, and neither
answers the question between them: what happens when a three-week-old binary
calls today's backend. On mobile that is not an edge case, it is the permanent
condition — the framework does not decide when people update — and with no
answer here the problem lands on every application team separately, which is
the situation Dartvel exists to end.

## The protocol version

Every build embeds a **protocol version**: an integer over the shapes a client
and a backend must agree on — model fields and their types, backend function
signatures, and the sync schema. It is derived from the project graph, so it
moves when the contract moves and not when anything else does. Most releases do
not touch it. Renaming a field, narrowing a type, or adding a required argument
does.

```json
{ "protocol": 7, "shape": "3f2ad9c1", "released": "2026-09-12" }
```

`shape` is the digest of the contract the integer stands for, and the build
compares the two: a change that alters the shape without incrementing the
integer fails the build (`DV-PROTO-001`) rather than shipping two different
contracts under one number. The lockfile is committed, so the history of the
protocol is in the repository next to the code that changed it.

## The window

The backend declares how far back it serves:

```yaml
dartvel:
  protocol:
    window: 3          # this version plus three previous
    minimumAge: 90d    # and never narrower than this
```

The default is three protocol versions or 90 days, whichever is **longer**.
Two numbers rather than one because either alone is wrong on a real schedule:
a team that ships weekly would strand a month-old install with three versions,
and a team that ships twice a year would carry adapters nobody needs with 90
days. The window is a floor, not a policy — what actually gates a deploy is the
client histogram below.

Serving a windowed version needs serialization adapters between it and the
current shape. They are **generated at build, for every version in the window**,
from the same schema diffs that produce migrations. Not lazily, per observed
client version: a lazy adapter is generated on a production server, in response
to a request from a stale client, along a path no test ever ran — and Dartvel
generates at build everywhere else for the same reason. The set is bounded by
the window, the diff already exists, and a generated adapter can be read in
review before it runs.

## Handshake

```dart
switch (await DV.Protocol.handshake()) {
  case DVProtocolResult.compatible:
    break;
  case DVProtocolResult.degraded:
    break;                       // typed, reported, and already applied
  case DVProtocolResult.upgradeRequired:
    break;                       // generated upgrade flow
}
```

The handshake runs before the first call a page makes, and its result is a
signal (`DV.Protocol.state`) so a page can show what it means rather than
discovering it through a failure.

**`degraded` may only hide what the old client never knew.** Without an
explicit opt-in, an adapter may:

- omit a field the old client's shape does not contain
- supply the server-side default for a new optional argument the old client
  does not send
- map a new enum member to the fallback member that enum declares — and where
  it declares none, this is `upgradeRequired`, not a guess
- serve a model, route, or function the old client never calls

It may not, without opt-in, change the meaning of anything the old client
already understands: no narrowing a type, no dropping a field the old shape
requires, no changing units or semantics in place, no rename without an alias,
and no loosening of authorization or validation. The line is that a degraded
response must still be *true* in the old client's vocabulary. Anything lossy is
a declared adapter, reviewed like any other code.

## Upgrading

Falling outside the window fires `DV.Upgrade.required`. Dartvel tries OTA first
— a patch that lands is an upgrade nobody had to visit a store for — and routes
to the generated upgrade page only when OTA cannot close the gap, which is the
case whenever the protocol change came with native code. The page is built from
`DVBox` and `DVText` like every other generated page, and an application may
replace it.

## The deploy gate

```bash
dartvel compatibility-check --against production
```

The candidate build's protocol is compared with the live client histogram from
monitoring — which versions are actually calling, and how much traffic each
carries. The deploy is refused when a version outside the candidate's window
still accounts for more than `protocol.strandThreshold` of sessions over the
last seven days (default `0.5%`). An override exists, takes an explicit flag,
and is logged with the histogram it overrode; stranding users is sometimes the
right call and is never a quiet one.

Monitoring does not record sessions per protocol version yet, so today the
histogram is an export passed with `--histogram <file>`, and without one the
check refuses rather than passes. The override is `--override <reason>`,
appended with the histogram to `.dartvel/compatibility-overrides.jsonl`. Run
without `--against`, the command checks what the build alone can: that a
protocol is recorded, that the lockfile was not edited by hand, and that every
version in the window can be served (`DV-PROTO-004`, `DV-PROTO-006`).

This is the same discipline as the migration gate in Schema Evolution, applied
to the other artifact, and the two are sequenced: a contract-breaking change
expands the schema and raises the protocol in one release, and contracts only
after the window has moved past the clients that read the old shape.

## Diagnostics

| Code | Reason | Level |
|---|---|---|
| `DV-PROTO-001` | contract shape changed without incrementing the protocol version | build `error` |
| `DV-PROTO-002` | a client outside the window called; upgrade required | `info`, per session |
| `DV-PROTO-003` | response degraded for a windowed client | `debug` |
| `DV-PROTO-004` | a lossy adaptation was requested with no declared adapter | build `error` |
| `DV-PROTO-005` | deploy would strand clients above the threshold | gate `error` |
| `DV-PROTO-006` | enum member added with no declared fallback, narrowing the window | `warning` (analyze) |

## Deliberately absent

- **Negotiation of arbitrary shapes at runtime.** The window is a declared,
  generated, reviewable set. A server that reshapes itself per caller is a
  server nobody can reason about.
- **A second transport or envelope.** The handshake rides the generated client
  and the existing sync transport.
- **Version pinning by the client.** A client states what it is; the backend
  decides what it serves.

---

# AI

Stability: `Contract` · Status: `Partial`

First-class.

Providers:
- OpenAI
- Claude
- Gemini
- OpenRouter
- Llama/Ollama

Features
- Chat
- Embeddings (retrieval over the application's own models is Semantic Search
  and Embeddings)
- Agents
- MCP, both directions: `DVMcpServer` exposes the registered AI tools to an
  MCP client, and `DVMcpClient.adoptTools()` registers an external
  server's tools so `DV.AI` calls them like its own
- Transcription
- Structured outputs
- AI-native diagnostics
- AI project context
- Function and tool calling with `@DVAITool(description: ...)`. Tools are
  explicit opt-in by default; ordinary `@DVBackendFunction` functions are not
  exposed as AI tools unless a project-level config enables that behavior.

Tool generation:
- `dartvel build` and `dartvel routes` generate typed AI tool metadata inside
  the Dartvel client output.
- Apps import only `package:dartvel_client/dartvel_client.dart`; the generated
  barrel exports `dartvelAITools`. Do not import generated sibling files
  directly from application code.
- `dartvelAITools` is a typed `List<DVAIToolEntry>` containing the tool name,
  description, source import URI, and file path.
- Projects may set `dartvel.ai.exposeBackendFunctionsAsTools: true` in
  `pubspec.yaml` to expose backend functions as tools. Add `@DVAIHidden()` to
  a backend function that must remain private under that mode.

## A tool that spends money asks first

A tool may declare that it needs confirmation before it runs:

```dart
@DVAITool(description: 'Issue a refund', approval: DVToolApproval.required)
```

The approval is a **typed pause in the agent loop**, not a callback the
application has to remember to install: the loop stops carrying the tool, its
arguments and the reason, and resumes only when something resolves it — the
application, or Studio. An agent that can move money or mutate data without this
is a liability, and a framework that offers agents and not this is offering the
liability.

A tool invoked without its required approval is `DV-AI-010`, and it is an error
rather than a prompt, because a loop that asked at that point would be asking
after the decision was made.

## A hundred tools is not a hundred tool descriptions

`DVMcpServer` advertises a **searchable catalog** rather than the whole tool
list. A project with a hundred backend functions exposed as tools should not
spend its context window on `tools/list` before the first question is asked.

Dartvel can do this from what it already has: the project graph holds every
tool's name, description, inputs and owning module, so the catalog is a graph
query rather than a second index to keep current. A catalog query that cannot be
satisfied is `DV-AI-011`, which names what was searched rather than answering
with nothing.

## Middleware applies per step, not per request

An agent loop runs several generations, and the thing worth intercepting is a
step: what was asked, what the model answered, which tool it chose. This uses
the middleware primitive *Middleware* already defines, applied per generation
step. There is no second middleware concept.

## The two calls nobody should hand-roll

Typed classification and summarization helpers over the existing provider
surface, so the most common two uses of a language model are not a prompt string
in application code that drifts from the one beside it.

Framework tools are a separate registry from application tools, and the
separation is load-bearing rather than tidy:

- `dartvel mcp` serves Dartvel's own tools — the inspectors over the project
  graph, migration planning, doctor, and build validation — to a coding agent
  working on the application.
- `DVMcpServer` serves the application's tools, the ones `DV.AI.registerTool`
  and `@DVAITool` declare, to whatever the application exposes them to.

Framework tools must never enter the process-global tool registry. Application
AI tool exposure is explicit opt-in with `@DVAIHidden()` as the escape, and a
framework surface that let itself be adopted into that registry would make an
agent building the app indistinguishable from an agent the app serves to its
users — one of which can read the project's schema. The same redaction rule
applies to both: a `@DVModel.sensitiveField()` is described, never valued.

Agent-produced code has no privileged path. It passes the same typed
validation as hand-written code and carries the same provenance in source
mappings, so `dartvel inspect generated` can say what produced a given line
regardless of who asked for it.

Tool calls:
```dart
DV.AI.registerTool('sumLedger', (input) {
  final left = input['left'];
  final right = input['right'];
  if (left is! DVJsonNumber || right is! DVJsonNumber) {
    throw ArgumentError('sumLedger requires numeric left and right.');
  }
  return DVJsonNumber(left.value + right.value);
});

final result = await DV.AI.callTool('sumLedger', const {
  'left': DVJsonNumber(2),
  'right': DVJsonNumber(3),
});
```

Tool handlers use `DVJsonObject` and `DVJsonValue` (`DVJsonString`,
`DVJsonNumber`, `DVJsonBool`, `DVJsonList`, `DVJsonMap`, `DVJsonNull`) rather
than loose dynamic maps. The same metadata can map to platform equivalents such
as Android App Functions while remaining available to Dartvel-native AI and
WebMCP.

Structured outputs, transcription, and agents use the same typed JSON model:
```dart
final structured = await DV.AI.structuredOutput(
  'Summarize this ledger',
  const <String, DVJsonValue>{'summary': DVJsonString('string')},
);

final transcript = await DV.AI.transcribe(
  audioBytes,
  mimeType: 'audio/mpeg',
  language: 'en',
);

final agentResult = await DV.AI.runAgent(
  const DVAIAgentRequest(
    goal: 'Reconcile the ledger',
    context: <String, DVJsonValue>{
      'left': DVJsonNumber(4),
      'right': DVJsonNumber(6),
    },
    tools: <String>['sumLedger'],
  ),
);
```

`DVAIAdapter` providers implement chat, embeddings, typed structured output,
transcription, and agent execution. The local adapter provides deterministic
testable behavior so tests do not pass through ignored or empty AI paths.

## Diagnostics

| Code | Reason | Level |
|---|---|---|
| `DV-AI-010` | a tool was invoked without the approval it requires | `error` |
| `DV-AI-011` | a tool catalog query could not be satisfied | `error` |

---

# AI Operations

Stability: `Draft` · Status: `Partial`

The AI section wires intelligence into an application. This is what happens to
that feature after it ships: the prompt changes and nobody can say what it used
to be, one tenant's usage costs more than their subscription, the same question
is answered from scratch a thousand times a day, a provider has an outage at
four in the afternoon, and nobody can tell whether last week's version was
better than this week's.

Every one of those has an answer elsewhere in Dartvel — versioned documents,
meters, cache tags, typed degradation, golden tests — and this section is
those answers pointed at AI features rather than a new set of machinery.

## A prompt is a versioned asset

```dart
@DVPrompt(id: 'ticket.summary', version: 4)
const ticketSummary = DVPromptTemplate(
  system: 'Summarize the ticket for a support agent.',
  input: <String, Type>{'body': String, 'status': String},
  output: TicketSummary,
);
```

Prompts live in the repository, typed on both sides, so a change to one is a
diff in a pull request rather than a field somebody edited in a console at
half past five. Editing a prompt without incrementing its version is a build
error (`DV-AIOPS-006`): a prompt whose version did not move cannot be told
apart from the one an eval was scored against.

They also travel like page documents, and for the same reason — a wording fix
should not need a store release:

- A **stored** prompt version overrides the compiled one, and deleting the
  stored version restores the compiled one, so an edit is always revertible.
- `dartvel updates patch` ships prompt versions in the same `DVPageBundle`
  machinery that ships pages.
- A rollback ships the previous version rather than inverting the change.
- A stored version with no counterpart in the repository is reported
  (`DV-AIOPS-001`), because the next deploy would silently revert it. Studio
  exports it back to source; that is the fix, not a warning to live with.

The repository is the source of truth. The store is how a change gets out
quickly, exactly as it is for pages.

## Budgets, and what happens at the end of one

Per-feature and per-tenant token budgets are meters from Usage Metering and
Quotas — AI is not a second accounting system — and a feature declares what it
does when one runs out:

```dart
@DVAIFeature(
  budget: DVMeterRef.tenant('aiTokens'),
  fallback: <DVAIFallback>[
    DVAIFallback.model('claude-haiku-4-5'),
    DVAIFallback.degrade,
  ],
)
```

**The default at exhaustion is to refuse, not to quietly use a cheaper
model.** A degraded answer is indistinguishable from a good one to the person
reading it, and an application that silently drops to a smaller model gets
worse without anybody being able to say when. Every step down a declared
fallback chain is reported (`DV-AIOPS-003`), the degrade step is a typed state
the UI renders rather than an exception in a log, and a provider failure with
no declared fallback makes the feature unavailable and says so
(`DV-AIOPS-004`).

The chain answers provider outages as well as budgets, which is the same
problem seen from the other side: something is not available and the
application has to behave predictably.

## Caching

An AI response is cached under the prompt version, the model, and a hash of
the resolved input, with the tags the Cache section already defines:

```dart
@DVAIFeature(cache: DVCache.tags(<String>['ticket:{id}']))
```

The prompt version is part of the key, so shipping version 5 does not serve
version 4's answers, and `DV.Cache.delete(const DVCacheTag('ticket:42'))` drops what a
changed ticket made stale. There is no AI-specific cache.

## What a feature is allowed to see

```dart
@DVAIFeature(context: <Type>[Ticket, Customer])
```

The manifest is enforced, not documentation: a feature reads the models it
names and nothing else, `@DVModel.sensitiveField()` exclusion applies inside
those, and naming a model or field the caller's policy forbids is a build
error (`DV-AIOPS-005`). This extends the rule the AI section already states
for tools — a sensitive field is described, never valued — to everything that
reaches a prompt, including retrieved rows from Semantic Search and
Embeddings.

## Evaluation

```bash
dartvel ai eval --feature ticket.summary
```

Golden transcripts are the gate, and a rubric model is a signal. A transcript
is deterministic, costs nothing to compare, and fails for a reason a reader
can see; a rubric scored by a language model makes the build depend on a third
party's model version, so its score is recorded beside the run and never
decides it. A release gate below the declared threshold refuses the deploy
(`DV-AIOPS-007`) the way the compatibility check does.

Evals run against the local adapter's deterministic behaviour in CI and
against the real provider on demand, because a feature that only passes
against a fake has proven that the fake agrees with it.

## Evaluating Dartvel itself

The same command, pointed the other way:

```bash
dartvel ai eval                 # every declared feature in this application
dartvel ai eval --feature X     # one of them
dartvel ai eval --framework     # the golden paths, scored against a coding agent
```

Dartvel is meant to be a framework an agent can build with — that claim runs
through the whole AI section, the project graph, `dartvel mcp` and the
provenance in source mappings — and a claim like that is worth exactly as much
as the measurement behind it. `--framework` runs the golden-path scenarios
against a coding agent and scores them: define a model, add a backend
function, migrate the schema, build for a target, fix the error the build
reported.

**A scenario passes when the project builds and its generated tests pass.**
The outcome is machine-checkable, for the same reason a rubric does not gate
an application feature: the moment a model's opinion decides the result, a
regression in the framework is indistinguishable from a change in the model.

Runs are recorded per agent and per Dartvel version, and the artifact is the
**trend**, not a single number. A scenario that took one step in 0.5.0 and
four in 0.6.0 says a surface got harder to use — which is the only way a
framework finds that out short of a user complaining, since the people who
built it can no longer read it fresh.

It is deliberately not part of the ordinary test gate. It depends on a third
party's model version and on a network, and a suite with either in it stops
being a gate and becomes a source of flakes to re-run. It runs on a schedule
and when a surface changes on purpose.

This is distinct from `--feature`, which scores what an application's own AI
features produce. One measures the framework; the other measures what somebody
built with it.

## Diagnostics

| Code | Reason | Level |
|---|---|---|
| `DV-AIOPS-001` | a stored prompt version has no counterpart in the repository; the next deploy reverts it | `warning` |
| `DV-AIOPS-002` | feature over its token budget; the declared behaviour was taken | `warning` |
| `DV-AIOPS-003` | a fallback step was taken (provider outage, budget, or refusal) | `info` |
| `DV-AIOPS-004` | provider failed and no fallback is declared; the feature is unavailable | `error` |
| `DV-AIOPS-005` | a context manifest names a model or field the policy forbids | build `error` |
| `DV-AIOPS-006` | a prompt changed without incrementing its version | build `error` |
| `DV-AIOPS-007` | eval scored below the declared threshold | gate `error` |

## Deliberately absent

- **A second cache, meter, or update channel.** Cache tags, meters and
  `DVPageBundle` already exist; this section uses them.
- **Automatic prompt optimization.** A framework that rewrites prompts on its
  own removes the one artifact a team can review.
- **A rubric model as a gate.** Recorded, never deciding — covered above.
- **Silent model substitution.** Every step of a fallback chain is declared
  and reported.

---

# Monitoring and Observability

Stability: `Draft` · Status: `Partial`

Inspired by:
- Laravel Nightwatch
- Hasura
- Vercel
- OpenTelemetry

Built in:
- Logs
- Metrics
- Traces -- see Distributed Tracing
- Profiling
- Performance analysis
- Error reporting -- see Crash Reporting and Release Health, which is that
  line written out
- Structured diagnostics and fix-recommendations
- Structured, AI-readable logs

Application logging uses the discoverable `DV.ObservabilityAndLogging` service
and the shorter autocomplete-friendly `DV.log` shortcut:

```dart
DV.log(
  'Checkout completed',
  tag: 'checkout',
  context: {'orderId': order.id},
);
DV.log.warn('Payment retried', tag: 'checkout');

DV.ObservabilityAndLogging.event(
  'checkout_completed',
  fields: {'orderId': order.id},
);
```

## One log stream

`DV.log` is the one way a record is written -- by application code, by the
framework and by the platform bindings -- and it takes the same arguments on a
device, in a browser and on a server. A record has a level (`trace`, `debug`,
`info`, `warn`, `error`, `fatal`), a message, an optional tag (its category)
and its fields as data, plus the trace it happened inside.

Where it goes is the runtime's business, not the call's:

| Where | Destination |
| --- | --- |
| Server | JSON lines on stdout, and the recent-records buffer `/_dartvel/logs` serves with diagnostics on |
| Android | logcat, through `__android_log_write` over FFI |
| iOS, macOS | the unified log, through `syslog(3)` over FFI (the path Flutter's engine uses; `os_log` itself is a macro whose format string must be compiled into the binary) |
| Linux | stderr, with the journald priority prefix under systemd |
| Windows | stderr and `OutputDebugStringW` |
| Web | the console, at the record's level, with the fields as an object |
| Every device | a capped, rotating log file (2 MB and 7 days by default), and warnings as crash breadcrumbs |

Redaction happens before any destination sees a record: every
`@DVModel.sensitiveField()` name (registered by the generated models, matched
exactly), key names that look like credentials, credential-shaped values (a
bearer token, a JWT, the password in a URL) and every secret `DV.Secrets`
resolved. A data model passed as a field is written as its public form.

`DV.log.export()` returns what a device kept, one JSON object per line;
`DV.log.share()` opens the share sheet with the newest of it; `DV.log.clear()`
deletes it.

```yaml
dartvel:
  logging:
    level: info
    native: true
    file: {maxBytes: 1048576, files: 2, retentionDays: 7}   # or file: false
    ship: {enabled: false, level: warn, batch: 50, perInstallPerHour: 600, maxBytes: 262144}
```

Shipping is off unless declared. When it is on, a device sends records at
`warn` and above (never below) to `POST <apiBasePath>/_dartvel/client-logs` on
the application's own backend, with a random install id, the release and the
platform and nothing that names a person. The backend redacts each record
again, writes it into its own stream with that client context, and counts
records past the per-install budget (`DV-LOG-001`) rather than writing them.
When the process environment names `DARTVEL_LOG_FORWARD_URL` (Dartvel Cloud
sets it on the deployments it hosts), the accepted, redacted batch is passed on
there; the client address is never forwarded.

| Code | Reason | Level |
|---|---|---|
| `DV-LOG-001` | an install sent more log records this hour than the backend accepts; the rest were counted, not written | `warning` |

---

# Distributed Tracing

Stability: `Draft` · Status: `Partial`

Monitoring and Observability lists traces. This is what a trace is here, what
gets a span without anybody writing one, and where the spans go — the third of
which is the part that is still missing, and is named as missing below rather
than described as though it were there.

## The wire format is not Dartvel's

Trace context travels as W3C `traceparent`:
`00-<32 hex trace id>-<16 hex span id>-<2 hex flags>`. The whole point of a
trace id is that something else recognises it — a load balancer's log, a
managed database's slow-query record, another team's service in another
language — and a proprietary header would make Dartvel the only thing that
could read its own traces.

## Sampling is decided from the trace id, once

The decision is a function of the trace id and the configured ratio, and it
**travels in the flags rather than being re-made**.

A service that rolls its own dice per process does not sample ten percent of
traces at ten percent; it keeps the whole of a four-service request with
probability 0.1⁴, which is one request in ten thousand. Everything else
becomes a fragment with a hole in the middle, and the symptom is tracing that
looks switched on and finds nothing. Deciding from the id means every service
in a trace reaches the same answer without coordinating, and a trace is whole
or absent.

Errors do not retroactively rescue an unsampled trace, and this section will
not claim they do. Keeping a whole trace because one span in it failed is
tail sampling, which needs something that has buffered the entire trace — a
collector, not a process inside it. What Dartvel does instead is local: a span
that records an error is kept in the process's own ring buffer whatever the
sampling said, and the crash report for a failure carries the trace id, so an
unsampled failure is still traceable to the request it happened in even when
the trace never left.

## What gets a span

Instrumented by the framework, from generated code rather than from calls
somebody remembered to write:

| Span | Named for |
| --- | --- |
| the inbound request | the route, and the Backend Function Request Lifecycle stage within it |
| a backend function | the function, with its arguments' shapes and none of their values |
| a database query | the statement shape — parameters are never attributes |
| an outbound HTTP call | host and path template |
| a queue publish, and the consume that follows it | the queue and the job type |
| a transaction | the `DV.transaction` boundary, with the compensations that ran |
| an AI call | the model and the token counts, not the prompt |

The ambient span hangs on the zone, so a query three calls deep becomes a
child of the request without every function in between taking a span
parameter it does not otherwise use. That threading is what stops people
instrumenting anything.

`DV.trace('name', () async { ... })` is there for the rest.

## Sensitive values are never attributes

A span attribute naming a `@DVModel.sensitiveField()` value is a build error
(`DV-TRACE-004`), the same rule analytics payloads already carry. Query spans
record the statement's shape and never its parameters, because a parameter is
where the personal data is.

Attributes are also bounded per span (`DV-TRACE-010`). An unbounded attribute
map is how a trace backend's bill becomes the reason tracing gets switched
off.

## Jobs are linked, not nested

A job enqueued by a request and run four hours later is part of the same
story and is not part of the same waterfall. The trace context travels in the
job envelope, and when the job runs outside the originating trace's window it
starts its **own** trace carrying a link back to the one that enqueued it
(`DV-TRACE-005`).

Nesting it would produce a trace whose root span lasted four hours, which no
viewer renders usefully and no p95 can be computed from. The link keeps the
connection navigable in both directions without pretending the two are one
operation.

A span still open past its declared maximum is closed as incomplete rather
than held for ever (`DV-TRACE-009`) — a leaked span is otherwise a memory leak
that also silently loses its parent's children.

## Client spans

A tap that leads to a backend call is one trace, and it starts on the device.
The generated client opens a span per call and sends the `traceparent`, so the
waterfall includes the time the network took, which is the part the server's
own numbers can never show.

**Client spans are exported through the deployment's own backend, never
straight to a collector.** Shipping an application with a collector endpoint
and a write key in it publishes both to everyone who downloads it, and what
gets written to that endpoint afterwards is no longer under anybody's control.
Ingest is off by default; a client span arriving at a deployment that has not
enabled it is refused and counted (`DV-TRACE-008`).

The client's sampling ratio is part of its build configuration and is applied
to the trace id the same way, so a client and the backend agree on the same
trace without a negotiation.

## Where spans go

```yaml
dartvel:
  openTelemetry:
    enabled: true                 # off unless this or OTEL_EXPORTER_OTLP_ENDPOINT
    endpoint: https://collector.internal:4318
    protocol: http/protobuf       # http/protobuf | http/json
    secretHeaders:                # header: the DV.Secrets entry holding its value
      x-honeycomb-team: HONEYCOMB_API_KEY
    serviceName: shop             # default: the package name
    resource: {deployment.environment.name: production}
    traces: true
    metrics: true
    logs: true
    sampler: parentbased_traceidratio
    ratio: 0.1
    queue: 2048
    batch: 512
```

The section is the Dart `DartvelConfig.openTelemetry` getter's
`DVOpenTelemetryConfig` written as YAML, with the same names and defaults in
both. The standard OpenTelemetry environment variables win over it --
`OTEL_EXPORTER_OTLP_ENDPOINT` (which turns export on by itself), the
per-signal endpoints, `OTEL_EXPORTER_OTLP_HEADERS`, `_PROTOCOL`, `_TIMEOUT`,
`OTEL_SERVICE_NAME`, `OTEL_RESOURCE_ATTRIBUTES`, `OTEL_TRACES_SAMPLER` and its
argument, `OTEL_<SIGNAL>_EXPORTER=none`, the `OTEL_BSP_*` queue settings,
`OTEL_METRIC_EXPORT_INTERVAL` and `OTEL_SDK_DISABLED` -- because that is how
every OpenTelemetry SDK is configured. The pubspec is read strictly at build
time; a variable that cannot be read is ignored with `DV-TRACE-011`, never a
failed boot. A literal `headers` key is refused: a header carries a key, and a
key in pubspec.yaml is published with the repository.

OTLP over HTTP is the exporter, because Jaeger, Tempo, Honeycomb, Datadog and
the rest all accept it, and an adapter per vendor would be five copies of one
protocol. Traces, metrics and logs share it: the semantic-convention metrics
(`http.server.request.duration`, `http.server.active_requests`,
`db.client.operation.duration`, `process.memory.usage`) and every series the
Prometheus endpoint serves go out as cumulative OTLP metrics, and every
`DV.log` record goes out as an OTLP log record carrying its trace and span.

Export is batched on a bounded queue and **never blocks a request**. A full
queue drops spans and counts them (`DV-TRACE-002`); a collector that cannot be
reached retries and then drops with a count (`DV-TRACE-003`). Neither is
allowed to add latency to the thing being measured, which is the failure mode
that makes people remove tracing rather than fix it.

With no exporter configured, spans stay in the in-process ring buffer and
`DV-TRACE-006` says so. That buffer is served at `/_dartvel/traces`, off
unless the process was started with diagnostics endpoints on — and when it is
on, `DV-TRACE-007` reports it, because an endpoint listing recent requests is
not something to discover later.

## Diagnostics

| Code | Reason | Level |
|---|---|---|
| `DV-TRACE-001` | an inbound `traceparent` was malformed; a new trace was started | `warning` |
| `DV-TRACE-002` | the export queue was full; spans were dropped | `warning` |
| `DV-TRACE-003` | the collector could not be reached; spans were dropped after the declared retries | `error` |
| `DV-TRACE-004` | a span attribute names a sensitive model field | `error` |
| `DV-TRACE-005` | a job ran outside its originating trace's window; its span is linked rather than nested | `info` |
| `DV-TRACE-006` | no exporter is configured; spans stay in the in-process buffer | `info` |
| `DV-TRACE-007` | the trace diagnostics endpoint is enabled; it is off by default | `warning` |
| `DV-TRACE-008` | a client span was refused: client ingest is not enabled on this deployment | `warning` |
| `DV-TRACE-009` | a span passed its maximum duration and was closed as incomplete | `warning` |
| `DV-TRACE-010` | a span reached its attribute limit; further attributes were dropped | `warning` |
| `DV-TRACE-011` | an `OTEL_*` environment variable could not be read; it was ignored | `warning` |

## What is built, and what is not

Built: the W3C context type and its parsing, spans with attributes, errors and
status, the sampler that decides from the trace id, the exporter interface
with in-memory and ring-buffer implementations, the HTTP server middleware
that starts a span per request and propagates context, the trace id on every
log line, and `/_dartvel/traces` serving the ring buffer when diagnostics
endpoints are on.

Built since: OTLP/HTTP export of traces, metrics and logs (protobuf and JSON,
hand-encoded in `dartvel_core` so it runs on every target, the web included),
on bounded batch queues that drop newest with a count
(`dartvel_otel_dropped_total`, `DV-TRACE-002`) and retry 429/502/503/504 and
unanswered sends with growing backoff before dropping (`DV-TRACE-003`);
installed with no code by every generated web, worker and cron process from
`dartvel.openTelemetry` and the environment, and flushed when the process
stops; a server span per request in the router, named by its route template,
off (a few field reads) until something reads spans; client spans for every
SQL statement with literals stripped and no bound values, and for every
`DV.Http` call; producer and consumer spans for jobs; a span per scheduled
run; a render span for a server-rendered page; Studio requests named by
screen or action; span kinds, typed attributes, exception events, the
attribute limit with a dropped count, and redaction of attributes named after
a sensitive field or a credential.

Not built: gRPC export; spans for transactions and AI calls beyond the
existing AI feature span; trace context in the job envelope and the links
that follow from it (a job starts its own trace); client spans through the
deployment's own backend and their ingest, so a client exports only when its
code calls `useOpenTelemetry`; an in-process bridge for code written against
another Dart OpenTelemetry API; span duration limits; garbage collection and
database pool metrics; and `dartvel traces` reading anything but the local
buffer. Of the diagnostics above, `DV-TRACE-002`, `-003` and `-011` are
emitted; the rest are registered meanings, not emitted signals: a code that
is emitted for the wrong situation is worse than one that is not emitted at
all.


## Deliberately absent

- **A Dartvel trace header.** W3C or nothing.
- **Tail sampling.** It needs a component that has seen the whole trace.
  Dartvel emits honestly and a collector decides; claiming otherwise in-process
  would be claiming to know the future of a request.
- **Per-vendor exporters.** They all take OTLP.
- **Blocking export.** Covered above, and it is why a bounded queue that drops
  with a count is the right behaviour rather than a backlog that grows.
- **A trace viewer of Dartvel's own.** `/_dartvel/traces` is a debugging
  buffer, not a product. Studio links a request to the trace in whatever
  backend the deployment sends spans to.

---

# Crash Reporting and Release Health

Stability: `Draft` · Status: `Partial`

"The guarded zone" is the one `DV.run` creates in phase 1 (*Application Entry*). Capture before the first frame needs `DV.run`; an app started with Flutter's plain `runApp` reports `DV-RUN-001`.

Monitoring and Observability lists error reporting among the things that are
built in. This section is that line, written out, because a crash is not a log
with a higher severity and treating it as one loses most of them.

The difference is what the process is doing at the time. A log is written by a
program that will still be running afterwards, so it can allocate, await, and
put something on the network. A crash handler runs inside a process that is
already going down — often with a corrupt heap, sometimes on a signal handler
where allocation is not allowed at all. Anything that waits for a round trip
finishes after the process does.

So: **a crash is written to disk by the handler and sent by the next launch.**
The record is small, its buffer is reserved when the handler is installed, and
writing it is the only thing the handler does. `DV-CRASH-001` reports the
report that was recovered and sent.

## What is captured

| Where | Source |
| --- | --- |
| Flutter | `FlutterError.onError` and `PlatformDispatcher.onError` |
| Dart | uncaught errors in the guarded zone, and errors on every spawned isolate |
| Android | the JVM's uncaught-exception handler (built), and a native signal handler (not built) |
| iOS and macOS | `NSException`, Mach exceptions, and signals |
| Linux and Windows | signal handlers and structured exception handling |
| Web | `error` and `unhandledrejection` on the window, plus the isolate's own |
| Backend | the server isolate's errors, and the Rust runtime's panics |

Application hangs are captured too: a watchdog notes when the platform thread
has not answered for the declared interval and files the stack it was on, as
`DV-CRASH-007`. An application that freezes is a crash to everyone except the
crash reporter.

Non-fatal errors — a caught exception the application wants recorded — go
through the same path with `DV.Crashes.record(error, stack)`, and are the only
thing here that is sampled.

## What a report carries

The stack, the release and patch it came from, the platform and device class,
the locale, the session length, the flags in force at the time, and the last
breadcrumbs.

Breadcrumbs are the navigations, backend calls, lifecycle transitions and
logged events that preceded the crash — a ring buffer with a declared size, so
a long session costs the same as a short one.

**Sensitive model fields never enter a report.** A value declared with
`@DVModel.sensitiveField()` is excluded by construction, the way it already is
from logs, traces and AI context, and breadcrumb payloads pass the redaction
the log path uses.

Local variables are not captured at all. A variable dump is the most useful
thing a crash reporter could send and the one thing it cannot make safe: the
values are whatever was in scope, which on a checkout screen is a card number.

## Identity and consent

A crash report is operational. It is sent without an analytics consent grant,
because the application cannot be fixed otherwise, and it carries no
advertising identifier and no user identity by default — an install-scoped
random id groups a device's own reports and is reset when the application is
reinstalled or when the person clears data.

An application that wants the reports tied to an account declares it, and that
declaration binds the reporting to the consent category it names — no grant,
no identity on the report, and the report still arrives. The same declaration
flows into the privacy manifest that App Store Deployment writes, so the store
answer and the running behaviour come from one place.

## Symbols

A release build is obfuscated and stripped, which is what makes its stacks
unreadable. `dartvel build` writes the debug information for each target as
part of the build rather than as a step somebody remembers, and `dartvel
symbols upload` puts it in the symbol store keyed by release (and, for Dart,
build id).

**Android is built.** `dartvel build android --release` gathers what this build
wrote into `build/symbols/<release>/` with a `manifest.json`: R8's
`mapping.txt`, Flutter's `--split-debug-info` `.symbols` files with their ELF
build ids, and, when `dartvel.crashes.symbols` is declared, Gradle's native
debug symbols zip. Only files newer than the build go in, because Flutter's
debug-info directory is not emptied between builds and last week's symbols would
otherwise be filed under this release. The release is the pubspec `version`, as
the app reports it.

```yaml
dartvel:
  crashes:
    sink: dartvel
    symbols:
      url: https://api.example.com   # the backend's origin; https, or http to this machine
      upload: true                   # optional: upload at the end of a release build
```

`dartvel symbols upload` (or `--upload-symbols`, or `upload: true`) sends the
bundle to the backend the app's crash reports go to, with the token in the
`DARTVEL_SYMBOLS_TOKEN` environment variable (never an argument) and a SHA-256
per file. The backend serves `PUT <apiBasePath>/_dartvel/symbols/<release>/<file>`
when `sink: dartvel` is declared and the same secret is set there; with no
secret the route answers 404 to everyone. It checks who is asking before it
reads a body, refuses a name that could leave the release's directory, checks
each file against its hash, and marks a release complete only when the manifest
arrives and every file it lists is there as listed. The crash endpoint then
reads each report with **its own release's** symbols and no other's: Java
frames are retraced through the mapping (line ranges and inlined chains
included), Dart frames are decoded from the native stack with the `.symbols`
file whose build id the stack names, and the group id is recomputed from the
original names, so a bug keeps its group across releases. A report whose
release has no symbols says so (`symbolicated: false`) instead of showing the
compiler's names as if they were the program's.

On Android a Java or Kotlin crash is recorded by a handler the build installs
from the Context provider, before the Flutter engine exists. It writes the
crash into the directory the Dart crash store reads at the next launch, in that
store's format and with the same group id, and then hands the exception to the
handler that was there, so the process dies as Android intended.

Not built: iOS dSYMs and web source maps; native (C, C++, Rust) frames, whose
symbols are uploaded and kept but not yet read; `DV-CRASH-002`; the native
signal handler.

A build that obfuscates and keeps no symbols is refused (`DV-CRASH-002`).
Shipping one produces crash reports that can never be read, and the failure
arrives weeks later when somebody needs them. (The Android build warns when it
collects no mapping or no Dart symbols; it does not yet refuse.)

On the web the source maps are **archived with the release and not deployed**.
Serving them publishes the source, and not serving them makes every web stack
a list of minified names; uploading them to the symbol store is how both are
true at once.

A report naming a release whose symbols never arrived is kept and symbolicated
later, if they turn up. Until then it says it is unsymbolicated
(`DV-CRASH-003`) rather than showing a plausible-looking frame list that is
the compiler's naming rather than the program's.

## Grouping

Reports group by a fingerprint taken from the top frames of the stack with
framework frames trimmed, so the group is named after the application's own
code rather than after `runApp`. A group keeps its identity across releases as
long as that signature holds, which is what makes "this regressed in 1.4.0"
answerable.

An application can override the fingerprint where the default is wrong — one
crash site reached from twenty callers, or twenty sites that are really one
bug behind a shared helper.

The fingerprint and its override are built, and a crash gets the same
fingerprint on the VM and on the web. Grouping stored reports is not: the
backend writes them to `dv_crash_reports` and nothing reads them back yet.

## Rate limits

A device in a crash loop restarts and crashes again, forever. Reports are
limited per device per release: the first few in full, then counted, with
`DV-CRASH-004` saying what was elided. A counted crash still contributes to
release health; it is the payload that stops, not the arithmetic.

## Release health

Two numbers per release and per OTA patch: **crash-free sessions** and
**crash-free users**. The second is the one that matters to a person, and the
first is the one that moves fast enough to act on.

Both are declared thresholds, and both are what the OTA rollback gate reads.
A patch whose crash-free sessions fall below its threshold is held and
`DV-CRASH-010` fires; the rollout stops, the gate calls `dartvel flags off`
for anything the release staged behind a flag, and `dartvel updates rollback`
is a decision somebody makes with the number in front of them.

Health is computed per cohort, not just per release, because a crash that
takes only the ten percent in a rollout disappears into a whole-release
average.

`DVReleaseHealth` and `DVReleaseHealthGate` compute this per release, patch
and cohort. The installed reporter is not given a `DVReleaseHealth` yet, so a
running application computes no health, and the gate returns a decision
without stopping a rollout or turning a flag off.

## Where reports go

```dart
DVCrashReporting(
  sink: DVCrashSink.dartvel(),        // the deployment's own backend
  hangThreshold: Duration(seconds: 5),
  breadcrumbs: 64,
  nonFatalSampleRate: 0.25,
)
```

`DVCrashSink` has adapters — the Dartvel backend, Sentry, Crashlytics, or an
application's own — and the capture path above is the same whichever is
configured. Two are built. `DVCrashSink.dartvel()` posts to the generated
backend's `POST <apiBasePath>/_dartvel/crashes`, and
`DVCrashSink.repository(...)` hands reports to a store the application
supplies. Sentry and Crashlytics adapters are not built. A deployment with no
sink configured still captures and still
computes release health locally; it simply has nowhere to send the detail.

Disabling crash reporting for a build is a declaration, not an accident, and
the build says so (`DV-CRASH-009`).

## CLI

```bash
dartvel crashes list --release 1.4.0
dartvel crashes show <group>
dartvel crashes symbols upload
dartvel crashes health --release 1.4.0 --by cohort
```

There is no `dartvel crashes` command yet.

## Studio

Studio shows groups ordered by the number of people affected rather than by
event count, each group's first and last sighting, the releases it appears in,
and release health per cohort next to the rollout that produced the cohort.
Studio has no crash view yet.

## Diagnostics

| Code | Reason | Level |
|---|---|---|
| `DV-CRASH-001` | a report was recovered from the previous run and sent at launch | `info` |
| `DV-CRASH-002` | the build obfuscates and kept no symbols; its reports could never be read | `error` |
| `DV-CRASH-003` | no symbols for the release a report names; the stack is unsymbolicated | `warning` |
| `DV-CRASH-004` | reports from this device were rate-limited for this release | `warning` |
| `DV-CRASH-005` | a report was dropped: the on-disk record was truncated by the crash that wrote it | `warning` |
| `DV-CRASH-006` | the native crash handler could not be installed; only Dart-level errors are captured | `warning` |
| `DV-CRASH-007` | an application hang exceeded the declared threshold | `warning` |
| `DV-CRASH-008` | a non-fatal error was dropped by the declared sampling rate | `debug` |
| `DV-CRASH-009` | crash reporting is disabled for this build | `info` |
| `DV-CRASH-010` | release health crossed its declared threshold; the rollout was held | `error` |

## Deliberately absent

- **Sending from inside the handler.** Every design that does it works in
  testing, where the crash is thrown by a button, and loses the reports that
  matter, where the process is already unwinding.
- **Local variable capture.** See above: it cannot be redacted, because
  nothing declares what those values are.
- **Sampling crashes.** Non-fatal errors are sampled. A crash is not: the
  hundredth occurrence is the one that tells you it is not rare.
- **A second breadcrumb API.** Breadcrumbs are the logs, navigations and
  lifecycle transitions already produced. An application that has to remember
  to leave them will not.
- **Screenshots and view hierarchies on crash.** They carry whatever was on
  screen, which is the same problem as variable capture with a wider blast
  radius.

---


# Alerting, SLOs and Status Pages

Stability: `Draft` · Status: `Partial`

Monitoring collects logs, metrics and traces; Crash Reporting collects the
crashes. Between all of that and a person there is nothing. No rule fires, no
budget is tracked, no incident is recorded, and a customer asking "is it down?"
gets an answer from whoever happens to reply.

This section is the part of observability that turns data into a phone call and
a public sentence. It adds no new collector: every signal it reads is one the
sections above already produce.

## Rules read the signals that already exist

An alert rule is typed configuration over a measured signal — a metric, a trace
latency, a crash rate, queue depth, kiosk fleet health, a quota breach from
Usage Metering. There is no separate alerting agent and no second definition of
what "slow" means.

```dart
const DVAlertRule(
  name: 'checkout-latency',
  signal: DVSignalRef.trace('createOrder', DVTraceStat.p95),
  condition: DVAlertWhen.above(Duration(milliseconds: 800)),
  forDuration: Duration(minutes: 5),
  notify: <DVAlertTarget>[DVAlertTarget.team('payments')],
);
```

`forDuration` is not optional decoration. A rule that fires on a single sample
fires on a garbage-collection pause, and the third time that happens at 03:00
the rule gets muted and never comes back.

Delivery goes through Mail and Notifications — the channels an application
already has, to people it already knows — plus pager adapters for the
PagerDuty-class services, because rotas and escalation are somebody else's
product and integrating is cheaper than owning.

## An SLO is a promise with a budget attached

```dart
const DVServiceLevel(
  name: 'checkout',
  objective: DVObjective.successRate(0.999, over: Duration(days: 30)),
  applies: DVAppliesTo.backendFunction('createOrder'),
);
```

Objectives are declared per backend function, page or kiosk fleet, and what is
alerted on is **error-budget burn rate, not the instantaneous number**. The
difference matters: a 99.9% monthly target is breached by forty-three minutes
of failure, and an alert that fires the moment the rate dips fires constantly
while an alert on burn rate fires when the month is actually in danger.

An objective with no budget left is a fact worth surfacing before the next
deploy rather than after it, so Backend Release Management can read it as a
gate.

## Incidents are models, so they are ordinary data

An incident is a generated model with a timeline, not a row in somebody's
notebook. Alerts open one, crash-rate spikes link into one, and the record
outlives the outage — which is the only reason a postmortem can be written from
evidence rather than memory.

Being a model means the things Dartvel already does to models apply: it is
queryable, policy-scoped, exportable, and visible in Studio without a bespoke
screen.

## The status page is a module

A status page is a small public site driven by health checks and incident
state, and Dartvel already has a way to ship one of those: it is a federated
micro-site module, mounted like any other.

That is not a packaging convenience. **A status page hosted inside the
application it reports on is a status page that goes down with it**, and the
first thing a customer sees during an outage is a blank page where the
explanation should be. So the module is deployable separately, reads incident
state through the API rather than the database, and degrades to the last known
state with its timestamp when it cannot reach the application at all — a stale
answer that says when it went stale, rather than a spinner.

Subscribers are notified through the same Notifications channels.

## Alert noise is a defect, and is reported as one

A rule that fires daily and is acknowledged daily without anything changing is
not monitoring; it is a habit. `dartvel analyze` reports it the way it reports
a stale feature flag or a WAF rule that matches everything
(`DV-ALERT-005`), because noisy rules are how a team learns to ignore the one
that matters.

The same check reports a rule with no target — an alert that fires into nothing
is worse than no alert, since it makes the dashboard look covered.

## Deliberately absent

- **An on-call scheduling product.** Rotas, escalation policies and overrides
  belong to the pager services; Dartvel routes to them.
- **A hosted status-page service.** The module is the deliverable; where it is
  hosted is a deployment decision, and it should not be the same place as the
  thing it reports on.
- **Automated remediation.** A rule that restarts a service on its own turns a
  visible outage into an invisible loop. Alerting says what is wrong; the
  rollback machinery in Backend Release Management and OTA Updates is where
  acting on it already lives.

## Diagnostics

| Code | Reason | Level |
|---|---|---|
| `DV-ALERT-001` | an alert rule fired and was delivered | `info` |
| `DV-ALERT-002` | an alert could not be delivered on any configured channel | `error` |
| `DV-ALERT-003` | an error budget is exhausted for the current window | `warning` |
| `DV-ALERT-004` | the status page served a stale snapshot; the application was unreachable | `warning` |
| `DV-ALERT-005` | a rule fires routinely without action, or has no target | `warning` |
| `DV-ALERT-006` | a rule names a signal that no longer exists | `error` |

---

# Product Analytics and Consent

Stability: `Draft` · Status: `Partial`

Monitoring and Observability watches the system: logs, metrics, traces,
diagnostics. Nothing measures the product — which screens people reach, which
steps they abandon, whether the ones who signed up last month came back. And
measuring at all is a consent question before it is a data question: GDPR
consent records, a cookie banner on the web, App Tracking Transparency on iOS.
Analytics without consent is the compliance breach; consent without analytics
is a banner in front of nothing. They are one section because they are one
decision.

## Events are types

```dart
class const CheckoutCompleted(final Order order, {final String? coupon})
    extends DVAnalyticsEvent;

DV.Analytics.track(CheckoutCompleted(order));
```

An event is an ordinary data class, so its fields are checked by the compiler
and its name cannot be misspelled into a second funnel that nobody notices for
a quarter. Page views and model actions are generated from the route index and
the model graph, so the common events exist without anybody writing them.

**Payloads honour `@DVModel.sensitiveField()` by construction.** An event
carrying a model serializes the model's analytics shape, which excludes
sensitive fields the way logs and traces already do; naming one directly is a
build error rather than a value discovered later in somebody else's warehouse
(`DV-ANALYTICS-004`).

## Consent is generated policy

```yaml
dartvel:
  analytics:
    store: database              # or a configured adapter
    consent:
      categories:
        essential: { required: true }
        product: { default: denied }
        marketing: { default: denied }
```

Each event declares its category; `essential` covers what the application needs
to function and the rest default to denied until somebody says otherwise. The
generated `DV.Analytics.track` checks the category's consent state **before the
event leaves the device**: a denied category is dropped at the call, not
filtered later by a server that has already received it (`DV-ANALYTICS-001`).
That is the difference between a consent feature and a consent guarantee, and
it is only available to a framework that owns both ends.

The prompt is generated per platform: a banner on the web, the App Tracking
Transparency prompt on iOS where a category implies tracking, a settings screen
everywhere. A declared category with no way to ask on a platform the
application builds for is a build error, because the alternative is a category
that is denied for ever on that platform and nobody knowing why
(`DV-ANALYTICS-002`).

Consent records are models, with the retention the compliance rules of the
deployment require: what was asked, what was answered, when, and under which
version of the categories. A consent choice that cannot be written is not
treated as consent (`DV-ANALYTICS-006`).

An application served on several hosts under one domain is asked once for all
of them: `consent.domain: example.com` carries the latest choice in a
first-party `dv_consent` cookie for that domain (`Secure` over https,
`SameSite=Lax`, a year), and each host writes it into its own consent records as
consent loads. The newest choice wins; a choice under another version, an
unreadable cookie and an undeclared category in it are ignored; a public suffix
is refused when the application is generated. A browser keeps storage per
origin, so without it every host asks again and the first answer is lost there.

## The store

The default store is the application's own database, which makes local
development zero-config and works on SQLite. Volume has an answer already in
the platform: ClickHouse is a supported database adapter, and event data is
exactly what it is for — append-heavy, column-shaped, read as aggregates. The
generated queries do not change when the store does, because both are database
adapters.

Provider adapters cover the hosted services — PostHog, Mixpanel, GA-class —
for applications that already have one. An adapter receives what consent
allowed and nothing else.

## No sampling, and a cap that is not sampling

**Product events are not sampled by default.** A trace answers "what happened
in this request" and survives sampling; a funnel answers "how many people
reached step three", and a sampled denominator is wrong in a way that looks
plausible on a chart. Tracing samples; this does not.

What is bounded is a runaway: a per-session event cap catches a loop firing the
same event thousands of times, drops the excess, and says so, which is a
different thing from quietly keeping one event in ten (`DV-ANALYTICS-003`).

## Interactions: visits, clicks and referrers, first-party

```yaml
dartvel:
  analytics:
    interactions: true   # or { category, pageViews, clicks, respectDoNotTrack,
                         #      retentionDays, sampleCap, googleAnalytics, exclude }
```

Product events say what the application decided to measure. Interactions are
what every site owner asks first — how many visits, from where, and which
links and buttons they pressed — and no application should have to write a
call per button to answer it. With the section on, the page shell reports
every page it shows, every `DVNavLink` and every control with `.onTap()`
reports its press, named by the same words that are its tooltip and its
accessible name, with the page and the destination.

**Consent first, and nothing before it.** Nothing is queued, sent or written to
the device — not a cookie, not a session entry — until the declared category
(`analytics` by default, refused at build time when the consent policy does
not declare it) is granted. Withdrawal drops the queue and clears the session
at once. Do Not Track and Global Privacy Control in the browser, and `Sec-GPC`
or `DNT` on the request, count as no unless `respectDoNotTrack: false`.
The same holds for attribution (`DV.Analytics.attribution`, the first and
last touch): under a consent policy it is held in memory until the
measurement category is granted, written on the grant and removed on a
refusal or a withdrawal.

**What leaves the page is small by construction.** A route loses its query
and every segment that looks like an id, an email address or a long number; a
link keeps its host and cleaned path and never its query; `mailto:`, `tel:`
and `sms:` keep the scheme alone; a name holding an email address or a phone
number is dropped. Form contents are never read. The first page of a session
carries the referring host and `utm_source`, `utm_medium` and `utm_campaign`,
once. The server cleans every event again before it is kept.

**Marked events, opt-outs, and the page wins.** `.track('book_whatsapp')` on
the `DVModifier` chain, or `track:` on a `DVNavLink`, counts a press as that
event instead of a click; `.untracked()` leaves a control out.
`@DVPage(analytics: DVPageAnalytics(...))` sets `pageViews`, `clicks` and
`events` for one page over the application's setting; `DVPageAnalytics.off`
counts nothing there. Framework paths (`/__…`) are never counted.

**Kept as counts.** Batches reach `<api>/_dartvel/analytics/collect` (by
`sendBeacon` when the page is hidden), budgeted per client source, and are
rolled up into daily counts per day, kind, route, element, destination and
referrer, kept for `retentionDays`; a raw sample capped at `sampleCap` a day
is kept for at most 30 days, and distinct counts per day are capped so a
client inventing routes folds into one row. Through the storage-neutral
record operations, so the same counts live in any engine. With the Google
Analytics module mounted the same presses are published on the analytics
topic as `click`, `outbound_click` (with `link_domain`) and each named event,
under the module's own consent category; page views stay the module's own.

**Read in Studio.** The Analytics screen (`<studio>/analytics`) is rendered by
the server like every screen, with totals, named events per 100 visits, top
pages, top clicks, referrers and each day; `<studio>/api/analytics/export` is
the counts as JSON. `DVInteractionSettings.privacyNotice()` writes the
privacy-page paragraphs from the settings in force.

## Funnels and retention

Funnels, retention and cohorts are queries over the store, and Studio renders
them beside the model and queue explorers rather than in a separate product.
Questions are declared like any other generated query, so a funnel is
inspectable in the project graph and cannot drift from the events it counts.

## Agreements are versioned, and acceptance is a record

Consent above is about measurement. The other thing a person agrees to is the
terms, and it has the same shape: a document with a version, an acceptance with
a timestamp, and a question — *did this user accept the version that was in
force?* — that an application must be able to answer years later, in a dispute,
without inference.

```yaml
dartvel:
  agreements:
    terms:   { version: "2026-09-01", route: /legal/terms }
    privacy: { version: "2026-09-01", route: /legal/privacy }
```

A version bump prompts for re-acceptance on next use, gated where the
application says rather than everywhere at once. Acceptances are ordinary
models with the actor, the version, the timestamp and the tenant, so they
export through subject access and are held for as long as the retention policy
in Data Compliance says — which is longer than most data, because the reason to
keep one is precisely that somebody may dispute it.

The version is a date somebody sets, never a hash of the document: a typo fix
is not a new agreement, and a framework that re-prompted a million users for
one is a framework nobody bumps the version in.

## Diagnostics

| Code | Reason | Level |
|---|---|---|
| `DV-ANALYTICS-001` | event dropped on the device: its category has no consent | `debug` |
| `DV-ANALYTICS-002` | a declared consent category has no way to ask on a target the application builds for | `error` |
| `DV-ANALYTICS-003` | per-session event cap reached; further events dropped | `warning` |
| `DV-ANALYTICS-004` | an event payload names a sensitive field | `error` |
| `DV-ANALYTICS-005` | an analytics provider is configured with no consent category declared | `error` |
| `DV-ANALYTICS-006` | a consent choice could not be recorded; it is not treated as consent | `error` |

## Ads

Advertising is one more purpose a person consents to, so it lives under the
consent policy rather than beside it. `dartvel.ads` names the consent
category that decides it and the IDs Google gives:

```yaml
dartvel:
  analytics:
    consent:
      version: "2026-12-01"
      categories:
        ads: { default: denied, tracking: true }
  ads:
    consent: ads
    adsense: { publisherId: ca-pub-1234567890123456, testMode: false, autoAds: false }
    admob:
      androidAppId: ca-app-pub-1234567890123456~1111111111
      iosAppId: ca-app-pub-1234567890123456~2222222222
```

- `dartvel routes` reads it before writing anything. An ID in the wrong
  shape stops the build naming the key (a unit ID with `/` pasted where the
  app ID with `~` goes is the common one, and the Mobile Ads SDK ends the app
  on launch over it). A consent category `dartvel.analytics.consent` does not
  declare stops it with `DV-ADS-001`: nothing would ever ask, so no ad would
  ever load.
- `DVAdSlot(adsenseSlot:, androidUnitId:, iosUnitId:, height:)` is one
  place on a page, the same widget on every target. It always takes its
  height plus a caption line, so nothing moves when an ad arrives. Before the
  visitor has chosen it is that labelled, empty box (or what `beforeChoice`
  draws in it), and that is all the server-rendered document ever holds: the
  ad is loaded in the browser or on the device after the choice, never on
  the server.
- Nothing loads before a choice. A yes is personalised ads; a no is
  non-personalised ads (`requestNonPersonalizedAds = 1` is set before the
  script runs). A category granted by default is not a choice.
- On the web the AdSense script loads once, `async`, after the choice; each
  slot is an `<ins class="adsbygoogle">` unit in a platform view. `autoAds`
  loads the script on every page once the visitor has chosen.
- On Android and iOS the build writes the AdMob app ID into the manifest and
  Info.plist in a marked block, and takes it out when the declaration goes.
  The banner is drawn by the builder `DV.Ads.useAdMobBanner` installs.
- `DV.Ads.choose(personalised:)` records the choice into the consent
  category, or, where the application asks with a banner of its own and
  declares no category, keeps it on the device for twelve months.
  `DV.Ads.openChoices(context)` lets the visitor change it ("Ad choices" on
  every slot). `DV.Ads.useConsent(listenable)` takes the choice from a
  Google-certified consent tool instead, which Google requires for
  personalised ads in the EEA, the UK and Switzerland.

| Code | Meaning | Severity |
|---|---|---|
| `DV-ADS-001` | `dartvel.ads.consent` names a category the consent policy does not declare | `error` |

## Deliberately absent

- **Sampling product events.** See above; a sampled funnel is a wrong answer
  that looks like a right one.
- **Dartvel as a hosted analytics service.** A self-hosted default and
  adapters; running somebody's analytics for them is a commercial decision,
  not a specification item.
- **Identity resolution across devices and vendors.** Stitching anonymous
  sessions to people is where analytics becomes tracking, and it belongs to the
  application's own declared purposes, not to a default.

---

# Testing

Stability: `Draft` · Status: `Partial`

Dartvel has a first-class testing layer.

```bash
dartvel test
dartvel test e2e
dartvel test golden
dartvel test golden --update-goldens
dartvel test --impacted          # only the tests this diff can affect
dartvel test --evals             # AI evals, scored and gated
```

## Only the tests a change can affect

`--impacted` runs the tests a diff can reach and replays the rest from cache.
The usual way to build that map is to infer it from coverage traces.
**Dartvel does not have to infer it.** The project graph already records which
pages, models, backend functions, jobs, policies and modules each test touches,
with source mappings, so the impacted set is a graph query against the diff.

That is both cheaper to compute and correct in the cases coverage-based
inference gets wrong: a changed migration, a changed policy, a changed module
version, a changed generated surface. None of those appear in a coverage trace
of the previous run, and every one of them changes which tests matter.

`--impacted` is refused on a dirty generated tree (`DV-GEN-001`). An impact map
computed from a stale graph is worse than no impact map, because it is
confidently wrong about what it skipped.

## Evals are tests

`dartvel test --evals` runs the golden tests *AI Operations* defines as part of
the suite, scored by both deterministic and model scorers, and gated on the
declared threshold. An eval that only runs when somebody remembers is not a
gate.

## A module's tests are the parent's tests

A generated module ships generated tests covering its surface, and a module's
tests run in the parent's suite under the module's own id, so a failure names
which module it came from. A binding kind that cannot run on the host — JNI
without a JVM, a web binding without a browser — is **skipped by target rather
than failed**, and the skip is reported: a silently skipped test is a test that
passes for the wrong reason.

Built-ins:
- generated model factories
- database refresh/migrations for tests
- fake auth users
- fake queues/jobs
- fake mail and notifications
- fake storage/cache
- fake AI providers
- backend function tests
- page tests
- golden UI tests
- browser/device E2E tests
- accessibility assertions
- generated test fixtures for models, forms, and policies

```dart
DV.Test.resetQueues();
DV.Test.resetSignals();
DV.Test.resetPolicies();
```

Test conventions:
- unit tests live next to Dart source or under `test/`
- page/widget tests use generated page wrappers, not annotated functions
  directly
- backend function tests call typed generated clients and direct handlers
- generated model factories use exact model types
- fake providers must be explicit: fake auth, fake queue, fake mail, fake push,
  fake storage, fake AI, fake native bindings
- no test should pass because a platform feature is silently ignored
- unsupported targets either use explicit fakes or fail validation

Generated helpers:

```dart
final user = UserFactory().admin().create();
await DV.Test.asUser(user, () async {
  await DV.Auth.authorize(user, DVPolicyAction.view, dashboard);
});
```

CI:
- `dartvel test` runs fast unit/framework tests
- `dartvel test e2e` runs browser/device tests
- `dartvel test native` validates generated FFI/JNI bindings for selected
  targets
- `dartvel test accessibility` runs generated semantics checks
- `dartvel test release` runs the pre-release gate used before tags/releases
- `dartvel test --watch` runs the suite, then reruns on file changes: a
  changed test file reruns that file, and any other Dart change reruns the
  suite. It does not trace imports to pick the affected tests
- `dartvel test golden --update-goldens` refreshes approved golden snapshots
- test sharding and per-file isolation are available in CI
- snapshots and golden tests are first-class

Like Bun's built-in test runner, Dartvel testing should be fast, integrated,
watchable, and require minimal extra setup. Unlike Bun, Dartvel must cover
Flutter widgets, generated backend functions, native bindings, and full-stack
app flows.

---

# Search

Stability: `Contract` · Status: `Partial`

Dartvel should provide a generated search abstraction for models and content.

Providers:
- PostgreSQL full-text (`DVPostgresSearchProvider`)
- SQLite FTS
- Meilisearch
- Algolia
- OpenSearch/Elasticsearch

```dart
final results = await User.search('ada');
```

Search integrates with queues, model lifecycle signals, tenant scoping, and
authorization policies.

**A hosted engine is filled by saving.** A model whose provider can be written
to (`MeilisearchProvider`, `AlgoliaSearchProvider`, `OpenSearchProvider`) is
indexed from the moment `useSearchProvider` is called: a save queues a job on
the `search` queue, the job loads the record as it is when it runs and writes
its public document (never a sensitive field), and a destroy queues the
removal, so nothing waits on the engine during a save. `Model.reindexSearch()`
queues every stored record, for the first fill or a refill. A job the engine
refuses fails and is retried, then dead-lettered, never forgotten. A
tenant-scoped model's documents carry their tenant in the provider's
`tenantField`, queries are filtered to the current tenant in the engine itself
(an exact term, never a phrase over analysed text), and an engine with no
tenant field is refused for a tenant-scoped model (`DV-SEARCH-001`).

| Code | Reason | Level |
|---|---|---|
| `DV-SEARCH-001` | a tenant-scoped model on a search engine with no tenant field | `error` |

Generated behavior:
- `@DVModel.searchableField()` on model properties generates typed index documents.
- model lifecycle signals enqueue index, update, and delete jobs.
- search results preserve model types and policy filters.
- tenant, locale, and soft-delete filters are applied automatically.
- ranking, facets, highlighting, typo tolerance, and synonyms are configured in
  `pubspec.yaml`.

```dart
@DVModel(searchable: true)
class const _User({@DVModel.searchableField() required final String name});

final page = await User.search(
  'ada',
  facets: UserFacets(role: ['admin']),
);
```

Search providers are explicit and typed. Small applications and tests can use
the concrete local provider; production applications should configure a
database or hosted search adapter. Searching a data model with no provider
configured throws a `StateError` instead of silently returning an empty
result:

```dart
User.useSearchProvider(
  DVInMemorySearchProvider<User, UserFacets>(
    records: users,
    document: (user) => '${user.name} ${user.role}',
    facetMatcher: (user, facets) =>
        facets == null || facets.role == null || facets.role!.contains(user.role),
  ),
);
```

No provider may return rows the current user cannot access. If the provider
cannot enforce policy filters directly, Dartvel post-filters and records the
extra cost in observability metrics.

Semantic retrieval over the same models — embeddings, hybrid ranking, and
what a vector query does to the post-filter rule — is Semantic Search and
Embeddings, immediately below.

---

# Semantic Search and Embeddings

Stability: `Draft` · Status: `Partial`

Search indexes words. AI answers questions. Between them is retrieval over the
application's own models — "orders where the customer sounded unhappy" — which
keyword search cannot do and a language model cannot do without being handed
the right rows first. That layer is declared on the model, like everything
else the framework generates:

```dart
@DVModel(searchable: true, semantic: true)
class _Ticket(
    @DVModel.searchableField() String body,
    String status,
);

Ticket.useSemanticSearch(embedder: embedder, vectors: vectors);

final page = await Ticket.semanticSearch(
  'customer sounded unhappy about delivery',
  mode: DVSearchMode.hybrid,
);
```

The generated half is built, with one difference from the sketch above.
`@DVModel.searchableField()` takes no `semantic:` argument: what is embedded
is the prose the data model already declares — its searchable fields, its
page title and its main content — and never a sensitive field, whose text
would otherwise reach the vector store and every result that matched it. The
index itself is `DVSemanticIndex`, which is the framework's and not in the
barrel an application imports: `Model.useSemanticSearch(embedder:, vectors:)`
builds it from the id, the fields, the loader, the sensitive set and the
public JSON the model states once, so the only two things passed are the two
Dartvel cannot know. Saving a record queues its embedding and destroying one
removes it.

`mode` is `keyword`, `semantic` or `hybrid`. `Model.semanticSearch` defaults
to `semantic`, because that is the question it exists to answer; `keyword`
and `hybrid` read the model's search provider as well.

## Embeddings are durable jobs

A write enqueues an embedding job through `DV.Jobs` — the same machinery as
every index update — and the vector lands in the configured adapter. Nothing
embeds inline on the write path: an embedder is a network call with a rate
limit, and a model save that waits on one turns a form submission into a
timeout during somebody else's outage.

Long fields are chunked, each chunk embedded and stored with its offset, and a
match on a chunk returns the record with the chunk that matched. A record is
one row in results however many chunks it has, because a search that returns
the same ticket five times is a search nobody uses twice.

## The embedder is declared, and pinned

```yaml
dartvel:
  search:
    semantic:
      embedder: openai/text-embedding-3-small
      dimensions: 1536
      vectorAdapter: DVPgVectorAdapter
```

This block is not read yet. The embedder and the vector adapter are passed to
`Model.useSemanticSearch` in code, and `DVInMemoryVectorAdapter` is the only
adapter built.

There is **no default embedder**, and `semantic: true` without one is a build
error (`DV-SEMANTIC-001`). Vectors from two different models are not
comparable — not worse, *meaningless*: the nearest neighbours of a query
embedded by one model among vectors written by another are noise that looks
exactly like results. A default would pick an embedder for an application that
had not thought about it, and the index would be wrong in a way no test
notices and no user can report.

pgvector is the adapter to reach for when the application already has
PostgreSQL, and the search adapters that carry vectors themselves —
Meilisearch, OpenSearch, Algolia — are configured the same way. On-device
semantic search is off unless asked for; see the budget below.

## Changing the embedder builds a second index

The index records which embedder and which chunking produced it. When either
changes, Dartvel **builds a new index alongside the old one** and keeps
answering from the old one until the backfill finishes, then switches
(`DV-SEMANTIC-003`). It is the expand/contract choreography Safe Schema
Evolution uses, for the same reason: re-embedding in place leaves the index
holding two vintages of vector at once, and during that window every query
silently mixes them.

Backfill is a resumable, rate-limited durable job with progress in Studio,
because re-embedding a corpus is measured in hours and costs money per
thousand records. Today backfill is a resumable call that keeps a checkpoint.
It is not a durable job, it is not rate limited, and Studio shows no progress.

## Authorization is in the query, not after it

A semantic index that leaks across policies is worse than no index, and
retrieval makes the usual answer insufficient. Search's rule — post-filter
what the provider cannot filter — works for keyword results because the
provider returns everything matching and the filter removes rows. A vector
query returns the **k nearest**, so filtering afterwards does not narrow a
result set, it empties one: ask for ten, have nine belong to another tenant,
show one, and the page reads as "nothing found" while the data is there.

So:

- **Tenant scope and every policy predicate the adapter can express are
  pushed into the vector query.** An adapter that cannot filter at all is
  refused for a multi-tenant or policy-scoped model at build time
  (`DV-SEMANTIC-002`) rather than serving one tenant's tickets to another.
- What genuinely cannot be pushed down is post-filtered **with refill**:
  Dartvel re-queries for more neighbours until it has `k` the caller may see
  or the index is exhausted, bounded by a configured multiple of `k`. Hitting
  that bound returns fewer results and says so (`DV-SEMANTIC-005`) rather than
  presenting a short page as a complete one.

The same policy engine decides both, so a semantic result set can never
contain a row `Ticket.find` would have refused.

## Costs are metered, and a budget refuses

Embedding a corpus and embedding every query both cost money per token, and
the meters already exist: an embedding job and a query embedding record
against Usage Metering and Quotas like any other unit. A tenant over its
budget gets a refusal with `DV-SEMANTIC-007`, which is a search that says it
cannot run, not a search that quietly falls back to keyword and returns
something different from what it returned yesterday.

## On-device

Semantic search on the device is opt-in and budgeted:

```yaml
dartvel:
  search:
    semantic:
      onDevice:
        maxBytes: 200MB
```

A vector index is dense — roughly `dimensions × 4` bytes per chunk before any
quantization — so a corpus that is unremarkable on a server is hundreds of
megabytes on a phone. Over the declared budget the device keeps the keyword
index and reports `DV-SEMANTIC-006`; it does not evict silently, because a
half-populated semantic index returns confidently wrong neighbours and there
is no way for the application to tell.

## Similarity is a predicate, not a second API

A vector search is a `where` in the ordinary typed query builder, over the same
filter tree *Storage-Neutral Records* defines:

```dart
final near = await Ticket.where((t) => t.body.similarTo(question, limit: 20));
```

Because it is the same tree, a similarity search **composes with a tenant scope
and a policy** instead of going around them, which is the whole reason not to
give it an API of its own: a retrieval path that bypasses the scope is a
retrieval path that returns another tenant's rows to a model's context window.

A vector predicate on a store with no vector support is a **build error naming
the store**. Falling back to a scan would answer correctly and cost a fortune,
which is the failure nobody notices until the bill.

## Retrieval for AI features

```dart
final context = await Ticket.semanticRetrieve(
  question,
  limit: 8,
  mode: DVSearchMode.hybrid,
);
```

`retrieve` is the shape an AI feature needs: the rows, their matched chunks,
and their scores, already filtered by the caller's own policies. It is the
same query path as `query`, so a feature cannot accidentally read through a
wider lens than the search page beside it, and what it returns is subject to
`@DVModel.sensitiveField()` exclusion before it reaches a prompt.

## Diagnostics

| Code | Reason | Level |
|---|---|---|
| `DV-SEMANTIC-001` | a `semantic: true` field with no declared embedder | build `error` |
| `DV-SEMANTIC-002` | the vector adapter cannot filter; semantic search refused on a scoped model | build `error` |
| `DV-SEMANTIC-003` | embedder or chunking changed; a new index is building and queries use the previous one | `info` |
| `DV-SEMANTIC-004` | an embedding job failed permanently; the record is absent from the index | `warning` |
| `DV-SEMANTIC-005` | refill bound reached; fewer results returned than asked for | `info` |
| `DV-SEMANTIC-006` | on-device index over its declared budget; keyword only | `warning` |
| `DV-SEMANTIC-007` | embedding budget exhausted for this tenant; the search was refused | `warning` |

## Deliberately absent

- **A default embedder.** Covered above; it is the one default in this
  section that would corrupt an index rather than inconvenience somebody.
- **A vector store of Dartvel's own.** pgvector and the search adapters that
  carry vectors are enough; a hand-rolled index would be the slowest and
  least-tested part of the framework.
- **Re-ranking models.** Hybrid scoring combines the two existing rankings;
  a cross-encoder re-ranker is a model call, and an application that wants
  one writes it as an AI feature over `retrieve`.
- **Semantic search as a default.** `keyword` stays the default mode, and
  nothing changes meaning for an application that does not opt in.

---

# Billing

Stability: `Draft` · Status: `Partial`

Dartvel should include an optional billing layer for SaaS/mobile apps.

Providers:
- Stripe
- Paddle
- app-store purchases where supported
- Play Billing where supported

Features:
- subscriptions
- invoices
- usage-based billing
- entitlements
- trials
- webhooks as typed backend functions

Generated behavior:
- billing customers link to authenticated users and tenants
- plans, prices, entitlements, and usage meters are typed config
- checkout/session creation is a typed backend function
- webhooks are generated backend functions with signature validation
- entitlement checks integrate with policies and generated UI guards
- app-store and Play Billing purchases use generated native bindings through
  FFI/ffigen or JNI/jnigen where native glue is required

```dart
await DV.Billing.checkout(
  plan: BillingPlan.pro,
  customer: user,
);

if (await DV.Billing.hasEntitlement(user, Entitlement.analytics)) {
  return AnalyticsDashboard();
}
```

Certain models can be recorded as billable:
```dart
@DVModel(billable: true, nativePrice: 100)
class _Book(@DVModel.searchableField() String title);
```

Native prices use the `nativeCurrency` setting under the `dartvel:` pubspec
key. Localization can auto-convert prices, and conversion rates can be
overridden.

---

## Subscription lifecycle (Stripe and Paddle)

Every billing provider answers the same lifecycle calls, acting on the customer's current subscription
(active, trialing, past due or paused, else the newest), never a guess:

| Call | Stripe | Paddle |
|---|---|---|
| `changeSubscriptionPlan(plan, prorate)` | replaces the item; `create_prorations` or `none` | `PATCH` items; `prorated_immediately` or `full_next_billing_period` |
| `cancelSubscription(atPeriodEnd)` | `cancel_at_period_end`, or delete now | `/cancel`, `next_billing_period` or `immediately` |
| `pauseSubscription()` | `pause_collection[behavior]=void` | `/pause` from the next billing period |
| `resumeSubscription()` | clears the pause and any pending cancel | `/resume`, or removes a scheduled cancel |
| `subscriptionStatus()` | status, paused, cancel at period end, period end | status, scheduled cancel, period end |
| `customerPortalUrl()` | Billing portal session returning to the app | portal session's general overview |

The local provider refuses each with a message naming what it cannot do. Lemon Squeezy, Paystack,
Flutterwave and RevenueCat follow the same calls (planned).

One-time orders through Paystack and Flutterwave can be refunded through the provider's API
(`DV.Billing.refundOrder(transactionId:, amount:)`, in full or in part), and one merchant account can
serve several applications: `dartvel.billing.referencePrefix` is the start of every order reference an
application creates, an order under another prefix is refused before the provider is asked, and a
signed webhook for another application's order is acknowledged as `foreign` and acted on by no one.
Because Flutterwave keeps a single webhook address per account, the other applications confirm from the
buyer's return (`DV.Billing.returnReference(query)`, then `orderStatus`) and by asking the API about
orders still pending.

An application can take several providers, the customer choosing at checkout (Paystack and Flutterwave
side by side is common in Nigeria). `dartvel.billing.provider` is the default; `dartvel.billing.providers`
lists the others, by name (their default secret variables and the top-level `prices`) or as a map of each
to what is its own: `prices` (its plan ids), and `apiKey` and `webhookSecret` (the names of the variables
holding its keys, never the keys). Entitlements, `successUrl`, `cancelUrl` and `referencePrefix` belong to
the application and are declared once. A block without `providers` reads and writes exactly as before.

```yaml
dartvel:
  billing:
    provider: paystack
    prices: {pro: PLN_xxxx}
    entitlements: {pro: [courses]}
    successUrl: https://lms.example/payments/return
    cancelUrl: https://lms.example/pricing
    providers:
      flutterwave:
        prices: {pro: "41234"}
        apiKey: LMS_FLW_SECRET_KEY
        webhookSecret: LMS_FLW_WEBHOOK_HASH
```

`DV.Billing.providers` lists the providers taken (the default first) and `availableProviders` those whose
keys are set. `checkout`, `checkoutOrder`, `orderStatus`, `refundOrder`, `invoices` and `recordUsage` take
`provider:`; without it they use the default. A `provider:` the application does not take is refused
before anything is sent, even when that provider's keys are in the environment, because the choice can
come from a customer's form. `handleWebhook(payload, headers, provider:)` verifies with the named
provider's declared secret and never with its default variable; the payload is the request body decoded as
UTF-8, which is what each provider signs. `hasEntitlement` asks every provider whose keys are set, so a plan
paid through the second provider counts, and `invoices` without `provider:` merges them newest first.
`DARTVEL_BILLING_PROVIDER` naming a declared provider makes it the default with its own declaration.

# Purchases and Entitlements

Stability: `Draft` · Status: `Partial`

Billing sells through a payment gateway. On iOS and Android, digital goods
sold inside the application must go through StoreKit or Play Billing instead:
a gateway checkout for digital content is a rejected build, not a warning, and
Dartvel generates the purchase flow. Shipping the non-compliant path by default
would make that a framework bug wearing an application's name.

So the route is decided by the platform and the goods, and the application
writes one call:

```dart
final DVPurchaseOutcome outcome = await DV.Purchases.buy(Book.pro);
```

On iOS, iPadOS, tvOS, macOS from the App Store and Android from Play, a
digital product goes to the store. A store that writes its own invoices plugs
in as a store adapter (Telegram Stars, paid in a Telegram Mini App, is one,
from the paid runtimes package). On the web, on desktop outside
a store, and for anything physical, it goes to Billing's gateway, and a backend
with no gateway refuses the purchase with `DV-PURCHASE-009` rather than showing
a button that opens nothing. Nothing in application
code branches on the platform, because a branch written once in an application
is a branch nobody revisits when a store changes its rules.

## Digital or physical is declared, never guessed

```dart
@DVModel(billable: DVBillable.digital(
  appStore: 'com.example.book.pro',
  play: 'book_pro',
))
class _Book(String title);

@DVModel(billable: DVBillable.physical(nativePrice: 1200))
class _Mug(String colour);
```

A classifier that guesses from a model's fields would be wrong in both
directions, and each direction costs something different: a physical good sent
through the store loses 15–30% on a margin that cannot carry it, and a digital
good sent through the gateway is a rejected submission. **Dartvel never
guesses.** `billable: true` keeps its current meaning — gateway, and nothing
about stores — and a store build that finds it on a model refuses with
`DV-PURCHASE-001`, naming the model and the two things it could be. The build
that cannot finish is the cheap failure here; the one that ships is not.

`DVBillable.digital` requires a product identifier for every store target the
project builds for. A missing one is `DV-PURCHASE-002` at build time rather
than a purchase sheet that fails to open in front of a customer.

## On the device

`DV.Purchases` on a device is `DVPurchases.device(products: ...)`. It holds no
ledger and no store adapter, so nothing on the device can grant anything. Its
store client is StoreKit 2 on iOS and macOS, through a Swift shim `dartvel
build` compiles into the Runner and Dart reaches over FFI, and Play Billing on
Android, through a Java bridge `dartvel build` writes and Dart reaches over
JNI. Neither uses a platform channel. Both are written only when the pubspec
declares `dartvel.purchases`.

The purchase flow is the same everywhere:

1. `DV.Purchases.listings()` reads each product as the store lists it: the
   price in the customer's currency, and the offers (introductory price, free
   trial, promotional, win-back, Play base plans and offers) with whether the
   store account is eligible.
2. `buy(product, offer: ...)` opens the store's sheet with the account token
   the server issued for the signed-in person. An App Store promotional offer
   is signed on the server with the In-App Purchase key first; the key never
   reaches a device.
3. The receipt goes to the backend, which verifies it with the store and
   answers with what the person now holds.
4. Only a transaction the server accepted is finished, and a consumable is
   consumed then, so it can be bought again. A refused or unverified one stays
   unfinished: StoreKit presents it again at the next launch, and Play refunds
   what is never acknowledged.

Ask to Buy and slow payment methods return `DVPurchasePending`. The purchase
completes later on the store's update stream, which the device listens to for
the life of the application, and arrives as an entitlement change like any
other. `DV.Purchases.watch(context, entitlement)` rebuilds the widget when it
does.

A consumable grants no entitlement. Each purchase is reported once as
`consumed` (on the outcome and on `onChange`) and a refund as `refunded`, and
the application keeps its own balance.

## The store owns the price

A store product's price comes from the store, in the customer's own currency,
through the tier the developer chose in App Store Connect or Play Console.
Dartvel displays that number and never a converted one. Billing's
`nativePrice`/`nativeCurrency` conversion stays where it is — on gateway
sales — because a page showing £7.99 above a sheet charging the €9.99 tier is
a mismatch the customer sees at the exact moment they are deciding to pay, and
it is also the kind of thing a store reviewer opens first.

When the store cannot be reached to read its prices, a purchase button shows
no price rather than a guessed one (`DV-PURCHASE-007`). A price that is wrong
by a currency is worse than a price that is missing for a moment.

## Receipts are validated on the server

The device reports what it bought; the server decides whether it did.

```dart
// Generated, one per store the project targets.
@DVBackendFunction(rawPath: '/_dartvel/purchases/apple')
Future<void> _appleNotifications(DVContext context) =>
    DV.Purchases.acceptNotification(context, DVStore.appStore);
```

Client-side receipt checks are worth nothing: the code doing the checking is
the code an attacker controls. Validation is a generated backend function that
calls the store's own verification endpoint with credentials held in Secrets
and Environments, and an entitlement is written only from that answer
(`DV-PURCHASE-003` when the store refuses a receipt).

Store server notifications — App Store Server Notifications v2, Play's
Real-Time Developer Notifications — arrive at generated endpoints and write
the same entitlement models, so a renewal, a refund, a chargeback and a family
sharing revocation all land the same way a purchase does. A notification for a
product the project does not declare is `DV-PURCHASE-004` rather than a silent
drop: it usually means a product was added in a console and not in the code.

**A purchase Play has not been told about is refunded after three days.**
Acknowledgement is part of granting the entitlement, in the same transaction,
not a step an application is expected to remember: `DV.transaction` writes the
grant and acknowledges, `context.compensate` releases it if acknowledgement
fails, and a grant that is somehow still unacknowledged when the window closes
reports `DV-PURCHASE-006`.

## Entitlements are synced, server-authored state

An entitlement bought on a phone unlocks the desktop session through ordinary
model sync. There is no second replication path and no `DV.Entitlements`
store: entitlements are generated models like any other, and they reach the
device the way a model does.

They are **server-authored**, which settles what would otherwise be a conflict
question. A device never writes an entitlement — it cannot, since the only
evidence that would justify one is a receipt the server validates — so the
offline conflict strategies do not apply to it. `DVOffline(strategy: ...)` on
an entitlement model is a build error (`DV-PURCHASE-008`) rather than a
strategy that would never fire, and `DVConflict.ask` in particular has no
meaning here: Record History and Optimistic Concurrency asks the writer to
choose between two versions, and there is only ever one writer.

What the device does hold is a snapshot with an end:

```dart
if (await DV.Purchases.entitled(user, Entitlement.analytics)) {
  return AnalyticsDashboard();
}
```

Each synced entitlement carries a `notAfter`, set from the subscription's paid
period with the store's own grace period added. Offline, access holds until
that moment and then stops (`DV-PURCHASE-005`). Without it a refunded annual
subscription would keep working on a device that never reconnected, which is
the failure mode every hand-rolled entitlement cache has; with it, a plane
journey is covered and a year of unpaid access is not.

`restore()` is generated and required — the App Store rejects an application
that sells a non-consumable with no way to get it back on a new device:

```dart
await DV.Purchases.restore();
```

Restoration asks the store what this store account owns and revalidates each
receipt server-side. A receipt that validates under a different application
user grants nothing and says so: two people sharing a device is ordinary, and
silently moving somebody's subscription to whoever is signed in is not a merge
problem, it is a refusal.

## Store policy is an adapter, never framework code

Which goods may be sold outside the store, whether an application may link to
its own checkout, and what that link must say, are decided by courts and
regulators and change between releases of this framework. The DMA, the US
anti-steering rulings and each store's response to them have all moved more
than once. **Nothing about them is compiled into Dartvel.**

```yaml
dartvel:
  purchases:
    policy: DVAppleStorePolicy   # or the application's own
```

A `DVStorePolicy` adapter answers one question — given a product, a platform
and a jurisdiction, where does this purchase go — and Dartvel ships the
conservative default for each store. An application operating under a regime
that permits an external purchase link supplies its own adapter and carries
that decision itself, which is the honest place for it: the framework cannot
know where a customer is standing or what a regulator decided last week.

## Development and the doctor

`dartvel dev` uses each store's sandbox — StoreKit's local `.storekit`
configuration and Play's licence testers — so a purchase flow can be walked
end to end without a real charge, with the same generated code the release
build runs.

`dartvel doctor --purchases` is designed to lint the policy before a
submission does. It is not built, and neither are the store sandboxes above.
It covers
digital goods routed to a gateway, a missing product identifier, a store
credential that does not resolve in the environment being built for, and an
entitlement model carrying an offline strategy. Each is a typed finding with
the code that explains it, which is the difference between reading it here and
reading it in a rejection notice a week later.

## Diagnostics

| Code | Reason | Level |
|---|---|---|
| `DV-PURCHASE-001` | a `billable: true` model is sold on a store target without being classified digital or physical | build `error` |
| `DV-PURCHASE-002` | a digital product has no store product identifier for a target being built | build `error` |
| `DV-PURCHASE-003` | the store refused a receipt or purchase token; no entitlement was written | `warning` |
| `DV-PURCHASE-004` | a store server notification named a product the project does not declare | `warning` |
| `DV-PURCHASE-005` | an entitlement snapshot passed its `notAfter` while offline; access refused | `info` |
| `DV-PURCHASE-006` | a purchase was granted and not acknowledged to the store within its window | `error` |
| `DV-PURCHASE-007` | store prices could not be read; no price is shown rather than a converted one | `warning` |
| `DV-PURCHASE-008` | an offline conflict strategy is declared on a server-authored entitlement model | build `error` |
| `DV-PURCHASE-009` | this build has no way to sell a product: no store on the device, no gateway on the backend, or no gateway plan for the product | `error` |

## Deliberately absent

- **Hard-coded store policy.** Covered above, and it is the one thing in this
  section that would age badly enough to be dangerous.
- **A receipt validator in the client.** There is no configuration that moves
  validation to the device, because every application that offers one is asked
  for it by somebody who wants to test faster and then ships it.
- **A `DV.Entitlements` namespace.** Entitlements are models. The purchase
  surface is `DV.Purchases`; what you own is data.
- **Cross-store transfer.** A purchase on Play does not become a purchase on
  the App Store. Dartvel syncs the entitlement, which is what an application
  actually wants; the receipt stays with the store that issued it.

---

# Usage Metering and Quotas

Stability: `Draft` · Status: `Partial`

Billing lists usage meters among its typed config and says nothing about where
the numbers come from. Multi-tenancy says who the numbers belong to. This is
the part between them: what is counted, who is allowed to count it, what
happens when a tenant reaches a limit, and which number the invoice is made
from.

```dart
@DVMeters()
abstract class _Meters {
  @DVMeter(unit: 'call', limit: DVLimit.entitlement)
  static const apiCalls = DVMeter.counter;

  @DVMeter(unit: 'GB-month')
  static const storedBytes = DVMeter.gauge;

  @DVMeter(unit: 'token')
  static const aiTokens = DVMeter.counter;
}

Meters.apiCalls.record(1);
Meters.aiTokens.record(response.usage.totalTokens);
```

A meter is scoped to `DV.currentTenant` without being told to. A recording
that reaches the store without a tenant is not a usage number, it is a number
with nowhere to go.

## Counting happens on the backend, and only there

**A meter cannot be recorded from client-reachable code, and trying is a build
error** (`DV-METER-001`) — the same shape of rule, for the same reason, as a
backend-scoped secret reached from a client.

A client-reported usage number is a number the customer controls. Every
metering system that trusted one has the same story afterwards, and it is not
a story about malice so much as about a retry loop in somebody's script. The
backend already sees the call it would have counted.

Some meters need nothing written at all: backend function invocations, storage
bytes, queue jobs and AI tokens are known to the framework, and declaring one
of those meters instruments it from the project graph rather than from calls
somebody remembered to add.

## Recording twice is the default failure

A metered call that is retried — by the client, by a queue, by a load balancer
that gave up early — arrives more than once, and a counter that takes both has
overcharged somebody.

Every recording carries an idempotency key, defaulting to the request id from
the Backend Function Request Lifecycle, and the store discards a key it has
already seen inside the period (`DV-METER-002`). A job records under the job's
own id, so a retried job counts once however many attempts it took.

Counters accumulate. Gauges are the current value at a sample, and a gauge is
billed on its average or its peak over the period, declared per meter, because
"gigabytes stored" is not a number you add up.

## Limits are declared over two different quantities

This is where seats come in, and the answer is not the obvious one.

A **flow** is a meter: events accumulating over a period. API calls, tokens,
messages sent. It is recorded.

A **level** is a query: how many of something exist right now. Seats,
projects, connected devices. It is counted when asked.

`DVLimit` covers both, and only one of them is metered:

```dart
@DVMeter(unit: 'call', limit: DVLimit.entitlement)      // flow: from the meter
static const apiCalls = DVMeter.counter;

DVLimit.query(Membership.seats, entitlement: Entitlement.seats)  // level
```

**Seats stay what Organizations, Membership and Invitations said they were: a
query over memberships that Billing reads, not a meter.** Metering them would
mean recording an increment when somebody is invited and a decrement when
somebody is removed, which is precisely the second counter that section
refused — and it drifts the first time a membership is deleted by a cascade,
a restore, or an organization closing. The quota layer covers levels and
flows alike; the recording layer covers flows only, because a level has an
authoritative answer already and recording it would be storing a derivative
of the truth beside the truth.

## What happens at the limit

```dart
@DVMeter(
  unit: 'call',
  limit: DVLimit.entitlement,
  atLimit: DVQuota.block,      // block | throttle | allowAndBill
  notifyAt: [0.8, 1.0],
)
```

`atLimit` is required wherever a limit is declared (`DV-METER-005`). There is
no default, because each of the three is somebody's correct answer and picking
one silently means a deployment finds out which it got during an incident:
`block` turns a customer's integration off, `throttle` makes it slow enough to
notice, and `allowAndBill` produces an invoice nobody expected.

`notifyAt` thresholds send through Notifications before the limit rather than
at it (`DV-METER-003`). A quota reached with no warning is a support ticket; a
quota approached with two is a renewal conversation.

Reaching a limit reports `DV-METER-004` with the behaviour that was applied,
so the log says what happened to the request rather than only that a number
was exceeded.

## The period, and what arrives late

The period is the tenant's **billing period**, taken from the provider, not a
calendar month — an invoice cut on the eleventh and usage counted from the
first is a reconciliation argument every month. A tenant with no billing
period falls back to the deployment's calendar period and says so
(`DV-METER-010`).

A record can arrive after its period closed: a queued job draining, a device
that was offline, a retry. Within a declared grace it is accepted into the
period it belongs to (`DV-METER-007`). After the grace it counts in the open
period (`DV-METER-008`) rather than being dropped, because usage that
happened is usage that happened, and an invoice already sent is not something
a framework should quietly reopen.

## Reconciliation, and which number is the invoice

Usage is reported to the billing provider at period close, and **the
provider's invoice is the customer-facing truth**. Dartvel's own store is the
evidence behind it: the same figures, per record, with the idempotency keys
and the timestamps that produced them.

They can disagree — a report that failed and retried, a provider that rounds,
a plan changed mid-period. `dartvel meters reconcile` produces the difference
per tenant per meter and does not resolve it automatically. The comparison is
built as `DVMeterReporter.reconcile`, which returns the differences and changes
nothing. The command is not. Usage that could
not be reported is queued and retried, never dropped (`DV-METER-006`), because
a dropped report is revenue that silently did not exist.

A metered entitlement with no price on the plan is counted and not billed, and
says so (`DV-METER-009`) — that is a legitimate state while a meter is being
watched before it is charged for, and an illegitimate one that lasts a quarter
if nothing reports it.

## The store

Meters aggregate in the application's own database, which keeps local
development zero-config. High-volume deployments point the same generated
queries at ClickHouse, exactly as Product Analytics does, because the shape of
the data is the same: append-heavy, read as aggregates. The in-memory and
`DV.Database` stores are built. The ClickHouse path is not.

## CLI

```bash
dartvel meters list
dartvel meters usage --tenant acme --period current
dartvel meters reconcile --period 2026-08
```

There is no `dartvel meters` command yet.

## Studio

Studio shows usage per tenant against each tenant's own limits, the tenants
approaching one, and the reconciliation difference beside the invoice it
belongs to. Studio has no usage view yet.

## Diagnostics

| Code | Reason | Level |
|---|---|---|
| `DV-METER-001` | a meter is recorded from client-reachable code | `error` |
| `DV-METER-002` | a duplicate recording was discarded by its idempotency key | `debug` |
| `DV-METER-003` | a meter passed a declared notification threshold | `warning` |
| `DV-METER-004` | a meter reached its limit; the declared behaviour was applied | `warning` |
| `DV-METER-005` | a meter declares a limit and no behaviour at the limit | `error` |
| `DV-METER-006` | usage could not be reported to the billing provider; it is queued, not dropped | `error` |
| `DV-METER-007` | a record arrived after its period closed and was accepted into it under the declared grace | `info` |
| `DV-METER-008` | a record arrived after the grace; it counts in the open period | `warning` |
| `DV-METER-009` | a metered entitlement has no price on the plan; usage is counted and not billed | `warning` |
| `DV-METER-010` | the tenant has no billing period; the deployment's calendar period was used | `info` |

## Deliberately absent

- **Client-side metering.** Covered above. There is no configuration that
  turns it on.
- **A second counter for seats.** Levels are queried, flows are metered, and
  the drift this avoids is the one Organizations already named.
- **Dartvel issuing the invoice.** The provider does that. Dartvel supplies
  the usage and keeps the evidence.
- **Automatic reconciliation.** A difference between two systems of record is
  something a person decides about. Resolving it silently would hide the class
  of bug the reconciliation exists to find.
- **Rating and pricing rules of its own.** Tiers, overage curves and discounts
  live in the provider's plan, where the finance team can already see them.

---


# Commerce: Tax, Promotions, Disputes and Payouts

Stability: `Draft` · Status: `Partial`

Billing takes money for a subscription, Purchases and Entitlements takes it
through a store, and Usage Metering says how much to take. What none of them
covers is what surrounds a real sale: the tax that has to be added and
remitted, the discount that made the customer buy, the refund and the
chargeback that follow, and — for an application that is a marketplace — paying
out to somebody who is not the application's owner.

Each of these is a place where being approximately right is a legal problem
rather than a bug report, so the rule throughout is the same: **Dartvel carries
the data and the decisions, and a provider carries the liability.**

## Tax is asked for, never calculated

Dartvel does not ship rates. Rates change by jurisdiction on legislative
timetables, and a rate compiled into a framework release is wrong somewhere
before the release finishes rolling out. Jurisdiction is resolved from the
address model, and the amount comes from an adapter — Stripe Tax, Avalara, a
tax service a finance team already pays for.

```dart
final DVTaxQuote quote = await DV.Tax.quote(
  amount: order.subtotal,
  to: customer.billingAddress,
  of: DVTaxCategory.digitalService,
);
```

Category is declared, not inferred: the same price is taxed differently as a
digital service, a physical good and a piece of professional advice, and
guessing wrong is an under-collection that surfaces at audit.

**A tax call that fails must not resolve to zero.** Nothing about a failed
lookup means "no tax is due", and the difference between the two is money the
application owes and did not collect. A failure refuses the sale by default
(`DV-COMMERCE-002`).

Invoices are produced by the provider, in the provider's compliant format.
Dartvel keeps the reference and renders the customer-facing copy through the
currency formatting Internationalization already has, alongside the
`nativePrice` and `nativeCurrency` that Billing declares.

### The kiosk that cannot ask

A point-of-sale kiosk that loses connectivity still has customers, and refusing
every sale for the length of an outage is not obviously better than charging
yesterday's rate. So a **declared fallback table with an expiry** is allowed,
and it is a decision the application makes explicitly rather than a default it
inherits:

```yaml
dartvel:
  tax:
    offline:
      table: assets/tax/gb-2026.json
      staleAfter: 14d          # past this, refuse rather than guess
```

Every sale priced from the fallback is marked as such on the record and
reported with `DV-COMMERCE-001`, so the reconciliation afterwards knows exactly
which transactions to re-rate. An unmarked offline sale is indistinguishable
from a correctly taxed one a month later, which is the failure this avoids.

## Promotions are models, and eligibility is a policy

Coupons, referral credits and trial extensions are generated models with typed
eligibility, evaluated the way everything else in Dartvel is evaluated:

```dart
@DVPolicy(Coupon)
class CouponPolicy {
  bool redeem(User user, Coupon coupon) =>
      coupon.isLive && !user.hasRedeemed(coupon) && user.tenant.isEligible;
}
```

Two rules that exist because their absence is how discount fraud works:

- **Eligibility is decided at charge time on the server**, never at display
  time on the client. A price shown in a widget is a rendering; the amount
  charged is a decision, and a promotion that was only ever checked in the UI
  is a promotion anyone can apply with a debugger.
- **Stacking is explicit.** Promotions declare whether they combine, and the
  generated resolver applies at most one from each declared group. Silent
  stacking is how a 20% coupon meets a 30% campaign and sells at half price to
  everybody who reads a forum.

## Refunds, and the difference between a refund and a dispute

A refund is a reversal the application chooses, so it is a reversible
transaction with compensation — the primitive Dartvel already has. Revoking the
entitlement, restocking the item and crediting the customer either all happen
or none do, and a compensation that fails is surfaced (`DV-COMMERCE-004`)
rather than left as a half-reversed order nobody notices.

A **dispute is not a refund**. It is initiated by the customer's bank, it has
evidence deadlines the application does not control, and losing it costs the
amount plus a fee. Disputes arrive as provider webhooks — typed backend
functions with signature validation, exactly like every other webhook — and
open a dispute record with a deadline, an evidence checklist, and the same
timeline shape an incident has.

The deadline is the point. A dispute that expires unanswered is lost by
default, so it is modelled as something with a clock rather than a status
field, and `DV-COMMERCE-005` fires while there is still time to act.

## Payouts, and the money Dartvel never touches

A marketplace pays somebody who is not its owner, which makes it a money
transmitter unless the payments provider is. So payouts are connected-account
adapters — Stripe Connect and its equivalents — and **funds never flow through
the application**.

What the application does hold is the onboarding state: identity documents,
verification status, payout schedules. Every field of it is sensitive by
declaration, excluded from logs, AI context, traces and analytics through the
machinery Sensitive Model Fields already provides, and subject to the retention
and erasure rules in Data Compliance and Lifecycle.

A payout to an account whose verification is incomplete is **held, not
attempted** (`DV-COMMERCE-006`). A failed transfer is a support conversation
with a person who expected money; a held one is a task.

## Deliberately absent

- **A tax engine, a rate table, or tax advice.** Adapters over services whose
  business is being right about this.
- **Dartvel holding funds, issuing invoices, or being the merchant of record.**
  The provider is. Dartvel supplies the data and keeps the evidence, which is
  the same division Usage Metering already draws.
- **A discount rule engine.** Eligibility is a policy and stacking is a
  declared group. An application that needs campaign logic beyond that is
  describing a marketing product.
- **Automatic dispute responses.** Evidence is assembled from records the
  application holds; a machine deciding what to argue is a machine losing money
  on the application's behalf.

## Diagnostics

| Code | Reason | Level |
|---|---|---|
| `DV-COMMERCE-001` | a sale was priced from the offline tax table and is marked for re-rating | `warning` |
| `DV-COMMERCE-002` | tax could not be resolved and the sale was refused | `error` |
| `DV-COMMERCE-003` | a promotion was refused by its eligibility policy | `info` |
| `DV-COMMERCE-004` | a refund's compensation failed; the reversal is incomplete | `error` |
| `DV-COMMERCE-005` | a dispute is open with an evidence deadline approaching | `warning` |
| `DV-COMMERCE-006` | a payout is held: the connected account is not fully verified | `warning` |
| `DV-COMMERCE-007` | the offline tax table is past `staleAfter`; sales are refused | `error` |

---

# Internationalization and Localization

Stability: `Draft` · Status: `Partial`

Qt treats internationalization as a core app concern; Dartvel should too.

Features:
- typed translation keys
- generated locale files
- route locale negotiation
- pluralization
- date/number/currency formatting
- right-to-left layout support
- per-tenant locale defaults
- notification/mail template localization
- SEO alternate locale tags

Generated API:

```dart
class AppText {
  static const settingsTitle = DVTranslationKey('settings.title');
  static const inboxCount = DVTranslationKey('inbox.count');
}

DV.I18n.load(const DVTranslationCatalog(
  locale: LocaleTag.enUS,
  messages: <DVTranslationKey, String>{
    AppText.settingsTitle: 'Settings',
  },
  plurals: <DVTranslationKey, DVPluralForms>{
    AppText.inboxCount: DVPluralForms(
      one: '{count} message',
      other: '{count} messages',
    ),
  },
));

DVText(DV.I18n.t(AppText.settingsTitle)); // or `DVText(DV.I18n.translate(AppText.settingsTitle));` full alias
DVText(DV.I18n.plural(AppText.inboxCount, 3));
DV.I18n.formatCurrency(12.5, code: 'USD');

context.locale.set(LocaleTag.enUS);
```

Rules:
- all generated strings use typed keys
- missing translations fail build in strict mode
- page routes can use path, query, subdomain, or header locale strategies
- forms and validation messages localize automatically
- generated mail/notification templates localize with the same key system
- right-to-left layout flips spacing, alignment, icons, and navigation affordances
  where appropriate
- numbers, dates, currencies, and relative times are locale-aware
- SEO generates canonical and alternate locale metadata

---

# Accessibility

Stability: `Draft` · Status: `Shipped`

Dartvel-generated UI must preserve Flutter semantics and add generated checks for:
- semantic labels
- keyboard navigation
- focus order
- screen-reader landmarks
- high contrast
- reduced motion
- minimum tap targets
- table/list accessibility

Generated forms, tables, pages, and auth screens must be accessible by default.

Runtime and tooling:
- `dartvel test accessibility` checks generated pages, forms, tables, and common
  components
- generated controls expose labels, hints, roles, states, and validation errors
- generated tables support keyboard navigation, focus restoration, row/column
  announcements, and screen-reader summaries
- every animation Dartvel runs itself respects reduced motion: either
  platform setting -- Remove animations (Android, and the web's
  `prefers-reduced-motion`) or Reduce Motion (iOS, which Flutter 3.50 reports
  as `MediaQueryData.reduceMotion` and its own animations ignore) -- or
  `DV.Accessibility.useReducedMotion(true)`. `animate()` and offset moves,
  `.reveal()`, page transitions, the back-to-top and keyboard scrolls, the
  find-in-page scroll, the loading bar and Studio's toggles all jump to their
  end state; `context.screen.reducedMotion` reports the same answer to an
  application. The web splash and the SSR-first handover fade honour
  `prefers-reduced-motion` in CSS before the app has started.
- color modifiers can be checked for contrast in CI
- every page carries keyboard scrolling, a remote's D-pad and switch control
  with nothing added, and they are inert until something uses them. There is
  no widget to remember in order to be reachable, because a page that is
  accessible only when somebody remembered is not accessible. What a reader
  chooses -- which keys their switches send, an auto-scan interval, whether
  switch control is on at all -- is on `DV.Accessibility.switchControl`
- every form is a keyboard form with nothing added: Tab walks the fields and
  the controls in the order they are drawn, Enter moves to the next field and
  submits from the last one, every `.onTap()` and `.onPressed()` control is a
  focusable button with a visible focus ring and a name, and a refused save is
  announced in a live region and puts the focus on the field at fault. An
  obscured field starts with a Show password control, turnable off or
  replaceable with `DVVisibilityToggle`
- **everything hoverable has a tooltip, and the tooltip is the control's name.**
  There are no guess games and no opt-out: an icon button, a chip, a toolbar or
  navigation item, a menu trigger, an icon-only link, anything with `.onTap()`,
  `.onPressed()` or a hover shows a tooltip on mouse hover, on keyboard focus
  and on a long press on touch, and the same words are its semantic label
  (read by screen readers) and, on the server-rendered page, its `title` and
  `aria-label`. A control that draws text takes the tooltip from the text; a
  control that is only a picture is a `DVBox` around it and says what it is
  with `.tooltip('...')` on its `DVModifier`; there is no separate icon-button
  widget. A nameless icon control is an error: a
  debug build throws naming the file and line that drew it, and `dartvel build`
  fails (and `dartvel doctor` reports) on the same rule read from the source,
  because a release build compiles the run-time assert away
- accessibility regressions fail the release gate unless explicitly waived with
  a documented reason. The gate judges the semantics tree `dartvel build`
  captures in a browser, and that browser has no backend behind it: every
  backend call a page makes goes unanswered, so text that comes from data is
  empty. The capture records those calls and the headings that were drawn with
  no text (`.dart_tool/dartvel_capture_context/`), and every finding on such
  a page says it was drawn with no backend answers, names the calls and the
  captured tree. A level 1 heading that was on the page but empty while the
  page's calls went unanswered is printed as something to check with real
  data and does not fail the build: its text is data the capture did not
  have. The same empty heading on a page that asked its backend nothing fails
  (`heading-name`), and a page with no level 1 heading at all fails
  (`page-heading`) whatever its data. Capturing with real data (a backend the
  build starts, demo data) is not built: the build has no data it may show
  in pages it ships
- **reader controls, opt-in** (`dartvel.accessibility.defaultControls: true`, or
  `accessibilityDefaultControls` on a `DartvelConfig` class): an accessibility button
  on every page opens a panel with text size (Default 100%, Large 135%, Larger
  170%, multiplied with the device's own size), high contrast and reduced
  motion. Each choice applies to the whole app at once through the
  MediaQuery above the app's root (`DVAccessibilityFrame`, placed by the
  generated root), so Flutter picks the app's own `highContrastTheme`, and a
  theme made from the app's with `dvHighContrastTheme` is used where it has
  none. Choices are kept per visitor under `dartvel.accessibility`
  (`localStorage` in a browser, a file in the state directory on a device)
  and are on `DV.Accessibility.controls`. The operating system's reduce-motion
  and more-contrast settings (`prefers-reduced-motion`, `prefers-contrast:
  more` on the web) cannot be turned off from the panel: the switch shows as
  on and says why. The button floats in the bottom corner on the reading side
  of every page unless `defaultControls: {floatingButton: false}`, in which case the
  app places `DVAccessibilityButton()` (usually in its header; `compact` is
  the icon alone, `tooltip` renames it, `more` adds the app's own settings to
  the panel). `defaultControls.voice` adds voice mode's settings to the panel: where
  voice mode sits (`DVVoicePosition.top` or `.centre`) and its language, from
  the `languages` the app names (`DVVoiceLanguage` codes; `machineTranslated`
  marks the ones whose prompts a machine translated), with a note on what this
  device can do in it (`dvVoiceAvailability` over `DV.Accessibility.speech`). What
  a visitor chose is a data model kept on the device, `DVAccessibilitySettings` and
  `DVVoiceSettings`, generated by the framework's own
  `@DVModel(storage: DVModelStorage.device)` and kept in `DVPreferenceStore`; an
  app reads them on `DV.Accessibility.controls` or with `context.global<T>()` and
  writes no settings code. `defaultControls.formerKey` names where an app kept its
  own display or voice settings before: they are carried over once per visitor. It has its tooltip as its accessible name and a 48 px target,
  and is a `role=button` in the server-rendered document, so a press before
  the app loads is made once it has. With SSR-first the head reads the stored
  settings before the first paint: reduced motion skips the handover's fade,
  and large text or high contrast (including the system's) shows the
  document as the reading column in the visitor's text size and in pure black
  and white, because the captured layout is the app at the default settings
  (`data-dv-plain` turns the layout off). 3.47.16 named the key `controls`
  (and the config field `accessibilityControls`); 3.47.17 still reads it, with
  a build and `dartvel doctor` warning to rename it, and removes it after that

Runtime API:
```dart
DVText('Submit')
    .semanticLabel('Submit order')
    .semanticHint('Sends the order for processing')
    .semanticButton()
    .minimumTapTarget();

// What the reader chose in the accessibility panel, typed:
final bool largeText = DV.Accessibility.controls.settings.textSize != .standard;
final Alignment voiceOverlay = DV.Accessibility.controls.voiceSettings.position.alignment;

final contrast = DV.Accessibility.contrast(
  foreground: Colors.black,
  background: Colors.white,
);

final target = DV.Accessibility.tapTarget(size: const Size(44, 48));
final report = DV.Accessibility.report([contrast, target]);
DV.Accessibility.useReducedMotion(true);
```

`DV.Accessibility` returns typed checks (`DVContrastCheck`,
`DVTappableTargetCheck`, `DVAccessibilityReport`) so CI and release gates can
fail on exact accessibility regressions instead of relying on ignored warnings.

---

# Desktop, Embedded, and Qt-Critical Capabilities

Stability: `Draft` · Status: `Partial`

Qt is strong on desktop, embedded, and device-creation workflows. Dartvel should
cover the same categories while keeping Flutter as the renderer.

Desktop:
- native menus
- tray/status icons
- global shortcuts
- multi-window apps — see [Multi-Window](#multi-window)
- window state persistence
- file associations
- drag and drop
- clipboard and selection integration
- printing
- system dialogs
- installed fonts — see [Installed fonts](#installed-fonts) below

Drag and drop uses `DV.Platform.dragDrop` for a whole window, or
`.dropTarget(onDrop: ...)` on a widget; a drop goes to the
smallest drop target under it that takes what it carries, else to the
window. `DVDropEvent` carries `files`, `urls`, `text` and where it landed,
in logical pixels. `DVIncomingFile.readBytes()` reads a file whether the
platform gave a path (desktop), a content URI (Android) or a browser `File`
(read when asked, not when dropped). `draggingOver` says when a drag is over
an accepting window, and `onHover` on `.dropTarget(...)` when it is over that
widget.

`.draggable(DVDragPayload(...))` on a widget carries text, links or files.
In a browser the press starts the browser's own drag, so it can land in
another tab or application as well as on a drop target in the page; where
the platform has no drag out (the desktops, today), the drag stays inside
the application and still reaches a `.dropTarget(...)`.

A drop zone and a draggable are named like every hoverable control: the
words inside them, or `.tooltip('...')`, which is also the screen reader
label. The server document carries the same name in `title` and `aria-label`
through the existing semantics capture. One with neither is refused in a debug
build with its file and line,
and by the tooltip lint `dartvel build` runs. Dragging is an extra way in,
never the only one: put a named control beside a drop zone that calls
`DV.Platform.dragDrop.chooseInstead()`, which opens the file picker and
delivers the choice as the same drop.

Desktop incoming drops retain the GTK, OLE and AppKit backends. Linux has
an Xvfb/GTK integration suite; headless Chrome takes a file
from disk, a link and text through its own drag pipeline and starts a drag
out of a `.draggable()` (`sites/dartvel_site/tool/verify_drag_drop.dart`).
`dartvel build android` writes a Java `OnDragListener` bridge reached
through JNI, and `dartvel build ios` writes a Swift
`UIDropInteraction`/`UIDragInteraction` bridge and adds it to Runner's
Sources; the Android Java is compiled against `android.jar` in the tests,
and the iOS Swift is checked as generated output only. Neither has been run
on a device, and no desktop starts a drag out to another application yet.

Desktop APIs live under `DV.Platform.*` and generated app services:

```dart
await DV.Platform.window.setTitle('Dartvel Admin');
await DV.Platform.window.persistState('main');
await DV.Platform.window.restoreState('main');
await DV.Platform.tray.show(icon: DVAsset.tray); // a generated asset, never a path string
await DV.Platform.tray.show(
  icon: DVAsset.tray,
  tooltip: 'Dartvel',
  menu: const <DVTrayMenuItem>[
    DVTrayMenuItem(id: 'open', label: 'Open'),
  ],
);
// A menu-bar application: a status line, check marks, a submenu, an icon
// click that shows the window, and the icon changed in place.
await DV.Platform.tray.show(
  icon: DVAsset.trayOff,
  template: true,
  onActivate: () => DV.Platform.window.show(),
  menu: const <DVTrayMenuItem>[
    DVTrayMenuItem.header('Disconnected'),
    DVTrayMenuItem.separator(),
    DVTrayMenuItem(id: 'profiles', label: 'Profiles', children: <DVTrayMenuItem>[
      DVTrayMenuItem(id: 'home', label: 'Home', checked: false, radio: true),
    ]),
  ],
);
await DV.Platform.tray.update(icon: DVAsset.trayOn);
DVWindowManager.exitPolicy = .explicit; // closing the window hides it
await DV.Platform.launchAtLogin.setEnabled(true);
await DV.Platform.menus.setApplicationMenu(
  const DVApplicationMenu(<DVMenuItem>[
    DVMenuItem(
      id: 'file',
      label: 'File',
      children: <DVMenuItem>[
        DVMenuItem(id: 'quit', label: 'Quit', shortcut: 'Ctrl+Q'),
      ],
    ),
  ]),
);
await DV.Platform.shortcuts.register(
  const DVGlobalShortcut(id: 'quick-open', accelerator: 'Ctrl+K'),
);
```

Desktop APIs are backed by generated native bindings registered under
`window.*`, `tray.*`, `menus.*`, and `shortcuts.*`; they must fail if the
binding is missing or rejects the request.

### Installed fonts

A font picker lists what is installed and renders with what is picked:

```dart
final DVFontFamilies families = await DV.Platform.fonts.families();
if (families.isEmpty) showNote(families.reason!); // why, never a bare empty list

final List<DVSystemFontFace> faces = await DV.Platform.fonts.faces(family: 'DejaVu Sans');
final String family = await DV.Platform.fonts.load('DejaVu Sans'); // FontLoader
DVText('Amazing grace').fontFamily(family);
```

`families()` never throws: where a platform cannot list its fonts it answers
an empty list whose `reason` says why, because "this machine has no fonts" and
"this browser will not say" are different answers. `load(family)` gives the
family's faces to the engine through `FontLoader`, one face per weight and
slant (the normal width where a family also has condensed faces), so a
`TextStyle(fontFamily:)` renders in it; it throws `DVSystemFontUnavailable`,
with the reason, when the family is not installed or its files cannot be
read. A face in a collection (`.ttc`) is cut out as a font of its own first,
since `FontLoader` takes one font. On a desktop the engine often finds an
installed family by name without loading; loading makes it certain, and in a
browser, which draws only the fonts it is given, it is the only way.

Two bindings carry it: `fonts.faces` (every face: family, style, weight,
slant, width, and the file or the browser's id) and `fonts.read` (one listed
face's bytes; a path nothing listed is refused).

| Target | Source | Status |
|---|---|---|
| Linux, eLinux | fontconfig (`FcFontList`) over FFI; scalable TrueType/CFF faces only, a variable font once | Built; the list matches `fc-list` exactly, and loaded faces render, in a running app |
| Windows | the registry's font lists (HKLM and HKCU `...\CurrentVersion\Fonts`, RegEnumValueW over FFI), each file's own `name`/`OS/2` tables | Written and unit-tested off Windows; not yet run on Windows |
| macOS | CoreText `CTFontManagerCopyAvailableFontURLs` over FFI, each file's own tables | Written; not yet run on a Mac (`.dfont` files are skipped) |
| Android | the files in `/system/fonts`, `/product/fonts`, `/system/product/fonts`, `/vendor/fonts`, read in Dart (no JNI) | Written; not yet run on a device |
| iOS | none: an app cannot read the system's font files | an empty list with the reason |
| Web | the Local Font Access API (`window.queryLocalFonts`, Chromium only, permission-gated, the first call from a gesture), bytes from `FontData.blob()` | Built; listing and loading verified in headless Chrome with the permission granted, and the refusal's reason without it. Other browsers: an empty list with the reason |

Embedded/device creation:
- kiosk mode and fullscreen mode — specified in [Kiosk Mode](#kiosk-mode),
  which owns the policy, the two scopes, enforcement per target and exit
  protection. They are named here because they are embedded capabilities, not
  restated, so there is one place a rule can be wrong
- boot-to-app packaging
- hardware capability manifests
- watchdog/health restart hooks
- offline-first local storage
- serial/USB/Bluetooth/NFC device APIs
- deterministic startup profiling
- startup watchdogs
- crash-safe local queues
- device fleet provisioning
- remote diagnostics
- update channels for kiosk/device fleets

Runtime API:
```dart
final manifest = await DV.Platform.device.capabilityManifest();
final health = await DV.Platform.device.health();

await DV.Platform.device.armWatchdog(
  timeout: const Duration(seconds: 10),
  reason: 'startup',
);
await DV.Platform.device.heartbeat();

final provisioning = await DV.Platform.device.provision(
  const DVFleetProvisioningRequest(
    deviceId: 'kiosk-1',
    fleetId: 'storefront',
    labels: <String, String>{'zone': 'front'},
  ),
);

final diagnostics = await DV.Platform.device.collectDiagnostics();
```

Embedded APIs use generated native bindings registered under
`device.capabilityManifest`, `device.health`, `device.watchdog.*`,
`device.fleet.*`, and `device.diagnostics.*`. They return typed Dartvel models
such as `DVHardwareCapabilityManifest`, `DVDeviceHealth`,
`DVDeviceProvisioningResult`, and `DVDeviceDiagnosticsBundle`.

Qt-style meta-object capabilities:
- generated metadata for pages, models, backend functions, jobs, signals, and
  policies
- runtime discovery for tools/devtools
- typed dynamic property maps for generated admin/devtools views
- signal/slot-like typed connection surfaces through `context.signal`,
  generated model signals, jobs, and model sync

Generated metadata powers:
- devtools inspectors
- AI project context
- generated docs
- admin dashboards
- route explorers
- schema browsers
- permission audits
- native capability manifests

Native implementations still follow the Dartvel rule: generated FFI/ffigen or
JNI/jnigen only, no Flutter platform channels.

---

---
# Platform Memory

Stability: `Draft` · Status: `Partial`

Deterministic, preallocated, reusable memory on every Dartvel target. Apps that
process large data — media pipelines, analytics, ML pre/post-processing,
embedded kiosk workloads — should not depend on GC timing or per-job
reallocation. `DVPlatformMemory` reserves a memory budget once at startup and
hands out typed scalars and arrays from it for the lifetime of the app,
arena-style.

One API, every target. The backing store is selected automatically:

- Android, iOS, Windows, Linux, macOS, Fuchsia, sony-elinux, Tizen, webOS —
  native-heap segments through generated FFI (outside the Dart GC; stable
  addresses, shareable with isolates and Rust bindings zero-copy).
- Web (JS and wasm) — `ArrayBuffer`-backed segments. Same API, best-effort
  budget: the browser may grant less than asked and the allocator degrades
  gracefully.

Memory is allocated in fixed power-of-two segments (default 256 MB native,
128 MB web, 64 MB mobile, 32 MB embedded). A single typed array never spans a
segment invisibly — larger arrays are chunked internally with constant-time
index math, and hot paths iterate contiguous chunks at full typed-data speed.

## Usage

```dart
final memoryAllocator = DV.Memory.allocate(gigabytes: 4);

final a = memoryAllocator.int(2);
final b = memoryAllocator.int(1);
final c = a.add(b); // 3 — result lives in the same preallocated memory

final samples = memoryAllocator.doubleList(50_000_000);
samples.fill(0.0);
await samples.transformAsync((v) => v * 2.0 + 1.0); // yields; UI stays live

memoryAllocator.reset(); // whole arena reusable instantly for the next job
```

Scalars (`DVInt`, `DVDouble`, `DVBool`) and lists (`MemorySlice<int>`,
`MemorySlice<double>`) expose standard primitive types; the storage
representation (float32, int16, uint8, int64-vs-float64 on JS) is converted
under the hood. No byte-level code in application logic; `rawBytes` /
`rawStruct` remain available for binary interop.

## Allocation through DV.Memory

`DV.Memory` is a factory, not a singleton arena. `DV.Memory.allocate(...)`
constructs and returns a `DVPlatformMemory` instance under the hood; every
call produces an independent arena with its own budget, segments, cursor, and
lifecycle. Applications may hold several at once — one per subsystem, one per
job class, one per module:

```dart
final memoryAllocator = DV.Memory.allocate(gigabytes: 4);
final frames = DV.Memory.allocate(megabytes: 512, segment: DVSize.mb(64));

final buffer = memoryAllocator.uint8(width * height * 4);
memoryAllocator.reset();   // resets this arena only
frames.dispose();          // releases this arena only
```

`DV.Memory.allocate` accepts the same parameters as the `DVPlatformMemory`
constructor (`gigabytes`, `megabytes`, `profile`, `segment`, `touchPages`) and
applies the per-target defaults and ceilings from configuration before
allocating. The factory also registers each live arena so diagnostics,
performance contracts, and the Studio memory panel can report per-arena and
aggregate usage. `DVPlatformMemory(...)` remains directly constructible;
factory-created arenas are simply the instrumented path.

## Configuration

Configuration supplies defaults and per-target ceilings that
`DV.Memory.allocate` applies to every arena it creates; it does not create a
global arena itself.

```yaml
dartvel:
  memory:
    budget: 4GB              # default budget when allocate() omits a size
    segment: 256MB
    touchPages: desktop      # commit physical pages at startup; never on
                             # mobile/embedded (OOM-killer pressure), no-op web
    targets:
      web:      { budget: 512MB, segment: 128MB }
      android:  { budget: 512MB, segment: 64MB }
      ios:      { budget: 512MB, segment: 64MB }
      tizen:    { budget: 128MB, segment: 32MB }
      webos:    { budget: 128MB, segment: 32MB }
      sony-elinux: { budget: 256MB, segment: 32MB }
```

Device profiles may override memory settings; `dartvel doctor` validates the
configured budget against the device profile's declared RAM.

## Platform semantics

- Preallocation is best-effort by contract. Each arena's `securedBytes`
  reports the capacity actually granted; applications size workloads from it.
- On native targets, segment addresses are stable and may be passed to
  isolates and generated Rust/FFI bindings for zero-copy shared-memory
  processing. On web, per-segment chunks align with worker transfer
  boundaries.
- `int64` scalars and lists are Supported on native and web-wasm, Supported
  with limitations on web-js (transparent float64 backing, exact to 2^53 —
  the ceiling of `int` under dart2js). Bitwise index math stays within
  32-bit-safe ranges on JS.
- `reset()` invalidates all previously handed-out scalars and slices; use
  after each processing job instead of reallocating.

## Diagnostics

Typed and explained, consistent with build validation:

```text
DV-MEMORY-001  Configured budget not fully secured (asked 4GB, granted 1.5GB).
DV-MEMORY-002  Arena exhausted; increase budget, reset(), or reduce workload.
DV-MEMORY-003  int64 requested on web-js; use intList()/int32()/float64().
DV-MEMORY-004  touchPages enabled on a mobile/embedded target.
```

Performance contracts add memory-arena metrics: secured capacity, high-water
usage, reset frequency, and segment fragmentation. Studio exposes the same
signals in a memory panel.

---

# Compute: Workers and Native Offload

Stability: `Draft` · Status: `Partial`

Worker isolates enter as `DVEntry.worker` with the minimal boot (*Application Entry*).

Three things in this specification do heavy work on the client and none of
them names the others. Package Structure binds Rust through FFI. Platform
Memory reserves arenas large enough that whatever fills them is not cheap.
And every page in the UI section assumes the frame budget is intact while an
import is parsed, a report is aggregated, or an image is decoded.

Dart's answer is an isolate. The web has no isolates, and a framework that
says "use an isolate" has told half its targets nothing.

## One surface, and the pool is not the caller's problem

```dart
final DVWorkerResult<Ledger> result = await DV.Workers.run(
  parseLedger,
  input: bytes,
  onProgress: (DVProgress progress) => parsing.value = progress.fraction,
);
```

A task is a top-level or static function with typed input and output, because
that is what can cross an isolate boundary and what a web worker can be handed.
A closure over the calling scope cannot, and is a compile-time error naming the
capture rather than a runtime send failure naming a port.

Progress and cancellation are the typed events Background and Durable Work
already defines. A worker is not a job — it is in-process, it does not survive
a restart, and it has no queue — but a caller watching one should not have to
learn a second vocabulary for "it is 40% through" and "stop".

The pool is sized from the device profile, the same declaration Platform
Memory sizes arenas from. Four cores on a desktop and one on a television is
not a tuning parameter an application should carry, and a pool sized from
`Platform.numberOfProcessors` on an embedded board is how a kiosk's UI loses
its frame budget to its own background work.

## What a worker is, per target

| Target | Mechanism | Label |
|---|---|---|
| Android, iOS, desktop, embedded | isolate | `Supported` |
| Web | web worker | `Supported with limitations`¹ |
| Targets without threads | inline on the calling isolate | `Unsupported → inline`² |

¹ A web worker communicates by structured clone — the input is **copied**, not
shared — unless the buffer is transferable, and shared memory needs
cross-origin isolation the page may not have. That distinction is reported
through capability rather than hidden, because a design that assumed sharing
and got copying is slower in a way no profile explains.

² Running inline is the honest degradation: the work still happens and the
result is still correct, the frame budget is what is lost. It is reported once
through `DV.log` rather than silently, so "why does this stutter only here" has
an answer.

## Rust kernels and zero-copy

On native targets a worker may call generated Rust bindings, and a Platform
Memory arena may be passed to one without copying: arena addresses are stable
and outside the Dart heap, which is what makes them shareable in the first
place. On the web the same call marshals through the worker boundary, and the
capability report says so rather than leaving a performance difference to be
discovered.

This is the join the three sections were missing: an arena is where the data
sits, a Rust binding is what processes it, and a worker is where that happens
without the UI waiting.

## When native offload is warranted

"Rewrite every hot path in Rust" is the instinct, and the published measurements
do not support it as a rule. **Dart AOT is not an interpreted runtime.** Every
large Rust-rewrite win cited in this space replaced one: Pydantic v2 about 17×
over CPython, Oxc 40× over Babel and 50–100× over ESLint, Tailwind's Oxide over
100× incremental against PostCSS. The one case where Rust attacked an
*already-compiled* path — Ruby's YJIT, itself written in Rust — produced 15–26%
end to end on Rails, not 17×.

On JSON decode, measured 2026-09-20 on an M4 Pro against Dart 3.14, Rust 1.98.1,
Go 1.25.14 and Node 24.21, Dart runs at 360–720 MB/s against Rust's 880–1520:
2.1–3.3× off, and **ahead of Go on every dataset**. Moving JSON across an FFI
boundary would spend the copy and the crossing to chase a gap that small.

So a hot path moves to Rust when **all three** hold. Any one alone is how a
codebase acquires a Rust dependency that makes it slower:

1. **Batchable.** The work crosses the boundary once, not per element. Per-pixel,
   per-row and per-token crossings are the shape that loses.
2. **Instruction-shaped.** SIMD, vector or cryptographic-primitive work, not
   pointer-chasing. Tree walks, string assembly and map lookups do not qualify.
3. **Measured.** A Dart baseline exists, is committed as a benchmark, and is more
   than 5× off native. A rewrite without a baseline cannot be shown to have
   worked and cannot be defended when it regresses.

```bash
dartvel bench <path>        # run the committed baselines
dartvel bench --compare     # the Dart baseline against the native implementation
```

A native implementation with no committed Dart baseline is `DV-WORKER-006`, a
build warning. The benchmark is the justification; without it the decision is
taste.

## The verdict today

| Path | Verdict | Basis |
|---|---|---|
| Crypto, hashing, JWT | **Rust** | 5–8× measured; AES-NI and SHA-NI are not reachable from Dart at all |
| Compression | **Rust** | same class; no Dart benchmark published, recorded as unverified |
| Image decode, resize, transform | **Rust** | 2,280 ms against 142 ms, about 16× |
| Vector similarity, embedding math | **Rust** | SIMD dot products; no Dart benchmark published |
| OTA patch generation and apply | **Rust** | batch, CPU-bound |
| JSON, protobuf, msgpack | **Dart** | 2.1–3.3× off Rust, ahead of Go; the boundary eats the delta |
| Query building, SQL generation | **Dart** | microseconds against a network round trip |
| Routing and URL matching | **Dart** | a trie walk on short strings; the crossing costs as much as the work |
| Template and expression evaluation | **Dart** | pointer-chasing, not instruction-shaped |
| Validation | **Dart** | Pydantic's 17× came from replacing interpreted Python |
| Date, time and i18n formatting | **Dart** | correctness and ICU data, not throughput |
| Reactive UI diffing | **Dart** | per-frame and fine-grained, the worst boundary shape |

One measurement in the image case is worth stating on its own, because it
contradicts the usual advice: the **isolate** variant was *slower* than the
inline one, 4,609 ms against 2,280 ms. Isolates fix jank, not throughput. A
section that recommends an isolate for heavy work should say which of those two
problems it is solving.

Dartvel's Rust backend is not in scope here. Axum and Tokio are the backend
because the backend is a server, which is a different argument from offloading a
client hot path.

## Diagnostics

| Code | Reason | Level |
|---|---|---|
| `DV-WORKER-001` | a task ran inline because the target has no threads | `info`, once per boot |
| `DV-WORKER-002` | a task captured state it cannot send; make it top-level or static | build `error` |
| `DV-WORKER-003` | heavy synchronous work detected on the UI isolate | `warning` (analyze) |
| `DV-WORKER-004` | shared memory unavailable; input was copied to the worker | `info`, once |
| `DV-WORKER-005` | the pool is saturated and tasks are queueing behind it | `warning` |
| `DV-WORKER-006` | a native implementation has no committed Dart baseline to justify it | build `warning` |

`DV-WORKER-003` is the one that earns the section. It lands in `dartvel
analyze performance`, which is the existing command, next to the frame-budget
diagnostics already there.

## Deliberately absent

- **A thread pool an application configures by number.** The device profile
  knows what the device is; a hand-tuned count is wrong on the next device.
- **Long-lived background execution.** A worker is in-process and dies with
  the process. Work that must outlive it is a job, and Background and Durable
  Work owns that — including the platform limits `@DVClientCron` documents.
- **Shared mutable state between workers.** Arenas are passed, not shared
  concurrently; two workers writing one arena is a data race Dart's own model
  exists to prevent.

---

# Kiosk Mode

Stability: `Contract` · Status: `Partial`

`DV.run` arms the watchdog in phase 1, applies the declared kiosk policy in phase 3 and opens kiosk windows in phase 5 (*Application Entry*), so no frame of unlocked UI is ever shown.

(The `## Bindings` subsection declares Stability `Draft`; every other
subsection inherits the section labels, per Specification Status.)

Kiosk has two scopes, and everything below applies to both unless a rule says
which:

- **`device`** — the whole device is the kiosk. One application, one display
  or all displays, no windows (`open()` presents in place, `DV-WINDOW-002`).
- **`display`** — one window owns one display in kiosk mode and the
  application keeps ordinary windows on the others. The window kind is
  specified in Multi-Window › Kiosk windows; the policy it obeys is specified
  here.

A kiosk is a device — or a display — that runs one application for whoever
walks up to it: lobby displays, point-of-sale, self-checkout, ticketing,
wayfinding, medical intake, factory HMI, the customer-facing screen beside a
cashier. Kiosk mode is the set of guarantees that make that true — the
application fills the display, cannot be left by the user, restarts if it dies,
forgets each user when they walk away, and can be operated and exited by staff
without a keyboard hanging off the back.

## Kiosk restricts the surface, not the content

Kiosk mode changes what the *device or display* permits — fullscreen, input
confinement, no OS chrome, no escape, no second window on that surface — and
nothing about what the *application* permits. Routes still run their
middleware; policies still apply; tenant and locale resolve normally; a deep
link that would be refused outside kiosk is refused inside it. Nothing in this
section is a security boundary for application data; the Authorization and
Sensitive Model Fields sections are. Kiosk is a boundary for the *user's
ability to leave*.

## Two ways in

**Declared.** Configuration or a device profile sets the policy, and the built
artifact starts in kiosk at boot. This is the production path: boot-to-app on
eLinux images, Android lock-task launchers, Windows assigned access, TV
single-app profiles. There is no window of unlocked UI at startup.

```yaml
dartvel:
  kiosk:
    enabled: true
    scope: device
    home: /welcome
```

In `display` scope, the declaration names the kiosk windows — the route each
shows, the display it owns, the policy it obeys — and they open at boot before
anything else:

```yaml
dartvel:
  kiosk:
    enabled: true
    scope: display
    policies:
      customerDisplay:
        home: /customer-display
        routes: { allow: [/customer-display/**] }
        session: { idleTimeout: 60s, onIdle: reset }
        exit: { method: adminAuth }
    windows:
      customer:
        route: /customer-display
        display: Customer            # a display name from the device profile,
                                     # or primary | secondary | index:N
        policy: customerDisplay
```

Named policies are available to code as `DVKioskPolicies.customerDisplay`, so
a kiosk window opened at runtime (`DV.Window.open(..., kind: kiosk)`) uses a
declared policy rather than an ad-hoc one. There is no policy that is not in
the declaration.

**Runtime, under the declared policy.** `DV.Platform.display.kiosk` (device
scope) and `win.kiosk` (display scope) transition between kiosk and a
supervised *staff mode* for maintenance, configuration and troubleshooting.
Neither can enable kiosk where the policy did not declare it, and neither can
disable kiosk without satisfying the declared exit method. A build with no
kiosk policy has no kiosk runtime: the calls exist, report `DV-KIOSK-005`, and
change nothing.

```dart
DV.Platform.display.kiosk.state       // DVSignal<DVKioskState> — device scope
DV.Platform.display.kiosk.policy      // DVKioskPolicy, read-only
DV.Platform.display.kiosk.enforcement // DVKioskEnforcement — what the device honours

await DV.Platform.display.kiosk.exit(DVKioskExitRequest.pin('4821'));
await DV.Platform.display.kiosk.resume();
await DV.Platform.display.kiosk.resetSession(reason: DVKioskResetReason.idle);

customer.kiosk!.state                 // the same shape, per window — display scope
DV.Window.kiosks                      // DVSignal<List<DVWindow>>

enum DVKioskState { off, active, staffMode, resetting, locked, failed }
```

`enableKiosk()`, `disableKiosk()`, `isKiosk` and `isFullscreen` on
`DV.Platform.display` remain valid as sugar over `kiosk.resume()`,
`kiosk.exit(...)`, and `kiosk.state`. `DV.Kiosk` is the alias per the proxy
pattern. In `display` scope `DV.Platform.display.kiosk` refers to the device,
which is *not* in kiosk; the windows that are appear in `DV.Window.kiosks`.

## Policy

```yaml
dartvel:
  kiosk:
    enabled: true
    scope: device                     # device | display
    home: /welcome                    # attract / idle-return route
    routes:
      allow: [/welcome, /order/**, /help]   # default: all application routes
      external: block                 # block | allowlist
      externalAllow: []
    input:
      systemGestures: block           # edge swipes, home, recents, app switch
      hardwareKeys: block             # except accessibility keys, always
      shortcuts: block                # OS and browser shortcuts
      clipboard: disabled
      textSelection: disabled
    session:
      idleTimeout: 90s
      idleWarning: 15s                # countdown route/overlay before reset
      onIdle: reset                   # reset | home | none
      clearOnReset: [signals, forms, sharedStore, auth, clientCache]
    display:
      fullscreen: true
      hideCursor: auto                # auto (touch-only) | always | never
      screenDim: 5m                   # burn-in / power; 0 disables
      wake: onTouch
    windows: false                    # device scope: no windows (alias of
                                      # windowing.kiosk.allowWindows); in display
                                      # scope, `windows:` is the kiosk-window map
    notifications: suppress           # system-level; in-app inbox still works
    updates:
      apply: maintenanceWindow        # immediate | maintenanceWindow | staffMode
      window: "02:00-04:00"
    exit:
      method: pin                     # none | pin | gesture+pin | adminAuth | remote | hardwareCombo
      pin: secret:KIOSK_EXIT_PIN      # a DV.Secrets reference, never a value
      gesture: cornerTaps(5)
      maxAttempts: 5
      lockoutFor: 10m
      audit: true
```

In `display` scope the same keys live under `policies.<name>`, with two
differences the scope forces: `session.clearOnReset` may not contain `auth` or
an un-namespaced `sharedStore` (see Sessions), and `input.hardwareKeys`
defaults to `passthrough` (see Enforcement).

Device profiles may set or override any of this and are where displays get
their names (`displays: { Customer: { index: 1 } }`). A runtime `exit()` never
changes policy, only state. `dartvel doctor` validates that the declared
policy is enforceable on each configured target and that every declared kiosk
window's display exists in the profile.

## Sessions

A kiosk serves strangers in sequence, so **a session is anonymous and
disposable by default**. The idle reset — and any explicit `resetSession()` —
clears everything listed in `clearOnReset` and then navigates to `home`. After
reset, nothing a previous user typed, viewed, or authenticated is reachable
from that kiosk.

What a reset may clear depends on scope, and the difference is the point:

| `clearOnReset` entry | `device` scope | `display` scope |
|---|---|---|
| `signals` | all page and global signals | the kiosk window's page signals |
| `forms` | all | the kiosk window's |
| `sharedStore` | the whole store | keys under `kiosk.<name>.*` only |
| `auth` | `DV.Auth.signOut()` | **not permitted** — the session is the staff window's |
| `clientCache` | all | entries tagged to the kiosk window's routes |

A display-scoped policy that lists `auth` or an un-namespaced `sharedStore`
fails validation: a customer display timing out must not sign the cashier out.

- `idleWarning` presents a generated countdown (built from `DVBox`/`DVText`,
  restyleable) so a slow user is not cut off without notice.
- `onIdle: home` returns to the attract route without clearing state — for
  informational displays with no user data. `dartvel analyze` flags it when
  models with `sensitiveField` are reachable from allowed routes
  (`DV-KIOSK-009`).
- Reset is a transaction over local state: partial resets are not observable.
- Reset emits `DV.lifecycle.kiosk` transitions (`resetting → active`) — per
  window in display scope — and an observability event with the reason, never
  with user data.
- State a kiosk window shows *from* the staff window (the cart on a customer
  display) travels through model sync or shared keys the staff window writes
  under `kiosk.<name>.*`. A reset clears the kiosk side; the staff window's
  next write repopulates it. The staff window never has to know a reset
  happened.

## Exit protection

Exit is the one thing kiosk must make hard, and the one thing staff must be
able to do. The methods are a closed set:

| Method | Meaning | Where it degrades |
|---|---|---|
| `none` | device management owns exit; the app never exits itself | — |
| `pin` | numeric secret from `DV.Secrets` | never |
| `gesture+pin` | hidden gesture reveals the pin prompt | touchless devices → `pin` via hardware combo |
| `adminAuth` | `DV.Auth` session passing `DVPolicyAction.exitKiosk` | offline device → `pin` fallback if configured |
| `remote` | fleet command via `device.fleet.*` | disconnected device → cannot exit remotely |
| `hardwareCombo` | declared key combination | devices without keys |

Rules:

- Attempts are rate-limited (`maxAttempts`, `lockoutFor`); the lockout is
  `DVKioskState.locked`, visible on the kiosk and reported.
- Every attempt, success or failure, is an audit event with actor (if any),
  method, and outcome. The pin value never appears anywhere.
- The pin is a `DV.Secrets` reference resolved on device from the secure store;
  it is not in `pubspec.yaml`, not in the bundle, and rotates through the
  ordinary rotation hook.
- Staff mode is a state, not an unlock: the application is still running, still
  fullscreen by default, with the policy's restrictions lifted and a visible
  staff banner. `resume()` returns to kiosk and resets the session.
- In `display` scope, `adminAuth` is the natural method and needs no prompt on
  the kiosk display: the request comes from a peer window whose authenticated
  session passes `DVPolicyAction.exitKiosk`. The customer display never shows
  a pin pad unless its policy says `pin`.
- Deep links, notifications and OS intents do not constitute an exit path:
  under kiosk they are honoured only within `routes.allow`.

## Health and fleet

Kiosk composes with the embedded capabilities rather than duplicating them:

- `autostart` and `restartOnFailure` are honoured by the target's supervisor
  (systemd unit on eLinux images, lock-task launcher on Android, assigned
  access on Windows).
- The watchdog is armed on boot with `reason: 'startup'` and heartbeat runs
  from the application lifecycle; a missed heartbeat restarts the application,
  and a restart loop (more than `n` in `m` minutes) enters a generated
  diagnostics screen instead of looping forever (`DV-KIOSK-008`).
- Fleet commands: `kiosk.reload`, `kiosk.exit`, `kiosk.lock`, `kiosk.staffMode`,
  `kiosk.resetSession`, `kiosk.screenshot` (policy-gated; never during a
  visible user session). In display scope each command addresses a named kiosk
  window.
- OTA: `updates.apply: maintenanceWindow` defers `DV.Updates.apply()` to the
  window; `staffMode` applies only when staff are present; `immediate` is for
  displays with no user session. A forced update outside the window shows the
  generated update UI and resets the session first.

## Enforcement

What a device can actually enforce is a capability, reported honestly:

```dart
final e = DV.Platform.display.kiosk.enforcement;   // or customer.kiosk!.enforcement
e.fullscreen;        // can hold fullscreen
e.escapeBlocked;     // user cannot reach the OS from the app
e.systemGestures;    // edge/home/recents intercepted
e.hardwareKeys;      // power/volume/home intercepted
e.singleApp;         // OS prevents other apps from surfacing
e.strength;          // DVKioskStrength: device | supervised | fullscreenOnly
e.inputScope;        // DVKioskInputScope: device | display — display scope only
```

`inputScope` exists because a keyboard is a device and a touchscreen is a
display. Touch on an owned display is confinable per display wherever the OS
reports which display a touch came from; pointer input is confinable while the
kiosk window is focused; hardware keys and OS shortcuts are device-wide or
nothing. A display-scoped policy that blocks `hardwareKeys` therefore either
blocks them for the whole device — which the staff terminal will notice — or
not at all, and `enforcement.inputScope` says which (`DV-KIOSK-010`). The
honest default for display scope is `input.hardwareKeys: passthrough` with
touch and pointer confinement.

| Target | Mechanism | Strength | Label |
|---|---|---|---|
| eLinux (Sony) image / bundle | DRM/EGL fullscreen, no compositor, systemd supervision | `device` | `Supported` |
| Android (device owner / DPC) | Lock Task Mode, launcher replacement | `device` | `Supported` |
| Android (no device owner) | screen pinning | `supervised` | `Supported with limitations`¹ |
| iPadOS / iOS | Single App Mode via MDM; Guided Access | `device` / `supervised` | `Supported with limitations`² |
| Windows | Assigned Access / shell replacement; fullscreen + key hooks | `device` / `supervised` | `Supported with limitations`³ |
| macOS | fullscreen + presentation options | `fullscreenOnly` | `Supported with limitations` |
| Linux desktop | fullscreen; compositor-dependent gesture blocking | `supervised` | `Supported with limitations` |
| Tizen / webOS | single-app TV model; launcher/boot config | `device` | `Supported with limitations`⁴ |
| Web / PWA | Fullscreen, Keyboard Lock and Pointer Lock APIs | `fullscreenOnly` | `Supported with limitations`⁵ |
| Browser extension | not applicable | — | `Unsupported` |
| Watch | not applicable | — | `Unsupported` |
| Terminal (`-cli`/`-tui`) | full-screen alternate buffer; escape is the shell's | `fullscreenOnly` | `Supported with limitations` |

Display scope adds a requirement rather than a row: it needs
`capability.displayKiosk`, which requires multi-window and addressable
displays — the Windows, macOS and Linux rows (labelled per the Multi-Window
matrix) and eLinux multi-head configurations, where per-output DRM makes it the
strongest case. Everywhere else `scope: display` degrades to the in-place
fullscreen page described in Multi-Window › Kiosk windows.

¹ Screen pinning can be exited by the user with a known gesture; the app
reports `strength: supervised` and `DV-KIOSK-001`.
² iOS cannot enter Single App Mode programmatically; the declared policy is
realized by MDM, and the runtime API can only detect it. Guided Access is
user-managed and reported as `supervised`.
³ Assigned Access requires a provisioned account; without it the app is
fullscreen with key hooks and reports `supervised`.
⁴ TV platforms are single-app by construction, but exit is the remote's home
button and is not interceptable on consumer sets; kiosk on TVs means "boot to
app and return to it", reported as such.
⁵ The browser reserves `Esc` and cannot be prevented from leaving fullscreen;
`fullscreenOnly` is the honest label. Dedicated browser kiosk modes (launch
flags, ChromeOS kiosk apps) raise it to `device` when detected.

`Unsupported` appears here where it does not in the windowing matrix because
kiosk *is* the capability — there is no "present it another way" fallback for
locking a watch. The API still exists on those targets and reports
`DV-KIOSK-004`.

## Diagnostics

```dart
enum DVKioskDegradation {
  none, enforcementReduced, exitWeaker, noPolicy, unsupportedTarget,
  routeBlocked, bindingMissing, lockedOut, inputScopeWidened,
}
```

| Code | Reason | Level |
|---|---|---|
| `DV-KIOSK-001` | requested enforcement reduced (e.g. `device` → `supervised`) | `warning` at boot, once |
| `DV-KIOSK-002` | exit method degraded (e.g. `gesture+pin` → `pin` on touchless device) | `info` |
| `DV-KIOSK-003` | exit attempt failed; lockout after `maxAttempts` | `info`, audited |
| `DV-KIOSK-004` | kiosk requested on a target without kiosk capability | `info` |
| `DV-KIOSK-005` | runtime kiosk call with no declared policy | `warning` |
| `DV-KIOSK-006` | route outside `routes.allow` requested and blocked | `debug` |
| `DV-KIOSK-007` | native kiosk binding missing or refused | `error` |
| `DV-KIOSK-008` | restart loop detected; diagnostics screen shown | `error` |
| `DV-KIOSK-009` | `onIdle: home` with sensitive fields reachable from allowed routes | `warning` (analyze) |
| `DV-KIOSK-010` | display-scoped input confinement is device-wide on this platform | `warning` at boot, once |

`DV-KIOSK-001` and `010` fire once per boot, not per interaction: reduced
enforcement is a deployment fact the operator needs to know, not a stream.
`dartvel doctor --target <t>` reports the same findings before the build ships.

## Accessibility under kiosk

Kiosk blocks *escape*, never *access*. Switch control, screen readers,
hardware-key navigation and high-contrast/reduced-motion settings remain
available; `input.hardwareKeys: block` explicitly exempts accessibility keys
and the platform's accessibility shortcut. A generated accessibility toggle
may be placed on the attract route. `dartvel test accessibility` runs against
kiosk builds with the policy applied, and an accessibility regression under
kiosk fails the release gate like any other.

## Interaction with other sections

- **Multi-Window**: in `device` scope `kiosk.windows: false` is canonical and
  `open()` presents in place (`DV-WINDOW-002`); `windowing.kiosk.allowWindows`
  remains a compatibility alias. In `display` scope the kiosk window is a
  window kind that owns its display, specified under Multi-Window › Kiosk
  windows; this section owns the policy it obeys.
- **OTA**: governed by `kiosk.updates`; forced updates reset the session first.
- **Notifications**: system notifications are suppressed on the kiosk surface;
  in-app inbox and model-sync delivery continue.
- **Secrets**: the exit pin is a device-resolved secret; kiosk shared keys are
  encrypted with the application key as elsewhere.
- **Studio**: a kiosk panel shows fleet state, enforcement per device and per
  kiosk window, exit audit, session-reset counts, and lets an authorized
  operator issue fleet commands. Screenshots are policy-gated and never taken
  during a user session.
- **i18n**: the attract route may rotate locales; a session reset returns the
  kiosk to the profile's default locale.

## Configuration precedence

`deviceProfiles.<profile>.kiosk` overrides `dartvel.kiosk`; a `--device-profile`
build selects the profile. Runtime never changes policy. `dartvel inspect kiosk
--json` prints the effective policy per target and per kiosk window, with the
source of each value.

## Bindings

Stability: `Draft` · Status: `Designed`

Generated FFI/ffigen or JNI/jnigen bindings only, per the standing rule:

- `display.enterFullscreen`, `display.exitFullscreen` (existing)
- `display.kiosk.enable`, `display.kiosk.disable`, `display.kiosk.state`
  (the existing `display.enableKiosk` / `display.disableKiosk` names remain as
  aliases) — device scope
- `window.kiosk.enable`, `window.kiosk.disable`, `window.kiosk.state` —
  display scope, together with `window.display.assign`, `window.pin` and
  `window.unpin` from Multi-Window
- `kiosk.input.lock`, `kiosk.input.unlock` — gestures, keys, shortcuts, with a
  display argument where the platform can scope them
- `kiosk.enforcement.query`
- `kiosk.supervisor.register` — autostart / restart integration
- android: `kiosk.lockTask.start`, `kiosk.lockTask.stop`
- windows: `kiosk.assignedAccess.query`
- web: generated bindings over Fullscreen, Keyboard Lock and Pointer Lock
- fleet: `device.fleet.command` carries the `kiosk.*` commands above

A missing or refusing binding fails typed (`DV-KIOSK-007`), never silently.

## Testing

```dart
DV.Test.fakeKiosk(
  policy: DVKioskPolicies.customerDisplay,
  enforcement: DVKioskEnforcement.supervised(inputScope: DVKioskInputScope.device),
);

await customer.kiosk!.exit(DVKioskExitRequest.pin('0000'));
expect(customer.kiosk!.state.value, DVKioskState.active);       // wrong pin
expect(DV.Test.kioskAuditEvents.last.outcome, DVKioskExitOutcome.rejected);
```

Idle reset is testable with a fake clock; the e2e suite runs the attract →
session → idle → reset loop on eLinux and Android runners, and the
two-display staff/customer scenario on desktop runners with virtual displays;
the accessibility suite runs with the policy applied.

## Performance contracts

Measured: boot-to-kiosk-ready time (device) and boot-to-kiosk-window-ready
(display), idle-reset duration, exit-prompt latency after gesture, watchdog
heartbeat jitter, restart-loop detection time. Diagnostics: a reset that
exceeds its budget (user-visible dead time), an attract route that allocates
per frame (burn-in displays run for years), an allowed route that navigates
externally, and a kiosk-window reset that touched state outside its namespace.

## Security

- Exit protection is rate-limited and audited; the pin is a device-resolved
  secret and never logged.
- Deep links, intents and notifications cannot leave `routes.allow`.
- Session reset is transactional; in device scope it clears auth, so a
  walk-away user's identity is unreachable afterwards; in display scope it
  cannot reach the staff session at all.
- Remote commands require fleet authentication; `kiosk.exit` remotely is
  audited with the issuing operator.
- Enforcement strength and input scope are reported, never overstated: an
  application on a `fullscreenOnly` target must not be described to an
  operator as locked.

## Deliberately absent

- **Device-owner / MDM provisioning.** Dartvel integrates with Lock Task,
  Assigned Access, Single App Mode and TV launchers; it does not replace the
  device management that provisions them. `dartvel doctor` says which is
  required.
- **A custom Android launcher.** Lock Task under a device owner is the
  supported mechanism; shipping a launcher is a product, not a framework
  feature.
- **A promise of screen-capture prevention on web.** The browser does not
  offer it; the spec does not claim it.
- **Kiosk as a runtime toggle without a declared policy.** See Two ways in.
- **Inline per-window policies.** `DVWindowKiosk.policy` names a declared
  policy, so every kiosk the device can enter is visible in
  `dartvel inspect kiosk`.
- **A kiosk manager on `DV.Window`.** Display-scoped kiosk is `win.kiosk` on a
  window and `DV.Window.kiosks` as a list; there is no `DV.Window.kiosk`
  manager object, for the same reason there is no `DVWindowManager`.

# Terminal Rendering

Stability: `Draft` · Status: `Partial`

Dual-mode selection (`--tui`, or the no-display prompt) is performed in `DV.run` phase 2, before any engine starts (*Application Entry*).

> The terminal-only targets (`<desktop>-cli`/`-tui`, `fuchsia-cli`) are paid
> from the release after 0.11.5 (see Free and paid targets under Embedded,
> Television, and Extension Build Targets). The `dartvel.terminal` opt-in, which
> links the terminal backend beside the GUI in a free desktop build, and the
> runtime surface stay in the free framework.

A Dartvel application can present itself in a terminal instead of a window,
without being a different application. The same widgets, the same pages, the
same generated model pages and Studio documents — drawn as cells rather than
pixels.

The point is not novelty. It is that a powerful application can live on a
powerful machine and be driven from anywhere: a server with no desktop, a
container, a phone over SSH. The application does not change; only where its
frames land does.

## Two ways in, and they are different

**A terminal-only build.** `dartvel build linux-cli` produces a binary that
renders in a terminal. It contains **no GUI backend at all** — not a window
that stays closed, not a fallback, nothing. It resolves the way
`sony-elinux-iso` already does: a suffix naming a base platform and a
presentation, not a new platform.

```
dartvel build linux-cli      dartvel build linux-tui
dartvel build windows-cli    dartvel build windows-tui
dartvel build macos-cli      dartvel build macos-tui
dartvel build fuchsia-cli    dartvel build fuchsia-tui
```

`-tui` and `-cli` are the same target under two names. `-tui` says what it
does; `-cli` says where it runs.

**A dual-mode build**, only when asked for. `dartvel build linux` produces a
GUI binary containing no terminal code. It carries both backends **only** if
the application opts in:

```yaml
dartvel:
  terminal: true
```

## What each build contains

| Build | GUI backend | Terminal backend |
|---|---|---|
| `dartvel build linux` | yes | **no** |
| `dartvel build linux` with `dartvel.terminal: true` | yes | yes |
| `dartvel build linux-cli` / `linux-tui` | **no** | yes |

There is no configuration under which an application gets a backend it did
not ask for. A GUI build without the opt-in is byte-for-byte what it is today;
a terminal build carries no window-server code it would never call.

## Nothing is carried by an application that did not ask

This is a constraint on the implementation, not a preference. A rendering
backend costs binary size for every user who never reaches it, so the
presentation is resolved at **build time** — from the `-cli`/`-tui` suffix or
the `dartvel.terminal` key — and only the backends an application asked for
are linked. The default on every desktop target is GUI alone.

That rules out the obvious shortcut of always shipping both and choosing at
startup. It is simpler, and it makes every application pay for a capability
most of them will never use.

## How a dual-mode application starts

For an application that opted into both, launching from a shell:

1. **GUI by default.** A terminal is where the command was typed, not
   necessarily where the application belongs.
2. **`--tui` starts in the terminal**, skipping the GUI entirely. This is the
   explicit path, and it is the one to reach for over SSH.
3. **No display available, and the application offers both** — a machine with
   no desktop installed, a headless container, a bare SSH session — the
   application says so and offers the alternative rather than choosing for the
   user:

   ```
   No display server is available.
   This app can run in your terminal instead. Continue in TUI mode? [Y/n]
   ```

The prompt exists because both silent answers are wrong. Silently redrawing as
text is indistinguishable from a bug at the moment it happens, and failing
outright wastes a capability the application was built with. Asking costs one
keystroke and is unambiguous.

An application that did **not** opt into terminal rendering has none of this:
no prompt, no flag, no branch. It fails to find a display exactly as it does
today.

## What the application can observe

```dart
DV.Platform.surface            // DVRenderSurface.gui | DVRenderSurface.terminal
DV.Platform.terminal           // null unless surface is terminal
DV.Platform.terminal.size      // columns and rows, as a signal
DV.Platform.terminal.graphics  // DVTerminalGraphics.kitty | .ansi
```

`DV.Platform` stays the stable surface, as it does for every other platform
capability; a terminal is another thing it reports on rather than a namespace
of its own.

`size` is a signal, so a layout responds to a resized terminal through the same
reactive path a resized window uses, not a parallel one.

## What a terminal costs

Stated rather than glossed, because a rendering mode that pretends to be
lossless is worse than one with documented edges:

- **Fidelity depends on the terminal.** Full-quality rendering uses the Kitty
  graphics protocol; where it is unavailable, rendering degrades to ANSI cells,
  which is coarser. Which one is active is reported by
  `DV.Platform.terminal.graphics` rather than guessed at.
- **Frames cost bandwidth over a slow link.** A 60fps animation redrawn across
  SSH is not free the way a local compositor is.
- **Pointer input is whatever the terminal reports**, and some report none.

## Windows in a terminal

`DV.Window.open(...)` is not a special case here. Terminal rendering is a
surface with a particular set of capabilities, and the windowing model already
describes what happens when a surface cannot honour a request: it presents the
route another way and reports why.

In a terminal, `open()` **navigates** — the route is presented as a page, with
`DVWindowPresentation.page` and `DVWindowDegradation.capabilityUnsupported`
(`DV-WINDOW-001`), exactly as on a phone. Application code does not branch on
whether it is in a terminal; it observes the presentation it got, the same way
it already does everywhere else.

### Why not spawn a second terminal

It is the obvious idea and it defeats the purpose. Opening a new terminal
*emulator* window requires a window server — which is the thing terminal
rendering exists to work without. On the machine where this matters most, a
server reached over SSH, there is exactly one pty and nothing to spawn into.

A multiplexer is the one honest exception: where the application is running
under `tmux` or similar, real additional surfaces exist and a window request
could be given one. That is a capability to detect, not to assume, and it is
deliberately left out of the first implementation. A feature that works only
under one multiplexer, and silently degrades everywhere else, is harder to
reason about than one that always navigates.

So the rule is: **navigate, and say so.** If multiplexer surfaces are added
later they raise the presentation from `page` to `window` for applications that
already work either way, because those applications were reading the
presentation rather than assuming it.

### Tab workspaces

`DVTabWorkspace` needs no terminal-specific behaviour. Tabs are a layout, and a
layout renders in cells as readily as in pixels. Tearing a tab out into its own
window degrades the same way `open()` does, and for the same reason.

## The embedder

Terminal rendering is driven by a Dartvel fork of a Flutter terminal embedder,
maintained the way the television and embedded forks are: pinned to the Flutter
version Dartvel ships, patched where upstream is short.

Upstream is a research project and does not need to already do everything —
that is what the fork is for. Producing a distributable binary rather than only
a development run, and whatever else Dartvel requires, is work the fork carries
rather than a reason to wait.
# 3D Scenes

Stability: `Draft` · Status: `Partial`

Dartvel applications get real-time 3D — product viewers, configurators,
data visualization, signage, games — rendered by Impeller through Flutter
GPU, with the same conventions as everything else in the platform: typed and
generated, signal-reactive, asset-validated at build time, degradation
reported rather than silent, and no new primitive.

## The viewport is a box

```dart
@DVPage(title: 'Espresso M3')
Widget _productPage(BuildContext context) => DVBox.list([
    DVText('Espresso M3').modifier(heading),
    DVBox.scene(
      DVScene(
        environment: DVEnvironments.studio,   // IBL; procedural studio default
        nodes: [
          DVModel3D(DVScenes.espressoM3)
              .rotationY(context.signal(0.0)) // a signal is a valid argument
              .animation(DVAnimations.espressoM3.steamLoop),
          DVCamera.orbit(
            target: DVVec3.zero,
            distance: 2.4,
            controls: true,                   // drag/pinch orbit built in
          ),
          DVLight.directional(direction: DVVec3(-1, -2, -1)).shadows(),
        ],
      ),
    ).aspectRatio(16 / 9).rounded(12),
  ]);
```

(Expression body per the generator rule for private `@DVPage` inputs; the
field-scoped annotation lives under the `DVModel` parent per the model
conventions — there is no standalone field annotation.)

`DVBox.scene` is a layout mode like `.grid` or `.stack`: the box owns size,
modifiers, gestures and accessibility semantics; the `DVScene` owns 3D
content. Scene nodes — `DVNode`, `DVModel3D`, `DVMesh`, `DVCamera`,
`DVLight`, `DVEnvironment` — are typed scene objects, not widgets, because a
scene graph and a widget tree have different lifecycles and a pretend-widget
node would be a lie with a `build` method. Node modifiers (`.rotationY`,
`.position`, `.scale`, `.material`, `.visible`, `.onTap` via GPU picking)
follow the fluent style of `DVModifier` and accept plain values **or
signals** — a signal-valued transform re-renders the frame when it changes,
so a turntable is one derived signal and no tickers.

Rendering: PBR materials with image-based lighting, directional/point/spot
lights with shadow casting (cached shadow tiles for static geometry), and a
blended animation system — surfaced as typed Dartvel API over the pinned
engine, not re-implemented.

## Assets: imported at build, typed at use

```text
assets/
  models/espresso_m3.glb
  materials/brushed_steel.fmat
  environments/showroom.hdr
```

`dartvel build` (and incrementally, `dartvel dev`) runs the import pipeline —
the engine's native-assets/data-assets build hooks, wrapped so applications
never configure them — and generates:

```dart
DVScenes.espressoM3                       // imported model, with its meshes
DVAnimations.espressoM3.steamLoop         // typed animation handles per model
DVMaterials.brushedSteel                  // .fmat material
DVEnvironments.showroom                   // IBL environment
```

- Import failures are build errors with codes (`DV-3D-002`), naming the file
  and the reason; a viewport cannot ship pointing at an asset that does not
  exist or did not convert.
- Custom shaders live in `shaders/` and are bundled by the same build step;
  a shader that fails to compile fails the build, per target API (Metal,
  Vulkan, GLES, WebGL2), not on the user's device.
- Asset variants (texture sizes, KTX2 compression) follow the Media Pipeline
  section's variant model; `dartvel analyze` flags textures over budget for
  the configured device profiles (`DV-3D-006`).

## Model-driven 3D

A model field can be a 3D asset, and the generated layer treats it like any
other media field:

```dart
@DVModel()
class _Product(
  final String name,
  @DVModel.model3dField(poster: true, maxSizeMb: 25) final DVFile? asset,
);

product.viewer3D()        // generated orbit viewer: DVBox.scene + camera + studio env
Product.Page()            // model page renders the viewer where the field appears
```

Uploads are validated (format, size, triangle budget) and processed by
generated jobs — poster render, optional compressed variants — through the
Media Pipeline's queue machinery. The generated viewer is an application
component like `User.Table()`: composed from `DVBox.scene`, replaceable, no
new primitive.

## Reactivity, sync, and multiplayer

Scene state is signal state; shared scene state is model state. Both rules
already exist — 3D just inherits them.

```dart
// Local: signals drive nodes directly (see the turntable above).

// Shared: a synced model binds to a node with interpolation, so remote
// transforms render smoothly under network jitter:
DVModel3D(DVScenes.kart)
    .syncTransform(kart.signal(context), interpolation: 120.ms)
```

`syncTransform` is a generated binding between a synced model's transform
fields and a node, with a fixed-delay interpolation buffer. Delivery, auth,
tenant filters and policy checks are model sync's, unchanged. There is no
scene-specific networking, no room/host API, and no second transport — a
"scene host" is an application that syncs models, which Dartvel apps already
are.

## Games: the flame_3d adapter

For game loops, Dartvel does not reinvent Flame. The optional
`dartvel_flame3d` adapter (a plugin package, per Pluggability) hosts a
flame_3d game inside `DVBox.scene`, maps Dartvel assets and signals into
Flame components, and keeps navigation, auth, billing and model sync on the
Dartvel side:

```dart
DVBox.scene.game(KartGame())   // Flame3DGame subclass; Dartvel owns the shell
```

Labelled `Experimental` on its own: flame_3d states plainly that it does not
guarantee semver, and the adapter's version pins flame_3d exactly. An
application that wants app-3D (viewers, configurators, dashboards) never
touches the adapter.

## Physics

The engine's abstract physics contract is surfaced as a typed choice, not a
Dartvel-built engine:

```yaml
dartvel:
  scene3d:
    physics: rapier        # none (default) | box3d | rapier
```

```dart
DVScene(
  physics: DVPhysics.enabled(gravity: DVVec3(0, -9.81, 0)),
  nodes: [
    DVModel3D(DVScenes.crate).rigidBody(mass: 4).collider.box(),
  ],
)
```

Backends ship prebuilt binaries for mainstream targets; exotic architectures
build from source and require a Rust toolchain — which `dartvel doctor
--target <t>` reports before the build fails halfway (`DV-3D-005`). Physics
state that must be shared follows the sync rule above; the physics world
itself is local simulation.

## Degradation: the poster contract

`DVBox.scene` never renders a hole. Where the target cannot render 3D — no
Flutter GPU on the embedder, `scene3d` disabled, GPU init failure — the box
renders the scene's **poster**: a build-time render of the scene's initial
frame (or the model field's generated poster), with typed degradation
readable on the viewport and reported once through `DV.log`.

```dart
enum DV3DDegradation { none, unsupportedTarget, disabledByConfig, gpuInitFailed, assetMissing }
```

Posters are also what Static Web Generation embeds, what the `<noscript>`
fallback shows, and what model-page SEO uses as the Open Graph image for a 3D
field — the degraded path and the crawler path are the same true image.

## Platform matrix

| Target | Renderer | Label |
|---|---|---|
| iOS | Impeller (Metal), default | `Supported` |
| Android | Impeller (Vulkan/GLES), default | `Supported` |
| macOS | Impeller — enabled by Dartvel's build config | `Supported with limitations`¹ |
| Windows | Impeller — enabled by Dartvel's build config | `Supported with limitations`¹ |
| Linux | Impeller — enabled by Dartvel's build config | `Supported with limitations`¹ |
| Web (JS and wasm) | engine WebGL2 backend; no Flutter GPU in browsers | `Supported with limitations`² |
| eLinux (Sony) | Impeller GLES on device GPU | `Experimental`³ |
| Tizen / webOS | embedder forks lack Flutter GPU today | `Unsupported` → poster⁴ |
| Watch | — | `Unsupported` → poster |
| Terminal (`-cli`/`-tui`) | cells, not pixels | `Unsupported` → poster |

¹ Impeller is not the default on desktop; `dartvel build` enables it for
`scene3d` projects and `dartvel doctor` verifies the driver story per machine.
Desktop rows carry the same upstream caveat as windowing: flag-gated upstream,
absorbed by the pinned toolchain.

² The engine's built-in WebGL2 backend runs under both CanvasKit and Skwasm
with no flags; feature gaps versus native (shadow fidelity, compressed
texture formats) are reported through capability, not discovered visually.
The flame_3d adapter's web path uses its experimental WebGPU backend and
inherits that label.

³ The signage case — a 3D product loop on a kiosk — is exactly Dartvel's
embedded identity, and exactly where GPU drivers vary most. `Experimental`
until per-board evidence exists in `docs/build-targets.md`; device profiles
declare the GPU, and `dartvel doctor --target sony-elinux` validates it.

⁴ "Unsupported → poster" is honest twice over: the capability is absent, and
the API still renders something true. No target throws.

## Configuration

```yaml
dartvel:
  scene3d:
    enabled: true
    physics: none                  # none | box3d | rapier
    assets:
      models: assets/models
      materials: assets/materials
      environments: assets/environments
      compressTextures: auto       # auto | ktx2 | off
    poster:
      generate: true
      size: 1200x630               # OG-friendly default
    budgets:                       # feed dartvel analyze / performance contracts
      frameMs: 8                   # per viewport, on the profile device
      maxDrawCalls: 300
      maxTextureMb: 128
```

## Diagnostics

| Code | Reason | Level |
|---|---|---|
| `DV-3D-001` | scene presented as poster (unsupported target / disabled / GPU init failed) | `info`, once per boot |
| `DV-3D-002` | asset failed to import or is missing at build | build `error` |
| `DV-3D-003` | shader failed to compile for a configured target | build `error` |
| `DV-3D-004` | `scene3d` API used without `scene3d.enabled` | build `error` |
| `DV-3D-005` | physics backend needs a toolchain the machine lacks | build `error` via doctor |
| `DV-3D-006` | texture/mesh over the device-profile budget | `warning` (analyze) |
| `DV-3D-007` | per-frame allocation detected in a scene callback | `warning` (analyze) |
| `DV-3D-008` | `syncTransform` bound to a non-synced model | build `error` |

## Studio and scene documents

The engine serializes scenes as documents (`.fscene`), which slots straight
into Studio's existing shape: a `DV3DSceneDocument` is stored through
`DV.Database`, rendered by the same runtime the app uses, versioned and
delivered like a `DVPageBundle` — so a signage fleet's scene can be updated
OTA without an app release, with the same idempotent-apply and
previous-bundle-rollback rules. Studio v1 exposes inspect-and-edit of node
properties; a full 3D editor canvas is a later phase and is not promised
here.

`dartvel inspect scene3d --json` is designed to list scenes, their assets,
budgets and per-target support through the project graph, like every other
inspector. `dartvel inspect` has no `scene3d` query yet.

## Testing and performance

- Golden 3D tests render with a fixed camera, the procedural studio
  environment, and deterministic time, per target renderer:
  `dartvel test golden` covers viewports like any widget.
- `DV.Test.fake3D()` substitutes a headless backend so scene *logic* (signals,
  sync bindings, physics stepping) tests without a GPU.
- Performance contracts gain: viewport frame time against `budgets.frameMs`,
  draw calls, texture memory, shader compile time at build, poster generation
  time. Diagnostics `DV-3D-006/007` land in `dartvel analyze performance`.

## Deliberately absent

- **A second realtime stack.** No scene networking, rooms, or hosts; model
  sync is the delivery system, with `syncTransform` as the binding.
- **An audio engine.** The ecosystem's FMOD integration is commercially
  licensed; Dartvel does not bundle a licensing obligation into a framework
  feature. Audio remains pluggable.
- **A Dartvel-built renderer or physics engine.** Pinned engines behind a
  typed surface, per the `go_router` precedent.
- **Scene nodes as widgets.** Widgets lay out; nodes render. `DVBox.scene` is
  the one place the trees meet.
- **AR/VR/XR as part of *this* section.** Spatial presentation has a different
  input, display and permission model, so it is its own section — see XR —
  Spatial Presentation, which builds on this one rather than extending it.
- **A promise of `Contract` stability today.** Upstream is experimental and
  says so; this section is `Draft` until Flutter GPU stops renaming its
  verbs, and the promotion to `Contract` is a status change, not a redesign.

---

# XR — Spatial Presentation

Stability: `Draft` · Status: `Partial`

(The `## Bindings` subsection declares Stability `Draft`; every other
subsection inherits the section labels, per Specification Status. `Draft`
because every platform surface this section sits on is either flag-gated,
community-maintained, or moving between OS releases; the Dartvel surface is
designed to be promoted to `Contract` without change.)

XR is not a new kind of application. It is a new **surface** for three things
Dartvel already has: a window is a route (Multi-Window), a scene is a box mode
(3D Scenes), and a surface that cannot honour a request presents the route
another way and says why. Headsets and glasses add three ways to present a
route in space — as a panel, as a volume, as an immersive space — and this
section defines those three, what they degrade to everywhere else, and what
the platforms actually enforce.

## Three presentations, one verb

| Presentation | What it is | How it is asked for | Where XR is absent |
|---|---|---|---|
| **panel** | a 2D route floating in space; what the OS auto-spatializes | `DV.Window.open(route)` — nothing new | an ordinary window or page |
| **volume** | a bounded 3D region showing a scene page | `DV.Window.open(route, kind: DVWindowKind.volume)` | the scene as a `DVBox.scene` viewport in a window or page (`DV-WINDOW-014`) |
| **immersive** | a scene that surrounds the user: passthrough (AR) or full (VR) | `DV.Window.open(route, kind: DVWindowKind.immersive)` | a fullscreen scene page (`DV-WINDOW-015`) |

A panel is not a new kind: every Dartvel window is a panel on a headset, which
is why an existing application arrives on Android XR, Horizon OS and visionOS
with no XR code at all, exactly as those platforms' compatibility modes intend.
`volume` and `immersive` are new kinds, and `open()` still never fails: on a
phone, a desktop, a television or a terminal they present as the table says,
reported through the same degradation channel as every other kind.
**Application code never branches on whether it is in a headset.**

A volume or immersive route's page returns a `DVScene` through `DVBox.scene`,
and the same page renders as a viewport when it is not in space. One page,
three presentations; the scene is written once.

```dart
final showroom = await DV.Window.open(
  DVRoutes.showroom,
  options: DVWindowOptions(
    kind: DVWindowKind.volume,
    volume: DVVolumeOptions(size: DVVec3(1.2, 0.8, 0.8)),
  ),
);

final tour = await DV.Window.open(
  DVRoutes.factoryTour,
  options: DVWindowOptions(
    kind: DVWindowKind.immersive,
    immersion: DVImmersion.passthrough,   // passthrough | full
  ),
);

tour.presentation;      // window | page | dialog | overlay | volume | immersive
tour.degradation;       // none, or why it is not what was asked
tour.codes;             // DV-WINDOW-015 where the target has no immersive space
```

Immersive spaces are exclusive: one at a time per application, owned by the
window that opened it, closed when that window closes. Panels and volumes
coexist with an immersive space where the OS allows (visionOS mixed spaces,
Android XR full space with panels) and hide where it does not, reported once.

**`volume` and `immersive` are spatial-only kinds**, and this section is
`Designed` precisely because nothing assigns them yet. They join `DVWindowKind`
and `DVWindowPresentation` as part of this contract, and the first target that
can present in space is what makes them reachable. They are deliberately *not*
new `DVWindowDegradation` members: a degradation nothing can set is the defect
four window degradations already shipped with, so `DV-WINDOW-014` and
`DV-WINDOW-015` are reported on the window's `codes` — the same treatment
`DV-WINDOW-011` and `DV-WINDOW-012` get, and for the same reason.

## Placement is still not the contract

The multi-window rule holds in space: Dartvel does not position panels or
volumes. The OS places them and the user moves them; the only hints are the
volume's requested size and, for immersive scenes, the user's origin.

Pinning and persistence of panels are OS features with different guarantees per
platform — visionOS and Horizon OS persist pinned windows across reboot,
Android XR restores a bounded number — and `capability.spatial.persistence`
reports which, rather than the framework pretending to remember placements it
cannot (`DV-XR-004`).

## Anchors

Content that must stay where the world is — a virtual sign on a real wall, a
product on a real counter — uses anchors, and anchors are typed data on scene
nodes:

```dart
DVModel3D(DVScenes.priceTag).anchor(DVAnchor.plane(DVPlane.vertical))
DVModel3D(DVScenes.demoUnit).anchor(DVAnchor.image(DVMarkers.counterTag))
DVModel3D(DVScenes.sign).anchor(DVAnchor.world(id: 'lobby-sign'))
```

- Plane, image/marker, hand and world anchors as a closed set per platform
  capability; an unsupported anchor type degrades to an unanchored node at the
  scene origin and reports `DV-XR-002`.
- **World anchors persist through the shared window store** under `xr.anchors.*`
  — encrypted with the application key like everything else in that store — and
  through the OS's own persistence where it exists. A world anchor that cannot
  be re-localized on relaunch reports (`DV-XR-003`) rather than drifts.
- **Shared anchors are model state.** Two headsets seeing one sign is model
  sync: an anchor's transform is a synced model bound with `syncTransform`
  (3D Scenes), with cloud-anchor providers as adapters behind it. There is no
  XR-specific networking, per the one-realtime-system rule.

## Input

Spatial input arrives through the modifiers that already exist. `.onTap()`
fires on gaze-and-pinch, hand-ray select, or controller trigger; `.onHover()`
fires on gaze or ray hover where the platform exposes it; scene nodes gain
`.onGrab()` and `.onRelease()` for direct manipulation. Which inputs exist is
reported by `capability.spatial.input` and never assumed.

**Raw eye-gaze data is never exposed.** The platforms forbid it and the spec
agrees by construction: an application receives "this node was selected", never
where the user is looking.

## Passthrough, environment and comfort

`DVScene(environment: DVEnvironments.passthrough)` lights the scene from the
real environment where a probe is available and from the studio environment
where it is not, reported (`DV-XR-001`). Plane detection, hand occlusion and
room meshes are capability-gated.

Environment data is **sensitive by construction**: room geometry, hand and body
data never leave the device, are never logged, and fall under the exclusion set
Sensitive Model Fields defines without having to be declared. There is no
annotation to forget.

Comfort is policy, not advice. Locomotion in immersive scenes requires comfort
options — teleport, snap turn, vignette — from a generated set, and
`dartvel analyze` flags smooth locomotion without them (`DV-XR-005`).
Reduced-motion settings apply. Seated mode, height calibration and a generated
recenter action are default affordances.

## Kiosk, workspaces and multi-window in space

- **Tab Workspaces** work unchanged: `capability.tearOut` is true on headsets,
  and tearing a tab out yields a panel.
- **Displays do not exist in space.** `DV.Window.displays` is empty,
  `capability.displayKiosk` is false, and a `display:` hint is ignored with
  `DV-WINDOW-013`, as on any target with no matching display.
- **Kiosk in space is device scope only** — an enterprise headset locked to one
  application (Android XR under Android Enterprise, visionOS under
  supervision). Enforcement reports `supervised` strength, because a headset's
  home gesture belongs to the OS; kiosk on XR means "single application, return
  to it", as it does on televisions.

## Capability

```dart
final s = DV.Window.capability.spatial;
s.panels; s.volumes; s.immersive; s.passthrough;
s.persistence;      // DVSpatialPersistence: full | bounded(n) | none
s.input;            // hands, controllers, gaze, voice
s.anchors;          // plane, image, hand, world, shared
s.occlusion; s.sceneMesh;
```

`capability.spatial` is null on every target that is not a headset or glasses,
which is the one place application code may branch — to decide whether to
*offer* a spatial control, never to decide whether `open()` will work.

## Platform matrix

| Target | Panel | Volume | Immersive | Mechanism | Label |
|---|---|---|---|---|---|
| Android XR (headsets) | yes — auto-spatialized | yes | yes | Jetpack XR via generated JNI bindings; OpenXR | `Experimental`¹ |
| Android XR (glasses) | HUD-class surfaces | no | no | notification/glanceable surfaces | `Experimental`² |
| Meta Horizon OS | yes — Android panel | yes | yes | Spatial SDK via JNI; OpenXR | `Experimental`¹ |
| Pico OS | yes | plausible | plausible | Android-based; OpenXR | `Community supported` |
| visionOS | yes — compatibility mode | no³ | no³ | iPad-compatible app; native spaces need generated FFI over SwiftUI/RealityKit | `Supported with limitations`³ |
| Web (WebXR) | n/a | via WebXR | via WebXR | 3D Scenes' WebGL2 backend plus a WebXR session | `Experimental` |
| Everything else | n/a | viewport | fullscreen page | degradation | per the base target |

¹ Volumes and immersive spaces depend on the flag-gated Flutter GPU / Flutter
Scene stack (3D Scenes) and on native SDKs Dartvel reaches through generated
JNI or FFI only. The community `flutter_xr` proof of concept reaches Android XR
through pigeon platform channels, which the standing rule forbids; Dartvel's
bindings are generated, or it does not ship.

² Glasses are not headsets: no volumes, no immersive spaces, a HUD. The right
primitives are Home Widgets and ongoing notifications extended to glasses
surfaces, not this section's kinds.

³ Flutter is not an officially supported visionOS target; a Dartvel application
runs there as a compatible iPad app, which is a panel. Volumes and immersive
spaces on visionOS require generated FFI bindings over native spatial
frameworks; until those exist and are evidenced in `docs/build-targets.md`,
`open()` presents a viewport and reports.

## Configuration

```yaml
dartvel:
  xr:
    enabled: true            # linked only when a volume, an immersive space or an anchor is used
    immersion: [passthrough, full]
    comfort:
      locomotion: [teleport, snapTurn]
      vignette: true
    anchors:
      shared: cloudAnchorsAdapter    # optional
    performance:
      targetFps: 90
    panel:                   # the size a 2D panel opens at, in dp
      width: 1024            # Meta's default; Horizon OS reads it from the manifest
      height: 640
      minWidth: 360          # optional
      minHeight: 225         # optional
    horizon:
      devices: [quest2, questpro, quest3, quest3s]   # the default; vrglasses is opt-in
```

`panel` and `horizon` are applied by `dartvel build horizon`. The Dart class
for the section is `DVXRConfig`: `DVXRConfig.parse` reads the map and
`toDeclaration()` writes it back exactly, so a project configured in Dart and
one configured in YAML build the same thing. `enabled`, `immersion`, `comfort`,
`anchors` and `performance` are recognised and kept as written, and no build
applies them yet. Any other key is refused by name.

Per the compatibility principle, an application that opens only regular windows
carries no XR code and still arrives on every headset as panels. `xr:` is
linked when a volume, an immersive space, or an anchor is used — usage decides,
as it does for terminal rendering and 3D.

## Build targets

`horizon` and `visionos` are paid targets from the release after 0.11.5 (see
Free and paid targets under Embedded, Television, and Extension Build
Targets).

```bash
dartvel build android-xr      # APK/AAB with the XR manifest and Jetpack XR bindings
dartvel build horizon         # Android APK with the Horizon OS manifest
dartvel build visionos        # iPad-compatible build; native spaces when bindings exist
dartvel build web             # WebXR session support when scene3d and xr are both used
```

`dartvel doctor --target android-xr|horizon|visionos` validates SDKs, emulators
and bindings before a build starts, per the build toolchain rule; `dartvel dev`
attaches to the Android XR and visionOS simulators.

`horizon` and `visionos` are built; `android-xr` is designed, and `build` and
`doctor --target` do not accept it yet. `dartvel dev` attaches to no XR
simulator, and `dartvel build web` builds without WebXR session support.

**`dartvel build horizon`** is the Android build as a Horizon OS 2D panel
app. It writes into the generated `android/` project, as marked blocks an
`android` build takes back out: `android.hardware.vr.headtracking` with
`required="false"` (required is for immersive apps), the
`com.oculus.supportedDevices` list from `dartvel.xr.horizon.devices`, a
`<layout>` on the main activity from `dartvel.xr.panel`, and
`installLocation="auto"`. It builds arm64 only, at minSdk 32 and targetSdk 34
(passed as Gradle properties, so an `android` build keeps Flutter's levels),
and never adds `com.oculus.intent.category.VR`, which launches an immersive
OpenXR app. The kiosk and home-widget blocks are left out, because their
components need `BIND_DEVICE_ADMIN` and `BIND_APPWIDGET`, which the Horizon
Store refuses. After the build the APK is read back with `aapt2 dump badging`
and `aapt2 dump xmltree` and the build fails when the merged manifest breaks a
store rule: target SDK, minimum SDK, a required head-tracking feature, an
install location other than auto, a prohibited permission (a plugin's
included), non-arm64 native code, a missing or different device list, no
panel size, or the VR category. The app reports `DV.Platform.isHorizonOS`,
`isAndroid` and `deviceType == 'headset'`.

**`dartvel build visionos`** is the unsigned iOS build (`--simulator` for a
simulator build), on macOS only. Flutter has no visionOS embedder
(flutter/flutter#128313, open; the Flutter team has said it is not planned),
and Apple runs iPad apps on Vision Pro unchanged as "Designed for iPad". The
build stamps `DARTVEL_PLATFORM=visionos`, so the app reports
`DV.Platform.isVisionOS`, `isIOS` and `deviceType == 'headset'`; the same app
published from `dartvel build ios`, which Vision Pro also runs, reports iOS,
because nothing at run time tells the two apart without a native binding.
Designed-for-iPad apps have no camera capture, Core Motion, or location beyond
the standard service, and see at most two touches.

`capability.spatial` stays null on both: a panel is an ordinary window, and
volumes and immersive spaces need a native XR binding that does not exist yet.
`DV.Platform.isHeadset` is for deciding what to offer, never whether `open()`
works.

## Diagnostics

| Code | Reason | Level |
|---|---|---|
| `DV-XR-001` | passthrough unavailable; the studio environment was used | `info` |
| `DV-XR-002` | anchor type unsupported; node placed at the scene origin | `info` |
| `DV-XR-003` | world anchor could not re-localize on relaunch | `warning` |
| `DV-XR-004` | pinned-panel persistence bounded or absent on this platform | `info`, once |
| `DV-XR-005` | smooth locomotion offered without comfort options | `warning` (analyze) |
| `DV-XR-006` | native XR binding missing or refused the request | `error` |
| `DV-XR-007` | frame rate below the device profile's target for a sustained window | `warning` |

`DV-XR-006` is the one `error`, for the same reason `DV-WINDOW-006` is: a
binding that is present and refuses is an integration defect, not a capability
limit, and dressing it up as graceful degradation hides a bug.

The two codes for a presentation that could not be honoured — `DV-WINDOW-014`
and `DV-WINDOW-015` — belong to the window family and are listed with it.

## Bindings

Stability: `Draft` · Status: `Designed`

Generated FFI/ffigen or JNI/jnigen bindings only, per the standing rule:
`xr.session.open`, `xr.session.close`, `xr.space.open`, `xr.space.close`,
`xr.anchor.create`, `xr.anchor.persist`, `xr.anchor.resolve`,
`xr.input.observe`, `xr.passthrough.set`, `xr.environment.probe`,
`xr.capability.query`.

Android XR and Horizon OS through JNI over their SDKs; visionOS through FFI
over the native spatial frameworks; web through generated bindings over WebXR.
A missing or refusing binding fails typed (`DV-XR-006`), never silently.

## Testing and performance

```dart
DV.Test.fakeXR(DVSpatialCapability.headset());
DV.Test.fakeXR(DVSpatialCapability.glasses());
DV.Test.fakeXR(null);                      // a phone: volumes degrade
```

Golden renders per presentation mode with a fixed head pose; `dartvel test e2e`
drives the Android XR and visionOS simulators. Performance contracts: sustained
frame rate against the device profile's target (90 fps default on headsets,
`DV-XR-007`), reprojection misses, panel count against budget, and anchor
re-localization time.

## Deliberately absent

- **An XR game engine, or spatial OS conventions.** Home spaces, panel
  placement, hand menus and system gestures belong to the OS.
- **Raw eye-gaze, room-mesh or biometric data as application input.** Selection
  events only; environment data stays on the device and is never logged.
- **A separate spatial windowing namespace.** Volumes and immersive spaces are
  window kinds on `DV.Window`; there is no `DV.XR.open`, and there will not be.
- **Glasses as headsets.** HUD surfaces extend Home Widgets and ongoing
  notifications; they do not get volumes.
- **Platform channels**, even though the only existing plugin uses them.

---

# Multi-Window

Stability: `Contract` · Status: `Partial`

The single-instance check (in the generated native runner), restore before the first frame and declared kiosk windows are phases 2 and 5 of `DV.run` (*Application Entry*). The shared store gains an app-group scope for `widget.*` keys, read by home widgets (*Home Widgets*).

(The `## Bindings` subsection below declares its own labels — Stability
`Draft` — because it tracks a flag-gated upstream surface; every other
subsection inherits the section labels, per Specification Status.)

Desktop-class applications are made of windows. The hard part is not opening
one; it is defining what a window *means* across targets that disagree about
whether windows exist at all.

## A window is a route

Every Dartvel window hosts exactly one route. This is the single decision that
makes one API possible across platforms that implement "another window" in four
unrelated ways:

| Platform family | "Open a window" means | Content addressed by |
|---|---|---|
| Windows / macOS / Linux | native window, same engine | route |
| Web | `window.open('/route')`, separate instance | URL (the route) |
| Android | new task, separate engine | deep link (the route) |
| iPadOS | new `UIScene`, separate root | scene activation URL (the route) |

Dartvel is URL-first — static generation, server rendering and sitemaps already
require every route to map to one canonical URL — so windows inherit that for
free. The route is the serialization of "what this window shows". Anything a
window shows is therefore deep-linkable, restorable after a restart, and
subject to the same middleware, policies, tenant scope and locale as any
navigated page, because it is one. A window with no route is not expressible.

**Identity is the canonical URL.** Route *and* parameters:
`DVRoutes.order(id: '1')` and `DVRoutes.order(id: '2')` are two distinct windows;
opening `DVRoutes.order(id: '1')` twice focuses the existing one. Query
parameters participate in identity only when the page declares them as
identity (`@DVPage(windowIdentity: [...])`); undeclared query parameters are
view state and do not create a second window.

## Surface

`DV.Platform.window` grows from "the current window" into the window manager,
with `DV.Window` as its alias per the established proxy pattern. There is one
namespace; the existing `setTitle` / `persistState` / `restoreState` members
read as sugar over `DV.Window.current` and remain valid.

```dart
DV.Window.current                  // DVWindow — the window this code runs in
DV.Window.main                     // DVWindow — see "Main window"
DV.Window.all                      // DVSignal<List<DVWindow>>
DV.Window.capability               // DVWindowingCapability
DV.Window.displays                 // DVSignal<List<DVDisplay>> (read-only)
DV.Window.kiosks                   // DVSignal<List<DVWindow>> — windows in kiosk mode
DV.Window.shared                   // DVWindowSharedStore

final win = await DV.Window.open(
  DVRoutes.orders,
  options: DVWindowOptions(
    size: Size(900, 620),
    constraints: BoxConstraints(minWidth: 480, minHeight: 320),
    title: 'Orders',
    kind: DVWindowKind.regular,      // regular | dialog | popup | tooltip | satellite | kiosk | volume | immersive
    owner: null,                     // required for dialog/popup/tooltip/satellite
    modality: DVWindowModality.none, // none | window | application
    duplicate: false,                // true: a second window on the same URL
    display: null,                   // DVDisplayHint — which display, never where on it
    takesFocus: true,                // false: never takes the keyboard (projector, stage display)
    kiosk: null,                     // DVWindowKiosk — kiosk kind only
    volume: null,                    // DVVolumeOptions — volume kind only, see XR
    immersion: null,                 // DVImmersion — immersive kind only, see XR
  ),
);

final class DVDisplay {
  final String id;                 // stable for the display's connection
  final String name;               // from the device profile, else OS-reported
  final Rect bounds;               // logical pixels
  final double devicePixelRatio;
  final bool isPrimary;
  final DVWindow? kioskOwner;      // set while a kiosk window owns this display
}

DVDisplayHint.primary
DVDisplayHint.secondary            // first non-primary, in OS order
DVDisplayHint.byIndex(1)
DVDisplayHint.byId(id)
DVDisplayHint.byName('Customer')   // device profiles name displays; see Kiosk Mode

DV.Window.byRoute(DVRoutes.orders);   // DVWindow? — existing window for a URL
await DV.Window.closeAll(except: [DV.Window.main]);
```

`DV.Navigation` gains a target rather than a second API:

```dart
DV.Navigation.to(DVRoutes.orders, window: DVWindowTarget.newWindow);
DV.Navigation.to(DVRoutes.orders, window: DVWindowTarget.current);   // default
```

### DVWindow

```dart
win.id;              // stable for the window's life; not persisted
win.route;           // DVRoute — what it shows, including parameters
win.kind;            // DVWindowKind
win.owner;           // DVWindow? — null for regular windows
win.lifecycle;       // DVSignal<DVWindowLifecycle>
win.presentation;    // DVWindowPresentation: window | page | dialog | overlay | volume | immersive
win.degradation;     // DVWindowDegradation
win.isVirtual;       // presentation != window
win.isMain;
win.display;         // DVSignal<DVDisplay?> — null for virtual windows
win.kiosk;           // DVWindowKiosk? — null unless kind == kiosk

win.size;            // DVSignal<Size>
win.setSize(Size);   // no-op on virtual windows, logged at debug
win.setTitle(String);// maps to page title on virtual windows
win.setFullscreen(bool);
win.minimize(); win.maximize(); win.restore();
await win.close();   // closes the window, or pops the route — same call
```

**There is no `activate()` and no `focus()`.** `open()` opens, focuses and
activates. Bringing an existing window forward is the same verb: opening a URL
a window already shows focuses that window. `DV.Window.byRoute(r)` exists for
*reading* whether a window exists; to bring it forward, open its route. One
verb, idempotent by URL; a deliberate second window says `duplicate: true`.

**Placement is not part of the contract.** There is no `position` and no
`setPosition`. Wayland forbids app-positioned windows, Flutter's windowing API
exposes none, and web, Android and iPadOS delegate placement to the OS. The
only placement input is `DVDisplayHint` — *which display*, never where on it —
and it is best-effort by name.

## Kinds, ownership and modality

| Kind | Meaning | Owner | Fallback presentation |
|---|---|---|---|
| `regular` | top-level peer window | none | pushed page |
| `dialog` | owned, focus-taking | required | modal route |
| `popup` | owned, transient, dismiss on outside interaction | required | overlay |
| `tooltip` | owned, non-interactive, follows anchor | required | overlay |
| `satellite` | owned, non-modal companion (palette, inspector) | required | overlay |
| `kiosk` | owns one display; fullscreen, pinned, exit-protected | none | fullscreen page in the current surface |
| `volume` | a bounded 3D region in space; the route's page is a scene | none | the scene as a viewport (`DV-WINDOW-014`) |
| `immersive` | a scene surrounding the user, passthrough or full | none | fullscreen scene page (`DV-WINDOW-015`) |

- Owned windows close when their owner closes, in reverse open order. An owned
  window cannot outlive its owner; a request with a closed owner fails typed
  (`DV-WINDOW-007`) rather than adopting `main`.
- `modality: window` (default for `dialog`) blocks input to the owner only.
  `modality: application` blocks all windows of the application and is
  honoured only where the OS supports it; elsewhere it degrades to
  `window` and reports `DV-WINDOW-008` at `debug`. Nothing is blocked that the
  platform cannot block — a fake application-modal that leaks input is worse
  than an honest window-modal.
- `popup` and `tooltip` on desktop are the native window kinds the Flutter
  windowing API provides for exactly this purpose, which is why menus and
  tooltips align to the cursor instead of clipping to the parent window.
- `takesFocus: false` is for a secondary output -- a projector, a stage
  display, a confidence monitor -- that shows what another window drives. It
  never takes keyboard focus: not when it opens, not when it is clicked, and
  nothing inside it can be focused, because every window is a view of one
  widget tree with one focus manager and a key goes to its primary focus
  whichever OS window delivered it. The OS half is the binding
  `window.setTakesFocus`, asked right after `window.open` and before the window
  is first shown. A target that cannot promise it still opens the window and
  puts `DV-WINDOW-016` (`warning`) on its `codes`; a browser popup always comes
  to the front, so on the web it is always `DV-WINDOW-016`. Built on Linux
  (GTK: `gtk_window_set_accept_focus` and `gtk_window_set_focus_on_map`, so
  WM_HINTS input is False and `_NET_WM_USER_TIME` is 0 at map); Windows
  (`WS_EX_NOACTIVATE`) and macOS (a panel that does not become key) are not
  built yet and report the code.

## Kiosk windows

A kiosk window is a regular window that owns a display and carries a policy it
cannot be argued out of. It is how one application serves a customer-facing
display and a staff terminal at once: the staff window is ordinary; the
customer window is kiosk. It is also how one process drives a signage wall —
one kiosk window per display.

```dart
final customer = await DV.Window.open(
  DVRoutes.customerDisplay,
  options: DVWindowOptions(
    kind: DVWindowKind.kiosk,
    display: DVDisplayHint.byName('Customer'),
    kiosk: DVWindowKiosk(policy: DVKioskPolicies.customerDisplay),
  ),
);

customer.kiosk!.state;          // DVSignal<DVKioskState>
customer.kiosk!.enforcement;    // what this platform honours for one display
await customer.kiosk!.resetSession();

// From the staff window, already authenticated:
await customer.kiosk!.exit(DVKioskExitRequest.adminAuth());
```

Rules:

- **It owns its display.** `DVDisplay.kioskOwner` is set for the window's
  life. Another window requesting that display is placed on a different one
  and reports `DV-WINDOW-011`. If the display disconnects, the kiosk window
  degrades to a fullscreen page in the current surface (`DV-WINDOW-010`) and
  reclaims the display when it returns — the reclaim is `open()` of the same
  URL, so it is idempotent.
- **It is pinned.** Fullscreen, no move, no resize, no minimize; those requests
  are refused and logged at `debug` (`DV-WINDOW-012`). A user close request is
  refused. The window closes only through `kiosk.exit(...)` satisfying the
  policy's exit method, or through application exit.
- **Its policy is a declared kiosk policy.** `DVWindowKiosk.policy` names a
  policy from `dartvel.kiosk.policies` (see Kiosk Mode); the window inherits
  its `routes`, `input`, `session`, `display`, `notifications` and `exit`
  sections. Input confinement for *one* display is platform-limited — a
  keyboard is a device, not a display — and `enforcement.inputScope` reports
  `display` or `device` rather than implying more than is true.
- **Its session is its own.** A kiosk window's idle reset clears its page
  signals and the shared keys under `kiosk.<name>.*`; it does not sign out the
  application or touch other windows. The staff terminal is unaffected by the
  customer display timing out. (Device-scoped kiosk clears the application
  session; display-scoped never does. See Kiosk Mode › Sessions.)
- **Exit can come from a peer.** `adminAuth` is satisfied by any window whose
  authenticated session passes `DVPolicyAction.exitKiosk`, so staff exit the
  customer display from the terminal they are already signed into. Every exit
  is audited with the actor.
- **It keeps the process alive.** Kiosk windows count as regular windows for
  the exit policy: closing the staff window does not take the signage down.
- **Declared kiosk windows open at boot**, from `dartvel.kiosk.windows`, before
  workspace restore and before `main` presents. They are never part of a
  persisted workspace; a kiosk window comes from policy, not from state.
- **Where no display can be owned** — a phone, a single-display desktop with
  the display already in use, a terminal — `kind: kiosk` degrades like every
  other kind: the route is presented as a fullscreen page and reported. Device
  scope is the right tool for a single-display device; display scope is for
  the second one.

## Main window and process exit

The first window opened is `main`. It is a peer for every purpose except two:

- **Restore anchor.** Workspace restore and deep links with no target land in
  `main`.
- **Exit policy.** `exit: lastWindow` (default on desktop) ends the process
  when the last *regular or kiosk* window closes; owned windows do not count.
  `exit: mainWindow` ends the process when `main` closes; `exit: explicit`
  never exits on window close (tray-resident applications): closing `main`
  hides it, through each desktop's own close hook, and
  `DV.Platform.window.show()` brings it back.

If `main` closes under `exit: lastWindow` while other regular windows remain,
the oldest remaining regular window becomes `main`. `DV.Window.main` is a
signal-backed getter so tray and workspace code follows the promotion.

On targets without a process to exit in this sense (web, Android tasks,
iPadOS scenes) the policy is a no-op and is reported once by `dartvel doctor`.

## Lifecycle

```dart
enum DVWindowLifecycle {
  requested, creating, created, ready, active,
  inactive, minimized, maximized, fullscreen,
  closing, closed, failed,
}
```

Lifecycle is a generated read-only enum signal per Lifecycle Signals: the
runtime owns transitions, application code observes. Guarantees:

- `requested → creating → created → ready` occurs exactly once per window.
  `ready` means the route has resolved and the first frame is presented.
- `active` / `inactive` track OS focus. Exactly one window is `active` at a
  time per engine; on separate-engine targets each engine reports its own.
- `minimized` / `maximized` / `fullscreen` are display states entered from
  `active` or `inactive` and return there.
- `closing` is observable and cancellable: a page may register
  `context.window.onCloseRequest(() async => confirmDiscard())`; returning
  `false` returns the window to its prior state. The OS "force close" path
  (process kill) bypasses this and is why the shared store exists.
- `failed` is terminal and only reachable before `ready`; a window that fails
  after `ready` is `closed` with a logged reason.
- Virtual windows run the same states over their route's page lifecycle, so
  observers do not branch on `isVirtual`.

## open() never fails

Where a real window cannot be created, `open()` presents the route the way the
platform can: `regular` becomes a pushed page, `dialog` a modal route, and
`popup`, `tooltip` and `satellite` overlays. The returned `DVWindow` is real
either way, `DV.Window.all` lists virtual windows alongside real ones, and
`close()` pops the route. **Application code never branches on capability.**

Failing is removed; reporting is not. Every fallback carries a stable code, is
written to observability through `DV.log`, and is readable on the window.

```dart
enum DVWindowDegradation {
  none, capabilityUnsupported, kioskLocked, gestureRequired,
  platformRefused, bindingRefused, disabledByConfig,
  displayUnavailable, displayHintUnmatched, restoredRouteUnresolvable,
  ownerClosed, modalityReduced,
}
```

Not every code is a member. `DV-WINDOW-011` and `DV-WINDOW-012` are reported
on the window's `codes` and nowhere else, because each describes one
placement or one refused call rather than the state the window came to rest
in: a window placed away from a kiosk-owned display is otherwise ordinary,
and a pinned window refusing a move is still pinned afterwards.
`DV-WINDOW-016` is on `codes` for the first reason: the window opened and is a
window, and what the platform could not promise is how it treats the keyboard.
`DV-WINDOW-014` and `DV-WINDOW-015` are on `codes` for a different reason:
the spatial kinds they belong to are `Designed` and nothing presents them
yet, and a degradation member nothing can set is exactly the defect four of
these shipped with. They become members when a target can set them.

| Code | Reason | Level |
|---|---|---|
| `DV-WINDOW-001` | target has no multi-window capability | `debug` |
| `DV-WINDOW-002` | kiosk mode active; the surface stays locked | `info` |
| `DV-WINDOW-003` | web popup blocked — called outside a user gesture | `warning` |
| `DV-WINDOW-004` | platform refused (OS window limit, task creation denied) | `warning` |
| `DV-WINDOW-005` | `windowing.enabled: false` in configuration | `info` |
| `DV-WINDOW-006` | native binding missing or refused the request | `error` |
| `DV-WINDOW-007` | owned window requested with a closed owner | `warning` |
| `DV-WINDOW-008` | application modality reduced to window modality | `debug` |
| `DV-WINDOW-009` | restored route missing, unauthorized, or unresolvable | `info` |
| `DV-WINDOW-010` | kiosk window's display unavailable; presented in place, fullscreen | `warning` at boot, once |
| `DV-WINDOW-011` | window requested on a kiosk-owned display; placed elsewhere | `info` |
| `DV-WINDOW-012` | move/resize/minimize/close refused on a pinned kiosk window | `debug` |
| `DV-WINDOW-013` | `display:` hint matched no connected display; the OS placed the window | `warning` |
| `DV-WINDOW-014` | volume requested where none can be presented; shown as a viewport | `debug` |
| `DV-WINDOW-015` | immersive space requested where none can be presented; shown as a fullscreen page | `debug` |
| `DV-WINDOW-016` | `takesFocus: false` not honoured on this target; the window may take keyboard focus | `warning` |

Levels are calibrated to whether the developer can act. A phone has no windows
and the fallback is the intended behaviour, so warning on every call would
train people to ignore the channel; a blocked popup and a refused task are
fixable. `dartvel analyze performance` aggregates degradations per call site,
so a site that always degrades is one finding, not a thousand log lines.

`DV-WINDOW-006` is the one `error`: a binding that is present but refuses is a
platform integration defect, not a capability limit, and it must not be dressed
up as graceful degradation. It still degrades — the route is still presented —
but it is reported as the bug it is.

Honest about what degrades: `setSize` and `constraints` are no-ops on a virtual
window and log at `debug`; `setTitle` maps to the page title; opening N windows
on a phone yields N stacked routes. A workspace UI should still read
`capability.multiWindow` when deciding whether to *offer* "open in new window"
— degrading a call is right, advertising a control that surprises is not.
Kiosk degradation is not a security hole: kiosk restricts the surface, not the
content, and the route still faces the same middleware and policies.

## Capability

```dart
final cap = DV.Window.capability;
cap.multiWindow;        // can a second OS-level window exist
cap.sameEngine;         // do windows share one engine (object handover)
cap.tearOut;            // can a tab detach into a window by drag
cap.inPageViews;        // web: in-page multi-view embedding
cap.ownedWindows;       // native popup/tooltip/satellite kinds
cap.applicationModal;   // OS supports app-wide modality
cap.displays;           // more than one display is addressable
cap.displayKiosk;       // a window can own one display in kiosk mode
```

Capability is a snapshot at process start plus a signal for the two things
that change at runtime — `displays` and kiosk state — so a workspace can hide a
"move to display" control the moment the display is unplugged.

## Deep links and external open requests

An OS-level request to open a route — deep link, app link, file association,
`dartvel://` URL, a second launch of a single-instance desktop application —
is delivered to `DV.Window.open(route)` with `DVWindowOptions.external`. It is
therefore idempotent by URL: a link to an order already on screen focuses that
window; a link to a new order opens one (or navigates, on targets without
windows). Middleware and policies run before presentation as for any route.
Single-instance behaviour on desktop is on by default (`singleInstance: true`)
and is what makes "second launch focuses the running app" true.

What makes the OS deliver that request in the first place is verification, and
its two files are generated from the route index: see
[Deep-link verification files](#deep-link-verification-files).

## File associations

File associations are not a desktop feature. A phone opens a file from Files or
a share sheet, an installed web app is offered for the types in its manifest,
and an embedded Linux image with a shell reads the same desktop entry a desktop
does. So the declaration is platform-neutral and lives at the top of the
`dartvel:` section:

```yaml
dartvel:
  fileAssociations:
    - mimeType: application/x-shop-order   # required
      extensions: [order]                   # a type the app introduces needs one
      description: Shop order
      icon: assets/order.png
      role: editor                          # default; viewer for read-only
```

A project whose `dartvel:` names a Dart config file declares the same thing as
`DartvelConfig.fileAssociations` (`package:dartvel_core/config.dart`). The
class serialises to exactly the YAML object through `toPubspec()`, and both go
through one parser, so every key, default and validation message is shared;
the build runs the class once and caches the answer against the file.
`dartvel.desktop.fileAssociations` is a deprecated alias that warns once.

`dartvel build` registers the declaration the way each target expects. Native
folders are never edited by hand: where a toolchain only reads a file the
developer owns, the build writes a marked block it replaces on every build,
removes when the declaration goes away, and never writes beside entries the
developer made themselves.

| Target | Registration | Delivery to `DV.Platform.associations.opened` |
|---|---|---|
| Android (+ Fire OS) | `DartvelOpenActivity` (generated) with VIEW, SEND and SEND_MULTIPLE filters by MIME type, plus `pathPattern` for a new type's extensions | the Activity copies each file to the cache and queues it; JNI `take()` at start and on resume; `MainActivity` is untouched |
| iOS | `CFBundleDocumentTypes`, `UTExportedTypeDeclarations` / `UTImportedTypeDeclarations`, `LSSupportsOpeningDocumentsInPlace` | the app delegate block copies the file out of its security scope; FFI read of the defaults at start and on resume |
| macOS | document types and declared types in `Info.plist` | launch arguments |
| Windows | per-user registry script beside the binary, Open (and Edit for an editor) verbs; no MSIX is produced | launch arguments |
| Linux, Sony eLinux | `.desktop` `MimeType=` and a shared-mime-info package | launch arguments, handed to the running instance |
| Tizen | `app-control` with the view operation per type in `tizen-manifest.xml` | not wired yet; picker |
| Web, installed PWA | manifest `file_handlers` | `launchQueue`, with the bytes |
| Web tab, webOS, terminal, browser extensions | none: no system mechanism exists | `pick()` |

A type's `icon` is used where a platform takes one from a file: the web
handler's icon, the Linux MIME-type icon (installed under the bundle's
`share/icons/hicolor`), and Windows' `DefaultIcon` when it is an `.ico`. Apple
and Android per-type icons are not generated; those documents use the
application's icon.

Run so far: Linux, where the generated desktop entry and MIME package were
installed per user, `xdg-mime` resolved `*.anote` to the declared type, `gio open`
started the built app with the file, and files opened while it ran reached the
same instance's stream; and the web, where the server's manifest carries the
handlers and icons and a `launchQueue` file reaches the stream with its bytes in
headless Chrome (an installed PWA's OS launch was not exercised). Android, iOS,
macOS, Windows and Tizen output is checked by generated-output tests only.

`initial()` answers the files the application was started with. `pick()` is the
fallback everywhere: the platform's own picker, narrowed to the given types
where the picker can be narrowed, feeding the same stream. On a desktop a file
argument still also opens the `/open?path=` route.

## Shared window state

Two handover modes, chosen automatically from `capability.sameEngine`:

- **sameEngine** (desktop, web in-page views): the moved content is the same
  Dart object tree, so signals, in-flight requests and scroll positions survive
  by construction.
- **shared** (web `window.open`, Android tasks, iPadOS scenes): the new window
  is a separate engine, so state crosses through a watched store — one writer
  publishes, every other window is notified and its signals update.

`DV.Window.shared` is a typed, watched key-value store scoped to application,
tenant and user. One API on every platform, desktop included:

```dart
await DV.Window.shared.set('workspace.activeTab', DVJsonString(tab.id));
final tabId = DV.Window.shared.signal<DVJsonString>('workspace.activeTab');

// or declared at the signal, with the wiring generated:
final activeTab = context.signal('', shared: 'workspace.activeTab');
```

A store rather than message passing: a message is delivered once, to whoever
is listening at that instant; a window opened five seconds later gets nothing
and crash recovery has nothing to read. A store has no delivery moment — late
joiners read current state on open, and the same bytes that sync a running
window restore a crashed one. This is why there is **no `DV.Window.broadcast`**:
the store publishes state, which a late or restarted window can read; a message
API would publish events, sitting alongside model sync doing a worse version of
its job.

What varies per target is which of the store's two jobs the OS performs:

| Target | Notification | Persistence |
|---|---|---|
| Windows / macOS / Linux | in-process — signals | platform key-store-backed file via `DV.FileStorage` |
| Android | `OnSharedPreferenceChangeListener` | `SharedPreferences` |
| iPadOS | KVO | `NSUserDefaults` |
| Web | `storage` event | `localStorage` |

Rules:

- **Keys are namespaced.** `workspace.*` is reserved for `DVTabWorkspace`;
  application keys must not start with `dv.` or `workspace.`. A violating key
  is a build error where static, a typed runtime failure otherwise.
- **Encryption is Dartvel's, not the store's.** Values are encrypted with the
  application key (Secrets and Environments) before the write, so the backing
  store is a dumb byte sink on every target — one code path, one threat model.
  Encryption is whole-store, never per key.
- **Writes are coalesced.** A signal changing per frame must not write per
  frame; shared writes are debounced and batched per flush (`debounceMs`).
- **Last write wins, per key.** Keys are the conflict unit. State that needs
  merge semantics is model state — use a model.
- **Large values spill.** Anything over `spillThresholdKb` goes to
  `DV.FileStorage` with an encrypted pointer left behind; the pointer write is
  the notification.
- **The store is not for model data.** Models converge through model sync,
  which applies auth, tenant filters and policy checks before delivery;
  duplicating rows into the store would bypass all three. The store holds view
  state: active tab, tab order, layout, scroll offsets, drafts.
- **`DV.Secrets` values never reach it.** A backend-scoped secret on a client
  is a `DV-SECRETS-001` violation regardless of encryption; that stays a build
  error.
- **Entries are ephemeral by contract**, session-scoped and swept by age
  (`sweepAfter`). A crashed application leaves a readable store — that is the
  recovery feature — but a stale one is collected rather than kept.
- **An undecryptable store is discarded, not fatal**, and reported through
  `DV.log`.

Genuinely separate processes — a second *instance*, which `singleInstance`
prevents by default — fall outside preference listeners and degrade to polling
at `pollMs`, reported once by `dartvel doctor`.

## Persistence and restore

```dart
await DV.Window.persistWorkspace('default');
await DV.Window.restoreWorkspace('default');
```

A persisted workspace is the ordered list of regular windows — each as
canonical URL, kind, size, display hint and title — plus the `workspace.*`
shared keys. It is tenant- and user-scoped like all stored state. Owned windows
are never persisted; they are derived from their owners' pages.

Kiosk windows are excluded from persistence by contract; they open from
`dartvel.kiosk.windows` before anything else.

`restoreOnLaunch: true` restores `default` at boot, before `main` presents,
so the user sees their workspace rather than a flash of the home route.
Restore is defensive: a URL whose route no longer exists, no longer resolves,
or is no longer authorized for the current user is skipped and reported
(`DV-WINDOW-009`, `info`) rather than opening an error page in a window.
If nothing restores, `main` opens the home route.

## Inheritance and scope

A window inherits **theme, locale, tenant, auth session and module scope** from
the application; none is per-window. The one per-window surface is `title`.
This is a rule, not a limitation to be lifted: a per-window theme would be the
first thing a workspace's shared store could not represent, and a per-window
tenant would be a data-isolation hole with a friendly name.

**Shortcuts** are focus-scoped by default: a page's shortcuts fire only when
its window is `active`. `DV.Platform.shortcuts.register` (global shortcuts)
stays global and fires regardless of focus, as its name says.

**Accessibility**: each real window is its own semantics tree and announces
its title on `ready` and on focus gain, matching platform convention. Virtual
windows announce as route changes. `dartvel test accessibility` covers both.

## Platform matrix

| Target | Multi-window | Mechanism | Handover | Owned kinds | Label |
|---|---|---|---|---|---|
| Windows | yes | Flutter windowing (`RegularWindow`, FFI) | sameEngine | yes | `Experimental`¹ |
| macOS | yes | Flutter windowing | sameEngine | yes | `Experimental`¹ |
| Linux | yes | Flutter windowing; Wayland: never placement | sameEngine | yes | `Experimental`¹ |
| Web | yes | `window.open(route)`; in-page multi-view | shared / sameEngine² | overlay only | `Supported with limitations` |
| Browser extension | in-page only | multi-view tier; `tabsCreate` for routes | sameEngine² | overlay only | `Supported with limitations` |
| Android | yes | task-per-window via engine groups | shared | no | `Supported with limitations` |
| iPadOS | yes | `UIScene` | shared | no | `Supported with limitations` |
| iOS (iPhone) | no | navigation fallback | — | overlay only | `Supported with limitations`³ |
| Fuchsia | plausible | view-based compositor | sameEngine | tbd | `Experimental` |
| Tizen / webOS | no | single-fullscreen app model | — | overlay only | `Supported with limitations`³ |
| eLinux / embedded | no by policy | kiosk stays locked | — | overlay only | `Supported with limitations`³ |
| Watch | no | navigation fallback | — | overlay only | `Supported with limitations`³ |
| Terminal (`-cli`/`-tui`) | no | navigation fallback; multiplexer surfaces deferred | — | overlay only | `Supported with limitations`³ |

¹ **Upstream dependency, stated plainly.** Flutter's desktop windowing API
(`RegularWindow`, `RegularWindowController`, `WindowRegistry`, window-backed
dialogs and tooltips) ships behind `flutter config --enable-windowing` and
still uses framework-internal imports on the application side. Dartvel is the
churn absorber: the generated bindings under `window.*` are the only code
touching that surface, so an upstream rename is a Dartvel point release rather
than an application change. Out-of-tree embedders (the television and
embedded forks) implement windowing by overriding `createWindowingOwner`, which
is how a future TV or Fuchsia row could turn on without touching this
contract. Desktop rows stay `Experimental` for as long as the flag exists.

² Web is two tiers by design: `window.open` for OS-level windows, and in-page
multi-view embedding for panels and workspace regions. The second tier serves
the browser-extension targets, where `open()` of a regular window maps to
`DV.Platform.browserExtension.tabsCreate(route)` and an owned kind maps to an
in-page overlay.

³ The *capability* is unsupported; the *API* is not. `capability.multiWindow`
reports false and no OS window is created, but `open()` presents the route, so
application and workspace code compiles and runs unchanged. No target is
labelled `Unsupported`, because the label describes what an application can
rely on, and every target can rely on `open()` presenting the route.

Display-scoped kiosk (`capability.displayKiosk`) requires `multiWindow` and
`displays`; it is available on the desktop rows and on eLinux multi-head
configurations, with per-display enforcement reported as described under
Kiosk Mode › Enforcement.

## Configuration

```yaml
dartvel:
  windowing:
    enabled: true
    singleInstance: true          # desktop: second launch focuses, not forks
    exit: lastWindow              # lastWindow | mainWindow | explicit
    restoreOnLaunch: true
    workspace:
      persist: true
      tearOut: auto               # auto | disabled
    sharedState:
      encrypt: true               # informational; cannot be disabled
      debounceMs: 50
      spillThresholdKb: 32
      pollMs: 250                 # separate-process fallback only
      sweepAfter: 24h
    web:
      inPageViews: true
      openInNewWindow: true
    android:
      freeform: auto
    # kiosk policy lives under dartvel.kiosk (see Kiosk Mode);
    # windowing.kiosk.allowWindows remains a compatibility alias of
    # dartvel.kiosk.windows in device scope.
```

`sharedState.encrypt` is shown for discoverability and validates as `true`;
setting `false` is a build error, because a per-project opt-out is how the one
project that mattered ships plaintext drafts.

## Bindings

Stability: `Draft` · Status: `Designed`

Generated FFI/ffigen or JNI/jnigen bindings only, per the standing rule:

- desktop: `window.open`, `window.close`, `window.setTitle`, `window.setSize`,
  `window.setFullscreen`, `window.minimize`, `window.maximize`,
  `window.restore`, `window.observeLifecycle`, `window.displays`,
  `window.display.assign`, `window.pin`, `window.unpin`,
  `window.instance.acquire` (single-instance lock)
- android: `window.task.open`, `window.task.close` (JNI, engine groups)
- ios: `window.scene.request`, `window.scene.close`
- web: generated bindings over `window.open`, `localStorage`, the `storage`
  event, and the multi-view embedder API; extension targets add `tabs.create`
- shared store: `window.shared.get`, `window.shared.set`,
  `window.shared.observe`; desktop needs no `observe`, since notification is
  in-process

A missing or refusing binding fails typed (`DV-WINDOW-006`), never silently.

## Inspection, Studio and the project graph

Windows and tabs are project-graph nodes. `dartvel inspect windows --json`
answers like every other inspector: the static picture (which routes declare
window identity, workspace pages, configured exit and restore policy) and,
against a running app, the live window list with route, kind, owner, lifecycle
state, presentation, degradation, handover mode, and the capability report per
configured target. Studio's window inspector renders the same data and lets
an operator close, focus (via open) and inspect a window's shared keys —
values shown decrypted only to an authorized session, never logged.

## Testing

```dart
DV.Test.fakeWindowing(
  const DVWindowingCapability(multiWindow: false),   // simulate a phone
);
DV.Test.fakeWindowing(DVWindowingCapability.desktop());

final win = await DV.Window.open(DVRoutes.orders);
expect(win.presentation, DVWindowPresentation.page);
expect(win.degradation, DVWindowDegradation.capabilityUnsupported);
```

Fakes are explicit; no test passes because windowing was silently absent.
Golden tests run per window, keyed by route, and `dartvel test e2e` drives
real tear-out on desktop runners where the flag is available.

## Performance contracts

Measured: time from `open()` to `ready` (real and virtual), tear-out handover
time on same-engine targets, shared-store write rate and coalescing ratio,
store size and spill count, and restore-on-launch duration. Diagnostics:
a call site that always degrades, a shared key written more than once per
frame before coalescing, a workspace whose restore exceeds the startup budget,
and owned windows outliving the frame budget on close.

## Security

- A window presents a route, so middleware and policies run before
  presentation; there is no window-level bypass of auth, tenant or policy.
- Kiosk keeps the surface locked (`DV-WINDOW-002`); content still presents in
  place under the same policies.
- Web `open()` requires a user gesture for real windows; the platform enforces
  it and Dartvel reports it (`DV-WINDOW-003`) rather than attempting a bypass.
- The shared store is encrypted with the application key and never holds
  `DV.Secrets` values or model rows.
- Restore never opens a route the current user is not authorized for.

## Compatibility

`DV.Platform.window.setTitle` / `persistState` / `restoreState` continue to
work as sugar over `DV.Window.current`. No existing surface is removed, so no
project has to move. `dartvel migrate-code` exists and deliberately does not
carry a rewrite to the explicit form: `DVWindow` has `setTitle` but no
`persistState` or `restoreState`, `current` is nullable, and `DV` has no
`Window` alias of its own, so the rewrite would turn working code into code
that does not compile. See *Upgrade and compatibility*.

## Deliberately absent

Closed as a list so they are not reopened item by item:

- **A second windowing namespace.** `DV.Window` (= `DV.Platform.window`) is
  the whole surface. No `DVWindowManager`, no `DV.Windows`, no `DVWindowing` —
  not as a public type, not as a documented name, ever. Anything the
  implementation needs beyond `DV.Window` and `DVWindow` is private.
- **Window placement / `setPosition`** — three targets could honour it, one
  refuses; not a capability. Display hint only.
- **`activate()` / `focus()`** — `open()` is the one verb; idempotent by URL.
- **`DV.Window.broadcast` / messaging** — the store publishes state; events
  belong to model sync.
- **`DVTab.widget(...)`** — a tab without a route cannot tear out on any
  separate-engine target, cannot deep-link, cannot restore. Make a page.
- **Per-window theme, locale, tenant or auth** — inheritance is the rule.
- **Spawning terminal emulators for windows** — requires the window server
  terminal rendering exists to avoid; multiplexer surfaces deferred.
- **Store encryption opt-out** — whole-store, always on.

# Tab Workspaces

Stability: `Contract` · Status: `Partial`

`DVTabWorkspace` is a generated application component — like `User.Table()`,
composed from `DVBox` and `DVText`, introducing no new primitive — that owns
the tab strip, reordering, tear-out and re-dock, wired to `DV.Window`.

```dart
@DVPage(title: 'Workspace')
Widget _workspacePage(BuildContext context) => DVTabWorkspace(
      initialTabs: [
        DVTab(DVRoutes.orders),
        DVTab(DVRoutes.customers),
        DVTab(DVRoutes.reports),
      ],
      workspace: 'default',          // persistence name; null disables
    );
```

A tab is a route — the same identity a window has — which is what makes
tear-out navigation rather than surgery.

- **Reorder** — drag within the strip; on TV and watch the strip renders as a
  platform-appropriate switcher and reorder is a context action. Pure UI; no
  windowing capability required.
- **Tear-out** — drag beyond the strip, or a context-menu action where drag is
  unavailable. Gated on `capability.tearOut`; executes
  `DV.Window.open(tab.route)`. Where `tearOut` is false the drag gesture is
  absent rather than broken, and the explicit "open in new window" affordance
  is shown only where `capability.multiWindow` is true.
- **Re-dock** — dragging a tab into another window's strip. Same-engine targets
  hit-test across windows and hand the object over; separate-engine targets
  re-dock by adoption: the receiving workspace adds the route, the source
  closes it. Same convergence, two steps.
- **Empty-window rule** — a workspace window whose last tab leaves closes
  itself; if the OS closes a workspace window around its tabs, they fold into
  `main`. Workspace state policy, not window callbacks, so tear-out, re-dock
  and cleanup are one transition.
- **Duplicate tabs** — a route already open as a tab focuses that tab; a
  deliberate second tab says `DVTab(route, duplicate: true)`, mirroring
  `open()`.
- **Persistence** — layout, tab order and active tab persist under the
  workspace name through `persistWorkspace` / `restoreWorkspace`, tenant- and
  user-scoped.

Capability-shaped, never capability-broken:

```text
tearOut: true       → detachable tabs                        (desktop, iPad)
tearOut: false,
  multiWindow: true → tabs plus explicit "open in new window" (web, Android)
multiWindow: false  → tabs only; open() navigates            (iPhone, TV, watch, kiosk, terminal)
```

Web tear-out by drag is false because a drag ending on the desktop cannot open
a popup without a gesture-attributed call; web gets the explicit affordance,
which satisfies the gesture requirement.

Tear-out on a separate-engine target is: write the tab's `workspace.*` shared
keys, open the window at the route, let the new engine read them on boot. The
route carries identity and the store carries state, so a slow-starting window
loses nothing — the state is waiting for it.

Tear-out never produces a kiosk window: kiosk windows come from policy, not
from a gesture, and a tab dragged out of a strip is a regular window.

Sharing is always explicit at the signal declaration. A workspace does not
implicitly share its tabs' page signals, because implicit persisted writes of
arbitrary signal values are both a redaction risk and a write-amplification
one.

# Dartvel Studio

Stability: `Draft` · Status: `Partial`

Dartvel Studio is the admin section every Dartvel application ships with —
WordPress's admin for a Flutter platform. Every app is fully self-contained,
frontend and backend, regardless of publish target: the app carries the tools
to manage itself.

Studio provides:
- **Page management with a visual builder.** Pages are managed like WordPress
  content, edited with a builder that sits between a free canvas (Figma) and a
  page-based editor (WordPress/FlutterFlow) — Framer's middle ground.
- **Model management.** Generated model CRUD, driven by the same metadata the
  admin already uses.
- **Frontend and backend function building, free.** Drag-and-drop composition
  of behaviour, Webflow/FlutterFlow-style, in two sections: Frontend for what
  runs in the app — what a button does — and Backend for what runs on the
  server. A page builder without them would be a page builder whose buttons
  do nothing, which is why they are not Pro.
  A `DVWorkflowDocument` is a serializable step tree — `call`, `set`,
  `condition`, `return` — with a side and typed inputs, that `DVWorkflows.run`
  executes directly, so saving publishes. `toDartSource()` exports a backend
  one as an ordinary `@DVBackendFunction` and a frontend one as a plain
  function in the app whose calls go through the generated client, so the
  builder can be dropped. Steps call actions registered with
  `DVWorkflows.registerAction`, which is the same code an application calls.
  A run fails loudly: an unknown action or variable, or an input of the wrong
  type, stops it and names the step, rather than yielding null and reporting
  success.
  The Backend section also lists the backend functions the project wrote in
  code, which are edited in their files rather than here.

## Where Studio lives today

The open-source Studio is `DVStudioScreen` in `dartvel_flutter`. It is a
Flutter widget with a dark navigation rail of sections:

- **Pages** opens on a site overview. It lists **every route the application
  answers**, not only what Studio stored: the compiled routes -- from the
  generated route manifest (`dartvelRouteManifest`) when Studio runs inside
  the application, or from the project graph a build writes beside a served
  Studio -- and the pages stored in Studio, merged by one function
  (`dvStudioSitePages`) and each marked **Code**, **Studio** or **Override**.
  A dynamic route is listed as the pattern it is, with its parameters. The
  overview counts them (how many in code, made in Studio, overridden), with a
  card per page: a stored page's thumbnail drawn by the application's own
  renderer, a compiled page's file and parameters.
- A **compiled page opens as what it is made of**, read-only: inside the
  application, as its route draws it (`dartvelPagePreview`); on a served
  Studio, as the structure the build's semantics capture recorded
  (`<mount>/api/site/structure`). **Edit this page** turns that structure into
  a page document on the canvas, and deploying it stores an override that
  takes the route over. **Restore compiled page** deletes the override and
  the compiled page serves again. A dynamic route cannot be overridden as a
  whole; its banner says so.
- **Flags** appears when `DVStudioScreen(flags:)` is given, and is described in
  Feature Flags and Staged Rollout.
- **Operations** appears when `alerting:` or `incidents:` is given, and shows
  service levels, alerts, incidents and the status page (Alerting, SLOs and
  Status Pages).
- With `content:` and `actor:` the editor follows Content Workflow: a state
  pill, a primary action decided by the actor's policy, a review panel,
  scheduling, history with a node-level diff, and signed preview links.

An application adds its own sections with `DVStudioSection` and hooks into the
editor with `DVStudioEditorHook`. Approval, multi-user editing, saved revision
history, reusable components and Figma import are Studio Pro, which comes with
Dartvel Cloud. Pro lives in `dartvel_studio_pro` in the private enterprise
repository and attaches through those same seams, so an open-source build
shows no tab that opens onto nothing, and Pro is not in the default
web-server binary. The function builders are free and ship in
`dartvel_flutter`; in the Studio a web-server binary serves they keep their
functions through the Studio API, since a browser has no database of its
own.

`dartvel admin generate` writes `lib/pages/_dartvel_admin/studio.page.dart`,
which opens `DVStudioInApp` behind the `viewAdmin` policy, over the
application's own `dartvelRouteManifest`, `dartvelStudioModels` and
`dartvelPagePreview`. It reads through the same `DVStudioApi` a server
answers with, in the same process over `DV.Database`, so a phone, a desktop
and a served Studio list and edit pages and data the same way and differ
only in where things are stored. When the backend
serves the admin mount (see Admin, Devtools, and Scaffolding), the client
stops compiling those generated pages and compiles Studio on its own
instead: `dartvel build web-server` builds `DVStudioApp` into the admin root,
and the backend serves it at `/__studio`. That is `DVStudioScreen` with the
page builder deploying to the server's `dartvel_pages`, and sections named for
someone who has never written code: Data (each model's records with an edit
form), Site map, Backend and Tasks (from the build's project graph), Queue,
Cache, and Team (who holds a Studio grant). The editor's primary action reads
Deploy, the word `dartvel deploy` uses, and its menu lists where the page
goes -- Website, Phones and tablets, Desktop apps, TVs, Browser extensions and
Devices (`DVDeployTarget`) -- each with when a visitor sees it, then Deploy now
and Restore original page. The ticked targets are stored on the document; one
with none reaches every app. The website reads deployed pages from the server
that serves it, and an installed app from its backend at launch
(`DVPageStore.fromBackend`, set by the generated runtime when
`dartvel.admin.enabled` is true), and each serves only the pages deployed to its
target. Studio has no Windows section: it runs on the server, and the windows
of whichever app hosts it are nobody's business there.

## The page builder

The builder manipulates **real widgets, not a canvas facsimile**. No
CustomPaint re-implementation of the UI: the editing surface instantiates the
same `DVBox`/`DVText`/generated components the running app renders, so what is
edited is what ships. It must be feature-rich enough that Dartvel itself could
be rebuilt with it.

- Drag/drop inserts and moves actual widgets. `DVStudioPalette` is the source
  list, `DVStudioCanvas` renders the document as real widgets with selection
  and drop targets layered over it, and `DVStudioEditorController` owns
  selection and a bounded undo/redo history — an editor without undo is not an
  editor, since a mis-drop that cannot be reversed loses work.
- Properties, modifiers, gestures, and actions are edited on the selected
  widget through `DVStudioInspector`; actions bind to `DV.Navigation`,
  backend functions, and signals.
- View-code at any time (Figma/Webflow-style), and full code export: a page
  document exports to the same private `@DVPage` source a hand-written page
  uses, with no builder runtime required afterwards.

Studio control colour tokens resolve against the containing app’s effective
Material colour scheme, including custom light and dark themes.

The editor is laid out like the design tools it is compared with:

- **Toolbar.** Back to the overview, the route with a Published or Draft badge,
  desktop, tablet and phone widths, Fit, 50% and 100% zoom, undo and redo,
  Code, Revert and Publish. Below about 760 pixels the viewport controls go
  first, then the labels on Code and Revert.
- **Artboard.** `DVStudioCanvas(viewportWidth:, zoom:)` lays the page out at
  the device's width on a dotted workspace. The selected node gets an outline,
  a chip naming it and corner handles. Hovering outlines only the innermost
  node. Tapping the workspace clears the selection, and Delete, Escape, undo
  and redo work from the keyboard.
- **Layers.** `DVStudioLayers` shows the document as a tree with collapsible
  containers, shares its selection with the canvas, and moves a node when a
  row is dragged onto a container. It reaches nodes the canvas cannot, such as
  a spacer with no height. Keyboard selection and expansion expose named
  accessible actions and visible focus outlines.
- **Insert.** `DVStudioPalette` is searchable and grouped into basics and
  layouts. A tile drags onto the canvas, or a tap inserts it into the selected
  container, beside a selected leaf, or into the page. Keyboard activation
  inserts without dragging; read-only palettes cannot insert or start drags.
- **Inspector.** `DVStudioInspector` opens on a header naming the node, then
  groups properties: content, layout, size and spacing, typography, fill,
  border, effects and interaction. Any property no group names lands in Other,
  and a test holds every property reachable on every kind of node. Numeric
  padding and margin controls include all four edges; named values override
  uniform spacing, including an explicit zero, in saved documents and exported
  Dart. Compact visible labels retain complete semantic property names.

The load-bearing primitive is the **page document**: a serializable widget
tree (`DVPageDocument`) that the builder edits, the renderer instantiates as
real widgets, the store persists through `DV.Database`, and the exporter lowers
to Dart source. Everything else in the builder is UI over these four
operations.

```dart
final document = DVPageDocument(route: '/pricing', title: 'Pricing');
// Editor operations — what drag/drop and the inspector call:
final editor = DVPageDocumentEditor(document);
editor.insert(DVPageNode.text('Plans'), parent: document.root.id);
editor.update(nodeId, (node) => node.withProperty('fontSize', 24));
editor.move(nodeId, parent: otherId, index: 0);

// The same document, three ways out:
DVPageDocumentRenderer(document)   // real widgets, in-app and in-editor
document.toDartSource()            // full code export, @DVPage form
await DVPageStore().save(document) // persisted, immediately publishable
```

## Publishing

- Saving publishes: stored documents are served to running apps immediately —
  page content is data, like WordPress posts.
- **A stored document overrides the compiled page.** A compiled `@DVPage` is
  the entrypoint an app ships with, not a permanent fixture: the editor has to
  be able to change it, or a shipped page could never be edited, only added
  to. Deleting the document restores the compiled page, so an edit is always
  revertible.
- Routes with no compiled page at all are served from the store too, so the
  editor can add pages as well as edit them.
- A page already on screen reloads when its own document is saved, so an edit
  reaches a running app without navigation.
- Compiled export: `document.toDartSource()` emits the page as ordinary
  `@DVPage` source for projects that want the builder out of the loop.
- OTA on command: `dartvel updates patch` pushes builder-made changes to
  installed applications. Documents travel as a `DVPageBundle` — a versioned
  set of pages plus the routes it withdraws — and `DVPageBundleInstaller`
  writes them into the store on apply. Applying a version twice is a no-op,
  because a patch can be delivered more than once and re-applying it would
  undo edits made since. A rollback ships the previous bundle rather than
  inverting one, which is the only way to be sure what an app ends up with.

---

# Content Workflow

Stability: `Draft` · Status: `Partial`

Studio publishes on save, and for one person editing their own site that is
exactly right — the shortest path from a change to the thing being changed.
It is wrong the moment there is a colleague. A draft that cannot be held back
is a change nobody can review; a correction that has to go live at 09:00 has
to be made at 09:00 by whoever is awake; and "who approved this" has no answer
because approving was never a step.

This section adds the states, not a second editor. Everything in Studio still
edits the same documents through the same four operations; what changes is that
a document has a **state**, and only one of those states is what a running
application is served.

## One workflow, four document kinds

Page documents, scene documents, theme overrides and translation catalogs are
all stored, versioned data edited in Studio, so they take one workflow rather
than four:

```text
draft → review → scheduled → published
          ↑                      │
          └──────── changes ─────┘
```

- **draft** is private to the people who can edit. It is never served, never
  prerendered, and never reachable by a crawler.
- **review** is a draft with a reviewer asked. The document is frozen against
  further edits for the length of the review, because a reviewer approving a
  moving document approves nothing.
- **scheduled** is an approved version with a time on it.
- **published** is the one version served, and the only state a running
  application can be given.

A published document is never edited in place. Editing one opens a new draft
beside it, so the live version keeps serving while the next one is written —
which is also why rollback is possible at all.

```dart
final draft = await DVContent.draft(document);        // a new draft beside live
await DVContent.submit(draft, to: reviewers);          // → review
await DVContent.approve(draft, as: reviewer);          // → approved
await DVContent.schedule(draft, at: opensAt);          // → scheduled
await DVContent.publish(draft);                        // → published, now

draft.state;        // DVContentState.review
draft.history;      // versions, with who moved each one and when
draft.diff(against: DVContentVersion.published);
```

## Preview is a signed URL on the real site

An unpublished version has to be viewable, and the only view worth anything is
the one on the production host: a preview rendered by a different server, at a
different address, with different data is a preview of a different thing.

So a preview is the production application serving a named version to a bearer
of a signed, expiring link — the same signing the Media Pipeline uses for
transformation URLs, for the same reason. The link carries the document id, the
version and an expiry, and the server verifies before it renders. An expired or
altered link renders the published version and reports `DV-CONTENT-001`; it
does not render the draft and it does not 404, because the published page is
the honest answer to "show me this route".

Preview versions are excluded from static generation, from `sitemap.xml`, and
carry `noindex` — a draft that a crawler can reach is a draft that is published,
whatever the state field says.

## Scheduling is durable work, and a missed slot says so

A scheduled publish is a job on the existing durable-work layer, not a timer in
a Studio tab. It survives a deploy, a restart and the person who scheduled it
going home.

Two honesty rules, because both failures are quiet:

- If the document changed after approval, the scheduled publish **refuses** and
  reports `DV-CONTENT-002`. Publishing the newer text would ship something
  nobody approved, and publishing the approved version would silently discard
  an edit. Neither is a decision a scheduler should make.
- If the slot passes without the job running — the worker was down, the queue
  was drained — the miss is reported as `DV-CONTENT-005` rather than published
  late without comment. A press release that goes out four hours after the
  embargo is a different event from one that goes out on time.

## Roles are policy actions, not a Studio setting

Studio does not grow a permissions system of its own. `edit`, `review`,
`publish` and `schedule` are policy actions like `update` and `delete`, checked
through `DV.Auth.authorize` against the same policies everything else uses, and
assigned per organization by the machinery in Organizations, Membership and
Invitations.

```dart
DV.Auth.authorization.register<User, DVPageDocument>(
  DVContentAction.publish,
  (User user, DVPageDocument document) =>
      organizations.hasRole(organizationId, user.id, DVOrgRole.admin),
);
```

The actions are the constants on `DVContentAction`: `edit`, `review`,
`reviewOwn`, `publish` and `schedule`. The role check comes from
`DVOrganizations.hasRole`, which fails closed for a closed or unknown
organization. There is no Studio role type.

A publish attempted without the action is refused with `DV-CONTENT-003`, and
refused in the backend rather than by hiding the button — a hidden button is
not an authorization check.

The consequence worth stating: a reviewer cannot approve their own draft unless
the policy says so. That is a policy decision an application makes, not a rule
Dartvel imposes, and the default generated policy says no.

## Translation catalogs take the same path

Catalogs are documents too, so they inherit all of the above rather than
growing a parallel flow. What they add is where a draft comes from: a machine
translation, produced through the AI adapters and charged to the same token
meters as any other AI feature.

A machine-translated string enters as a **draft, marked machine-translated**,
never as a publish. If one reaches `published` without a human having touched
it, that is reported as `DV-CONTENT-004` — not refused, because for some
applications and some locales it is the right trade, but never silent, because
the usual way a bad translation ships is that nobody knew a machine wrote it.

Catalogs travel to installed applications the way pages do, as a versioned
bundle with idempotent apply and previous-bundle rollback.

## Data model records take the same path

A data model's records are content too when somebody has to sign them off: a
news article, a price list, a policy page kept as records. One flag puts them
on the workflow:

```dart
@DVModel(workflow: true)
class const _Article({required final String id, required final String title});
```

- Versions are kept in the same `dartvel_content_versions` table, under the
  model's own kind: its name, or `<module>.<Model>` for a module's model
  (the blog module's `blog.BlogPost`), so the feature is generic and is never
  wired per model.
- **The model's table holds what was published and nothing else.** Publishing
  writes the record there (restoring it first when the model deletes softly
  and it had been withdrawn); withdrawing a published record deletes it, or
  marks it deleted where the model has `softDelete: true`. A draft is not in
  the table, so it is on no page, in no list and in no data API answer. Those
  writes are the workflow's `onPublished` and `onWithdrawn`, after the commit,
  as they are for scenes and interface text.
- **A write that skips the workflow is refused**: Studio's plain record save
  and the model data API (`/_dartvel/data/<Model>`, `/api/v1/<Model>`) answer
  a create, change or delete with `403 workflow` and a message saying to save
  a draft and publish it through the workflow. A model without the flag saves
  exactly as before.
- **Roles are the policy actions above**, named on the model:
  `<Model>.edit`, `<Model>.review`, `<Model>.reviewOwn`, `<Model>.schedule`
  and `<Model>.publish`, registered with
  `DV.Auth.authorization.registerAction`. Where the application registers
  none, anybody granted Studio may edit, review, schedule and publish, and
  nobody approves a version they edited: `reviewOwn` is granted only by a
  policy, so a review is always somebody else's.
- **Studio's Data screen** lists the workflow's records, drafts included,
  with each one's state, and the record editor shows the state, the actions
  Save draft, Submit for review, Approve, Schedule (a date and time),
  Publish and Withdraw, each enabled or refused with the workflow's own
  reason, and the version history with who moved each version and when.
  Every record keeps its own URL (`/__studio/models/<Model>/<key>`).
- A scheduled publish runs from the server: the generated backend sweeps the
  workflow models every 30 seconds, dispatches what is due as a job on
  `DVQueues` (queue `dartvel-model-workflow`) and asks the scheduler's
  authority again at the slot. A missed slot is `DV-CONTENT-005`, as for any
  document.
- `local: true` with `workflow: true` stops the build: a device-only model
  never reaches the server that publishes.

Not built yet: preview links for a model record's draft, a diff between two
versions in Studio, and "request changes" and "cancel schedule" buttons in the
record editor (the workflow has both; Studio offers Withdraw instead).


## What bundles already had, and what this adds

`DVPageBundle` already ships a versioned set of documents, applies twice
without harm, and rolls back by shipping the previous bundle rather than
inverting the current one. None of that changes.

What workflow adds is the record: **which version was approved, by whom, and
when** travels with the bundle. Without it, a rollback restores content but
loses the fact that the restored version was the reviewed one, and the next
question after an incident — "was this signed off?" — has no answer in the
system that shipped it.

## Deliberately absent

- **A second editor, or a second store.** These are states on the documents
  Studio already edits, persisted through `DV.Database` like everything else.
- **Workflow for compiled `@DVPage` sources.** A page in the repository already
  has a review workflow, and it is git. Compiled pages participate only as the
  thing a stored document overrides, exactly as today.
- **Approval quorum, parallel reviewers, and conditional routing.** One
  reviewer, one approval, in v1. Multi-party approval is an organization policy
  question, and inventing a rule engine before anyone has asked for one is how
  a workflow becomes the product.

## Diagnostics

| Code | Reason | Level |
|---|---|---|
| `DV-CONTENT-001` | a preview link failed verification or had expired; the published version was served | `warning` |
| `DV-CONTENT-002` | a scheduled publish was refused because the document changed after approval | `warning` |
| `DV-CONTENT-003` | a publish or schedule was refused; the actor lacks the policy action | `error` |
| `DV-CONTENT-004` | a machine-translated string reached `published` without human review | `warning` |
| `DV-CONTENT-005` | a scheduled publish missed its slot and did not run | `warning` |

---


# Admin, Devtools, and Scaffolding

Stability: `Draft` · Status: `Partial`

Other batteries-included frameworks provide strong admin and tooling surfaces.
Dartvel should generate them from the same metadata used by models, pages,
jobs, signals, policies, and middleware.

```bash
dartvel admin generate
dartvel devtools                # writes the same pages as admin generate
dartvel admin grant <user-id>   # let an account open Studio on a deployment
dartvel admin revoke <user-id>
dartvel admin list
```

`dartvel admin generate` (and `dartvel devtools`, which writes the same files)
puts Flutter pages under `lib/pages/_dartvel_admin`, each behind the
`viewAdmin` policy, which refuses when the application has configured nothing
to answer it:

- Studio, the page builder (`DVStudioScreen`)
- model CRUD admin, which asks the model's policy before it offers an action
  and again before it writes
- queue and job dashboard with retry and discard for failed jobs
  (`DVQueueAdmin`)
- mail and notification outbox
- policy and permission explorer, with the model sync channel inspector
- route and page explorer
- cache and tag explorer
- billing and product analytics records from the local providers
  (`DVTelemetryAdmin`)

## The admin mount

The admin belongs to the backend. A web-server build carries a dashboard and
serves it at a mount, `/__studio` unless `dartvel.admin.path` moves it. The
path is a default so a new project works with no configuration, and a setting
because a fixed admin path is the first thing a scanner tries. A path that
does not start with `/`, is `/` itself or contains `:` or `*` is refused, and
so is an application page inside the mount, with both the file and the setting
named.

```yaml
dartvel:
  admin:
    path: /__studio     # the default
    enabled: true       # required for a release or profile build
```

- A development build serves it with no configuration. A release or profile
  build serves it only with `enabled: true`.
- When the mount is enabled, the client stops compiling the pages in
  `lib/pages/_dartvel_admin`, so the editor is not shipped to every user.
- On a release mount the caller must be signed in **and** allowed the
  `Studio.access` action by `DV.Auth.authorization`. Nobody is allowed by
  default, so a customer who signed up to the application does not get in.
  `dartvel admin grant <user-id>` writes a grant into the database the
  application runs with, and `revoke` and `list` read the same table. They
  take `--database` for a SQLite file such as a web-server binary's
  `dartvel_data/data.db`, else `DATABASE_URL`, else `dartvel.database`, and
  `--tenant` for a tenant other than the default. A database file that does
  not exist is refused. An application that already knows its operators
  registers its own `Studio.access` action instead. Deleting an account
  (`POST /auth/account/delete`, or the sweep that finishes a scheduled
  deletion) removes its grants on every tenant before the account goes.
  When the account is the owner the first run created, the record of that
  first run keeps a pseudonym in place of the id and no e-mail address, and
  the file that carried the printed password is removed. The record itself
  stays, so the application still counts as having had a first run and no
  operator becomes its owner by the owner leaving.
- A caller who may not see the admin gets exactly the answer a route that does
  not exist gets: the same status, no `WWW-Authenticate`, nothing naming a
  studio. Everything under the mount is hidden with it. Admin responses are
  never stored by a shared cache.

`DVAdminServer` in `dartvel_core` makes these decisions, and `dartvel dev --release`
and the generated backend both call it.

What the mount serves is Studio: `DVStudioApp`, compiled by `dartvel build
web-server` as a Flutter web application of its own with its base at the
mount and its renderer carried rather than fetched from a CDN. It imports
nothing of the application. It reads through the mount:

- `<mount>/api/models` and `<mount>/api/models/<Model>/records[/<key>]`: each
  model's records, read and written through `DVRecordTable` on the request's
  tenant. An edit carries the version it was read at and is refused with 409
  when the record has moved. Sensitive fields are never sent and a write that
  names one is refused. The generated backend learns each model's table, key
  and fields from `dartvelStudioModels`, written beside the public page specs.
- `<mount>/api/pages`: the page builder's documents, in `dartvel_pages`.
- `<mount>/api/site`: every route, compiled and stored, each marked `code`,
  `stored` or `override`, with its page, file and parameters; and
  `<mount>/api/site/structure?route=` the structure the build captured for a
  compiled page (`dartvel build` copies each route's semantics tree into
  `<admin root>/structure`; a development server reads
  `.dart_tool/dartvel_semantics` directly).
- `<mount>/api/models/<Model>` (`PUT`, `DELETE`): a data model **designed in
  Studio** -- its key, fields and their types, rules (`min`, `max`,
  `minLength`, `maxLength`, `pattern`, `unique`), relations, indexes and
  access -- stored as a definition in `dartvel_models` and served without a
  rebuild, its records in the table its `@DVModel` would have
  (`Article` in `articles`). A stored definition never shadows a compiled
  model. Deleting one keeps its records. `POST <mount>/api/models/<Model>/source`
  writes it to `lib/models/<model>.dart` as the `@DVModel` that compiles back
  to the same spec, only where the server has a source tree (`dartvel dev`),
  and never over a file somebody wrote by hand.

One description of a model serves both: the generator reads
`@DVModel.validate(...)`, `@DVModel.uniqueField()`, `@DVModel(indexes:,
access:)` into the same `DVStudioModelSpec` Studio stores for a designed model,
and every write through Studio or the data API is checked against it.

A model designed in Studio has a **data API** at `/_dartvel/data/<Model>`
(list and create), `/_dartvel/data/<Model>/<key>` (read, change, delete) and
`/_dartvel/data/<Model>/schema`. Who may do each is the model's access --
`anyone`, `signedIn`, `team` (Studio.access) or `nobody` -- unless the
application registered a policy for `<Model>.<action>`, which is asked
instead. A refused read answers as a path that does not exist; a write needs
the `x-dartvel-csrf-token` header. A list with none of the parameters below
answers every record, `{records: [...]}`, as it always has.

The same data API can be **opened to other sites and apps**, and that is off
by default. `dartvel.dataApi.enabled: true` (or the `dataApi` getter of a
`DartvelConfig` class) turns outside access on for the project, and each data
model is opened on its own: under `dataApi.models` in `pubspec.yaml`
(`Article: { public: true }`, `Product: { writes: true }`, `Note: true`) or
with the switches under "Other sites and apps" on the model's settings in
Studio, which win over the file. Opening adds, to the one handler:

- models written in code: an opened one is served at `/_dartvel/data/<Model>`
  too, through the record layer Studio writes through; without outside access
  a code model is read and written through its generated class only;
- keys: `Authorization: Bearer dvk_...`, made and taken back on Studio's API
  screen (`<mount>/api-keys`), read only or read and write, for every opened
  model or one, stored as a SHA-256 hash and shown once; every refused key
  gets the same 401. A key reads only opened models it was made for and
  writes only to a model opened for writes;
- a stable alias, `/api/v1` (`dataApi.path` moves it): the same handler, so
  `/api/v1/<Model>` and `/_dartvel/data/<Model>` answer alike;
- rate limits: a key is limited by its rate plan, one of
  `dartvel.platformApi.ratePlans` chosen when it is made (the first declared
  unless another is picked), by the platform API keys' own limiter; a key
  whose plan is not declared is refused. With no plans declared keys are not
  limited. Each visitor with neither key nor session may make
  `dataApi.publicRateLimit` requests (60/minute). Over either, 429 with
  `Retry-After`.

The switches made in Studio are kept in Studio's keyed settings
(`dartvel_studio_settings`, one key per data model under `dataApi.models.`),
not a table of their own. `openapi.json` is built by the same OpenAPI builder
as the backend functions' document (`dvOpenApiDocument`).

Whatever the address, and with outside access on or off:

- a list takes `limit` (1 to 100, 20 by default) and `offset`,
  `filter[field]=value` for an exact match and `filter[field][op]=value` with
  `ne`, `contains`, `startsWith`, `in`, and `lt`/`lte`/`gt`/`gte` on text,
  dates and choices, and `sort=field,-other`; then it answers a page,
  `{records, meta: {total, limit, offset}, links: {next, prev}}`. At the
  alias a list is always a page;
- `openapi.json` is an OpenAPI 3.1 document of the models the caller may
  read, and the address itself lists them.

Who may read is one rule, `dvModelActionAllowed`: a registered `<Model>.view`
policy, else the model's access; a code model with no policy is the team's,
or anybody's when opened as public, and nobody without a key or a session
reads a code model that is not public. A refused read, a closed model and an
unknown one all answer as a path nobody serves. A sensitive field is never
sent, filtered on or sorted by. A session's write needs the CSRF header; a
key's does not.

Not built: comparing or sorting by number fields (they are stored as text,
so only exact matches are offered and the rest is refused), cursor paging,
per-record policies (a policy is asked per model), key expiry chosen in
Studio, and the keys' use counts.
- `<mount>/api/grants`: who holds a Studio grant.
- `<mount>/graph.json`: the project graph captured at build time, for the
  Site map, Backend and Tasks sections.

The API sits behind the same decision as the files, so a caller who may not
open Studio gets the missing-route answer there too. Writes must carry the
`x-dartvel-csrf-token` header.

Not built yet: queues and cache tags in Studio, grant and revoke from Studio
(they are CLI only), editing fields whose type is not a scalar, and the models
of a mounted module. `dartvel dev --release` serves Studio routes and its API
through the shared web-server handler, with a local development grant.

## Still to generate

Stability: `Draft` · Status: `Designed`

- search index status
- logs, metrics and traces views
- the local request recorder below

## The local request recorder

In development, one surface records what the application just did: each
request with its lifecycle stages and timings, the queries it ran, the jobs it
enqueued, the mail it sent, the cache keys it touched, the AI calls it made.
Opened from `dartvel devtools`, kept in a bounded local store, and never
enabled in a release build — the reason to state that plainly is that a
recorder of every request and query is an excellent way to leak an application
to whoever can reach it.

It is a rendering of what Monitoring and Distributed Tracing already emit, at
the one moment the developer is looking: locally, where a trace backend is not
running and nobody wants to configure one to find out why a page issued forty
queries. The N+1 diagnostic already names the problem; this is where it is
visible without leaving the machine.

Admin UI must use `DVBox`, `DVText`, generated model components, and Dartvel
modifiers. It must not introduce new primitive widgets.

---

# Data Import, Export, and Reporting

Stability: `Draft` · Status: `Partial`

Dartvel should include typed bulk data workflows:
- CSV, JSON, NDJSON, and Excel import/export, and PDF export
- generated import validation
- row-level error reports
- resumable imports through queues
- tenant-aware exports
- policy-filtered exports
- scheduled reports
- streamed large exports

```dart
await User.importCsv(file);
await User.importResumableCsv(file, queue: 'imports', chunkSize: 500);
await User.importNdjson(lines);
await User.importResumableNdjson(lines, queue: 'imports', chunkSize: 500);
await User.importExcel(tabSeparatedRows);
final export = User.exportNdjson(users);
final spreadsheet = User.exportExcel(users);
final document = await User.exportPdf(users);
final invoice = await order.exportPdf();   // one record, the instance alias
final tenantExport = User.Export.csv(
  users,
  options: DVExportOptions<User>(
    tenantId: 'tenant_123',
    policyFilter: (user) => user.active,
    chunkSize: 1000,
  ),
);
await for (final chunk in User.Export.streamNdjson(users)) {
  await DV.FileStorage.put(chunk.fileName, chunk.bytes);
}
final report = await Order.Report.monthly(...);
final scheduled = Order.Report.scheduleMonthly(cron: '0 8 1 * *');
await Order.Report.dispatchMonthly(
  cron: '0 8 1 * *',
  queue: 'reports',
);
```

Exports use storage providers and queued jobs for large datasets.
Resumable imports dispatch typed `DVImportChunk` payloads through `DVQueues`, so
workers can process large files without holding the entire import in one request.
Tenant-aware and policy-filtered exports use `DVExportOptions<T>`, attach export
metadata to `DVExportResult`, and can stream CSV/NDJSON chunks for large files.
Scheduled reports generate typed `DVScheduledReport` payloads and dispatch them
through `DVQueues`, so cron workers can execute report generation with durable
retry, queue selection, priority, and report-period metadata.

## PDF

Billing implies invoices and this section implies reports, and both of those
are documents somebody prints, attaches to an email, or files for seven years.
PDF is an export format here:

```dart
final receipt = await Order.Export.pdf(
  orders,
  options: DVExportOptions<Order>(tenantId: 'tenant_123'),
  document: const DVPdfOptions(
    paper: DVPaper.a4,
    margins: DVInsets.mm(18),
    header: DVPdfRunning.title,
    footer: DVPdfRunning.pageNumbers,
  ),
);
```

**It is the same rendering path as everything else.** A PDF is produced by
printing the document Static Web Generation already produces for that route or
model page — the same semantic HTML, the same generated styles, the same
fonts as the application's own, embedded. Dartvel does not carry a second
layout engine for paper. A separate PDF widget tree would mean every invoice
existed twice, diverging quietly until somebody noticed the printed total was
from last year's template, and it would need its own tables, pagination and
text shaping, which a print stylesheet already has.

Paged behaviour — repeating a table's header row across pages, keeping a total
with its table, page breaks between records — is CSS, in the print stylesheet
that generated pages already carry. An application overrides it the way it
overrides any other generated style.

Rendering runs where a browser engine is: the web-server or the backend, using
the same headless browser `dartvel build web` uses to capture semantics. A
client asks the backend for the document rather than rendering one, because
putting a rendering engine on a phone to produce a file it is about to upload
is the second path this section refuses. A deployment with no renderer
available fails typed at build (`DV-EXPORT-002`) rather than at the moment
somebody presses Download.

Exports are policy-filtered and tenant-scoped as above, and
`@DVModel.sensitiveField()` values are excluded from the document by the same
rule that excludes them from a CSV — a PDF is a serialization like any other,
and the most likely one to be emailed to somebody outside the tenant.

| Code | Reason | Level |
|---|---|---|
| `DV-EXPORT-001` | PDF export requested for a route with no generated document | build `error` |
| `DV-EXPORT-002` | no PDF renderer available in this deployment | build `error` |
| `DV-EXPORT-003` | document exceeded the configured page or byte budget | `warning` |

---


# Change Data Capture and Warehouse Sync

Stability: `Draft` · Status: `Partial`

Data Import, Export, and Reporting moves data out of the application on
request: somebody asks for a CSV, a report runs on a schedule, a PDF is
rendered. That is a pull, and it is the wrong shape for two things applications
need constantly — keeping an analytical store current, and letting another
system follow what changed.

Outbound Webhooks already delivers an event to an endpoint. A warehouse does
not want an endpoint; it wants a table, in order, with the rows it missed while
it was down.

## The stream is the model's own writes

Every model write already emits a lifecycle signal. Change data capture
materializes those into an ordered, replayable log rather than instrumenting
anything new:

```dart
@DVModel(capture: true)
class _Order(
  final String reference,
  @DVModel.sensitiveField() final String customerEmail,
);
```

Three properties it inherits by construction, because they are properties of
the thing it is reading:

- **Tenant scope travels with the row.** A change is captured with the tenant
  it belongs to, so a destination that serves one tenant is not filtered after
  the fact — which is the filtering that gets forgotten.
- **Sensitive fields are redacted in the log itself**, not on the way out. A
  capture log that holds a value and relies on every consumer to drop it has
  already leaked it to the log's own storage, its backups, and whoever can read
  those.
- **Deletes are events.** A warehouse that only receives inserts and updates
  silently keeps deleted rows for ever, and every count computed from it is
  wrong in a direction nobody checks.

## Declared, not wired

The annotation and the destinations in `pubspec.yaml` are all an application
writes:

```yaml
dartvel:
  capture:
    retention: 7d
    destinations:
      warehouse:
        type: database
        connection: WAREHOUSE_URL   # the secret's name, never its value
        models: [Order]
        lagThreshold: 10m
```

The server creates the log, delivers each destination on its own queue with
retries, backfills a destination or data model it has never copied, reports
lag and prunes the log. The log, the consumers, the destinations and their
jobs are the framework's and not in the surface an application imports, for
the reason every capability of a model is: an application that has to wire
the machinery is carrying a second description of what the pubspec already
says. A connection written into the pubspec is refused (`DV-CDC-007`),
because the pubspec is committed and shipped.

The log and a destination are written through the record operations of
Storage-Neutral Records, so neither assumes the store it is in speaks SQL.

## Destinations are adapters, and they are not databases

ClickHouse, BigQuery, Snowflake-class warehouses and Parquet in object storage
are **sync destinations**, reached through adapters that write batches.

This is worth stating precisely, because the Database section lists ClickHouse
and BigQuery among its providers while recording them as out of scope by
decision. Both statements are now made to agree: they are not operational
database adapters — no model is stored in them, no query is served from them,
no migration runs against them — and they are supported here, as places a
capture stream is written to.

Schema changes at the destination follow the plan Schema Evolution already
produces for the source. A column added by an expand step is added at the
destination before rows carrying it arrive; a contract step removes it after.
Reusing that plan is what keeps the two from drifting, since a warehouse whose
schema is maintained by hand is a warehouse that breaks on the deploy nobody
connected to it.

## Backfill is a job, and lag is a metric

A destination added today wants the history it missed. Backfill runs as a
resumable durable job with progress in Studio, the same machinery Schema
Evolution uses for its own backfills, rate-limited so filling a warehouse does
not degrade the application serving customers.

**Lag is monitored, not assumed.** The distance between the newest captured
change and the newest delivered one is a metric with an alert rule available in
Alerting, SLOs and Status Pages, because the failure mode here is not an error —
it is a dashboard that is quietly four hours old while everyone reads it as
current (`DV-CDC-003`).

## Delivery is at-least-once, and says so

Each adapter declares what it can promise, and none of them promises
exactly-once, because exactly-once across a network and two systems is not a
thing an adapter can offer honestly. Rows carry a change id and a sequence, so
a destination that can deduplicate does, and one that cannot is told what it is
getting (`DV-CDC-004`).

Retention on the log is bounded and declared. A consumer that falls behind the
retention window cannot be caught up by replay, so it is told to backfill
instead of being silently handed a gap (`DV-CDC-002`) — the same rule Outbound
Webhooks applies to replay past its window, for the same reason.

## One stream, not three

Product Analytics and Consent needs events; Alerting needs signals; a warehouse
needs tables. All three read this stream rather than each instrumenting the
model layer separately. Three pipelines over the same writes is three
opportunities for them to disagree about what happened, and the disagreement
always surfaces as a number somebody cannot reconcile.

## Deliberately absent

- **Reading another system's write-ahead log.** Capture is Dartvel's own model
  writes. Tailing a database's replication stream would make Dartvel's
  correctness depend on a storage engine's internals and version.
- **Transformation.** Rows land as they were written. A warehouse has a
  transformation layer and it is better than one invented here.
- **Exactly-once delivery.** Stated above; a promise no adapter can keep is
  worse than a documented at-least-once.
- **ClickHouse or BigQuery as operational databases.** They are destinations.
  Serving application queries from a column store is a different decision,
  taken in Database, and it is a no.

## Diagnostics

| Code | Reason | Level |
|---|---|---|
| `DV-CDC-001` | a destination refused a batch; delivery is retrying | `warning` |
| `DV-CDC-002` | a consumer is behind the retention window and must backfill | `error` |
| `DV-CDC-003` | capture lag exceeded the declared threshold | `warning` |
| `DV-CDC-004` | the destination cannot deduplicate; delivery is at-least-once | `info` |
| `DV-CDC-005` | a destination's schema could not be evolved to match the source | `error` |
| `DV-CDC-006` | `dartvel.capture` declares something that cannot be honoured | `error` |
| `DV-CDC-007` | a destination's connection is written into the pubspec rather than named by its secret | `error` |
| `DV-CDC-008` | a destination takes a data model that is not captured | `error` |
| `DV-CDC-009` | a destination's connection secret is not set; its changes wait in the log | `warning` |

---

# Secrets and Environments

Stability: `Draft` · Status: `Partial`

A secret compiled into a client bundle ships to every visitor. Because Dartvel
compiles both ends from one project, it can make that a build error rather than
a code-review habit — no stack assembled from separate frontend and backend
repositories can.

Secrets are **backend-scoped by default**. Reaching one from client-reachable
code is a typed build error, `DV-SECRETS-001`. Genuinely public values — a
publishable Stripe key, a map tile token — opt in explicitly, and the opt-in is
visible in the declaration rather than inferred from a call site.

## Declaration

Secrets are declared under `dartvel:` in `pubspec.yaml`. **Names and scopes
only; never values.**

```yaml
dartvel:
  secrets:
    PAYSTACK_SECRET:
      scope: backend            # default; may be omitted
      required: [production, staging]
    PUBLIC_STRIPE_KEY:
      scope: client             # ships to the bundle, deliberately
      required: [production]
    OPENAI_API_KEY:
      scope: backend
      required: []              # optional everywhere
```

The declaration is what makes the rest possible: an enumerable set is what
`dartvel deploy` validates, what rotation iterates, and what an inspector can
report. An undeclared name used through `DV.Secrets` is a build error naming
the pubspec key to add, because a typo in a secret name is otherwise a runtime
failure in production.

A `scope: client` secret must carry the `PUBLIC_` prefix. There is one client
opt-in, not two: the prefix is the marker in the environment and the generated
`env.g.dart`, and the declaration is where it is justified.

## Access

```dart
final key = DV.Secrets.get('PAYSTACK_SECRET');     // throws if unresolved
final opt = DV.Secrets.maybeGet('OPENAI_API_KEY'); // null if unresolved
final url = DV.Secrets.getOr('CACHE_URL', 'memory://');
DV.Secrets.has('PAYSTACK_SECRET');
```

Resolution order is process environment, then `.env` for local development,
then values supplied by `DV.Secrets.configure(...)`. Vault and KMS adapters
plug in behind the same call, so application code never learns where a value
came from.

## What is guaranteed, and by which layer

Stated separately because the layers have different strengths, and a reader
deciding what to rely on needs to know which is which.

1. **Values never reach a client bundle.** Only `PUBLIC_`-prefixed variables are
   emitted into the generated `env.g.dart`, and a web build resolves the process
   environment to nothing at all — the browser implementation returns null by
   construction and `DV.Secrets.get` throws `DVSecretNotFoundException` naming
   the backend function to fetch the value through. This is a structural
   guarantee: it holds whether or not any analysis runs.
2. **`DV-SECRETS-001` reports a backend-scoped secret reached from client
   code.** A diagnostic over the declared set and the generated client's import
   graph. It is a strong signal, not a proof — a value routed through an
   indirection it cannot follow is a false negative, which is exactly why layer
   1 is structural and layer 2 is advisory on top of it.
3. **`dartvel deploy` refuses to ship when a declared secret required for the
   target environment does not resolve.** Checked against the declaration, so a
   secret forgotten in a new environment fails the deploy rather than the first
   request that needs it.

## Diagnostics

| Code | Reason | Level |
|---|---|---|
| `DV-SECRETS-001` | a backend-scoped secret is reached from client-reachable code | build `error` |
| `DV-SECRETS-002` | a secret name is used that no declaration lists | build `error` |
| `DV-SECRETS-003` | a `PUBLIC_` variable in an env file that no declaration justifies | build `error` |

## Redaction

Secret values are excluded from logs, traces, diagnostics and error messages by
construction — the same exclusion set as `@DVModel.sensitiveField()`, which
remains the single normative list. An exception raised while resolving a secret
names the key, never the value.

## The application key

The secrets above are backend-scoped. A client also needs a key — for the
shared window store, and for anything else Dartvel encrypts at rest on a
device — and it is a different key with a different threat model. Conflating
the two is how a device key ends up on a server, or a server key in a bundle.

```bash
dartvel key generate     # writes to the platform key store, never the repo
dartvel key rotate
dartvel key status
```

The application key is **never in the bundle and never in `pubspec.yaml`**.
That is this section's own rule rather than caution: only `PUBLIC_`-prefixed
values reach the generated `env.g.dart`, and a key shipped to every visitor
encrypts nothing. A server-side framework can keep such a key in an
environment file because it lives on a machine the operator controls; an
application's store lives on the user's device, so the key must come from
somewhere the user's own OS protects.

| Target | Key custody |
|---|---|
| Windows | DPAPI-protected, per user |
| macOS / iPadOS | Keychain, app-scoped |
| Linux | Secret Service (libsecret), keyring-backed |
| Android | Android Keystore, hardware-backed where available |
| Web | non-extractable WebCrypto `CryptoKey` in IndexedDB |

Generated at first run, per install and per user, so it is not a shared secret
and there is nothing to leak into version control. The web row is the
strongest in one specific way: a non-extractable `CryptoKey` cannot be read
back even by the application's own JavaScript, so it survives an XSS that
would trivially lift a string from `localStorage`.

Rotation re-encrypts in place through the same hook shape as below. Backend
encryption of model fields at rest uses the server-held key from `DV.Secrets`
in the ordinary way; these two never meet.

## Rotation

```dart
DV.Secrets.onRotate('PAYSTACK_SECRET', (String value) async {
  await paymentGateway.reconfigure(value);
});
```

Rotation hooks fire when a resolver reports a new value, so a long-lived client
holding a connection can rebuild it without a restart. A secret with no hook is
simply re-read on next access.

## Testing

`DV.Test.withSecrets({...})` supplies values for the duration of a test and
restores the previous state after, so a suite never depends on the developer's
environment and a forgotten override cannot leak into the next test.

---

# Deployment

Stability: `Draft` · Status: `Partial`

The server binary's generated `main` hands its arguments to `DV.run`; its `ready` state is the readiness the deploy gate reads (*Application Entry*).

## Monolith

Single native backend binary, for the operating system and CPU it is built
on: linux-x64, linux-arm64, macos-arm64, macos-x64, windows-x64 and
windows-arm64, where the file is `build/server.exe`. `dartvel_shelf` ships its
native server library for each of the six, and the binary carries the one for
its host. There is no cross-building. The payload goes where each executable
format leaves room for it: on Linux between the Dart runtime and its snapshot,
whose trailer the runtime reads from the end of the file; on Windows and macOS,
where the snapshot is a PE section or a Mach-O segment, after the image. The
macOS binary keeps the ad-hoc signature `dart compile exe` gave it, which
`codesign --verify` rejects under strict validation and the kernel runs. It is
neither Developer ID signed nor notarized, and a copy downloaded through a
browser is untested.

```bash
dartvel build web-server        # writes build/server
./server                        # copied alone to any machine of that OS and arch
```

`dartvel build web-server` produces the web server, and the web server is one
executable file that is the whole deployment. There is no build/web folder to
upload beside it:

- **It carries the web app.** The shell, the compiled app and its assets are
  inside the binary, with the native server library. On start they are
  written once per build into its data directory and served from there.
  Debug symbols are not carried.
- **It carries Studio.** Studio, compiled with the build, sits in a payload section
  of its own, apart from the web files served to anybody. On start it is
  written to `dartvel_data/.admin` and served at the admin mount (`/__studio`
  by default). A development build carries it with no configuration; a
  release or profile build carries it only with `dartvel.admin.enabled: true`
  and opens it only to an account allowed `Studio.access`, such as one granted
  with `dartvel admin grant <user-id> --database dartvel_data/data.db`. Anyone
  else, a signed-in customer included, gets the answer a missing route gets.
  Admin, Devtools, and Scaffolding has the rules.
- **Pages are rendered on request.** The build writes no page per route.
- **SQLite by default.** The data directory is `dartvel_data` beside the
  binary (`DARTVEL_DATA_DIR` moves it). With no `DATABASE_URL`, the database
  is `dartvel_data/data.db`, created on the first run with every model's
  table, and a later run adds the columns a model gained. A second run
  reuses the file and keeps its data. With `DATABASE_URL` naming PostgreSQL
  or MySQL, that is used instead, and it is migrated with `dartvel db
  migrate`, where a blocking change is gated.
- **Nothing configured still has a database.** `DV.Database` is the shared
  database when the application configured none.

`dartvel deploy --target server` builds it, `dartvel infra` units start it as
`/opt/<app>/server` with `DARTVEL_DATA_DIR=/var/lib/<app>`, and the same file
runs as a worker or the cron process under `DARTVEL_ROLE`. The provisioner
does not copy the binary onto the host yet, so those units are enabled and
wait until something puts `/opt/<app>/server` there.

`dartvel build web` is unrelated: the static build for a host that serves
files, such as Apache or LiteSpeed.

## Function mode
Each backend function can be deployed independently.

Targets:
- AWS Lambda
- Cloud Run
- Containers
- Edge runtimes
- Fly.io
- Railway
- Bare metal

---

# Server Provisioning

Stability: `Draft` · Status: `Partial`

Deployment lists bare metal and containers as targets. "Bare metal" is a lie
until somebody has terminated TLS, renewed a certificate, put a reverse proxy
in front of the backend, run the queue workers and the cron as services that
survive a reboot, and arranged for the database to be backed up.

The Sony eLinux images already do exactly this for *devices* — a system image
with services configured and a watchdog. The backend has no equivalent, which
means the deployment target this specification recommends for anyone who
cannot use a managed host is the one with the most undocumented manual work
behind it.

```bash
dartvel infra provision production
dartvel infra check production          # drift, not just reachability
```

## What a provisioned host has

```yaml
dartvel:
  infra:
    production:
      adapter: ssh                 # ssh | container | onprem
      hosts: [app-1.example.com]
      tls:
        domains: [api.example.com]
        acme: { email: ops@example.com }     # renewal is a timer, not a reminder
      proxy: { adapter: caddy }
      services:
        backend:  { instances: 2 }
        workers:  { queues: [default, mail], instances: 2 }
        cron:     { enabled: true }
      database:
        adapter: postgres
        backup: { verifiedRestoreWithin: 30d }   # DV-INFRA-004's window
      logs: { ship: monitoring }
```

Certificates renew on a timer the provisioner installs, because a certificate
that renews when somebody remembers is a certificate that expires on a
Saturday. The firewall baseline closes everything the manifest did not open.
Services are supervised units, so the queue workers come back after a reboot —
which is the failure this catches most often, and the one that looks like "jobs
stopped running" three days later.

The provisioner installs no backup of its own. There is one backup engine and
one scheduler, the application's (Backups and Restore): the backend takes,
verifies and prunes backups in the process that ticks its schedules, into
`/var/lib/<app>/backups`, and records each verified restore there, which the
check below reads. `database.backup` keeps only the restore window; a
`schedule` and `retain` written there are deprecated and read as
`dartvel.backup` when that is not set.
A backup nobody has restored is a hope, so `dartvel infra check` reports the
age of the last *verified* restore, not the last backup written.

## Drift is the point

`dartvel infra check` compares the host against the manifest and reports what
has changed underneath it — a package upgraded, a service edited by hand, a
firewall rule added during an incident and never removed, a certificate about
to expire. Reported as typed findings like everything else, so an infrastructure
problem arrives in the same channel as a code one rather than as folklore.

The same manifest is what Backend Release Management deploys onto, so a
provisioned host is a deploy target with health checks by construction rather
than a machine somebody has to describe in a runbook.

## Diagnostics

| Code | Reason | Level |
|---|---|---|
| `DV-INFRA-001` | host has drifted from the manifest | `warning` |
| `DV-INFRA-002` | certificate expires within the renewal window and renewal is failing | `error` |
| `DV-INFRA-003` | a declared service is not running | `error` |
| `DV-INFRA-004` | no verified restore within the configured window | `warning` |

## Deliberately absent

- **A configuration-management product.** This provisions what a Dartvel
  deployment needs and stops; a fleet of heterogeneous servers is Ansible's
  job, and pretending otherwise would make Dartvel a worse one of those.
- **Kubernetes as the default.** A container adapter exists; a cluster is an
  escape hatch for teams who already have one, not the recommended path for an
  application that fits on a host.
- **Provisioning the database *service*.** Managed Postgres is the right answer
  for almost everyone; the adapter configures access and backups, and does not
  install a database server for people who did not ask for one.

---

# Backups and Restore

Stability: `Draft` · Status: `Partial`

An application's data is its database and the files `DV.FileStorage` keeps.
A backup holds both, and a backup is only worth something if it can be put
back, so every part of this is about restoring.

```yaml
dartvel:
  backup:
    schedule: "0 3 * * *"   # when the server takes one (cron, server time)
    keep: 14                # the newest are kept, never fewer than one
    max_age_days: 60        # and none older, except the newest
    files: uploads          # the files folder, for the command line
    directory: backups      # inside the data folder unless absolute
```

- **One backup is one folder**: `manifest.json`, the database copy, and every
  file under `files/`. The manifest records each one's size and SHA-256. A
  backup is written under another name and renamed when it is whole, so a
  backup that died half way is never listed.
- **The database is copied by its own tools.** SQLite through `VACUUM INTO`,
  one consistent snapshot while the server keeps writing, write-ahead log
  included; PostgreSQL through `pg_dump` in custom format; MySQL and MariaDB
  through `mysqldump --single-transaction`. A password is passed in the
  environment, never in the arguments.
- **Verify restores.** `dartvel backup verify` checks every byte against the
  manifest and restores the database into a throwaway copy (a temporary
  SQLite file with `PRAGMA integrity_check`, or a temporary database). Only
  that is recorded as a verified restore, in `last-verified-restore` in the
  backups folder, which `dartvel infra check` reads for `DV-INFRA-004`.
- **Restore never overwrites in place.** The copy is restored beside the live
  data first -- `data.db.restoring`, `<database>_dvrestoring`, a
  `files.restoring` folder -- and checked there; only then is it switched in,
  and what was live is kept as `before-restore` (`<database>_dvbefore`). The
  old write-ahead log goes aside with the old SQLite file. A backup that does
  not match its manifest is refused.
- **A running server restores at its next start.** It cannot swap a database
  it has open, so Studio stages the restore and the generated backend switches
  it in before it opens the database. Files in a bucket are written back
  object by object when the restore is staged. Under a supervisor (systemd)
  Studio restarts the server to finish.
- **The schedule runs where the schedules run**, claimed through the same lease
  so two processes take one backup, and every scheduled backup is verified and
  followed by pruning.
- **Studio's Backups screen** (`<mount>/backups`, one URL per backup) lists the
  backups, takes one now, checks one, puts one back after a confirmation, and
  changes the schedule and how many are kept; the change is stored in the
  application's database over what `pubspec.yaml` says.
- **Commands:** `dartvel backup create | list | verify | restore | prune`, with
  `dartvel db backup` and `dartvel db restore` as the same commands under the
  database's name.

Not yet: copying a backup off the host (to a bucket) is the operator's, by
pointing `directory` at another disk; a backup is not encrypted at rest beyond
the folder's permissions.

---

# Backend Release Management

Stability: `Draft` · Status: `Partial`

The health gate waits for `DV.run`'s `ready`, and draining uses `dartvel.run.shutdownGrace` (*Application Entry*).

Deployment says where a backend runs. This says how a new one replaces the one
already running, and how it goes back.

OTA Updates gives clients channels, staged rollout and rollback, and designs
health gates and a provenance record for them. The backend serving those
clients has none of that, and it is the half that cannot be rolled back by
asking a device to fetch an older bundle. Schema Evolution's expand and
contract steps also have to be sequenced against a deploy that can move
backwards: a contract that runs while the previous release is still serving
takes the column that release reads.

## Strategies, and what an adapter can actually do

```yaml
dartvel:
  deploy:
    strategy: canary          # recreate | blue-green | canary
    canary:
      steps: [5, 25, 50, 100]
      hold: 10m
```

Whether a strategy is available is the **adapter's** answer, not the
planner's — the same rule Schema Evolution uses for migration classification,
and for the same reason: a closed list in the planner cannot be taught by a new
adapter, and platforms differ in what they can weight.

| Adapter | Canary | How |
|---|---|---|
| Cloud Run | yes | revision traffic weights |
| AWS Lambda | yes | alias weights per version |
| Fly.io | yes | per-machine rollout |
| Kubernetes-style containers | yes | replica-set weighting through the configured ingress |
| Bare metal, single container, edge runtimes with no weighting | no | blue-green with a health gate |

**Where a platform cannot weight traffic, Dartvel does not simulate it.**
Splitting by DNS or by starting a second fleet and hoping looks like a canary
and is not one: DNS caches for as long as a resolver feels like, so neither the
split nor the rollback is a measurement anybody can trust. Such an adapter
degrades to blue-green, says so in the plan, and keeps the health gate
(`DV-RELEASE-002`).

## Health is the request lifecycle, not a ping

A canary is promoted or rolled back on what the Backend Function Request
Lifecycle already reports. Its stages are numbered, so a failure has a place
rather than a rate: authorization refusals at stage 12 rising against the
previous release is a different fault from transactions failing at stage 17,
and a `/healthz` that answers 200 while both happen is the reason a ping is not
a health check.

```yaml
dartvel:
  deploy:
    gate:
      errorRate: 1%           # against the release being replaced, not absolute
      stages:
        commit: 0.1%          # stage 17 failures
        authorization: 2%     # stage 12 refusals
      latencyP95: +20%
```

Thresholds are relative to the release being replaced, because absolute numbers
encode one deployment's traffic and are wrong on the next. A gate with no
previous release to compare against — a first deploy — holds the rollout and
says so rather than passing vacuously.

## Rollback, and what a release is

```bash
dartvel deploy --plan          # the sequence, before anything runs
dartvel deploy rollback        # to the previous release, by provenance record
dartvel deploy rollback --to 2026-09-11T14:02Z
```

The planner and the rollback decisions behind these are built as library
code. The commands are designed: `dartvel deploy` has no `--plan` flag and no
`rollback` subcommand yet.

A release carries the provenance record OTA Updates designs for patches:
what was built, from which commit, with which generated protocol version,
which migration plan ran, and who released it.

**The release is the unit of rollback, including in function mode.** Rolling
back one function and leaving its neighbours is a state nobody described: the
functions in a release share generated serialization, one protocol version and
one schema expectation, so a mixed fleet answers the same client two ways. Per
function rollback is refused, naming the release to roll back instead
(`DV-RELEASE-004`). Function mode still deploys functions independently — that
is what it is for — but a rollback restores the set that was released together.

## The deploy is the migration's choreography

Schema Evolution's plan is not a separate ceremony run by hand; its steps are
the deploy's steps:

```text
1. expand        — add alongside, dual-write; the old shape still reads
2. deploy        — the new release rolls out under the strategy above
3. backfill      — resumable, rate-limited, verified per chunk
4. read switch   — after verification reports no discrepancy
5. contract      — once no windowed release reads the old shape
```

Step 5 is gated by Protocol Versioning and Client Compatibility, not by a
timer: contract is refused while a client inside the window still reads what it
would drop (`DV-RELEASE-005`). A deploy that would run a blocking migration
against production is refused without an explicit, logged override — the same
discipline `dartvel compatibility-check` applies to clients.

## Read replicas and the connection pool

A release that doubles the running instances doubles the connections to the
database, and Postgres counts those. Pool size is declared per deployment
target rather than per process, so the number a release opens is a property of
the release plan and not an emergent one:

```yaml
dartvel:
  database:
    pool: { min: 2, max: 10 }
    replicas: [ "postgres://replica-1/app" ]
```

A replica is read-only by declaration and the generated query layer routes to
one, with the rule that makes replicas safe rather than subtly wrong: **a read
inside a transaction, or in the same request as a write to the same model,
goes to the primary.** Replication lag is measured in milliseconds and user
expectations are not — a form that saves and then reads its own record back
off a replica shows the old value, and that bug is unreproducible on a
developer's single-node database.

## The pipeline is generated too

```bash
dartvel ci init            # GitHub Actions, GitLab CI, or the configured provider
```

What it writes is what this specification already requires of a release:
generation, analyze, the test suites, `dartvel generate --check`, the
compatibility gate against the live client histogram, the migration plan, and
the deploy with its strategy. Generated rather than copied from
documentation, because a pipeline pasted once drifts from the framework's
requirements the first time they change, and the gates that stop a bad release
are exactly the ones that get dropped from a hand-edited file.

`dartvel ci init` is designed. The CLI has no such command today, so a
project's pipeline is still written by hand.

## Diagnostics

| Code | Reason | Level |
|---|---|---|
| `DV-RELEASE-001` | health gate tripped; the rollout was rolled back | `error` |
| `DV-RELEASE-002` | the adapter cannot weight traffic; canary degraded to blue-green | `warning` |
| `DV-RELEASE-003` | no previous release to compare against; the gate held the rollout | `warning` |
| `DV-RELEASE-004` | per-function rollback requested; the release is the unit | `error` |
| `DV-RELEASE-005` | contract step refused while a windowed client still reads the old shape | `error` |
| `DV-RELEASE-006` | a release was deployed with no provenance record; rollback cannot name it | `warning` |

## Deliberately absent

- **A traffic manager of Dartvel's own.** Weighting belongs to the platform;
  where there is none, the plan says so.
- **Service mesh and multi-region orchestration.** Region pinning and a
  multi-region backplane are their own question, and pretending a deploy
  strategy answers it would be worse than the gap.
- **Rollback of data.** A migration's contract step is refused while it is
  unsafe; it is not undone afterwards by guessing. Restoring data is the
  database's own backup and recovery story.

---

# Branch deployments

Stability: `Draft` · Status: `Partial`

Deployment says where a backend runs and Backend Release Management says how a
new one replaces it. This says how a branch gets one of its own, for as long as
somebody is looking at it.

A branch deployment is a whole deployment: the backend, its database, its storage, and
the web build, at a URL nobody has to configure. It exists because the question
a reviewer actually has is "what does this do", and a diff does not answer it.

```bash
dartvel deploy --preview                 # from the current branch
dartvel deploy --preview --from-pr 412
dartvel deploy --preview --list
dartvel deploy --preview --open
dartvel deploy --preview --logs --follow
dartvel deploy --preview --destroy
```

`deploy --preview` creates or redeploys a branch. `--list`, `--open`,
`--destroy` and `--sweep` manage it. No hosting adapter ships yet.
`--logs [--follow]` reports that log retrieval is not supported yet.

## The database is fresh, and that is not a limitation

A branch deployment gets an empty database, migrated by the project's own migration plan
and filled by the project's own seeds. **It is never a copy of production.**

That is the decision this section exists to make, because the other answer is
tempting and irreversible. Production data in an environment with a generated
URL, a short life and none of production's controls is a leak that cannot be
walked back, and "it was only for a review" is not a thing anyone gets to say
afterwards. The seeds are also the better test: a branch deployment built from seeds
fails when the seeds have rotted, which is the moment to find out.

Where a provider offers database branching — Neon, PlanetScale, and the
adapters that follow them — the branch may be used, and it is used **for the
schema**. Branching one that holds `@DVModel.sensitiveField()` values is
refused unless a sanitization step is declared and runs first
(`DV-PREVIEW-003`). A refusal here is not conservatism: the field annotation
already says these values need a policy decision to reach a client, and a
branch deployment is a client with a guessable address.

```yaml
dartvel:
  preview:
    database: fresh           # fresh | branch
    sanitize: lib/dev/sanitize.dart   # required when database: branch
    ttl: 7d
    idle: 30m
    max: 10
    visibility: members       # members | link | public
```

## Secrets

A branch deployment is its own environment, named `preview`, and Secrets and
Environments' `required:` lists apply to it like any other. A secret required
in production and absent for branch deployments is a **plan-time refusal**
(`DV-PREVIEW-002`), not a runtime failure in front of the reviewer.

Production values are never resolved for a branch deployment. The reason is narrower
than "hygiene": a branch deployment holding a live payment key takes real money from
whoever clicks the button, and the first anyone knows is the settlement report.

## A branch deployment does not send anything to anybody

Notifications, queues and schedules are the part of a branch deployment that can reach
the outside world, so they default to the providers that cannot.

- Mail goes to a capture inbox, and every capture reports `DV-PREVIEW-006`.
  The inbox is process memory today. Reading it with the planned captured-mail view
  or in Studio is designed and not built.
- Push notifications are a no-op with the same report.
- Queues are the branch deployment's own; a branch deployment never consumes a production queue.
- Scheduled jobs do not run unless the branch deployment declares which ones should,
  because a branch deployment left open over a weekend should not send a week of digests
  to a seeded address list (`DV-PREVIEW-008`).

Each default is overridable per branch deployment, and overriding is a declaration in
the project rather than a flag somebody passes once.

## Who can see it

`visibility: members` is the default: the branch deployment is behind the deployment's
own organization membership, so opening it asks for a sign-in and a person who
is not a member does not get in. `link` gives an unguessable URL to anyone
holding it. `public` is a declaration, reported as `DV-PREVIEW-007`, for the
case where the branch deployment is the demo.

Every branch deployment is excluded from indexing whatever its visibility —
`X-Robots-Tag: noindex`, a matching `robots.txt`, and the canonical link the
SEO section writes pointing at production. A branch deployment outranking the product it
represents is a well-attested way to lose traffic, and it happens because
indexing is opt-out everywhere else.

## The client half

A branch deployment builds the web target and serves it against the branch deployment backend, so
the URL is the whole of what a reviewer needs.

For mobile there is no branch deployment install, and Dartvel does not pretend
otherwise: it does not push a build to a store or a device. What a branch deployment
gives a native application is a backend a debug build can be pointed at, and
the web build to look at meanwhile. Reviewing a native change on a device is
the OTA channel's job.

A branch deployment's generated protocol version is free to differ from production's. It
serves only its own clients, so Protocol Versioning's window is not in play,
and a branch deployment is where a protocol change should be found to be breaking.

## Lifetime and cost

A branch deployment is destroyed when its branch merges or its pull request closes, and
after `ttl:` otherwise. It suspends after `idle:` and wakes on the next
request — a branch deployment nobody has opened in an hour should not be holding a
machine.

`max:` caps how many exist at once. At the cap the oldest idle branch deployment is
suspended rather than destroyed, and `DV-PREVIEW-004` says which: destroying
somebody's environment to make room for another is a surprise, suspending it
is a slow first request.

Destroying takes the database and the storage bucket with it
(`DV-PREVIEW-009`). Nothing about a branch deployment is meant to outlive it.

## What the adapter decides

Whether branch deployments are available at all is the deployment adapter's answer, the
same way traffic weighting is in Backend Release Management. An adapter that
cannot create an isolated environment on demand — a bare-metal target, an edge
runtime with a single fixed deployment — reports `DV-PREVIEW-010` and
`dartvel deploy --preview` is unavailable, rather than producing something called a
branch deployment that shares production's database.

## CI

`dartvel deploy --preview --from-pr` is one step in a workflow, and the URL it
prints is what the workflow comments. The branch deployment's own diagnostics — a failed
migration, a missing branch deployment secret, a refused branch — are the step's exit
code, so a branch deployment that could not be built fails the check instead of leaving
a stale link from the last successful run.

## Diagnostics

| Code | Reason | Level |
|---|---|---|
| `DV-PREVIEW-001` | branch deployment created; it is destroyed when the branch merges or its TTL expires | `info` |
| `DV-PREVIEW-002` | a secret required for branch deployments has no value; the branch deployment was not deployed | `error` |
| `DV-PREVIEW-003` | database branching refused: the source holds sensitive fields and no sanitization is declared | `error` |
| `DV-PREVIEW-004` | the concurrent branch deployment cap was reached; the oldest idle branch deployment was suspended | `warning` |
| `DV-PREVIEW-005` | branch deployment suspended after the declared idle interval | `info` |
| `DV-PREVIEW-006` | an outbound notification was captured rather than sent, because this is a branch deployment | `info` |
| `DV-PREVIEW-007` | the branch deployment is declared publicly visible; it is excluded from indexing but not from visitors | `warning` |
| `DV-PREVIEW-008` | a scheduled job did not run: schedules are off in branch deployments unless declared | `info` |
| `DV-PREVIEW-009` | branch deployment destroyed; its database and storage went with it | `info` |
| `DV-PREVIEW-010` | the deployment adapter cannot host branch deployments | `warning` |

## Deliberately absent

- **Production data in a branch deployment.** Covered above, and it is the line the rest
  of this section is arranged around.
- **A branch deployment of a native build on a device.** Stores and signing are real
  constraints, and a command that claimed to install a branch on a phone would
  be doing something else.
- **Sharing production's database "just for reads".** A read of a real
  person's row is the leak; the write was never the only risk.
- **Branch deployments of a branch deployment.** A branch gets one environment. Stacking them is a
  cost story with no reviewer asking for it.

---

# Dev Client

Stability: `Draft` · Status: `Partial`

The dev menu is reached from the development-profile hooks `DV.run` calls in phase 3; a release build compiles the empty hooks, so nothing reachable from `DV.run` imports `dev_client.dart` (*Application Entry*).

`dartvel dev` reloads a running application on the developer's own machine. The
dev client is how the same loop reaches a phone, a simulator or another
desktop without a cable.

```bash
dartvel build android --profile development
dartvel build ios --profile development      # --simulator for the simulator
dartvel build macos --profile development
dartvel build linux --profile development
dartvel build windows --profile development
dartvel dev
```

There is no separate shell build. `--profile` takes `development`, `profile`
or `release` (the default), and a development build is the Flutter debug build
any Flutter developer already makes, with the engine and the native bindings
the project declares. `--profile development` adds one thing to it: a small
native tunnel that dials `dartvel dev`.

## Pairing

`dartvel dev` always serves pairing. There is no flag to turn it on. Each run
makes a fresh key and token, prints a `dartvel-dev://pair` link and the same
link as a QR code, and keeps serving paired devices even when there is no
local device to run the app on.

A device pairs by opening the link. On Android and iOS that is a scan: the
development build registers the `dartvel-dev` scheme. On macOS, Linux and
Windows the link is passed as a launch argument. The device dials out, and the
server must sign the device's nonce with the key from the link before anything
is sent. Pairing runs over TLS, and the tunnel trusts only a certificate whose
public key is the link's key, so a server holding another key fails the
handshake before the token is written.

`dartvel dev` then reaches the app's Dart VM service back through the tunnel
and attaches to it. Pairing hot restarts the device onto the current sources.
Every save after that hot reloads it, as it would a local `flutter run`.

The tunnel is native on each platform, so a hot restart, which kills every
Dart isolate, does not cut it:

| Platform | Tunnel | Link arrives by |
|---|---|---|
| Android | Java, in the debug source set | scanned QR code, which opens the link as a VIEW intent |
| iOS | Objective-C on Network.framework, Debug configuration only | scanned QR code or launch argument |
| macOS | Objective-C on Network.framework, Debug configuration only | launch argument |
| Linux | C++ on GIO, compiled for Debug builds only | launch argument |
| Windows | C++ on Winsock and Schannel, added to the Debug configuration only | launch argument |

None of them is compiled into a profile or release build.

The Dev client workflow proves the loop on every push: it builds the example's
development app, pairs it, checks that an edit made before pairing runs after
the pairing hot restart, and checks that an edit saved while paired runs by
hot reload in the same process. It does this on an Android emulator, an iOS
simulator, a Linux desktop under xvfb, macOS and Windows. Run 35172461709 on
2026-09-17 passed all five.

## The dev menu

The development build carries what a build under test needs and a release
build must never have: reload, the inspectors `dartvel inspect` answers (routes,
models, backend functions and jobs, read from the paired server behind the
token), the bindings registered on the device it is actually running on, and a
load log. Kiosk staff mode in the menu is designed and not built.

This is why it is a build profile rather than a runtime flag. A dev menu
compiled into a release build behind a runtime check is one condition away from
shipping, and the condition is usually an environment variable somebody set in
the wrong place. The menu lives in `package:dartvel_flutter/dev_client.dart`,
which nothing reachable from the application barrel imports, so a release
build cannot compile it in.

## Page bundles

Alongside the attach, `dartvel dev` serves the project's stored Studio page
documents as a bundle in the OTA page format. A bundle is signed with the run's
key, and a development build opens it only with the key from its pairing link.
It refuses an unsigned bundle, a replayed older one, and one from another
branch. Page documents are data, so this path carries Studio pages. The
project's compiled Dart reaches the device through the attach.

## What it cannot do

**A native change still needs a rebuilt development build.** Adding a binding,
a plugin, or a permission changes what is compiled in, and no reload can add it
afterwards. The build records the binding manifest it was built from, and a
bundle that needs something absent refuses to load with `DV-DEVCLIENT-002`
naming every missing entry. Loading and failing at the call site is how this
goes wrong in systems that do not check.

Expo's development builds carry the same caveat.

Not built yet:

- connecting a development build to a preview environment instead of a
  `dartvel dev` server;
- development builds for embedded and television targets;
- pairing a physical iPhone from the home screen. iOS does not start a debug
  build without a debugger attached, so on a device the build pairs when
  launched from Xcode or `flutter run`. CI pairs the simulator by launch
  argument, because nothing on a runner can answer the "Open in app" prompt a
  scanned link raises.

## Dartvel Preview

A development build runs one project, your own. Dartvel Preview is one app
that runs any project a `dartvel dev` on the same network serves, so a project
reaches a device without being built for it first: Expo Go's job, for every
platform Dartvel builds for. It lives in `apps/dartvel_preview` and is itself
a Dartvel application.

`dartvel dev` prints a Dartvel Preview code beside its others:

```text
dartvel-preview://open?name=shop&pair=dartvel-dev%3A%2F%2Fpair...&web=http%3A%2F%2F192.168.1.20%3A5000
```

It carries up to two ways in, and Preview uses the one its build can:

| Preview build | How a project runs in it |
|---|---|
| A development build on Android, macOS, Linux or Windows | Preview hands the `pair` link to its tunnel. `dartvel dev` attaches, and the pairing hot restart replaces Preview's own program with the project's development entrypoint, compiled from the project's sources and assets. Every save after that is a hot reload |
| A web build, in a browser | Preview shows the `web` address, the project's web build on the network, in a frame |
| A profile or release build | Preview shows the `web` address, for a browser on the device |

Preview reads a link before it acts on it. A web address that is not http or
https is refused, because it is loaded into the app. The pairing is parsed as
the tunnel parses it, so a link the tunnel would refuse is refused where the
reader can see why. A pasted `dartvel-dev://pair` link or web address is a
link too. On a desktop the tunnel reads the pairing from the command line, so
Preview starts itself again with the pairing and exits; on Android it calls the
build's own `DartvelDevClient.pair`.

What a project needs natively has to be in Preview. Preview is built with
`dartvel_flutter` and the plugins its pubspec declares; a project that calls a
plugin Preview was not built with fails at the call, as it would in Expo Go
without a development build. Checking the project's plugins against the
paired device's binding manifest before attaching, with `DV-DEVCLIENT-002`, is
designed and not built.

Not built yet: Preview on an iPhone (iOS runs a debug build only under a
debugger, and a store build cannot run downloaded code, so the plan is page
bundles and the web build there); Preview on TV and embedded targets; a
Preview in any store; and a way back from a project to Preview's own screen
other than starting Preview again.

## Distribution

Development builds are distributed as internal builds through the tracks App
Store Deployment already defines: Play internal testing, TestFlight, Firebase
App Distribution, or a direct install on desktop. `dartvel deploy --store` finds the
development marker in the compiled snapshot inside the artifact and refuses it
for Play alpha, beta and production and for the App Store with
`DV-DEVCLIENT-003`.

## Diagnostics

| Code | Reason | Level |
|---|---|---|
| `DV-DEVCLIENT-001` | the development build could not reach the named dev server, or the server refused its token | `warning` |
| `DV-DEVCLIENT-002` | a bundle needs a native binding this build was not built with | `error` |
| `DV-DEVCLIENT-003` | a development build submitted to a public track | gate `error` |

## Deliberately absent

- **A hosted playground.** A browser-based Dartvel sandbox is a service with
  running costs and a commercial decision behind it, which puts it outside
  this specification.
- **Loading unsigned bundles.** The build verifies signatures, and a
  development build that skipped the check would be the one people then use
  to demonstrate the product.
- **A release-mode dev menu.** Separate build profile, no runtime flag.
- **Downloaded code in a store build.** Dartvel Preview runs a project's code
  only as a development build, which `DV-DEVCLIENT-003` keeps off public
  store tracks. A store build of Preview opens web builds and page bundles,
  which are data.

---

# CLI

Stability: `Contract` · Status: `Partial`

`dartvel build mcu` builds the microcontroller target (Rust firmware, *Application Entry* › *Microcontrollers*). `dartvel migrate-code` rewrites `runApp(createDartvelApp())` and the old `DV.run(Widget)` into `DV.run()` plus an `@DVAppRoot` (printed, then applied).

Dartvel should feel like a single fast toolkit, not a bag of unrelated tools.
Bun is a useful benchmark here: runtime, package/task runner, shell, test
runner, and bundler are discoverable through one executable.

The command blocks below list what `dartvel` answers today. Commands that
another section designs and the CLI does not have yet are gathered at the end
of this section under Designed commands, so a reader can tell the two apart.

Project

```bash
dartvel create my_app   # alias: new
dartvel init            # add Dartvel to an existing Flutter project
dartvel doctor
dartvel doctor --target tizen
dartvel upgrade --plan
dartvel version
```

Development

```bash
dartvel dev          # aliases: run, start
```

`dartvel dev` is the whole loop. It watches the configured sources and does
only what a change needs:

| Changed | What happens |
| --- | --- |
| A page or widget | Regenerate, then Flutter's own hot reload |
| A backend function | Regenerate, restart the backend, reload the app — the generated client changed with it |
| Rust | Rebuild the native runtime and restart the backend; no Dart changed, so the app is left alone |
| An env file | Regenerate, restart the backend, reload the app |

Hot reload and hot restart are Flutter's: `r` and `R` reach the running
`flutter run`. Nothing is rebuilt to show a changed widget.

Unchanged content costs nothing. Each watched path is digested, so a
touched-but-identical file does no work — editors save on focus loss and build
tools stamp mtimes, and acting on the event rather than the content would
restart a backend for a stray save.

There is no separate `dartvel watch` or `dartvel hotreload`. The second name in
particular was wrong: it never asked Flutter to reload anything, so the command
that sounded like it handled reloading was the one that did not.

Database

```bash
dartvel db migrate
dartvel db migrate --plan                        # classification per change
dartvel db migrate --dry-run --against snapshot  # rehearse on production shape
dartvel db push
dartvel db pull
dartvel db seed
```

Generate

```bash
dartvel generate page
dartvel generate model
dartvel generate backend-function
dartvel generate form
```

Build

```bash
dartvel build
```

Serve the production build locally (no hot reload or device pairing):

```bash
dartvel build web-server                 # or dartvel build web for static output
dartvel dev --release --host 127.0.0.1 --port 8080
```

This serves the existing minified release output in `build/web`; it does not
rebuild it. Static output keeps its prerendered pages, while web-server output
renders each route on request through the same renderer as the deployed binary.
Build flags and device selection belong to the build or ordinary `dev` command.

Deploy and release

```bash
dartvel build web-server                 # one binary: web app, Studio, SQLite beside it
dartvel deploy --target server --environment production
dartvel deploy --functions --function-target lambda
dartvel infra plan production      # also: provision, check
dartvel compatibility-check --against production --histogram sessions.json
dartvel updates release --patch-source https://app.example.com
dartvel updates patch --patch-source https://app.example.com --channel beta
dartvel updates rollback --patch-source https://app.example.com
dartvel deploy --store play --dry-run
dartvel deploy --preview --from-pr 412
dartvel deploy --preview --list
dartvel deploy --preview --open
dartvel deploy --preview --destroy
dartvel deploy --preview --sweep
dartvel privacy check
dartvel privacy export --subject user:1042 --out user-1042.zip
dartvel privacy erase --subject user:1042 --reason "DSAR 2026-114"
dartvel privacy retention --plan
```

Cloud options sit on the same commands (`dartvel build <target> --cloud`,
`dartvel deploy --store <store> --cloud`) with credentials kept by `dartvel key cloud`.
Dartvel Cloud describes them.

Keys and Studio access

```bash
dartvel key generate
dartvel key rotate
dartvel key status
dartvel key cloud <name> <file>
dartvel admin grant <account>
dartvel admin revoke <account>
dartvel admin list
```

Queues, cache, modules and translations

```bash
dartvel queue work
dartvel queue failed
dartvel queue retry <id>
dartvel queue flush
dartvel cache clear
dartvel cache revalidate <tag>
dartvel cache inspect
dartvel cache purge
dartvel modules list
dartvel modules manifest
dartvel modules publish
dartvel modules pin
dartvel i18n extract
dartvel i18n check
```

Flags

```bash
dartvel flags list
dartvel flags prune
```

Observability

```bash
dartvel logs
dartvel traces
dartvel metrics
dartvel devtools
dartvel inspect
dartvel explain
```

AI

```bash
dartvel ai context
dartvel ai doctor
dartvel ai generate
```

## Shell and Task Runner

Dartvel should provide a cross-platform shell/task surface inspired by Bun's
`Bun.$`, but typed for Dart and safe by default.

```dart
final result = await DV.$('git status --short');
final files = await DV.$('ls **/*.dart').text();
final safe = await const DVShell().runCommand(
  DVShellCommand('git')
      .arg('status')
      .arg('--short')
      .env('CI', 'true'),
);
```

```bash
dartvel task clean
dartvel task build:web
dartvel sh "flutter doctor"
dartvel sh "dart list.dart *.dart | dart filter.dart > report.txt 2> errors.txt"
```

Tasks can live in `pubspec.yaml`, `.dartvel.sh`, or `.dartvel.dart`.

```yaml
dartvel:
  tasks:
    build:web: flutter build web
```

```bash
# .dartvel.sh
task clean: flutter clean
build:web: flutter build web
```

```dart
// .dartvel.dart
// task check: dart test
void main(List<String> args) {}
```

Requirements:
- cross-platform on Windows, Linux, and macOS
- safe argument escaping by default
- typed stdout/stderr/exit-code result
- glob support
- environment variable helpers
- pipes and redirection
- script files such as `.dartvel.sh` or `.dartvel.dart`
- no shell injection when interpolating values
- works in CI and generated release scripts

An application's own commands are declared the same way, and are typed rather
than shelled out to:

```dart
@DVCommand(description: 'Backfill search vectors for one tenant')
Future<void> _reindex(String tenant, {bool dryRun = false}) async { ... }
```

`dartvel reindex acme --dry-run` then exists, with parsing, `--help` and
argument types generated from the signature. This is where the one-off scripts
in `tool/` go: a script there has no help, no typed arguments, no access to
models or policies without bootstrapping them by hand, and nothing stops two
of them drifting apart. A command runs inside the application's own runtime,
so `DV.Database`, policies and jobs are simply available.

`@DVCommand` is partly built. The annotation exists, and `dartvel routes`
writes `lib/dartvel_client/commands.g.dart` (a `dartvelCommands` table and
`dartvelRunCommand(args)`) for every project that declares one; a pure-Dart
project gets its commands and nothing else, plus `lib/dartvel_client/main.g.dart`
when it has a `lib/main.dart`, so `void main() => DV.run();` (core's `DV`)
runs the command the arguments name after the `@DVBoot` steps for
`DVEntry.command(name)`. Parameters are `String`, `int`, `double`, named `bool`
flags, named `List<String>` options and a trailing positional `List<String>`;
`@DVCommand.option(help:, allowed:, allowedFrom:, negatable:, hidden:)`
describes an option (`fromHost: true` marks a value the hosting program
supplies, of any type, which is never an option), `@DVCommand(name: 'flags list')` is a subcommand,
`@DVCommand.group(...)` on a library describes its group, and `invocation:`
states a usage line. A command whose file reaches Flutter through any import
is refused. Every CLI command but `build`, `deploy`, `preview` and `metrics`
is declared this way, with the help, options and aliases of every command
pinned against main before the move (`aliases:`, `hidden:`, and on options
`abbr:`, `aliases:`, `valueHelp:`, `allowedHelp:`, `splitCommas:` and
`name:`; a `DVCommandLine? line` parameter says which options were given). Plain `dartvel` on an interactive terminal opens `dartvel-tui` when it is
installed (`dartvel --tui` asks for it), and the TUI app is
`apps/dartvel_tui`. Not yet built: `dartvel <name>` running an application's
commands inside its runtime, the CLI's remaining commands, and a published
`dartvel-tui` binary (`docs/design/cli-in-dartvel.md`).

## Build and Bundle Tooling

Dartvel should own the full build orchestration:
- route/client generation
- backend generation
- Flutter build
- Rust runtime build
- native binding generation
- web assets and PWA generation
- single-command production bundles where target platforms allow it
- build graph caching
- affected-file incremental rebuilds

`dartvel build` and `dartvel dev` run `dartvel routes` first. Users do not
need to remember a separate generation command for normal workflows.

## Web build cache

`dartvel build web` and `web-server` reuse raw Flutter web output when source,
assets, local dependency contents, flags and SDK revisions have not changed.
Each route's semantics tree and image capture is cached against the web output,
route and capture implementation version. Captures are kept together per web
build rather than pruning sibling routes. Cached output is checked against a
size/hash manifest before reuse; incomplete or corrupt entries are rebuilt.
Post-processing always runs on the raw restored output. The Flutter step starts
from an empty `build/web` (Flutter does not clear it), so an entry holds only
Flutter's files and never what an earlier build's later steps left behind. A
capture's key ignores the one value Flutter changes on every compile of
unchanged code, `serviceWorkerVersion` in `flutter_bootstrap.js`, which only
names Flutter's deprecated worker; so an edit that leaves the compiled app the
same (a backend function) recompiles Flutter but reuses every capture.

The web-server backend compile is cached under its own inputs (generated
`.dart_tool` sources, `lib/`, path dependencies, lock, package config,
defines, unit split, Dart SDK), never the web output, and starts beside
Flutter's compile. There is no second dart2wasm compile: the wasm app is
split by Flutter's own deferred loading.

`dartvel build android --arch <arm|arm64|x64>` builds that ABI alone
(`--target-platform android-<arch>`); without `--arch` every ABI is built as
before. The generated Android project's `gradle.properties` gets
`org.gradle.caching=true` and `org.gradle.parallel=true` unless it already
names them.

Image variants are made on an isolate pool and kept by
source content. Asset encodings are kept by content in
`~/.dartvel/cache/asset_encodings`, shared across projects, and Flutter's
engine files are encoded there during Flutter's compile; the native encoder is
an ordinary (non-leaf) FFI call so encoding isolates run in parallel. A
web-server build also encodes its own web output into that cache ahead of the
pack (`dvPreEncodeWebOutput`, `dvPreEncodeWorkers` isolates): once Flutter's
output is final, beside the semantics read, and again after the routes
manifest; the pack encodes only what is not there, so a file rewritten later
is encoded again and never stale. Every file a browser downloads is encoded
at the codec's highest level; the routes manifest (`dartvel_routes.json`),
which only the binary reads, at brotli 9 (`dvAssetEncodingLevel`), and the
cache keeps a lower level under its own name.

Each route's SSR-first document and the data-page theme are kept in
`documents/` under the app's shared build cache (`DVDocumentCache`), keyed by a
SHA-256 of every input: the route's semantics tree and layout capture (a
missing file recorded as missing), `ssrFirst`, the fonts, `pubspec.yaml` (which
hosts are the site's own) and `dvToolIdentity()`, which names the running
CLI's code: under `dart run`, the transitive dependencies of dartvel_cli in
the project's `package_graph.json`, each path package by the content of its
`lib/` and pubspec and each hosted or git package by its pinned root, with
the Dart SDK version (not the snapshot, which `dart run` rewrites in other
bytes on the run after a change); an installed executable by its bytes; a
CLI run from its Dart sources without a package config has no identity and
keeps nothing. Entries unread for 14 days are
pruned.

The semantics read runs over a pool of browser windows (three quarters of the
cores, at most eight, `--capture-jobs`), one window per page because Flutter
draws only in a visible page's animation frames. Each window boots the app once
and moves it between routes through `globalThis.__dartvelCapture`
(`go(path)`, `location()`), installed by `DVNavigation.attach` only when
`navigator.webdriver` is true; `go` clears the image cache and the recorded
image slots first, so each route's image list matches a fresh load. A route
whose location after `go` is not the route (a redirect) and an app without
the hook use fresh loads;
`--no-capture-in-app` forces them. Results are identical to the serial fresh
read and are written per route, so their order does not depend on which
window finishes first. The pool is also no larger than fits in the memory the
build may use (`dvAvailableMemoryMb`: `MemAvailable`, or the cgroup's
`memory.max` less `memory.current` net of its page cache, whichever is
smaller), at 700 MB a window beside a 1.5 GB reserve, and never below one.

`dartvel build` times every phase (`DVBuildTimings`) and prints the table at
the end, also as `build/dartvel_build_timings.json`; Flutter's own targets
(dart2js, dart2wasm) are read from its verbose log's relative stamps. A wasm
release build passes Flutter `--optimization-level=0 --dart2js-optimization=O4`:
Flutter's one-module dart2wasm, which the deferred-loading compile replaces, is
built without binaryen, the deferred rerun substitutes `-O2` (so its command
equals the one an optimised Flutter build led to), and dart2js keeps `-O4`;
if the split fails, an optimised one-module compile replaces the `-O0`
module. A JS-only build passes `--no-wasm-dry-run`. The routes manifest lays
each route's SSR-first document out in isolates (`dvRouteSemanticHtmlInParallel`)
while the data-page theme is worked out a page per isolate
(`dvSsrFirstThemePage`, merged in page order by `dvSsrFirstThemeFromPages`);
both are byte-identical to the one-core pass. Web fonts are kept in
`~/.dartvel/cache/web_fonts/<version>` keyed by font content, kept characters
and the font-subset binary's hash, trimmed to 128 MB least recently used.
A route capture is keyed by every web-output file but the app's code files
(`dvCaptureStaticHash`; Flutter's bootstrap is read with its hashes of the
app's code files left out, and what the build writes after the read, the
routes manifest, the service worker's file list and the link-preview cards,
is left out too: `dvWrittenAfterTheRead`), the route, the link-preview cards'
inputs without the app's code (`captureIdentity`: the card is drawn in the
route's tab, so its code is among the route's recorded code files), the capture version and the browser
(path and `--version`); the entry keeps the code files the route's tab
fetched from boot to the end of its read (`DVCaptureRun.appCode`,
`dvAppCodeHashes`) and is reused only while every one is byte-identical
(`dvCaptureDepsHold`; a record naming no code never holds). One build
reads and hashes each code file once for every route it checks
(`DVAppCodeHashes`), since every route is checked against the same web
output. Under the
capture's mark (`window.__dvCapture`) links preload nothing
(`DVRoutePrefetch.offForCapture`), so a tab fetches only the code of the
routes it reads.

`SOURCE_DATE_EPOCH` (seconds, the reproducible-builds convention) fixes the
build id in Dartvel's service worker; without it the id is the build time.

Verified on a fresh `dartvel create` app with two pages, built as web-server
with `SOURCE_DATE_EPOCH` set: cold 263 s, warm 73 s, and `diff -r` of `build/web`,
`build/server` and every capture is empty between the two. A `--no-cache` build
differs from the cached one only in Flutter's own `serviceWorkerVersion` (two
lines of `flutter_bootstrap.js`, and the server binary embedding them). After
editing one page, only that route's capture changed.

`--no-cache` bypasses both reads and writes in `.dartvel/cache`. Use it when a
prerender reads changing external data or the clock: those are not source inputs.
Native build caching and generated CI recipes remain designed. This does not
cache a compiled web-server backend.

## Designed commands

Other sections specify these commands. The CLI does not have them yet, and
running one prints the usual unknown-command error:

| Command | Specified in |
|---|---|
| `dartvel deploy --plan`, `dartvel deploy rollback` | Backend Release Management |
| `dartvel deploy --preview --logs --follow`, the planned captured-mail view | Branch deployments |
| `dartvel flags status\|set\|rollout\|off` | Feature Flags and Staged Rollout |
| `dartvel crashes list\|show\|symbols upload\|health` | Crash Reporting and Release Health |
| `dartvel meters list\|usage\|reconcile` | Usage Metering and Quotas |
| `dartvel ci init` | Backend Release Management |
| `dartvel build --report`, `dartvel benchmark` | Unified Development, Transparency, and Contracts |
| `dartvel theme check` | Theme |
| `dartvel conformance list\|run` | Specification Status |
| `dartvel add <source>` | Module Sources |
| `dartvel inspect modules\|bindings --json` | Module Sources, Native Binding Graph |
| `dartvel modules health\|export` | Module Health |
| `dartvel ci` | this section |
| `dartvel bench [--compare]` | Compute: Workers and Native Offload |
| `dartvel test --impacted\|--evals` | Testing |
| `dartvel theme import\|export` | Styling |
| application commands declared with `@DVCommand` | this section |

## Installing a capability, and reporting on one

`dartvel add <source>` is the one installation command; `dartvel modules *`
report on what is already there. The division is that `add` changes the project
and `modules` does not.

```bash
dartvel add <source>                 # resolve a capability source into a module
dartvel add <source> --as <id>       # explicit module id
dartvel add <source> --target <t>    # restrict generated targets
dartvel add <source> --dry-run       # print the installation plan, change nothing
dartvel add --refresh <id>           # re-resolve a pinned source; reviewed upgrade
```

`--dry-run` is not optional. `dartvel add maven:com.vendor:scanner` may add an
Android artifact, a JNI wrapper, a store permission, a capability grant and a
build-target restriction; a command that does five things to a project without
showing them first is a command teams learn not to run.

## Running what CI runs

`dartvel ci` runs the project's declared pipeline locally — the same steps, in
the same order, as the generated workflow — including `dartvel generate
--check`, `dartvel doctor`, the test suite and the target builds the project
declares. The pipeline is declared once and both the local command and the
generated workflow read it, so they cannot drift. "Works locally, fails in CI"
is the failure this removes, and it is removed by there being one description of
the pipeline rather than two.

---

# Package Structure

Stability: `Draft` · Status: `Partial`

```dart
package:dartvel_dev/dartvel.dart

package:dartvel_dev/dartvel_core.dart
package:dartvel_dev/dartvel_ui.dart
package:dartvel_dev/dartvel_backend.dart
package:dartvel_dev/dartvel_database.dart
package:dartvel_dev/dartvel_auth.dart
package:dartvel_dev/dartvel_ai.dart
package:dartvel_dev/dartvel_platform.dart
package:dartvel_dev/dartvel_storage.dart
package:dartvel_dev/dartvel_cli.dart
package:dartvel_dev/dartvel_observability.dart
package:dartvel_dev/dartvel_rust_bindings.dart
```

`dartvel_dev`, not `dartvel`: the shorter name was taken on pub.dev on
2026-08-06 by an unrelated package, so the published identifier carries the
suffix while the command stays `dartvel`. Each of these is a facade over the
implementation packages — `dartvel_core`, `dartvel_flutter`, `dartvel_shelf`,
`dartvel_cli` — which may also be depended on directly. `dartvel_generator`,
whose `build_runner` builders the CLI's `dartvel routes` replaced, is
discontinued on pub.dev and frozen at 3.50.12.

All Dartvel code is valid on all platforms. Target-specific and
runtime-specific implementation lives under `native/`, in a directory named for
the target:

```text
native/
├── android/      ios/        macos/      windows/     linux/
├── fireos/       tvos/       tizen/      webos/       sony-elinux/
├── fuchsia/
├── web/          # DOM, Web Components, browser APIs, workers, JS SDK glue
├── wasm/         # codecs, parsers, crypto, portable engines
└── nodejs/       # only where a dependency genuinely requires Node
```

Only the targets a project uses are present. The rule is one sentence: **if an
implementation belongs to a target or a runtime rather than to ordinary Dart
application code, it belongs under `native/`.** There is no top-level `web/`,
`wasm/` or `nodejs/` integration tree; a second location for the same kind of
thing is how a convention stops being one.

Integrations are generated FFI/ffigen, JNI/jnigen, web-interop, WASM or Node
bindings — see *Native Binding Graph*. Never Flutter platform channels.
Unsupported platform targets fail during validation or are excluded from the
generated artifact rather than silently ignoring work.

Dartvel also supports rust bindings for writing rust code in dart using constructs
e.g

```dart
var a = DV.Rust.Int(1);
var b = DV.Rust.Int(2);
var c = a + b;
```

The design is FFI on native platforms and WebAssembly on the web, handled for
the developer. What exists today is `DVRust` and `DVRustInt` in
`dartvel_flutter`, and `DVRustInt` does its arithmetic in Dart. There is no
Rust behind it yet, and no float, string or struct type. `DV.Rust` stays
usable from plain Dart and Flutter; `.dv` files take Rust interop further (see
*The `.dv` Language*).

---


# Server State (`initServerState`)

Stability: `Draft` · Status: `Partial`

Accepted 2 October 2026.

**Built so far (first slice):** `initServerState` on pages. A function page
takes `@DVFunctionalWidget(initServerState: getDashboard)`, a class page
overrides `DVClassWidget<T>.initServerState()`. The route's loader runs it with
the page's `.loading` and `.error` companions; the page reads
`context.serverState` and calls `context.refreshServerState()`; it runs again
when the route's params or query change, never on a rebuild. It reaches the
server through the generated client function on every target, including the
web-server build after takeover. Everything below that is not in this
paragraph is still to build -- first the in-process web-server render with the
state in the first frame. `docs/spec-status.json` lists what is missing.

A widget can name a backend function that produces its data. The function always runs on the server,
never in the browser or on the device. Its result is typed, reaches the widget through `DVContext`, and
is part of the first frame wherever the target renders on the server.

## Declaring it

`initServerState:` takes the **generated client function** of an `@DVBackendFunction` (`getDashboard`,
not the private `_getDashboard` you write). That generated function is what every target calls. The
backend function behind it is the single implementation; nothing generates a second one.

```dart
@DVBackendFunction(policy: 'dashboard.view')
Future<DashboardState> _getDashboard(DVContext context) async => DashboardState(
      openWorkOrders: await WorkOrder.where((order) => order.isOpen).count(),
      dueThisWeek: await Asset.dueWithin(const Duration(days: 7)), // a list of DVModels
      overdueTotal: await Order.where((order) => order.isOverdue).sum((order) => order.cost),
    );

@DVPage('/dashboard')
@DVFunctionalWidget(initServerState: getDashboard) // the generated client function
Widget _dashboard(BuildContext context) {
  final DashboardState state = context.serverState; // typed as DashboardState
  return DVBox.list([
    DVText('Open work orders: ${state.openWorkOrders}'),
    for (final Asset asset in state.dueThisWeek) AssetRow(asset),
  ]);
}
```

The class form, which the annotation expands to:

```dart
class DashboardPage extends DVClassWidget<DashboardState> {
  const DashboardPage({super.key});

  // DVContext is injected on the server, so the client call takes only the function's own
  // arguments (route params and query are passed through automatically).
  @override
  Future<DashboardState> initServerState() => getDashboard();

  @override
  Widget build(BuildContext context) {
    final DashboardState state = context.dvContext.getServerState();
    ...
  }
}
```

### Reading and refreshing

| Full form | Shorthand on `BuildContext` |
|---|---|
| `context.dvContext.getServerState()` | `context.serverState` |
| `context.dvContext.refreshServerState()` | `context.refreshServerState()` |

- **Typed in both forms.** For a functional widget, the generator emits a typed `DVContext` view for that
  widget. Both forms then return the named backend function's type, the same type a class widget
  declares with `DVClassWidget<T>`. A mismatch is a build error.
- **When it runs again:**
  - when the route's params or query change;
  - when it is refreshed;
  - when its cache expires.
  It never runs again just because the widget rebuilds.

### Generation order: a dependency graph

A widget annotation refers to a client function that is itself generated from another annotation.
So the generator builds a dependency graph of everything it generates, and emits in that order, the
way Terraform resolves resources:
- models;
- backend functions, then their generated client functions;
- then the widgets and pages that use them;
- then the routes.

The rules:
- **References resolve whatever the file order:** a widget may refer to a client function declared in
  any file, before or after it.
- **A cycle fails the build** with `DV-GEN-CYCLE`, naming every step of the cycle. One example is a
  backend function that needs a widget's generated type.
- **Unchanged parts aren't regenerated:** the graph is cached, so only the changed part of it is
  regenerated in `dartvel dev`.

## One code path

The named backend function's generated handler is the only server code. Each target reaches that
same handler:

| Target | How the handler is reached | Result |
|---|---|---|
| web-server | Called in-process by the render, through the same handler the HTTP route uses (no HTTP hop) | The HTML has the data on the first frame. The state is embedded as data, so Flutter takes over without calling again. |
| web (static) | Called on the build machine for each path in `staticPaths` | Prerendered HTML with the data. A refresh calls the HTTP route. |
| iOS, Android, desktop, web after takeover | The generated client function (`getDashboard()`), which calls the HTTP route | `.loading`, then the widget. The state is cached for back/forward. |
| No server reachable | Nothing runs | The last state, marked stale, or the widget's `.offline` companion (`.error` if it has none). |

Because the handler already exists as a backend function, these come with it, with no new mechanism:
- policies, MFA, rate limits, CSRF (for the HTTP route), logging and tracing;
- the AI-tool exposure;
- tests.

On every target, the function body and anything only it imports stay out of client bundles. The
build fails with `DV-SERVER-STATE-001` naming the symbol if one leaks.

## Database access in the function

- **Model queries work on every driver.** Use them by default (`where`, `count`, `sum`, ...): they
  compile to SQL on a SQL driver and to a filter document on MongoDB.
- **Raw queries are driver-specific.** `DV.Database.query(sql)` and `execute(sql)` exist only when the
  project's driver is SQL (SQLite, PostgreSQL, MySQL):
  ```dart
  // Only on a SQL driver:
  final rows = await DV.Database.query('select sum(cost) as total from orders where overdue');
  ```
  On a MongoDB project, the SQL methods are not there at all, and calling them is a build error that
  names the driver. MongoDB gets its own native query API instead.

## What it can return

- **Data:** anything a backend function can return:
  - `DVModel`s and lists of `DVModel`s, which serialise across every target;
  - records, maps, lists and primitives;
  - `DateTime`, `Money` and enums.
- **UI, built from Dartvel UI primitives only** (`DVBox`, `DVText`, `DVImageView`, `DVButton`,
  `DVForm`, ... and components made from them):
  ```dart
  @DVBackendFunction()
  Future<DVBox> _getPromoBanner(DVContext context) async => DVBox.list([
        DVText(await Promo.current().headline()),
        DVButton('See offers', to: '/offers'),
      ]);
  ```
  - The returned tree is described in Dartvel's own UI format.
  - It renders as server HTML on web-server, and as native Flutter widgets everywhere else.
  - Those primitives are designed to work on every target, which is why arbitrary Flutter widgets
    can't be returned: a build error names the widget that isn't a Dartvel primitive.
  - Actions in returned UI, such as navigation, forms and backend calls, use the same primitives as
    hand-written UI. So they go through policies and CSRF like any other call.
- **A model directly,** for example `initServerState: getOrder` (generated from `_getOrder`)
  returning `Order`.
- **Anything that can't cross** fails the build, naming the field.

## Security

- **The function body is server code.** It may use secrets (`DV.Secrets`), raw database calls,
  sensitive actions, other backend functions and admin-only queries. None of it reaches the client.
- **What reaches the client is only the returned state.** The build flags (and `dartvel doctor`
  reports) a returned value that carries:
  - a field marked `@DVModel.sensitiveField()`;
  - a value read from `DV.Secrets`.
  You fix it by not returning it, or with an explicit, documented
  `@DVSendsToClient(reason: '...')` on the field.
- **The function's policy is checked before it runs,** on every path, including the in-process
  web-server call.

## Caching

`@DVBackendFunction(cache: ...)` on the function itself, so the HTTP route and the in-process call share
one cache:
- `perRequest`;
- `forDuration(Duration)`;
- `tags([...])`, invalidated by model writes (`Order.saved` invalidates `'orders'`) or by
  `DV.cache.invalidate('orders')`.

## Loading, errors, offline

These reuse the page companions `.loading`, `.error` and the new `.offline`. On web-server, a server
error renders `.error` as HTML.

## Works without JavaScript

On web-server, every page using server state is complete with scripts off. That includes `DVForm`, and
everything built on it (`Model.Form`, generated create/edit pages, Studio forms, sign-in):

Today (checked 2 October 2026) the server-rendered HTML has no `<form>`, `<input>` or `<button>`: a
`DVForm` reaches a no-script browser as text only. This section is new work, not a description.
- **It renders as a normal, working HTML form:** real `<form method="post">`, `<label>`, `<input>`
  and `<button type="submit">`, with a CSRF field.
- **It posts to the form's backend function.** That function validates on the server and answers
  with the next page, or with the same form showing its errors and the user's values filled back in.
- **When Flutter takes over,** the same form keeps the user's input and focus.

## Testing and Studio

- **Tests:**
  - `DVTest.pumpWidget(DashboardPage, serverState: fakeState)`;
  - the function itself is tested like any backend function;
  - a no-script test submits each `DVForm` as plain HTML.
- **Studio:**
  - the inspector shows a widget's server state, the function behind it, and a refresh button;
  - a page built in Studio can bind to any existing backend function's generated client function as its
    server state, without code.

## `loadData` is deprecated now

`DartvelPage.loadData()` is untyped, runs on the client, and the static generator skips it for
functional widgets.
- It is **deprecated as of the release that ships server state**.
- From that release, `dartvel doctor` and the build warn on every use, naming the file and showing
  the `initServerState` version.
- It is removed in the next release.

## Definition of done

1. **One code path.** The web-server render calls the same handler as the HTTP route. There is a test
   that fails if a second implementation appears.
2. **The dependency graph:**
   - generation follows the graph;
   - out-of-order references work;
   - a cycle fails with `DV-GEN-CYCLE` naming its steps.
3. **Typed state.** Both forms are typed through `context.dvContext.getServerState()` and
   `context.serverState`, and a type mismatch fails the build.
4. **Every target.** Web-server HTML has the data with JS off, and every `DVForm` submits and shows
   errors without JS. Static web, Android, iOS and desktop work, and the offline behaviour is as
   described.
5. **Returned UI** from Dartvel primitives renders on every target, and anything else fails the build.
6. **Builds and the database:**
   - there is no server code in any client bundle (the build check);
   - returning sensitive data is flagged;
   - raw SQL is a build error on a non-SQL driver.
7. **`loadData` is deprecated** with warnings.
8. **Docs and output:** README, NEW_SPEC and the site docs are updated in the same PR, and dartvel.dev's
   output is diffed before and after.

## Compared with others (checked 2 October 2026; recheck before publishing)

- **Expo Router server components:**
  - run on iOS, Android and web, as an early preview;
  - Expo's docs say production deployment is "limited and not recommended yet" and "Server rendering
    RSC payloads to HTML is not supported yet";
  - EAS Update doesn't work with them yet;
  - offline works only for build-time routes.
  https://docs.expo.dev/guides/server-components/
- **Flutter server-driven UI packages** (rfw, Stac, Duit) send UI descriptions in their own formats.
  Server state sends typed data, or UI made of Dartvel's own primitives, to ordinary Dart widgets.
- **What we can claim once built:**
  - typed server data, or server-built UI, for Flutter apps in one language, reusing backend
    functions;
  - HTML from the first frame on web-server, including forms that work without JavaScript;
  - the same widget on desktop.

---

# Home Widgets

Stability: `Draft` · Status: `Partial`

A home-screen or lock-screen widget is a page-sized function shown by the
operating system outside the app. It is declared on a Dartvel widget:

```dart
@DVHomeWidget(
  sizes: <DVHomeWidgetSize>[DVHomeWidgetSize.small, DVHomeWidgetSize.medium],
  refresh: Duration(minutes: 30),
)
@DVFunctionalWidget()
Widget _stepsWidget(BuildContext context) {
  final DVSignal<int> steps = context.shared<int>('widget.steps.today', 0);
  return DVBox.list(<Widget>[
    DVText('Steps'),
    DVText('${steps.value}').modifier(heading),
  ]).onTap(DV.Navigation.to(DVRoutes.activity));
}
```

## A widget shares state with the app, not its widget tree

The previous text promised a widget that "shares widget tree and state with the
parent app". On no platform does it:

- **iOS and macOS** run widgets in a WidgetKit extension: a separate process
  that renders SwiftUI, with a small memory limit and no Flutter engine.
- **Android** updates widgets from a broadcast receiver, usually with no engine
  and no activity running.
- **Windows** asks a widget provider, a separate COM activation of the app.

So a widget is **computed by Dart, displayed by the platform**, and the two
communicate through stored state.

## How a frame is made

A **frame** is what a widget shows at one size: either a *lowered tree* or a
*snapshot*.

1. A refresh is requested: the refresh interval elapsed, a shared key the widget
   reads changed, the app called `DV.HomeWidgets.refresh(...)`, or the user
   tapped an action.
2. Dart runs the widget function, through `dartvelHomeWidgetEntry` when the app
   is not running, or in the running app otherwise. The function is built in an
   offscreen view at each declared size, light and dark, with `@DVAppRoot`'s
   theme.
3. The result is stored as a frame under `widget.<id>.<size>.<mode>` in the
   shared store's **app-group scope** (below).
4. The platform's widget, generated natively, reads the frame and draws it.

### Lowered, by default

When the function is built only from Dartvel primitives — `DVBox` (list, row,
stack), `DVText`, `DVImageView` — and the modifiers the platform can express
(padding, colors, rounded corners, alignment, `onTap`), the generator **lowers**
it: the built tree is serialized and a generated native renderer draws it.

| Platform | Lowered to |
|---|---|
| Android | Jetpack Glance |
| iOS, iPadOS, macOS, watchOS complications | SwiftUI in WidgetKit |
| Wear OS Tiles | ProtoLayout |
| Windows 11 Widgets Board, PWA widgets | Adaptive Cards |

A lowered widget is crisp at every scale, follows the system's dynamic type and
dark mode, and its actions are real controls.

### Snapshot, when it cannot be lowered, or when asked

A widget whose look must match the app pixel for pixel can ask for a snapshot
with `@DVHomeWidget(render: DVHomeWidgetRender.snapshot)`; the default is
`DVHomeWidgetRender.auto`, which lowers when it can.


A function that uses any other widget — a chart, a custom painter, a Flutter
`Card` — is **rendered to an image** at each size and mode. It is shown as a
picture: it does not reflow, does not follow dynamic type, and its only action
is the widget's own tap target. `DV-WIDGET-001` names the widget that forced the
snapshot, so it is a decision rather than a surprise.

## Actions

`onTap` (and `onPressed`) inside a home widget lowers to one of three things,
decided at build time:

- **Open a route.** `DV.Navigation.to(DVRoutes.activity)` becomes a deep link
  that launches the app at that route; middleware and policies run as for any
  link. This is the only action a snapshot supports.
- **Call a backend function.** `DVHomeWidgetAction.call(logWater, args)` is
  performed by a generated native client (Kotlin, Swift, C#) with the session
  token from the shared secure store — no Dart engine needed, which is what
  makes it possible from an iOS extension. After it returns the widget is
  refreshed.
- **Set a shared key.** `DVHomeWidgetAction.set('widget.timer.running', true)`.
  A text or visibility value **bound** to a shared key (`DVText.bound(key)`) is
  re-drawn natively at once, so a toggle feels immediate on every platform
  without waiting for Dart.

There is no action that runs arbitrary Dart inside the widget's process,
because on iOS and Windows there is no Dart there.

## State: the app-group scope

Widgets read state written by the app. The shared store in *Multi-Window* gains
one scope:

```dart
context.shared<int>('widget.steps.today', 0)       // in a widget function
DV.Window.shared.set('widget.steps.today', DVJsonNumber(8412));  // in the app
```

- **Keys under `widget.*` live in the app-group scope.** On Apple platforms that
  is the App Group container's `UserDefaults` suite, readable by the extension;
  on Android, the app's own `SharedPreferences`, readable by the receiver; on
  Windows, the packaged app's local settings.
- **Encryption still applies.** The application key that seals the store is
  placed in a shared keychain access group on Apple platforms, so the extension
  can decrypt frames and bound values; elsewhere the key is already reachable by
  the widget's process.
- `dartvel build` generates the App Group, the keychain access group and the
  entitlements for both targets. A widget that reads a key outside `widget.*`
  is a build error (`DV-WIDGET-004`), because the extension would read nothing.

## Refresh is a request, not a clock

Like a client schedule, `refresh:` asks; the platform decides.

| Platform | What "every 30 minutes" becomes |
|---|---|
| Android | `updatePeriodMillis` has a 30-minute floor; Dartvel schedules `WorkManager` work instead and refreshes on shared-key change while the app runs |
| iOS, iPadOS, macOS | a daily refresh budget the system decides; the app produces a **timeline** of future frames in advance (`timeline:` on the annotation), and refreshes on shared-key change, background refresh and background push |
| Windows | the provider's update requests, plus shared-key change while the app runs |
| Wear OS Tiles | the Tile's freshness interval |

`DV.HomeWidgets.capability(id)` reports the granularity per target, and
`DV-WIDGET-002` reports a refresh coalesced to it.

## Launching back

A tap opens the app at a route. Nothing navigates "back to the widget": the
widget is on the home screen, and returning there is the system's back or home
gesture. The previous sentence promising otherwise is removed.

## Platform matrix

| Target | Mechanism | Label |
|---|---|---|
| Android, Fire OS | `AppWidgetProvider` + Glance; headless engine via `WorkManager` | `Supported with limitations` |
| iOS, iPadOS | WidgetKit extension (generated), frames from the app | `Supported with limitations` |
| macOS | WidgetKit, frames from the app | `Experimental` |
| Windows 11 | widget provider in the packaged (MSIX) app, Adaptive Cards | `Experimental` |
| Web (installed PWA) | manifest `widgets` with Adaptive Card templates where the browser and OS support them | `Experimental` |
| Wear OS | Tiles via ProtoLayout | `Experimental` |
| watchOS | complications, frames from the iPhone app | `Experimental` |
| Linux, television, embedded, terminal, extensions | no home-widget surface | `Unsupported` — the widget is excluded from the build |

An `Unsupported` target excludes the widget and its generated glue from the
artifact and reports `DV-WIDGET-005` once at build, rather than failing a
cross-platform build over a surface one target does not have.

## Live notifications

`@DVHomeWidget.liveNotification` (Roadmap Track C) uses the same frames,
lowering, bound keys and actions: Live Activities and the Dynamic Island on iOS,
ongoing notifications on Android, their equivalents elsewhere.

## Diagnostics

| Code | Reason | Level |
|---|---|---|
| `DV-WIDGET-001` | a home widget uses a widget that cannot be lowered; it is shown as a snapshot | `warning` |
| `DV-WIDGET-002` | the requested refresh is finer than the target allows; coalesced | `info` |
| `DV-WIDGET-003` | a frame could not be produced within the headless budget; the previous frame stays | `warning` |
| `DV-WIDGET-004` | a widget reads a shared key outside the app-group scope | build `error` |
| `DV-WIDGET-005` | a target has no home-widget surface; the widget is excluded from its build | `info` |
| `DV-WIDGET-006` | an action needs a session and none is available in the shared secure store | `warning` |

## Deliberately absent

- **Running Dart inside a widget extension.** iOS and Windows give it no room,
  and pretending otherwise is how widgets go blank.
- **A widget sharing the app's live widget tree.** State is shared; trees are
  not.
- **Arbitrary Flutter widgets drawn natively.** Lowering covers the primitives;
  everything else is a snapshot, and says so.


# CSRF Protection

Stability: `Contract` · Status: `Partial`

In:
- Backend functions
- Forms
- Model queries
- DB queries
- Model sync events


---


# The Golden Path

Stability: `Contract` · Status: `Partial`

Dartvel provides one clearly recommended path from project creation to
production. Advanced customization is always available, but the default
experience is:

```text
Create
→ Model
→ Page
→ Function
→ Generate
→ Run
→ Test
→ Build
→ Deploy
→ Observe
→ Upgrade
```

## Create the project — or adopt one

Two doors, one path. Everything after this step is identical.

```bash
dartvel create my_app   # a project that does not exist yet
dartvel init            # Dartvel inside a project that does
```

`dartvel init` adds the dependency and the `dartvel:` key and nothing else; it
never writes a scaffold over work that is already there. What Dartvel then *is*
in that project follows from what the project uses, so a Dart server that never
declares a page never links a UI runtime. Adoption is the whole of it —
coexistence with an existing router, state library, models and database
included.


```bash
dartvel create my_app   # aliases: dartvel new
cd my_app
dartvel dev
```

`dartvel create` scaffolds the default project structure (`lib/pages`,
`lib/models`, `lib/backend`, `lib/components`, `lib/styles`, `lib/services`,
`main.dart` — the one line `void main() => DV.run();` —
and `pubspec.yaml`; `dartvel init` never touches an existing `main.dart`). All target platforms are enabled by default
(`--web`, `--mobile`, `--desktop`), and native folders (`android/`, `ios/`,
`web/`, `linux/`, `windows/`, `macos/`) are ephemeral build outputs: `dartvel create`
writes none of them at project create time, and `.gitignore` ignores them. Missing
platform folders are generated quietly on `dartvel build <platform>` or `dartvel dev`/`run`
before any native writers run.

`dartvel create --template site` (default `app`) starts a website instead of one
page. It adds and mounts every first-party content module the catalogue has
(blog, gallery, contact, comments), each at its own mount and switchable in
Studio. It also turns Studio on in the release build (`dartvel.admin.enabled:
true`) and writes two files. `lib/pages/index.dart` is a home page that lists
what the modules put in `DVModuleSlots.navigation`. `lib/pages/_layout.dart`
is a header with the site name, those links and the account links, plus a
footer. Both are in the app theme, light and dark, with no layout of their own
to copy. A module that is switched off drops out of the menu and the home
page. Run again, it changes nothing. From a source checkout the modules
resolve by path.

`dartvel dev` starts the complete local Dartvel environment: the Flutter
application, the Dartvel backend, the code generator, analyzer integration, the
zero-config SQLite database, the model sync runtime, the cron scheduler, the
storage emulator, notification preview, Dartvel Studio, and the observability
collector.

```text
Dartvel is ready

App:        http://localhost:3000
Backend:    http://localhost:3001
Studio:     http://localhost:3002
Database:   Connected
Model sync: Running
Cron:       Running
Generator:  Watching
```

There is no `DV.Realtime` runtime; model sync is generated from models,
signals, and queues.

## Define a model

Annotated models are private generation inputs (`_`-prefixed) and generate the
public class.

```dart
@DVModel()
class _User(
  final String name,
  final String email,
  final DVImage? avatar,
  final String? biography,
);
```

Dartvel generates the schema, migration, CRUD, validation, serialization,
queries, forms, list, table, page, REST/RPC/GraphQL/OpenAPI surfaces, model
sync support, and admin representation for the public `User` type.

## Models kept on the device

A settings object -- a text size, a voice language, where a panel sits -- is a
data model kept on the visitor's own device instead of the database:

```dart
@DVModel(storage: DVModelStorage.device)
class const _ReadingSettings({
  final double scale = 1.0,
  final bool serif = false,
});
```

It is declared outside `lib/models/` (the database scanners read that folder,
and a device model there stops the build), every field has a default, and its
fields are `String`, `bool`, `int`, `double`, `num`, `DateTime` or an enum from
the same file. The generated `ReadingSettings` is a value (`==`, `hashCode`,
`copyWith`, `toString`) with a tolerant JSON codec: a stored value that is old,
broken or missing a field reads back as the defaults for what it cannot read.
It lives in `DVPreferenceStore` (`localStorage` in a browser, a small file on a
device) under `storageKey:` or `<package>.<Model>`, and has no table, page,
admin or sync.

- `ReadingSettings.kept` is the visitor's value, read before the first frame;
  the generated runtime reads every device model at start.
- `settings.keep()` saves it and makes it `kept`; a widget reading
  `context.global<ReadingSettings>()` rebuilds.
- `ReadingSettings.forget()` goes back to the defaults; `isKept` says whether
  anything is stored.

The framework keeps its own settings this way: `DVAccessibilitySettings` and
`DVVoiceSettings` are generated by the same emitter
(`tool/generate_framework_models.dart`), and a test fails when a checked-in
output drifts.

## Create a page

```dart
@DVPage()
Widget _usersPage(BuildContext context) => User.List();
```

File location determines the route (`lib/pages/users.dart` → `/users`).

## Add backend behavior

```dart
@DVBackendFunction()
Future<User> _createUser(String name, String email) async =>
    User.create(name: name, email: email);
```

The function is called identically from frontend or backend code:

```dart
final user = await createUser(name, email);
```

## Generate, migrate, test, build, deploy, observe, upgrade

```bash
dartvel generate
dartvel db migrate
dartvel test          # or: e2e | golden | native | accessibility | release
dartvel build android # see Build targets
dartvel build web-server
dartvel deploy        # or: --functions --function-target lambda | cloud-run | container | edge | fly | railway | bare-metal
dartvel logs          # dartvel metrics | dartvel traces
```

`dartvel build web-server` writes the whole backend and web app as one
executable. That binary serves Studio at `/__studio`, in a
release build only with `dartvel.admin.enabled: true` and only to accounts
granted `Studio.access` with `dartvel admin grant`. There is no `dartvel
studio` command.

`dartvel upgrade --plan`, `dartvel compatibility-check` and `dartvel
migrate-code` complete the last step. All three exist. `dartvel upgrade`
without `--plan` upgrades the CLI binary
transactionally, and `dartvel upgrade --project` moves the project's Dartvel
packages to the CLI's release; the rest of a project plan is applied by hand. `dartvel update`
also upgrades the CLI; `dartvel updates` ships application patches.

During development, generation happens incrementally through `dartvel dev`.

The golden path is the recommended path, not the only path. Every layer retains
escape hatches (see Pluggability).

---


# Adoption

Stability: `Draft` · Status: `Partial`

Every other section of this specification describes a project that began with
`dartvel create`. Most projects did not. They have an app, a backend, a
database and a state-management library already; some are a Dart server or CLI
that wants the half of Dartvel that has no widgets in it; some will add their
first page next year.

This section is what the compatibility principle in Design Goals costs to make
true for them. Nothing here is a compatibility mode or a reduced Dartvel: it is
the same platform, entered from a different door.

## What `dartvel init` does, and what it must stop doing

```bash
dartvel init          # in a project that already exists
```

It adds the dependency and the `dartvel:` key. That is all. It writes no
scaffold, moves no files, and rewrites no `pubspec.yaml` beyond those two
additions.

That is a change, and the change is the point. **`init` was an alias of
`create`, and `create` overwrote `pubspec.yaml` with the scaffold template.**
Run in an existing application — which is exactly where somebody adopting
Dartvel would run it, and exactly what the word invites — it replaced every
dependency the project declared and reported it as an information line. The two
fix is one command that does the right thing wherever it is run: `create`
and `init` both make a project where there is none, and both adopt the one
that is there -- the plan first (`--dry-run` to only see it, `--yes` to apply
without asking), the dependency and the `dartvel:` key added, nothing of the
project's own overwritten. Neither ever scaffolds over a `pubspec.yaml` it did
not write.

## Usage decides what is linked

After `init`, what Dartvel *is* in the project follows from what the project
uses. There is no profile to pick, no template, and no "add UI" step:

- No `@DVPage` and no primitives → **no UI runtime is linked.** A Dart server
  or CLI that uses models and backend functions gets models and backend
  functions.
- No models and no backend functions → **no backend artifact** — unless the
  application has pages, in which case the backend is Studio's page store and
  nothing else, so builder-made pages have somewhere to live.
- The first `@DVPage` is what makes it a UI application, and the artifacts
  change to match, on the next build.

This is the Terminal Rendering rule made framework-wide: an application never
carries a subsystem it did not use. The preprocessor resolves the subsystem set
from the project graph at build time and strips the rest.

```bash
dartvel inspect bundle
```

reports which subsystems are linked **and the usage that pulled each one in**,
so "why is there a backend in my CLI" has a source location as an answer rather
than a shrug. Designed, not built: `dartvel inspect` today answers `routes`,
`models`, `model <Name>`, `functions`, `function <name>`, `jobs`, `windows` and
`kiosk`, and `bundle` is not among them.

## Coexistence, by what teams already have

**Routing.** The generated routes mount into an existing `GoRouter` as a
sub-tree, at its root or under a prefix, rather than replacing it:
`dartvelRoutes(at: '/app')` (Routing: Bringing an existing go_router app). A route defined in both is a build error
naming both sources (`DV-ADOPT-002`) — not a precedence rule, because a
silently shadowed route is a page that stops being reachable and nobody
notices. In a `GoRouter` host `DV.Navigation` delegates to the host router for the
routes it does not own. For Navigator 1.0 and other routers the generated
router mounting at a prefix as a nested navigator is designed and not built.
In the other direction, an existing route list mounts into
the generated router as `DVGoRoutes(...)` in `lib/routes.dart` (Routing: Config
routes), which is how a `go_router` application adopts Dartvel one route at a
time.

**State.** Signals are Riverpod-powered already, so interoperation is
exposure rather than translation: a signal is readable as a provider, and an
existing provider is wrappable as a signal. Streams — and therefore Bloc — go
both directions the same way. Designed: `DVSignal` today carries the numeric,
string, boolean, context and model extensions, and none of these four bridges.

**Models.** A `freezed` or `json_serializable` class stays exactly what it is.
A class becomes a Dartvel model when it is annotated, and not before. Where a
class already has a generated serializer, annotating it is a build error
(`DV-ADOPT-003`) rather than a second `toJson` quietly winning — two
serializers for one type is a bug that shows up as data, not as a stack trace.

**Local databases.** `dartvel db pull` introspects `drift`, `isar` and
`sqflite` schemas as it already introspects a server, and suggests model
annotations. Suggestions are printed, never applied — a `sensitiveField`
candidate is a judgement about meaning, and a tool that guessed would either
over-redact or, worse, under-redact silently.

**Identity and data providers.** `DVAuthProvider` adapters for Firebase Auth
and Supabase Auth let an application keep its identity provider while adopting
everything else. The database side is narrower than it looks: Supabase is
PostgreSQL and reaches the existing adapter. Firestore does not — it is a
document store. Storage-Neutral Records is what makes one possible: MongoDB is
the first document engine planned, and a Firestore adapter would be a second
implementation of the same operations, not assumed until MongoDB has proven
them.

**Platform channels.** Allowed, like any Flutter feature. The
no-platform-channels rule binds Dartvel's own APIs; it has never bound the host
application, and an adopted app keeps every channel it has.

**Existing scaffolds, localization and themes.** A page that returns its own
`Scaffold` is already left alone. `.arb` catalogs import into typed keys, and
an existing `ThemeData` imports into the token system in Theme, with a report
of what did not map rather than a silent approximation.

**Multi-tenancy** applies to Dartvel-managed models only. Existing queries are
never tenant-filtered behind the team's back, and `init` states that scope once
(`DV-ADOPT-001`) rather than leaving it to be discovered.

**Tests, CI and layout.** Existing tests keep running and `dartvel test` runs
beside them. The path overrides and globs under `dartvel:` map whatever
structure the project has; `init` writes the mapping it inferred instead of
moving anybody's files.

## Importing an API the application does not own

An OpenAPI or GraphQL schema generates typed clients into `dartvel_client`,
called exactly like backend functions and built on `DV.Http`, with drift
detection when the upstream schema changes (`DV-ADOPT-004`).

Generated components for imported types are **read-only by default** — lists,
tables, pages. Forms and sync are opt-in, because both imply write semantics
that a schema cannot promise: an OpenAPI document describes a shape, not
whether a field is writable, whether a write is idempotent, or whether the
server will accept a partial one.

## Measuring the migration

```bash
dartvel inspect adoption
```

reports what is Dartvel-managed and what is not — routes, models, screens,
functions — as a project-graph query. Designed, not built, like `inspect
bundle`.

It exists to make stopping legitimate. A team that adopts routing and models
and never adopts the rest has not left a migration half-finished; the
un-managed half is a normal Flutter application, which is what it was before.
There is no eject command because there is nothing to eject from.

## Deliberately absent

- **An eject command, adoption profiles, or an "add UI" step.** Usage decides
  what is linked; there is nothing to opt into and nothing to leave.
- **Automatic conversion of anything.** Every codemod offered here is offered
  per class, printed before applied. A framework that rewrites an existing
  codebase on first run is a framework nobody adopts twice.
- **A compatibility layer for other frameworks' primitives.** Interoperation is
  exposure — a signal as a provider, a stream as a signal — not a translation
  of Bloc or Redux idioms into Dartvel ones.

## Diagnostics

| Code | Reason | Level |
|---|---|---|
| `DV-ADOPT-001` | multi-tenancy scopes Dartvel-managed models only in this project | `info` |
| `DV-ADOPT-002` | a route is defined by both the host router and a generated route | build `error` |
| `DV-ADOPT-003` | an annotated model already has a generated serializer | build `error` |
| `DV-ADOPT-004` | an imported schema changed; regenerate and review the diff | `warning` |
| `DV-ADOPT-005` | `dartvel create` found a `pubspec.yaml` it did not write and refused to overwrite it | `error` |

---

# Lifecycle Signals

Stability: `Contract` · Status: `Partial`

Dartvel does not introduce a `DVService` lifecycle abstraction. Lifecycle state
is modelled as generated, read-only **enum signals** — the same signal system
described under State. Their conceptual type is `DVSignal<TEnum>`: a read-only
reactive value that can be read directly, observed, exposed through `DV.global`,
consumed by modules and generated diagnostics, and displayed in Dartvel Studio.
The generator owns the transitions; application code observes rather than
assigns.

## Application lifecycle

```dart
enum DVAppLifecycle {
  uninitialized, initializing, booting, ready, backgrounded,
  suspended, resuming, shuttingDown, stopped, failed,
}
```

`DV.run` drives `DV.lifecycle.app` through these states (*Application Entry*).
Work at boot is declared with `@DVBoot`, so it runs in every entry, including
those that never pass through `main`:

```dart
@DVBoot()
Future<void> _registerPayments(DVBoot boot) async {
  DV.global<PaymentGateway>(
    PaystackGateway(secret: DV.Secrets.get('PAYSTACK_SECRET')),
  );
}
```

Observing the lifecycle still works for code that would rather listen:

```dart
DV.lifecycle.app.listen((state) async {
  if (state == DVAppLifecycle.booting) {
    // ...
  }
});
```

## Page lifecycle

```dart
enum DVPageLifecycle {
  created, resolving, loading, ready, entering, active,
  inactive, leaving, disposing, disposed, failed,
}

context.lifecycle.page.listen((state) {
  if (state == DVPageLifecycle.active) {
    DV.log('page_view');
  }
});
```

## Module, request, transaction, and build lifecycles

```dart
enum DVModuleLifecycle {
  discovered, resolving, validating, loading, loaded, mounting,
  mounted, active, suspended, unmounting, unloaded, failed,
}

enum DVRequestLifecycle {
  received, contextCreated, decoding, tenantResolving, tenantResolved,
  authenticating, authenticated, securityChecking, rateLimitChecking,
  validating, authorized, transactionStarting, executing, preparingResponse,
  committing, encoding, completed, cancelled, rollingBack, failed,
}

enum DVTransactionLifecycle {
  created, active, preparing, committing, committed, rollingBack,
  rolledBack, compensating, compensated, cancelled, failed,
}

enum DVBuildLifecycle {
  idle, scanning, analyzing, generating, validating, compiling,
  bundling, completed, failed,
}
```

Access points:

```dart
DV.lifecycle.app
DV.lifecycle.build
DV.Modules.store.lifecycle
context.lifecycle.page          // in a page
context.lifecycle.request       // in a backend function
context.lifecycle.transaction   // in a transaction
```

The CLI, Studio, analyzer, and external tools observe the same canonical state.

---

# Backend Function Request Lifecycle

Stability: `Contract` · Status: `Partial`

Every `@DVBackendFunction` runs through a generated request lifecycle. When the
first parameter is a `DVContext`, it is injected automatically and is never
treated as a client-supplied argument.

```dart
@DVBackendFunction()
Future<User> _getUser(DVContext context, String id) async => User.find(id);
```

Generated stages (each updates `context.lifecycle.request`):

```text
1. Request received
2. Trace and correlation identifiers created
3. Transport envelope decoded (form-data + binary flat-buffers)
4. DVContext created
5. Environment resolved
6. Tenant resolved
7. Authentication resolved
8. Origin, CORS, and CSRF rules evaluated
9. Rate and quota limits evaluated
10. Parameters decoded
11. Parameters validated
12. Authorization policies evaluated
13. Transaction opened where required
14. Function executed
15. Reversible operations recorded
16. Deferred operations prepared
17. Transaction committed
18. After-commit operations dispatched
19. Response encoded
20. Metrics, logs, and traces finalized
21. Response returned
```

Most functions never observe the lifecycle manually; it primarily supports
plugins, observability, security, debugging, Studio, and advanced behavior.

The context injection is built. The stages are only partly reported: the
generated handler sets `received`, `executing`, `preparingResponse` and
`failed`. `DVRequestLifecycle` declares the other states, and nothing sets
them yet.

## Function configuration

```dart
@DVBackendFunction(
  transaction: DVTransactionMode.auto,
  authentication: DVAuthentication.required,
  rateLimit: '100/hour',
)
Future<Order> _createOrder(DVContext context, OrderInput input) async =>
    Order.create(input);
```

## Raw HTTP paths

Raw HTTP exposure stays part of `@DVBackendFunction`; there is no separate
`@DVRawRoute` primitive.

```dart
@DVBackendFunction(rawPath: '/payments/webhook')
Future<void> _paymentWebhook(DVContext context) async =>
    Payments.acceptWebhook(context);

@DVBackendFunction(rawPathSuffix: '/public')
Future<Product> _getProduct(String id) async => Product.find(id);
```

`rawPath` exposes an exact custom path. `rawPathSuffix` keeps the generated path
and appends a suffix (`<apiBasePath>/products/get_product/public` for
`functions/products/get_product.get.dart`). The two
are mutually exclusive.

`@DVBackendFunction` takes `policy`, `mfa`, `rawPath` and `rawPathSuffix`
today. A raw path is a string literal of plain segments, without path
parameters, and the generated client calls the function where it is served.
A raw path is for callers that are not the application's own pages -- a
payment provider's webhook, a store's server notification -- so it does not
read the session cookie, and a POST to it needs no CSRF token. CSRF protects
a credential the browser attaches on its own; a route that never reads that
credential gives a forged cross-site request no session to act as. A bearer
credential (an API key, an OAuth token, a `Bearer dvs_` session token) is
still judged on a raw path, and `policy` and `mfa` still apply to whoever it
names. A function that is not raw keeps both the cookie and the CSRF check.
`transaction`, `authentication` and `rateLimit` are designed and are not
parameters yet.

## The request as it arrived

A webhook sender signs the bytes it sent: Paystack puts the HMAC-SHA512 of
the raw body in `x-paystack-signature`, Flutterwave's newer webhooks an
HMAC-SHA256 in `flutterwave-signature`, GitHub `sha256=<hex>` in
`x-hub-signature-256`. Verifying one needs those exact bytes and that header,
and the decoded parameters are neither -- a body decoded as text and encoded
again differs from the original wherever it was not valid UTF-8, and a
signature over it no longer matches.

So the injected `DVContext` carries the request: `context.request` is a
`DVBackendRequest` with `method`, `url`, `headers` (looked up without regard to
case, as HTTP header names are), `rawBody` (a `Uint8List`, byte for byte what
arrived), `text` (that body as UTF-8, a byte that is not UTF-8 becoming
U+FFFD), `clientAddress`, `userAgent` and
`verifyHmac(header, secret:, algorithm:, prefix:)`. It is there for
every backend function that takes a `DVContext`, a `rawPath` one or not, and
the parameters are still decoded beside it.

```dart
@DVBackendFunction(rawPath: '/webhooks/paystack')
Future<String> _paystackWebhook(DVContext context) async {
  // x-paystack-signature checked with PAYSTACK_SECRET_KEY over the body
  // Paystack sent; a forged or unsigned call is refused and changes nothing.
  final DVBillingWebhookResult event;
  try {
    event = await DV.Billing.handleWebhook(
      context.request.text,
      context.request.headers.singleValueMap,
      provider: .paystack,
    );
  } on DVBillingError catch (error) {
    throw DVRefusal(error.message, status: 401);
  }
  final String? reference = event.reference;
  if (event.foreign || reference == null) return 'ok';
  final DVBillingOrderStatus status =
      await DV.Billing.orderStatus(reference: reference);
  final Purchase? purchase = await Purchase.find(reference);
  if (purchase != null && status.paid && !purchase.paid) {
    await purchase.copyWith(paid: true).save();
  }
  return 'ok';
}
```

The rules:

- The generated handler reads the body once, under the route's body limit
  (`bodyLimit`, `uploadLimit`, the server's `maxBodyBytes`), keeps the bytes,
  and hands the same bytes to the parameter decoder and to `rawBody`. A
  request without a body has an empty one. Only a function that takes a
  `DVContext` keeps them; the others decode as before and hold nothing more.
- `verifyHmac` computes the HMAC with `package:crypto` (`.sha1`, `.sha256` by
  default, `.sha512`) and compares in constant time. It reads the signature as
  hex in either case or as base64, strips a declared `prefix` and refuses one
  without it, answers false for a missing or empty header, and throws on an
  empty secret, which anybody can sign with.
- Payments do not use `verifyHmac`: `DV.Billing.handleWebhook` verifies with
  the configured provider's own secret and header and applies the event, so
  the HMAC is not written again next to each handler. `verifyHmac` is for the
  senders that are not a billing provider.
- A function that takes the `Request` itself reads its body as a stream, and
  the bytes are never held: its `context.request` has the method, URL and
  headers, and `rawBody` throws rather than answering an empty body.
- `clientAddress` is the address the framework's own limits count (sign-in,
  sign-up): the connection's peer, or, when that peer is a proxy
  `dartvel.server.trustedProxies` names, the client it forwarded for. A
  forwarding header from any other peer is ignored, so a visitor limited per
  address cannot choose its own address. Resolved on first read. `userAgent`
  is the header as sent; it identifies nobody.
- Outside a request -- `DV.transaction` with no backend function around it, or
  a background function, which runs on a worker after the request was
  answered -- `context.request` throws a `StateError`.

---

## Brownfield: Dartvel inside an existing native app

The per-project entrypoint is the generated `dartvelEmbeddedEntry_<project>`, entering `DV.run`'s boot sequence as `DVEntry.embedded` (*Application Entry*).

Stability: `Draft` · Status: `Partial`

**Built:** `dartvel build android|ios|macos --brownfield`, isolated, one
project. The client is generated, the project is staged as a Flutter module
in `build/brownfield/module` (the project itself is untouched), and
Flutter's own `build aar`, `build ios-framework` or `build macos-framework`
makes the artifact, moved to `build/brownfield/<target>` beside a `HOST.md`.
The module's `main` and the generated `dartvelEmbeddedEntry_<project>` both
boot the runtime as `DVEntry.embedded(<project>)`, which skips the launch
negotiation. Android verified 16 Nov 2026 by a real build of examples/basic_app:
a 9.2 MB AAR with `libapp.so` for arm64, armv7 and x86_64, the assets, and
`dartvelEmbeddedEntry_basic_app` in the arm64 binary. iOS and macOS need a
Mac and are not yet verified.

**Not built yet:** the web (multi-view needs the router kept off the host
page's address bar), Linux and Windows (refused with the reason, exit 69),
`--integrated`, several projects in one module, federation, the generated
host API (`@DVHostMessage`, mount by `DVRoutes`), `DV.Host` back handling and
session hand-off. Existing Flutter apps adopt Dartvel with `dartvel init`.

An organisation with a native app rarely rewrites it. It adds screens. Flutter
already solves the hard part of that -- add-to-app runs a Flutter module
inside an Android, iOS or desktop host -- and Dartvel extends it rather than
reimplementing it: the same `dartvel build <target>` commands produce the
artifact a host embeds, with `--brownfield`.

```bash
dartvel build android --brownfield            # an AAR the host's Gradle build adds
dartvel build ios --brownfield                # xcframeworks the host's Xcode project links
dartvel build web --brownfield                # a script and element the host page mounts
dartvel build linux --brownfield              # a library for the host's own window
dartvel build android --brownfield --integrated
```

There is no separate package and no second CLI. The Dart runtime support
lives in the packages a Dartvel project already depends on, and the host's
typed API is generated by the build and shipped inside the artifact, so the
host adds one dependency and calls Kotlin, Swift, TypeScript or C that knows
the project's routes and messages.

### Isolated and integrated

**Isolated is the default.** Each Dartvel project in the host is its own
Flutter engine with its own isolate, its own Dartvel runtime -- router,
signals, cache, session -- and nothing shared with another project or with
the host beyond the messages its API declares. A crash, a leak or a slow
frame in one is that project's.

**`--integrated`** builds the host's Dartvel projects into one add-to-app
module: one engine group, shared Dart heap for the framework, one copy of
Flutter and of Dartvel in the binary. The projects still cannot see each
other's state; they share the machinery, not the data.

### Several Dartvel projects in one host

A host embedding three Dartvel projects -- checkout, support chat, a store
locator -- gets one add-to-app module with an entrypoint per project, started
through `FlutterEngineGroup`, so the second and third engines cost a few
megabytes each rather than a whole engine. `dartvel build <target>
--brownfield` given more than one project (or a workspace that names them)
merges them into that module, checks that their Dartvel and Flutter versions
agree, and generates one host API with a namespace per project.

Projects on **different Dartvel or Flutter versions** cannot share an engine
group: they are built federated, one module each, and the host loads them
side by side. This is the `federated` deployment mode that modules already
have, applied to the host rather than to a parent Dartvel app. The build says
which projects forced federation and what aligning them would save.

### What the host gets

- **Mount and unmount** a project, or one of its routes, in a view, a
  fragment, a view controller, a window or a DOM element: typed from the
  project's `DVRoutes`, so the host cannot mount a route that does not exist.
- **Messages both ways**, declared once in the project (`@DVHostMessage`) and
  generated on both sides -- typed, versioned with the project's protocol
  version, and carried over FFI and the platform's C interop, never platform
  channels, per the Native Integration Rules.
- **Back navigation**: Android's back and iOS's swipe go to the Dartvel route
  stack first, and to the host when it is empty; the project can hand control
  back explicitly (`DV.Host.popToHost()`) or keep it (`DV.Host.backEnabled =
  false`) while a flow must finish.
- **Lifecycle and state**: the host's app lifecycle drives the project's
  lifecycle signals, and a project can be pre-warmed before it is shown.
- **Session hand-off**: the host passes its signed-in identity to the project
  through a declared message, which the project's auth provider verifies
  server-side; the embedded project never trusts the host's claim alone.

### Every platform Dartvel builds for

Android and iOS through Flutter's add-to-app. The **web** through Flutter's
multi-view embedding: the artifact is a script and a custom element the host
page places, each element its own view of one engine. **Desktop** -- Linux,
macOS and Windows -- through the Flutter desktop embedder APIs, which let a
host create an engine, run a Dart entrypoint and render into a view it owns:
the artifact is a shared library and a header, and the host gives it a
window or a child view. Embedded and TV targets follow their vendor
embedders where those expose an engine API, and say so where they do not.

### Compared with Expo

Expo's brownfield support is the nearest equivalent and the baseline this is
measured against. As of September 2026 Expo SDK 57 is stable and SDK 58 is in
beta ([SDK 57](https://expo.dev/changelog/sdk-57),
[SDK 58 beta](https://expo.dev/changelog/sdk-58-beta)). `expo-brownfield`
integrates an Expo app into Android and iOS hosts only, with messaging
between host and app, `popToNative` and `setNativeBackEnabled` for back
navigation, host-registered native modules, and prebuilt iOS frameworks
([Brownfield API](https://docs.expo.dev/versions/latest/sdk/brownfield/),
[integrating into existing apps](https://docs.expo.dev/brownfield/overview/)).
Several embedded apps in one host arrived as an experimental iOS option in
SDK 56, `multipleFrameworks`, which gives each framework its own Swift
module name and symbol prefix so two can ship side by side
([SDK 56](https://expo.dev/changelog/sdk-56)).

What Dartvel adds against that baseline: the web and the desktops as hosts,
not only Android and iOS; several projects sharing one engine group rather
than each shipping its own runtime; projects on different versions in one
host through federation; and a host API generated from the project's own
typed routes and messages rather than written by hand.

### Order of implementation

1. Android, isolated, several projects: an AAR per project, then one module
   with an entrypoint per project on `FlutterEngineGroup`; the generated
   Kotlin API; back handling.
2. The web: multi-view, one element per mounted route.
3. Desktop: Linux first, then Windows and macOS, on the embedder API.
4. iOS, which needs a Mac to build, verified on CI.
5. `--integrated`, then federation across versions.

### Diagnostics

| Code | Reason | Level |
|---|---|---|
| `DV-BROWNFIELD-001` | two projects in one integrated module disagree on the Dartvel or Flutter version | build `error` |
| `DV-BROWNFIELD-002` | a host message is declared on one side and not the other | build `error` |
| `DV-BROWNFIELD-003` | a target has no embedder API a host can start an engine through | build `error` |

# Modules

Stability: `Contract` · Status: `Partial`

A Dartvel module is a **complete, composable Dartvel application boundary**. A
module may contain pages, models, backend functions, components, styles, assets,
cron functions, configuration, storage namespaces, database migrations,
permissions, SEO/PWA configuration, AI tools, observability, and other modules.

A module can be run, built, and deployed independently; embedded into another
Dartvel application; mounted as a micro-site or micro-app; used as a
backend-only capability; distributed as a Dart package; or maintained inside a
monorepo. A module is itself a valid Dartvel project:

```bash
cd modules/store
dartvel dev            # runs the store standalone
```

## Module declaration

In the module's `pubspec.yaml`:

```yaml
dartvel:
  module:
    id: store
    name: Store
    version: 1.0.0
    routes:
      base: /
    exports:
      pages: true
      functions: true
      models: [Product, Cart, Order]
    auth:
      mode: inherited
    theme:
      mode: inherited
```

## Parent mounting

In the parent application's `pubspec.yaml`:

```yaml
dartvel:
  modules:
    store:
      source:
        path: modules/store
      mount: /store
      deployment: embedded   # embedded | split-backend | federated | backend-only
      auth: inherit
      theme: inherit
      globals: scoped
```

Route bases are rewritten automatically: the standalone `/products/:id` becomes
`/store/products/:id`. The parent receives generated, typed access:

```dart
DV.Modules.store                 // namespace
DV.Modules.store.lifecycle       // DVSignal<DVModuleLifecycle>
DV.Modules.store.config
DV.Modules.store.manifest
DV.Modules.store.assets.logo     // asset paths rewritten on mount

.navigateToPage(.store.home)
.navigateToPage(.store.product(product.id))
```

## Deployment modes

- **embedded** — compiled into the parent artifact while keeping its namespace.
  Best for feature modules, large monoliths, monorepos, and closely coupled
  product areas.
  Its backend functions keep the namespace in the parent's client too: the
  parent calls them as `DV.Modules.<id>Functions.<name>(...)`, so two modules
  may each declare a function of the same name.
- **split-backend** — UI ships in the parent; module backend functions deploy as
  a separate service, and generated clients call it automatically. Best for
  independently scaled domains and gradual service migration.
- **federated** — built and deployed as an independent Dartvel application,
  mounted into the parent's route/navigation system. The module publishes a
  signed manifest (identifier, version, routes, capabilities, assets, auth/theme
  modes, public functions, public signals, compatibility requirements,
  deployment location, integrity signature); the parent verifies it before
  integration. Best for micro-sites, micro-frontends, partner and white-label
  sections.
- **backend-only** — contributes models, backend functions, cron functions, AI
  tools, storage behavior, and migrations, but no pages.

A standalone module runs as its own application but may still export typed
contracts to other Dartvel applications.

## Modules as micro-sites and micro-apps

A micro-site or micro-app is just a module with its own route tree, page index,
SEO defaults, sitemap entries, theme, assets, models, backend, deployment
policy, and PWA configuration:

```yaml
dartvel:
  modules:
    documentation:
      source: { path: modules/documentation }
      mount: /docs
      deployment: federated
      theme: override
      auth: public
      sitemap: include
```

The same module responds at `/products` standalone and `/store/products`
mounted; generated navigation always uses the correct route base, so module code
must not hard-code its mount point.

Per-module modes:

- **shell**: `inherit` | `extend` | `override` | `none`
- **auth**: `inherit` (uses the parent's `DV.Auth`) | `independent` |
  `federated` (securely exchanged identity) | `public`
- **theme**: `inherit` | `extend` | `override` | `isolated`
- **data**: `shared` | `schema-isolated` | `database-isolated` | `remote`

A parent cannot mount a module on a target that cannot satisfy the module's
required capabilities unless a configured fallback exists (see Platform
Compatibility).

## The recommended layout: one repository, several applications

A product is rarely one application. There is the customer app, the staff
admin, the kiosk build, and one backend they share. The layout for that is a
pub workspace, and it is recommended rather than merely possible:

```yaml
# pubspec.yaml at the root
workspace:
  - apps/customer
  - apps/admin
  - apps/kiosk
  - packages/domain
```

One resolution for the whole tree, so three applications cannot drift onto
three versions of the same dependency — which is the failure this prevents, and
the one that is invisible until two of them disagree about a model's shape.

Each application generates its own client, because each has its own pages,
policies and platform targets; what they share is the domain package holding
the models and backend functions, mounted as a module. A kiosk build carries no
admin pages and an admin build links no kiosk policy, which is the usage-driven
bundling rule Adoption states, applied across applications rather than within
one.

## Switching modules on and off

A mounted module is compiled in, and it can still be enabled, disabled and
uninstalled while the application runs, the way a WordPress plugin is. The
state is the framework's, kept in the framework database
(`dartvel_module_state`), so it survives a restart and changing it needs no
rebuild.

```yaml
dartvel:
  module:
    id: invoicing
    dependsOn: [core]          # module ids this one needs
    required: false            # true: never disabled or removed (a core module)
    hooks:                     # top-level functions in the module's main library
      install: installInvoicing
      enable: enableInvoicing
      disable: disableInvoicing
      uninstall: uninstallInvoicing
      upgrade: upgradeInvoicing    # (DVModule, DVModuleUpgrade from/to)
    settings:
      currency: {type: choice, options: [NGN, USD], default: NGN, label: Currency}
    ui: contributeInvoicing    # a top-level function in lib/ui.dart, client only

dartvel:
  modules:
    invoicing:
      enabled: false           # a fresh install starts it switched off
```

```dart
await DV.Modules.disable('invoicing');   // DVModuleDependencyException / DVModuleRequiredException
await DV.Modules.enable('invoicing');
await DV.Modules.uninstall('invoicing');
DV.Modules.invoicing.enabled;
DV.Modules.invoicing.settings.get<String>('currency');
DV.Modules.dependentsOf('core');
```

- **Disabled**: lifecycle `suspended`. Its pages answer 404 on the server
  and in the client router, its backend functions answer 404, its
  contributions to slots and its subscriptions made through
  `DV.Modules.<id>.subscribe` are quiet. Its data stays.
- **Uninstalled**: lifecycle `unloaded`. The disable hook, then the
  uninstall hook (which can still read the data), then every record of every
  data model the module owns is deleted (the tables stay, empty, for the
  next install) and its settings are forgotten. Enabling it again installs
  it fresh.
- **Dependencies**: enabling is refused while a module it depends on is
  off; disabling is refused while an enabled module depends on it;
  uninstalling is refused while an installed one does. The refusal names
  the modules in the way. A module depending on one the application does
  not mount stops the build.
- **Versions**: install runs the first time a module is switched on, and
  upgrade when the version the application carries differs from the one
  installed.
- **Where it runs**: the serving process boots the registry from the store
  and runs the hooks; worker and cron processes mirror the state and run
  none; a client asks its server (`GET <api>/_dv/module-state`, on and
  installed only, never settings) at start and when `DV.Modules.refresh()`
  is called. Studio's Modules screen switches, removes and edits settings
  (`Studio.manageModules`, the owner by default).
- **Extension points**: a `DVModuleSlot<T>` is a named, typed place modules
  add to with `DV.Modules.<id>.contribute(slot, value, order:)` and the
  application lists with `DV.Modules.contributions(slot)` or
  `DV.Modules.watch(context, slot)`. Built in: `DVModuleSlots.navigation`,
  `dashboard`, `reports`, `settings`. `start` runs on the server too and may
  not import Flutter, so UI contributions go in `ui`.

## Module globals

Modules receive scoped `DV.global` registries — Dartvel does not add a separate
DI/service-container primitive. Globals are isolated by default between
independently deployed modules; sharing is deliberate.

```dart
DV.global<Cart>(Cart(), 'store');
final cart = DV.global<Cart>(null, 'store');
final same = DV.Modules.store.global<Cart>();  // generated convenience
```

Inside the module the namespace is inferred, so `DV.global<Cart>()` resolves to
the module registry. Exported and inherited globals are declared explicitly:

```yaml
dartvel:
  module:
    globals:
      export: [cart, checkoutState]

dartvel:
  modules:
    store:
      globals:
        inherit: [auth, theme, currentTenant]
```

## What a module brings with it

Three things a module declares so the application that mounts it does not
have to repeat them, all in the module's own `pubspec.yaml`:

```yaml
dartvel:
  module:
    id: metaPixel
    surface: MetaPixel
    start: startMetaPixel
    csp:
      script-src: [https://connect.facebook.net]
      connect-src: [https://www.facebook.com]
```

- **`csp`** names the third-party origins the module's scripts need, by
  Content-Security-Policy directive. The build adds them to the page policy
  the application declares (`dartvel.security.pageCsp`): to the directive it
  has, or to a new one started from what `default-src` allowed. A directive
  the policy leaves unrestricted stays unrestricted, an application with no
  page policy is sent none, and a federated module adds nothing, since its
  pages are served under its own. Origins only: `'unsafe-inline'`, a bare
  scheme or `*` in a module's declaration is refused and nothing from that
  declaration is used.
- **`start`** names a top-level function in the module's main library,
  called with the registered `DVModule` in the client and in the server. A
  module that listens -- for page views, for another module's topic -- starts
  listening there, without the application remembering to call it. The main
  library is therefore one both processes can load: no Flutter import, and a
  conditional import for anything that needs a browser.
- **Settings** are the application's to give, at the mount:

  ```yaml
  dartvel:
    modules:
      metaPixel:
        package: dartvel_meta_pixel
        config:
          pixelId: "1234567890"
  ```

  They reach `DV.Modules.<id>.config['config']`. A mount is compiled into
  the client, so a setting is never a secret; a module reads secrets from
  the server's environment by name.

**Page views are the framework's to report.** The page shell says which page
is on screen -- the first page, each route change, a page pushed over another
and the one uncovered when it is popped -- through `DVPageViews` in
`dartvel_core`, and a module that measures them listens. No page calls
anything, and a page drawn on Studio's canvas is not a view. A page is
counted once: where a vendor's tag counts the page it loads on by itself
(Google's does, whatever the page configures), the module leaves that page
to the tag and reports route changes after it, at the page's own address
rather than the address bar's, which the router may not have updated yet.

**Modules talk through topics, not imports.** `DV.Modules.publish(topic,
payload)` hands a payload to every subscriber and `DV.Modules.subscribe(topic,
listener)` hears it. A store module that confirms a payment publishes
`commerce.purchase`; whichever analytics modules the application mounted
report it; mount none and the publish reaches nobody. A payload is plain data
-- maps, lists, strings, numbers -- so neither side needs the other's types,
and a topic's name and shape are the publishing module's to document. A
synchronous subscriber has run by the time `publish` returns, so a publisher
may pass a map round to be filled in.

**A carried operation can read its request.** An operation declared
`{ compat: backend }` runs on the backend with the server's authority, and
`DVModuleRpc.request` is the request it arrived on, for one that must pass on
the caller's user agent and address. A module mounted as a dependency
(`package:`) has its carried operations served like one mounted from a path.

## What a module may be made of

The sections above describe a module written in Dart. A module is also the unit
that carries capability from outside Dart into the application: a native SDK, a
browser component, a WASM artifact, a described API. Those arrive through
*Module Sources*, and the only thing a parent sees is what it already saw — a
module, mounted, reached through `DV.Modules.<id>`.

This is the whole of the composition rule, and it is worth stating plainly
because the alternative is what every other framework did: a module system for
first-party code and a plugin system for everything else, two registries, two
lifecycles, two trust models, and a permanent second-class tier for the code
that actually talks to the hardware.

**A module may contain zero, one, or several binding kinds, and the parent
cannot tell.** `DV.Modules.payments` looks the same whether it is Dart calling a
REST API, Dart over FFI into a Rust crate, or Dart over JNI into an Android AAR
with a Swift framework beside it. Origin is metadata, not type.

## Placement follows call sites, not source language

**Where a module's implementation ends up is decided by where the module is
called, never by what language it was written in.** A Rust crate is not a
backend thing. The same crate ships as a `.so` or `.a` linked into an Android or
Linux client, as an `.xcframework` on Apple targets, as a static library inside
the Rust backend binary, and as `.wasm` in the web client — one source, four
carriers, chosen by the environments the call sites are in. The same is true of
every other kind: a Node package can be a backend process, an embedded runtime
in a client artifact, or Node compiled to WASM in the browser.

A rule that sent native libraries to the backend and browser SDKs to the client
would make the deployment modes decide capability, which is backwards: the
deployment modes decide where *code* runs, and the module graph then arranges
for the capability to exist there.

The deployment modes are unchanged — `embedded`, `split-backend`, `federated`,
`backend-only` — and no `native-wrapper` mode is introduced.

## The placement matrix

Every kind of source reaches every platform Dartvel builds for. What differs
is the carrier: the form the same source takes where it runs. The table is
the contract `dartvel add` generates against. The build picks the first
carrier in a cell that it can produce for the target, and reports the one it
chose.

| Source | Android / iOS | Desktop (Linux, macOS, Windows) | Web | Backend |
|---|---|---|---|---|
| Dart package, pure | the package | the package | the package | the package |
| Dart package needing `dart:io` | the package | the package | backend over RPC | the package |
| npm | embedded Node (nodejs-mobile) | bundled Node binary | ES `import()`; Node compiled to WASM when it needs Node APIs | Node |
| C / C++ | FFI (`.so`, `.a`, `.xcframework`) | FFI (`.so`, `.dylib`, `.dll`) | WASM (clang `wasm32`, wasi-sdk or emscripten) | linked into the server, FFI |
| Rust | FFI (`.so`, `.a`, `.xcframework`) | FFI (`.so`, `.dylib`, `.dll`) | WASM (`wasm32-unknown-unknown`) | linked into the server, FFI |
| JVM (maven, jar) | JNI on Android; GraalVM native-image library on iOS | JNI into a bundled runtime (jlink), or a GraalVM native-image library | TeaVM or CheerpJ; else backend over RPC | JNI into a bundled runtime, or native-image |
| Swift, CocoaPods | Apple native on iOS; the Swift SDK for Android | Apple native on macOS; the Swift toolchain on Linux and Windows | SwiftWasm; else backend over RPC | the Swift toolchain |
| WASM | an embedded WASM runtime (wasmtime, wasm3) | an embedded WASM runtime | the browser's `WebAssembly` | Node's `WebAssembly`, or an embedded runtime |

Three rules make the table honest:

- **Backend over RPC is the carrier of last resort, and it is generated.**
  Where a source cannot run in the calling environment but can on the
  backend, the operation is declared `{ compat: backend }` and the module
  generates both halves: a client carrier that sends the call to the
  application's own backend, and a route there that decodes the arguments,
  runs the real implementation and returns the result. The call site does
  not change. The route is refused unless the application names a `backendPolicy:` for the module
  -- a `DVPolicies` name, or `public` said out loud -- because the backend
  runs the operation with the server's authority, not the caller's.
- **Refusal is the last resort, and it names what blocks it.** A module is
  refused on a platform only where no carrier in its cell can be produced
  and no backend is reachable, and the refusal names the exact API that
  blocks it (`UIKit`, `android.content.Context`), never just the platform.
- **`--elsewhere` is still an opt-out**, for an application that would
  rather a call fail than cross to the backend.

A cell the build cannot yet produce is reported as that cell, not as the
source being unsupported. Which cells are built is recorded in
`docs/spec-status.json` under Module Sources.

## Compatibility, degradation, and nothing in between

For every environment a module is actually called from, the build produces
exactly one of four outcomes, and the module declares which:

| Outcome | Meaning |
|---|---|
| `real` | a carrier exists for this target and environment; the implementation ships |
| `compat` | no direct carrier, but Dartvel generates a working path — a different carrier, or a call across to the environment that has one |
| `noop` | deliberately does nothing here, returning a declared value |
| `unavailable` | throws a typed failure naming the module, the operation and the environment |

```yaml
dartvel:
  module:
    id: scanner
    targets: [android, ios, web]
    operations:
      scan:
        android: real
        ios: real
        web: { compat: backend }     # web client calls the backend implementation
      laserPower:
        android: real
        default: unavailable
      telemetry:
        default: noop
```

There is no fifth outcome and no default. A module called from an environment it
says nothing about fails to build (`DV-MODULE-014`), which is the rule that keeps
`compat` honest: a framework that silently invents a fallback is a framework that
turns a missing capability into a wrong answer. `unavailable` is a perfectly good
declaration — it throws where it is called, at a named operation, rather than
returning a plausible zero.

**`compat` is generated, not hand-written.** It is Dartvel's job to build the
path — compiling the crate to WASM for the web, embedding the runtime in the
client, or routing the call to the environment that has the real implementation
and back. Where it cannot, the module says `noop` or `unavailable` and the
developer knows at build time rather than in a crash report.

## Ambient requirements

A class of SDK is not a call surface at all: it is a runtime that wants
app-lifecycle hooks, an entry in the app delegate or `Application` class,
background execution, push registration, and its own persistent state. Firebase
is the archetype and it is not alone, and pretending generation covers these
would be the most damaging overclaim available — the SDKs in this class are the
well-known ones, and a first impression is formed on exactly those.

A module declares what it needs ambiently, and Dartvel wires each into a surface
it already owns:

```yaml
dartvel:
  module:
    ambient:
      lifecycle: [didFinishLaunching, didEnterBackground]
      background: [fetch, processing]
      push: true
      nativeState: true
```

`lifecycle` goes to *Lifecycle Signals*, `background` to *Queues, Jobs, and
Signals*, `push` to *Mail and Notifications*, and the target entry points are
generated. An ambient requirement a target cannot satisfy is `DV-MODULE-020`
rather than a runtime surprise. The hardest of these still need a hand-written
official recipe with real native glue, and that is what a small official set is
for.

## Tree-shaking decides what ships

A module never called is not bundled anywhere — not its Dart surface, not its
native artifacts, not any runtime it would have needed. A module called only from
backend functions ships only into the backend; called only from pages, only into
the client; called from both, into both, each with its own carrier. This is the
usage-driven bundling rule *Adoption* already states, resolved per environment
instead of per project, and it is why adding a module with a heavy native
implementation costs a web build nothing until a web page calls it.

---

# Module Sources

Stability: `Contract` · Status: `Partial`

A framework's ecosystem is not the packages written for it. It is the
capabilities an application can reach. Every capability a product needs — a
payment processor, a map renderer, a barcode scanner, a video codec, a partner's
API — already exists, and it exists as a Swift package, a Maven artifact, a
crate, a WASM binary, a browser SDK or an OpenAPI document. A framework that
requires each of those to be rewritten as a first-party package before it can be
used has an ecosystem problem that no amount of first-party packages will fix.

Dartvel's answer is that all of them are **module sources**, one command resolves
any of them, and what comes back is always a module.

```bash
dartvel add stripe                                  # official
dartvel add ../store                                # local Dartvel project
dartvel add github:company/store                    # remote Dartvel project
dartvel add swift:github.com/vendor/scanner-ios     # Swift package
dartvel add maven:com.vendor:scanner@4.2.0          # Maven artifact
dartvel add cargo:image                             # Rust crate
dartvel add npm:@vendor/device-sdk                  # browser or Node package
dartvel add ./vendor_sdk                            # local foreign source
dartvel add openapi:https://api.vendor.com/openapi.json
dartvel add graphql:https://api.vendor.com/schema.graphql
dartvel add grpc:./proto/service.proto
dartvel add wasm:./engine.wasm
```

The result at the application level is the same in every case:

```dart
DV.Modules.scanner.scan()
DV.Modules.stripe.createCheckout(amount: 500, currency: 'usd')
```

## What `dartvel add` is for

`dartvel add` installs anything that **contributes to the project graph** —
routes, models, backend functions, native artifacts, capabilities, store
permissions, build-target requirements. `dart pub add` installs anything that
does not. A date formatter contributes nothing to the graph and stays an
ordinary Dart dependency; it does not become a module, and pretending it did
would turn the module list into the dependency list.

That is the test, and it is mechanical: if resolving the source changes what
`dartvel inspect --json` prints, it is a module.

## An existing Dartvel project is used, never wrapped

A source that is already a Dartvel project — a `pubspec.yaml` with a `dartvel:`
key — is mounted directly. No wrapper is generated, no indirection is
introduced, and `DV.Modules.<id>` is its own surface. Generating a wrapper
around a module that is already a module would add a layer whose only function
is to be traversed.

This is also what makes the symmetry in *Modules* usable in practice: a
top-level application can be added as a module, a module can be run as a
top-level application, and `dartvel add ../store` is how the first of those
happens.

## A foreign source becomes a full module

Anything else is resolved into a generated Dartvel module: a normal Dart package
with a `pubspec.yaml`, a `dartvel: module:` block, a public Dart surface,
`native/` implementations for the targets it supports, generated tests and
generated documentation. It obeys the same project contract as a hand-written
module, because it is one.

## Source detection

A source is identified by an explicit scheme (`maven:`, `cargo:`, `swift:`,
`npm:`, `openapi:`, `graphql:`, `grpc:`, `wasm:`, `github:`) or, for a local
path, by inspection:

| Found | Read as | Mechanism |
|---|---|---|
| `pubspec.yaml` with `dartvel:` | Dartvel project | used directly |
| `Package.swift`, `.framework`, `.xcframework` | Apple | FFI |
| `build.gradle`, `pom.xml`, `.jar`, `.aar` | JVM | JNI |
| `Cargo.toml`, `.rs` | Rust | FFI, or WASM by target |
| `.h`, `.hpp`, `CMakeLists.txt` | C/C++ | FFI |
| `.wasm` | WASM | WASM |
| `package.json` | npm | inspected — web or Node |
| `openapi.{json,yaml}`, `schema.graphql`, `.proto` | described API | pure Dart |

Detection is a proposal, not a verdict: `dartvel add --dry-run` prints what was
detected and what will be generated, and `--target` and `--as` override it. A
source that matches nothing is `DV-MODULE-009`, which names what was found
rather than reporting failure.

An npm source is inspected rather than assumed. A package exposing
browser-compatible functionality gets a web binding; one that genuinely requires
Node gets a Node binding; one exposing both may produce a single module with a
web implementation on the client and a Node implementation on the backend.

## Described APIs are sources, not bindings

OpenAPI, GraphQL and gRPC produce **pure Dart modules**. There is no foreign
runtime, no native artifact and no binding of any kind — a described API is
generated into typed calls over `DV.Http`, with the host declared under
`dartvel: http: hosts:` so that retries, timeouts, circuit breaking and secret
resolution are the ones the specification already defines.

```yaml
dartvel:
  http:
    hosts:
      vendorErp:
        baseUrl: https://api.vendor.com
        auth: { bearer: VENDOR_ERP_KEY }
        retries: { attempts: 3, backoff: exponential, jitter: true }
```

```dart
final order = await DV.Modules.vendorErp.getOrder(id: '1024');
```

A described API acquires a binding only when its chosen implementation
separately requires a foreign runtime — a vendor gRPC library with no Dart
implementation, say — and that is a property of the implementation, not of the
schema.

## Prefer the lowest-cost carrier, per environment

A source usually has more than one way into a given environment, and the
resolver takes the one adding the least runtime **for that environment** — the
choice is made once per environment the module is called from, not once per
module:

```text
pure Dart  →  described protocol/API  →  native link (FFI/JNI)  →  WASM
           →  embedded foreign runtime  →  out-of-process runtime
```

A Rust crate called from an Android client takes the native link; the same crate
called from the web takes WASM; a vendor who publishes an npm wrapper around a
REST API has not created a reason to carry a Node runtime anywhere, because the
described-API path is three rungs cheaper. Taking a costlier carrier when a
cheaper one reaches the same environment is `DV-MODULE-012`, a warning that names
both carriers and is silenced by declaring the choice at the mount point — a
warning rather than an error because "cheaper" is measured in bundle size and
operational surface, and there are real reasons to pay more.

## Registration and resolution

Modules are registered where modules are already registered — under `dartvel:
modules:` in `pubspec.yaml`. There is no second manifest file.

```yaml
dartvel:
  modules:
    scanner:
      source: maven:com.vendor:scanner@4.2.0
      targets: [android]
      grant:
        nativeBindings: true
        storePermissions: [android.permission.CAMERA]
```

Resolution is reproducible. Every source is pinned in `dartvel.module.lock` with
its `sourceDigest`, its `wrapperHash` and the generator version that produced it;
see *Module Distribution and Trust*. A resolution that produces a different
`wrapperHash` from the same pinned inputs fails the build.

## Transitive dependencies are not modules

A module's own dependencies are its own business. If `scanner` depends on three
Maven artifacts, the application has one module, not four. The public module
graph represents **application capabilities**; the internal dependency graph
represents packages, and they are different graphs for the same reason a
product's feature list is not its `package-lock.json`.

## Generation pipeline

```text
 1  resolve the canonical source and version
 2  fetch and verify integrity against the pin
 3  detect source and runtime type
 4  inspect the public surface
 5  determine target support
 6  derive capabilities and store permissions
 7  choose interop mechanisms (lowest-cost first)
 8  build the internal binding graph, if any is needed
 9  normalize the Dart API
10  generate the module: surface, native/, config, tests, documentation
11  compute wrapperHash and write the lock entry
12  register the module and validate it against the parent's targets
13  regenerate dartvel_client
```

Stages 1–11 are pure: same inputs, same bytes, on any machine. Stages 12–13 are
the existing generator doing what it already does.

**One generator.** `dartvel add` runs the same compiler pipeline as the rest of
the CLI. No new `build_runner` path is introduced, and the same resolver serves
the CLI, Studio, CI, Cloud and the AI surfaces — a second implementation is a
second set of wrappers that agree until they do not.

## AI is advisory

The AI surfaces may suggest a source, explain a generated surface, or draft the
composition module that wraps one. They do not generate the wrapper. A wrapper
whose bytes depend on a model's sampling is not deterministic, and determinism is
the property this whole section rests on.

## Official modules and recipes

Dartvel maintains a set of official modules for common capabilities, published to
pub.dev like any other. An official module is a normal module with no privileged
status; what it has is a maintained **recipe** — the pinned source, the
normalization decisions, the target mapping and the tests — so that `dartvel add
stripe` resolves to a reviewed result rather than a fresh inspection of a
vendor's SDK.

Recipes are distributable. A team that solved a vendor SDK once publishes the
recipe, and the next team's `dartvel add` uses it. One official module may
resolve several platform sources behind one Dart surface, and a module that
starts single-platform may gain implementations later without its surface
changing.

The official modules written by hand rather than generated from a recipe are
the **first-party modules**. They live in the repository's `modules/` folder,
one package each, are versioned and published with the framework, and are
added by name:

```bash
dartvel add meta-pixel          # DV.Modules.metaPixel
dartvel add google-analytics    # DV.Modules.googleAnalytics
dartvel add woocommerce         # DV.Modules.woocommerce
```

`dartvel add <name>` writes a hosted dependency at the CLI's own version and
a `package:` mount, with `backendPolicy: public` where the module carries
operations to the backend. A directory of that name beside the project is the
source instead: what is on disk was put there by whoever is asking. The names
are a catalogue in the CLI, and a test fails when the catalogue and the
folder disagree.

| Module | What it is |
|---|---|
| `dartvel_meta_pixel` | Meta Pixel in the browser and the Conversions API from the backend, de-duplicated by event id |
| `dartvel_google_analytics` | Google Analytics 4: gtag in the browser, the Measurement Protocol from the backend and devices |
| `dartvel_woocommerce` | A typed WooCommerce REST API v3 client for the backend, and checkout through the store's own payment gateways |

A first-party module obeys rules a generated one cannot be held to: it does
nothing and throws nothing when unconfigured; a third party's script or
endpoint failing never fails a page or an order; where the application
declares a consent policy nothing is sent before the module's category is
granted; and a secret is read from the server's environment by name and
appears in no client bundle, log line or error message.

**A component library is a module**, declared with `exports: components:`, which
is what makes the module system Dartvel's component registry as well as its
capability registry. Exported components appear in Studio's builder palette and
in the generated client like any other module surface — no new concept and no
second registry.

```yaml
dartvel:
  module:
    exports:
      components: [DataTable, Combobox, DateRangePicker]
```

## Updates and compatibility

`dartvel add --refresh <id>` re-resolves a pinned source and prints the diff
before writing it: surface changes, new or removed operations, changed target
support, new capabilities, new store permissions. A refresh that would add a
capability the parent has not granted stops (`DV-MODULE-003`, as *Module
Distribution and Trust* specifies). A refresh that removes an operation the
application calls is a build error naming the call sites.

## Unused implementations do not ship

Bundling is decided per environment by call sites, as *Modules* specifies: a
module nothing calls ships nowhere, and a module called on one side ships only
there. A project whose web build calls no Node-carried module carries no Node
runtime in the web build even if its backend does. Implementation selection is
build-time wherever it can be.

## Diagnostics

| Code | Reason | Level |
|---|---|---|
| `DV-MODULE-009` | a source could not be detected; what was found is named | `error` |
| `DV-MODULE-010` | a source resolved but exposes no usable public surface | `error` |
| `DV-MODULE-011` | two modules claim the same id | build `error` |
| `DV-MODULE-012` | a costlier carrier was chosen where a cheaper one reaches the same environment | `warning` |
| `DV-MODULE-013` | an operation is called where the module declares `unavailable` and the call site is statically reachable | build `error` |
| `DV-MODULE-014` | a module is called from a target or environment it declares nothing for | build `error` |
| `DV-MODULE-015` | a refresh changes the surface in a way that breaks call sites | build `error` |
| `DV-MODULE-016` | a generated wrapper was hand-edited; changes will be lost | `warning` |
| `DV-MODULE-017` | `compat` is declared but no compatibility path can be generated | build `error` |
| `DV-MODULE-020` | an ambient requirement cannot be satisfied on a declared target | build `error` |
| `DV-MODULE-021` | an operation is carried to the backend over RPC and the module names no `backendPolicy`; at run time, a call the backend does not carry | build `error` |

## Deliberately absent

- **`dartvel bind`.** There is no developer-facing binding command. Bindings are
  generated beneath modules; a command that exposed them would make them a
  concept developers manage.
- **A second registry.** pub.dev distributes modules. Foreign sources are
  resolved from their own ecosystems' registries, which Dartvel does not mirror.
- **React, React Native, JSX or component hosting** as an interoperability
  strategy. Web interop uses web standards: DOM, Custom Elements, Web Components,
  `dart:js_interop`. Dartvel does not use Angular or Svelte either, and does not
  say so anywhere else.
- **A new `DV.*` namespace for foreign capability.** `DV.Modules.<id>` and the
  existing subsystems. A module may register an adapter into `DV.Auth`,
  `DV.Billing` or `DV.Notifications`; it may not invent a peer of them. This is
  the standing rule of the whole specification, not a new one.
- **Auditing a vendor's SDK.** Dartvel pins and generates; it does not vouch.
- **Hand-patching generated wrappers.** Composition instead — and no `dartvel
  eject`, here or anywhere.

---

# Native Binding Graph

Stability: `Draft` · Status: `Partial`

**This section describes internal machinery.** Nothing here is a public API. It
is specified because generated output must be inspectable to be trustworthy, and
because the choice of exactly five binding kinds is a decision worth recording
rather than discovering later from the code.

Modules answer *what* an application can do. Bindings answer *how* the call gets
there. `DVBindingGraph` is internal; a parent application never names a binding,
and `dartvel inspect bindings --json` is a diagnostic surface, not a contract.

## Five kinds, and no more

| Kind | Boundary |
|---|---|
| `DVFfiBinding` | the C ABI — generated with ffigen |
| `DVJniBinding` | the JVM — generated with jnigen |
| `DVWebBinding` | the browser — `dart:js_interop`, DOM, Custom Elements |
| `DVWasmBinding` | a WebAssembly instance |
| `DVNodeJsBinding` | a Node.js runtime |

Never Flutter platform channels.

**Binding kind, source language and target are three separate dimensions**, and
collapsing them is the mistake this taxonomy exists to avoid. Swift,
Objective-C, C++ and Rust all reach Dart across the C ABI, so all four are
`DVFfiBinding` — there is no `DVSwiftBinding`, no `DVRustBinding`, no
`DVAppleBinding`, no `DVWindowsBinding`, no `DVLinuxBinding`. A per-language or
per-platform binding class would multiply the machinery by the cross product of
two dimensions that do not vary independently.

Android is the case that proves the taxonomy rather than breaking it: an Android
module may carry both a JNI binding to a Kotlin SDK and an FFI binding to an NDK
library, in one module, on one target.

## Carriers: the fourth dimension

A binding kind says how a call crosses. A **carrier** says how the implementation
got to the place the call is crossing *in* — and it is a separate dimension from
the other three, because one source reaches different environments by different
means.

| Source | Client, native target | Client, web | Backend |
|---|---|---|---|
| Rust crate | `.so` / `.a` / `.xcframework`, FFI | `.wasm`, WASM binding | static library in the backend binary, or FFI |
| C/C++ | shared or static library, FFI | `.wasm` via Emscripten, WASM binding | linked into the backend, FFI |
| Swift / Obj-C | `.xcframework`, FFI | `compat` or `unavailable` | `unavailable` on non-Apple hosts |
| JVM (Maven, `.aar`) | JNI on Android | `compat` or `unavailable` | JNI where a JVM is present, else `compat: backend` |
| Browser SDK | embedded web view, or `compat` | web binding, direct | `compat` or `unavailable` |
| Node package | embedded Node runtime, or Node-on-WASM | Node-on-WASM | process, or in-process runtime |
| WASM artifact | WASM runtime in the client | the browser's own | WASM runtime in the backend |
| Described API | Dart over `DV.Http` | the same | the same |

Two things follow. **A language does not imply a location** — every row above
spans all three columns or declares why it cannot. And **a cell that cannot be
filled is declared, not hidden**: it becomes the `compat`, `noop` or
`unavailable` the module states per environment, and `unavailable` throws with
the module id, the operation and the environment in the message rather than
returning something that looks like an answer.

**The web WASM carrier is real and is not free.** dart2wasm has no Wasm-to-Wasm
interop, so a Dart-Wasm application calling a Rust-Wasm module routes through JS
glue, and Flutter's own tooling treats Wasm↔JS interop in hot functions as a
performance defect. That is an argument for coarse-grained module surfaces on
web specifically: one call that does a lot, never a call per item.

Carrier selection is build-time, recorded in the project graph's `bindings`
nodes, and printed by `dartvel add --dry-run` before anything is written. A
triple of kind, target and environment with no carrier and no declared
degradation is `DV-BIND-007`.

## Why JNI is its own kind

jnigen can be implemented over FFI, so the question is fair. It stays separate
because it does not model the same thing: a JVM object has a lifecycle, local and
global references, a thread attachment, and a garbage collector Dart does not
control. Folding that into `DVFfiBinding` would put JVM reference semantics into
the one binding kind whose whole appeal is that it has none.

The name is `DVJniBinding` rather than `DVJvmBinding` because JNI is the boundary
being crossed. A future non-JNI JVM boundary would be a different kind, not a
renaming of this one.

## Per-kind semantics

These are the rules a generator must implement, and each one is a place a
hand-written integration usually gets it wrong.

**Async.** A foreign callback, completion handler, future, promise or listener is
converted to a Dart `Future` or `Stream` at the boundary. A callback that may
fire more than once is a `Stream`; one that fires at most once is a `Future`; a
callback with no arity guarantee the generator can determine is `DV-BIND-004`
rather than a guess. Calls arriving on a foreign thread are marshalled to the
Dart isolate.

**Errors.** A foreign error becomes a typed Dart exception carrying the module
id, the operation, the binding kind and the original error. An error that crosses
a boundary and loses its origin is an error a developer debugs twice.

**Memory ownership.** Every pointer, buffer and handle crossing an FFI or WASM
boundary is annotated `owned`, `borrowed`, `shared`, `weak`, `pinned`,
`dartManaged` or `foreignManaged`. **Ambiguous ownership is a generation error
(`DV-BIND-003`), never a default.** A generator that guesses produces a
use-after-free that appears under load on one platform, and no diagnostic
anywhere in this specification is worth more than that one.

**JNI references.** Local versus global reference lifetime, thread attachment and
detachment, and the reference table's bounds are tracked explicitly.

**Web lifecycle.** Element attachment and detachment, event listener removal, and
the disposal of anything registered on `window` or `document`.

**WASM memory.** Instance lifetime, linear memory growth, and the boundary
between host and guest allocations.

**Node.js lifecycle.** Whichever carrier it arrives by: start, health, restart
and shutdown, and the backpressure of the channel to it. Out of process that is a
supervised child; in process it is a runtime with its own event loop that must
not block the isolate; on WASM it is a module instance with the memory rules
above. The three differ enough that the generated lifecycle is per carrier, not
per kind.

## Native views

A native view belongs to the module that provides it, and is exposed through the
module's surface rather than through a platform-view API the application composes
itself. Flutter remains the default renderer; a native view is a deliberate
exception a module owns.

## Diagnostics

| Code | Reason | Level |
|---|---|---|
| `DV-BIND-001` | a source's surface cannot be expressed across the chosen boundary | build `error` |
| `DV-BIND-002` | generation is non-deterministic: two runs differ on the same input | build `error` |
| `DV-BIND-003` | memory ownership is ambiguous for a value crossing a boundary | build `error` |
| `DV-BIND-004` | a foreign callback's arity cannot be determined | build `error` |
| `DV-BIND-005` | a binding kind is unavailable on a declared target | build `error` |
| `DV-BIND-006` | a JNI reference escapes its thread attachment | `error` |
| `DV-BIND-007` | no carrier exists for a kind/target/environment triple and none is declared | build `error` |
| `DV-BIND-008` | a generated `compat` path crosses an environment boundary the deployment mode does not provide | build `error` |

## Deliberately absent

- **Flutter platform channels.** Generated FFI/JNI only, everywhere.
- **A public `DV.Bindings` namespace.** Internal means internal.
- **Per-language or per-platform binding classes.** Three dimensions, five kinds.
- **A runtime binding registry.** Implementation selection is build-time wherever
  it can be.

---

# Module Health

Stability: `Draft` · Status: `Designed`

Generation makes the *first* version of a module nearly free. It does nothing
about the fiftieth. pub.dev's real value was never that a package for Stripe
exists; it is that somebody is keeping it working against the next iOS release.
A framework that generates wrappers owns that burden for every official recipe,
and a stale official recipe is worse than no recipe at all, because it carries
the implication of maintenance.

The architecture makes this better than the hand-written case rather than worse,
for a specific reason: a hand-written plugin needs a human every time upstream
moves; a recipe needs a human only when **regeneration fails**. Determinism plus
generated tests turns maintenance from O(dependencies) into O(breakages), which
is a different order of problem. This section is how that loop is made
mechanical.

## Watched upstreams

A recipe declares what it watches:

```yaml
dartvel:
  module:
    upstream:
      source: maven:com.stripe:stripe-android
      track: ^21.0.0
      schedule: weekly
```

Dartvel CI re-resolves every watched recipe on schedule, regenerates, runs the
generated tests on every declared target, and records the outcome. A pass
publishes a new recipe version. A failure opens an issue against the recipe and
marks it degraded — **it does not quietly keep serving the old one as current**,
which is the failure mode this exists to prevent.

Three consequences, stated as policy rather than left implicit:

- **The official recipe set stays deliberately small and is published as a
  list.** A promise to maintain fifty recipes is keepable; a promise to maintain
  the ecosystem is not, and the second is what an unbounded official set quietly
  becomes.
- **Community recipes are first-class and unmaintained by Dartvel.** The long
  tail is distributed, not owned, and its health is reported rather than
  guaranteed.
- **A degraded recipe is visible at `dartvel add` time**, before a team depends
  on it, not discovered six months later.

## Health is mechanical, never an opinion

*Module Distribution and Trust* deliberately has no ratings or reviews, and that
is right: judgement is the ecosystem's. But integrity is not quality, and someone
choosing between three scanner SDKs gets nothing from a digest. Scheduled
regeneration produces genuinely mechanical signals as a by-product:

| Signal | Derived from |
|---|---|
| recipe health | the last scheduled regeneration: `current`, `upstream ahead`, `degraded` |
| target coverage | declared targets, and which resolve to `real` rather than `compat`/`noop`/`unavailable` |
| generated test results | per target, from the last regeneration |
| capability stability | whether the capability set has grown across recent versions |
| upstream cadence | time since the source's last release |

```bash
dartvel modules health            # every module in the project
dartvel modules health <id> --json
```

None of these is an opinion, none can be gamed by popularity, and all of them are
things a team actually wants to know. Studio's module detail screen shows them;
`dartvel add --dry-run` shows them before installation. The ban on stars and
reviews stands.

## Outbound: a module is consumable from outside Dartvel

Everything above is inbound. A large polyglot organization trials a new stack one
capability at a time, consumed by what it already runs, and a module that cannot
be called from a Kotlin service or a React front end cannot be trialled that way.

```bash
dartvel modules export <id> --openapi    # the module's backend surface
dartvel modules export <id> --wasm       # pure-Dart modules, for any WASM host
```

The OpenAPI document is generated from the module's backend functions and their
types — the same project-graph nodes the generated client comes from, so the two
cannot drift. A pure-Dart module additionally compiles to a WASM artifact with a
declared interface.

The boundary, stated plainly: **backend capability exports; UI does not.** A
Dartvel page is not consumable from React and no amount of generation makes it
so.

## Diagnostics

| Code | Reason | Level |
|---|---|---|
| `DV-MODULE-018` | a watched upstream has a newer version within `track` | `info` |
| `DV-MODULE-019` | scheduled regeneration failed; the recipe is degraded | `warning` at `add`, `error` in recipe CI |

## Deliberately absent

- **Stars, reviews and download counts.** Judgement belongs to the ecosystem;
  what is published here is derived from a regeneration that either passed or did
  not.
- **Vendor endorsement.** A recipe published by a verified pub.dev publisher on
  the vendor's own domain is displayed as such, and the generated tests plus a
  conformance suite are something a vendor can run in their own CI. Whether any
  vendor says yes is business development, not specification.
- **The parts an ecosystem has to earn.** Install base, hiring pool and running
  infrastructure arrive with users and time. Supply is closed by *Module
  Sources*; maintenance and signal are closed here; the rest is not a mechanism.

---

# Module Distribution and Trust

Stability: `Draft` · Status: `Partial`

Modules are specified as units of composition and not as units of
distribution. A module contributes backend functions, native bindings and raw
SQL to the application that mounts it, which makes mounting one an act of
trust — and the trust model has to exist before the marketplace does, not
after the first incident.

## Publishing

Modules are published to pub.dev like any Dart package. `dartvel modules
publish` runs the ordinary publish and attaches a manifest: the module's
version, the Dartvel range it supports, and the **complete list of
capabilities it uses**.

```yaml
dartvel:
  module:
    capabilities:
      secrets: [STRIPE_KEY]
      rawSql: true
      egress: ['api.stripe.com']
```

The manifest is not a promise the module makes about itself. `dartvel modules
publish` derives the list from the code by the same reachability analysis
Secrets and Environments uses, and refuses to publish when the declaration and
the code disagree — in either direction. A capability declared and never used
is as wrong as one used and never declared: it asks a parent to grant
something for no reason, and least privilege only works if the ask is accurate
(`DV-MODULE-007`).

## Granting at the mount point

A module mounted with no grants has no capabilities. Ordinary work — models,
pages, backend functions, queues, the generated client — needs none; what
needs a grant is the small set of surfaces that can reach past the module's
own boundary.

```yaml
dartvel:
  modules:
    payments:
      package: acme_payments
      grant:
        secrets: [STRIPE_KEY]
        egress: ['api.stripe.com']
```

An ungranted use is a **build error where it is resolvable** and a typed
runtime failure where it is not (`DV-MODULE-001`, `DV-MODULE-002`). It is
never a silent no-op, and never an exception that reads like a bug in the
module: the failure says the parent did not grant the capability and names
both.

What the build can resolve is wider than a literal at the call. A secret
named by a `const String` the module declares once, or by a choice between
two, resolves. So does a secret read inside a **library-private helper**
whose one `String` parameter is the name it reads
(`String? _read(String name) => const DVSecrets().maybeGet(name);`): Dart
privacy is per library, so every call is in that library's files, and when
each passes a name the build can read, those are the names the helper reads.
A public helper is not followed, because any package, another module among
them, could hand it a name this module was granted; nor is a tear-off of the
helper, a call with a runtime name, or a helper that assigns or shadows its
parameter. A framework transport that fixes its own destinations names them:
`DVBilling.transportFor(<provider>)` reaches the provider's API hosts and
nothing else, so it is a use of those hosts, and a provider chosen at runtime
is unresolved egress.

`DV-MODULE-002` is not built, and is not the fallback for what the build
cannot read. A runtime check has to know which module's code asked, and a
running process cannot say so soundly: a parent calls a module's libraries
directly, from its own zone, and a stack frame names its library only in
builds that keep frame names, which `--obfuscate`, `--split-debug-info` and
the web do not. A check that cannot tell who is asking either refuses the
parent or admits the module, so an unresolvable use is refused at build time
instead, and the refusal says how to make it resolvable.

| Capability | What it covers |
|---|---|
| `secrets` | named secrets, not the namespace — a grant lists the keys |
| `rawSql` | raw statements; generated queries need no grant |
| `nativeBindings` | FFI and JNI registration |
| `egress` | outbound network, **per domain** |
| `filesystem` | a named root, not the disk |
| `cron` | scheduled work in the parent's scheduler |
| `nodejs` | a Node.js runtime in the deployment — see *Module Sources* |
| `wasmRuntime` | a WASM runtime outside the browser's own |
| `storePermissions` | OS permissions the module's native artifacts require |

**Egress is per domain, and that is the decision the rest depends on.** A
single `network: true` capability makes every other grant decorative: a module
that can read a tenant's rows and reach any host it likes needs no other
permission to be a data breach. Per domain is enforceable because Dartvel
generates or owns every call a module is meant to make — the generated
clients, the provider adapters, the fetches a backend function declares. A
module that opens its own socket or `HttpClient` instead is refused at build
time (`DV-MODULE-008`) by the same analysis that derives the manifest.

## What pub.dev does, and what Dartvel has to do itself

pub.dev is the distribution channel and not the trust anchor, and it is worth
being exact about the division, because assuming the registry enforces more
than it does is how this goes wrong:

- **pub.dev provides** package identity, immutable versions, and verified
  publishers tied to a domain.
- **pub.dev does not** know what a Dartvel capability is, cannot tell that a
  module declaring `egress: ['api.stripe.com']` also opens a socket elsewhere,
  and will not fail an install over any of it.

So the enforcement is Dartvel's. The manifest is checked against the code at
build, the grant is checked at mount, and the module lockfile pins what was
resolved:

```yaml
# dartvel.module.lock
acme_payments:
  version: 2.1.0
  sha256: 9f2c...
  publisher: acme.example
  capabilities: [secrets, egress]
```

## Signing, without Dartvel becoming a certificate authority

**Dartvel runs no key server and issues no certificates.** A module is signed
by its publisher, and the trust anchor is the publisher identity pub.dev
already verifies. On first resolution the publisher, the key and the archive
digest are pinned into the lockfile; every resolution after that compares
against the pin.

- A digest that does not match the lockfile is a build error
  (`DV-MODULE-004`) — the same discipline the rest of the toolchain applies to
  a downloaded engine.
- A **publisher or signing key that changes** for a module already pinned is a
  build error too (`DV-MODULE-005`), and the fix is an explicit re-pin rather
  than a flag. Package takeover is how supply-chain attacks in every other
  ecosystem have actually happened, and it looks exactly like a routine
  upgrade until somebody is made to look.

Trust on first use, pinned afterwards, is a weaker guarantee than a PKI and a
much stronger one than nothing. It is also the one Dartvel can actually
operate: a framework that issued certificates would have to run key custody,
revocation and recovery for every publisher, and would do all three badly.

## Capability drift

`dartvel doctor --modules` verifies every pin, compares the installed
manifest against the granted one, and reports a module that has grown a
capability since the grant (`DV-MODULE-003`). A module that wanted
`egress: ['api.stripe.com']` in 2.1.0 and wants `rawSql` in 2.2.0 does not
get it by being upgraded; the parent grants it again, deliberately, or stays
on 2.1.0.

This is the check that makes the rest of the section worth having. A
capability list nobody compares between versions is a list that was accurate
once.

## Diagnostics

| Code | Reason | Level |
|---|---|---|
| `DV-MODULE-001` | a module uses a capability the parent did not grant | build `error` |
| `DV-MODULE-002` | the same, reached at runtime where the build could not resolve it | `error` |
| `DV-MODULE-003` | the installed module's capabilities differ from what was granted | build `error` |
| `DV-MODULE-004` | a module archive's digest does not match the lockfile | build `error` |
| `DV-MODULE-005` | a module's publisher or signing key changed since it was pinned | build `error` |
| `DV-MODULE-006` | egress to a domain outside the module's allowlist | `error` |
| `DV-MODULE-007` | a manifest declares a capability the code never uses | `warning` |
| `DV-MODULE-008` | a module opens its own socket or `HttpClient` instead of a generated call | build `error` |

## Foreign sources have no publisher

Publisher pinning works because pub.dev verifies a publisher against a domain.
A Maven coordinate, a crate, an `.xcframework` or an OpenAPI URL has no such
anchor, so the pin is the only thing there is, and it has to be stronger:

```yaml
# dartvel.module.lock
scanner:
  source: maven:com.vendor:scanner
  version: 4.2.0
  sourceDigest: sha256:3b1f...      # the fetched artifact
  wrapperHash: sha256:9e04...       # the generated module
  generator: 1.7.2
  resolvedFrom: https://repo1.maven.org/...
  targets: [android]
```

`sourceDigest` and `wrapperHash` are both pinned, and both are compared on every
resolution. A changed source digest is `DV-MODULE-004`, the same error a changed
pub.dev archive raises. A `wrapperHash` that changes when `sourceDigest` and
`generator` did not is `DV-BIND-002` — a generator non-determinism bug, not a
supply-chain event, and the distinction matters because the fixes are opposite.

An OpenAPI or GraphQL source fetched from a live URL is pinned to the fetched
document, not the URL. A schema that changed under a project is a reviewed
upgrade (`dartvel add --refresh`), never a silent regeneration.

## Deliberately absent

- **A Dartvel registry.** pub.dev is the registry. A second one would split
  the ecosystem and give Dartvel an availability problem it has no reason to
  own.
- **Verifying a foreign SDK's own contents.** Dartvel pins what it fetched and
  generates deterministically from it. It does not audit a vendor's binary, and
  claiming otherwise would be a security claim it cannot keep.
- **A certificate authority.** Covered above.
- **A `network: true` capability.** Per domain or not at all.
- **Runtime sandboxing.** Capabilities are enforced at the boundaries Dartvel
  generates. A module is Dart running in the application's isolate, and
  pretending otherwise would be a security claim the framework cannot keep.
- **A review or rating system.** Trust here is mechanical — signatures,
  digests, declared capabilities. Judgement about a module is the ecosystem's.

---

# Generated Model Pages

Stability: `Contract` · Status: `Partial`

Every model generates a semantic page for one record: `User.Page()`,
`Post.Page()`, `Product.Page()`. Default composition inspects the model's public
fields in this order:

```text
1. Featured image  2. Title  3. Main text content  4. Remaining text
5. Remaining media  6. Structured fields  7. Relationships  8. Generated actions
```

- **Featured image** — the first public image/media field, else the page begins
  with the title or primary text.
- **Web favicon** — a resized, compressed, content-hashed derivative of the
  featured image, cached, included in SSG output, and generated on demand for
  web-server rendering. Fallbacks: configured model favicon → module favicon →
  application favicon.
- **Application icons and web brand** — every web build generates favicon.png (32),
  apple-touch-icon.png (180) and the four manifest icons from `dartvel.pwa.icon`
  (or `assets/icon.png`); a project with no icon gets a monogram of its name in its
  accent colour and a build warning. The manifest name, short name, description and
  colours, and the page title, description and iOS app title, come from
  `dartvel.pwa` then `dartvel.seo`; Flutter template branding (its logo, the package
  name as a title, "A new Flutter project.", #0175C2) is never shipped, and template
  icons left in web/ are reported.
- **Android launcher icon** — `dartvel build android` (and `fireos`, APK and AAB)
  writes `mipmap-anydpi-v26/ic_launcher.xml` and `ic_launcher_round.xml` as an
  `<adaptive-icon>` beside the legacy mipmaps. Background:
  `dartvel.android.icon.background` (a colour, or an image drawn full bleed),
  else `dartvel.pwa.backgroundColor`, else `themeColor`, else white. Foreground:
  `dartvel.android.icon.foreground` as the whole 108dp layer, else the PWA icon
  scaled into the 66dp safe zone on transparent, at each density. Monochrome
  (Android 13 themed icons): `dartvel.android.icon.monochrome`, else the
  silhouette of an explicit foreground; a PWA icon alone gets none. A named
  layer that does not exist fails the build.
- **App icons, one config** — `dartvel.icon` (`image`, `background`, `foreground`,
  `monochrome`, `svg`) is read by every platform, with `dartvel.<platform>.icon`
  laid over it key by key; `image` is the app icon when `dartvel.pwa.icon` is not
  set. With no icon art anywhere (no `dartvel.icon.image`, `dartvel.pwa.icon`,
  `foreground` or `assets/icon.png`) every target gets the Dartvel logo: the
  brand badge as the app icon, the brand gradient and white D as the adaptive
  layers and monochrome, the badge SVG for Linux, and the badge on the splash;
  never Flutter's scaffold icon. Any key the project sets is laid over it. iOS: every size the app icon set lists, opaque; with layers, the background
  full bleed with the foreground on it. macOS: a full-bleed icon or the layers cut
  to Apple's 824/1024 rounded square with its margin and shadow; an icon drawn with
  its own shape is kept. Linux: hicolor PNGs at 16 to 512 and `svg` as scalable.
  Web: `favicon.ico` at 16, 32 and 48; with layers, maskable icons whose 80% safe
  zone holds the foreground's 66dp safe circle. Android TV: a home app gets a
  320x180 `drawable-xhdpi/dv_tv_banner.png` (background across it, icon in the
  middle) as its banner. tvOS: every image `AppIcon.brandassets` names (layered
  app icons with an opaque back and the icon on a transparent front; top shelf
  images). webOS: `meta/icon.png` 80x80 and `largeIcon.png` 130x130, named in
  `appinfo.json` with the app's title and `iconColor`. Tizen: the icon
  `tizen-manifest.xml` names, 512x512, or 512x423 for `--device-profile tv`.
  Written after the embedder's scaffold, before it packages. Not built: MSIX
  tiles (Dartvel builds no MSIX), a Studio preview.
- **Main content** — the largest text block, chosen from long-text metadata,
  declaration order, schema type, display priority, and actual non-empty length.
- Sensitive and hidden fields are excluded (see Sensitive Model Fields).

## Public pages by default

Every data model is also served at a route of its own, one page per record,
unless it opts out:

```dart
@DVModel()                            // /articles/hello-world
class _Article(final String slug, ...);

@DVModel()                            // /blog-posts/42
class _BlogPost(final String id, ...);

@DVModel(generatePages: false)  // no page
class _Invoice(...);
```

The route is the model's name, plural and kebab-case, then the record's
`slug`, else its `id`, else its first `String` field. It is derived, never
written out. That is the page's address, not the record's key: a record is
stored and found under its `id`, else its `slug`, else its first `String`
field, so `Course.find(course.id)` finds a course that also has a slug, and
the page at `/courses/:slug` looks the slug up on its own.

**Protected fields.** A `@DVModel.sensitiveField()`, and the field naming the
model's privacy `subject:` (`#authorId`, `DVSubject.field('authorId')`, the
column of `DVSubject.through`), are never on a generated page, and never in its
page data, head, Open Graph or structured data, crawler fallback text, the
static build or the sitemap. The one exception is the rendered page shown to a
viewer the model's `viewSensitive` policy admits:

```dart
@DVPolicy(Article)
class ArticlePolicy {
  bool view(DVSessionPrincipal? user, Article article) => article.published;
  bool viewSensitive(DVSessionPrincipal? user, Article article) =>
      user?.userId == article.authorId;
}
```

`viewSensitive` is separate from `view` on purpose: letting anybody read an
article is not letting anybody read its editor's notes. With no
`viewSensitive` policy nobody sees them. A field that is protected is never the
page's title, main content or featured image, whatever it is annotated as.

**Records a viewer may not read.** Before a record's page renders, the model's
`view` policy is asked about it. A refusal, a record whose `published` field is
false, and a record that does not exist all answer the same way -- 404, never
403 -- so a page cannot be used to learn that a record exists. With no `view`
policy a model's records are public, because a model that did not opt out has
said so. A policy that throws, or cannot be asked with the viewer and the
record, refuses.

**Nobody is the viewer of anything shared.** The server's page data -- the
head, the structured data and the crawler text -- is cached per path and handed
to every reader, and the static build and the sitemap have no viewer at all. So
they are made as nobody: the `view` policy is asked with no caller, and
protected fields are never in them for anyone. A server that has not loaded a
`view` policy the application declares -- one written against the generated
client, which the server cannot import -- refuses rather than reading the model
as having none.

**Models that get no page unless they ask** with `generatePages: true`:

- accounts and their access, sessions, credentials and audit records, read
  from the model's name (`User`, `Account`, `Role`, `Permission`, `Session`,
  `*Token`, `ApiKey`, `Credential`, `Password*`, `Passkey`, `*Secret`,
  `AuditLog`, `OneTimeCode`, `RecoveryCode`, and a `DV` prefix);
- a row that is its own privacy subject (`subject: DVSubject.self`). Asked for,
  its every field is protected, its records are never in the static build or
  the sitemap, and the server never resolves page data for one;
- a record about a person, whose privacy subject is one of its fields (an
  order keyed to a customer's email), unless it has a `published` or
  `isPublished` flag to say which records are meant to be public. Hiding the
  field that names the person would still publish the rest of the record;
- a `tenantScoped` model, since a public page has no request to take a tenant
  from (asking for both stops the build);
- a model whose key would be a protected field, since a key is in every URL;
- a model with no `String` field to key a route by;
- a model whose route an application page or the routes file already serves,
  which keeps its route.

Each of these that did not say `generatePages: false` is named in the
build log with what to write. A page that was asked for and cannot be made --
no key, or a protected one -- stops the build instead. The framework's own
accounts, sessions, tokens, audit log and consent records are `dv_*` tables,
not data models, and have no pages at all.

Explicit overrides:

```dart
@DVModel.featuredImage() final DVImage cover;
@DVModel.pageTitle()     final String title;
@DVModel.mainContent()   final String body;
@DVModel.pageOrder(3)    final String author;
@DVModel.hideFromPage()  final String internalReference;
@DVModel.model3dField()  final DVFile? asset;
```

Field-scoped model annotations live under the `DVModel` parent, alongside
`@DVModel.sensitiveField()`, `@DVModel.searchableField()` and
`@DVModel.model3dField()`. There are no standalone `@DVFeaturedImage`,
`@DVPageTitle`, `@DVMainContent`, `@DVPageOrder` or `@DVHideFromPage`
annotations.

A `@DVModel.model3dField()` renders through the generated viewer where the
field appears, and contributes its poster to the page's Open Graph image; see
[3D Scenes](#3d-scenes).

## Page data modes

```dart
enum DVModelPageDataMode {
  auto, sync, async, reactive, cached, staleWhileRevalidate,
}
```

`auto` (default) picks rendering from the input: an existing model renders
synchronously; an id/route parameter triggers an async query; a signal renders
reactively; a stream renders streaming; a cached record renders immediately then
refreshes.

```dart
User.Page(user)
User.Page.async(getUser(id))
User.Page.signal(user.signal(context))
User.Page.fromId(id)
User.Page.fromId(id, dataMode: DVModelPageDataMode.async)   // per-page override
```

```dart
@DVModel(pageDataMode: DVModelPageDataMode.staleWhileRevalidate)
class _User(...)
```

Model-page SEO derives from model data (title → page title, summary/first
excerpt → meta description, featured image → OG image, type/relationships →
structured data, canonical route → canonical URL); all values can be overridden.

---

# Error, Empty, and Loading States

Stability: `Draft` · Status: `Partial`

Batteries-included UI is measured in the screens nobody designs. A framework
that generates a table and leaves "what it looks like with no rows" to the
application has generated the easy half. The states below are the other half,
and they are generated with defaults that can be replaced rather than left as
an exercise:

- the list with nothing in it,
- the load that failed, and the retry,
- the page that threw,
- the route that does not exist,
- the device that is offline,
- the upload that will take a minute.

## What exists, and what it does not

A page may sit beside two companions, and the generator wires them to the
route:

```text
lib/pages/index.dart
lib/pages/index.loading.dart
lib/pages/index.error.dart
```

`DVTable` takes an `emptyLabel`, and an empty table announces it once. That
much is built. What is missing is everything below, and one thing about what
is built: the default label is the literal string `'No rows'`, so a Dartvel
application localised into six languages still says `No rows` in all of them.
Framework strings — `Save`, `Retry`, `No results` — are i18n keys with catalog
defaults, so they localise and rebrand like everything else the application
says. A hardcoded English default is a hole in the i18n section's promise, not
a small nicety.

## Errors

An error boundary wraps each page, so a widget that throws takes down the page
rather than the application, and reports through Crash Reporting with the same
source mappings — an exception inside generated code points at the model that
generated it.

Status pages are generated per code. A 404 is not a blank screen; a 500 is not
a stack trace in front of a customer, and the detail a developer needs goes to
the log while the visitor gets a sentence.

## Empty is not one state

The distinction generated components make, because the answers differ:

- **Nothing yet** — an empty collection, which wants the action that creates
  the first one. The generated list, table and grid each take a typed slot for
  that call to action rather than inventing one.
- **Nothing matching** — a filter or search with no results, which wants the
  filter cleared, not a create button.
- **Nothing visible to you** — a policy filtered everything out. Worth
  separating, because "no records" when the truth is "not yours to see" sends
  a reader to support with the wrong question.

## Loading

Skeletons are derived from the model's field layout, so the placeholder is the
shape of what is coming rather than a spinner — a generated table knows its
columns before it has rows.

An offline banner is driven by the connectivity signal Offline-First Models
defines, and a background-task tray shows uploads, exports and imports from
the typed progress events jobs already emit. Neither is a new mechanism; both
are the rendering of state the framework already has and currently shows
nobody.

## Diagnostics

| Code | Reason | Level |
|---|---|---|
| `DV-STATE-001` | a generated collection has no empty-state action declared | `info` |
| `DV-STATE-002` | a page threw and its error boundary caught it | `error` |
| `DV-STATE-003` | a framework string is a literal rather than an i18n key | `warning` (analyze) |

`DV-STATE-003` is the one with work behind it today, and `emptyLabel` is its
first finding.

## Deliberately absent

- **A designed look.** These are defaults built from the two primitives and
  the theme tokens, replaceable per application. A framework that shipped an
  opinionated illustration would be overridden everywhere and localised
  nowhere.
- **Automatic retry.** A retry is offered, not performed: a failed load
  retried silently is how a broken endpoint becomes a traffic pattern.

---

# Reversible Transactions

Stability: `Contract` · Status: `Partial`

The canonical transaction API is:

```dart
final order = await DV.transaction((DVContext context) async {
  final order = await Order.create(customer: customer, total: cart.total);
  await Inventory.reserve(cart.items);
  await DV.FileStorage.put('orders/${order.id}/receipt.json', receiptBytes);
  return order;
});
```

Operations executed through Dartvel primitives participate automatically in the
active transaction. Dartvel can reverse model create/update/delete, relationship
changes, database writes, file creation/replacement, cache changes,
tenant-scoped mutations, and generated model-sync mutations by recording the
previous state or inverse operation.

**Built for files and cache:** `DV.FileStorage.put` and `delete` inside a
`DV.transaction` are reversed on failure: a file the transaction created is
deleted again, one it replaced is written back as it was, and one it deleted is
restored (the content type is not kept, since an adapter does not report it; a
nested transaction joins, so the outermost decides). `DV.Cache.set` inside one
drops its entry on rollback, whether or not it replaced one, because a store
cannot report an entry's remaining ttl to restore it with and a value built from
work that was taken back must not be served; the next read recomputes it.
Deleting a cache entry is not undone, since it only has to be built again.
Model-sync changes were already held until commit. On a server the same calls are on `package:dartvel_core/dv.dart` (`DV.transaction`, and `DV.FileStorage.put`, `get`, `delete`, `exists`, `list`, `configure`); the default store there is memory, and no `dartvel.storage` key picks another yet. Not built: a `dartvel.storage` key that names the server's store, reversal of a
bucket's object versions or ACLs, and of a cache tag deleted or `DVCache.all`
cleared.

- **Database-local** — one transactional database uses its native
  begin/execute/commit, rollback on failure.
- **Distributed** — spanning systems uses a compensation log: execute → record
  inverse → continue; on failure reverse completed operations and run
  compensation functions.

`context.lifecycle.transaction` exposes a `DVSignal<DVTransactionLifecycle>`.
Nested `DV.transaction` calls join the active transaction by default; an
isolated transaction can be requested where supported.

## Irreversible and external effects

Truly irreversible effects (email, SMS, webhooks, settled payments, external API
mutations) run after commit; external effects with an inverse register
compensation:

```dart
await DV.transaction((context) async {
  final order = await Order.create(...);
  context.afterCommit(() async {
    await DV.Notifications.send(customer.id, OrderConfirmed(order));
  });
});

await DV.transaction((context) async {
  final payment = await gateway.charge(amount);
  context.compensate(() async => gateway.refund(payment.id));
  await Order.create(paymentId: payment.id);
});
```

---

# Background and Durable Work

Stability: `Contract` · Status: `Partial`

Signals and cron functions remain the primary reactive and scheduled
primitives, and `@DVJob`/`DV.Jobs`/`DVQueues` (see Queues, Jobs, and Signals)
remain the durable background-work layer. To keep common cases ergonomic, a
backend function can opt into background/durable execution, which the generator
compiles down onto the existing jobs/queues system — it does not introduce a
parallel primitive:

```dart
@DVBackendFunction(background: true, durable: true, retries: 5)
Future<void> _generateReport(String reportId) async =>
    Reports.generate(reportId);
```

**Built:** `background: true` with `retries:`, `queue:`, `backoff:` and
`timeout:`, and `durable: true` on it. The route validates the call exactly as
it would in the request (rules, parameter types, policy, CSRF), puts one
`DVBackgroundCall` on the queue and answers **202** with
`{"jobId": ..., "queue": ...}`; a worker runs the function from the stored
arguments, with a `DVContext` of its own where the function takes one, and the
queue's own retries (`retries: 5` is five attempts after the first), dead
letters and CLI apply. `timeout:` ends a longer run as a failed attempt.
`durable: true` refuses the call with a **503** while the queue lives only in
the process (no `DATABASE_URL`, no persisting adapter), because accepting it
would promise a run that survives a restart. The function returns
`Future<void>` and its arguments have to be JSON, so a file or a stream
parameter fails `dartvel build`, as do `durable:`, `retries:`, `queue:`,
`backoff:` and `timeout:` without `background: true`. A server given no
`DARTVEL_ROLE` runs the calls it takes itself, each second; with a role
declared, a `DARTVEL_ROLE=worker` process (`dartvel queue work`) does.

**Not built:** `durable: true` without `background:` (the second example
below, a durable function that hands its result back to the caller and resumes
across restarts, is a workflow engine and is refused at build time rather than
run as a plain call), and a way for the caller to ask how the job went beyond
the job id. A failed attempt waits for the queue's backoff (see Queues).

Workflows are ordinary backend functions composed from other typed backend
functions inside a transaction; durable state is stored in generated models and
resumed by backend cron or durable function execution:

```dart
@DVBackendFunction(durable: true)
Future<Order> _fulfilOrder(Order order) async => fulfilOrderWorkflow(order);

Future<Order> fulfilOrderWorkflow(Order order) async =>
    DV.transaction((context) async {
      await chargeCustomer(order);
      await reserveInventory(order);
      await arrangeDelivery(order);
      return order;
    });
```

This keeps the primitive set small: signals, backend functions, transactions,
cron functions, and models.

---

# Sensitive Model Fields

Stability: `Contract` · Status: `Partial`

`@DVModel.sensitiveField()` marks a model field as sensitive. By default such a
field is redacted from logs; excluded from AI context, traces, analytics, public
serialization, search indexing, and Open Graph/structured data; hidden from
generated model pages, tables, and admin views; protected from accidental debug
printing; subject to stricter authorization; and audited when accessed.

```dart
@DVModel()
class _User(
  final String name,
  @DVModel.sensitiveField() final String nationalId,
  @DVModel.sensitiveField(encrypted: true) final String recoveryToken,
  @DVModel.sensitiveField(showInForms: true, showInAdmin: false)
  final String recoveryEmail,
);
```

`encrypted: true` seals the value with AES-256-GCM before it is written and
opens it when the row is read. The keyring is `DARTVEL_FIELD_KEYS`, written
newest first as `<id>:<base64 32-byte key>`. It is a backend-scoped secret and
resolves through [Secrets and Environments](#secrets-and-environments) like any
other, so a vault or KMS adapter can serve it without generated code learning
where the value came from. The scope is the part that may not move: generated
model code is compiled into the application bundle as well as the server, so a
key reachable from client code would ship to every visitor. Backend scope is
what prevents that, and it is structural rather than advisory — a web build
resolves no backend secret at all. A process with no keyring
raises on the field rather than falling back to plaintext, which also settles
where such a model lives: the server persists it, and a device reading or
writing the same model against its local database gets that refusal instead of
a plaintext column. Rotation is adding
a key at the front and leaving the old one behind it — a stored value records
which key sealed it. Only `String` and `String?` can carry the flag, and not
the field generated lookups use, since a randomized ciphertext never matches a
plaintext in a `WHERE` clause.

Explicit policy authorization is required before sensitive fields are sent to
clients. On a generated model page that authorization is the model's
`viewSensitive` policy (see [Public pages by default](#public-pages-by-default));
with none registered, nobody sees them. This extends the existing security scope (authentication,
authorization, CSRF, CORS, origin validation, XSS/injection/SSRF protection,
secure file handling, rate limiting, secrets, encryption, audit logging,
dependency validation, tenant isolation, security headers, CSP, webhook
verification, sensitive-data redaction). CSRF applies to state-changing browser
requests using automatically attached credentials, not to database queries
themselves.

---

# Data Compliance and Lifecycle

Stability: `Draft` · Status: `Partial`

Sensitive Model Fields says which values are sensitive and who may read them.
This says how long they are kept, what happens when somebody asks for a copy,
and what happens when somebody asks to be forgotten — the three questions a
data protection request turns into, and the three no application answers by
having a `delete` button.

None of it works without one declaration, so it comes first.

## The subject path

Erasure and export are walks over the model graph, and a walk needs to know
which rows belong to whom.

```dart
@DVModel(subject: DVSubject.self)
class _User(
  final String email,
  @DVModel.sensitiveField() final String nationalId,
);

@DVModel(subject: #user)
class _Order(
  final User user,
  final Money total,
  @DVModel.retain(years: 7, because: 'tax law')
  final Invoice invoice,
);

@DVModel(subject: #author)
class _Message(
  final User author,
  final Conversation conversation,
  final String body,
);
```

**A model that carries a sensitive field and declares no subject path is a
build error** (`DV-PRIVACY-001`). The alternative is the failure this whole
section exists to prevent: an erasure that runs, reports success, and leaves a
table nobody remembered behind. A declaration the generator can enumerate is
the only thing that makes "everything" checkable, and it is checkable —
`dartvel privacy check` lists every model, its subject path, and its
retention.

Models with no personal data declare nothing. A `Currency` lookup table is not
a compliance question and should not be made to look like one.

## Retention

```dart
@DVModel(retain: DVRetention.days(90))          // then deleted
@DVModel(retain: DVRetention.indefinite)        // deliberately, and it says so
@DVModel(retain: DVRetention.days(30, then: DVRetention.anonymize))
```

Retention is swept by a durable job on the schedule the deployment declares,
and the sweep is resumable and rate-limited like any other backfill — deleting
four million rows in one transaction is how a retention policy takes a
database down.

A model carrying personal data with no declared retention is kept for ever and
`DV-PRIVACY-002` says so at build time. It is a warning rather than an error
because "indefinitely" is a legitimate answer for an account record; it is not
a legitimate answer nobody made.

## Erasure

```dart
final result = await DV.Privacy.erase(subject: user, reason: 'DSAR 2026-114');
```

The walk visits every model whose subject path reaches the subject and applies
what each field declared:

| Declaration | What happens |
| --- | --- |
| default | the row is deleted |
| `@DVModel.sensitiveField(onErase: DVErase.anonymize)` | the field is replaced with a tombstone value; the row stays |
| `@DVModel.retain(years: 7, because: ...)` | the row is kept and its personal fields are anonymized |

**The conflict between erasure and retention is reported, not resolved
silently.** An invoice a tax authority requires for seven years cannot be
deleted because somebody asked, and an erasure that quietly kept it — or
quietly deleted it — is the same bug with two different regulators. The result
names every row kept, the declaration that kept it, and the `because:` string
that was written when somebody decided (`DV-PRIVACY-003`). That string exists
so the answer to "why do you still have my invoice" is in the codebase rather
than in somebody's memory.

Erasure is a durable job with a declared deadline, because the deadline is the
regulation's — thirty days under GDPR, and an erasure still running on day
thirty-one is the breach (`DV-PRIVACY-004`). It reports progress, survives a
restart, and an adapter it could not reach is an error rather than a silent
partial success (`DV-PRIVACY-009`): a subject's rows removed from the database
and left in the search index have not been erased.

The walk covers what the framework owns — the database, File Storage objects
the subject's rows reference, cache entries under the subject's tags, the
analytics store, and crash reports carrying a declared identity. It cannot
cover a third-party sink it does not know about, and that is exactly why an
unreachable adapter is reported instead of assumed clean.

## Backups

A backup is immutable, so nothing can be deleted from it. Pretending otherwise
is the most common false claim in this area.

Erasure writes a **tombstone** — the subject's pseudonymous id and the time —
to a log that is itself backed up. A restore replays the log before the
restored deployment serves anything, so a subject erased in March is erased
again the moment a February backup comes back (`DV-PRIVACY-005`). The backup
still holds the bytes until it ages out of its own retention; what changes is
that no restored system ever serves them.

## Export

```dart
final archive = await DV.Privacy.export(subject: user);
```

The same walk, producing a machine-readable archive — JSON per model plus the
referenced files — which is the portability half of the same right.

A record naming more than one subject exports **the requesting subject's own
contribution and nothing else**. A conversation is the ordinary case: the
person's messages are theirs, the other person's messages are the other
person's, and an export containing both would be a data protection breach
performed in the name of data protection (`DV-PRIVACY-006`).

## Analytics and consent records

Events keyed to the subject are deleted or de-identified with everything else.
Aggregates are not: a funnel count of nine hundred is not personal data and
recomputing every historical aggregate to make it eight hundred and
ninety-nine is not what anybody asked for.

Consent records outlive the erasure, holding the pseudonymous id, what was
asked, what was answered and when — no personal fields (`DV-PRIVACY-010`).
They are the evidence that the consent existed and that the erasure ran, and
evidence destroyed on request stops being evidence.

## The audit trail

Every export and erasure is recorded through Record History, carrying who
asked, who ran it, when, what the walk covered and what was kept. The record
holds the pseudonymous id and no personal field, so it proves the erasure
happened without holding what was erased.

## CLI

```bash
dartvel privacy check                       # every model: subject path, retention
dartvel privacy export --subject user:1042
dartvel privacy erase --subject user:1042 --reason "DSAR 2026-114"
dartvel privacy retention --plan            # what the next sweep would delete
```

`--plan` before a sweep is the same discipline `dartvel db migrate --plan`
already applies, and that the designed `dartvel deploy --plan` will: a
deletion nobody previewed is one nobody can be talked out of.

## Studio

Studio lists open requests, their deadlines and how far each walk has got,
which is what makes a thirty-day clock something a team can see rather than
something a lawyer discovers.

## Diagnostics

| Code | Reason | Level |
|---|---|---|
| `DV-PRIVACY-001` | a model carries a sensitive field and declares no subject path; erasure cannot reach it | `error` |
| `DV-PRIVACY-002` | a model carrying personal data declares no retention; it is kept indefinitely | `warning` |
| `DV-PRIVACY-003` | rows were kept under a declared retention; their personal fields were anonymized | `info` |
| `DV-PRIVACY-004` | an erasure passed its declared deadline | `error` |
| `DV-PRIVACY-005` | a restore replayed the erasure tombstone log | `info` |
| `DV-PRIVACY-006` | an exported record names another subject; only the requesting subject's contribution was included | `info` |
| `DV-PRIVACY-007` | a retention sweep deleted rows | `info` |
| `DV-PRIVACY-008` | a retention sweep would delete rows a longer retention holds; the longer one won | `warning` |
| `DV-PRIVACY-009` | an erasure could not reach a configured adapter; the subject's data there was not removed | `error` |
| `DV-PRIVACY-010` | a consent record was retained after erasure as evidence, carrying no personal fields | `info` |

## Deliberately absent

- **Legal advice.** Dartvel makes retention, erasure and export declarable,
  enumerable and checkable. Which regulation applies, and what it requires, is
  not a framework's answer, and a built-in "GDPR mode" would be a claim nobody
  can stand behind.
- **Deleting from backups.** See above. A tombstone replayed on restore is the
  honest version; a command that claims to reach into an immutable archive is
  not.
- **Data residency and multi-region placement.** Backend Release Management
  leaves the multi-region backplane out for the same reason, and pinning rows
  to a region is that question rather than this one.
- **Erasure of another controller's copy.** An export tells the subject where
  their data went; a framework cannot delete from a third party that never
  agreed to be deleted from.
- **A second audit log.** Record History already answers who did what.

---

# Static Web Generation

Stability: `Draft` · Status: `Shipped`

`dartvel build web` does not ship a single shared `index.html`. Dartvel
generates a route-specific HTML document for every known static page:

```text
build/web/
  index.html
  users/index.html
  about/index.html
  products/index.html
  products/product-1/index.html
  sitemap.xml
  robots.txt
  assets/
  flutter/
```

Every generated page contains a route-specific title, meta description,
canonical URL, Open Graph/social metadata, structured data, a route-specific
favicon, the Flutter bootstrap/loader, preload hints, and a raw-text fallback:

```html
<noscript>Raw semantic text representation of the page.</noscript>
```

The raw text is generated from `DVText`, model-page fields, SEO descriptions,
static page content, and accessible semantic labels. When scripting is enabled
and Flutter is supported, the Flutter application takes over.

A page carrying a `DVBox.scene` viewport contributes its **poster** — the
build-time render described in [3D Scenes](#3d-scenes) — to the generated
page, to the `<noscript>` fallback, and to the Open Graph image of a model
page whose 3D field it is. The degraded path and the crawler path are the same
true image, so neither is a placeholder nobody checks.

## Dynamic routes during SSG

Static routes are always generated. Parameterized routes require a known list of
values, and a data model supplies its own: every model has a page per record
unless it says `generatePages: false`, so

```dart
@DVModel()
class _Product(...)
```

renders one page per published record that anybody may see -- a record whose
`published` (or `isPublished`) field is false, or that the model's `view`
policy refuses when asked as nobody, is not generated and not in the sitemap.
That is the common case and needs nothing else. When the set to generate is a subset, a particular order, or
drawn from somewhere the model does not know about, name a resolver instead:

```dart
@DVModel(publicPathsResolver: productPaths)
class _Product(...)

Future<List<String>> productPaths() async {
  return Product.public().select((product) => product.slug);
}
```

The route is the model's own either way, so it is never written out as a
string — a route repeated in an annotation drifts the moment the page file
moves, which is what file-based routing exists to prevent.

For routes without generated static instances, Dartvel produces a configured
fallback document, a client-rendered fallback, a 404, or a redirect to the
web-server deployment.

## Sitemap

Dartvel has a complete generated route index, so it emits `sitemap.xml`
automatically (static pages, generated model pages, module pages, exported
federated micro-site pages, canonical URLs, last-modified, priorities, change
frequencies, alternate locale URLs). Sensitive, private, and authenticated
routes are excluded by default.

```yaml
dartvel:
  seo:
    sitemap:
      enabled: true
      exclude: [/admin/**, /account/**]
      defaults: { priority: 0.5, changeFrequency: weekly }
```

```dart
@DVPage(
  sitemap: DVPageSitemap(
    priority: 0.8,
    changeFrequency: DVSitemapChangeFrequency.daily,
  ),
)
Widget _productsPage(BuildContext context) => Product.List();
```

## A static page can be rebuilt without a build

A statically generated page is correct at build time and progressively less so
afterwards. The two ways out are both here, because a static host is where most
Dartvel sites land and redeploying the world to correct one product page is not
a strategy.

```yaml
dartvel:
  web:
    static:
      revalidate: 3600          # seconds; per route, overridable per page
```

**By age.** A page older than its window is served as it is and rebuilt behind
the request, so no visitor waits for a rebuild and the next one gets the new
copy. Stale-while-revalidate, which the cache section already uses for page
data, applied to the document.

**On demand.** A write that invalidates a page rebuilds it:

```dart
await DV.Cache.delete(DVCacheTag('product:${product.id}'));
```

The tag is the one the page already declares, so nothing new is named and a
model page's tag is derived from the model. Which routes a rebuild touches
comes from the route index, so a page reached by three routes is rebuilt for
all three rather than for the one somebody remembered.

Hosting adapters differ in what they can do, and that is reported rather than
assumed: a host with no rebuild hook falls back to age-based rebuilding on the
next deploy and says so, because a revalidation that silently never happens is
worse than one that was never offered.

## Deep-link verification files

Android App Links and iOS Universal Links are only links until the platform
verifies them, and verification is two JSON documents served from the site the
links point at. Both are functions of things Dartvel already holds — the route
index and the application identifiers, both nodes in the project graph — so
`dartvel build web` writes them:

```text
build/web/
  .well-known/assetlinks.json
  .well-known/apple-app-site-association
```

```yaml
dartvel:
  deepLinks:
    domains: [example.com, www.example.com]
    android:
      package: com.example.app
      fingerprints: playAppSigning      # or an explicit SHA-256 list
    ios:
      appId: ABCDE12345.com.example.app
    exclude: [/admin/**, /account/**]
```

The path patterns come from the route index and exclude authenticated and
sensitive routes by the same rule the sitemap uses, so a link file cannot claim
a route the application will refuse to open. A URL-first framework that made
people hand-write this JSON would be asking them to keep a second copy of their
routing table in a file no compiler reads.

`dartvel doctor --target android,ios` checks the deployed reality rather than
the generated file: both documents reachable over HTTPS at the exact path, no
redirect, served as JSON, listing this application, and covering the routes it
claims. It also compares the Android fingerprints with the certificate the
build is actually signed by — the usual cause of links that work in debug and
open a browser in production is a file carrying the local keystore's
fingerprint while the store serves a Play-signed binary, so `playAppSigning`
reads the configured upload and signing certificates rather than assuming the
one on the machine.

| Code | Reason | Level |
|---|---|---|
| `DV-LINKS-001` | deep-link domains declared with no application identifier for a target | build `error` |
| `DV-LINKS-002` | verification file unreachable, redirected, or not served as JSON | doctor `error` |
| `DV-LINKS-003` | fingerprint in the served file does not match the signing certificate | doctor `error` |
| `DV-LINKS-004` | a route the application handles is not covered by the served patterns | doctor `warning` |

---

# Web Server Rendering

Stability: `Draft` · Status: `Partial`

The single executable carries an indexed asset pack: startup reads its index,
and requests read each file in place. Precompressed assets negotiate encoding,
ETags and byte ranges; protected Studio assets remain private and uncached.
The routes manifest (`dartvel_routes.json`, every route's server-rendered
document) is read by the server and never sent: a request for it is answered
as for a path the site does not have (`dvServerOnlySiteFiles`).
Decoded public assets may use a bounded memory cache and a build-specific disk
cache. Linux builds with the required SDK tools carry deferred AOT loading
units inside the executable and map them on first use; other hosts compile
one unit. Configuration and platform limits are described in
`docs/web-server-binary.md`. This changes delivery, not the shared web and
web-server page render path or the remaining rendering limitations below.

`dartvel build web-server` creates a Dartvel web server that generates
route-specific HTML on demand:

```text
Request received → Route resolved → Page data resolved →
Auth and visibility checked → SEO + structured data generated →
Favicon selected → Raw semantic text generated → Flutter bootstrap embedded →
HTML response returned
```

## A page may flush before its data resolves

A response may stream: the shell goes out first, and each suspended region
follows as its data arrives. The boundary is declared **in the page**, beside
the thing that is slow, rather than configured somewhere a reader of the page
will not look:

```dart
DVBox.list(<Widget>[
  const OrderHeader(),
  DVSuspense(
    placeholder: const OrderSkeleton(),
    child: OrderTotals(),          // the slow query
  ),
])
```

The page that waits for its slowest query before sending anything is a page
whose first byte is that query's latency, and on a server-rendered page that is
the number a visitor experiences as the site being slow.

`GET /products/123` returns HTML containing the SEO, featured image, favicon,
and text content for product `123`; the Flutter client then activates when
supported. Async page data may be awaited, cached, streamed, rendered
stale-while-revalidate, or deferred to the client.

```yaml
dartvel:
  web:
    server:
      pageDataMode: stale-while-revalidate
      cacheTtlSeconds: 300
      staleForSeconds: 300
      cache: redis
      streaming: true
```

`pageDataMode` is `await` (the default), `cache`, `stale-while-revalidate` or
`defer`. A page is fresh for `cacheTtlSeconds`, 60 when unset, and can be
served stale for `staleForSeconds` after that, which defaults to the ttl. With
`cache` set the kept pages go to the application's `DVCacheAdapter`, so a
second instance serves what the first resolved. CI proves that against a real
Redis. The resolver for a public model page is generated from the model
(`model_pages.g.dart`), and `@DVModel(schemaType: 'Product')` sets the JSON-LD
`@type`. Hidden pages answer 404 and unauthorized ones 401, each as the shell
with none of the data.

An ordinary page resolves its own request-time data from
`lib/backend/page_data/index.dart`, which exports
`final dartvelRoutePageData = <String, DVPageDataResolver>{...}` keyed by route
pattern (`'/days/:day'`). The generated server puts those resolvers in front of
the model pages (`dvRoutePageResolver(..., fallback: dvModelPageResolver(...))`):
a route named there belongs to its function, a null answer included, and every
other route keeps the model pages and the captured text. The file is compiled
into the server, so it may not import Flutter (`DV-PAGE-010`). `DVPageData.document`
carries the page as typed headings, paragraphs and links (`DVDocumentBlock`);
the framework escapes every value, writes a link only for a relative, http,
https or mailto address, and keeps the document in the page cache. A resolver
is not authentication: a private page still needs its guard, its policy or a
boundary in front of the server.

A mounted module writes the same file against its own addresses (`/`,
`/posts/:slug`). The parent's generated server takes each embedded module's
`dartvelRoutePageData` through `dvMountedPageData(id, mount, routes)`, which
puts every pattern under the module's mount and answers a hidden page while
the module is switched off; the application's own resolvers come last in the
one map, so a page it wrote at a module's address wins. The module's file is
held to `DV-PAGE-010` too. The first-party content modules (`dartvel add
blog`) are built on it.

The same file, the application's or a module's, may export
`dartvelSitemapEntries`, a `DVSitemapSource` answering `DVSitemapUrl`s: the
pages that exist only at request time, such as posts written after the
deploy. The generated server passes them to `dv.serve(sitemapEntries: ...)`, a
module's through `dvMountedSitemap(id, mount, source)` (under its mount, none
while it is off), and `/sitemap.xml` answers the built file with their entries
added on the manifest's `siteUrl` (`dvSitemapWithLive`) -- never on the Host a
request names -- before the per-host and per-tenant views are taken. An entry
the build already listed is not repeated, a source that fails is left out, and
only site paths are written. There is no second sitemap per module. While a
module is switched off its pages, the ones the build listed included, are
left out of `/sitemap.xml` (`dvSitemapWithout`), as the server answers them
with not found; `dartvel dev --release` answers the same sitemap.

Code that writes an absolute link itself, such as a feed, reads the site's
address from `DVSiteAddress.current`: the tenant's address while a tenant's
request runs, else `dartvel.seo.siteUrl` as the build's manifest names it,
which `dv.serve` configures when it starts. It is null when the project names
no address; code then falls back to the request's host as
`DVSessionScope.requestHost` decides it (trusted proxies only).

Text that changes by request inside an otherwise captured page -- a date, "today's
menu", an opening-hours line -- is a slot. `DVModifier.pageSlot(name)` puts the
semantics identifier `dartvel:slot:<name>` on the text (names are
`[A-Za-z0-9._-]+`); the capture writes it as `<span data-dv-slot="name">` inside
the paragraph or heading; a resolver answering `DVPageData.slots({...})` has
`dvRenderPage` serve the route's captured page with each named span's text
replaced (`dvFillPageSlots`, escaped) and everything else -- head, form fields,
other text -- as captured. A slot the data does not name keeps its captured text.
The static `dartvel build web` output keeps the build's text, as it must; slots
are filled only where a page is rendered on request. With `pageDataMode: cache`
the filled text is as old as the page cache allows (`cacheTtlSeconds`, 60 by
default).

The same binary also answers `/_dartvel/image` (Media Pipeline) and the admin
mount (Admin, Devtools, and Scaffolding). Rendering Flutter widgets to HTML on
the server is not part of this section.

`streaming: true` sends the head as its own write, after the page data has
resolved. `streaming: shell` sends the shell's head before the data: base,
charset, every preload, the splash and a preload for each script the body
loads, so the browser downloads the application and the page's code while the
server queries. The title and the rest of the head the data writes follow when
the data does, then the body. The cost is the status code: 200 is on the wire
before the data says whether the record exists, so a missing, hidden or
unauthorized record is a page marked `noindex` with none of the data in it (a
soft 404), and a resolver that throws gets the route's own page, marked the
same way. A route the router guards is never sent early; it waits for the data
and answers with its real status, exactly as with `true`.

Mounted modules contribute their routes to static generation, server rendering,
sitemap/SEO generation, and asset generation. A federated micro-site may serve
its own HTML while still appearing in the parent route index and sitemap.

---

# Embedded, Television, and Extension Build Targets

Stability: `Contract` · Status: `Partial`

`mcu` is a paid target: pages built only from Dartvel primitives are compiled to Rust firmware that draws with LVGL through Rust bindings (*Application Entry* › *Microcontrollers*).

Beyond mobile, web, and desktop, Dartvel supports dedicated builds for webOS,
Tizen, Sony's Flutter Embedded Linux ecosystem, tvOS, Fuchsia, VS Code
extensions and browser extensions. Which of these has been built and run is
recorded per target in `docs/build-targets.md`. Fuchsia is blocked today: its
embedder bundles a Flutter too old for Dartvel and its engine does not build
at the Flutter version Dartvel ships.


## Free and paid targets

Targets Flutter officially supports are free and built by the open CLI:
Android (and Fire OS), iOS, web and web-server, Windows, macOS and Linux,
embedded Linux (Sony eLinux) and the television platforms (tvOS, Tizen,
webOS). The rest are **paid**, from the release after 0.11.5: visionOS,
Horizon OS, the Chromium and Firefox browser extensions, the VS Code
extension, Telegram Mini Apps, terminal rendering (`<desktop>-cli`/`-tui`,
`fuchsia-cli`) and Fuchsia. They are included in every Dartvel Cloud plan and
built by the private `dartvel_targets_pro` package; their behaviour is still
specified here, in the sections that describe each.

The open CLI keeps a public extension point for them, `DVBuildTarget` in
`package:dartvel_cli/build_targets.dart`. A package declares the targets it
provides in a `dartvel_targets.yaml` at its root and ships an executable that
registers them and runs the CLI; `dartvel build <target>` finds the package
through the project's resolved dependencies and runs the build through it. A
target either builds itself or rides a free platform's pipeline with a
`DVPlatformVariant`: extra Flutter arguments, steps left out (kiosk, home
widgets, purchases, the dev client), and hooks before and after the Flutter
build. A free target's name cannot be registered by a package.

Asking for a paid target on a free install is never a stack trace and never a
silent skip. `dartvel build visionos` exits 69 with what the target is, that
any Cloud plan includes it, `dartvel build visionos --cloud` to build it on
Cloud, and `dartvel targets add pro` to add the package to the project.
`dartvel doctor --target` answers the same way. No telemetry is sent, no
licence key is checked at build time, and nothing about the package reaches
a built application. Releases 0.11.5 and earlier built these targets in the
open and remain MIT licensed.

### Paid runtimes

The runtime APIs that go with those targets are paid with them, and leave the
open packages the same way: behind public extension points, in the private
`dartvel_runtimes_pro` package (`dartvel targets add runtimes`, or `add pro`
for both packages). They are the Telegram Mini App runtime (`DV.Platform.telegram`,
the page frame, Telegram sign-in and initData validation, Stars purchases), the
XR runtime behind `DV.Window` volumes and immersive spaces, the terminal
surface (`DVTerminalSurface`) and the browser-extension runtime
(`DVBrowserExtension`). The open packages keep only the generic hooks, so
anyone can write a runtime of their own:

- `DVPlatformHost` (`dartvel_flutter`), registered with
  `DV.Platform.registerHost`: a page frame, router attachment, the credential
  for `DV.Auth.signInWithProvider(<name>)`, a replacement `DV.FileStorage`
  adapter and platform flags, active only inside its host.
- `DVWindowSpaceBackend`, registered with `DVWindowManager.registerSpaceBackend`:
  what presents `DVWindowKind.volume` and `immersive` windows. With none, they
  are pages and say `DV-WINDOW-014`/`015`.
- `DVAttachedSurface`, given to `DV.Platform.useRenderSurface`: what a render
  backend attaches (the terminal being drawn into).
- `AuthProvider` and `DVStoreAdapter` with `DVStoreInvoiceIssuer` (already
  public) for sign-in and invoice-writing stores, and
  `DVWindowSharedStore.reserveNamespace` for a package's own state.
- `dartvel_runtimes.yaml` at a package's root, read by the CLI like
  `dartvel_targets.yaml`: the generated client imports the package and calls its
  install function with the `dartvel:` sections that configure runtimes, a
  terminal-only build attaches the surface it supplies, and the generated
  backend installs the sign-in provider it supplies for a configured section.

`dartvel.telegram` without the package stops generation with exit 69 and the
same kind of message a paid target gives. The Telegram runtime's setup, API and
limits are documented with the package. Releases 0.11.5 and earlier shipped
these runtimes in the open and remain MIT licensed.
The commands, free and paid:

```bash
dartvel build webos
dartvel build tizen                 # alias: tpk
dartvel build sony-elinux
dartvel build sony-elinux-iso
dartvel build sony-elinux-img
dartvel build tvos
# Paid from the release after 0.11.5 (any Dartvel Cloud plan):
dartvel build fuchsia
dartvel build vscode
dartvel build chrome-extension
dartvel build firefox-extension
dartvel build telegram              # shared web renderer + Telegram host SDK
dartvel dev telegram
dartvel build horizon               # Meta Quest: an Android 2D panel app
dartvel build visionos              # Apple Vision Pro: the iPad app (macOS)

# Designed, not built: no command routes this yet. See XR — Spatial
# Presentation, which carries it as Draft/Designed.
dartvel build android-xr
```

Telegram Mini Apps use the ordinary web pipeline and existing page shell. Public
metadata lives under `dartvel.telegram`; with the paid runtime installed,
`DV.Platform.telegram` is null outside Telegram and exposes host controls,
storage, theme and viewport signals, and the generated backend validates signed
initData using a server-only bot token before issuing a session. Setup, API and
limits are documented with the paid `dartvel_runtimes_pro` package; native
payment fulfillment and bot registration remain application responsibilities.

Each embedded or extension target is driven by the platform's dedicated Flutter embedder or host
extension generator rather than plain `flutter build`:

- **webOS** → `flutter-webos` (LG)
- **Tizen** → `flutter-tizen` (Samsung)
- **Sony eLinux** → `flutter-elinux` (Sony)
- **tvOS** → `flutter-tvos` (community; Apple ships no tvOS embedder)
- **Fuchsia** → the `flutter-embedder` Bazel workspace, with the app staged
  in as `dartvel_app`
- **VS Code** → `flutter_vscode` extension generator and webview helper
- **Horizon OS** → the Android toolchain. `dartvel build horizon` is the
  Android build with the manifest Meta requires of a 2D panel app, 64-bit, at
  minSdk 32 and targetSdk 34, and the APK is read back with `aapt2` and
  refused when it breaks a Horizon Store rule. Immersive content waits on
  generated JNI bindings over the Spatial SDK or OpenXR
- **visionOS** → the iOS toolchain. Flutter has no visionOS embedder, and
  Apple runs an iPad app on Vision Pro unchanged ("Designed for iPad"), so
  `dartvel build visionos` is the unsigned iOS build, on macOS only. Native
  windows, volumes and immersive spaces wait on an engine that builds for
  `xros` and generated FFI bindings over SwiftUI and RealityKit
- **Android XR** → designed: the Android toolchain with its XR manifest and
  generated JNI bindings over Jetpack XR

The spatial targets are the newest and least proven of these, and they
inherit the rule the rest of the table already follows: `dartvel doctor
--target <t>` reports whether the SDK is present before a build starts, and an
absent toolchain skips with a message rather than failing the build. See XR —
Spatial Presentation for what each one can actually present.

Dartvel shells out to these embedders, adapting their invocation behind the
stable `dartvel build` surface. When an embedder is not installed, the target is
skipped with a clear message instead of failing the whole build, and
`dartvel doctor --target <t>` validates that the embedder is present.

## VS Code Extension

`dartvel build vscode` packages a Dartvel app as a VS Code extension using the
Dartvel fork of `flutter_vscode`. This target is not a raw `flutter build web`.
It follows the extension-host flow:

1. Generate Dartvel routes/client/backend artifacts.
2. Run `dart run build_runner build --delete-conflicting-outputs` so annotated
   VS Code controller APIs produce current bindings. These are
   `flutter_vscode`'s builders; Dartvel's own generation is step 1.
3. Run `dart run flutter_vscode:generate_vscode_extension` so the VS Code
   extension scaffold, webview helper wiring, and typed controller bindings are
   present.
4. Run `flutter pub get`.
5. Run `npm install`.
6. Run `npm run compile` to build the TypeScript extension host package.

Application code uses annotated Dart controller APIs for VS Code commands and
messages, initializes `VSCodeWebViewHelper` in the Flutter webview entry point,
and imports Dartvel through the generated `dartvel_client/dartvel_client.dart`
barrel. Dartvel keeps the fork at
`https://github.com/Danroyal001/dartvel_vscode` and tracks upstream
`SlowGen/flutter_vscode`.

The VS Code target requires Node.js/npm, a project dependency on
`flutter_vscode`, and `build_runner` in `dev_dependencies` so controller
bindings are generated before the extension scaffold compiles. `dartvel build
vscode` validates those dependencies before running the scaffold generator, and
`dartvel doctor --target vscode` reports whether npm is on PATH. After
`npm run compile`, Dartvel validates that a
compiled extension-host JavaScript file exists under `out/` or `dist/`, that
`build/web/flutter_bootstrap.js` exists, and that `build/web/assets/` exists.
Those artifacts must be fresh from the current build invocation, so stale
output from a previous run cannot make the build pass. Verification evidence is
recorded in `docs/build-targets.md`; do not infer future compatibility from
command wiring alone.

## webOS

`dartvel build webos` packages the application for a configured webOS target
(webOS OSE, compatible webOS televisions, and embedded webOS devices), covering
remote-control navigation, television-safe areas, lifecycle integration, media
controls, and fullscreen/kiosk modes.

```yaml
dartvel:
  targets:
    webos:
      profile: television
      architecture: arm64
      fullscreen: true
      input: { remoteControl: true, keyboard: true }
      permissions: [media, network, storage]
```

```text
build/webos/release/
  application.ipk
  manifest.json
  checksums.json
```

## Tizen

`dartvel build tizen` packages the application for the configured Tizen profile
(`television`, `mobile`, `wearable`, `embedded`). Dartvel generates Tizen
manifests, privilege declarations, application identifiers, signing
configuration, remote-control mappings, lifecycle bindings, and native or web
runtime packaging.

```yaml
dartvel:
  targets:
    tizen:
      profile: television
      architecture: arm64
      certificate: environment:TIZEN_CERTIFICATE
      input: { remoteControl: true }
      permissions: [internet, media, filesystem]
```

Output is `build/tizen/release/application.wgt` or `.tpk` depending on the
selected runtime profile.

## Sony Embedded Linux

Sony's Flutter Embedded Linux tooling builds application bundles for embedded
Linux architectures. Dartvel provides three related targets.

**Application bundle** — `dartvel build sony-elinux` builds the app and the Sony
eLinux runner without building an OS image.

```yaml
dartvel:
  targets:
    sony-elinux:
      architecture: arm64        # arm | arm64 | x64
      releaseMode: release
      renderer: egl
      displayBackend: drm
      fullscreen: true
      kiosk: true
      autostart: true
```

```text
build/sony-elinux/arm64/release/bundle/
  dartvel_app  lib/  data/  assets/  manifest.json
```

**Bootable ISO** — `dartvel build sony-elinux-iso` assembles a bootable ISO
(minimal Linux OS, bootloader, kernel, system libraries, Flutter eLinux engine,
Dartvel app, native bindings, device/network configuration, autostart, recovery
and diagnostics) for VMs, development hardware, installation media, and
read-only kiosk installs.

```text
build/sony-elinux/arm64/release/
  dartvel-app.iso  dartvel-app.iso.sha256  build-manifest.json
```

**Flashable disk image** — `dartvel build sony-elinux-img` builds a raw disk
image for SD cards, eMMC, USB drives, and development boards.

```yaml
dartvel:
  targets:
    sony-elinux:
      architecture: arm64
      board: generic-arm64
      image:
        size: 8GB
        filesystem: ext4
        compression: xz
        partitions: { boot: 512MB, root: 3GB, data: remaining }
      application: { autostart: true, restartOnFailure: true, kiosk: true }
```

```text
build/sony-elinux/arm64/release/
  dartvel-app.img  dartvel-app.img.xz  dartvel-app.img.sha256
  partitions.json  build-manifest.json
```

## Build-format relationship

The dedicated commands are equivalent to selecting a format explicitly; the
named commands remain first-class because they are easier to discover and
automate.

```bash
dartvel build sony-elinux            # == dartvel build sony-elinux --format bundle
dartvel build sony-elinux-iso        # == dartvel build sony-elinux --format iso
dartvel build sony-elinux-img        # == dartvel build sony-elinux --format img
```

## Device profiles

Reusable embedded-device profiles capture architecture, board, toolchain,
kernel, display backend, GPU renderer, resolution, orientation, touch/remote
support, network defaults, filesystem, partitions, native capabilities, update
behavior, and startup behavior.

```yaml
dartvel:
  deviceProfiles:
    lobby-display:
      platform: sony-elinux
      architecture: arm64
      display: { width: 1920, height: 1080, orientation: landscape }
      kiosk: true
      input: { touch: true, keyboard: false }
```

```bash
dartvel build sony-elinux-img --device-profile lobby-display
```

## Build validation

Before building, Dartvel validates toolchain availability, architecture and
engine compatibility, platform permissions, native bindings, required system
libraries, signing credentials, device-profile compatibility, and disk-image and
bootloader configuration. Failures are typed and explained:

```text
DV-ELINUX-004
The selected application requires Bluetooth, but the sony-elinux device profile
does not provide a Bluetooth adapter or fallback implementation.
```

The first thing validated is the source itself. Before anything is generated,
`dartvel build` parses every Dart file the project wrote under `lib/`
(generated files excepted, since the build writes them again) and stops on a
syntax error with its file, line and column, exit 65:

```text
❌ 1 syntax error(s) in the project: Nothing was generated or built.
   lib/pages/index.dart:12:18  Expected to find ';'. [expected_token]
```

`dartvel doctor` lists the same errors. They are the Dart analyzer's
(`parseString`), word for word. A CLI binary carries a Rust port of that
parser as a helper program and asks it first which files are clean (it
parses several files at once, one thread per processor, and answers in the
order asked); a file it
flags, declines or dies on is parsed by the Dart analyzer, and only the
analyzer's findings are shown, so the helper can make the check faster and
cannot change what it says. A CLI without the helper (`dart pub global
activate`, `dart run`) parses every file in Dart. `rust/README.md` records
what the port covers and how it is checked against the analyzer.

Validation is also available through `dartvel doctor --target` with
`webos`, `tizen`, `sony-elinux`, `tvos`, `fuchsia`, `vscode`,
`chrome-extension`, `firefox-extension`, `horizon`, `visionos` or a terminal
target.

## Updated build target list

```bash
# Mobile
dartvel build android
dartvel build ios
# Web
dartvel build web
dartvel build web-server
dartvel build fireos
# Desktop
dartvel build windows
dartvel build linux
dartvel build macos
# Terminal (see Terminal Rendering)
dartvel build linux-cli      # also: windows-cli, macos-cli, fuchsia-cli, and -tui
# Headsets (see XR — Spatial Presentation)
dartvel build horizon
dartvel build visionos
# Television, embedded, and extension platforms
dartvel build webos
dartvel build tizen
dartvel build sony-elinux
dartvel build tvos
dartvel build fuchsia
dartvel build vscode
dartvel build chrome-extension
dartvel build firefox-extension
# Complete Sony Embedded Linux system images
dartvel build sony-elinux-iso
dartvel build sony-elinux-img
```

---

# Unified Development, Transparency, and Contracts

Stability: `Contract` · Status: `Partial`

## Unified development

`dartvel dev` owns the complete development loop, watching pages, models, backend
functions, modules, configuration, native bindings, assets, routes, migrations,
AI tools, and home widgets. Change behavior: UI change → Flutter hot reload;
route change → route regeneration and deferred-bundle refresh; backend-function
change → backend reload; model change → schema diff and migration preview;
module change → affected-module rebuild; configuration change → subsystem
reload; Rust/native change → native binding rebuild. Studio and the DevTools
extension expose the same runtime signals the framework uses.

## The project graph has modules and bindings

The graph gains two node types, and the distinction between them is the one the
module system rests on.

**`modules` is public.** Each node carries the module's id, its source
descriptor, resolved version, deployment mode, mount, declared targets,
per-operation target support, capabilities, granted capabilities, store
permissions, and `wrapperHash` where the module was generated.

**`bindings` is internal.** Each node carries its kind, the target and
environment it applies to, the carrier chosen, its source language, the artifact
it binds, and ownership metadata.

`dartvel inspect bindings --json` exists as a **diagnostic surface, not an
API**: the module graph is the semantic application graph, and the binding graph
is an implementation detail beneath it. A tool reading `bindings` to decide
application behaviour is reading the wrong node.

## The editor surface is a plugin, not a language server

Dartvel does not ship a language server. Dart's analysis server exists, and a
second one would be a second implementation of the thing every other rule here
argues against.

What it ships is an **analyzer plugin hosted in the Dart analysis server**, so
every editor with Dart support gets it for nothing: `DV-` diagnostics inline
with the text `dartvel explain` would print, navigation from a generation input
to its generated output through the source mappings the graph already carries,
completion for module surfaces and theme scale values, and the naming rules this
specification states as rules rather than as documentation — a reserved name is
worth rejecting where somebody types it, not in a document they have not read.

## Generated-code transparency

Generated behavior is always inspectable. Dartvel may hide generated output
during normal development but never obscures how an application works; generated
code carries source mappings back to models, pages, functions, annotations,
configuration entries, and module manifests.

```bash
dartvel inspect routes
dartvel inspect model User
dartvel inspect function createOrder
dartvel inspect module store
dartvel inspect transaction
dartvel inspect schema
dartvel inspect generated
dartvel explain DV001
```

### The project graph

Every inspector above answers a question about the same thing: what this
application is made of. That is one artifact, not eight — a versioned
**`DartvelProjectGraph`** carrying routes, models and their fields, backend
functions, jobs, modules, static paths, the schema, migration plans, the
protocol version and its window, memory arenas, 3D scenes, API scopes,
privacy declarations, release plans, analytics events and their consent
categories, feature flags with their owners, expiry dates and rollout rules,
each model's subject path and retention, usage meters and their limits, and
capability metadata, each node keeping the source mapping it was derived from.

The graph is the contract, and `--json` is how it is read:

```bash
dartvel inspect routes --json
dartvel inspect model User --json
dartvel inspect --json            # the whole graph
```

```json
{
  "graphVersion": 1,
  "models": [
    {
      "name": "User",
      "source": "lib/models/user.dart:7",
      "fields": [
        {"name": "email", "type": "String"},
        {"name": "taxId", "type": "String", "sensitive": true}
      ]
    }
  ]
}
```

`graphVersion` is a contract: a consumer that understands version 1 keeps
working, and a breaking change to the shape increments it rather than quietly
reshaping a field.

This ordering is deliberate and is the opposite of how the feature is usually
proposed. `--json` looks like a flag to add to commands that already exist,
but the generators do not share a model of the project — each rediscovers what
it needs from source, so eight inspectors would mean eight partial answers that
disagree at the edges. The graph is the work; `--json` is a serialization of
it. Building it in that order is also what lets the other subsystems stop
re-deriving the same facts: generated span names, stale-flag analysis, image
field discovery and the specification status index are all questions about the
graph.

**Sensitive fields are named, never valued.** `@DVModel.sensitiveField()` is
excluded from logs, AI context, traces, analytics, public serialization,
search, model pages, tables and admin; `--json` output and MCP tool results are
the same kind of surface and are covered by that rule. A sensitive field
appears in the graph as a field that exists, marked `"sensitive": true`, with
no value — the schema is what an agent needs, and the data is what it must not
be handed.

Diagnostics are part of the contract. Every error and warning Dartvel emits
carries a stable code, and `dartvel explain <code>` describes the cause and the
fix. A code is an identifier other tools can match on, so it does not change
meaning between releases.

## Platform compatibility

Every capability carries generated support metadata: `Supported`,
`Supported with limitations`, `Experimental`, `Community supported`,
`Unsupported`. Modules declare required capabilities; a parent cannot mount a
module on a target that cannot satisfy them without a configured fallback.

```bash
dartvel doctor --target android,ios,webos,vscode
```

## Upgrade and compatibility

Dartvel upgrades preserve source, generated-code, protocol, database, module,
plugin, and deployment compatibility. Automated code migrations handle changes
such as `DVStyleModifier → DVModifier`, `.styleModifier() → .modifier()` and
`DV.Storage → DV.FileStorage`. Module manifests declare compatible Dartvel
versions, validated before compiling or mounting.

```bash
dartvel upgrade --plan
dartvel compatibility-check
dartvel migrate-code
dartvel upgrade
```

`dartvel upgrade` downloads the latest CLI release for this host and verifies
its published SHA-256 checksum before installation. The framework transaction
runner installs the binary, ensures PATH and retires stale CLI copies, with
compensations registered before each mutation. A failure restores the original
executables and PATH configuration. Windows retains locked rename-aside images
until a subsequent CLI invocation can delete them. `dartvel update` uses the
same flow, retaining --check and --force. `dartvel updates` ships application
patches.

`dartvel upgrade --plan` plans against the release of the CLI it is run with,
because that is the only release whose floors, constraints and rewrites the CLI
knows; `dartvel upgrade` fetches a newer one first. It writes nothing and lists
each area above: the SDK constraint and the installed Dart and Flutter, each
Dartvel package's constraint and resolved version, shared dependencies, the
names `migrate-code` would rewrite, the generated files this CLI's generator
would change with the lines each gains and loses, the protocol lockfile, and
each mounted module's Dartvel constraints. An area it cannot check is listed as
not checked, never as unchanged, and a project already newer than the CLI is
blocked rather than planned backwards. Upgrading the CLI does not modify
project source or dependencies.

`dartvel upgrade --project` applies the dependency part of the plan: it
rewrites each hosted Dartvel constraint in `pubspec.yaml` that excludes the
CLI's release to a caret on it, does the same in each module whose source is a
folder of the project, and resolves the packages, putting every file back if
they do not resolve. A path, git or overridden dependency is reported and left
alone, and a project newer than the CLI is refused. Because Flutter 3.50
deprecates `package:flutter/material.dart` and `package:flutter/cupertino.dart`
for the `material_ui` and `cupertino_ui` packages, which are copies of those
libraries rather than re-exports, it also adds `material_ui` (and
`cupertino_ui` where a source imports `flutter/cupertino.dart`) at the
versions Dartvel was tested with, resolves, and runs
`dart fix --apply --code=migrate_design_widgets` in the project and each
module that imports either library; an import the fix leaves behind is named
and the command exits 1. The generated client (`lib/dartvel_client`) is not counted: the next
`dartvel routes` writes it again in `material_ui`. Widget tests in `test/` and
`integration_test/` move from `find.byTooltip`, which under Flutter 3.50 finds
nothing on a Dartvel control (its tooltip is excluded from semantics), to
`find.dvTooltip` from `package:dartvel_flutter/testing.dart`, which finds
those and every tooltip `find.byTooltip` did. The rest of the plan is
applied by hand.

`dartvel routes` writes `test/flutter_test_config.dart` in a project with a
`test/` folder and no config of its own. Under Flutter 3.50 a deferred page
library finishes loading in real time while a widget test runs in fake time,
so the config loads every page (`dvLoadDeferredPages(dartvelDeferredPageLoaders)`)
before each test file. A config whose first line is not the generated marker
is the application's and is never touched.

A Dartvel version is `<Flutter major>.<Flutter minor>.<Dartvel release>` from
3.47.0, the release after 0.13.51. A caret does not cross that line, so
`dartvel upgrade --project` is how a project on 0.13.x moves.

`dartvel migrate-code` is a dry run that prints every rewritten line;
`--apply` writes them, and writes nothing if a file changed after the plan was
made. It reads Dart tokens rather than text, so a name inside a string or a
comment is left alone. The rules are the three above plus the names the
packages deprecate with an exact replacement: `@DVSearchable` and
`@DVSensitiveModelField` to their `@DVModel` forms, and the `Debug*` auth,
analytics and push providers to the `Local*` ones. `DV.BlobStorage` is
deliberately not in the list: it is a supported alias, not a name on its way
out, and rewriting it would churn working code for nothing. The deprecated
`AuthFailure.unknownAccount` and `invalidPassword` are not either, because
rewriting both to `invalidCredentials` produces a duplicate case in any switch
that names them.

`dartvel compatibility-check` is described under Protocol Versioning and
Client Compatibility.

## Performance contracts

Dartvel measures application/page startup, web and route bundle size, backend
cold start and request overhead, serialization overhead, signal rebuild counts,
database query counts, model sync latency, memory usage, generated-code size,
module loading, SSG build duration, and server-render duration. Generated
diagnostics include N+1 queries, unbounded collections, excessive signal
rebuilds, route bundles over budget, blocking work in backend functions, module
dependency cycles, uncompressed large model images, and non-deterministic SSG
queries.

```bash
dartvel analyze performance
dartvel build --report
dartvel benchmark
```

Only `dartvel analyze performance` exists. It reads what a running
application measured and prints the findings. `dartvel build --report` and
`dartvel benchmark` are designed and have no command yet.

## Pluggability and escape hatches

Dartvel is opinionated but every major subsystem is pluggable: any Flutter
widget (`DVBox(ExistingFlutterWidget())`), any Dart package, raw SQL, existing
state-management libraries, custom HTTP behavior, native FFI/JNI/Rust, external
services, custom build hooks, platform-specific projects, custom
serializers/databases/deployment adapters, and custom UI systems. A plugin may
contribute pages, models, backend functions, cron functions, signals, modules,
native bindings, providers, storage/database/auth/deployment adapters, Studio
panels, analyzer rules, and build hooks. Raw HTTP behavior stays on
`@DVBackendFunction`, so no separate raw-route abstraction is required.

---
# Generated Code Determinism

Stability: `Draft` · Status: `Partial`

Unified Development promises generated code is inspectable: real Dart, in the
repository, with source mappings back to what produced it. Inspectable is not
the same as reviewable. A team adopting Dartvel into an existing application
reads diffs, and generated output that reorders itself, restamps itself, or
changes shape between generator patch versions makes every pull request
unreadable — which trains reviewers to skip `dartvel_client/` entirely, and
then the transparency the section promised is worth nothing.

## The contract

Identical inputs produce **byte-identical** output. That is the whole of it,
and everything below is a consequence:

- **Stable ordering.** Anything derived from a directory listing, a map, or a
  set is sorted before it is written. A filesystem that enumerates in a
  different order on another machine must not produce a different file.
- **No timestamps, no build ids, no machine names, no absolute paths.** A
  value that changes when nothing changed is a value that rewrites every file
  on every build.
- **One version record.** The generator's version is written once, in a header
  the file already has, so a generator upgrade produces one deliberate diff
  rather than a header change per file.
- **Formatted on the way out**, with `dart format`, so the output does not
  reformat under a reviewer's editor.

## What this is fixing

Today every generated file opens with a line of this shape:

```dart
// BUILD: 2026-09-11T21:14:10.766826Z#1789161250766
```

It is a wall-clock stamp taken once per generation and written into each file,
so **every regeneration modifies every generated file** whether or not
anything about the project changed. A team cannot tell a real change from a
rebuild, `git status` is never clean after a build, and a reviewer learns that
the whole directory is noise. The build id is not useless — it belongs in the
build's own record, where Unified Development already keeps provenance — it
just must not be in the files.

## Stale output is a failure, not a warning

```bash
dartvel generate --check
```

Regenerates into a scratch location and compares. Identical, it exits zero;
different, it fails and prints the paths, which makes stale committed output a
CI failure rather than something discovered when a reader wonders why the
router disagrees with the pages. This is the same shape as
`dart run tool/spec_status_check.dart`: a claim checked mechanically rather
than by discipline.

A `CODEOWNERS` template for the generated directory ships with the scaffold,
so review of generated output is routed rather than assumed.

## Generator upgrades that change shape

A generator that never changed its output would never improve. When an upgrade
does change shape, `dartvel upgrade --plan` lists it with the diff it will
cause, so the change arrives as a reviewed step rather than as an unexplained
thousand-line commit. That is the same plan-before-acting rule the migration
planner and the deploy gate already follow.

## Generated modules are generated code

A module wrapper generated from a foreign source is subject to this section in
full: byte-identical output from identical inputs, stable ordering, no timestamps
or absolute paths, formatted on the way out, `dartvel generate --check` in CI.

Two things are specific to it. **The inputs include the source artifact**, so the
identity of a generated wrapper is `hash(sourceDigest, generator version,
normalization rules, declared targets)` and is recorded as `wrapperHash` in
`dartvel.module.lock`. And **generation must be machine-independent**: the same
source on a developer's laptop, in CI, and on a Cloud worker produces the same
wrapper. A generator that reads an installed SDK's local path, a locale, or an
environment variable into its output violates this, which is `DV-BIND-002` and is
caught by generating twice in different working directories.

**Build artifact identity is separate from wrapper identity.** A compiled `.so`,
`.aar` or `.xcframework` is not required to be byte-identical — toolchain
reproducibility is not Dartvel's to promise — and is tracked by its own digest.
Conflating the two would make the determinism contract unkeepable and therefore
worthless.

Generated wrappers are framework-owned. They are readable, diffable and checked
in like the rest of `dartvel_client/`, and they are not hand-patched: a patch is
erased on the next generation. Customization is composition — a normal Dartvel
module that mounts the generated one and exposes the surface it wants. That is
the same answer the rest of the specification gives, and it is the reason there
is no `dartvel eject`.

## Diagnostics

| Code | Reason | Level |
|---|---|---|
| `DV-GEN-001` | committed generated output is stale; run the generator | build `error` (`--check`) |
| `DV-GEN-002` | generated output differs between two runs on the same input | build `error` |
| `DV-GEN-003` | a generator upgrade changes output shape; see the plan | `info` |

`DV-GEN-002` is the one that keeps the contract honest. A determinism promise
nothing verifies is the kind of claim this specification has already had to
withdraw elsewhere: generating twice and comparing is cheap, and it is the only
thing that catches an unsorted map before a reviewer does.

## Deliberately absent

- **Checking generated code into review as if it were written.** It is
  reviewed as output — read to confirm it matches the input, not edited.
- **A diffing format of Dartvel's own.** `git diff` is the tool; the work is
  making the output worth diffing.

---


# Documentation Generation

Stability: `Draft` · Status: `Partial`

The Platform API section generates a developer portal for the people outside
the application — OpenAPI, the event catalog, keys and usage. The team inside
it has nothing. There is no reference for its own models, functions, routes,
jobs, policies and modules, no place decisions are recorded next to what they
decided, and no documentation site that stays true because it is built rather
than maintained.

The material already exists. The project graph carries every one of those
nodes with the source mapping it came from, and `dartvel explain` already turns
a diagnostic code into a sentence. Documentation here is a second rendering of
data the framework already holds, not a second copy of it maintained by hand —
which is the only version that stays true, because the alternative goes stale
on the first refactor nobody remembers to document.

```bash
dartvel docs             # build the site
dartvel docs --serve     # and watch, for writing against
```

## What it renders

- **Models and fields**, with types, relations, policies and generated
  surfaces. Sensitive fields are **named and never valued** — a documentation
  site that printed an example row would be the leak the annotation exists to
  prevent, and example data is generated from the field's type rather than
  from the database.
- **Backend functions**, with their signatures and the request-lifecycle
  stages they pass through, so "what runs before this" has an answer that is
  not a reading of the middleware chain.
- **The route index**, including generated model pages and static paths.
- **Jobs and cron**, with their schedules and the per-target honesty
  `@DVClientCron` already carries, because "every five minutes" means
  different things on a phone and a server.
- **The policy matrix** — who may do what, as a table rather than as
  annotations scattered across files.
- **The module map**, including what each module was granted at its mount
  point, which is where a reader asks the question Module Distribution and
  Trust answers.
- **The diagnostics glossary**, from the same registry `dartvel explain`
  reads.

## Decisions live beside what they decided

Architecture decision records are markdown in the repository, and the build
links each to the graph nodes it names — a decision about the checkout flow is
reachable from the checkout route and from the models it touches. A decision
nobody can find from the code it constrains gets re-litigated every year,
which is the failure this exists to prevent.

## One body of data, two readers

The AI section assembles project context for a model; this assembles a site
for a person. They are the same graph rendered twice, and they must not drift:
a fact true in one and stale in the other is worse than either alone, because
whichever the reader trusts is now a coin flip. The site is a federated
micro-site, like the status page, so it mounts inside the application it
documents and inherits its authentication — internal documentation is usually
not public, and a separately hosted copy is one nobody updates.

## Diagnostics

| Code | Reason | Level |
|---|---|---|
| `DV-DOCS-001` | a decision record names a node that no longer exists | `warning` |
| `DV-DOCS-002` | a documented surface has no source mapping to render from | `warning` |

Both are drift, which is the only failure a generated site can have: it cannot
be out of date with the code, so what it can be is pointed at something gone.

## Deliberately absent

- **Prose Dartvel writes for you.** The site renders structure; the sentences
  explaining *why* are the team's, in decision records and doc comments.
- **A hosted documentation product.** It builds a site; where it is served is
  the deployment's business.
- **A second source of truth.** Nothing here is authored twice. A field's
  description is its doc comment, read from the source.

---

# Coding Agent Documentation

Stability: `Draft` · Status: `Partial`

Dartvel is a framework a coding agent builds with, so the project has to tell
that agent the rules. It did not. `dartvel create` wrote a `README.md` and
nothing else, and eleven tools each wanted a differently named file to be told
the same thing — `AGENTS.md`, `CLAUDE.md`, `GEMINI.md`, `CONVENTIONS.md`,
`.cursorrules`, `.windsurfrules`, `.clinerules`, Kiro steering, Copilot
instructions, a Cursor rule file. Whichever file a project happened to have was
what the agent got; the rest inferred the rules for itself, and inferred them
from whatever it could read.

Next.js solved the version half of this in 16.3: `next dev` keeps a generated
block in `AGENTS.md` matched to the installed package, so the rules an agent
reads are the rules of the version actually in `node_modules`. The same answer
fits Dartvel, because the failure is identical — a rules file written for a
Dartvel that is not the Dartvel installed is worse than no file, since an agent
treats it as current.

`dartvel create` and `dartvel init` write the block; `dartvel dev` refreshes it.

## One source, generated copies

The block is rendered once, from `docs/agents/rules.md` shipped with the CLI,
and every file gets a copy of it. The copies are generated, so they cannot
drift: there is no eleventh copy to keep in step because there is no eleventh
copy to edit. A rule that changes in one version is in every file the next
`dartvel dev` runs, or the version is wrong.

Tools that read the project root's `AGENTS.md` — Codex, OpenCode, Devin and
ChatGPT — get no file of their own. Four more copies would be four more files
that can disagree with the canonical one, so `AGENTS.md` names the tools it
serves and a test holds that list to what the writer actually writes.

`.aider.conf.yml` is YAML, not markdown: a `#` line in it is a comment, so
markdown rules pasted there are either a parse error or something aider never
reads. It is written as a `read:` list pointing at the files that hold them,
and a refresh appends that list to a developer's existing configuration rather
than replacing it, because the same file carries their model, endpoint and API
key settings.

## The block, and what a refresh will not touch

```markdown
<!-- dartvel:begin agents -->
... the rules, the version they were written for, where to read more
<!-- dartvel:end agents -->
```

Everything between the markers is Dartvel's and is replaced. Everything outside
them belongs to the project and is never read again: a team that wrote "do not
merge without a review" above the block keeps it. A file that had no block
gains one below its existing text, so a `CLAUDE.md` written before Dartvel was
adopted is not overwritten — clobbering a project's own rules is the one
outcome this must never have.

The merge emits exactly one trailing newline, so a refresh that changes nothing
writes nothing: twelve rewritten files on every `dartvel dev` start would train
everyone to ignore the line it prints when something did change.

Every `dartvel dev` refreshes it, `--release` included, and none of the
argument checking comes after the first write: a command that fixed a project's
documentation and then rejected its arguments has half-run, and that half is the
one nobody can undo from the command line.

The block names the documentation shipped with the installed CLI when there is
one beside it, because that describes the API as this version has it rather
than as the newest website describes it. When there is not — a CLI running from
a checkout without its `docs/` — the block names `dartvel docs`, which builds
the project's own reference from its graph. It never prints a path that does not
exist.

## Where the rules come from

`docs/agents/rules.md` in the CLI package. It is the load-bearing half of this
repository's own rules — the barrel import, data models as the only way to
write data, typed routes, private annotation inputs, one generator, FFI rather
than platform channels — because those are the rules an agent breaks without
being told, and they are the ones a code review would otherwise catch. The
body of Dartvel's development conventions is not copied into every project; it
is about this repository, and a project generated from it would inherit
constraints that are not its business.

When the installed package ships no rules file, a short fallback block still
goes out, so an agent opening a project gets the shape rules rather than
nothing. Where the rules came from is reported by the sync, because a project
quietly pointed at another version's rules is how the drift this section exists
to stop starts.

## Deliberately absent

- **Agents running the application.** This is documentation for agents building
  it. An agent a product serves to its users is the AI section's business, over
  `DV.AI.registerTool`, and it is a different surface with different rules.
- **Prose the agent must obey.** The block states rules. An agent that needs to
  be *told* to follow them is a different product, and one the specification
  does not want.

## What is designed and not built

The block is the first of five pieces, and it is the only one that ships. The
rest are designed here and have no code:

- **Opinionated architecture documents**, written into every project at
  `docs/architecture/` — initialisation, data, HTTP, UI, naming, setup, Git
  and process — because a project without them has agents that agree about the
  API and nothing else. They are generated from the project graph where the
  graph knows the answer, and written where it does not, which is the only split
  that keeps them true.
- **`SKILL.md` per module**, synced by `dartvel agent skills sync`, so an agent
  working on one module is given that module's public surface rather than the
  whole application's.
- **`dartvel agent status`, `dev`, `smoke`, `screenshot` and `logs`** — the
  commands that let an agent see what it built. A framework that asks an agent
  to write code and never shows it running has left the last step to a human.
- **`llms.txt` and `llms-full.txt`** for web builds, so a model can be pointed
  at a project's own pages rather than at a marketing site. They are rendered
  from the same `DVSitePages` graph the sitemap is, because a second list of
  pages maintained by hand is a second thing to go stale.

---
# Agent Driver

Stability: `Draft` · Status: `Partial`

A coding agent that has built a page should be able to open it, look at it,
use it, and read what happened, on whatever target the page runs on, through
one small set of operations that are the same on every one. A framework that
asks an agent to write code and never shows it running has left the last step
to a human.

The operations belong to the **driver**: development tooling over a running
application. It is never part of what an application imports to run.

## One tree, and it is the semantics tree

The driver reports the semantics tree, which is what a screen reader reads and
what a keyboard reaches. It does not invent a second description of the
screen, so the accessibility rules Dartvel already enforces (tooltips that name
controls, labelled inputs, the accessibility audit) are also what make a page
usable by an agent. A control an agent cannot find is one a screen-reader user
cannot find either.

```json
{
  "treeVersion": 1,
  "host": "vm",
  "nodes": [
    { "ref": "n7", "role": "button", "label": "Place order",
      "state": { "enabled": true, "focused": false },
      "actions": ["tap"], "rect": [24, 612, 312, 48], "parent": "n3" },
    { "ref": "n8", "role": "textField", "label": "Password",
      "sensitive": true, "state": { "enabled": true, "focused": false },
      "actions": ["tap", "type"] }
  ]
}
```

- `treeVersion` changes only on a breaking change to this shape.
- `rect` is in logical pixels, for reading layout, never for aiming.
- **A sensitive field is named, never valued.** An obscured field appears as a
  node marked `"sensitive": true` with no `value`, whatever was typed into it.

## The operations

| Operation | What it does |
|---|---|
| `status` | the host, how many nodes the tree has, and the warnings and errors logged since the last `status` |
| `tree` | the semantics tree, whole or from a `ref` |
| `find` | the `ref` of the first node with a label (and a role, when given) |
| `tap` | activates a node, as a tap or Enter would |
| `type` | sets the text of a field, focusing it first when it must be |
| `scroll` | scrolls the scrollable that holds a node one page toward a direction |
| `wait` | returns once no frame and no animation is pending; on timeout says what is |
| `logs` | log records since a cursor, redacted as everywhere else |

Operations take a `ref`, never a coordinate: a tap aimed at pixels passes on
the screen it was written on and misses on the next. A `ref` names a node; a
`ref` for a node that is gone is `DV-DRIVER-002` rather than a tap on whatever
now sits there, and a node that cannot take the action says why
(`DV-DRIVER-003`: disabled, or the actions it does take). `wait` does not sleep:
it returns when the app has settled, and on timeout fails with `DV-DRIVER-004`
naming what was pending, because "timed out" alone sends an agent back to
adding a longer wait.

The driver acts through semantics actions rather than a test framework's
taps, so the same code drives the headless test host and, next, a development
build on a device or in a browser.

## What ships: the headless host

```dart
testWidgets('a customer places an order', (WidgetTester tester) async {
  await tester.pumpWidget(createDartvelApp());
  final DVDriver d = DV.Test.driver(pump: tester.pump);
  try {
    await d.tap(d.find(role: 'button', label: 'Place order')!);
    await d.wait();
    expect(d.find(label: 'Order confirmed'), isNotNull);
  } finally {
    d.dispose(); // the driver keeps the semantics tree alive
  }
});
```

`pump` advances frames on the test host; without it the driver waits in real
time. Tests: `packages/dartvel_flutter/test/agent_driver_test.dart`, including a
page built from `DVBox` and `DVText` controls and inputs.

## Designed and not built

- **Development builds on real hosts** (web first, then Android, iOS and
  desktop), reached through the same Dart VM service `dartvel dev` uses, paired
  with a fresh key per run. A release build compiles the driver out, and a
  release artifact carrying driver symbols is a build error (`DV-DRIVER-001`);
  the driver refuses to attach to a non-development environment
  (`DV-DRIVER-007`).
- **`go`** (a typed `DVRoutes` member, never a path string), **`clock`** (read
  the app's time; advance it on the headless host, `DV-DRIVER-005` elsewhere)
  and **`screenshot`** (sensitive nodes masked; refused with `DV-DRIVER-006` when
  one cannot be).
- **`dartvel mcp` tools** for each operation, in the framework registry, never
  in the application's own tool registry.
- **`dartvel agent status|dev|smoke|screenshot|logs`**, built from these
  operations; `smoke` visits each route that needs no parameters and fails on
  an empty tree, an unlabelled control (`DV-DRIVER-008`) or a warning.
- **`DV.Test.scenario`**: one file run on the headless host and, unchanged,
  against a development build on a real host, reporting a matrix of hosts.

## Diagnostics

| Code | Reason | Built |
|---|---|---|
| `DV-DRIVER-001` | a driver was requested of a release build | no |
| `DV-DRIVER-002` | the `ref` names no node in the current tree | yes |
| `DV-DRIVER-003` | the node cannot take that action; the reason is named | yes |
| `DV-DRIVER-004` | `wait` timed out; what was pending is named | yes |
| `DV-DRIVER-005` | this host does not support the operation | no |
| `DV-DRIVER-006` | a screenshot was refused because a sensitive node could not be masked | no |
| `DV-DRIVER-007` | the driver declined to attach to a non-development environment | no |
| `DV-DRIVER-008` | `smoke` found an interactive node with no label | no |

## Deliberately absent

- Coordinate input, and a tree format of the driver's own.
- Operations that run application code: an agent that needs the application
  to do something calls the application's tool; one that needs to see it uses
  the driver.
- Reading sensitive values through the driver.
- `DV.Agent` or any runtime namespace for agents in the application surface.

---

# Roadmap

Accepted 1 October 2026, after comparing Dartvel with Expo SDK 58, Next.js 16.3, Qt 6.11, Flutter Agent Kit
and ApparenceKit. Each item becomes, or extends, a section of this specification and lands as its own pull
request; the section it lands in carries the usual Stability and Status labels, and this list says only what
was decided and in what order. Nothing here is claimed as shipped until its section says so.

Every item is framework-level, generic for every Dartvel project, and must pass the Definition of done in
~/agent-context/AGENTS.md (one render path, own URLs, keyboard and screen-reader accessible, checked in a
real browser on a web-server build, diffed against live, README + NEW_SPEC + site docs + CHANGELOG in the
same PR, no over-claiming). Background: ~/dartvel-proposals/2026-10-01-competitive-proposal.md.

## Track A: agents and docs (beats Flutter Agent Kit, matches Expo/Next.js agent tooling)
1. `dartvel create`/`init` set up every major agent: AGENTS.md, CLAUDE.md, GEMINI.md, .cursor/rules,
   .github/copilot-instructions.md, .devin, OpenCode and ChatGPT/Codex config, all pointing at one source.
   `dartvel dev` keeps a version-matched block updated, pointing at the docs bundled with the installed
   Dartvel version (like Next.js 16.3).
2. Opinionated architecture docs written into every project: initialisation, data, HTTP, UI, naming,
   setup, Git, process (plus Dartvel-specific: models, backend functions, Studio, modules).
3. Skills (SKILL.md) shipped inside each module and collected by `dartvel agent skills sync`: auth,
   routing (the 5 router integrations), local and cloud data, payments, ads, push, AI chat, analytics,
   translations, crash reporting, structured reporting and logging, maps, camera, onboarding, offline,
   Studio.
4. `dartvel agent status|dev|smoke|screenshot|logs` on top of `dartvel mcp`.
5. Much more complete llms.txt / llms-full.txt for web builds (every page, model, API and doc section).

## Track B: speed and navigation (Next.js parity)
1. Build cache for every platform target (web, web-server, Android, iOS, desktop): repeat builds reuse
   unchanged artifacts; target dartvel.dev repeat web-server build under 3 minutes. CI cache recipes
   (GitHub Actions, GitLab, Codemagic) written by `dartvel create`.
2. Render on first request, then cache (ISR with an instant shell) for web-server builds.
3. Instant navigation tooling: `dartvel dev` insights that flag navigations blocking on the network,
   a navigation inspector that pauses at the loading shell, and `DVTest.instant()` that fails a test
   when a navigation stops being instant.
4. Device dashboard: `dartvel dev` + Flutter DevTools and the inspector, wired together: running
   simulators/emulators/Preview devices with live screen, CPU, memory, network.

## Track C: native reach
1. App Intents (iOS: Siri, Shortcuts, Spotlight, Apple Intelligence) and Android App Functions /
   Jetpack Compose surfaces, generated from `@DVAITool` on functions. No separate DVAppIntents API
   (owner, 2026-10-01). Backend functions turn it on in their own declaration, e.g.
   `@DVBackendFunction(aiTool: ...)`, instead of being annotated twice; `@DVAITool` stays for other
   functions. One declaration feeds the AI tool registry, MCP, App Intents, App Functions and
   WebMCP: web builds (static and web-server) automatically expose the same tools to in-browser
   agents through WebMCP (`document.modelContext.registerTool`, a W3C Web Machine Learning
   Community Group draft, https://webmachinelearning.github.io/webmcp/; earlier drafts named it
   `navigator.modelContext`), with the tool's policy and auth enforced exactly as for the backend
   call. No extra annotation. **Built (WebMCP):** every AI-tool backend function is registered by the
   generated `web_mcp.g.dart` from the web runtime, calling the same generated client function the
   app calls (so its route, policy and CSRF decide), with a JSON Schema and arguments refused by
   name; feature-detected, so a browser without WebMCP and every non-web target register nothing.
   `@DVAITool` on a function that is not a backend function stays in the backend registry only.
2. `@DVHomeWidget.liveNotification` (not "Live Activity": avoid Apple's term): Live Activities and
   Dynamic Island on iOS, and live-activity-style ongoing notifications on Android (Material look) and
   the equivalent on desktop and web, each in the platform's own look.
3. Platform views plus `DVPreferredRenderingMode` on DVBox/DVText and other primitives:
   `.preferPlatformNative`, `.auto` (framework picks per area/use case), `.default` (Flutter-rendered).
 4. Finish Home Widgets as *Home Widgets* now specifies: lowering to Glance, SwiftUI, ProtoLayout and Adaptive Cards, snapshots, the app-group scope, native action clients and the generated WidgetKit target.

## Track D: ecosystem and adapters
1. `dartvel add <package>`: the Dartvel ecosystem command (modules, plus wrapping pub.dev and native
   packages through the module system).
2. Hosting adapters around the one binary: `.htaccess`/PHP shim so cPanel/shared hosts (e.g. Namecheap)
   route to the binary or static output, plus adapters for common hosts; docs per host.
3. Auth adapters: Firebase Auth and Supabase Auth as DVAuthProvider adapters; add Sign in with Apple,
   Facebook, X/Twitter and phone (SMS OTP) sign-in. Model storage adapters: Firestore and MongoDB beside
   SQL and the existing NoSQL support.
4. Observability and analytics adapters: Sentry, Mixpanel, Firebase Analytics, Meta Pixel + Conversions
   API, PostHog, behind the existing consent model.
5. Growth screens, editable in Studio: onboarding with permission explainers, in-app review prompts,
   feature voting, paywalls (RevenueCat-compatible entitlements), AI chat page. The built-in notification
   model gets its own predesigned `.Page` (notification history) tailored to each platform, extendable
   and customisable like any model page.
6. `dartvel create --template saas|consumer` that assembles the above.

## Order
A and B first (they make every later PR faster and better). C and D after, one PR per numbered item.

# Side Effort: The Dart and Flutter Stack in Rust

Stability: `Draft` · Status: `Partial`

**Not shipped.** Nothing in this section is in any Dartvel release except
what has graduated into `rust/` (the scanner, parser and AST builder behind
the CLI's syntax helper; see `rust/README.md`).

Built so far, under `experiments/` on `main` (`experiments/README.md`): file-by-
file Rust ports of `_fe_analyzer_shared` (scanner, parser), `analyzer` (AST,
`AstBuilder`, diagnostics, visitors, element model, parts of resolution),
`kernel` (AST and `.dill` reader and writer), the VM's AOT type-flow analysis,
parts of `dart:core` (`Uri`), the first pieces of `dart_style`, and the
Flutter engine's `fml`, Impeller geometry and the start of the display list;
the Phase 0 size measurement (`experiments/rust_stack`); and the oracle harnesses
(`experiments/oracles`). The `.dv` optional-semicolon converter, which
round-trips 99.98% of 9,941 files from the Dart SDK, Flutter and Dartvel byte
for byte, started here and graduated into the CLI on 25 December 2026 (see
*The `.dv` Language*). Third-party ports such as
`dartr` are prior art only.

A side effort, run beside the Roadmap and never ahead of it: a 1:1 port of the
Dart and Flutter implementation stack to Rust. The full programme is
`docs/proposals/2026-10-29-dart-flutter-rust-stack.md`; this section states only
what binds the rest of the specification.

- **What is ported.** Implementation only: the Dart VM, the `dart:io`
  embedder, the compiler front end and kernel, the analyzer and its server,
  the linter and formatter, dart2js, dart2wasm, DDC, `dartdev`, DDS, pub, the
  Flutter engine and `flutter_tools`, about 2.52 million lines measured on
  29 October 2026. The `dart:*` library sources, the Flutter framework and the
  web engine are API surface and stay Dart, byte for byte upstream's.
- **The bar.** A component replaces its upstream counterpart in a Dartvel
  release only when it is compatible (upstream's own test suites unmodified,
  plus differential runs against upstream as the oracle), faster and no larger
  in peak memory on published benchmarks, and memory-safe outside a counted,
  verified `unsafe` core. A claim without its proof is not made.
- **Where the code lives.** On `main`, under `experiments/`, labelled not
  shipped: each Rust crate at `experiments/dart_sdk/<path>/rust` or
  `experiments/flutter/<path>/rust`, the path of the upstream file it ports
  (Dart SDK `ceea75dd2b82`, Flutter `c3f5b027df2b`), in two Cargo workspaces
  of their own that the CLI build never builds, tests or publishes; and the
  Dart tooling (measurement, oracle harnesses).
  The full upstream checkouts the oracle tests run against stay on branch
  `feat/rust-stack-experiments`. No component gets a repository of its own.
  `experiments/` sits outside the pub workspace and every published package,
  and nothing outside it depends on it. A piece graduates into `rust/` only as
  a drop-in for something a release ships, with upstream's tests passing,
  and with the Dart it replaces still in the build and deciding until the
  port is proven.
- **How it reaches applications.** Through the existing `dartvel` commands.
  `dartvel doctor` reports which implementation runs each step, and upstream
  stays selectable per component until that component meets its bar.
- **Order.** Phase 0 first: measure every component, build each oracle
  harness, commit speed and memory baselines, and measure how much of a
  Flutter app's memory the partitioned-memory track could take away from the
  GC. Its numbers replace the proposal's estimates before any port starts.

Deliberately absent: subsets or look-alikes of Dart, rewriting the
`dart:*` sources or the Flutter framework, removing the GC for programs that
need one, and optional semicolons in `.dart` files (they belong to `.dv`;
see *The `.dv` Language*).

# The `.dv` Language

Stability: `Draft` · Status: `Partial`

Accepted 30 October 2026. `.dv` has two layers, decided per library by what
it uses:

| Layer | What it holds | What happens to it | Status |
|---|---|---|---|
| **Lowered** | Optional semicolons, `data class`, tagged unions, union types, `as?` | Turned into plain Dart beside the `.dv` file, then the stock toolchain | Shipped 25 December 2026 (*The lowered layer* below) |
| **Native** | `struct`, fixed-width numbers, ownership, `nogc`, effects, contracts, `unsafe`, Rust and C source | Compiled natively by `dartvel compile` | Designed; nothing built, and nothing starts before the Rust stack side effort reaches full compatibility with Dart and Flutter |

A library that uses any native feature is compiled natively. Every other
`.dv` library is lowered, so for it the native layer's rules below do not
apply: it becomes Dart and is handed to the Dart tools like any other file.

## The lowered layer

The owner's description, 17 November 2026: `.dv` is "Dart++", the syntax the
Dart team has not shipped, starting with the union types everyone asks for.
The design is `docs/proposals/2026-11-17-dv-language.md`; what ships is
`docs/dv/README.md`, and the compiler is `packages/dartvel_cli/lib/src/dv/`.

- **Strict superset.** Every Dart file is a `.dv` file with the same
  meaning, and lowers back to itself byte for byte. Each addition is invalid
  Dart today, so it cannot change the meaning of Dart code. If Dart ships a
  feature, `.dv` follows Dart.
- **Lowered before anything else sees it.** `lib/src/user.dv` becomes
  `lib/src/user.dart`, beside it, with a header naming the `.dv` file, and a
  Source Map v3 in `.dart_tool/dartvel/dv/` from every position of the Dart
  back to the `.dv` position that produced it. The analyzer, the compilers,
  Flutter and pub only ever see the Dart. A hand-written `.dart` file of the
  same name is an error and is never overwritten.
- **One generator.** `dartvel build`, `dartvel dev` and `dartvel routes` lower
  `.dv` files before any other generation, with no `build_runner`, so a page,
  a data model or a backend function can be a `.dv` file; `dartvel dev`
  reloads on a `.dv` change anywhere under `lib/`. A project with no `.dv`
  file writes nothing.
- **Interop both ways.** A `.dv` file imports Dart (and other `.dv` files by
  their `.dv` name); Dart imports a `.dv` library through its `.dart` file.
- **Leave any time.** `dartvel dv to-dart` replaces every `.dv` file with its
  Dart, and the project builds with the stock tools and no Dartvel.

| Feature | `.dv` | Lowers to |
|---|---|---|
| Optional semicolons | a line end | the semicolon, under Go's rule adapted to Dart (`docs/dv/semicolons.md`) |
| Data classes | `data class User(String name, {String? email})` | a `final class` with a primary constructor, `==`, `hashCode`, `toString`, `copyWith` |
| Tagged unions | `typedef Shape = Circle(double r) \| Square(double s)`, or `case` members in a `sealed class` | a `sealed class` and one final data class per case, matched exhaustively by Dart's `switch` |
| Union types | `typedef Id = int \| String` | an alias of the members' common supertype; `is Id` checks each member; a checker on the resolved Dart holds arguments, typed variables, assignments, returns and list elements to the members, requires a `switch` to handle every member and adds the `_` arm Dart needs |
| Safe cast | `value as? int` | a `switch` that gives `null` instead of throwing |

Errors point at `.dv` lines: the `.dv` compiler's own (`dv_...` codes), the
union checker's, `dartvel dv analyze` for the analyzer's, and the language
server (`dartvel dv lsp`, used by the VS Code extension in
`tool/dv_vscode/`), which wraps Dart's analysis server and maps
diagnostics, hover, go to definition, references, completion, signature help
and highlights through the source maps. `dartvel create --dv` scaffolds a
project whose pages, backend functions and `main` are `.dv`.

Not built yet: parameter destructuring, the pipe `|>`, `when`/`if`
expressions, `derives`, function clauses, inline and generic union types, a
`.dv` formatter, publishing without the `.dv` files, and rename, code actions
and formatting in the language server. Dart callers of a `.dv` library see a
union as its supertype, with no check: the price of plain Dart.

## The native layer

`.dv`'s native layer is Dartvel's native language, a strict superset of Dart
in the way C++ is of C: any Dart library renamed to `.dv` compiles and
behaves as it did, and on top of it come features plain Dart cannot compile,
and cannot safely ignore either, whether run by the stock toolchain or by
Dartvel's Rust one. A `.dv` library that uses them is never handed to a Dart
compiler.
Dartvel's toolchain compiles it ahead of time to native code: a shared
library with a generated C header on native targets, a WebAssembly module
(see *WebAssembly* below), or static linking into a Dartvel build.
Source files are compiled with `dartvel compile` (`exe`, `lib` for a shared
library and header, `wasm`, `wasi`), Dartvel's equivalent of `dart compile`.
`dartvel build` stays what it is, the command that builds Dartvel apps and
stays Flutter-compatible; it compiles a project's `.dv` libraries by calling
`dartvel compile`, never the other way round. That also gives Dart and
Flutter something they lack, native libraries written in a Dart-shaped
language.

## The boundary

- **`.dart` stays plain Dart.** A `.dart` file in a Dartvel project compiles
  with the stock Dart and Flutter toolchains, byte for byte as it would
  without Dartvel. No `.dv` feature ever appears in one.
- **`.dart` reaches `.dv` through FFI.** For every `.dv` library, Dartvel
  generates a Dart binding over `dart:ffi` (and the web's Wasm interop), shipped
  as a native asset. In a Dartvel app it is exported from the generated
  `dartvel_client` barrel. Any plain Dart or Flutter program can load the same
  shared library and binding without Dartvel installed.
- **Calls go both ways.** `.dv` code calls back into Dart through generated
  `NativeCallable`s. Values cross by value (structs, fixed-width numbers) or
  as owned handles whose lifetime the binding manages, never as raw pointers
  in application code.
- **Not `.dv`, because they stay compatible:**
  - the `dartvel:no-gc` pragma and other `@pragma`s, which plain Dart ignores;
  - `DV.Rust`, which keeps working from plain Dart and Flutter (`.dv` only goes
    deeper with it);
  - anything expressible as an annotation, a generated API or a library.
- **The two layers.** Every lowered-layer feature (*The lowered layer*
  above) turns into Dart a Dart compiler runs. Only a library that uses a
  native feature below cannot be converted, and is compiled natively
  instead.

## Features

Each one is checked by the compiler, not by convention, and earns its place
only with a measured claim against the same code in plain Dart.

| Feature | What it is | What it is for | How it is proved |
|---|---|---|---|
| `struct` | Value types with several fields and no identity, stored inline in arrays, fields and stack frames, with no object header and no GC | Geometry, colours, matrices, vertices, packets: the millions of tiny objects graphics and data code allocates | Bytes per element and allocation counts; `List<Vec2>` of a million is 16 MB, not about 48 |
| Fixed-width numbers | `i8`–`i64`, `u8`–`u64`, `f32`, `f64`, and SIMD vectors (`f32x4`, `i32x8` and so on), with wrapping, checked or saturating overflow chosen per operation | Image, audio, codec, ML and maths kernels; layouts identical to Rust's and C's | Memory per field and kernel benchmarks against `int`, `double` and `typed_data` |
| Ownership | `owned`, `move` and borrows, and destructors that run on scope exit | Files, sockets, GPU textures and native memory freed deterministically, with no use-after-free, double free or leak | Use after move and outliving borrows are compile errors; leak counts in tests are zero |
| `nogc` as a rule | A function or block the compiler rejects if anything in it, transitively, can allocate or reach the GC | Audio callbacks, frame-critical rendering, input and real-time loops with bounded latency | A compile error on any allocation, and measured worst-case latency. The `.dart` pragma stays a hint; this is the guarantee |
| Effects | `pure`, `noalloc`, `nothrow` and `const fn`, checked transitively | `const fn` runs at compile time, replacing code generators with faster builds and smaller binaries; `pure` lets the compiler cache and reorder; `nothrow` gives certification analyses control flow they can trust | Violations are compile errors; build time and binary size are measured against the generator they replace |
| Contracts | `requires`, `ensures` and `invariant`, proved statically where possible and checked at run time otherwise | Certification evidence in the code itself; proved bounds remove run-time checks | A count of proved against checked contracts, and bounds checks eliminated |
| `unsafe` | The only place raw pointers, unchecked indexing and `extern` declarations are allowed | Everything else is memory-safe by construction, and what is not is in one counted place | The `unsafe` count per library is published with each build |
| Rust source | Rust source files and crates imported directly into a `.dv` file (see *Rust source* below) | `DV.Rust` taken all the way: Rust's ecosystem with no FFI layer at all | No binding code, and call cost equal to a call within Rust |

## Rust source

A `.dv` file imports Rust **source**, not a compiled Rust library:

```dart
import rust 'src/simd_blur.rs';            // a Rust file in this package
import rust crate 'image' version '^0.25'; // a crate from crates.io
```

The Rust code and the `.dv` code go through the same compiler process and end
up in the same library: types, traits, generics and functions are used
directly, with ownership and borrows checked across both, inlining across the
boundary, and no FFI, no header and no marshalling between them. Crates resolve
through Cargo's registry and lockfile, recorded beside `pubspec.lock`.

This is not the same as using a prebuilt shared library that happens to have
been written in Rust. That is ordinary FFI: an `extern` declaration in
`unsafe`, or a binding generated from its C header, exactly as for a C
library. Importing source is what makes the safe, zero-cost path possible, and
it is the one `.dv` offers by default.

## C source and headers

A `.dv` file imports C the same way, as source or as headers:

```dart
import c 'third_party/sqlite3.c';   // compiled into this library
import c header 'zlib.h';           // declarations only, for a library linked separately
import c header <sys/mman.h>;       // a system header
```

C source goes through clang into the same compiler backend as the `.dv` and
Rust code, so it ends up in the same library, with inlining across languages
and no binding layer. A header import compiles nothing: it brings the
declarations in, for OS and system APIs and for libraries linked another way.

C is not memory-safe, so it never shares the safe-by-default guarantee:

- Everything imported from C is usable only inside `unsafe`, or through a
  safe `.dv` wrapper written over it, whose `unsafe` is counted like any
  other.
- `dartvel compile` reports the C lines in each library separately from its
  `unsafe` count, and no safety claim or certification evidence for a library
  covers its C.
- Linking a prebuilt C library stays ordinary FFI, as for a prebuilt Rust one.

C++ source is compiled and linked the same way, but only its C surface is
visible:

```dart
import cpp 'third_party/engine.cpp'; // compiled into this library
```

`.dv` sees the source's `extern "C"` functions and nothing else, under the
same rules as `import c`: usable only inside `unsafe` or through a safe
wrapper, reported separately by `dartvel compile`, and outside every safety
claim. `.dv` is the entry point: C++ runs only when a `.dv` call reaches an
`extern "C"` function, which then uses whatever C++ it is written with.
C++ that no `extern "C"` function can reach is dropped at link time. The one
thing that runs without a call is C++ static initialization (constructors of
global objects, at library load), which C++ libraries rely on; it is allowed,
and `dartvel compile` lists every static initializer it links.

Names that are not `extern "C"` do not exist for `.dv` tooling: they never
appear in completion, go-to-definition, hover or lints. Two mistakes are
compile errors, each suggesting an `extern "C"` shim: a `.cpp` import that
declares no `extern "C"` function at all, since nothing in it could be
called, and a `.dv` reference to a class, template, overload or other
non-`extern "C"` name from one. A C++ exception
that reaches that boundary aborts with a diagnostic naming the function; it
never unwinds into `.dv` frames. A C++ library with a
C API, or with a thin C shim written over it, needs nothing more.

Templates, classes, overloads and exceptions are not mapped into `.dv`.
Compiling C++ is easy; giving `.dv` types, ownership and `nothrow` a faithful
meaning across them is not, and the large C++ codebases Dartvel depends on
are being ported rather than called. Full C++ interop waits for a specific
library worth it that has no C API.

## WebAssembly

On the web and for WASI, a `.dv` library compiles to plain WebAssembly (core
Wasm with linear memory) or to WASI, **not** to WasmGC. `.dv` code that uses
`struct`s, fixed-width numbers, ownership and `nogc` needs no garbage
collector, so it carries none: smaller modules, no GC pauses, and it runs in
any Wasm runtime, including WASI hosts, edge runtimes and browsers without
WasmGC.

A library is compiled to WasmGC only when it actually uses GC-managed Dart
objects (classes with identity, closures over them, `List`/`Map` of them).
The compiler decides per library from what the code uses and reports it;
`dartvel compile` names which libraries needed WasmGC and why. A `.dart` app
compiled to WasmGC calls a plain-Wasm `.dv` module through the same generated
binding it would use for a native library.

## Rules

- **Zero cost when unused.** A project with no `.dv` file builds an identical
  binary, at identical speed, whether or not the `.dv` toolchain is installed.
- **Safe by default.** Outside `unsafe`, a `.dv` program has no undefined
  behaviour, data race or memory error, and the `unsafe` core is counted and
  verified as the Rust stack's is.
- **A stable boundary.** The binding's ABI is generated from the `.dv` source
  and versioned, so a shared library built by one Dartvel release keeps
  loading in the next.
- **No claim without its number.** A feature lands with its benchmark against
  the plain-Dart equivalent, its proof, and its diagnostics.

Deliberately absent: `.dv` features in `.dart` files, a `.dv`-to-`.dart`
compiler for native-only features (there is no faithful one), and any change
to what a plain Dart toolchain accepts.

---

# Mental Model

```text
Pages define application entry points.
Models define data and generate pages, forms, lists, tables, APIs, storage.
Backend functions define server operations, raw HTTP, background and durable work.
Signals define local, global, model, lifecycle, and cross-module reactivity.
DV.global exposes globally available reactive objects.
Cron functions define scheduled behavior.
DV.transaction coordinates reversible operations.
Modules compose complete apps, micro-sites, micro-apps, and backend domains.
DVBox defines layout, collections, and surfaces; DVText defines text.
Modifiers define styling, interaction, accessibility, and behavior.
The generated route index powers navigation, SSG, server rendering, SEO, sitemaps.
Flutter remains the renderer. Dart remains the language. Dartvel is the platform.
A Dartvel app is a normal Flutter and Dart app, and carries no subsystem it did not use.
```

The rule for scope: design the contracts for the full vision from the beginning,
then implement them progressively without shrinking the platform's intended
destination.

---

# Specification Status

The scope rule above is why this section exists and why it takes the shape it
does. "Design the contracts for the full vision, then implement progressively"
means a section can be **finished as a contract and unbuilt as code at the same
time** — that is the method working, not a defect. A single ladder ending in
`Implemented` would rank a frozen, fully designed contract below a shipped one
and quietly pressure the spec toward describing only what exists.

So status is **two independent axes**, and every h1 section that describes a
surface carries both. An h2 subsection inherits its parent's labels unless it
declares its own.

The exception is a section that describes **no surface at all** — the
philosophy, the mental model, the vision, this section. Those are
`"kind": "narrative"` in the index and carry no labels, because `Draft` and
`Designed` said of a paragraph about design goals are words with nothing
behind them. Nine sections are narrative today. The distinction is
load-bearing rather than cosmetic: it is the one way a section can legitimately
have no labels, so a section wrongly marked narrative is a section that has
escaped the evidence rule, and `kind` is the first thing to check when one
looks unaccountably quiet.

Four sections have failed that check so far. *Unified Development,
Transparency, and Contracts* described `dartvel inspect`, `dartvel explain` and
a versioned project graph; *Project Structure* specifies the default paths and
the `DartvelConfig` contract the CLI imports; *Package Structure* lists the
published barrels; and *The Golden Path* prescribes a dozen commands, three of
which did not exist. A section that tells a reader what to type is describing a
surface, whatever its tone.

**Stability** — how much the surface can still move:

| Label | Meaning |
|---|---|
| `Draft` | Shape under discussion. APIs are illustrative; names and signatures may change without notice. |
| `Contract` | Frozen surface. A breaking change requires the migration path in [Upgrade and compatibility](#upgrade-and-compatibility), not a spec edit. |

**Status** — how much of it is built:

| Label | Meaning |
|---|---|
| `Designed` | Nothing shipped yet. |
| `Partial` | Some of the contract is shipped; the section says which part, and what is absent. |
| `Shipped` | The contract is implemented and covered by tests. |

The two are genuinely orthogonal. `Contract`/`Designed` is a promise the
platform intends to keep and will not casually reword — the most valuable state
for anyone building against the roadmap. `Draft`/`Partial` is code that exists
while its surface is still being argued about, which is a warning to callers.

## Evidence, not adjectives

A `Partial` or `Shipped` label **must name what proves it** — a test file, a
source path, a CLI command. This borrows the discipline `docs/build-targets.md`
already applies to build targets, where "verified" means the command was run and
the artifact inspected, and for the same reason: a status nobody can check is a
status that drifts.

The machine-readable index is `docs/spec-status.json`, checked into the
repository so that reading it needs no toolchain:

```json
{
  "section": "Secrets and Environments",
  "stability": "Draft",
  "status": "Partial",
  "evidence": [
    "packages/dartvel_core/lib/src/secrets/secrets.dart",
    "packages/dartvel_core/test/secrets_test.dart"
  ],
  "absent": "DV-SECRETS-001 reachability analysis; rotation hooks; deploy-time validation"
}
```

`dart run tool/spec_status_check.dart` fails when a section's claim cannot be
substantiated: an entry naming a section the spec does not contain, a section
the index omits, a `Partial` or `Shipped` entry whose evidence path does not
exist, or a `Partial` entry that does not say what is absent. Running it in CI
is what keeps the labels honest — without it this is another list that ages.

The index is the single source of truth for implementation status. The agent
rule files point at it rather than restating it; a status paragraph copied
across eleven files is exactly the drift this section exists to end.

`docs/spec-vocabulary.md` is the companion crib: one page of the words this
specification uses precisely — generation inputs, field-scoped annotations,
the namespaces that exist and the ones that do not, both label sets, and the
diagnostic-code format. It records rules stated normatively here, so that a
proposal written in prose stops drifting from the conventions the code
already follows.

## Conformance suites

A label and a list of evidence paths still come down to somebody having
looked. For a `Contract` section — a frozen surface that third parties write
adapters against — that is not enough, so each one carries a **conformance
suite**: the behaviour the section states normatively, executable.

```bash
dartvel conformance list
dartvel conformance run --section "Queues, Jobs, and Signals"
dartvel conformance run --suite-version 2
```

- **One suite per `Contract` section, and none for a `Draft` one.** A suite
  over a surface that is still moving would freeze it by accident, which is
  the opposite of what the two-axis labelling is for.
- A suite asserts **behaviour**, never shape. `expect(plan.executable,
  'dartvel_fuchsia')` passed for weeks while that target could not build; a
  conformance assertion that a name exists proves the same nothing.
- A suite is **versioned with the contract**. Removing an assertion from a
  published suite is the same act as a breaking change to the section, and
  takes the migration path rather than an edit.
- An implementation says which suite version it passes. That is how a
  third-party adapter — another queue broker, another vector store, another
  storage backend — can be validated mechanically instead of by reading its
  README.

The suites run against Dartvel's own implementation too, and that is the point
where this stops being documentation: **a `Contract` section whose suite does
not pass cannot be labelled `Shipped`.** It is the mechanical version of the
evidence rule — today a `Shipped` label is substantiated by paths that exist,
which proves a file is there rather than that it does what the section says.

`docs/spec-status.json` gains a `conformance` field naming the suite and the
version an entry's evidence comes from, so the index says which claims were
checked by running something and which were checked by a person.

None of this is built yet: `dart run tool/spec_status_check.dart` does not
require a suite for a `Contract` section, and there are no suites to require.
The sequencing is the labelling pass first — which sections are genuinely
frozen — because a suite written for a section that turns out to be `Draft`
is work that has to be thrown away.

---

# The Vision

Developers write only:
* Pages
* Models
* Backend Functions
* UI
* Business Logic

Dartvel automatically provides:
* Routing
* State management
* CRUD
* Validation
* Forms
* Authentication
* APIs
* Model sync
* Database access
* Storage
* Native device APIs
* Scheduling
* Multi-tenancy
* SEO
* PWA
* Observability
* AI tooling
* Deployment
* Infrastructure
* Native rust bindings

while Flutter remains the rendering engine and Dart remains the only language developers write.

# App Store Deployment and Privacy Manifests

Stability: `Draft` · Status: `Partial`

`dartvel deploy --store <store>` takes a built application to Google Play
(`play`), App Store Connect (`appstore`), TestFlight (`testflight`) or
Firebase App Distribution (`firebase-app-distribution`), each declared under
`dartvel.deploy.stores.<store>` in `pubspec.yaml`, beside the rest of the
deploy configuration.

Store submission is an option on `deploy` rather than a verb of its own,
because shipping an application is the same act as shipping a site or a
server, and one command is one place to look. It is `--store` and not another
`--provider` value: a provider hosts a web build or a server after a
production build and a secrets gate, while a store takes a binary `dartvel
build` already made and implies its own target. So `--store` refuses
`--target`, `--provider`, `--functions` and `--function-target`, and
`--dry-run`, `--artifact`, `--cloud` and `--cloud-token` are refused without
it. App Distribution is spelled out because Firebase is also a host: the
provider is `firebase-hosting`, and a bare `firebase` names neither, so
`--provider firebase` is refused with the two it could mean. Store submission
has no second command, and a store declared anywhere but
`dartvel.deploy.stores` is refused rather than read, naming the `dartvel.deploy.stores` key each store moved to.
The plan is resolved and validated before anything runs,
because the expensive part is an upload of a binary that took minutes to
produce. A Play track outside `internal`, `alpha`, `beta` and `production` is
refused instead of guessed at. Play credentials that were never declared are
refused before the upload, and so is a project with no application id, since
Play knows the app by it. App Store Connect and TestFlight are
refused off macOS at the start, since the upload runs through Xcode's
`xcrun altool`. `--dry-run` prints the command that would run, and
`--artifact` names the file when it is not where the build put it.

```bash
dartvel build android --format aab
dartvel deploy --store play --dry-run
dartvel deploy --store play

dartvel build ios --format ipa
dartvel deploy --store testflight
```

Google Play is published to through the Google Play Developer API, from Dart,
on any operating system, with nothing to install: the service account key is
exchanged for an access token the way FCM's is, and one edit carries the App
Bundle, the store text and the release on its track. The edit is committed only
when every step worked and deleted when one failed, so a failed publish leaves
nothing half-done in the Play Console. While Play still holds a new app as a
draft it takes only draft releases, so the release is made as a draft and the
command says so, rather than refusing the first upload Play asks for.
`dartvel.deploy.stores.play.rollout` (more than 0, at most 100) makes it a
staged release to that percentage of users; anything else is refused rather
than clamped.

The other stores are driven through their own tools: `xcrun altool` for App
Store Connect and TestFlight, and the `firebase` CLI for App Distribution.
Dartvel checks the tool is on PATH and does not install it, and they upload the
IPA or APK and do nothing else.

`dartvel deploy --store <store> --cloud` builds in release on Dartvel Cloud
and deploys from the worker, with the credentials kept there by `dartvel key
cloud`: an App Bundle for Play on a Linux worker, a signed IPA for App Store
Connect and TestFlight on a macOS worker. The declaration is still checked
locally first, where a refusal costs nothing. See Dartvel Cloud.

What follows is the rest of the story. Credentials, tracks and metadata come
first, then the two store declarations that are questions about the project
rather than about the developer.

## Credentials

There are two places a store credential or signing identity can live, and the
developer picks one per project.

**On their own machines.** Dartvel keeps nothing. The declaration names what a
store deploy needs:

```yaml
dartvel:
  deploy:
    stores:
      play:
        track: internal
        credentials: secrets/play-service-account.json   # relative to the project
      appstore:
        apiKey: ABC123DEFG        # App Store Connect API key id
        apiIssuer: 69a6de7e-...   # issuer id of the account
      firebase-app-distribution:
        app: 1:1234567890:android:abc123
        groups: [qa]
```

The Play key file stays out of version control. `altool` finds the `.p8`
private key for `apiKey` in its usual places, such as
`~/.appstoreconnect/private_keys`. Keystores, certificates and provisioning
profiles stay in the macOS keychain and the Android keystore the developer
already has.

**In Dartvel Cloud.** `dartvel key cloud <name> <file>|-` keeps a credential
sealed per account, project and name, released only to the worker building
that project. The names are fixed: `play-service-account`,
`firebase-service-account`, `appstore-api-key`, `appstore-api-key-id`,
`appstore-api-issuer`, `android-keystore` with its password and alias,
`ios-distribution-certificate` with its password, and
`ios-provisioning-profile`. `dartvel key cloud` lists the names kept and never
prints a value, and `--delete` removes one. Cloud never asks for a credential
as a repository secret, and a cloud build never runs on the developer's CI.

Signing keys are the reason for the split. An Android app signing key cannot
be rotated without losing the listing, so the developer decides whether to hand
one to Cloud at all. Google Play App Signing keeps the counterpart of the
upload key either way.

Designed and not built: resolving these names through Secrets and Environments
at the moment of use, so a laptop and a server read one declaration with a
different resolver, and a declared credential that does not resolve is
reported as `DV-STORE-001`.

## Android release signing and defaults

A release build of `android`, `fireos` or `horizon` is signed with the
application's own key, and never with the debug key. Without a key the build
is refused before anything is generated, with how to make and declare one:

```yaml
dartvel:
  android:
    signing:
      keyProperties: ../secrets/key.properties   # storeFile, storePassword, keyAlias, keyPassword
    internet: true          # default
    allowBackup: false      # default
    cleartextHosts: []      # default
```

The key is found in this order: the `DARTVEL_ANDROID_KEYSTORE`,
`DARTVEL_ANDROID_KEYSTORE_PASSWORD` and `DARTVEL_ANDROID_KEY_ALIAS` variables
(`DARTVEL_ANDROID_KEY_PASSWORD` when the key's password differs), the
properties file `signing.keyProperties` names (its `storeFile` relative to
the file), then `android/key.properties`. It reaches Gradle through the
environment only, never the command line or a generated file, and the Gradle
block the build writes fails a release build that has no key rather than
falling back. Debug and profile builds keep the debug key.

Every Android build also writes, into the generated project:

- `android.permission.INTERNET` in the main manifest, unless `internet: false`.
  Flutter declares it only for debug and profile.
- `allowBackup="false"` with data extraction and full-backup rules that
  exclude every domain, so a device-to-device transfer is stopped too. With
  `allowBackup: true` the databases, the device runtime's state (the sealed
  session token) and the offline data models are still excluded.
- `usesCleartextTraffic="false"` and a network security config refusing
  cleartext except to `cleartextHosts`. Debug and profile builds may also
  reach `localhost`, `127.0.0.1`, `10.0.2.2` and `10.0.3.2`.
- An R8 rule keeping `dev.dartvel.**`, the classes Dart reaches by name over
  JNI. Without it R8 removes the activity bridge from a release APK.

Every component the build adds is unexported unless something outside the
application has to start it. There are three: the kiosk's home-screen alias,
the kiosk's device-admin receiver, guarded by `BIND_DEVICE_ADMIN`, and the
pairing activity a scanned link opens, which is in the debug source set
only. `android:debuggable` is never set.

## Tracks, rollout and metadata

The track and the rollout are read from `dartvel.deploy.stores.play` today.

Store text for Google Play is built. It lives in the repository as
`store/<language>.arb`, one file per language (`en-US.arb`; `en_US.arb` is read
as `en-US`), in the ARB format the application's own strings are translated in.
Its keys are `title`, `shortDescription`, `fullDescription` and `releaseNotes`,
every one optional; ARB's `@` metadata is ignored. Listing keys update that
language's listing and leave the fields a file does not name alone, and
`releaseNotes` goes on the release. A key that is not one of the four, a file
not named for a language, text that is not JSON, and text over Play's limits
(title 30 characters, short description 80, full description 4000, release
notes 500, counted as characters rather than UTF-16 units) are refused before
the upload, since the store would refuse them after it. App Store text is not
sent yet.

Designed, and none of these flags exist yet:

```bash
dartvel deploy --store play --track beta --rollout 10
dartvel deploy --store testflight --group "Internal QA"
dartvel deploy --store appstore --phased
```

Designed: a locale the store lists as supported with no store text written
for it is reported before the upload rather than published in English
(`DV-STORE-004`).

**Screenshots come from golden tests.** The application already renders
deterministic goldens at declared device sizes under `dartvel test golden`; a
second screenshot pipeline would drift from what ships, and the drift is
invisible until somebody compares a store listing with a running app. A store
size with no declared golden is refused rather than filled with a stretched
image (`DV-STORE-003`).

```yaml
dartvel:
  deploy:
    screenshots:
      appstore-6.7: golden/checkout_iphone_67.png
      play-phone: golden/checkout_pixel.png
```

## Privacy manifests and Data Safety are generated

Apple's `PrivacyInfo.xcprivacy` and Google Play's Data Safety form ask two
questions: which personal data the application collects, and which
required-reason APIs it uses. Both are already in the project graph. The model
graph knows which fields are declared `@DVModel.sensitiveField()` and what they
are; the native binding manifest knows which platform APIs the build actually
registers; the configured providers know whether anything leaves for analytics
or advertising.

So Dartvel is designed to write both declarations from the application rather
than asking a developer to describe their own app from memory a year after
writing it. None of this is built yet, and `deploy --store` has no `--plan` flag:

```bash
dartvel deploy --store appstore --plan   # designed: shows the declaration it will submit
```

- Collected data types come from sensitive fields and the models reachable from
  backend functions the client calls, each naming the field it was derived
  from.
- Required-reason API entries come from the binding manifest: the file
  timestamp, user defaults, disk space, active keyboard and boot time APIs
  Apple enumerates, with the reason code the binding declares. A binding that
  uses one and declares no reason fails the build, because the store rejects
  the upload for it and the rejection arrives days later (`DV-STORE-006`).
- Purpose and linkage — whether data is linked to the person, whether it is
  used for tracking — are declared per data type. Dartvel proposes a default
  from the graph and refuses to guess where the answer is a legal judgement
  rather than a fact about the code.

`dartvel doctor` is designed to compare the declaration against the
application on every run and report drift in either direction: a field
added since the form was written, a binding removed that the form still
claims, a tracking provider configured that the manifest does not mention (`DV-STORE-002`). This is the
half that decays — the declaration is written once and the application keeps
moving — and it is the half a store checks.

## Other stores

Designed. Extension marketplaces (VS Code, browser stores) and television
stores deploy through the same command and the same plan-first discipline,
each driven by its own vendor tool. Today `deploy --store` knows the four stores
above and refuses any other name. What a store cannot do is not simulated: a
store with no staged rollout refuses `--rollout` rather than uploading and
ignoring it.

## Diagnostics

| Code | Reason | Level |
|---|---|---|
| `DV-STORE-001` | a declared store credential is not resolvable in this environment | `error` |
| `DV-STORE-002` | privacy declaration drift between the application and the store form | `error` |
| `DV-STORE-003` | a store screenshot size has no declared golden | `error` |
| `DV-STORE-004` | a store-supported locale has no metadata written for it | `warning` |
| `DV-STORE-005` | the store does not support an option the deploy asked for | `error` |
| `DV-STORE-006` | required-reason API used by a binding that declares no reason | `error` |

## Deliberately absent

- **Credential custody without Cloud.** Without `--cloud`, Dartvel keeps no
  credential. With it, only what `dartvel key cloud` was given.
- **Answering the store's judgement calls.** Linkage and tracking purposes are
  declared by the developer with a proposed default; a framework that guessed
  would be filing a legal statement on somebody's behalf.
- **Store account provisioning.** Creating accounts, agreements and bundle
  identifiers is the developer's, once, in the store's own console.

# Dartvel Cloud

Stability: `Draft` · Status: `Partial`

Dartvel Cloud is the hosted service behind the CLI's cloud options. It builds
on workers Dartvel runs, so a Linux or Windows machine builds iOS and macOS.
A cloud build never runs in the developer's GitHub Actions or other CI, and
Cloud never asks for a credential as a repository secret. It
keeps signing and store credentials, publishes to the stores after a build,
serves OTA patches and gives testers install links. It covers what Expo's EAS
covers, through the commands a Dartvel developer already uses: a cloud build
is `dartvel build ios --cloud`, not a new command.

**Every cloud build is paid.** There is no free Cloud tier. An account with no
plan is refused with 402 and the plans page, and the CLI exits 77 saying so.
Everything a developer runs on their own machines stays free and never touches
Cloud: `dartvel build` for every target, `dartvel deploy`, `dartvel build
web-server` with its SQLite database beside the binary, and OTA patches served
from that binary with `dartvel updates release|patch|rollback --patch-source`.

## The EAS map

Each Expo and EAS product, what Dartvel does without Cloud, and what Cloud
adds. "Service built" means the code exists and runs in CI. It does not mean
cloud.dartvel.dev is serving it: the hosted deployment does not exist yet.

| Expo / EAS | Without Cloud (free) | Dartvel Cloud (paid) | Status |
|---|---|---|---|
| EAS Build: cloud builds, iOS without a Mac | `dartvel build <target>` on your machine, host and toolchain checked first | `dartvel build <target> --cloud`: the source goes up, a worker for the target's OS builds it, the log streams back, the artifacts come down into `build/cloud/<target>` and are kept only when their SHA-256 matches | CLI and service built. Ten targets built end to end in CI (dartvel_enterprise run 35232282996): Android, Fire OS, Chrome and Firefox extensions, a VS Code extension, linux-cli, sony-elinux and a signed Tizen TPK on a Linux worker; iOS and a tvOS simulator app on a macOS worker. See Cloud targets. No hosted workers |
| Build profiles (`eas.json`) | `--profile development\|profile\|release` | The same flag, sent with the build | Built |
| Build queue and priority | None needed | First in, first out per worker OS. A build whose worker stops renewing its lease is queued again | FIFO and requeue built. Priority by plan designed |
| Build caching | Your machine's pub, Gradle and CocoaPods caches | Warm caches per worker machine | Designed |
| EAS Submit, `--auto-submit` | `dartvel deploy --store play\|appstore\|testflight\|firebase-app-distribution`, `--dry-run` | `dartvel deploy --store <store> --cloud`: build and upload in one run, with credentials from Cloud | Built for all four stores. `deploy --store play` uploads the App Bundle from `dartvel build android --format aab`; `deploy --store appstore` and `testflight` upload the IPA from `dartvel build ios --format ipa`, and with `--cloud` a macOS worker signs it with the project's kept certificate and profile. CI builds basic_app's App Bundle and checks it (48.9 MB, BundleConfig.pb, manifest, dex, compiled Dart), `deploy --store play --dry-run` finds it, and an unsigned iOS archive is built and checked. A signed IPA and a real upload to either store have not been run: no Apple identity or store account is used |
| EAS Update: channels, rollouts, rollback | `dartvel updates release\|patch\|rollback --patch-source` into your own web-server binary; `--channel`; staged rollout and rollback in `DV.Updates` | A patch source per project at `/updates/<account>/<project>`. Devices check without a token; publishing takes the account's Cloud token as `DARTVEL_UPDATES_TOKEN` | Service built and tested. Not yet exercised by a device against Cloud |
| EAS Hosting | `dartvel build web-server` (one binary), `dartvel deploy`, `dartvel infra` | Running that binary on Cloud with a domain | Designed |
| EAS Workflows | `dartvel task`, `dartvel sh`, `DV.$`, any CI running `dartvel` | Build then deploy to a store in one run | Chaining built. Triggers on push and schedules designed |
| Credentials: keystores, certificates, profiles, push keys | Declared under `dartvel.deploy.stores`, held by you | `dartvel key cloud <name> <file>\|-`, sealed per account, project and name, released only to the worker building that project | Android keystore built and written into `android/key.properties` on the worker. A kept iOS certificate and profile go into a keychain made for the build and are removed after it, tested against a stand-in for `security`. Issuing them through the App Store Connect API is built against a fake App Store Connect and not yet called by a build. Push keys designed |
| Internal distribution | `dartvel deploy --store firebase-app-distribution`, `dartvel deploy --store testflight` | An install page per development or profile build, printed with a QR code | Android built, and in the same CI run the install page served the APK as `application/vnd.android.package-archive`. iOS ad hoc (device registration, signed IPA) designed |
| EAS Insights, Observe | Crash Reporting and Release Health; `dartvel logs`, `traces`, `metrics` | A dashboard across builds, releases and crashes | Designed |
| EAS Metadata | Store metadata in the repository, screenshots from goldens (App Store Deployment) | Uploading it after a store deploy | Designed |
| Expo Go, development builds | `dartvel build <target> --profile development` and `dartvel dev` pairing by QR. Dartvel Preview runs any project on Android and desktops, built from source | `--cloud --profile development` builds one without the SDK | Android built. A tvOS simulator app built on a macOS worker. iOS simulator builds from Cloud designed |
| Expo Orbit | Artifacts land in `build/` | Artifacts land in `build/cloud/<target>`; install page and QR | Download built. Installing onto a running simulator designed |
| Config plugins, prebuild (CNG) | Platform folders are committed. Dartvel writes the native pieces it owns: deep-link files, splash, PWA icons, widget targets, kiosk manifests | Nothing extra | Regenerating whole platform folders is not designed |
| `app.json` | The `dartvel:` block in `pubspec.yaml` | The same file | Built |

## Cloud targets

A target is on Cloud when `dartvel build <target>` finishes on a worker for
its operating system. The worker runs the project's own CLI with
`--auto-install`, so it fetches the embedders the CLI fetches anywhere; what
the CLI must not install is part of the worker image.

| Target | Worker | The worker image provides |
|---|---|---|
| `android`, `fireos` | Linux | Java 17 and the Android SDK |
| `web`, `web-server` | Linux | Nothing extra |
| `linux` | Linux | The Linux desktop build packages |
| `linux-cli` | Linux | The Linux desktop build packages and Rust |
| `chrome-extension`, `firefox-extension` | Linux | Nothing extra |
| `vscode` | Linux | Node |
| `sony-elinux` | Linux | Sony's `flutter-client` and the from-source release engine |
| `tizen` | Linux | Tizen Studio's CLI, native toolchain and rootstrap, installed with its licence accepted, and an author certificate |
| `ios`, `macos` | macOS | Xcode |
| `tvos` | macOS | Xcode. Built for the simulator only: `--simulator` is required, and a device build is refused before upload because it is signed with a team Cloud does not keep |
| `windows` | Windows | Visual Studio with the C++ workload |

`android`, `fireos`, `ios`, `tvos`, `chrome-extension`, `firefox-extension`,
`vscode`, `linux-cli`, `sony-elinux` and `tizen` are built end to end in CI,
and each download is checked for what that target builds, not for a
directory: an APK with a manifest, dex and compiled Dart; a Mach-O app whose
plist names Apple TV; a signed TPK carrying the engine; ELF bundles with no GTK
runner in them. `macos`, `windows`, `linux`, `web` and `web-server` are
accepted and have not been built end to end.

Not on Cloud, because the local build cannot finish: `webos`, whose embedder
bundles Dart 3.10.9, below Dartvel's floor; `fuchsia`, whose embedder is older
still; and `windows-cli` and `macos-cli`, because the terminal embedder builds
for Linux only.

## What the CLI sends

`dartvel build <target> --cloud` checks the target has a worker OS, reads the
project name from `pubspec.yaml`, and takes a token from `--cloud-token` or
`DARTVEL_CLOUD_TOKEN`. Inside a git repository it sends the whole repository
from git's own file list, so a path dependency on a sibling package resolves
on the worker, and names the application's directory in the spec. Build
output, tool caches, `.git` and `.env` files stay behind; `.env.example` goes.

The build log prints as it arrives. A dropped stream resumes from the last
event it saw. A failed build exits 1 with its reason and leaves nothing in
`build/cloud`.

| Exit | Meaning |
|---|---|
| 0 | Built, and every artifact downloaded and matched its checksum |
| 1 | The build failed, or an artifact arrived corrupt |
| 64 | The target does not build in Cloud |
| 65 | Cloud refused the request |
| 69 | Cloud did not answer, or the log stream kept dropping |
| 77 | No token, a token Cloud does not know, or no plan |
| 78 | No `pubspec.yaml` naming a package |

## The protocol

The types both sides read are public, in `package:dartvel_core/cloud.dart`:
the build spec, the build, its artifacts, the event stream and refusals. Pure
Dart, so the CLI and the service cannot drift apart. A spec for a target no
worker builds, a profile or store that does not exist, a project name that is
a path, or an application directory that climbs out of the source is refused
when it is read. So is an artifact name that climbs out of `build/cloud`.

| Request | Answer |
|---|---|
| `POST /api/v1/builds`, spec in `X-Dartvel-Build`, source zip as the body | 201 and the build |
| `GET /api/v1/builds/<id>` | the build |
| `GET /api/v1/builds/<id>/events` | server-sent events; `Last-Event-ID` resumes |
| `GET /api/v1/builds/<id>/artifacts/<name>` | the file |
| `PUT\|DELETE /api/v1/projects/<project>/credentials/<name>` | 204 |
| `GET /api/v1/projects/<project>/credentials` | the names kept, never the values |

The service, its worker, the credential vault and managed iOS signing are not
in this repository. They are in the private `dartvel_enterprise` repository,
whose CI starts the service and a worker and runs this repository's CLI
against them.

## Deliberately absent

- **A free Cloud tier.** Local builds, store deploys, OTA from your own binary
  and self-hosting your application are the free path, and they are complete.
- **A Cloud-hosted universal dev shell.** Dartvel Preview is built from source
  and paired with `dartvel dev` on the developer's own network; Cloud does not
  host or relay it.
- **New commands.** Cloud is options on `build`, `deploy` and `key`.

# Takeaway

- user says I want to build an app for X
- Dartvel already has it covered
