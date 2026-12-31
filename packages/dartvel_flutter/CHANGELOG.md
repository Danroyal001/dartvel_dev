## 3.50.14 — 2026-12-30

- The paint snapshot records the copies of a picture drawn from a variant (`set`), so the SSR-first page lists them as its `srcset`. See the root CHANGELOG.md.
- `DVAIReasoning` (`.off()`, `.effort(DVAIReasoningEffort)`, `.maxTokens(n)`) and `extraBody` on every HTTP AI adapter and per call (`chat`, `structuredOutput`, `DVAIAgentRequest`), mapped to each provider's own reasoning field. Default unchanged: nothing is sent unless set. See the README's "Reasoning and extra request fields".
- A `DVBox.image` with alt text is its own image node for screen readers and the server-rendered page; it no longer merges into the node around it. See the root CHANGELOG.md.

- `DVModifier.pageRow(name)` and `.pageRows(name)` mark a list's rows for the server-rendered page; a module slot's cards are rows of the slot. See the root CHANGELOG.md.
- Studio's setup page (`<mount>/setup`) claims Studio with the server's one-time setup code, by signing in or signing up, and says when Studio already has an owner. `dvServerDocumentAttribute` reads a `data-` attribute the server wrote into the page. See the root CHANGELOG.
- Texted one-time codes fill themselves in: `.input(kind: .smsCode)` and `askForCode(sentBy: .sms)` read the code with WebOTP on the web and the SMS User Consent API on Android. See the root CHANGELOG.md.
- `DVDataTable(reorder:)`, `DVDataReorder`, `dvReorderPositions`; Studio drags `@DVModel.sortOrder()` rows into order; `dvStudioMediaPickValues`. See the root CHANGELOG.md.

## 3.50.13 — 2026-12-28

- The GStreamer API (`DVGStreamer.runToEos`, `DVGStreamerPlayer`, `DVGStreamerFrameEncoder`) compiles for the web: the web stub matches the Linux API, and a test fails if they drift. See the root CHANGELOG.md.
- `DVClock` and `DVClockBuilder`: the time of day is one fixed instant in the build's capture and in the frame the app hands over in, then the real time, so a server-rendered page never bakes in the build's hour. See the root CHANGELOG.md.

## 3.50.12 — 2026-12-26

- Nearly every `dartvel` command is a typed `@DVCommand` function, and `dartvel deploy --dev` / `--provider server` / `--watch` install a web-server build with an incremental rebuild per edit; builds rerun only what an edit touches and the backend hot reloads a function edit; sign-in, sign-up and account pages carry the app's own name, icon and colours, and an app with no icon gets the Dartvel logo; social sign-in in one line per provider (`DVExternalProvider.google`, GitHub, GitLab, Bitbucket, Microsoft, LinkedIn, Slack, X); mail with cc, bcc, reply-to and attachments on every provider; phone device APIs (keep awake, orientation, brightness, battery, review, calendar, compose, secure storage); `DV.Calls`, `dartvel.ads`, offline backend function calls, several billing providers, per-tenant modules and addresses; the `.dv` language; `dartvel inspect schedules`; a pinned window on Windows is placed on its display again. Full list: the repository CHANGELOG.md.

## 3.50.11 — 2026-12-24

- Text buttons take a press anywhere on their box, and a screen-sized control no longer covers the server-rendered page; Android builds declare only the permissions the code uses (`DVCameraControls.photo` for a camera box with no microphone; biometric and foreground-service permissions only when used; no DUMP or BLUETOOTH_PRIVILEGED components); "Sign in with" links work from the keyboard and screen readers; the server-rendered page keeps a header and a bottom bar fixed; a page in a full-screen layout scrolls and its scroll button clears a bottom navigation bar; the web-server no longer sends its routes manifest; page-edit builds re-read only the routes that ran the changed code. See the root CHANGELOG.md.

## 3.50.10 — 2026-12-23

- Sign in with another site's accounts (`DVExternalSignIn`, any OAuth 2.0 provider); YouTube and Vimeo play inside the page; charts (`DVBox.chart(DVChart.bars(...))`); account deletion now erases the account's sessions, Studio grants and first-run ownership, and the privacy log keeps a pseudonym; Android adaptive launcher icons and one `dartvel.icon` config for every platform (with Studio's App icon page); one real application id for every native build, never `com.example`; RECORD_AUDIO only when the app records video; `--arch` one-ABI Android builds with Gradle's build cache; lighter web-server rebuilds; fixes for a function returning the app's own data model, function-typed widget parameters and the server-rendered password eye. See the root CHANGELOG.md.

## 3.50.9 — 2026-12-22

- Modules switch on and off while the app runs (enable, disable, uninstall with data cleanup, dependencies, settings, hooks, menu and dashboard slots, Studio's Modules screen); backend functions read the raw request (signed webhooks, client address); DVCameraBox; fixes for `_guard` pages signed out, `DV.Theme.setMode`, SQL keyword field names, id+slug models, module function names and types, private declarations in function files, DVNavLink focus, a server whose database is down or absent. See the root CHANGELOG.md.

## Unreleased

## 3.50.8 — 2026-12-17

- Released with Dartvel 3.50.8: in the SSR-first document a consent banner, bottom sheet or app bar pinned over the page's links now takes the press, so a link under it can no longer be pressed through it. See the root CHANGELOG.md.

## 3.50.7 — 2026-12-16

- **Fix: a page that was still loading could be captured as its shell, and the build then failed its own accessibility check.** The semantics read moves a running app from route to route and waits for the tree to hold still for three looks. A route's page is a deferred library: until it has arrived and drawn once the route shows only its loading state, and nothing the read watched changed in that time (no request out, no new resource, the text was the layout's), so it was taken for a finished page. sigmadev.digital's `/product-category/plans-online` was written as its navigation and footer, byte for byte the loading state, with no level-1 heading (`[page-heading] The page has headings but no level 1`) while the three sibling routes, the same page, were fine. `DvDataLoader`, which every route's page is loaded through, now holds the capture (`DVCaptureHold`) from the moment its load starts until the frame that draws the result, releases it when the load fails or the route is left, and holds again when the route's params change. Routes that load at once are held for one frame.
- **Windows media.** A Windows app now plays video and audio. `dartvel_media_windows.dll` (Rust, `native/windows_media`, built by this package's build hook when `cargo` is on the build machine) decodes with Media Foundation, speaks through WASAPI and keeps the picture and the sound together on a thread of its own; Dart reaches it over `dart:ffi` (`DVWindowsPlayer`, registered by the Windows bindings; no platform channel, nothing to install, nothing to redistribute). Files, URLs and assets, seek, volume, loop, end of stream; HLS/DASH manifests and DRM are not played. `DVWindowsMedia.audioOutputs()` lists the speakers and `DVWindowsMedia.selectAudioOutput(id)` moves every player to one, live. Without Rust on the build machine the app builds without the library and a video says why (`DVWindowsMediaLibrary.loadError`).
- **Windows screen, cameras, photos, recording** in the same library (`dvwm_capture_*`, `dvwm_recorder_*`): the screen by GDI (any machine, any session that has a desktop), cameras by Media Foundation capture sources, a JPEG photo of the newest picture, and the programme recorded to H.264 MP4 (no sound track yet; no RTMP).
- **A window pinned to a display.** `DVWindow.pinToDisplay(hint)` keeps a window full screen on one display for as long as it is open: it goes there when the display is plugged in, leaves full screen and moves to the primary display when it is unplugged (never left on a screen that is not there, never full screen on the wrong one), and goes back when the display returns (`DVDisplayPin`, `DVPinPlanner`). `DVWindow.moveTo(hint)` and `DVWindow.nativeBounds()` (where Windows or X really put the window) are new, with the `window.moveTo` and `window.bounds` bindings.
- `dartvel_windowing`: on Windows a window opens on the display `DVWindowOptions.display` names and `setFullscreen(true, on: ...)` fills that monitor (a borderless window the size of the monitor, found by its Windows device name); `takesFocus: false` is applied with `WS_EX_NOACTIVATE`. They were refused on Windows before.

## 3.50.6 — 2026-12-12

- Released with Dartvel 3.50.6: web builds work again (3.50.5 failed in dart2js on a 64-bit literal), plus the data layer (relations, references, pagination, validation), middleware, events, sessions (Redis), model sync across instances, hosted search indexing, signed routes, e-mail verification, password reset, auth events and the rate limiter, backend function parameter validation, background and durable functions, queue scheduling, reversible file and cache transactions, and Linux packaging channels. See the root CHANGELOG.md.

## 3.50.5 — 2026-12-10

- Released with Dartvel 3.50.5: `DV.Platform.apps.forceStop` and `closeAppReport` for a home app's Recents, sessions, database pagination and Linux packages. See the root CHANGELOG.md.

## 3.50.4 — 2026-12-10

- Released with Dartvel 3.50.4: `DV.Platform.apps.closeApp` for a home app's Recents, and extension popup fixes. See the root CHANGELOG.md.

## 3.50.3 — 2026-12-06

- Released with Dartvel 3.50.3: `dartvel.server.requestTimeoutSeconds` for long uploads. See the root CHANGELOG.md.

## 3.50.2 — 2026-12-06

- A link's preview card is drawn in the theme the link is drawn in; `dvProjectTheme` applies a project's `dartvel.theme` colours. Booking and outbound taps never wait for analytics. See the root CHANGELOG.md.

## 3.50.1 — 2026-12-05

- Controls with `.onTap()` and `DVNavLink`s report presses to interaction analytics, named by their accessible name; `.track('name')` (or `DVNavLink(track:)`) counts a named event and `.untracked()` leaves a control out. Studio has an Analytics screen.

## 3.50.0 — 2026-12-05

- `dvLoadDeferredPages(loaders)`: loads every generated page's deferred library in real time, then drops the cached futures. Called by the `test/flutter_test_config.dart` that `dartvel routes` writes.
- **Breaking:** Dartvel's widgets are built on `material_ui` and `cupertino_ui`. Flutter 3.50 deprecates `package:flutter/material.dart` and `package:flutter/cupertino.dart` for those packages, and they are separate copies of the libraries, not re-exports: `material_ui`'s `Theme`, `Material`, `MaterialApp` and `TextField` are different classes from `flutter/material`'s. Every import in dartvel_flutter, dartvel_windowing, the site, the examples and the preview app moved (with Flutter's own `dart fix --code=migrate_design_widgets`), and dartvel_flutter depends on `material_ui: ^1.11.1` and `cupertino_ui: ^1.1.7`. An application must move too, or its pages are built on a second Material library that finds no `Material` above it and is never given the app's theme; `dartvel upgrade --project` does it. A host app that mounts Dartvel's router (`dartvelGoRouter`) must use `material_ui`'s `MaterialApp`.
- In widget tests, `find.byTooltip` no longer finds a Dartvel control's tooltip. flutter_test 3.50.1 matches only `flutter/material`'s `Tooltip` when the tooltip adds nothing to the semantics tree, and every Dartvel control names itself once, by its own label, with a `material_ui` `Tooltip` that is excluded from semantics. Use `find.dvTooltip('Save')` from the new `package:dartvel_flutter/testing.dart`: flutter_test's rule read off material_ui's class, so it finds every tooltip `find.byTooltip` did too. `dartvel upgrade --project` moves an app's `test/` and `integration_test/` onto it (sigmadev.digital had 28 tests on `find.byTooltip`).
- Shell routes and the router's error page keep their Material page. go_router 14 picks the page for a route with a plain `builder` by looking for `flutter/material`'s `MaterialApp`, which a `material_ui` app is not, and would fall back to a page with no transition; `DVShellRoute`, `DVStatefulShellRoute` and `DVRouter(errorBuilder: ...)` now ask for a `MaterialPage` themselves.
- Reduced motion covers iOS Reduce Motion. Flutter 3.50 reports it as `MediaQueryData.reduceMotion`, separately from `disableAnimations` (Android's Remove animations, the web's `prefers-reduced-motion`), and its own animations ignore it; Dartvel read only `disableAnimations`, so on an iPhone with Reduce Motion on every page transition, animated box and scroll still moved. `context.screen.reducedMotion` and `DV.Accessibility.reducedMotion` now answer true for either setting, and every animation Dartvel runs goes through one check: `animate()` and offset moves, `.reveal()`, page transitions (the route takes no time, pushed and popped), the back-to-top and keyboard scrolls (Home, End, Page Up/Down and the arrows now jump), the find-in-page scroll, the loading bar and Studio's toggles and pulsing status line.- `DVBox.scrollableList(..., itemExtentBuilder: (index, dimensions) => 72)` gives each row's height by its index among the children (Flutter 3.50's `itemExtentBuilder` on separated lists), so a long jump or a scrollbar drag places rows without building every row before them. It is asked only about rows, never about the gaps (they are `spacing` tall) or past the end.
- `DV.Auth.askForCode` and `DV.Auth.AskForCodePage` take `sentBy` (`DVNotificationChannel.email` by default, or `.sms`). On Android an e-mailed code field now carries `AutofillHints.emailOTPCode` (Flutter 3.50), so the mail app can offer the code; a texted one keeps `oneTimeCode`. iOS and the web read only the first hint and know only `oneTimeCode` (`one-time-code`), so they keep it. The account page's "Code from the e-mail" field is an e-mailed code.
- `DV.Auth.askForCode(barrierBuilder: ...)` draws the barrier behind the modal (Flutter 3.50's `RouteBarrierBuilder`), handed the default barrier to wrap or replace. What it draws gets no taps and no semantics; Dartvel keeps a clear barrier over it, so a tap outside still dismisses and a screen reader still hears "Dismiss" even when the app replaces the default outright. Without it the dialog is unchanged.

## 3.47.28 — 2026-12-05

- **Cards in a grid row can end level.** `DVBox.grid(..., crossAlign: DVCrossAlign.stretch)` (and `.grid(crossAlign:)`) gives every cell of a row the height of its tallest cell, the way a CSS grid lays out its items, so a card with a longer line no longer stands taller than its neighbours. `center` and `end` place shorter cells in the middle or at the bottom of the row. Without it a grid lays out exactly as before.
- **Depth and motion on the modifier chain.** `.liftOnHover()` raises a box a few pixels and deepens its shadow under the mouse, `.pressScale()` gives it a little under a press, `.interactive()` is both (the card and link preset), `.tilt()` turns hero media toward the mouse in 3D with `.parallax(depth)` layers drifting inside it, and `.depth(0..5)` is one soft shadow scale for every surface. `.revealOnScroll(order: n)` staggers a row, `.focusRing(color)` colours the keyboard ring, and `.motion(const DVMotion(...))` sets the values for a page or section. App-wide defaults come from `dartvel.motion` in `pubspec.yaml`.
- **All of it respects reduced motion and never shifts the layout.** Only transform and opacity change, so nothing around a box moves; the system's reduced-motion setting, `DV.Accessibility`, `dartvel.motion.enabled: false` and `.motion(DVMotion(enabled: false))` keep every box still. The tilt and the lift follow a mouse only, so a phone never tilts. No semantics node, focus stop or tooltip is added, so keyboard and screen-reader behaviour and the server-rendered page are unchanged.
- **Page transitions follow reduced motion.** With it on (or motion turned off for the app), the next page simply appears.
- **A revealed section on the first screen is never hidden.** `revealOnScroll` used to start every section at opacity 0, so on an SSR-first page the content already on screen blanked and faded back in when the app took over. What is on screen at the first layout now stays as it is; only sections below the fold rise in when scrolled to.
- Link-preview cards for every public route, drawn by the app in its own theme during the SSR-first capture and named in og:image with its size; `dartvel.seo.card` and `@DVPage(card:, image:)` resolve field by field like every SEO setting. See the root CHANGELOG.md.

## 3.47.27 — 2026-12-04

- Released with Dartvel 3.47.27: data models with a nullable list, map or nested model field compile again; `dartvel routes` about twice as fast on widget-heavy apps. See the root CHANGELOG.md.

## 3.47.26 — 2026-12-04

- Released with Dartvel 3.47.26: data models with a list, a map or a nested model field save (they were refused by SQLite); mounted modules with pages and server code build and run. See the root CHANGELOG.md.

## 3.47.25 — 2026-12-03

- Images have their own right-click menu: Open image in a new tab, Save image (the browser's download on the web), Copy image address, and More for the browser's menu. Every `DVBox.image` with an address gets it; `DVImageSaver.install` saves elsewhere.

## 3.47.24 — 2026-12-01

- A link's preview card carries its tooltip: resting on the words of a `DVNavLink` whose words have `.tooltip('...')` now opens the card (it showed only the tooltip, which kept the card from ever building), and the card's address line names the link, `/services (Nails, lashes, massage)`, from the tooltip or `semanticLabel`. The bubble gives way when the card opens.
- The "To the bottom / Back to top" button is on by default for `DartvelLayout`; turn it off with `pageScrollToTop: false`.

## 3.47.23 — 2026-11-29

- Version aligned with dartvel_core 3.47.23.

## 3.47.22 — 2026-11-28

- Version aligned with dartvel_core 3.47.22.

## 3.47.21 — 2026-11-28

- Version aligned with dartvel_core 3.47.21.

## Unreleased

- Every `DVNavLink` shows a preview by default, with nothing to register: a route without a registered preview gets a card from its server-rendered title and description, `DVNavLink.external` (which never previewed) shows the other site's title, description, site name, icon and image from the app's own server, and a file, `mailto:` or `tel:` link says what it is and where it goes. Keyboard focus now opens the card too. `preview: DVLinkPreview.none` is the only way to turn it off.

- Images have their own right-click menu: Open image in a new tab, Save image (the browser's download on the web), Copy image address, and More for the browser's menu. Every `DVBox.image` with an address gets it; `DVImageSaver.install` saves elsewhere.

- `DVTimerCountdown` takes the modifier chain: `DVTimerCountdown(timer).fontSize(40).fontWeight(.w700)`, as `DVText` does; `modifier:` still works.

## 3.47.20 — 2026-11-26

- `DV.Timers` and `DVTimerCountdown`: named countdowns that ring with a chime and a notification, several at once, kept across a reload; the browser notification has +1 min and +5 min buttons, Android rings from a system alarm with the app closed (`dartvel.timers: true`), and `DV.Timers.reach` says where a timer cannot ring.

## 3.47.19 — 2026-11-26

- **The modifier chain goes on the widget, as the spec writes it:** `DVText('Where voice mode sits').fontSize(17).fontWeight(.w700).color(ink)`, `DVBox(child).padding(12).rounded(8).tooltip('Open').onTap(open)`, on `DVBox.list(...)` and `DVBox.row(...)` too. Every `DVModifier` step is a method of `DVText`, `DVBox`, `DVChoice` and `DVSwitch` (`DVModifierChain`), with the same parameters, applied to the modifier the widget already has, so it draws exactly what the same chain on a `DVModifier` draws; a tap or drop target is still reported at the application's own line. The mixin is written from `DVModifier` by `packages/dartvel_flutter/tool/modifier_chain_source.dart`, and a test fails when the two disagree. `.modifier(shared)` still layers a shared `DVModifier` value. The README, the spec, the docs, the docs samples and the `dartvel create` / `dartvel generate page` scaffolds use the chain; `DVText('...', DVModifier()...)` and `.modifier(DVModifier()...)` are the old shape.
- **`DVChoice` and `DVSwitch`.** `DVChoice<T>(options:, selected:, name:, onChanged:, label:, optionTooltip:)` picks one of a few values as chips that wrap (never past the edge at a large text size on a phone), or `style: .menu` for a longer list; each option is a button a screen reader hears as selected or not, and Tab and Space reach and pick it. `DVSwitch(label:, explanation:, value:, onChanged:)` is one row that is one control: a tap or Space anywhere flips it, one Tab stop, the label as its tooltip and name and the explanation as its hint; without `onChanged` it shows its value and cannot be changed. Application code no longer needs Flutter's `SegmentedButton`, `DropdownButtonFormField`, `ChoiceChip` or `SwitchListTile`.

## 3.47.18 — 2026-11-26

- No page scroll button when the server sets `DARTVEL_OFF=page-scroll-button`. Links preload nothing while the build's capture reads the page (`DVRoutePrefetch.offForCapture`).

## 3.47.17 — 2026-11-26

- Version aligned with dartvel_flutter 3.47.17.

## 3.47.16 — 2026-11-26

- Accessibility controls, opt-in: `DV.Accessibility.controls`, `DVAccessibilityFrame` (text size, high contrast and reduced motion for the whole app, the device's settings always counting), `DVAccessibilityButton` (the app's own placement, `more:` for its own settings) and its panel, the framework's floating button on every page, and `dvHighContrastTheme` for an app with no high-contrast theme of its own. Kept per visitor.

## 3.47.15 — 2026-11-26

- The long-page "To the bottom / Back to top" button (`pageScrollToTop`) takes clicks only on its own 44 px circle. Its semantics node was not a node of its own, so where nothing beside it had a tap or a name of its own (sigmadev.digital's header links are separate nodes), Flutter merged its name, role and tap up into the page shell's node, which fills the window: after the app took over, a click on an empty part of the header or the page scrolled to the bottom, the next one back to the top. 3.47.11 (#326) had only kept the server-rendered document from drawing that node over the page. The button is now a semantics container, and a browser test builds an app with `flutter build web` and presses it with a mouse and a finger at 390 and 1366 px.

## 3.47.14 — 2026-11-26

- Version aligned with dartvel_core 3.47.14.

## 3.47.13 — 2026-11-26

- The held SSR-first handover never strands the page. A failure while it waited for the app's field (reading the document's field threw, in a test) left the handover waiting for good: the document stayed over a running app. Now the app takes the page and the failure is reported.

## 3.47.12 — 2026-11-26

- With SSR-first, what a visitor typed on a sign-in page before the app loaded is no longer lost. The sign-in form of eatingtoday, Elena, Wahala, Tori and Cloud is built after the app's first frame, once the session check says nobody is signed in, so at the handover there was no app field to carry the text into, and the document went away with it. The handover now waits for the app's field: the document stays the page and keeps taking typing, and the text, caret and focus go over as soon as the field is there (or the app goes to another address, or 6 s pass; with nothing typed nothing waits). The app's first frame focusing its view or a node of its semantics behind the document no longer takes the keyboard from the field being typed in.
- With SSR-first, a page whose `DVPageData` document only repeats what the app's page says is laid out in the app's look. On a web-server build the data's document replaced the page the build had captured and laid out, so ChopDesk's sign-in and sign-up pages went out as a plain reading column and jumped at the handover. When every heading, paragraph and link of the document is already in the captured page, the captured page is served, under the data's title, description and structured data; a document with anything more (a job list, a record's page) is served as written.
- A form that reads the server-rendered field as it is built (the sign-in page's `dvTakeOverServerField`) no longer empties it while an SSR-first document is the page. eatingtoday's sign-in emptied the visitor's email field under their fingers, and the form built again after the session check found it taken, so the text was in neither field. The handover carries the fields and then empties each one it carried, so nothing typed is left in the page and a later form does not take it twice.
- A mouse press no longer logs `Exception: Exception` on wasm builds. The browser-click listener read the pointer's `clientX` as an integer (package:web declares it `int`); Chrome gives it as a fraction of a pixel, which dart2wasm refuses, so every press on a button (sigmadev.digital's cookie "Accept all", "To the bottom") threw out of the browser's event dispatch. Pointer and drop positions are read as numbers.

## 3.47.11 — 2026-11-26

- With SSR-first, a style one width sets and the next does not is undone at the next width. A clip at 1024 px (dartvel.dev's docs menu item at its panel's bottom edge) stayed in force at every wider width and cut the item in half.
- A painter can say the outline it fills: `DVDescribedShape.describeShape` returns a `DVShape` (SVG path data in the box's pixels, even-odd or non-zero) beside `DVDescribedPainter`'s gradients, and the SSR-first document clips the box to it (`clip-path: path(...)`). A logo drawn as a path (dartvel.dev's mark) is there from the first paint instead of appearing at the handover.

## 3.47.10 — 2026-11-25

- What a visitor typed before the app loaded is in the app's field after it, with the caret or selection and the focus, and typing never waits: just before the app says it has drawn, each document field's text goes into the app's field of the same name (its semantics label; by order when no name matches and both pages have the same fields), as typing (formatters and `onChanged` run), focus moves to the field the visitor was in, and each keystroke that still lands in the document's field follows until the app's field has the keyboard. A field the visitor never touched keeps the app's value; a selection inside a field no longer holds the handover.
- With SSR-first, a button pressed before the app loads is not dead: it shows it is busy, and once the app has taken over the press is made on the app's button of the same name. Buttons in the server-rendered page are Tab stops and take Enter and Space.
- Nothing pressed on an SSR-first page is dropped during the handover. The document kept fading for 200 ms with `pointer-events: none`, so a press then landed on nothing. It now keeps taking presses while it fades (it lies exactly over the app): a link navigates, a button queues, and any other press is made again on the app's element at that point once it has the page.
- `.input(kind: ...)` opens the right keyboard. `DVInputKind` (text, email, phone, number, decimal, url, password, newPassword, name, streetAddress, oneTimeCode) sets the keyboard, the autofill hints and, on the web, the input's type, `inputmode` and `autocomplete`, in the server-rendered page too. password and newPassword also hide the text. A field with no kind is unchanged.
- `DV.Platform.media.pickImage()` and `pickFiles(types:, multiple:)` pick an existing photo or file as a `DVFile`, which `readCapture` reads on every target (a path on a device, the picked bytes in a browser). `canPick` says whether there is a picker; a target without one throws `DVPickUnsupported`.
- A page with `resizeToAvoidBottomInset: false` no longer moves when the on-screen keyboard comes up: it keeps the room above the navigation bar, and reads `MediaQuery.viewInsetsOf(context).bottom` as how far the keyboard reaches up the page (on Android the bar's padding reads 0 while the keyboard covers it, so the page grew under the bar and a dock on its bottom edge dropped by the bar's height; found on the Dev Launcher's drawer search). On Cupertino the setting now takes effect (the page always resized before).

## 3.47.9 — 2026-11-25

- A sentence with several links reads every link in its place. `DVWidgetSpan` is a `WidgetSpan` whose widget is read, found with Ctrl+F and server-rendered where it sits in the sentence, as a node of its own (a link keeps its address and its tap). With plain `WidgetSpan`s, one link merges into its sentence, but two links never share a semantics node and Flutter puts a placeholder that is a node after all of its paragraph's text: sigmadev.digital/about read "Questions, or a project in mind? . Our , and explain how we handle your data", with the four links after it. Use `DVWidgetSpan` for links inside a run of text.
- `.onLongPress()` on a box with no `.onTap()` runs. Only a box with a tap carried its long press, so one with just a long press (and a double tap or a tooltip) never ran it, and its tooltip took the press instead. The tooltip still shows on hover and focus.
- An input draws its value in the text style its modifier gives. `DVText(value).modifier(DVModifier().color(...).fontSize(16).fontFamily(...).input(...))` styled every other `DVText` and was ignored by the field, which used the Material theme's body style: a light panel under a dark app theme typed white on white, and the font and size an app chose for a search box never showed. What the modifier leaves unset still comes from the theme. Apps whose inputs set a colour, size, weight, spacing or font now show it.
- Storage adapters a test sets with `DVDeviceStorage.useAdapters` stay in force when the app starts. The generated start calls `DVDeviceStorage.declare`, which dropped them, so a widget test that pumped the whole app wrote to the real device directory (on Linux `~/.local/share/<app>`) and the next run started from what the last one left there. They now last until `DVDeviceStorage.reset()`.
- Launchers get what every standard Android launcher has. `DV.Platform.apps.shortcuts(package)` lists another app's own shortcuts ("New chat", "Scan") through LauncherApps and `openShortcut` starts one; `packageChanges` reports each install, uninstall and update as Android broadcasts it, so a drawer follows at once; `expandNotifications()` pulls the notification shade down; `lockScreen()` locks the screen through the opt-in Recents service; `pickWallpaper()` opens the wallpaper picker; `openSystemSettings(DVSystemSettingsPage.wifi)` opens a page of the phone's Settings, and each page carries the words a search finds it by. `dartvel.android.notificationBadges: true` adds a notification listener the person allows once; `notificationCounts` then gives how many notifications each app shows, for badges (ongoing ones, group summaries and channels with badges off are not counted, and only counts leave the service). The launcher MainActivity a 3.47.8 build wrote is brought up to date by the next build. New bindings `apps.pickWallpaper` and `apps.openSystemSettings`.
- `onSwipeDown` and `onSwipeUp` work over a box whose content scrolls. A scrolling list takes every vertical drag (on a phone a primary list scrolls even when everything fits), so a swipe down on a home screen built as one scrollable column never arrived. A pull past the list's top is now the swipe down, and past its end the swipe up: once per drag, and only when the drag started at that edge, so scrolling back to the top is still a scroll.
- Screen readers and the browser's find reach the whole of a long page on the web. A row a lazy list had not built had no semantics node and no text, so a screen reader reading line by line (a virtual cursor) stopped at the last row built and never read the footer of a layout that is one scrollable `DVBox.list`, and Ctrl+F after a navigation inside the app missed the same rows. With `dartvel.web.lazyBackfill: true` in pubspec.yaml, once the page is idle the rows still waiting are built a few at a time (a scrollable list grows its cache until it covers the list); the first frame is as lazy as before, and nothing changes off the web. **Off by default:** on long lists the idle building kept the main thread busy and the heap high (sigmadev.digital's 177-tool catalogue at 4x CPU: JS heap peak 50-58 MB instead of 15-21 MB, the first 15 s at 4-7 fps instead of about 45), so without the setting a screen reader's virtual cursor and Ctrl+F after an in-app navigation reach what they reached in 3.47.8. Tab and Shift+Tab reach every row either way.
- A `DVNavLink` sitting directly among a page's paragraphs is announced by its own words. Its semantics merged into the page body's node, so a screen reader read the whole page as the link's name and, on the web, its `<a>` covered the page (a drag that started on the page dragged the link). A link is now a semantics node of its own. A link inside a sentence (a `WidgetSpan` of a `Text.rich`) stays where it is in the sentence: it is read, and server-rendered, as part of it.
- A triple-click selects the paragraph, and a double-click the word, at the pace the system allows. Flutter gives up on a run of clicks after 300 ms between them, the browser counts with the system's double-click time (500 ms on Windows by default), so clicks 300-500 ms apart selected nothing and Ctrl+C copied nothing. On the web the page now follows the browser's count.

## 3.47.8 — 2026-11-24

- Keyboard and selection after the app takes over a web page: Tab now reaches controls a lazy list has not built yet (a footer under a long scrollable page, rows past `DVNearScreen` placeholders), Shift+Tab too; before, Tab went back to the top. And the browser sees Flutter's selection: after a drag, double- or triple-click, `window.getSelection()` and the browser's own Copy have the selected text (`DVSelectionMirror`, a clipped `aria-hidden` element that follows Flutter's selection).
- SSR-first closes its last visible gaps. New primitives that paint in Flutter and are read back by the build: `DVRadialGradient` (elliptical radial gradient sized to the box), `DVGradientPainter` / `DVDescribedPainter` (gradients over a box from a `CustomPaint`) and `DVGradientSpan` in a `DVGradientText` (gradient-filled text along its line pieces); the document draws them in CSS, the text as its own selectable text with `background-clip: text`. Text fields get their border and fill before the app starts (worked out from the `InputDecoration` and theme). Each width is also read at a taller screen, so sections sized to the screen fit any screen height (`dvh`). A closed menu's link no longer takes words painted elsewhere and becomes an invisible Tab stop; a control the layout never places shows itself when focused. Linear gradients keep their angle and stops on any box shape, radial ones their radius. On sigmadev.digital the home page's handover pixel difference fell from 8-12 % to 3-5 %, pricing from 3-6 % to 1-4 %.
- `.tooltip()` on a `DVText` nobody presses is shown: a text field (`.input(...)`) and a status word now draw the tooltip on hover and keyboard focus. It was dropped (the box half is built with the interaction cleared), so a field named with a tooltip showed nothing and apps wrapped it in a Flutter `Tooltip` by hand. A long press in a field still selects text.
- External links work on Android: `DVNavLink.external` and `DVLinkOpener.open` hand the address to the phone (ACTION_VIEW: the browser, the dialer for `tel:`, the mail app for `mailto:`). Off the web they did nothing at all. Only http, https, mailto, tel, sms, smsto, geo and market addresses are opened; `intent:`, `file:` and `content:` are refused. New binding `links.open`.
- SSR-first in the app's own look: with `dartvel.web.ssrFirst` on, each page's server-rendered document is laid out the way the app's first frame draws the page, so the handover changes nothing a visitor can see. The build's capture records what the app painted (`dvPaintSnapshot`, through the capture hook) at each width of `ssrFirst.widths` (default 360, 390, 768, 1024, 1366, 1920), light and dark; the document keeps its elements, text and order, and its text, links and fields are placed at those boxes in the app's own fonts and colours, over an `aria-hidden` layer that draws its surfaces, borders, shadows and images. Boxes move linearly between captured widths. Selection, find, Tab and screen readers work on it as before; print, scripting off and older browsers keep the reading column. On sigmadev.digital the pixel difference between the document and the first frame fell from 10-69 % to 3-12 %, and the median text offset from 34-262 px to 0-1 px. `ssrFirst: {widths: [...]}` sets the widths.

## 3.47.7 — 2026-11-20

- `DVNavLink` and `DVNavLink.external` take `target:`: `DVLinkTarget.auto` (as before: a route or a host of `dartvel.hosts` in this tab), `DVLinkTarget.sameTab` or `DVLinkTarget.newTab`, for a plain click, a tap, Enter and a screen reader alike (the web interceptor reads it from the links on screen). A middle or modified click still opens beside. A site that spans subdomains no longer needs its own link opener to keep them in one tab.

## 3.47.6 — 2026-11-20

- The consent banner's three buttons share its width in one row, labels centred, and stack full width on a screen too narrow for three; they sat at three natural widths with a gap on the right.
- `DVCaptureHold`: work that changes what a page shows can hold the build's prerender until it is done (`DVCaptureHold.begin()` / `release()`). `DVConsentBanner` holds it until the stored consent has been read and the frame with (or without) the banner is drawn, and lets go if analytics cannot start or the banner leaves the page.

- Every page keeps its content inside the safe area, including content sized from the screen: inside a page shell `MediaQuery.sizeOf` (and `context.screen.size`) is now the page's safe box, not the whole window, so a letter index or a full-height layout no longer runs under the navigation bar (the Dev Launcher's drawer put Z behind it). The loading bar sits below the status bar. On the web, `DV.run` reads the browser's `env(safe-area-inset-*)` into `MediaQuery` padding (Flutter's web engine reports none), so pages, sheets and dialogs keep clear of a notch and the home indicator. `@DVPage(safeArea: false)` still opts a page out for full-bleed content.
- The page opens where its server-rendered document was scrolled, and back and forward put a page back, even when the page arrives late (a deferred library, its data): the shell waits up to ten seconds, not sixty frames. The long-page button follows its page into a new scroll view, which on the web happened on every page, so dartvel.dev had lost it.
- Every page scrolls with no app code. The page shell is the page's scroll view when it is taller than the screen (wheel, trackpad, touch, keyboard, scrollbar, focus traversal; one scroll container for screen readers) and steps aside when the page scrolls itself or fills the screen (a ListView, a SingleChildScrollView, a scrollable DVBox list, an Expanded in a column, a Scaffold, a map), so there is never a scroll inside a scroll. Back and forward in a browser return a rebuilt page to where the reader left it; taking over from the server-rendered document keeps its scroll position. `DVPageScaffoldSpec.scroll` (from `@DVPage(scroll: false)`) turns it off for one page. Inside a page shell the back-to-top button is drawn by the shell, outside the scroll view, and moves whichever scroll view is the page's.
- `DartvelLayout.header` and `DartvelLayout.footer`: a layout with a fixed header and a scrolling page and footer, with no scroll code (`build` now defaults to the page itself). The page scrollbar is left out on Android, iOS, touch browsers and screens under 782 logical pixels wide, and kept on desktop.

## 3.47.5 — 2026-11-17

- `dartvel.billing` in pubspec.yaml now configures `DV.Billing` on the server. The generator carries the block into the generated server (every role), and `DV.Billing` builds the declared provider the first time something asks for it, reading its keys through DVSecrets then: a server whose keys are not set still starts, `DV.Billing.isSetUp` is false and checkout says which variable is missing. A block the reader refuses (DV-BILLING-001) fails the build. `DV.Billing` is now in dartvel_core, so backend functions reach it through `package:dartvel_core/dv.dart`, the same object a page reaches. New on it: `providerName`, `isSetUp`, `confirmsOnReturn`, `providerNamed(name)` (a provider built from the same block with its own default keys, for that provider's webhook route), `successUrl`/`cancelUrl`, `checkoutOrder`/`orderStatus` for one-time orders, and `handleWebhook(..., provider:)`. `DVBillingProviderName.confirmsOnReturn` (false for Bachs, which fulfils on its signed webhook only) and `DVBillingProviderName.of(provider)`. Two variables change the block without a rebuild: `DARTVEL_BILLING_PROVIDER` names another official provider (its keys are read from that provider's default variables), and `DARTVEL_BILLING_SITE_URL` moves the declared return addresses to another origin, for a staging copy or a test on a spare port. A provider built from the block sends through DV.Http, over HTTPS, to its own API hosts only.
- `DVModifier.pageSlot(name)`: marks text that changes by request (a date, today's menu) so the web-server binary writes each request's own text into the page instead of the build's. The name travels as the semantics identifier `dartvel:slot:<name>`.

## 3.47.4 — 2026-11-16

- `dvSetLaunchArguments` and `dvLaunchArguments`: the process arguments the generated entry keeps for `DV.run()`.
- Ctrl+C (Cmd+C) with nothing selected on a page leaves the clipboard alone. It wrote an empty string over whatever the reader had copied (seen on dartvel.dev). With text selected it copies as before.

## 3.47.3 — 2026-11-16

- Route prefetch never prefetches the page that is already open (a link to the open page fetched its HTML again seconds after it loaded).
- Page guards wait for the start-up session restore. A guarded page opened directly (a reload, a link from an email, the return from a payment page) reached its guard before `DV.Auth` had restored the session and sent a signed-in person to sign in; every generated guard chain now awaits `dvPageAuthSettled()` first.
- `DartvelPage.initServerState()`, `DVClassWidget<T>` (typed server state), `context.serverState` and `context.refreshServerState()`. `DvDataLoader` takes `dependsOn` and reruns only when it changes, not whenever a rebuild hands it a new closure.
- `DVWebMcp.register` and `DVWebMcpTool`: tools offered to the browser's agent through `document.modelContext.registerTool`, withdrawn by aborting their signal; a no-op where there is no WebMCP.
- `dvRunApplication(splash:)` draws the application's splash with a bar filled per boot step on a device app launch (not on the web, not for an embedded entry). `DVStudioSplash` takes `imageBytes`/`darkImageBytes`, and `DVStudioSplashView` an optional `progress` for a bar that fills.
- `dvRunApplication` takes an `entry`. An embedded entry (`DVEntry.embedded`) boots with that entry and skips the launch negotiation, for an app started inside a native host by `dartvel build --brownfield`.

## 3.47.2 — 2026-11-15

- The page shell reports each page shown to `DVPageViews` once its frame is drawn (not on Studio's canvas).

## 3.47.1 — 2026-11-14

- `DV.Platform.apps.homePresses` and `recentsPresses` hear the press as it happens: the launcher MainActivity tells the app over a channel instead of leaving a stamp to be read on the next resume and by a poll four times a second. `recentsPresses` also fires when the opt-in Recents service (`dartvel.android.recentsService: true`) put the app in front in place of the system's Recents.
- `DV.Platform.apps.homeAppSignals`: everything the system tells a home app, as `DVHomeAppSignal(name, at, detail)`: Home, Back, each close-system-dialogs broadcast with its reason, pause, stop, user-leave hint, focus gained and lost, and the windows and system-button presses the Recents service sees. Phones differ in what they send for the Recents button; a diagnostics screen built on this shows what one phone really does.
- `DV.Platform.apps.isRecentsServiceOn` and `openRecentsServiceSettings()`: whether the person turned the Recents service on, and the Accessibility settings where they do.

## 3.47.0 — 2026-11-14

- The version now follows Flutter's. From this release a Dartvel version is `<Flutter major>.<Flutter minor>.<Dartvel release>`: 3.47.0 is the first release numbered on Flutter 3.47, and the last number counts Dartvel's own releases on it. The release before this one was 0.13.51. Every published package, the CLI, the npm packages and the Homebrew formula carry the same version.
- Moving from 0.13.x: a caret does not cross the line (`^0.13.51` stops below 0.14.0), so `pub upgrade` alone keeps a project on 0.13.51. Install the 3.47.0 CLI (`npm install -g dartvel_dev@latest`, `dartvel update` or `brew upgrade dartvel_dev`) and run `dartvel upgrade --project` in the project.
- `DV.Auth.restore()`, `DV.Auth.restored`, `DV.Auth.restoring` and `DV.Auth.user` (a signal with `watch(context)`): the signed-in person after a reload, from one request, signed out quietly on 401. Guards wait for it. It runs by itself at start and does not depend on boot order: called from `@DVBoot`, before the session client exists, it no longer leaves the app signed out; a failure other than 401 is logged as a warning.
- On a host of `dartvel.hosts`, `DV.Navigation.navigate`, `push` and `context.navigateToPage` open a route another host owns at its public URL in the same tab, as `DVNavLink` already did. On a mounted host they routed it in the page's own router, which read it as a path under the mount and drew the not-found page. A redirect or guard that sends the router outside the mount leaves for that page too. Without `dartvel.hosts` nothing changes.

## 0.13.51 — 2026-11-13

- Android: `DV.Platform.apps.list` and `icon` run on a background isolate. Dart runs on the main thread, and a launcher listing every app on a slow 32-bit phone froze long enough for Android's "app isn't responding".
- `DV.Platform.apps.homePresses`: Home pressed while a home app (`dartvel.android.launcher: true`) is in front, or bringing it back, so a launcher can close its drawer. The generated launcher MainActivity stamps the Home intent; activities written by earlier versions are upgraded.
- `DV.Platform.apps.recentsPresses`: Recents pressed while a home app is in front and the phone showed nothing over it (HiOS hosts Recents in its own launcher), so the app can show its own recent apps. The launcher MainActivity stamps the system's "recentapps" broadcast while visible.
- `pageScroll` is now `pageScrollToTop` on `@DVFunctionalWidget`, DVClassWidget and DartvelLayout (a clearer name; 0.13.50 shipped the old one).

## 0.13.50 — 2026-11-13

- `pageScroll: true` on DVClassWidget and DartvelLayout: a round "To the bottom / Back to top" button on long pages, in the app theme, as an attribute rather than a widget to nest (dartvel.dev had it as its own component).
- Link preloads no longer leave a timer behind once the last link is gone (a widget test of any app with links failed on a pending timer).

## 0.13.49 — 2026-11-13

- Links that come on screen while the page is scrolling preload once it has stopped (250 ms), one at a time, each checked again first. A cold fast scroll down 178 tool cards started about 150 page modules mid-scroll, with an 833 ms freeze.
- A link's own text shows the pointing hand inside a selectable page; it showed the text cursor.

## 0.13.47 — 2026-11-13

- Lazy lists and grids: every row has its own layer, so scrolling no longer repaints every row built so far. Fast scrolling on tools.sigmadev.digital: frames over 100 ms went from 21 to 1 on desktop.

## 0.13.46 — 2026-11-12

- `DVSitemapPage`: a "Back to <site name>" link to the home page at the top, so the page is never a dead end.

## 0.13.45 — 2026-11-12

- `DVSitemapPage`: the site's own sitemap.xml as a readable page (label, site name heading, description, page count, links with dates), in the app theme.

## 0.13.44 — 2026-11-12

- `DV.lifecycle.app` reaches `ready` on a screen that never changes (the first-frame callback is registered before runApp).
- Studio: palette items drag onto a canvas even when the palette has no controller of its own; only a read-only editor refuses the drag.
- Web: `window.setFullscreen` goes through the Fullscreen API.

## 0.13.43 — 2026-11-12

- Long DVBox lists and grids inside a scrolling page (more than 24 items) build their rows as they come near the screen.
- Scrollable DVBox lists (`DVBox.scrollableList`, `.list(...).scrollable()`) build only the rows near the screen, with no ListView.builder in the app; whole while the build captures a page. Find in page reaches rows not yet built.

## 0.13.42 — 2026-11-12

- Version aligned with dartvel_core 0.13.42.

## 0.13.41 — 2026-11-11

- `DVModifier.fill()`: a child of `DVBox.list` or `DVBox.row` takes the room the others leave (the list under a header, the label beside an icon), and a row holding one never wraps. Studio pages: the `fill` flag. Dev Launcher's drawer header had a fixed height its contents overflowed.

## 0.13.40 — 2026-11-11

- `DVModifier.offset(dx, dy)` moves a box after layout: it keeps its size, its taps, tooltip and semantics move with it, and with `animate(...)` it slides. Studio pages say the same with `offsetX`/`offsetY`, exported as one `.offset()` call. A panel waiting off-screen was pushed there by a margin and squeezed to nothing (found in Dev Launcher's drawer).

## 0.13.39 — 2026-11-11

- A text field in `DVBox.row` takes the width the other children leave, and a row holding one never uses the wrapping layout. It had no width limit, and Flutter's TextField fails layout without one (found in Dev Launcher's command line).

## 0.13.38 — 2026-11-11

- `DV.Navigation.onBack` tells Android the app handles Back while a handler is registered; at the root Android otherwise never sent Back and a drawer could not be closed (found on Android 12).

## 0.13.37 — 2026-11-11

- `DVBox.grid` rows grow to fit their tallest cell; square cells clipped anything taller than wide (a launcher icon lost its label).
- `DV.Navigation.onBack(handler)`: Back closes what is on top (a drawer, a sheet) before it navigates, through a priority child of the router's back dispatcher.

## 0.13.36 — 2026-11-11

- Version aligned with dartvel_core 0.13.36.

## 0.13.35 — 2026-11-11

- `DV.Platform.apps.defaultFor(DVAppRole)`: the app the phone opens to call, text, browse, take a picture, email or show a place.
- `requestDefaultLauncher()` opens the Home app settings first and catches each screen's failure instead of looking it up, so the button never silently does nothing.

## 0.13.34 — 2026-11-10

- `DV.Platform.apps`: `icon(package)`, `isDefaultLauncher()` and `requestDefaultLauncher()` (Android's own role question, or the Home app settings).
- Gesture helpers on `DVModifier` for `DVBox` and `DVText`: `onLongPress`, `onDoubleTap`, `onSwipeLeft/Right/Up/Down` and `onGesture(DVGesture(...))`; swipes are screen-reader actions and a long press takes precedence over the tooltip.

## 0.13.33 — 2026-11-10

- Agent driver on the headless host: `DV.Test.driver(pump: tester.pump)` reads the semantics tree (refs, roles, labels, values, state, actions) and taps, types, scrolls and waits through it; sensitive fields are named, never valued; stale refs, disabled controls and waits that cannot settle fail with DV-DRIVER-002/003/004.

## 0.13.32 — 2026-11-10

- Version aligned with dartvel_core 0.13.32.

## 0.13.31 — 2026-11-10

- `DVBox.image` draws `DVImage.memory` through one `MemoryImage` per distinct image, so a rebuild reuses the decoded picture.

## 0.13.30 — 2026-11-10

- `DV.Platform.apps` (Android): `list()` answers every app with a launcher activity (package, name, icon as PNG bytes), sorted by name; `open`, `openSettings` and `uninstall` start the app, its system info page and the system uninstall confirmation. Through JNI and PackageManager. Elsewhere `isSupported` is false and the calls throw `UnsupportedError`, never an empty list that reads as a device with no apps.
- Version aligned with dartvel_core 0.13.30.

## 0.13.29 — 2026-11-09

- A tappable text with a tooltip is named by its own words, so a screen reader says what is on screen (WCAG 2.5.3); the tooltip still shows on hover, focus and long press. A "Start listening" button with the tooltip "Create your free account" was announced as the tooltip.
- The prebuilt sign-up page says an e-mail address and a password are required when either is empty, instead of sending a request the server can only refuse (which also threw uncaught exceptions on the way).
- Version aligned with dartvel_core 0.13.29.

## 0.13.28 — 2026-11-09

- The whole app is drawn at a size that suits the screen. Phones, tablets and desktops are unchanged; a television or a 4K signage panel at 1x lays the app out as 1280 x 720 and draws it larger, and a watch lays it out 320 wide. `DV.Platform.screen.screenClass`, `.uiScale` and `.scaling` (auto, off or fixed), and `dartvel: display:` in pubspec.
- Version aligned with dartvel_core 0.13.28.

## 0.13.27 — 2026-11-09

- A text field with a screen-reader label (`.input(...).semanticLabel(...)`) can be typed into again. The label hid the field from the semantics tree, and on the web the empty node left in its place caught the click, so the field never took focus.
- Version aligned with dartvel_core 0.13.27.

## 0.13.26 — 2026-11-07

- A hook, installed only when the browser is under automation, lets the build's semantics read move a running app between routes.
- Version aligned with dartvel_core 0.13.26.

## 0.13.25 — 2026-11-07

- Version aligned with dartvel_core 0.13.25.

## 0.13.24 — 2026-11-07

- Studio's splash shows the pulsing Loading line under its picture, like the web splash.
- Version aligned with dartvel_core 0.13.24.

## 0.13.23 — 2026-11-07

- Under multi-threaded skwasm the first-frame picture and splash no longer stay over the running app: frames keep coming until the engine reports the first one rasterized.
- The page head (title, description, canonical) updates on navigation in WebAssembly builds too.
- A scrollable `DVBox` list no longer repaints all of its content on every scroll frame.
- Version aligned with dartvel_core 0.13.23.

## 0.13.22 — 2026-11-07

- The first-frame handover waits for a real raster after layout, keeps desktop scrollbars through it, and a preloaded route renders on its first frame instead of a loading frame, so the captured first screen and Flutter's first frame match pixel for pixel.

## 0.13.21 — 2026-11-05

- Version aligned with dartvel_core 0.13.21.

## 0.13.20 — 2026-11-05

- Version aligned with dartvel_core 0.13.20.

## 0.13.19 — 2026-11-04

- Generated widget ids work on the web: the random part no longer asks `Random.nextInt(1 << 32)`, which threw in JavaScript.

## 0.13.18 — 2026-11-01

- A chained `.modifier()` on DVBox and DVText now adds to the modifier already set instead of replacing it, so a `maxWidth` given to the constructor survives a style chained after it.

## 0.13.17 — 2026-11-01

- Version aligned with dartvel_core 0.13.17.

## 0.13.16 — 2026-10-22

- Version aligned with dartvel_core 0.13.16.

## 0.13.15 — 2026-10-22

- Linux file and message dialogs belong to the window the person is using (transient for it, modal, centred on it), never to a window opened with `takesFocus: false`. With no owner the window manager placed them where it liked; with a projector filling another display that was behind the projector, and nothing seemed to happen. Found in Media-Bits on a two-display desk.

## 0.13.14 — 2026-10-22

- `DVModifier().dropTarget(onDrop:, types:, onHover:)` and `.draggable(DVDragPayload)` (`DVDropTarget`, `DVDraggable`): drops routed to the smallest widget under them, a Flutter drag between widgets where the platform has no drag out, and the browser's own drag out of a page. `DVDragDrop.startsDrags`; `startDrag` returns false and hands the payload over as pending where the platform starts drags itself.
- `DVDropEvent.urls`, `DVDropType.urls`, `DVIncomingFile` (`readBytes()`, path, content URI or browser `File`), `DVDragPayload`/`DVOutgoingFile`, `DVDragDrop.chooseInstead()` (the file picker delivered as a drop). `DVDropEvent.fromMap` reads a file map's `bytes`. `draggingOver` now follows `dispatchHover`/`dispatchLeave` and a drop.
- Breaking: `DVDroppedFile` is replaced by `DVIncomingFile` (`await file.readBytes()` for the old `bytes`; `mimeType` is nullable). `DVDragDrop.dispatchDragOver` is replaced by `dispatchHover(x, y)`/`dispatchLeave()` for bindings.
- A drop zone or draggable with no words and no `.tooltip()` is refused in a debug build, like an icon-only control; a tooltip on one is also its screen reader label.
- Android (`DVAndroidDragDrop`, JNI) and iOS (`DVIosDragDrop`, Objective-C runtime) adapters for the generated bridges; not yet run on a device.
- `dartvelDefaultTheme` names its bundled Manrope by asset path (`packages/dartvel_flutter/Manrope`) instead of passing `package:`. Flutter hands a theme's package on to every style merged into it, so a widget naming an installed font loaded with `DV.Platform.fonts` asked for `packages/dartvel_flutter/<font>` and was drawn in Manrope. Found in Media-Bits' font picker on Linux, where every font previewed the same.

## 0.13.13 — 2026-10-21

- `DV.Platform.associations.opened`, `initial()`, `pick()` and `canPick`: files the app is opened with or shared, delivered the same way on every target (`DVOpenedFile`): launch arguments and the single-instance hand-over on desktops, `launchQueue` on the web, the generated Android activity and iOS delegate block on mobile.
- `DV.Platform.fonts` (`DVSystemFonts`): `families()` (a `DVFontFamilies` list with a `reason` when empty), `faces(family:)` and `load(family)` through FontLoader, over the `fonts.faces` and `fonts.read` bindings: fontconfig on Linux, the registry on Windows, CoreText on macOS, `/system/fonts` on Android, Local Font Access on the web. Font files are read with a pure-Dart OpenType/TrueType/collection reader (`font_file.dart`).
- `DVWindowOptions.takesFocus`: false asks the platform (`window.setTakesFocus`) for a window that never takes keyboard focus; a target that cannot promise it reports `DV-WINDOW-016` on the window's `codes`.

## 0.13.12 — 2026-10-21

- `DVContextMenu`: a per-element menu opened by right-click, long-press, the menu key or Shift+F10, and by screen readers as custom actions. On the web it adds "More" for the browser's menu and leaves Shift+right-click to the browser; it steps aside for selected text so Copy and Select all still open; every item's tooltip is its label.
- Android media: `dartvel build` writes a Media3 (ExoPlayer) player, media session and CameraX camera bridge behind the existing `DVMediaController` and `DVCameraController` contracts, with device selection, permissions and one native event decoder shared with Apple targets. Built and unit-tested; not yet verified on a device. Apple players and cameras are not implemented yet.


## 0.13.11 — 2026-10-21

- Version aligned with dartvel_core 0.13.11.


## 0.13.10 — 2026-10-21

- Linux video is drawn: the GStreamer player sends frames through `appsink` to `DVVideoFrameView` (`DVVideoFrame`, RGBA), shows a paused video's frame, reports `DVMediaVideoSize`, uses the first audio output that opens and plays video silently with none.
- Linux camera and screen: `DVGStreamerCamera` (v4l2 webcams and capture cards; each X11 display as a screen; JPEG photos; H.264/AAC MP4 recording). Web: cameras by `deviceId`, the screen by `getDisplayMedia`. `DV.Platform.media.cameras()` lists them; `DVBox.camera(device:)`.
- Record or stream part of the screen: `DVWidgetRecorder` and `DVBox.recorded`; MP4 or RTMP through the target's `DVFrameEncoder` (Linux: GStreamer); `DV.Platform.media.recordingCapabilities`; `DVRecordingUnavailable`.
- `loop:` on `DVBox.video` and `DVBox.audio`; a box on an application's controller draws the shared player.
- `dvStartRoute` for `dartvel.startRoutes`. `DVCameraDevice` and `DVVideoQuality` are exported.


## 0.13.9 — 2026-10-20

- Version aligned with dartvel_core 0.13.9.


## 0.13.8 — 2026-10-20

- Version aligned with dartvel_core 0.13.8.


## 0.13.7 — 2026-10-18

- `DVModifier.maxWidth`/`maxHeight` hold inside a column that stretches its children: the bounded box sits at the start edge instead of being forced to the full width (a lead paragraph capped at 680 ran 1,270 pixels). Under loose constraints nothing changes; `.centered()` still centres.
- `@DVBoot` bodies are lowered outside `abstract final class DV`, into a top-level `_dvBootSteps` list, so an app name that matches one of DV's statics (`Session`) resolves to the app's own.


## 0.13.6 — 2026-10-17

- `DVIconButton` is removed: an icon-only control is `DVBox(Icon(...), DVModifier().tooltip(...).onTap(...))`, with `.minimumTapTarget(width: 48, height: 48)` for touch. It stretched to fill whatever held it (an eye icon filled a password field).
- `DVAuthAppearance.frameBuilder` draws an app's own sign-in screen around the framework form; `signInTitle`/`signUpTitle`; `dartvel.auth.forgotPassword` links the sign-in form to the app's reset page; narrow screens show the brand.
- `DVBox.row` honours an explicit `crossAlign: .stretch`; an unset row still centres.


## 0.13.5 — 2026-10-17

- `@DVBoot` runs in every entry its code can run in: the app, and the web server, worker and cron processes, through one runner in dartvel_core (`DVBootStep`, `dvRunBoot`). A hook in a file that imports Flutter stays in the app; naming `server` from one is refused (`DV-RUN-008`).

## 0.13.4 — 2026-10-17

- Generation copies enums only from `lib/models` files that declare a data model; another file there keeps its own enums, so importing it beside the barrel compiles again.
- The prebuilt auth pages show a `dartvel.pwa.icon` (or `dartvel.auth.heroImage`) from the `web/` folder on the web, instead of a silent 404 on `/assets/web/...`.

## 0.13.3 — 2026-10-17

- An `@DVAppRoot` may wrap the project's own `@DVFunctionalWidget` (the application entry imports the generated widgets).

## 0.13.2 — 2026-10-15

- `DVPageShell` keeps the scrollbar on screen under any app theme (`dvWithPageScrollbars`).

## 0.13.1 — 2026-10-15

- Routes by `dartvel.hosts` after hydration and prefetches a linked page on the host that serves it.

## 0.13.0 — 2026-10-15

- `dvRunApplication`: boot hooks, launch negotiation before `runApp`, boot-failure page.
- Web drag and drop with file bytes; `DV.Platform.media.readCapture`.

## 0.13.27 — 2026-11-09

- Android native media: generated Media3/CameraX bridges and JNI adapters against the current player/camera contracts, with device ids, event decoding and disposal tests. Hardware verification pending. Apple branch contributes event-schema tests only; no AVPlayer/AVFoundation implementation.

- `dartvel.hosts` on the web: `dvUseHosts` installs the table for `Uri.base.host`. On a mounted host `DVRouter` maps the browser's location into the mount (so `foo.apps.example.com/` is the `/apps/foo` page on first load and reload) and shows routes under the mount without it. `DVNavLink`'s href is `dvPublicLocation`: the path without the mount on its own host, or an absolute URL on the host that owns the route, followed in the same tab. Client-side SEO writes the server's canonical. Nothing changes without hosts, on the primary host's routing, or off the web.
- Drag and drop on the web: `DV.Platform.dragDrop.accept()` now works in a browser. Dropped files arrive in the new `DVDropEvent.files` (`DVDroppedFile`: name, MIME type and bytes), since a page is never given a path; dropped text arrives as `text`. `DV.Platform.dragDrop.draggingOver` reports a drag entering and leaving the window, so a page can show where to drop.
- `DV.Platform.media.readCapture(file)`: the bytes of a photo or recording from `DVBox.camera`, `DVCameraController.takePhoto` or `recordAudio`/`recordVideo`, on every target. In a browser a capture's path is a key into the page's capture store that no file API opens, so before this a web app could show a photo it could not read.

## 0.12.2 — 2026-10-14

- One password eye, `DVPasswordReveal`, on every hidden field: forms, the account pages and Studio's sign-in, setup and record editor (which had none). A toggle button named "Show password" with a pressed state (`aria-pressed` on the web); it no longer renames itself "Hide password".
- Fields take over what was typed into the server-rendered form, and whether the password was revealed, when Flutter starts.

## 0.12.1 — 2026-10-14

- Released alongside dartvel_cli 0.12.1 (model field defaults survive reads and migrations); no changes in this package.

## 0.12.0

- **Breaking (paid runtimes):** `DV.Platform.telegram`, `DVTelegramFrame`, `DVBrowserExtension`/`DV.Platform.browserExtension`, `DVTerminalSurface`/`DV.Platform.terminal` and the XR runtime (`DVXR`, `DV.Test.fakeXR`) moved to the private `dartvel_runtimes_pro` package and need a paid plan from the next release. New public extension points: `DVPlatformHost` (`DV.Platform.registerHost`, `hosts`, `activeHosts`), `DVWindowSpaceBackend` (`DVWindowManager.registerSpaceBackend`; `DVWindowOptions.volume`/`immersion`/`comfort` become `DVWindowOptions.space`, `DVWindowingCapability.spatial` and `DVWindow.spatial` are opaque), `DVAttachedSurface` (`DV.Platform.useRenderSurface(..., attached:)`, `DV.Platform.attachedSurface`) and `DVWindowSharedStore.reserveNamespace` (the `xr.` namespace is no longer reserved until a package claims it). Without a backend a volume or immersive window is a page saying `DV-WINDOW-014`/`015`. 0.11.5 and earlier remain MIT.

## 0.11.5

- Route config carries `cache`; page updates purge the rendered-page cache.

## 0.11.4 — 2026-10-08

- `DVSceneCamera.orbit` takes `yawDegrees` and `pitchDegrees`.
- A scene repaints when its renderer says a model has finished loading.

## 0.11.3 — 2026-10-08

- Auth pages and forms: Enter submits, a pending state while submitting, sign-up links, and a wide branded layout (`DVAuthFrame`, `DVAuthAppearance`) from 720px.
- `DV.Navigation.push` puts the pushed page's URL in the address bar.

- **Tray menus for menu-bar and tray applications.** `DVTrayMenuItem` gains
  `.separator()`, `.header(label)`, `checked`, `radio` and `children`
  (submenus), and `DV.Platform.tray.update(...)` changes the icon, tooltip or
  menu in place; `show(template: true)` draws a macOS template image and
  `show(onActivate: ...)` takes a click on the icon on Windows and Linux.
  The existing `DVTrayMenuItem(id:, label:, enabled:)` is unchanged.
- **Tray-resident applications.** `DV.Platform.window.hide()` and `.show()`,
  closing the main window hides it under `DVWindowManager.exitPolicy = .explicit`,
  and `DV.Platform.launchAtLogin` (XDG autostart, the per-user Run key,
  SMAppService).

## 0.11.2 — 2026-10-07

- Resolve the matching 0.11.2 Dartvel package family.

## 0.11.1 — 2026-10-05

- Resolve the matching 0.11.1 Dartvel package family.

## 0.11.0 — 2026-10-05

- Navigator 2.0 route integration and previews for concrete and guarded links.
- Keyboard navigation, submission, validation announcements and configurable password visibility for generated forms.
- Native device file-storage picking and access operations.

## 0.10.0 — 2026-10-02

- **Typing keys reach text fields on every Dartvel page.** Space, Enter, the
  arrow keys, Home and End were taken by the page's own shortcuts before a
  focused field saw them, so Enter never submitted a form (Studio's sign-in
  included) and a space could not be typed. A focused editable field now gets
  them first.
- **`DVSelectionColumn`** makes a sidebar one selection column, so a drag
  across a line beside a tall scrolling area selects that line instead of
  nothing. Studio's rail, Pages list and Components panel use it.
- **`DVBrowserMenu.nativeMenuOn`** reports when the browser's own context menu
  is switched on or off, and `DVPageShell` rebuilds its selection area whole
  when it changes. Before, a release build could crash on the next screen
  switch with two selection containers registered.
- A narrow table's sideways scrollbar has its own controller instead of
  failing an assertion.
- **`DV.Platform` members are all lowerCamel**, like the rest of `DV.*`:
  `window`, `tray`, `menus`, `shortcuts`, `printing`, `dialogs`, `dragDrop`,
  `fileStorage`, `camera`, `media`, `location`, `bluetooth`, `nfc`,
  `clipboard`, `share`, `sensors`, `biometrics`, `deepLinks`, `haptics`,
  `contacts`. The capitalised names (`Window`, `Camera`, `DeepLinking`, ...)
  still compile as `@Deprecated` aliases for one release. `Notifications`
  (the notifications service) and `notifications` (device-local
  notifications) are two different members and both stay.

- Link previews close on outside touch/scroll and Back, and respect `preview:
  .none` on a long press. `DVLinkPreview.widget(child)` supplies an interactive
  custom card constrained to the safe screen area.
- `DVShortcutScope` adds declarative page/app keyboard shortcuts with portable
  `mod`, text-field protection, conflict checks and a `?` shortcut sheet.
  `DVShortcut` definitions round-trip through JSON for future Studio editing.
  The existing `DVShortcuts` native service is unchanged.
- **A sensitive field is a write-only input on `Model.Form()` and in the
  Studio record form, like a password field.** It used to have no input at
  all. A field registered through `registerDVModelWriteOnlyFields<T>` gets an
  obscured input that always starts empty and is never filled from the model
  or a read. On an edit it says "Leave empty to keep the current value":
  something typed is saved, and nothing typed keeps the value the record
  holds. The input is emptied again after a save or reset. Studio's record
  table still has no column for it.
- `DVModifier.input` takes `helper:`, text shown under the field at all
  times.

- **`DVForm` keeps to the fields a model registers for forms.** With a list
  registered through `registerDVModelFormFields<T>`, a field outside it gets
  no input, is not prefilled, and keeps the value the model holds when the
  form is submitted -- which is how a `@DVModel.sensitiveField()` stays off
  `Model.Form()`. A model registered without a list shows what its serializer
  returns, as before.

- **The way out of the not-found and offline pages is a button.** "Go to the
  home page" and "Try again" were lines of plain text that did not look like
  anything a person could press. Each is now drawn as a filled button in the
  application's own theme (its `filledButtonTheme` over its primary colour),
  with hover, focus and press states, a visible outline on keyboard focus and
  a 48-pixel minimum height. It is still a link underneath: a crawler reads
  `<a href="/">`, a screen reader announces a link, and a middle click opens
  a tab.

- **`DVDocsApp`: the documentation site is a Flutter application.** It reads
  the `docs.json` `dartvel docs` writes and draws its pages, tables, lists,
  code and navigation in the framework's own widgets, routing a link from the
  page id it names rather than from an address written into the page. It
  replaces the hand-written HTML pages `dartvel docs` used to emit.

- **`DVNotFoundPage` and `DVOfflinePage`**: the two pages an application
  shows when a page cannot be shown, drawn in the app's own theme instead of
  being documents the build wrote by hand. Both carry a heading, which is what
  the accessibility gate demands of every captured route and what a reader of
  the captured text has to go on, and both answer in links a crawler follows
  and a switch reaches. `DVNotFoundPage` names the path that was asked for;
  `DVOfflinePage` says it is on the device and takes the person back to where
  they were once the network is back, refusing a `from` that could lead off
  the site or back to itself.
- `DVStudioPageRoute`'s fallback for a route with nothing to serve is now
  `DVNotFoundPage`, so the page a router draws on a miss and the page the
  `/404` route serves are the same page rather than two that drifted.
- `DVPageMfa.safeReturn` is [dvSafeInternalPath], the rule the offline page's
  `from` uses too, so one open-redirect fix covers both.

- **`DVStudioFirstRunScreen`: the first-run setup as a page of the Studio
  app**, shown by `DVStudioApp` at `<mount>/setup`. It asks for the address
  and the printed password rather than printing either -- the page is open to
  the internet by definition -- drives the application's own
  `api/auth/sign-in`, `api/auth/account/password` and
  `api/auth/factors/totp` endpoints at the mount, and opens Studio once the
  second factor is on. An authenticator that will not start leaves the owner
  in a step that asks for the password they just set, since the printed one
  no longer opens anything; an account that already has a second factor is
  sent to the sign-in rather than walked into a setup it cannot finish.
- **Studio is routes of the application.** `dvStudioRoutes(mount:)` is what
  the generated router mounts: `<mount>`, guarded by the Studio grant with an
  async route redirect asked on every visit, and `<mount>/login`, Studio's
  sign-in. Studio's screens and its sign-in are deferred libraries, so
  neither is in `main.dart.js`, and a caller with no grant never has a
  Studio section built or its code loaded.
- `DVStudioFrame` is the theme Studio's screens and its sign-in share;
  `dvStudioBrowserTransport(base:)` sends Studio's requests under the mount;
  the client reads the project graph from `api/graph`.

## 0.9.3

- **Security:** the Studio app checks the session before building any
  section, whatever the path, and shows a short message instead of a server's
  raw response when a request fails.
- **Studio lists every compiled page:** Pages lists compiled routes from the
  application's route manifest alongside stored pages, marked Code, Studio or
  Override. A compiled page opens read-only as its content or captured
  structure, with **Edit this page** creating an override and **Restore
  compiled page** removing it.
- **Studio Data model designer:** Data models are created and edited in
  Studio's Data section with field types, rules, relations, indexes and
  access policies, with record browsing and editing in the same interface.

## 0.9.2

- **`DVHostedPage`, `dvOnGenerateRoute`, `dvPageFor`**: Dartvel's routes in
  a host on Navigator 1.0, Navigator 2.0 or auto_route, in a router of their
  own with their guards, back through Dartvel's stack first, and the web
  address bar following the page.

- **A loading bar across the top instead of a spinner in the middle.**
  `DvDefaultLoading`, which a deferred page arriving and a page's data
  loading both show, is now the same thin bar the web page shows before its
  first frame, on every platform. `DV.progress.track(future)` and
  `DV.progress.start()` show it for an application's own work;
  `DV.progress.color` and `DV.progress.enabled` theme and turn it off.
  Themed from the colour scheme, still under reduced motion.

## 0.9.1

- Studio's sign-in is a Flutter page of the Studio app, `DVStudioSignInScreen`,
  shown by `DVStudioApp` at `<mount>/login`.
- Signing in with `from=` a path the router does not serve loads it from the
  server instead of drawing the application's not-found page.

## 0.9.0

- **`DVBox.threePane`: three panes, one per panel of a tri-fold.** Each pane
  fills a panel between two folds or hinges, left to right, right to left
  in an RTL language, or top to bottom when the folds run across. Across
  one fold the first pane has a side and the others share the other, or
  with `oneFold: DVThreePaneFold.lastAlone` the first two share; with no
  fold, three columns on a desktop, two on a tablet, stacked on a phone.
  Screen readers read the panes first to last.

## 0.8.0

- **Studio: a formula bar and a command palette.** The formula bar runs
  across the page editor: pick a field of the selected element, type a
  formula of its kind (text, arithmetic, a colour, an option, TRUE/FALSE,
  `Navigate(...)`), with highlighting, completions and inline errors; Enter
  applies it as one undoable edit and Esc puts back what was there. Ctrl+K
  (Cmd+K) opens a palette of every section, page, element and action;
  Ctrl+D duplicates the selected element; Ctrl+/ lists the shortcuts.

- **Password managers save and fill the prebuilt sign-in and sign-up
  pages.** The email and password fields are one `AutofillGroup`, hinted as
  a username and a password (a new password on sign-up), Enter in the
  password field submits, and the platform is asked to save only after the
  server accepts the password. Leaving the page cancels, so a refused
  password is never offered for saving.

- **A link to a heading opens the page at that heading.** An address ending
  in `#heading-id` scrolls a `DVPageShell` page to that heading on its first
  frame and whenever the address changes, on the web and in native apps.
  Every heading gets an id from its words with `dvHeadingSlug` (a repeated
  heading is numbered from 2), and on the web the document copy of the page
  carries the same ids. A page that loads its content later is looked at
  again for a few frames. Text fragments (`#:~:text=`) and hash-strategy
  routes are left alone. Nothing to add to a page.

## 0.7.1

- **Fixed: Esc on a page is left to the browser when the page has nothing
  open.** The selection area every `DVPageShell` page carries reported every
  Esc handled, so on the web the engine called `preventDefault` on it and the
  browser never saw it: with the find bar open and the page focused, Esc did
  not close the find bar. The page now answers Esc beneath the selection
  area. It closes the selection menu when one is showing, passes the
  `DismissIntent` on to whatever answers it above the page (a dismissible
  route, the application's own action), and otherwise leaves the key
  unhandled. Dialogs, menus and text fields keep their own Esc, and a text
  field that is composing keeps it for the input method.

- **Fixed: a dialog opened over a page keeps focus.** Keyboard scrolling took
  focus back whenever it rested on any focus scope, a dialog's that had just
  opened included, so the dialog's keys, Esc among them, went to the page
  beneath. It now takes focus only from the scopes the page itself sits in,
  and from the selection area after a click into the text, which leaves
  Page Down and Esc working after the click.

## 0.7.0

- **Breaking: `DV.Platform.tray.show(icon:)` takes a generated asset.** The
  icon is a `DVAssetRef`, the `DVAsset` value `dartvel routes` generates,
  instead of a path string, so a renamed or unlisted icon is a compile error
  rather than an empty tray slot. An asset that is not an image is refused
  with an `ArgumentError` naming it. Rewrite `icon: 'assets/tray.png'` as
  `icon: DVAsset.tray`.

- **Fixed: a shared-store value spilled to file storage that fails to open
  reads as unreadable** (`null`), like any other unreadable value, instead
  of throwing.

- **The browser's own find reaches a page on the web.** Ctrl+F, and "Find
  in page" on a phone, find text on a `DVPageShell` page and scroll the
  Flutter page to it. The shell keeps the page-text block in the document
  up to date with what the page on top has drawn. On the route the build
  wrote the block for, it is kept and topped up; after a navigation it is
  rewritten. Each paragraph is a `hidden="until-found"` section, and the
  block is `aria-hidden` once the app runs. When the browser fires
  `beforematch` on a section, the page scrolls to the paragraph it mirrors
  with `Scrollable.ensureVisible`, highlights it for a moment, and hides the
  section again on the next task. A section the browser revealed before the
  app loaded, from a `#:~:text=` link, is scrolled to once the page settles.
  Nothing for an application to add. `DVPageScaffoldSpec(findable: false)`
  opts a page out.
- **Printing after a navigation prints the page on screen.** The block now
  follows the reader instead of being removed after the first navigation,
  so print no longer falls back to the canvas.

- **`DV.Cache` is dartvel_core's `DVCache`**, so a page and a backend function
  share one cache and one API: `get`, `set`, `has` and `delete`, with
  read-through (`compute:`, `staleFor:`) and `tags:` as options, and bulk
  deletes as `delete(DVCacheTag('products'))` and `delete(DVCache.all)`. Breaking: `remember`, `tag`,
  `revalidateTag`, `clear`, `lock`, `configure`, `adapter` and the `global*`
  helpers are gone from `DV.Cache`; see dartvel_core's changelog for the
  rewrite of each. `DVCacheLock` is gone too.
- **The cache adapters are exported**: `DVCacheAdapter`,
  `DVMemoryCacheAdapter`, `DVDatabaseCacheAdapter`, `DVRedisCacheAdapter`,
  `DVMemcachedCacheAdapter`, `DVDistributedCacheAdapter` and `DVCacheView`.
  `dartvel.cache` sets the store `DV.Cache` uses, and
  `DV.Cache.withAdapter(adapter)` switches store in code. `DVCacheTags`, the
  Redis client and `DVCacheConfig` stay out.

- **Signing out empties the device's offline data.** `DV.Auth.signOut()` sends
  whatever queued offline writes can reach the server, then empties every
  offline data model's copy and queue, so the next person to sign in on the
  device sees none of it.

- **Breaking: the SDK floor is Dart 3.13.0 and Flutter 3.47.0.** Dart 3.13
  is the first release with primary constructors
  (`class Point(final int x, final int y);`), which the `dartvel create`
  scaffold, the samples and generated data models are written with; on Dart
  3.12 they are a compile error. Flutter 3.47.0 is the first stable release
  that ships Dart 3.13.0. Raise `environment: sdk:` to `">=3.13.0 <4.0.0"`
  and upgrade Flutter before taking this release.

## 0.6.2

- Documentation only: install the CLI with `dart pub global activate
  dartvel_cli` first, then Homebrew, the release binaries, dev_dependencies
  and npm.

## 0.6.1

- Declares the platforms it supports in pubspec.yaml, so pub.dev lists
  them instead of inferring them from platform-specific imports. No code
  changes.

## 0.6.0

- **Studio image export shares the box modifier chain.** An exported image is
  emitted as `.backgroundImage(...)` inside the single `DVModifier` chain rather
  than on `DVBox.image`, so subsequent sizing and box styling modifiers do not
  replace the image.

- **Studio follows dark mode.** `DVStudioApp` reads the system's setting,
  `prefers-color-scheme` in a browser, and redraws when it changes. Each
  `DVStudioStyle` colour is a `DVStudioColor` with a light and a dark value,
  still `const`, so sections written against the palette change with it and
  keep compiling. The artboard stays the page's white.

- **A web app served by its own server shows the pages Studio published
  there.** `DVPageStore` reads its documents from the server's
  `/_dartvel/pages` when `DVAuth.servedByOwnServer`, rather than from
  `DV.Database` in the browser where nothing is published, so a published
  page takes over its route on the next load without a rebuild and a
  reverted one gives the route back to the compiled page.
  `DVPageStore.source` sets where documents come from, and
  `DVPageStore.reload()` reads them again.

- **Studio's record form edits more than text.** An enum is chosen from its
  values, a reference from the related model's records, a list or map is
  edited as JSON and not sent while it does not parse, and a nullable field
  has Empty. A mounted module's models are listed with the module's name.

- **Studio has Queues and Cache sections.** Queues lists every queue the
  build declares with its waiting jobs and dead letters, each with the error
  it died of and Retry and Discard. Cache lists each tag with the keys it
  covers and revalidates one, saying how many keys went.

- **Studio's Access section grants and revokes.** An account is granted by
  its sign-in address or id, a refusal says why, each grant shows the
  account's address, the caller's own row is highlighted, and revoking your
  own grant or the last one asks before it goes (`DVStudioClient.grant`,
  `DVStudioClient.revoke`).

- **The sign-in page leaves once signed in.** Opened without a `from`, the
  generated `/login` stayed on its form after the server accepted the
  sign-in, as if nothing had happened; it now goes to `/`. A `from` is still
  followed when it is a path in the application.

- **Studio's button element is a button, and a page card shows the page.**
  A Button from the palette is filled, padded and rounded through ordinary
  properties the inspector shows, a stored button with no styling is drawn
  the same way, and its semantics survive a style (a second modifier used to
  replace them, on the page and in exported source). The overview's page
  thumbnails draw the page at a legible scale on a sheet that fills the card.

- **Studio's model tables read properly.** A heading stays on one line and a
  narrow table scrolls sideways; a `DateTime`, or an `int` named for a moment
  holding epoch milliseconds, is shown as a date; and the builder's page list
  includes and selects the page being edited before its first publish.

- **A web-server build signs in through its own server, even over the
  development auth provider.** `DVAuth.servedByOwnServer`, set by
  `DARTVEL_WEB_SERVER`, makes a configured `DVLocalAuthProvider` yield to the
  generated session provider, so `/login` and every `DV.Auth` call reach the
  accounts the server keeps. A provider the application wrote is still used.

- **A link with a `semanticLabel` can be activated from a screen reader.** The
  label excludes the child's semantics, and the tap action went with them, so
  a labelled link was announced as a link with nothing to activate.

- **A deep link over a page with a scroll view no longer asserts.** The page
  underneath is built covered and never laid out, and its scroll view made a
  selection scope of its own under the inert registrar, then sorted its text
  by screen position through an overscroll transform with no size. A page
  that has never been on top now has no selection registrar until it is.

- **A global can be registered again after the scope that read it is
  disposed.** Starting an application twice in one process, as every
  integration test of the real entrypoint does, made `DV.global` write to
  the first run's disposed `ProviderContainer` and throw. A global also no
  longer keeps the first value it was registered with in a scope created
  later.

- **The dev client pairs over TLS, and on iOS, macOS and Linux.** The bundle
  loader trusts only a server presenting the pairing key, and the session
  hands the VM service to the native tunnel over FFI on iOS, macOS and
  Linux as it does over JNI on Android. A `dartvel-dev://pair` link is never
  treated as a route.

- **A page with a grid can be covered by another route.** Selection beneath a
  covering route was switched off by removing the selection registrar, which
  rebuilt every child of a lazy grid or list into a different widget outside
  its layout, and the sliver asserted as soon as a link was followed. A
  covered page now selects into a registrar that keeps nothing.

- **`DV.Updates` works on a Shorebird build.** `updates.check`,
  `updates.apply` and `updates.rollback` are bound to the Shorebird updater's
  C API over FFI (`DynamicLibrary.process()`, on Android and iOS alike), each
  call on its own isolate because the updater blocks on the network. `check`
  reports a downloadable patch, or one downloaded and waiting for a restart;
  `apply` installs it for the next launch and throws with the updater's
  message on a failed download or a patch that does not verify; `rollback`
  runs the check that applies a rollback published for the release and says
  so when none was. On an engine without the updater nothing is registered
  and `DVShorebirdUpdates.lastFailure` says why. Until now nothing registered
  these names, so `DV.Updates.check()` threw in every application.

- **`DVDevClientSession`** (in `package:dartvel_flutter/dev_client.dart`)
  hands a development build's Dart VM service URI to the tunnel `dartvel
  build android --profile development` writes. It never throws, and reports
  why when there is nothing to pair.

- **A form's edited model saves at the version its record was read.**
  `DVForm` rebuilt the model it returns from JSON, which carried no read
  version, so a save of it replaced the row whatever had changed since. It
  now calls `carryDVModelRead`, which the generated client registers.

- **`DVModelAdmin` asks the model's policy before it offers an action, and
  again before it writes.** New is drawn only when `T.create` allows it,
  Delete only when `T.delete` allows it on the open record, and Save only when
  `T.update` (or `T.create` for a new record) does; a record that may not be
  saved is shown as a read-only form saying so. Each action is asked again at
  the moment it writes, so a button drawn before a role was removed deletes
  or saves nothing. An update is asked about the stored record rather than the
  edit. `DVModelAdmin(as:)` names who the policy is asked about -- the
  application's own user -- and without it `DV.Auth.currentUser` is asked. A
  caller the policy cannot take is refused rather than cast, and a model no
  policy answers offers no action, as every unanswered policy is refused.

- **Each account page names itself with a level 1 heading, and sign-in goes
  back where the gate was sending the person.** `ProfilePage`,
  `SecurityPage`, `SessionsPage` ("Devices"), `SignUpPage`, `DeletePage` and
  `SignInWithEmailAndPasswordPage` each carry one, so a screen reader can
  name the page and `dartvel build web`'s audit accepts it.
  `SignInWithEmailAndPasswordPage(from:)` goes to `from` once signed in, when
  it is a path in this application, and home otherwise. `DVAccountPage.signIn`
  is the sign-in page's entry.

- **A deletion that waits, on the device.** `DV.Auth.deleteAccount` (and
  `DVSessionClient.deleteAccount`) answers when a scheduled deletion erases
  the account, or null for one erased at once. `DeletePage` says when, and
  that signing in before then keeps the account, instead of saying it has
  been deleted. `DVSessionClient.deletionCancelled` says whether the last
  sign-in cancelled a deletion, and the sign-in page says so;
  `DVAccountDeleted` is a sign-in refused because the window had closed, and
  the page shows it as that.

- **Changing the password from `DV.Auth.SecurityPage`.** `DV.Auth.changePassword`
  (and `DVSessionClient.changePassword`) sends the current and new password,
  with a code or recovery code when given, adopts the rotated session and
  answers how many other devices were signed out. The page asks for both
  passwords, and a code when the account has an authenticator; says that
  changing the password signs out every other device; clears every field
  once the change is made and keeps what was typed after a refusal; and
  names a wrong current password, a breached or weak new one, and a missing
  code.

- **`DVAccountPages.requireSession`, and navigation entries for the account
  pages.** The redirect the generated router puts in front of an account page:
  nobody signed in goes to `dvSignInRoute` with where they were going as
  `from`, and a browser that has not yet asked which session its cookie is
  asks before refusing. `DVAccountPage` names each page with its label and
  whether it needs a session; `DVAccountPageEntry` is a page and its route
  target; `DVAccountPages.visible(entries, signedIn:)` is what a menu offers,
  so a signed-out person is offered sign-up and not a page that only sends
  them to sign in.

- **`DV.Session.watch(context)`, and a device on every session.** A widget
  reading the session in its build with `watch` rebuilds on sign-in, a
  completed second factor, sign-out and revocation, with one subscription per
  element that goes when the element does. `dvSessionDeviceLabel()` is what a
  session from this install is recorded as -- the platform and the kind of
  client, `Android app` or `Web browser` -- and never a host name, a user name
  or a hardware identifier, which would follow the person across sign-outs.

- **The prebuilt account pages.** `DV.Auth.SecurityPage()` shows whether an
  authenticator is on, enrolls one from a QR code drawn in Dart with the key
  beside it, shows new recovery codes once with a copy button and keeps none
  after they are dismissed, and removes the authenticator only with a code.
  `SessionsPage()` lists every device with its last use and signs out one or
  all the others. `SignUpPage()` creates an account, and an address that has
  one reads exactly like any other failure. `ProfilePage()` shows the address
  and changes it only once the code sent to the new one is entered.
  `DeletePage()` sends nothing until `DELETE` is typed and the password -- and
  the code, when there is a second factor -- is given. Each is built from
  `DVBox` and `DVText`. `DV.Auth.account()`, `requestEmailChange`,
  `confirmEmailChange` and `deleteAccount(confirmed:)` are what they call.

- **The second-factor challenge, for pages and calls.** `DVPageMfa` is what
  the generated router asks for a page declaring `mfa:`: nobody signed in goes
  to `dvSignInRoute`, a session without a recent enough factor goes to
  `dvSecondFactorRoute` with where it was going, and a browser that has not
  yet asked the server which session it is on asks before refusing.
  `DV.Auth.SecondFactorPage({from})` takes a code or a recovery code, keeps
  the rotated session, and goes to `from` only when it is a path in this
  application -- `//host`, `https://host` and backslash forms go to `/`, so the
  challenge is not an open redirect. `DVAuth.installStepUp()` makes a refused
  backend call present the page over the current screen and resume.
- **QR codes in Dart.** `DVQrCode.encode` builds a byte-mode, level-M symbol
  in the smallest version that holds the text, and `DVQrImage` draws it dark
  on white with a quiet zone. The tests read every symbol back with a reader
  written from the standard's tables that shares no code with the encoder.

- **`DV.Auth` enrolls and removes a second factor.** `DV.Auth.secondFactors()`
  says whether an authenticator is active and how many recovery codes are
  left; `enrollTotp()` answers the secret and `otpauth://` URI to show;
  `confirmTotp(code)` activates it; `regenerateRecoveryCodes()` answers a new
  set once; `removeSecondFactor(code:|recoveryCode:)` removes the
  authenticator. The server rotates the session on each change and the device
  keeps only the rotated token -- a recovery code or a secret never reaches
  the token store. A refusal asking for a fresher factor throws
  `DVMfaRequired` and keeps the session, rather than reading as a revoked one.

- **`DV.Session`, and `DV.Auth.sessions`, `revoke` and `revokeOthers`.**
  `DV.Session` is this device's session as a read-only signal
  (`DVSessionSignal`, a `DVLifecycleSignal<DVSession?>`): `current`, `id` and
  `claims`, with `changes` and `listen`, and no setter -- only the server's
  answers change it. `DV.Auth.sessions()` lists the signed-in person's
  sessions newest first with this one marked current, `DV.Auth.revoke(id)`
  revokes one and signs this device out when it is this device's, and
  `DV.Auth.revokeOthers()` revokes the rest and answers how many, each through
  the generated endpoints, which answer for the signed-in person's own
  sessions only. A revoke the server refused throws and changes nothing.

- **`DV.Auth` signs in through the application's own backend.**
  `DVSessionClient` calls the generated `/auth/sign-in`, `/auth/sign-up`,
  `/auth/second-factor` and `/auth/sign-out`, and `DVSessionAuthProvider` is
  `DV.Auth`'s provider over it; the generated runtime installs both with
  `DVAuth.installDefaultProvider`, and `DV.Auth.configure` still replaces it.
  A native client asks for the `dvs_` token, hands it to
  `DartvelClient.setAuthToken` and keeps it in a `DVSealedSessionTokenStore`:
  AES-256-GCM under the application key `dartvel key` manages, in the
  platform keyring, before a byte reaches the file. With no key custody the
  token lasts for the process and is never written down; an unreadable file is
  discarded rather than sent. A browser asks for nothing and stores nothing,
  because the server's `HttpOnly` cookie is the session. Sign-out forgets the
  session only once the server has revoked it -- one it did not confirm throws
  `DVSessionRequestFailed` and leaves the device signed in. A sign-in to an
  account with a second factor throws `DVMfaRequired` and holds the pending
  session in memory only; `DV.Auth.completeSecondFactor(code: ...)` presents
  it, and only the rotated token is stored and handed out. At launch a stored
  session is checked with the server and forgotten when refused
  (`DV-SESSION-002`). Refusals are rebuilt from their code with the client's
  own wording. `DV.Auth.SignInWithEmailAndPasswordPage` shows a refusal and
  asks for the second factor when the account has one.

- **`DV.Auth.apiKeys` and `DV.Auth.oauthClients`.** The platform API's
  management surface, `DVPlatformApiAuth` over `DV.Auth.authorization`, so a
  policy registered through `DV.Auth.registerPolicy` for `DVApiKeyResource`
  or `DVOAuthClientResource` decides who may issue, list, rotate and revoke
  the current organization's keys and register, list and revoke its OAuth
  clients.

- **`DV.Auth.OAuthConsentPage`.** The screen a person answers a partner's
  OAuth request on, built from `DVBox` and `DVText`. It asks the backend to
  describe the request, shows the client and each scope in the wording its
  declaration gave it, and approves or denies nothing until a button is
  pressed. The answer is a form POST with the person's own headers and a
  CSRF token, and the redirect the backend answers is opened through
  `DVLinkOpener`. A request the backend will not describe offers nothing to
  approve, and a refused answer is shown and followed nowhere; neither shows
  the server's error text.

- **`DV.Crashes.installApplication` never takes the application down.** The
  generated runtime calls it from the router's constructor, before the first
  frame, so an exception there was an application that never drew. A
  failure while installing is now taken back -- no hook is left chained to a
  reporter that never started -- printed, and answered with null, and the
  application starts. `install` takes back a partial installation the same
  way and still throws to a caller who called it directly. Declaring the
  Dartvel sink with no API is still refused with an `ArgumentError`: that is
  the caller's wiring, the same on every run, not something to hide.

- **`sink: dartvel` sends reports to the application's own backend.**
  `installApplication` takes the runtime's API resolver (`api`) and, when
  `dartvel.crashes.sink` is `dartvel`, sends what the previous run left to
  the crash endpoint under the API base path. Declaring the Dartvel sink
  with no API to reach is refused at installation rather than sending
  nowhere.

- **A consent banner, a consent settings screen, and App Tracking
  Transparency.** `DVConsentBanner` asks over the page until somebody answers
  under the current policy version: drawn only once the stored consent has
  been read, again when the version changes. Accept all and Reject all record
  an answer for every category they ask about; Not now closes it for the
  session and records nothing; Choose opens `DVConsentSettingsPage`, which
  shows each category where it stands, a required one fixed on, and records
  only on Save. A choice the database refused is shown as not saved and
  grants nothing. Both are built from `DVBox` and `DVText` and reached as
  `DV.Analytics.ConsentBanner(child:)` and `DV.Analytics.ConsentSettingsPage()`.
  On iOS a `tracking: true` category is granted only when App Tracking
  Transparency allows it: `dvRecordConsentChoice` asks
  `DVAppTrackingTransparency.request()` and records the answer under that
  prompt, a system no as a no, and grants nothing when no prompt could be
  shown. `tracking.requestAuthorization` is a `dart:ffi` binding that builds
  the completion block over `NativeCallable` and answers -1 without the
  framework, `ATTrackingManager` or `NSUserTrackingUsageDescription`.

- **`DV.Crashes.installApplication` applies `dartvel.crashes`.** A build mode
  the configuration disables says `DV-CRASH-009` and installs nothing -- no
  hook, no store, no install id written. Otherwise the sample rate, the
  breadcrumb size and the per-release limit reach the reporter, and the
  identity category comes from the configuration.

- **`DV.Crashes.identify` ties reports to an account only under consent.**
  `installApplication` takes the consent category the application declares
  (`identityConsent`), and every report carries the flags in force when it
  was written. `identify(userId, consent:)` binds the id to that category, so
  a report carries it only while the category is granted; with no category
  declared it is refused rather than quietly ignored, and before
  installation the identity is held and applied at install.

- **`DV.Crashes` installs the crash reporter where Flutter reports errors.**
  The runtime in dartvel_core recorded and sent, and nothing called it.
  `DV.Crashes.install` chains `FlutterError.onError` and
  `PlatformDispatcher.instance.onError` -- the application's own handler
  still runs, after the report is on disk, and uninstalling restores it
  unless the application has replaced ours since -- adds the isolate's error
  listener, or on the web the window's `error` and `unhandledrejection`
  listeners, and sends what the previous run left. One error reaching two
  hooks is recorded once; the same hook seeing it again is a second
  occurrence. The handler never throws and never re-enters itself: a failure
  inside it is kept on `lastHandlerFailure` and the chain still runs. A
  second install is refused, since chaining twice records twice.
  `installApplication` is what the generated runtime calls: records in the
  per-user data directory (`DARTVEL_CRASH_DIR` wins; Application Support on
  Apple platforms, `LOCALAPPDATA` on Windows, beside the device state in
  the files directory on Android) or `localStorage`, and an install id
  generated once and kept beside them. It does nothing under `flutter test`,
  where the test framework owns the hooks. `DV.Crashes.record` records a
  caught error as non-fatal.

- **`DV.Analytics` and `DV.Privacy`.** The configured analytics runtime and
  privacy walk, which the generated runtime starts from `dartvel.analytics`
  and `DARTVEL_PRIVACY_KEY`. Each throws, naming what to declare, in an
  application that has not configured it.

- **`DVLocalAuthProvider` no longer says whether an account exists.**
  `signInWithEmailAndPassword` threw `unknownAccount` ("No account exists for
  that e-mail address. Call signUp first.") for a missing account and
  `invalidPassword` for a wrong password, so `DV.Auth` handed every caller a
  way to test which addresses were registered. Both are now
  `AuthException.invalidCredentials`, after one verification either way: a
  miss is checked against a dummy hash the provider makes once at
  construction, where it used to hash and then verify, which was twice the
  work of a wrong password. `signUp` judged whether an address was taken
  before whether the password was long enough, so a short password answered
  "taken" for a registered address and "too short" for a free one; it now
  checks the password, hashes it, and only then looks the address up.

- **A GStreamer element that is not installed fails at once, by name.** The
  Linux media backend built pipelines with `gst_parse_launch` and no error
  out-parameter, which drops an element it cannot find and returns what is
  left. On a machine with libgstreamer and no plugins that was a lone
  filesink with no bus, polled for thirty seconds under a flood of
  GStreamer-CRITICAL messages. Pipelines are now built with fatal errors and
  a parse context: `DVGStreamer.runToEos` throws `DVGStreamerPipelineError`
  with the missing elements, a player or recorder emits its failed event
  naming them before any polling starts, a capture source that is not
  installed is reported as no microphone, and a format is reported only when
  every element of its chain is installed. `DVGStreamer.missingElements` and
  `DVGStreamerPlayer.missingElements` read the same answer from the registry.

- **A rule's reading and threshold use the runtime's wording.** The alert
  detail formats both through `DVSignalRef.format`, the same call that writes
  the alert's incident entry, so the rule on screen and the line on the
  timeline show one number one way. A crash-rate or fleet-health rule now
  reads as a percentage.

- **A service level with no traffic shows its budget as not measured.** The
  Operations overview showed "100% left" and a full green bar for a level
  whose window saw no requests. It now reads "Not measured", with an empty,
  neutral bar and no percentage, and its note says it was sampled with no
  requests to measure. The Service levels count names how many are not
  measured instead of saying every budget has room, and the Deploy gate tile
  lists them rather than showing a clear green gate.

- **A public update on an incident an alert named asks for a public title
  first.** Studio's composer shows a Public title field for an incident whose
  `titleSource` is not `human`, and Post stays disabled until it is filled;
  the title goes with the update in the same `DVIncidents.update`. The preview
  carries the typed title, or, while the field is empty, the neutral title
  the runtime would publish. The rename card says what the status page calls
  the incident until a person titles it.

- **On Android the application key is sealed by the Android Keystore, and
  `dvAppKeyStoreFor` hands phones their keyring with no application
  change.** `DVAndroidKeystoreAppKeyStore` generates an AES-256 key inside
  `AndroidKeyStore` under a per-application alias (`dartvel.appkey.<app>`);
  that key never leaves the Keystore. The 32-byte application key is sealed
  under it with AES/GCM/NoPadding. Only the Keystore's nonce and the sealed
  bytes reach storage, in the no-backup directory, so a restored copy on
  another device opens under nothing. It goes through jnigen-generated
  bindings for `KeyStore`, `KeyGenerator`, `Cipher`, `GCMParameterSpec` and
  `KeyGenParameterSpec`, never a platform channel. With no Context, no
  Keystore, or a Keystore that refuses, every call throws
  `DVAppKeyStoreUnavailable` rather than writing a file. A tag that does not
  verify, or a sealing key the platform deleted, reads as no key.
  `dvAppKeyStoreFor`, which the generated runtime calls for
  `DVWindowSharedStore.defaultAppKeys`, supplies it to
  `DVAppKeyStores.platform`. Android and iOS now get the Keystore and the
  Keychain, and a key an earlier version left in the old file is moved in
  once. It takes `platform:` and `home:` for tests; the web signature matches.
  `dvAndroidSealKeyBlob` refuses anything that is not a nonce and a sealed
  key, so a bare key cannot be written. `dvAndroidOpenKeyBlob`,
  `dvAndroidSealedKeyPath` and `dvAndroidKeystoreAlias` are the pure halves,
  tested off a device. `DVAndroidBindings.applicationContext` exposes the
  Context the bindings reach, and `DVAppKeyStoreUnavailable` is exported.

- **World anchor tokens are encrypted at rest whatever the shared store's
  cipher.** A token under `xr.anchors.*` was encrypted only when the shared
  store had been given a cipher, and its default has none, so a token that
  re-localizes a place in somebody's home was written to the preference store
  as plain JSON. `DVWindowSharedStore.sealedPrefixes` (`xr.anchors.`) are now
  encrypted with AES-256-GCM under the application key (`DVAppKeyCipher` over
  `DVAppKey.ensure`) before the store's own cipher sees them, inline and when
  spilled. The key store comes from the new `appKeys:` parameter or, for a
  store made without one, `DVWindowSharedStore.defaultAppKeys`, read when a
  key is first needed. When no key can be had -- no key store configured, one
  that cannot hold a key, one that throws -- the write throws
  `DVSharedStoreSealUnavailable` and nothing is kept, not even in memory;
  `DVSharedStoreAnchorStore` reports it as `DVSpatialAnchorNotStored` and the
  session leaves the anchor unpersisted. Removing a token needs no key, so a
  withdrawal can always delete one, and a token an earlier version left in
  plaintext is not read as a token. No key store is configured by default,
  so until an application sets `defaultAppKeys` world anchors are refused
  rather than stored. A write whose flush fails now completes its future with
  the error instead of never completing. `DVConsentSpatialConsent` and
  `DVSpatialAnchorNotStored` are exported.

- **Studio has an Operations section when it is given alerting or
  incidents.** `DVStudioScreen(alerting:, incidents:)` adds it; with neither
  there is no tab. The overview shows each service level's objective, success
  rate, error budget left and burn over both windows ("No traffic" where the
  runtime has nothing to divide, never 0×), the budget gate's decision, open
  incidents and firing alerts. Alerts shows each rule as OK, pending, firing
  or resolving, its signal against its threshold, its last episode, who each
  delivery reached and who it missed and why, and `analyze()` findings as
  warnings. Incidents lists open, monitoring and resolved incidents with their
  timelines, and writes internal notes, public updates (previewed through
  `DVStatusSnapshot.build`, so no internal entry can appear), public titles and
  resolves (offered only in monitoring, as the actor) through `DVIncidents`,
  showing a refusal where it happened. Status page renders the snapshot as the
  public sees it, marked as a preview. `clock:` and `statusHealth:` set the
  clock and the health report it reads.

- **Volumes and immersive spaces are window kinds.**
  `DV.Platform.window.open(route, options: DVWindowOptions(kind:
  DVWindowKind.volume))` and `kind: DVWindowKind.immersive, immersion:
  DVImmersion.passthrough` present in space where the XR runtime can, with
  `presentation` `volume` or `immersive` and the session on `window.spatial`,
  and otherwise as a page with `DV-WINDOW-014` or `DV-WINDOW-015` on `codes`
  -- never `DV-WINDOW-001`, which names a different cause. An immersive space
  belongs to the window that opened it and closes with it, a space the system
  ends closes its window, and closing a window ends its space before the
  window is gone. `capability.spatial` is null unless `DVXR.refresh()` found
  an `xr.capability.query` binding reporting a headset or glasses; with it,
  `displays` and `displayKiosk` are false, `tearOut` is true and a `display:`
  hint is ignored with `DV-WINDOW-013`. `DVXRBindingDevice` reaches the
  device only through `DVNativeBridge` and fails typed (`DV-XR-006`); no
  target registers the `xr.*` bindings yet. World anchor tokens live under
  the reserved `xr.anchors.*` namespace of the shared store.
  `DV.Test.fakeXR(capability)` installs a headless device and returns it;
  `DV.Test.fakeXR(null)` is a phone.

- **Scene nodes take `.anchor(...)`, `.onGrab(...)` and `.onRelease(...)`,
  and `DVScene(environment: DVEnvironment.passthrough)`.** The anchor is
  typed data in the resolved document; grab and release handlers are
  delivered by a spatial session. A flat `DVBox.scene` draws anchored nodes
  at the origin and passthrough with the studio environment, and reports each
  once.

- **Studio has a Flags section when it is given the flag runtime.**
  `DVStudioScreen(flags: const DVFlags())` adds it; without `flags` there is
  no tab. It lists every declared flag with its type, owner, expiry, default
  and rule count, marks an expired flag in the list and in its detail, and
  shows each rule's value and targeting in words. "Who gets what" answers a
  typed context through `DVFlags.evaluate` with the rules and overrides a read
  gets, and names the rule that decided. Rules are added, edited, reordered
  and removed as drafts that refuse a value the flag cannot read, shown as a
  diff and applied through `DVFlags.setRules` only once confirmed, labelled
  throughout as local to the running app because nothing publishes rules per
  environment. A debug build offers a marked process-wide override; a release
  build offers none.

- **`DVBox.scene`.** A 3D viewport as a box layout mode:
  `DVBox.scene(DVScene(nodes: [...]))` with `DVModel3D`, `DVMesh`, `DVNode`,
  `DVSceneCamera` and `DVLight` as typed scene objects rather than widgets.
  Node modifiers take a value or a signal; a signal moves a node on the next
  frame without reloading the scene. A tap reaches the nearest node under the
  pointer, blocked by anything in front and passed up to an ancestor's
  handler. An orbit camera with `controls: true` turns on drag. Where the scene
  cannot render -- no renderer on the target, `scene3d` disabled, the GPU
  failing to start, an asset that did not load -- the box shows the poster
  labelled with why, and `DVSceneController.degradation` says the same.
  `DVSceneCamera` is not the specification's `DVCamera`, which is already the
  device camera.

- **`DVBox.video` and `DVBox.audio`.** A player is a box mode: the box's
  element attaches a `DVMediaController` to the player the target registered
  with `DVMediaBackends`, and disposes it with the page. A parent rebuilding
  the box hands the new `DVBox.controller` handle to the running player; a new
  source replaces it; a controller the application passes in outlives the
  box. A target with no player bound, and the terminal, show the poster and
  fail the controller with the reason. Standard controls read the signals,
  media keys drive the player holding audio focus, and select and the arrows
  map on a television. `DVBox.aspectRatio` holds a box's content to a ratio,
  and `signal.watch(context)` reads a player signal in a build.
  `DV.Platform.media.recordAudio`/`recordVideo` record through the registered
  capture backend and `DV.Platform.permissions`.
  On Linux, `DVGStreamerPlayer` and `DVGStreamerCapture` play and record
  through GStreamer over dart:ffi, registered by `DVLinuxBindings.register`.
  Video frames are not yet drawn into Flutter there, and camera capture is not
  implemented.

- **`DVModel3DViewer`.** The orbit viewer a generated `product.viewer3D()`
  and a generated model page render for a 3D field: `DVBox.scene` with the
  model, a camera the user can turn, a key light and the studio environment,
  showing the field's poster where 3D cannot render and nothing for an empty
  field.

- **Studio drives the content workflow.** `DVStudioScreen(content:, actor:,
  reviewers:)` attaches a `DVStudioContent`, and without one Studio is
  unchanged. The toolbar shows the open page's state as a pill (Draft, In
  review, Approved, Scheduled with its slot, Published) and a primary action
  that follows it and the actor's policy: Submit for review, Approve, Publish,
  Publish now, Cancel schedule, disabled with the refusing reason as its
  tooltip. A review panel shows the version, its author and reviewer, the
  approval record (who, when, which revision), a request-changes reason and a
  signed preview link with its expiry and a copy button; content changed
  since approval shows a `DV-CONTENT-002` warning where Publish would be. A
  schedule dialog picks a day and a time, moves or removes a slot. History
  lists every version with its state, author and activity, shows what one
  changes against the published version node by node through the new
  `DVPageDocumentDiff` — added, removed, moved and edited nodes with each
  property's old and new value — and restores a superseded version. The page
  list and cards carry each page's state, draft-only pages are listed, and
  the overview counts what needs review. Every action goes through
  `DVContentWorkflow` as the actor, and a refusal or a stale snapshot is shown
  inline rather than swallowed. `DVStudioContent` gains `can`, `routes`,
  `previewLink`, `actorIdOf`, `now` and a `previewUrl` shape.

- **`DV.Workers`.** The application's worker pool is reachable from a page as
  `DV.Workers`, the pool `DVWorkers.configure` installed, and the types a run
  hands back -- `DVWorkerResult`, `DVProgress`, `DVCancellation`,
  `DVWorkerFailure`, `DVWorkerCapability`, `DVWorkerBuffer` and the rest --
  come through `package:dartvel_flutter/dartvel_flutter.dart` like every other
  namespace. A task run through it leaves the UI isolate.

- **`DV.Memory`.** The Platform Memory factory is reachable from a page like
  every other namespace: `DV.Memory.allocate(megabytes: 512)` returns an
  independent `DVPlatformMemory`, and `DV.Memory.arenas`/`usage` report the
  live ones. The arena types are exported from `dartvel_flutter`.

- **Studio is laid out like the tools it has to stand beside.** A dark
  navigation rail replaces the tab strip, with an icon and a label per
  section; `DVStudioSection` takes an optional `icon` for it, and a section
  without one gets a generic glyph rather than no way to be told apart. Pages
  opens on a site overview instead of "Select or create a page to edit." beside
  an empty pane: a page list with titles and a new-page field, four numbers
  that are all true — pages stored, windows the application has open, sections
  installed, and when this session last published — and a card for every
  stored page with a live thumbnail drawn by the same renderer the running
  application uses. Opening a page gives the editor its own toolbar — back to
  the overview, the route with a Published or Draft badge, a device switcher
  for desktop, tablet and phone widths, Fit / 50% / 100% zoom, undo and redo,
  Code, Revert and Publish — above an Insert / Layers panel, the page on an
  artboard, and the inspector. The exported source is shown on a dark code
  surface. Windows lists each open window as a card with its kind and
  presentation. Every key and string the Studio tests drive is unchanged.
- **`context.flag(Flags.name)` reads a feature flag as a signal.** Read in a
  build method, it subscribes the element, so a widget guarded on a flag
  rebuilds when the synced rules change under it — a kill switch reaches the
  screens already open rather than the next one somebody navigates to. It is
  a `DVReadableSignal`, so it composes: `context.flag(Flags.newCheckout) &
  user.isStaff` is a signal too. `read()` answers without subscribing. A
  widget that has gone is unsubscribed on the next change rather than rebuilt.


- **`DVStudioStyle` is Studio's style vocabulary, and it is public.**
  `DVStudioSection` is an extension seam — the Pro workflow builder attaches
  through it, and so does anything a team writes — and a seam with no style
  vocabulary produces sections that look foreign to the tool hosting them.
  Worse, a section written by copying an existing one inherits whatever was
  wrong with it, which is exactly what happened: Studio's own Pages section
  was never styled, the Pro workflow builder was written from it, and the copy
  came out identical. It carries the surface colours, `control()` for
  something that must read as pressable and say when it cannot be pressed,
  `panes()` for the list-beside-editor shape every section has, and
  `placeholder()` for what a section shows before anything is chosen.

- **Studio's panes stand beside each other at full height instead of floating
  in the middle of the screen.** Both of its two-pane layouts — the route list
  beside the editor, and the palette, canvas and inspector inside it — were
  built with `DVBox.row`, which resolves `DVCrossAlign.stretch` to
  `CrossAxisAlignment.center` on purpose: a row of cards or a button pair
  should not run the full height of whatever contains it. An application
  layout should, and Studio is one. Each pane was therefore as tall as its own
  contents and centred vertically, which is why a Studio with three pages drew
  a short list adrift in an empty page and the builder's three panes each sat
  at a different height. Both rows are plain `Row`s now, with the reason
  written where the next reader will look for it.

- **Studio looks like a tool rather than a page of unstyled text.** It had no
  padding, no surfaces, no rules and no affordances: tabs, routes, toolbar
  actions and "Create page" were all bare `DVText` with a tap handler, and the
  new-route field was an undecorated `EditableText` beside its label, which
  draws as two pieces of plain text. Every control is one now — bordered,
  padded, marked when selected, and dimmed when its action is unavailable, as
  Undo is with no history and Publish is mid-publish — inputs show focus, and
  rules divide the panes; the layout they sit in is the entry above. Studio
  keeps a small fixed palette rather than following the application's theme —
  it edits that application, so its own chrome has to stay readable over
  whatever the page being built looks like. The exported-source view scrolls,
  where a page of any size used to overflow it.

- **Studio runs on `MemoryDVDatabaseAdapter`, so it can be opened without a
  database.** `DVPageStore` persists through `DV.Database`, and the in-memory
  adapter threw on the first statement the store issues, so the Pages tab
  rendered "Could not read pages: Invalid argument(s): ..." on every build
  that had no SQLite or Postgres behind it -- including `DVTest.fakeDatabase()`
  and the Studio demo. The adapter now runs the statements the store writes
  (see dartvel_core's entry); nothing in Studio changed, and the store's
  round trip is tested on the in-memory adapter as well as on real SQLite.

- **`DV.Storage` is deprecated; use `DV.FileStorage`.** One storage had three
  names -- `DV.Storage`, `DV.FileStorage` and `DV.BlobStorage` all returned
  the same object -- while the specification named `DV.FileStorage` canonical
  with `DV.BlobStorage` as its only alias. `DV.FileStorage` is canonical,
  `DV.BlobStorage` stays as the documented alias, and `DV.Storage` keeps
  working, deprecated, until the next minor removes it. The framework no
  longer calls the deprecated name itself, and a test fails if it starts
  again: a framework that calls its own deprecated name teaches every reader
  to call it too.

- A `DVTable` column header announces as a column header rather than as a
  document heading. It was marked `header: true`, the heading flag, which
  Flutter web draws as an `<h2>`: a six-column table put six headings into the
  page's outline between the page's real ones, which is what makes an outline
  useless to someone navigating by heading. The table now carries the roles
  Flutter defines for one -- table, row, cell and column header -- so a screen
  reader also gets the row and column relationship it announces cells with.
- An empty `DVTable` announces its "no rows" label once rather than twice. The
  label sat on a `Semantics` that did not exclude the `Text` under it, so the
  node carried it twice over.
- Three window degradations that no window could ever carry now report where
  their condition occurs. `kioskLocked` (`DV-WINDOW-002`) is set when a
  device-scope kiosk holds the surface, `disabledByConfig` (`DV-WINDOW-005`)
  when a project wrote `windowing.enabled: false`, and `gestureRequired`
  (`DV-WINDOW-003`) when a browser refuses a window outside a user gesture.
  All three were declared, given codes and documented, and assigned nowhere:
  every one of those windows reported the generic "this target has no
  windows" instead, and `dartvel explain` described situations the API could
  not produce.
- `open()` asks the browser for the window on the web, through
  `DVWindowManager.browserWindowOpener`. The web has no `window.open` binding
  and cannot have one, so every web call reported a missing binding --
  `DV-WINDOW-006`, an `error` blaming the integration for the browser doing
  its job. A window the browser opens is a window; one it refuses is
  `gestureRequired`; and `close()` closes it through the handle the page
  opened it with, since a browser lets a page close only its own windows.
- `DVWindowDegradation.displayHintUnmatched` reports a `display:` hint that
  matched no connected display (`DV-WINDOW-013`). That situation and a kiosk
  window whose display is gone (`DV-WINDOW-010`) both reported
  `displayUnavailable`, whose `code` said 013 -- so a kiosk window presenting
  in place logged 010 and carried a degradation naming 013, and `dartvel
  explain` on either described the other. `displayUnavailable` keeps the kiosk
  meaning and now names the code that path has always logged. **A window whose
  `display:` hint went unhonoured reports `displayHintUnmatched` rather than
  `displayUnavailable`**; the behaviour is unchanged, and a hint still never
  falls back to another display.

## 0.5.0

- A page's title in its app bar is its level-1 heading, on the Material and
  Cupertino shells alike. Both bars mark their title a header with no level,
  which the web draws as an `<h2>`, so every page with a bar had headings and
  none at level 1 -- and `dartvel build web`'s accessibility audit refused
  every such page, which is why the example application had never produced
  a web build.
- `DVImageView` asks for the variant its slot needs on a web build with
  image variants: its laid-out width times the screen's pixel ratio, snapped
  to the configured widths, the way NextFaster's `srcset` does -- so a phone
  downloads the 640 and not the 3840. An asset uses the file the build wrote
  at that width, a remote image on an allowed host goes through a
  web-server's `/_dartvel/image`, and a slot wider than the image uses the
  image itself. With no variants built it renders exactly as before, with no
  layout pass.
- A link prefetches that variant for the visitor's own pixel ratio, not the
  build's, and puts it in the image cache under the provider the widget will
  ask for. The build records each image's slot for this, since a request for
  the 384-wide file says only that the slot was somewhere under 384.
- A link that preloads fetches the page's document and images as well as its
  code. `loadLibrary()` only ever fetched the Dart. On the web the link now
  adds a `<link rel="prefetch">` for the route's prerendered HTML -- what a
  new tab, a reload or a shared link opens -- and one for each image
  `dartvel build web` recorded the page painting, then hands each image to
  Flutter's image cache once the browser has it, so the page paints it on its
  first frame. In that order so the image is downloaded once. `DVRoutePrefetch`
  holds both steps and can be replaced; off the web it fetches nothing.
- Links preload once they have been on screen for 300 ms, as well as on hover.
  `DVLinkPreload.visible` is the new default: hover was the only trigger, and
  a phone has no pointer to arrive, so no link on a touch screen preloaded
  anything unless it was marked `immediate`.
- A link is followed when the mouse button goes down rather than when it
  comes up, which is the hundred-odd milliseconds a click takes. Only for a
  mouse's primary button: touch, stylus, keyboard and screen readers keep the
  tap, ctrl and cmd still open beside the page, and the release that follows
  is not followed a second time on either the Flutter or the browser side.
- `DVShowingPages` runs work while a page is on screen: started with the
  first page and stopped with the last, counted because two are mounted
  whenever one is leaving as the next arrives. Registering the same id again
  replaces the earlier job. The generated client schedules use it, which
  fixes three things at once: their timer was started with the router and
  never stopped, a second router ran every schedule twice, and every widget
  test that built the router failed with "A Timer is still pending".

## 0.4.0

Android went from 10 bound native bindings to 36, and web from 16 to 41. Both
numbers are counted from source by `dart tool/binding_coverage.dart` rather
than written down, because every per-platform figure in this repository has
been wrong at some point.

Android now covers runtime permissions, the camera, the media picker,
contacts, location, sensors, biometric availability, local notifications, the
device runtime, files, screen geometry, NFC availability and most of
Bluetooth. The Activity that permission results and activity results are
delivered to is written into the application by `dartvel build android`.

Three Android bugs that had shipped since the capability list existed, all
found by a new on-device gate rather than by any unit test:

- All three haptics bindings threw on every device at API 31 or above. The
  `vibrator_manager` service returns a `VibratorManager`, which holds a
  vibrator rather than being one, and the cast to `Vibrator` threw.
- `notifications.sendLocal` and `files.writeBytes` answered with types their
  own callers refused. `DVFiles.writeBytes` asked through `require<bool>` and
  the binding answered with a byte count, so the call threw on Linux, Windows
  and macOS while writing a perfectly correct file.

Web bindings are registered only after a probe for the API behind them, so a
browser without Web NFC or the Contact Picker leaves those names unregistered
and `DVNativeBridge.isRegistered` keeps telling the truth. A capability the
browser has and refuses raises `DVWebPermissionDenied` carrying the browser's
own words, so a refusal can no longer be read as an absence.

The Linux clipboard was worse than unimplemented: a copy made the process the
owner of the X11 CLIPBOARD selection without running a GLib main loop to
answer for it, which made every paste on the machine hang until the asking
application timed out.

## 0.3.2

- Corrected the constraints on sibling Dartvel packages, which named the
  previous release rather than the one published alongside them. A caret on a
  0.x version stops at the next minor, so `dartvel_core: ^0.2.1` excluded the
  0.3.1 published beside it -- a user installing the 0.3.1 set resolved 0.2.x
  for every sibling and got none of what that release contained. `dart pub
  publish --dry-run` could not see it, because it resolves against
  pubspec_overrides.yaml and every sibling points at a local path.

## 0.3.1

- `DVModifier.border` draws a border, so a rule or hairline no longer needs a
  raw Container and BoxDecoration.
- `files.readBytes`, `files.writeBytes` and `files.delete` bindings, confined to
  a root the application names.

## 0.3.0

Four queue brokers, both network databases reachable over TLS, static
generation that produces pages, and a page that can have a body.

### Queues, on real brokers

Seven adapters now: in-memory, database, Redis, SQS, RabbitMQ, Pub/Sub and
Kafka. The four that talk to a network service are verified in CI against the
real thing -- ElasticMQ, RabbitMQ's own image, Google's emulator and Apache
Kafka -- rather than against a fake that agrees with whatever the adapter does.

That distinction found nine bugs which every unit test had passed: a backoff
sent as an initial delay, an AMQP channel limit above the server's,
delivery-mode written to the wrong bit, publishes returning before the broker
had them, a payloadType that would have stopped every handler matching, a Fetch
reply parsed with three fewer fields than it has, offset commits sent to a
broker that was not the group's coordinator, and a first coordinator lookup
that is always refused and always retriable.

Each adapter is written around what its service actually offers. SQS and
Pub/Sub refuse `pending` rather than returning an empty list, because an empty
list reads as "there is nothing" when the truth is "I cannot see". Kafka is a
log, so it has no dead letters, no priority and no out-of-order retry, and
`lag` gives the honest version of a backlog: a distance, not a list.

### Databases

PostgreSQL and MySQL both negotiate TLS, which is what a managed endpoint
requires -- Aurora, Neon, Supabase, PlanetScale and Cloud SQL all demand it and
most refuse plaintext, so before this the adapters reached localhost and
nothing else. `sslMode` takes libpq's names, so a connection string copied from
a provider's console pastes in unchanged.

A refusal is fatal at `require` and above. Falling back would put the password
on the wire in the clear while the caller believed the connection was
encrypted.

### Pages can have bodies

A private `@DVPage` input had to be a single expression, so every page needing
a local, a loop or a condition was written as a one-line wrapper around a
public helper. Block bodies are lowered into the generated widget now.

`@DVFunctionalWidget` and `@DVBackendFunction` still require expression bodies.

### Static generation

`dartvel build web` writes a page per route and expands parameterised routes
through the application's own resolvers. `@DVModel(generatePages: true)`
now generates the route as well as the paths -- it previously produced a list
of addresses that all resolved to the application's own not-found page.

A page no route serves is refused rather than written.

### The web output

Crawler-visible HTML is built from the page's semantics tree rather than from
string literals in the source, so it carries real headings, anchors and
landmarks instead of one paragraph per source line. Pages gained structured
data, a stylesheet for `sitemap.xml`, and an `.htaccess` that path URLs need
and that nothing was writing.

In-app links push the route instead of tearing the document down and rebuilding
the whole application, which is what a real anchor in the semantics tree does
by default.

## 0.2.1

- First published release.

Dartvel's packages are published under the `dartvel_dev` name on pub.dev.
`dartvel` was taken on 2026-08-06 by an unrelated package, so the published
identifier carries a suffix while the command stays `dartvel`.
