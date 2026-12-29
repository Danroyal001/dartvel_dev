# dartvel_flutter

The Flutter runtime of [Dartvel](https://dartvel.dev): everything a Dartvel
application runs on the device, in the browser and on the desktop.

- `DVBox` and `DVText`, styled through Dartvel's own `DVModifier` chain.
- Signals: `context.signal(...)`, signals derived with operators, reactive data
  models and `DV.global`.
- The runtime behind file-based pages and typed routes: the page shell,
  `DVNavLink`, `DV.Navigation`, layouts, loading and error pages.
- The widgets generated data models use: forms, tables and model pages.
- `DV.Platform`, the device API surface, reached through `dart:ffi`, jnigen
  and `dart:js_interop` rather than platform channels.
- On the web: head tags and structured data per page, path URLs, and the
  install prompt of the generated PWA.
- Dartvel Studio's page builder and admin sections, which a web-server build
  serves.

Each part of Dartvel is labelled in
[`docs/spec-status.json`](https://github.com/Danroyal001/dartvel_dev/blob/main/docs/spec-status.json)
as `Shipped`, `Partial` or `Designed`, and a check in the repository fails when a
section claims evidence that does not exist. This page shows `Shipped`
surfaces as ready to use and says so where one is `Partial`.

## How it is used

Most of this package is meant to be reached through code that Dartvel
generates. A Dartvel project is made with `dartvel create`. You write pages,
data models and backend functions as private annotated declarations, and the
CLI writes `lib/dartvel_client/` from them: the router, one typed target per
page on `DVRoutes`, the public model classes and their forms, and the client
for each backend function. Application code imports that one barrel, which
re-exports this package:

```dart
import '../dartvel_client/dartvel_client.dart';
```

Generation runs by itself before `dartvel dev` and `dartvel build`, so you
rarely call it by name. The generated directory is not committed; a fresh
clone generates it on its first build.

Part of the package needs no generated code, and works in any Flutter app:

| Works on its own | Needs the generator |
|---|---|
| `DVBox`, `DVText`, `DVModifier` | Pages (`@DVPage`) and the router |
| `context.signal`, `signal(context, v)`, derived signals | `DVRoutes`, and so `DVNavLink` and `DV.Navigation` |
| `DV.global`, `context.global` | Data models: `User`, `User.Form()`, `User.Table(...)`, `User.Page` |
| | Native bindings, which the generated app registers at startup |
| | SEO, sitemap and PWA files, written by `dartvel build web` |

Routing is on the right on purpose. A route written as a string drifts the
moment its page moves, and the generated targets turn that into a compile
error. Without the generator there are no targets to use.

## Install

For a Dartvel application, install the CLI and let it write the project:

```sh
dart pub global activate dartvel_cli
dartvel create shop
cd shop && dartvel dev
```

The project it writes already depends on `dartvel_flutter`, `dartvel_core`
and `dartvel_shelf`. To use only the parts that need no generator in an
existing Flutter app:

```sh
flutter pub add dartvel_flutter
```

```dart
import 'package:dartvel_flutter/dartvel_flutter.dart';
```

Every Dartvel package declares the same floor: Dart 3.14 and Flutter 3.50.
`dartvel init` adds Dartvel to an existing Flutter project instead of making
a new one, and `dartvel init --dry-run` shows what it would change first.

## A small app

This is a generated project with two pages. `lib/main.dart` is what
`dartvel create` writes:

```dart
import 'package:material_ui/material_ui.dart';
import 'dartvel_client/dartvel_client.dart';

void main(List<String> arguments) async {
  await negotiateDartvelLaunch(arguments);
  runApp(createDartvelApp(arguments: arguments));
}

Widget createDartvelApp({List<String> arguments = const <String>[]}) {
  return MaterialApp.router(
    title: 'Shop',
    routerConfig: createDartvelRouter(arguments: arguments),
  );
}
```

`lib/pages/index.dart` is served at `/`:

```dart
import 'package:flutter/widgets.dart';

import '../dartvel_client/dartvel_client.dart';

@DVPage(title: 'Shop', description: 'House espresso, roasted this week.')
@pragma('vm:entry-point')
Widget _indexPage(BuildContext context) {
  final DVSignal<int> quantity = context.signal(1);
  final DVSignal<int> unitPrice = context.signal(1450);
  final total = unitPrice * quantity;

  return DVBox.list(<Widget>[
    DVText('House espresso').fontSize(28).fontWeight(.w700).semanticHeading(1),
    DVText('${quantity.value} bags, EUR ${(total.value / 100).toStringAsFixed(2)}'),
    DVText('Add one')
        .paddingSymmetric(horizontal: 16, vertical: 10)
        .rounded(8)
        .semanticButton()
        .onTap(() => quantity.value = quantity.value + 1),
    DVNavLink(to: DVRoutes.about, child: const DVText('About the roastery')),
  ]).padding(24);
}
```

`lib/pages/about.dart` is served at `/about`, and generating it is what puts
`DVRoutes.about` on the index page:

```dart
import 'package:flutter/widgets.dart';

import '../dartvel_client/dartvel_client.dart';

@DVPage(title: 'About')
@pragma('vm:entry-point')
Widget _aboutPage(BuildContext context) => const DVBox.list(<Widget>[
      DVText('We roast on Tuesdays.'),
    ]);
```

Two rules the generator enforces. The annotated function is private
(`_aboutPage`, not `aboutPage`), because Dartvel generates the public API from
it and a public annotated input is an error. And a page does not build its own
`Scaffold`: `@DVPage` owns the page shell, so `title`, `showAppBar` and the
rest go on the annotation.

`example/` in this package is a runnable app that uses only the parts that
need no generator.

## UI: DVBox, DVText and the modifier chain

Gestures are named, not built: `.onTap()` (alias `.onPressed()`),
`.onLongPress()`, `.onDoubleTap()`, `.onSwipeLeft()`/`Right`/`Up`/`Down`, and
`.onGesture(DVGesture(...))` for a custom drag, pinch or rotate. Each swipe is
also a screen-reader action.

```dart
DVBox(page).onSwipeUp(openDrawer);
DVText(app.label).onTap(open).onLongPress(showMenu);
```

`.onHold(onStart:, onEnd:)` is for a control that works while it is held, such as a
camera pad or a push-to-talk button: it starts on the press and ends however the
press ends (lifted, cancelled, the key released, the focus moving on, the control
leaving the screen). Tab, Space and Enter work, and a screen reader is given a
short pulse, since it cannot hold.

`.offset(dx, dy)` moves a box after layout without changing its size, and its
taps move with it; with `.animate(...)` it slides. A panel that waits
off-screen is the box moved by the screen height:

```dart
DVBox(drawer).offset(0, open ? 0 : screenHeight).animate(const Duration(milliseconds: 220));
```

`.fill()` gives a child of `DVBox.list` or `DVBox.row` the room the others
leave, so a header keeps the height its contents need and the list under it
takes the rest, with nothing fixed for a larger font to overflow:

```dart
DVBox.list([header, DVBox(apps).fill()], spacing: 0);
```

`.fill()` works on a `DVText` too (`DVText('Name').align(.centerLeft).fill()`
in a row takes the width the row leaves). Where it cannot work, a release
build draws a grey box and says nothing, so a debug build (`dartvel dev`)
names the box and says what to write instead: `.fill()` on a box that is not
the direct child of a `DVBox.list` or `DVBox.row` (a grid cell, inside an
`.align(...)`), a list with a filling child inside something that scrolls, a
row with a filling child inside a horizontal scroll, and a `DVBox.grid` inside
a `DVBox.row` with no width to share between its columns. The checks run
only under `assert`, so a release build pays nothing.

`DVBox` is the one layout primitive and `DVText` the one text primitive.
Styling, layout, interaction and semantics are one immutable chain of
modifiers, written on the widget itself. The chain is Dartvel's own, rendered
with Flutter widgets; it is not built on `mix`.

```dart
Widget card() => DVBox(const DVText('One child, with padding and a border'))
    .padding(16)
    .backgroundColor(const Color(0xFFF4F6FB))
    .border(const Border.fromBorderSide(BorderSide(color: Color(0xFFE3E7EF))))
    .rounded(12);

Widget title() => DVText('Where voice mode sits').fontSize(17).fontWeight(.w700);
```

Every step is a `DVModifier` step with the same parameters, applied to the
modifier the widget already has. A style shared by several widgets is a
`DVModifier` value, layered on with `.modifier(shared)`, and the chain goes on
after it.

`DVChoice` picks one of a few values and `DVSwitch` turns one thing on or off;
both take the same chain:

```dart
DVChoice<DVTextSize>(
  options: DVTextSize.values,
  selected: size,
  name: (DVTextSize size) => size.label,
  label: 'Text size',
  onChanged: choose,
).paddingOnly(top: 8)                    // chips that wrap; style: .menu for a long list

DVSwitch(
  label: 'High contrast',
  explanation: 'Pure black and white with strong outlines.',
  value: highContrast,
  onChanged: setHighContrast,           // null: shown as given, not changeable
)
```

`DVBox(child)` is for one child. A collection uses a named constructor, so the
layout is said once, where the children are:

```dart
Widget layouts(BuildContext context) => DVBox.list(<Widget>[
      const DVBox.row(<Widget>[
        DVText('Left'),
        DVText('Right'),
      ], align: DVAlign.spaceBetween),
      const DVBox.wrapLine(<Widget>[
        DVText('Dart'),
        DVText('Flutter'),
        DVText('Web'),
      ], spacing: 12),
      // Up to four columns, fewer on narrow screens.
      DVBox.grid(<Widget>[
        for (int i = 1; i <= 8; i++) DVText('Item $i'),
      ], columns: context.screen.value<int>(mobile: 1, tablet: 2, desktop: 4)),
    ], spacing: 24);
```

A grid row is as tall as its tallest cell, and each cell keeps its own height
at the top of the row. `crossAlign: DVCrossAlign.stretch` gives every cell of
a row the row's height, so cards in a row end level (as in a CSS grid);
`center` and `end` place shorter cells in the middle or at the bottom.

The whole app is drawn at a size that suits the screen: unchanged on phones,
tablets and desktops, laid out as a 1280 x 720 screen and drawn larger on a
television or a 4K signage panel, and laid out 320 wide on a watch.
`DV.Platform.screen.screenClass` and `.uiScale` say what was chosen;
`dartvel: display: scaling: off` in pubspec.yaml, or
`DV.Platform.screen.scaling = const DVDisplayScaling.off()`, turns it off.

A scrollable list builds only the rows near the screen. When the rows' heights
are known, `DVBox.scrollableList([...], itemExtentBuilder: (index, dimensions) => 72)`
says so by row index, and a long jump needs no measuring; the gaps are
`spacing` tall and are not asked about.

The others are `DVBox.scrollableList`, `DVBox.horizontalScrollable`,
`DVBox.stack`, `DVBox.masonry` and `DVBox.twoPane`, which splits across a
foldable's hinge and stacks on a phone. `DVBox.image`, `DVBox.video` and
`DVBox.audio` are boxes whose content is media.

Interaction and semantics are on the same chain, so a tappable label is a
`DVText` rather than a button widget wrapped round one:

```dart
Widget saveButton(VoidCallback onSave) => DVText('Save')
    .paddingSymmetric(horizontal: 20, vertical: 12)
    .backgroundColor(const Color(0xFF2F6BFF))
    .color(const Color(0xFFFFFFFF))
    .rounded(8)
    .animate(const Duration(milliseconds: 150))
    .hover(const DVModifier().opacity(0.9))
    .minimumTapTarget()
    .semanticButton()
    .onTap(onSave);
```

### Depth and motion

Cards that lift under the mouse, controls that give under a press, hero
pictures that turn toward the pointer, and one shadow scale, all on the
chain:

```dart
DVBox(card).depth(1).interactive();            // lift on hover + press scale
DVBox.stack([
  DVBox(backdrop).parallax(-6),
  DVBox.image(photo).depth(4).parallax(12),
]).tilt();                                      // mouse-driven 3D tilt with layers
DVBox(section).revealOnScroll(order: index);    // staggered by DVMotion.revealStep
DVBox(page).motion(const DVMotion(enabled: false));
```

- Only transform and opacity change, so a sibling never moves (no layout
  shift) and the motion stays on the compositor.
- Reduced motion (the system setting or `DV.Accessibility`) turns every one
  of them off, and so does `DVMotion(enabled: false)` for the app
  (`dartvel.motion.enabled: false`) or a subtree (`.motion(...)`). Page
  transitions follow the same switch.
- `tilt()` and the lift follow a mouse only: a phone never tilts.
- None of them adds a semantics node, a focus stop or a tooltip, and at rest
  the transform is the identity, so the server-rendered document is unchanged.
- A `revealOnScroll` box already on the first screen is shown as it is, never
  faded out and back in, so the SSR-first page does not flash at takeover.
- `.focusRing(color)` (or `dartvel.motion.focusRingColor`) colours the
  keyboard focus ring.

The Styling section is `Partial`: the chain covers padding, borders, radius,
colour, gradients, type, shadows, opacity, blur, rotation, hover and
animation, and the named design tokens the spec describes are not built yet.

## Signals

A signal is a value a widget reads; reading `.value` in `build` redraws that
widget when the value changes. `context.signal(initial)` creates one for the
widget, and `signal(context, initial)` is the same call as a function.
Signals are matched by call order in `build`, like hooks, so create them
unconditionally.

```dart
final DVSignal<int> quantity = context.signal(1);

quantity.value = 3;                  // set
quantity.update((int n) => n + 1);   // set from the current value
final int now = quantity.read();     // read without subscribing
```

An operator on a signal returns a signal that tracks its sources. There is no
separate computed type:

```dart
final DVSignal<int> price = context.signal(1200);
final DVSignal<int> quantity = context.signal(2);
final DVSignal<bool> agreed = context.signal(false);
final DVSignal<bool> paid = context.signal(false);

final subtotal = price * quantity;   // + - * / ~/ % on numbers
final expensive = subtotal >= 10000; // < <= > >= give a bool signal
final canShip = agreed & paid;       // & | ^ on bools
```

Read `.value` of a derived signal in `build` to redraw with it. `==` and `!`
are not overloaded, so compare `.value` instead.

One object shared across the app is registered with `DV.global`. There is no
separate service container:

```dart
DV.global<Cart>(Cart());                 // register, at startup
final Cart cart = DV.global<Cart>();     // read anywhere; throws if unregistered
final Cart same = context.global<Cart>(); // read, and redraw when it is replaced
```

A generated data model is reactive too: `article.signal(context)` gives a
signal of that record, and `Article.Page.signal(...)` redraws the model's page
from it.

## Pages and routing

A file in `lib/pages/` is a page. `lib/pages/blog/[id].dart` is served at
`/blog/:id`, and its parameters and query are on the context:

```dart
@DVPage(title: 'Blog post')
Widget _blogPostPage(BuildContext context) => DVBox.list(<Widget>[
      DVText('Post ${context.dvParams['id']}'),
      DVText('Sorted by ${context.dvQuery['sort'] ?? 'date'}'),
    ]);
```

Every page is a typed target on the generated `DVRoutes`, and navigation takes
only targets:

```dart
DVNavLink(to: DVRoutes.about, child: const DVText('About us'))

DVText('Open post 7').onTap(DV.Navigation.to(DVRoutes.blog(id: '7')))

// A query is still a typed route: both halves are generated targets.
DV.Navigation.to(
  DVRoutes.signin.withQuery(<String, String>{'from': DVRoutes.account.path}),
)
```

`DV.Navigation.to` returns a callback rather than navigating, so it goes where
a handler is expected. Written as `onTap: () => DV.Navigation.to(target)` it
builds the callback and throws it away; the analyzer flags that through
`@useResult`. `DV.Navigation.navigate`, `push` and `back` act immediately.

`DVNavLink` is a link, not a tap handler. It navigates with its padding as
part of the hit area, is announced to a screen reader as a link carrying its
destination, takes keyboard focus and answers Enter, opens beside the page on
a middle or modifier click, preloads the route's deferred code when it
becomes visible, and shows a preview of the destination on a resting pointer
or a long press. `DVNavLink.external(url, child: ...)` is the same for an
address outside the app. `target:` says where either opens when followed
normally: `DVLinkTarget.auto` (a route, or a host of `dartvel.hosts`, in this
tab), `DVLinkTarget.sameTab` (for subdomains or domains of one site that are
not in `dartvel.hosts`) or `DVLinkTarget.newTab`. A middle or modified click
still opens beside, and Enter and screen readers follow the same choice.

Beside the pages:

- `_layout.dart` in a folder wraps every page under it, as a class extending
  `DartvelLayout`.
- `about.loading.dart` and `about.error.dart` are shown while `about.dart`'s
  data loads and when it fails.
- `_guard.dart` runs before every page in its folder, and
  `@DVPage(policy: ...)` puts a page behind an authorization policy.

Every page scrolls with nothing added: the page shell is the page's scroll
view when it is taller than the screen (wheel, trackpad, touch, keyboard,
scrollbar, focus traversal, one scroll container for screen readers), and it
steps aside by itself when the page scrolls itself (a `ListView`, a
`SingleChildScrollView`, a scrollable `DVBox` list) or fills the screen (an
`Expanded` in a column, a `Scaffold`, a map), so there is never a scroll inside
a scroll. Back and forward in a browser return a page to where the reader left
it. `@DVPage(scroll: false)` turns it off for one page.
A layout keeps a header fixed by overriding `header` (and `footer`): the
framework scrolls the page and footer beneath it. The page scrollbar is left
out on phones, tablets and touch browsers and kept on desktop.

Every page keeps its content inside the safe area with nothing added: clear
of the status bar, a notch, the navigation or gesture bar and, on the web, the
browser's `env(safe-area-inset-*)`. The background still paints edge to edge.
Inside a page `MediaQuery.sizeOf` is the page's safe box with no padding left,
so a layout sized from the screen (a letter index, a full-height hero) fits;
the whole window is `DV.Platform.screen.size`. A page needs no `SafeArea` of
its own. `@DVPage(safeArea: false)` opts one page out for full-bleed content
(a camera view, a map), which then reads the real insets from `MediaQuery`.

Every page can be reached by keyboard, a TV remote's D-pad and switch control
with nothing added: the page shell carries keyboard scrolling, D-pad focus
and switch scanning, and they stay inert until used. The reader's own choices
live on `DV.Accessibility.switchControl`:

```dart
DV.Accessibility.switchControl.enabled = true;
```

## Data models and forms

A data model is declared once, as a private class, and the generator writes
the public class with its schema, CRUD, validation and serialization. The
annotation comes from `dartvel_core`; the widgets the model gets are built on
this package:

```dart
// lib/models/article.dart
import 'package:dartvel_core/dartvel.dart';

@DVModel()
class const _Article({
  required final String slug,
  required final String title,
  required final bool published,
});
```

```dart
Widget newArticleForm() => Article.Form();              // creates a record
Widget editArticleForm(Article a) => a.Form();          // edits this record
Widget articleTable(List<Article> all) => Article.Table(all);
Widget articlePage(Article a) => Article.Page.sync(a);
```

A form takes no save callback. Saving is what the form does, and whether the
reader may create or edit is answered by the model's policy, the same one the
page and the backend function ask.

## Device APIs

`DV.Platform` is one surface on every target. A feature the platform does not
have reports that it is unavailable, and calling a name nothing has bound
throws and names it, rather than returning a plausible default.

```dart
Future<void> shareReceipt(String orderId) async {
  await DV.Haptics.lightVibrate();
  await DV.Share.shareText('Order $orderId is on its way.');
}
```

Connectivity is a signal, so an offline banner is a widget that rebuilds:

```dart
final DVNetworkStatus status = DV.Platform.network.watch(context);
// online, metered, offline or unknown
```

The installed fonts, for a font picker, and the picked one in Flutter text.
An empty list always says why (a browser without the Local Font Access API, a
person who declined it, iOS, which gives apps no font files):

```dart
final DVFontFamilies families = await DV.Platform.fonts.families();
final String family = await DV.Platform.fonts.load(families.first);
final Widget line = DVText('Amazing grace').fontFamily(family);
```

fontconfig on Linux (verified against `fc-list` in a running app), the
Local Font Access API in Chromium browsers (verified in headless Chrome), the
registry on Windows, CoreText on macOS and `/system/fonts` on Android (those
three written, not yet run on the platform).

A file the application is opened with, or that is shared to it, arrives on
one stream on every target; the types are declared in
`dartvel.fileAssociations` and registered by `dartvel build`:

```dart
DV.Platform.associations.opened.listen((DVOpenedFile file) async {
  final List<int> bytes = await file.read();
});
// Where nothing can open the app with a file, the picker feeds the same stream.
await DV.Platform.associations.pick();
```

Run on Linux (opened through the desktop's own launcher, including files
handed to an already running instance) and on the web (`launchQueue` in
headless Chrome). Android, iOS, macOS and Windows delivery is unit-tested, not
yet run on a device; Tizen delivery is not wired. The picker fallback is there
when `DV.Platform.associations.canPick` is true.

The bindings reach native code through `dart:ffi` (X11, GTK and GDBus on
Linux, the Win32 API, the Objective-C runtime on Apple platforms),
`dart:js_interop` on the web and jnigen on Android. There are no platform
channels. Coverage differs by platform, by design and by progress: a browser
tab has no system tray, and on Android biometrics and NFC need an `Activity`
rather than a `Context`. The Platform section is `Partial`, and its entry in
`docs/spec-status.json` lists what each target binds and why the rest is
absent. The generated app registers the bindings for its target at startup.

### Media and the camera

Playback and the camera are box modes. The box's element owns the player or
the camera, so leaving the page releases the decoder, audio focus and the
camera light:

```dart
Widget trailer() => DVBox.video(
      const DVMediaSource.url('https://cdn.example.com/trailer.mp4'),
      captions: DVCaptions.track(
        'en',
        const DVMediaSource.url('https://cdn.example.com/trailer.en.vtt'),
      ),
      session: const DVMediaSession(title: 'Launch trailer'),
    );

Widget scanner(void Function(DVFile photo) keep) =>
    DVBox.camera(lens: .back, onPhoto: keep);
```

A YouTube or Vimeo page link plays in that site's own player inside the page,
because those sites serve no file a player could open:
`DVBox.video(DVMediaSource.url('https://youtu.be/AkFi90lZmXA'))` shows a
Play button, and pressing it loads the player in an embedded frame (YouTube's
no-cookie host, Vimeo with `dnt=1`; no video data until then). The frame is
`credentialless`, so it works on a cross-origin isolated page, which a wasm
build is by default. Off the web the same press opens the video's page.
`dvHostedVideoOf(link)` tells you which site a link is for.

A chart is a box too. `DVBox.chart(DVChart.bars(title: 'Enrolments by month',
points: [DVChartPoint('Nov', 12), DVChartPoint('Dec', 30)]))` draws bars
scaled to the largest value, each with its value above and its label below,
in the theme's primary colour unless you pass `color:`. `format:` writes the
values (`(kobo) => naira(kobo)`). A screen reader reads the title and then
every bar as "Nov: 12", and a chart with no points says "Nothing to show yet."

With several cameras, `DV.Platform.media.cameras()` lists them and
`DVBox.camera(device: id)` opens one; `lens: .screen` shares the display.
`DVBox.recorded(recorder: r, child: ...)` makes whatever a subtree draws
recordable: `r.start()` records an MP4, `r.start(streamTo: rtmpUrl)` streams
it live. On Linux, video frames, webcams, the X11 screen and the encoder all
go through GStreamer. On Windows they go through Media Foundation, WASAPI and
GDI in `dartvel_media_windows.dll` (Rust, built from `native/windows_media` by
this package's build hook, so the build machine needs `cargo`): files and URLs
play with sound, `DVWindowsMedia.audioOutputs()` and `selectAudioOutput(id)`
choose the speaker, cameras and the screen preview and take photos, and
`DVWidgetRecorder` records to an MP4 with no sound track; RTMP streaming and
HLS/DASH playback are not there yet.

Captions are text over the picture, so screen readers and Ctrl+F reach them.
The standard controls are labelled and keyboard-operable. A `DVMediaSession`
puts the player on the lock screen. Remote files go through a disk cache, and
`DV.Platform.media.precache(source, bytes: ...)` fetches the start ahead of
time. Which targets have a player, a camera, lock-screen controls and
picture-in-picture is listed under Media Playback and Capture in
`docs/spec-status.json`; elsewhere the box reports that nothing is bound
rather than drawing an empty rectangle.

Android builds generate Media3 playback and CameraX capture bridges and bind
them through JNI to these same controllers. Native event decoding and adapter
contracts are unit-tested; playback, camera hardware and lock-screen controls
still need an Android device run. Screen capture, DRM, casting, PiP and widget
encoding are not exposed by the Android adapter. iOS/macOS have event-schema
tests only, with no AVPlayer/AVFoundation backend or Apple build verification.

## The web: SEO and PWA

A page's `title` and `description` on `@DVPage` become its title, meta
description, Open Graph tags and structured data. `dartvel build web` writes
one prerendered HTML page per route, with those head tags and text a crawler
can read, plus `sitemap.xml` and `robots.txt`. Routes behind a guard are left
out of the sitemap. A page can tune its own entry:

```dart
@DVPage(
  title: 'Pricing',
  sitemap: DVPageSitemap(
    priority: 0.8,
    changeFrequency: DVSitemapChangeFrequency.weekly,
  ),
)
Widget _pricingPage(BuildContext context) => const DVText('Plans');
```

Every page also unfurls as a link-preview card the build draws for it: the
page title as a large headline beside a screenshot of the page, in the app's
theme and fonts. Set it for the app under `dartvel.seo.card` in pubspec.yaml
and for one page in `@DVPage`; the page wins field by field:

```dart
@DVPage(
  title: 'Launch week',
  card: DVSeoCard(eyebrow: 'Launch week', layout: DVSeoCardLayout.fullBleed),
)
Widget _launchPage(BuildContext context) => const DVText('Launch week');
```

`@DVPage(image: ...)` uses your own picture instead, `DVSeoCard(enabled:
false)` turns a page's card off, and `DVSeoCard(builder: myCard)` (or
`DVSeoCardView.template = myCard` for every page) draws the card with your own
widget.

The same build writes the PWA: manifest, icons, service worker and an offline
page. A same-origin request other than a GET that cannot be sent while
offline is queued by the worker and sent in order when the network returns. The install prompt is on `DV.Platform`:

```dart
if (DV.Platform.install.canPrompt) {
  final DVInstallOutcome outcome = await DV.Platform.install.prompt();
}
```

`canPrompt` is false until the browser says the app is installable, and
`prompt()` must run inside a user gesture, because browsers refuse it
otherwise.

URLs are paths rather than Flutter's default `#/` fragments, so a deep link
reaches the page it names.

### The time of day on a server-rendered page

The web build captures each page once and serves that capture as the page's
document, so a page that reads `DateTime.now()` serves the build's hour. Read
the time through `DVClock` instead:

```dart
DVClockBuilder(
  tick: const Duration(minutes: 1),
  builder: (BuildContext context, DateTime now) => DVText(formatTime(now)),
)
```

- `DVClock.now()` is `DVClock.renderInstant` (1 January 2026, 08:41 UTC) in
  the build's capture and in the frame the app hands over in, so the document
  and the app agree; it is the real time once the app has taken over, and from
  the first frame off the web.
- `DVClockBuilder` rebuilds when the clock goes live and on every `tick`
  after, on the boundary.
- Use it for what changes in place (digits, a date). What a page lays out or
  colours from the time (a night wallpaper, a greeting that wraps
  differently) belongs to the theme or the page's data: going live after the
  handover would change it in front of the visitor.

## Studio

Studio inherits the application’s effective Material theme. New projects use
`dartvelDefaultTheme(.light)` and `dartvelDefaultTheme(.dark)`, shared with the
Dartvel site, including its bundled Manrope font. Full theme parity is still
partial: Studio’s custom color tokens and the visible server-rendered first
frame have not yet been migrated.

Dartvel Studio is a visual page builder and data editor. It lives in this
package and is served by a web-server build at `/__studio`, to accounts that
have been granted access; it is never compiled into an app:

```yaml
dartvel:
  admin:
    enabled: true
```

```sh
dartvel build web-server
./server   # prints a one-time setup code: claim Studio with it at /__studio/setup
dartvel admin grant <user-id> --database dartvel_data/data.db   # more people
dartvel admin setup-code --database dartvel_data/data.db        # a new code, if the log is lost
```

In a web app served by its own server, a page published from Studio takes
over its route on the next load without a rebuild, and reverting it gives the
route back to the compiled page. A page exported from Studio is ordinary
Dartvel source.

Studio is a set of routes of the application rather than a second application
beside it, on the same render path as every public page: Ctrl+F has text to
match, a drag selects, the arrows scroll, and a remote's D-pad and switch
control move the focus. Every screen has its own address under the mount —
`<mount>` is Pages, `<mount>/<screen>` is that screen and
`<mount>/<screen>/<object>` opens one thing inside it — so a screen can be
linked, bookmarked and reloaded, and each is also served as a document a
reader without the app can read.

Studio's own controls answer the keyboard: every control is drawn from
`DVStudioIconButton`, `DVStudioControl` or `DVStudioSwitch`, so it takes the
focus, Enter and Space both press it, a screen reader is told its role and its
name, and the focus is drawn as a ring on the control itself. A control with
nothing to do — Undo with no history, Publish while publishing — says so and is
not a focus stop, rather than looking live and doing nothing. What these three
widgets are and what they deliberately do not cover is written down in
[`docs/studio/PARITY.md`](https://github.com/Danroyal001/dartvel_dev/blob/main/docs/studio/PARITY.md).

Sign-in uses the same focusable control. Tab from the password reaches Sign
in; Enter activates it. Submitting the password field also signs in, and both
fields expose their labels to assistive technology.
The readable `/data`, `/sitemap` and `/team` aliases under the Studio mount
preserve existing `/models`, `/routes` and `/access` links. Data record forms
open at `<mount>/data/<model>/<record>` and report stale links explicitly.

A model's records are listed 50 at a time, with where the page is in the whole
(`1–50 of 120`), a header per column that sorts it, a search the server
answers, a filter by a field's value, and a box on each row to choose several
and delete them at once after a confirmation. The list is part of the address
(`<mount>/data/<Model>?sort=name&order=asc&filter=tier:paid&q=ada&page=2`), so
it can be linked to and Back undoes a sort.

The pages are numbered as well as stepped through, a Columns menu hides and
shows columns (kept on the server for each signed-in person, so it follows them
to another device), and the ticked records can be deleted, downloaded as a
spreadsheet, published or unpublished (a yes-or-no field named `published`),
or have any yes-or-no field or field with a few fixed values set on all of
them. With nothing ticked, Download takes the whole list as searched and
filtered.

A filter is a field, how it compares (is, is not, less than, more than,
contains, is one of, as the field's type allows; numbers by value) and a value,
and every filter applies at once; each reads as words with its own Remove
button. Saved views keep a list under a name for the signed-in person. The
search, filters, order and page are one query to the database, and the page
the server renders for a model already carries that page of records, with a
link to every other page.

### Forms

`<mount>/forms` sets the spam protection every form has (`dartvel.forms`)
without a rebuild: protection on or off, the least time a person takes to fill
a form, and a captcha (Turnstile, hCaptcha or reCAPTCHA) by its site key and
the name of the server's environment variable holding its secret, which is
never typed or kept in Studio. It is kept as one record of Studio's settings
in place of pubspec.yaml until "Use pubspec.yaml again". The captcha is drawn
on the web only: a native build has no web page for the providers' widgets.

### Media

`<mount>/media` is the application's media library: the pictures and files it
keeps in `DV.FileStorage`, whichever store that is (the server's disk, S3,
Google Cloud Storage, Azure). Upload a file, search by name or alt text, give
a picture its alt text, copy its link, and delete it — Studio names the pages
that use a file before it goes. Each file has its own address,
`<mount>/media/<key>`, served as a document with its details and a preview.

The bytes stay in storage; the catalogue (name, type, size, picture size, alt
text, who uploaded it and when) is the `dartvel_media` collection in the
application's database. Files code put in storage are listed too. Uploads are
kept under `uploads/`, refused past 10 MB or when the bytes are not what the
name says (SVG is not taken: it can carry script), and served to every
visitor at `/_dartvel/media/<key>`; a file code put anywhere else is never
served publicly. Set `DV.FileStorage.configure(DVLocalFileStorageAdapter(...))`
or a bucket adapter on the server, or uploads live only as long as the
process.

The page builder's image has **Choose from Media** beside its address, and a
data model's picture or file text field (`photo`, `coverImage`,
`attachment`...) has the same button in the record form.

## Agent driver

`DV.Test.driver(pump: tester.pump)` lets a test, or a coding agent, use a page
the way a person does, through the semantics tree a screen reader reads:
`tree()`, `find(role:, label:)`, `tap`, `type`, `scroll`, `wait`, `status`
and `logs`. Password fields are named, never valued, and a stale ref, a
disabled control or a wait that cannot settle fail with `DV-DRIVER-002`,
`-003` and `-004`. It runs on the headless test host today; development
builds on other hosts are designed (`Partial`).

```dart
final DVDriver d = DV.Test.driver(pump: tester.pump);
await d.tap(d.find(role: 'button', label: 'Place order')!);
await d.wait();
d.dispose();
```

## Platform notes

- **Installed apps and home-screen apps** (Android, `Partial`).
  `DV.Platform.apps.list()` answers the launchable apps (package, name, icon as
  PNG) and `open`, `openSettings` and `uninstall` act on one. `icon(package)`
  draws one icon, so a launcher can show names first with `list(icons: false)`.
  `dartvel.android.launcher: true` in `pubspec.yaml` makes the app eligible as
  the phone's home screen, over the wallpaper, listed on Android TV, and never
  closed by Back. `requestDefaultLauncher()` shows Android's own "make this the
  home app?" question and `isDefaultLauncher()` says whether it is.
  `homePresses` has one event each time Home lands on the app as the home app,
  in front already or brought back, so a launcher closes its drawer;
  `recentsPresses` has one when Recents is pressed and the phone shows nothing
  over the app (HiOS hosts Recents in its own launcher). Both hear the press as
  it happens. A home app can never be the phone's Recents, so
  `dartvel.android.recentsService: true` adds an accessibility service the
  person turns on once (`openRecentsServiceSettings()`, `isRecentsServiceOn`):
  from then on the Recents button brings the app forward and `recentsPresses`
  fires. `homeAppSignals` lists everything the system tells the home app
  (Home, Back, pauses, focus, each close-system-dialogs reason, the windows
  the service sees), for a diagnostics screen.
  What every standard launcher does on top: `shortcuts(package)` lists an
  app's own shortcuts (LauncherApps; only the home app may read them) and
  `openShortcut` starts one; `packageChanges` has one event per install,
  uninstall, update or change as Android broadcasts it;
  `expandNotifications()` pulls the shade down; `lockScreen()` locks the
  screen through the Recents service while the person has it on;
  `closeApp(package)` asks the system to stop an app's background processes
  (`ActivityManager.killBackgroundProcesses`; `dartvel.android.launcher: true`
  declares the normal `KILL_BACKGROUND_PROCESSES` permission), as a Recents
  screen does when a card is swiped away. It answers `false` on Android 14 and
  later, where Android lets an app stop only its own processes, and for an app
  that is in the foreground or kept alive by a foreground service it stops
  nothing; `canClose` says whether the platform has the call at all;
  `closeAppReport(package)` makes the same request and returns what the phone said (Android's
  version, the maker's build id, whether the permission is granted, the app's stopped
  state, the error raised) for a diagnostics screen; `appState(package)` reads
  the stopped and system-app flags; `foregroundServiceApps` lists the apps showing a
  foreground-service notification (needs the badge service); and
  `forceStop(package)` does what the person does in Settings, for any app on any
  Android version: it opens the App info page, presses Force stop and the dialog's
  button, checks the phone has the app in its stopped state, and goes back. It needs
  `dartvel.android.recentsService: true` and the person turning that accessibility
  service on; the service then reads the Settings screen only while a force stop
  runs. Buttons are found by resource id first, then by their English label, and the
  answer (`DVForceStopResult`) says what happened. Verified only by string tests of
  the generated Kotlin and by the APK build, not on a device;
  `pickWallpaper()` opens the wallpaper picker; `openSystemSettings(page)`
  opens a page of the phone's Settings (each `DVSystemSettingsPage` carries
  the words a search finds it by); and with
  `dartvel.android.notificationBadges: true`, `notificationCounts` gives the
  number of notifications each app shows, for badges, once the person allows
  notification access (`isNotificationAccessOn`,
  `openNotificationAccessSettings()`). Only counts leave the service. Elsewhere
  `isSupported` is false:

  ```dart
  final List<DVInstalledApp> apps = await DV.Platform.apps.list();
  await DV.Platform.apps.open(apps.first.packageName);
  ```

- **Web.** dartvel.dev is built with this package, and runs as a static
  build.
- **Desktop** (multi-window is `Partial`). `DV.Platform.window.open(route)`
  never fails: where a real window cannot be created it navigates to the
  route instead and reports why.
  Real OS windows need the separate `dartvel_windowing` package, which is not
  published, because it depends on Flutter's internal windowing API.
- **Tray and menu-bar applications.** `DV.Platform.tray.show(...)` puts up an
  icon on macOS (status bar), Windows (notification area) and Linux
  (StatusNotifierItem); its menu takes separators, disabled header lines,
  check and radio marks and submenus, and `tray.update(...)` changes the icon,
  tooltip or menu in place. Set `DVWindowManager.exitPolicy = .explicit` and
  closing the main window hides it instead of quitting;
  `DV.Platform.window.show()` and `.hide()` bring it back and send it away,
  and `DV.Platform.launchAtLogin` starts the app at login:

  ```dart
  await DV.Platform.tray.show(
    icon: DVAsset.trayDisconnected,
    template: true, // macOS draws it in the menu bar's own colour
    tooltip: 'Disconnected',
    onActivate: () => DV.Platform.window.show(), // Windows and Linux click
    onSelected: (String id) { /* by id, submenus included */ },
    menu: const <DVTrayMenuItem>[
      DVTrayMenuItem.header('Disconnected'),
      DVTrayMenuItem.separator(),
      DVTrayMenuItem(id: 'profiles', label: 'Profiles', children: <DVTrayMenuItem>[
        DVTrayMenuItem(id: 'home', label: 'Home', checked: true, radio: true),
      ]),
      DVTrayMenuItem(id: 'quit', label: 'Quit'),
    ],
  );
  await DV.Platform.tray.update(icon: DVAsset.trayConnected, tooltip: 'Connected');
  ```
- **Terminal** (`Partial`). `dartvel build linux-cli` renders the same app in
  a terminal. It is opt-in at build time, so no other build links terminal
  code.
- **Embedded and TV targets** (Tizen, webOS, Sony eLinux, tvOS) are built
  through each vendor's embedder. Status and evidence per target are in
  [`docs/build-targets.md`](https://github.com/Danroyal001/dartvel_dev/blob/main/docs/build-targets.md);
  some targets have been built and not run, and Fuchsia does not build.

## Links

- [API reference](https://pub.dev/documentation/dartvel_flutter/latest/)
- [Repository](https://github.com/Danroyal001/dartvel_dev)
- [Getting started](https://github.com/Danroyal001/dartvel_dev/blob/main/docs/getting-started.md)
- [NEW_SPEC.md](https://github.com/Danroyal001/dartvel_dev/blob/main/NEW_SPEC.md),
  the design specification. It describes where Dartvel is going; where it and
  the code disagree, the code wins.
- [Implementation status per spec section](https://github.com/Danroyal001/dartvel_dev/blob/main/docs/spec-status.json)
- [dartvel.dev](https://dartvel.dev)

## The name

The framework is Dartvel and the command is `dartvel`. The pub.dev package for
the CLI is `dartvel_dev` because `dartvel` was taken on 2026-08-06 by an
unrelated package.

## Forms and accessibility (framework-level)

- A field is known by its label, not by its place in the list. `DVBox.list`, `.row`, `.wrap`, `.scrollableList` and the other collections give each field that has no key of its own one made from its label (and a count, when two fields share a label), and carry any key you gave through the wrappers they add (`Expanded` round a field in a row, the near-screen wrappers of a list longer than 24). So a line put above a form's fields when it is refused, or a field added above the others, never moves one field's text, focus or screen-reader name onto another: each keeps its own semantics node, and Tab still walks the fields in order. A text field (`.input(...)`), `DVSwitch` and `DVChoice` with a label are found directly or inside the boxes that wrap them. A grid or masonry cell that moves to another row or column when a sibling is put before it keeps its field too: each keyed cell gets a global key while it is in the collection. Enter in a form (`DVForm`, `DVFormScope`) goes to the field drawn next, and submits from the field drawn last, also after a field was put above the others.
- `DVVisibilityToggle.eye` / `.none` / `.custom(builder)` controls the visibility toggle on sensitive fields. `.input(obscureText: true)` gets the eye by default; `.none` turns it off and `.custom(builder)` replaces it with a control of your own. The eye is one button named "Show password" (also its tooltip) with a pressed state (`aria-pressed` on the web), the same on the account pages and in Studio, and present in the server-rendered HTML before Flutter takes over; the app keeps what was typed there.
- In widget tests, find a control by its tooltip with `find.dvTooltip('Save')` from `package:dartvel_flutter/testing.dart`. Every Dartvel control names itself once, by its own label, with a tooltip excluded from semantics, so Flutter 3.50's `find.byTooltip` finds nothing there; `find.dvTooltip` finds those and every tooltip `find.byTooltip` did. `dartvel upgrade --project` moves an app's tests to it.
- Reduced motion is honoured by every animation Dartvel runs: `animate()`, `.reveal()`, page transitions, the back-to-top and keyboard scrolls, the find-in-page scroll, the loading bar and Studio's toggles jump to their end state when the platform asks for less movement -- Android's Remove animations, the web's `prefers-reduced-motion`, or iOS Reduce Motion (Flutter 3.50's `MediaQueryData.reduceMotion`, which Flutter's own animations ignore) -- or when the app calls `DV.Accessibility.useReducedMotion(true)`. `context.screen.reducedMotion` gives the same answer for an app's own animations.
- `DV.Auth.askForCode(context, sentBy: ..., barrierBuilder: ...)` asks for a code that was sent. `sentBy` (`DVNotificationChannel.email` by default, or `.sms`) picks the autofill hint: `emailOTPCode` for a mailed code on Android, `oneTimeCode` otherwise (all iOS and the web know). A texted code (`.sms`) is also read from the message and submitted by itself, as a field of the `.input(kind: .smsCode)` kind is: WebOTP in Chrome and Edge on Android (in the server-rendered page too, carried into the app at the handover), the SMS User Consent API in the Android app (no SMS permission; `dartvel build android` adds it for code that asks), and Messages' suggestion above the keyboard on iOS and Safari. Send the code with `DVNotificationMessage(oneTimeCode: code, channels: [.sms], ...)` and the text ends with `@<your host> #<code>`, which binds it to your site; `dartvel.smsCode` turns that off (`bindToSite: false`), adds an Android app hash (`androidAppHash`) or leaves the Android reader out (`androidConsent: false`). `barrierBuilder` draws your own barrier behind the modal; a tap outside still dismisses it and a screen reader still hears "Dismiss", whatever you draw.
- Every `DVForm` is keyboard-accessible with nothing added: Tab walks the fields and controls in draw order, Enter moves to the next field and submits from the last one, and every `.onTap()`/`.onPressed()` control is a focusable button with a visible focus ring and a screen-reader name. A refused save is announced in a live region and puts the focus on the field at fault. `DVFormScope` is the public piece for inputs a form does not draw itself.

## Drag and drop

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

```dart
Widget fileInbox(BuildContext context) {
  final message = context.signal('Drop files, links or text');
  void received(DVDropEvent event) {
    message.value = event.files.isNotEmpty
        ? event.files.map((file) => file.name).join(', ')
        : event.urls.isNotEmpty ? event.urls.join(', ') : event.text ?? '';
    // File contents are available with: await event.files.first.readBytes().
  }
  return DVBox.list([
    DVText(message.value),
    DVText('Choose files instead').onTap(() async {
      final event = await DV.Platform.dragDrop.chooseInstead();
      if (event != null) received(event);
    }),
  ]).dropTarget(onDrop: received);
}
```
