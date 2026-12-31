# Platform API coverage

What `DV.Platform` can actually do, per platform. The headline table below is the count of `dart tool/binding_coverage.dart` on 2026-12-10; the sections after it describe each platform as it was when it was written, and the tool wins where they disagree.

This page exists because "Platform APIs — implemented" is true of the
registration mechanism and says nothing about the capability behind it, and
the two are easy to conflate. It said, correctly at the time, that one
platform of seven had any bindings at all. Six do now.

## What is registered, where

| Platform | Bindings | Reaching native through |
| --- | --- | --- |
| Linux | **69** of 118 | `dart:ffi` to libX11, libgtk-3, GDBus |
| web | **50** of 118 | `dart:js_interop` with `package:web` |
| Windows | **47** of 118 | `dart:ffi` to the Win32 API |
| Android | **61** of 118 | jnigen bindings on the Android SDK |
| iOS | **41** of 118 (20 need the Swift shim, which is opt-in with `dartvel.ios.platformShim: true`; unverified on iOS) | `dart:ffi` to the Objective-C runtime, AudioToolbox, and a Swift shim `dartvel build ios` compiles in |
| macOS | **42** of 118 | `dart:ffi` to the Objective-C runtime and CoreGraphics |
| Embedded (Tizen, webOS, eLinux, Fuchsia) | none | — |

`dart tool/binding_coverage.dart` counts the table from the source (2026-12-10). No platform channels anywhere, per
the native integration rule.

**The remaining gaps are constraints, not backlog.** Each platform's
capability file gives the reason per name, and they are worth reading before
adding one: NFC dispatch needs an `Activity` rather than a `Context`; `UIScreen.nativeBounds` returns a struct through `objc_msgSend`,
where the wrong entry point corrupts the stack rather than failing; a tab has
no system tray and cannot resize its own window; an Android or iOS app owns no
resizable window at all.

**Two of them turned out not to be constraints on inspection.** iOS haptics
were recorded as blocked because `UIImpactFeedbackGenerator` must be built and
called on the main thread while Flutter's root isolate runs on the UI thread —
true, and it rules out that API rather than the feature.
`AudioServicesPlaySystemSound` is plain C, thread-safe, and the system sound
identifiers in the 1519-1521 range are Taptic Engine taps. Android sharing was
absent for no stated reason at all; `ACTION_SEND` needs a `Context` and not an
`Activity`, so it was a gap.

**Window state is composed rather than bound.** `persistState` and
`restoreState` record a window's size and put it back, which is the shared
store plus `window.setSize` — binding it would have meant the same logic five
times over five preference APIs. On macOS, where `setSize` is deliberately
unbound, `restoreState` remembers the size and declines to apply it rather
than throwing.

## The Linux nine

| Binding | Backed by |
| --- | --- |
| `clipboard.copy`, `clipboard.paste` | GTK CLIPBOARD selection |
| `screen.geometry` | X11 display dimensions |
| `notifications.sendLocal` | freedesktop notifications over GDBus |
| `window.setTitle`, `.maximize`, `.minimize`, `.restore` | the app's GTK toplevel |
| `window.setSize` | `gtk_window_resize` |

Bound through `dart:ffi` to libX11, libgtk-3 and GDBus — no platform channels,
per the native integration rule. Verified under Xvfb with a session bus,
including a real clipboard round trip and a notification delivered to a daemon
that answered with the id it assigned.

## The web nine

| Binding | Backed by |
| --- | --- |
| `clipboard.copy`, `clipboard.paste` | `navigator.clipboard` |
| `screen.geometry` | `window.screen` |
| `notifications.sendLocal` | the Notification API |
| `share.text` | `navigator.share` |
| `haptics.vibrate`, `.lightVibrate`, `.impact` | `navigator.vibrate` |
| `window.setTitle` | `document.title` |

The web was filled in first after Linux because it is the one platform where
the whole gap closes in Dart: ordinary web APIs through `dart:js_interop`, no
FFI, no toolchain, no vendor SDK.

Three things worth knowing about it:

- **`haptics.impact` has no real fidelity here.** `navigator.vibrate` takes a
  duration and knows nothing of impact weight, so the three names differ only
  in how long they buzz. Saying so beats implying a precision the platform
  does not have.
- **`notifications.sendLocal` does not request permission.** It throws when
  permission has not been granted, because requesting it would pop a browser
  prompt from whatever code path happened to send a notification — the pattern
  browsers added the user-gesture requirement to discourage.
- **`clipboard.paste` lets the browser's rejection propagate.** Reads need a
  secure context and usually a user gesture, and a caller that asked for the
  clipboard and silently got an empty string would report it as a clipboard
  bug.

Verified in a real browser, not only compiled: `flutter test --platform chrome`
registers the bindings, reads the actual window geometry, sets the document
title, and confirms `tray.show` still throws. It runs in CI as the `browser`
job. The VM suite resolves the stub, so it proves what web *claims* and nothing
about whether any of it works — a `screen.geometry` returning a fabricated size
passes there and fails in the browser, which is how that assertion was checked.

## The Windows eight

| Binding | Backed by |
| --- | --- |
| `clipboard.copy`, `clipboard.paste` | user32 clipboard with `CF_UNICODETEXT` |
| `screen.geometry` | `GetSystemMetrics` |
| `window.setTitle` | `SetWindowTextW` |
| `window.maximize`, `.minimize`, `.restore` | `ShowWindow` |
| `window.setSize` | `SetWindowPos` with `SWP_NOMOVE \| SWP_NOZORDER` |

`dart:ffi` against user32 and kernel32 — no platform channels, per the native
integration rule.

**Notifications are deliberately absent.** A modern toast needs an
AppUserModelID registered against a real Start Menu shortcut, and the legacy
`Shell_NotifyIcon` balloon is deprecated and silently ignored under Focus
Assist. Either would be a binding that reports success and shows nothing, which
is worse than the "not registered" error because it looks like it worked.

Three details the implementation is careful about, each producing a plausible
wrong answer rather than an error if got wrong:

- **The clipboard owns the memory it is given.** On success `SetClipboardData`
  takes the handle, so freeing it is a use-after-free the moment anything
  pastes.
- **`CF_UNICODETEXT`, not the ANSI format**, which would mangle anything
  outside the active code page. The live test copies Japanese and an emoji, so
  a regression to ANSI fails rather than passing on ASCII.
- **`ShowWindow` returns the previous visibility**, not success. Reading it as
  a result makes the first maximise of a fresh window look broken.

`window.*` acts on the process's own top-level window via `GetActiveWindow`,
which is thread-scoped and returns 0 when the calling thread owns no active
window. That is a real state, and the bindings report failure rather than
reaching for another window — guessing is how a binding retitles somebody
else's application.

Verified on a Windows runner by the `windows-bindings` CI job: a clipboard
round trip including non-ASCII, an empty-string copy, and a real display
geometry. The window bindings are not exercised there — a test harness has no
top-level window, so they correctly return false, and asserting that would be
asserting the harness.

## The macOS three

| Binding | Backed by |
| --- | --- |
| `clipboard.copy`, `clipboard.paste` | `NSPasteboard` through the Objective-C runtime |
| `screen.geometry` | CoreGraphics |

The smallest set so far, and the omissions are the interesting part.

**`screen.geometry` uses CoreGraphics rather than `NSScreen.frame`.** The
latter returns a struct, and a struct return through `objc_msgSend` needs
`objc_msgSend_stret` on some ABIs — calling the wrong entry point corrupts the
stack rather than failing cleanly. CoreGraphics is plain C and needs no
messaging at all, so the risk is removed rather than managed.

**Notifications are absent.** `UNUserNotificationCenter` requires a bundled,
signed application with the right entitlement, and `NSUserNotification` is
removed. A binding that worked inside a signed bundle and silently did nothing
elsewhere would look like it worked in development, which is the worst place
for that to be discovered.

**Window controls are absent, and that is a thread-safety decision rather than
an effort one.** They need `NSApp.keyWindow`, and reading it through the
Objective-C runtime from Dart's isolate is not reliably on the main thread.
Getting that wrong crashes rather than misbehaves, so it waits until it can go
through the engine's platform thread.

Verified on a macOS runner by the `apple-bindings` job: a pasteboard round trip
including Japanese and an emoji, a second write proving `clearContents` is
called first — `NSPasteboard` rejects writes made without it — and a real
display geometry. A mistyped Objective-C message does not fail to compile, so
this is the only place the messaging is actually checked.

## iOS

`dart tool/binding_coverage.dart` counts it; on 2026-10-09 iOS claims 37 of
103 names, up from 8. Every binding Android has, iOS has, except
`bluetooth.pair` (below), plus `tracking.requestAuthorization`, which Android does not have.

**Status: Partial. Unit-tested on Linux; not yet run on iOS.** The simulator
job (`ios-device-apis` in `runtime-verification.yml`) was added with the code
and has not run, because GitHub Actions on this account is billing-locked. Each
row below stays unverified until that job is green.

Three routes, by what a binding needs:

| Route | Bindings | Backed by |
| --- | --- | --- |
| Dart to the Objective-C runtime and C | `clipboard.copy`, `.paste`; `haptics.*`; `deepLinks.initial`; `homeWidgets.publish`; `tracking.requestAuthorization` | `UIPasteboard`, `AudioServicesPlaySystemSound`, `NSUserDefaults`, `ATTrackingManager`. Works in any build, plain `flutter build` included |
| Plain Dart | `files.*`, `device.*` (six) | Application Support (`dartvel-files`, `dartvel-device`, siblings so deleting a file cannot unprovision the device); probes are macOS's `sysctl`/`host_statistics64` |
| Swift shim written by `dartvel build ios` | the other 20, below | Swift compiled into the Runner target, exporting four C symbols (`@_cdecl`) that Dart looks up with `dart:ffi`; answers come back as JSON through a `NativeCallable`. No platform channel |

| Binding | Backed by |
| --- | --- |
| `share.text` | `UIActivityViewController`, anchored as a popover on iPad |
| `screen.geometry` | `UIScreen.nativeBounds` and `nativeScale`; same keys as every other target |
| `permissions.isGranted`, `.request` | `AVCaptureDevice`, `CLLocationManager`, `CNContactStore`, `PHPhotoLibrary`, `UNUserNotificationCenter`, `CBManager`, `LAContext` |
| `camera.takePhoto` | `UIImagePickerController`, JPEG |
| `media.pick` | `PHPickerViewController` for images and video (iOS 14+), `UIDocumentPickerViewController` otherwise |
| `contacts.getContacts` | `CNContactStore`, id/name/phone like Android |
| `location.current` | `CLLocationManager.requestLocation`, the last fix when it is recent enough |
| `nfc.isAvailable` | `NFCNDEFReaderSession.readingAvailable` |
| `bluetooth.isEnabled`, `.adapters`, `.scanDevices`, `.devices` | `CBCentralManager`; a 4-second scan; `devices` is what this process has seen, since iOS exposes no paired list |
| `sensors.accelerometer`, `.gyroscope` | `CMMotionManager`, one sample; acceleration converted from g to m/s² so it matches Android |
| `biometrics.canAuthenticate`, `.authenticate` | `LAContext` |
| `notifications.sendLocal` | `UNUserNotificationCenter`, shown in the foreground too |
| `kiosk.enforce`, `.release` | Guided Access, which iOS grants only on a supervised device allowed Autonomous Single App Mode |

`DV.Platform.network` is fed on iOS too, from `NWPathMonitor`: expensive or
constrained paths report `metered`.

**Usage descriptions.** iOS terminates an application that asks for a
protected resource without its Info.plist key. The shim checks the key before
every request and refuses instead, and `dartvel build ios` writes the keys
from `dartvel.ios.permissions` in `pubspec.yaml` (a list, or a map of name to
the sentence the prompt shows). A request for an undeclared one throws a
`StateError` naming the key and the pubspec line.

**An app built with plain `flutter build ios` has no shim.** The 20 shim
bindings then stay unregistered and `DVIosBindings.lastFailure` says why,
rather than each one answering null as if iOS could not do it.

Absent, with reasons:

- `bluetooth.pair`, `connect`, `disconnect`, `forget`: CoreBluetooth has no
  pairing call. iOS pairs on the first encrypted read, inside its own dialog.
- `nfc.readTag`, `nfc.writeTag`: need the tag-reading entitlement and a reader
  session the person starts; not wired.
- Window controls and `display.enterFullscreen`: an iOS app owns no window and
  is already full screen.

Fixed on the way: haptics answered `null` and `DV.Platform.haptics` reads a
`bool`, so every haptic call on iOS threw after the tap had played.

Battery level, screen brightness, keep-awake, orientation lock and opening a
URL or the Settings app are not `DV.Platform` APIs on any target yet, so they
are not bound here; adding them is an API change. Secure storage is
`DVKeychainAppKeyStore` (spec-status Secrets), already on iOS.

## The Android six

| Binding | Backed by |
| --- | --- |
| `clipboard.copy`, `clipboard.paste` | `ClipboardManager` via `Context.getSystemService` |
| `share.text` | `Intent.ACTION_SEND` through `Intent.createChooser`, started on the application `Context` with `FLAG_ACTIVITY_NEW_TASK` |
| `haptics.vibrate`, `.lightVibrate`, `.impact` | `Vibrator`, or `VibratorManager` from API 31 |

JNI through jnigen-generated bindings, per the native integration rule — never
a platform channel.

**This page previously said Android was blocked, and the stated reason was
wrong.** It claimed `package:jni` exposes no application `Context`. It does:
`GetApplicationContext()` is declared in the package's own C header as
"Returns application context on Android", and is reachable with plain
`dart:ffi`. The claim came from grepping Dart source and concluding the
capability did not exist.

The fallback recorded here was wrong too. `ActivityThread.currentApplication()`
is the trick libraries normally use, and generation settled it: the class is
hidden and absent from the public `android.jar`, so jnigen found all six other
classes and reported that one "Not found". It was never a risk to weigh — it
was a route that does not exist. The C export is the better answer, being
neither a hidden Android API nor a Dart internal.

Bindings are generated by `.github/workflows/android-bindings.yml`, because
jnigen needs `android.jar` and the development environment has no Android SDK.
Hand-written JNI is not an option: calling a Java method needs
`ProtectedJniExtensions`, which `package:jni` exposes only through
`_internal.dart`, a library whose header says it is for generated code.

Absent, with reasons: notifications need a runtime channel and an API 33
permission; NFC needs an `Activity` rather than a `Context`;
window controls do not apply; and `screen.geometry` would add a second answer
that can disagree with the one Flutter already reports.

### `persistState` and `restoreState` need no binding at all

They were on this list, to be implemented natively on all six platforms. They
are not, and will not be.

Persisting a window's state means recording its size and putting it back.
Flutter already knows its own window size, the shared store already keeps state
between runs, and `window.setSize` is bound where a window can be resized. The
missing piece was somewhere to keep the value, not a platform capability —
binding it would have meant the same logic written five times against five
preference APIs.

Composing it degrades properly too. On macOS, where `window.setSize` is
deliberately unbound because it needs the main thread, `restoreState` remembers
the size and quietly declines to apply it rather than throwing at an
application that only asked to be tidy. It uses `invoke` rather than `require`
for exactly that.

A stored value that cannot be trusted decodes to null instead of throwing:
corrupt JSON, a wrong type, or the zero size a crashed or minimised window
leaves behind — which would otherwise restore a window nobody can find.

### `window.setSize`, and what it does not promise

Both implementations reject a zero, negative or non-integer size rather than
clamping it. A resize to a nonsensical size is a caller mistake, and clamping
hides the mistake behind a window that is the wrong size for reasons nobody can
see.

On Windows the flags matter: `SWP_NOMOVE | SWP_NOZORDER`, because only the size
was asked for. Without them the window also jumps to 0,0 and to the front.

On Linux the return value is narrower than it looks. `gtk_window_resize` sets
the size the window *requests*; a tiling window manager may refuse it, and GTK
reports nothing either way. The binding returns whether the call was made, not
whether the window ended up that size — a distinction the caller cannot learn
from GTK and should not be handed a guess about.

## Tray and tray-resident applications

`tray.show` and `tray.hide` are bound on all three desktops, and a menu-bar or
tray application needs three more things beside them: the main window hidden
and shown from the tray (`window.hide`, `window.show`), the window hidden
rather than closed when the user closes it, and starting at login
(`launchAtLogin.isEnabled`, `launchAtLogin.setEnabled`).

| | macOS | Windows | Linux |
| --- | --- | --- | --- |
| Icon | `NSStatusItem` button, 18 pt, template image on `template: true` | `Shell_NotifyIcon`; `.ico` through `LoadImageW`, PNG through `CreateIconFromResourceEx` | StatusNotifierItem; a file is `IconThemePath` + `IconName`, as libappindicator names it |
| Menu | `NSMenu`, autoenable off so a disabled item stays disabled | popup menu, `MF_SEPARATOR`, `MF_GRAYED`, `MF_CHECKED`, `MFT_RADIOCHECK`, `MF_POPUP` | `com.canonical.dbusmenu`: `type`, `toggle-type`, `toggle-state`, `children-display`, `GetGroupProperties`, `EventGroup` |
| Update in place | same status item | `NIM_MODIFY` | same item; `NewIcon`, `NewToolTip`, `NewTitle`, `LayoutUpdated` |
| Click on the icon | opens the menu (macOS has no other click) | left-click is `onActivate` when given, else the menu; right-click is the menu | `Activate` is `onActivate` when given (`ItemIsMenu` false), else the menu |
| `window.hide` / `window.show` | `orderOut:` / activate + `makeKeyAndOrderFront:` | `ShowWindow` + `SetForegroundWindow`, the window found by the runner's class while hidden | `gtk_widget_hide` / `gtk_widget_show` + `gtk_window_present` |
| Close hides under `exitPolicy: explicit` | `windowShouldClose:` on the window's delegate | `WM_CLOSE` in a window subclass | `delete-event` on the toplevel |
| Launch at login | `SMAppService.mainAppService` (macOS 13+; unregistered before) | `HKCU\…\Run`, and Task Manager's `StartupApproved` record | `$XDG_CONFIG_HOME/autostart/<exe>.desktop` |

The menu is one tree parsed once (`lib/src/platform/tray_menu.dart`) and
numbered depth first, so an id inside a submenu dispatches the same way on
every desktop; a submenu, a header, a separator and a disabled item never
reach `onSelected`. `DVTray.update` merges into what `show` sent, keeps the
handlers, and refuses when nothing is shown.

Verified on this Linux host: the StatusNotifierItem and its dbusmenu against a
watcher on a private session bus (`dbus-run-session`, `test/linux_tray_test.dart`:
nested layout, toggle state, `GetGroupProperties`, a submenu click, `Activate`,
an update emitting the four signals without a second registration, and a
watcher that appears after the item -- a shell starting after an app that
started at login -- being told about it through `NameOwnerChanged`); the built
Passepartout Linux app registering its item with such a watcher and serving its
menu over the bus; the
close-to-hide hook, hide and show against real GTK under Xvfb
(`test/linux_window_close_test.dart`); the autostart entry against a
temporary config home (`test/tray_resident_test.dart`). The macOS and Windows
bindings analyse clean and have live tests in
`macos_bindings_live_test.dart` and `windows_bindings_live_test.dart`, which
run only on those runners and have not been run for this change. No
desktop shell draws the Linux item on a runner, so the pixels are not
claimed.

## What the framework calls and nothing implements

These have call sites in `dartvel_flutter` and no registration on any platform:

| Area | Names | Why |
| --- | --- | --- |
| NFC | `nfc.isAvailable`, `nfc.readTag` | Android delivers NFC dispatch to an `Activity`; iOS CoreNFC needs an entitlement |
| Bluetooth | `bluetooth.isEnabled` | a permission and a runtime-granted one since API 31 |

Four more came off it on the web, and the reason is worth stating: the browser
has first-class APIs for all of them and nobody had looked.
`PublicKeyCredential.isUserVerifyingPlatformAuthenticatorAvailable()` answers
`biometrics.canAuthenticate`, WebAuthn with `userVerification: 'required'` is
`biometrics.authenticate` — the browser's own platform biometric prompt —
`navigator.bluetooth.getAvailability()` answers `bluetooth.isEnabled`, and
`nfc.isAvailable` is whether `NDEFReader` exists.

Each availability check answers **false** where the API is absent rather than
throwing, because "Bluetooth is not available in this browser" is a true
statement and the caller needs it to decide whether to offer the option. That
is different from a registered no-op: `biometrics.authenticate` still throws
when there is no authenticator or the person declines, and never reports a
success it did not get. Like every platform's local biometric API it gates the
interface and proves nothing to a server; a passkey sign-in verifies its
assertion server-side and is a separate flow.

Haptics and sharing were on this list and are not any more: haptics is bound on
Android, iOS and the web, and `share.text` on Android and the web. `window`
names never belonged here — `persistState` and `restoreState` are composed from
the shared store and `window.setSize`, not bound.

## What happens when you call one

It throws. `DVNativeBridge` raises its "not registered" error rather than
returning a plausible default, and that is deliberate: a `biometrics.authenticate`
that quietly returned `true` on a platform with no biometrics would be a
security hole, and a `clipboard.paste` that returned an empty string would be a
bug report about the clipboard.

The failure is loud, immediate, and names the binding. What it is not is
implemented.

## What finishing this needs

Per platform, and none of it is shared:

- **macOS and iOS** — Objective-C or Swift reached through `dart:ffi`, or
  ffigen over the system frameworks.
- **Windows** — Win32 through `dart:ffi`.
- **Android** — JNI through `jnigen`, which is the rule for JVM APIs.
- **web** — browser APIs where an equivalent exists (`navigator.clipboard`,
  `navigator.vibrate`, the Web Share API), and honest absence where it does not:
  there is no NFC tag read or system tray in a browser tab.

The embedded targets inherit whatever their host provides and are further
behind still, since three of the four cannot yet build an application at all.

## Biometrics on Android (31 Dec 2026)

`biometrics.authenticate` is bound on Android. `BiometricPrompt` reports to an
`AuthenticationCallback`, an abstract class jnigen cannot subclass, so
`dartvel build android` writes `DartvelBiometrics.java` beside the Context
provider for code that uses `DV.Platform.biometrics` (or a pubspec that
declares the `biometrics` permission). It shows the platform prompt
(`android.hardware.biometrics`, API 28; no AndroidX, no `FragmentActivity`)
over the Activity in front, accepts weak biometrics so a Samsung face counts as
well as a fingerprint, and keeps the answer for Dart to poll.

A pass answers `true`. Anything else throws `DVBiometricException`, whose
`DVBiometricFailure` says why: `cancelled`, `notEnrolled`, `unavailable`,
`lockedOut`, `lockedOutPermanently`, `failed`, `timedOut` or `unsupported`, each
with a plain sentence in `message`. `authenticate(reason: ...)` sets the
prompt's title on Android and the `localizedReason` on iOS.

Before this the binding was absent, the call threw "not registered", and Dartvel
Authenticator told a person with a working fingerprint that "the check did not
pass". Separately, the build declared `USE_BIOMETRIC` only for the deprecated
`DV.Biometrics` spelling, so from 3.50.11 an app using `DV.Platform.biometrics`
lost the permission and `canAuthenticate()` answered false. Both are fixed. The Java compiles against `android-35`; the prompt has not yet
been run on a device with an enrolled fingerprint or face.
