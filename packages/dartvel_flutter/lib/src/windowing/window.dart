import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui show Display;

import 'package:dartvel_core/dartvel.dart' show DVDiagnostics, DVInstanceLock, DVStartupProfile, dvKioskLocksWindows, DVKioskClearable, DVKioskEnforcement, DVKioskExitRequest, DVKioskExitResult, DVKioskPolicy, DVKioskReset, DVKioskResetReason, DVKioskRuntime, DVKioskSignal, DVKioskState, DVKioskTarget, DVTenants;
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../../dartvel_flutter.dart';

/// What a target can actually do with windows.
///
/// Read this to decide whether to *offer* an affordance. Never to decide
/// whether to call [DVWindowManager.open] — that always presents the route,
/// which is the whole point of a window being one.
class DVWindowingCapability {
  /// Whether a second OS-level window can exist at all.
  final bool multiWindow;

  /// Whether windows share one engine, so content can be handed over as the
  /// same Dart object tree rather than through the shared store.
  final bool sameEngine;

  /// Whether a tab can detach into a window by drag.
  final bool tearOut;

  /// Web only: in-page multi-view embedding for panels and workspace regions.
  final bool inPageViews;

  /// Whether the platform has native popup, tooltip and satellite kinds.
  ///
  /// Separate from [multiWindow] because a target can have second windows and
  /// no owned kinds -- web is exactly that. Opening a tooltip as a plain
  /// second window there puts a menu in a browser popup, which is worse than
  /// drawing it in the page.
  final bool ownedWindows;

  /// Whether the OS supports blocking every window of the application.
  final bool applicationModal;

  /// Whether more than one display is addressable.
  ///
  /// Unlike the others this changes while the process runs -- a display is
  /// plugged in or unplugged -- so it is read from the current display list
  /// rather than detected once at start. A workspace hides its "move to
  /// display" control on the strength of it.
  final bool displays;

  const DVWindowingCapability({
    this.multiWindow = false,
    this.sameEngine = false,
    this.tearOut = false,
    this.inPageViews = false,
    this.ownedWindows = false,
    this.applicationModal = false,
    this.displays = false,
    this.displayKiosk = false,
    this.spatial,
    this.spatialPanels = false,
  });

  /// What the target can do in space: null on every target that is not a
  /// headset or glasses. The one capability application code may branch on
  /// to decide whether to offer a spatial control.
  ///
  /// Opaque to the framework: it is whatever the registered
  /// [DVWindowSpaceBackend] reports as its `capability`.
  final Object? spatial;

  /// Whether the spatial target presents tabs as panels, so that tearing one
  /// out is possible (set by the backend).
  final bool spatialPanels;

  /// This capability with [spatial] in it.
  DVWindowingCapability withSpatial(Object? spatial, {bool panels = false}) => DVWindowingCapability(
        multiWindow: multiWindow,
        sameEngine: sameEngine,
        tearOut: tearOut,
        inPageViews: inPageViews,
        ownedWindows: ownedWindows,
        applicationModal: applicationModal,
        displays: displays,
        displayKiosk: displayKiosk,
        spatial: spatial,
        spatialPanels: panels,
      );

  /// Whether a window can own a display as a kiosk: pinned, fullscreen, its
  /// policy running. True where real windows and display enumeration are
  /// both available; the pinning itself is what the OS honours, reported
  /// through the kiosk window's enforcement.
  final bool displayKiosk;

  /// What a desktop host reports once real windowing is available.
  ///
  /// A named thing rather than four booleans at a call site: the combination
  /// that means "desktop" is not obvious from the flags, and a test that spelt
  /// it out would go stale the day the combination changed.
  ///
  /// [displays] is deliberately not set here. It is the one capability that
  /// changes while the process runs, and it is read from the live display list
  /// -- freezing it into a fake would make a "move to display" control
  /// untestable.
  factory DVWindowingCapability.desktop() => const DVWindowingCapability(
        multiWindow: true,
        sameEngine: true,
        tearOut: true,
        ownedWindows: true,
      );

  /// This capability with [displays] recomputed from a display count.
  DVWindowingCapability withDisplayCount(int count) => DVWindowingCapability(
        multiWindow: multiWindow,
        sameEngine: sameEngine,
        // Tearing a tab out of a workspace on a headset yields a panel.
        tearOut: tearOut || spatialPanels,
        inPageViews: inPageViews,
        ownedWindows: ownedWindows,
        applicationModal: applicationModal,
        // Gated on multiWindow for the same reason displayKiosk is: a second
        // display is only addressable if something can be put on it. A
        // terminal build can still enumerate the monitors plugged into the
        // machine, and a workspace reading a bare count would have offered a
        // "move to display" control with nowhere to move anything to.
        //
        // Displays do not exist in space: a headset reports none, and no
        // display can be owned by a kiosk there.
        displays: spatial == null && multiWindow && count > 1,
        // Kept when declared: a test or a host that said a display can be
        // pinned is not overruled by a count read before enumeration ran.
        displayKiosk: spatial == null && (displayKiosk || (multiWindow && count > 1)),
        spatial: spatial,
        spatialPanels: spatialPanels,
      );

  /// The capability of the running target.
  ///
  /// Desktop reports `multiWindow` only when the `window.open` binding is
  /// registered: Flutter's desktop windowing is experimental and behind a
  /// flag, so claiming the capability before the binding exists would be a
  /// promise the next call breaks.
  static DVWindowingCapability detect({
    required bool isDesktop,
    required bool isWeb,
    required bool isAndroid,
    required bool isTablet,
    required bool isIOS,
    required bool hasNativeWindowBinding,
    bool kioskLocked = false,
    bool enabledByConfig = true,
    bool isTerminal = false,
    bool? webInPageViews,
    bool? webOpenInNewWindow,
    bool? androidFreeform,
  }) {
    if (!enabledByConfig || kioskLocked) return const DVWindowingCapability();
    // A terminal has no window server, which is the whole reason an
    // application renders into one. Every branch below reports what the
    // operating system could do for a windowed process, and a terminal build
    // is not one -- on the machine this matters most, a host reached over
    // ssh, there is one pty and nothing to spawn into. So open() navigates
    // and says why (DV-WINDOW-001), exactly as it does on a phone.
    //
    // This is checked before the platform branches rather than inside them
    // because the platform is still Linux, macOS or Windows: without it, a
    // terminal build with the window binding registered would have asked the
    // OS for a second window from a process that has no display.
    if (isTerminal) return const DVWindowingCapability();
    if (isDesktop) {
      return DVWindowingCapability(
        multiWindow: hasNativeWindowBinding,
        sameEngine: hasNativeWindowBinding,
        tearOut: hasNativeWindowBinding,
        ownedWindows: hasNativeWindowBinding,
      );
    }
    if (isWeb) {
      // Tear-out by drag is false: a drag ending on the desktop cannot open a
      // popup, because the call is no longer attributed to a user gesture.
      // Web gets the explicit affordance instead.
      //
      // The two declarations narrow this and cannot widen it: both were in
      // the specification and read by nothing, so a project that wrote
      // openInNewWindow: false still reported multiWindow, still offered the
      // control, and still opened a browser window when somebody pressed it.
      // Null is "not declared", which is the platform's own answer.
      return DVWindowingCapability(
        multiWindow: webOpenInNewWindow ?? true,
        sameEngine: false,
        tearOut: false,
        inPageViews: webInPageViews ?? true,
      );
    }
    if (isAndroid) {
      // freeform: auto is the default and means the platform decides, which
      // is what declaring nothing already did. false is the project saying it
      // does not want a second OS window, so windows become stacked routes --
      // freeform is what makes a genuinely separate window on Android, and
      // withdrawing it withdraws the capability rather than degrading a call
      // that already reported it could work.
      return DVWindowingCapability(multiWindow: androidFreeform ?? true);
    }
    // iPadOS scenes; an iPhone has no second scene to give.
    if (isIOS && isTablet) {
      return const DVWindowingCapability(multiWindow: true, tearOut: true);
    }
    return const DVWindowingCapability();
  }
}

/// What a project declared under `dartvel.windowing`.
///
/// Three settings the specification documents and the build read none of:
/// `web.inPageViews`, `web.openInNewWindow` and `android.freeform`. A project
/// that wrote `openInNewWindow: false` still reported multiWindow on web,
/// still offered the control, and still opened a browser window when somebody
/// pressed it.
///
/// Null means the project said nothing, which is the platform's own answer.
/// Not false: a default of false would withdraw windowing from every
/// application that never wrote the block.
///
/// A declaration narrows and never widens. It is permission to do less, so a
/// phone cannot be given a second window by writing one down -- a capability
/// that lied in that direction would be worse than one that ignored the
/// setting, because a caller would offer a control and the call behind it
/// would degrade.
class DVWindowingDeclaration {
  const DVWindowingDeclaration({
    this.enabled,
    this.webInPageViews,
    this.webOpenInNewWindow,
    this.androidFreeform,
  });

  /// `dartvel.windowing.enabled`. False withdraws windows from every target,
  /// and `open()` says so (`DV-WINDOW-005`) rather than reporting the target
  /// as incapable -- the project turned them off, which is a different thing
  /// to act on from a phone that never had them.
  final bool? enabled;

  /// `dartvel.windowing.web.inPageViews`.
  final bool? webInPageViews;

  /// `dartvel.windowing.web.openInNewWindow`.
  final bool? webOpenInNewWindow;

  /// `dartvel.windowing.android.freeform`, where `auto` is null.
  final bool? androidFreeform;
}

/// What kind of surface was asked for.
enum DVWindowKind {
  regular,
  dialog,
  popup,
  tooltip,
  satellite,
  kiosk,

  /// A bounded 3D region in space showing a scene page. Where it cannot be
  /// presented, the scene as a viewport in a page (`DV-WINDOW-014`).
  volume,

  /// A scene surrounding the user, passthrough or full. Exclusive, and owned
  /// by the window that opened it. Where it cannot be presented, a
  /// fullscreen scene page (`DV-WINDOW-015`).
  immersive,
}

extension DVWindowKindX on DVWindowKind {
  /// Whether this kind counts towards the exit policy and can be `main`.
  ///
  /// Owned kinds -- dialog, popup, tooltip, satellite -- do not. One of them
  /// anchoring restore would put a restored workspace inside a dialog, and a
  /// lingering tooltip would hold an application open with nothing on screen.
  ///
  /// The specification says "regular or kiosk".
  bool get countsAsPrincipal => this == DVWindowKind.regular || this == DVWindowKind.kiosk;

  /// Whether this kind belongs to another window.
  ///
  /// A volume coexists with the windows around it and belongs to none; an
  /// immersive space belongs to the window that opened it.
  bool get isOwned =>
      this != DVWindowKind.regular && this != DVWindowKind.kiosk && this != DVWindowKind.volume;

  /// Whether this kind is presented in space where the target can.
  bool get isSpatial => this == DVWindowKind.volume || this == DVWindowKind.immersive;

  /// What this kind blocks when nothing is asked for.
  DVWindowModality get defaultModality => this == DVWindowKind.dialog
      ? DVWindowModality.window
      : DVWindowModality.none;
}

/// How content crosses from one window to another.
///
/// Not a setting: it follows from whether the target's windows share an
/// engine, and it is worth naming because the two are very different promises
/// and look identical on screen for the first half-second.
enum DVWindowHandover {
  /// One engine, one widget tree, one isolate. Content moved between windows
  /// is the same Dart object tree, so signals, controllers, in-flight requests
  /// and scroll positions survive because nothing was rebuilt.
  sameEngine,

  /// Separate engines. Nothing can be handed over; the receiving window opens
  /// the route and builds it from scratch, and only what was written to
  /// `DV.Window.shared` crosses.
  shared,
}

/// What a window blocks while it is open.
enum DVWindowModality {
  /// Blocks nothing.
  none,

  /// Blocks input to the owner only. The default for a dialog.
  window,

  /// Blocks every window of the application, where the OS can.
  application,
}

/// When closing a window ends the process.
enum DVWindowExitPolicy {
  /// The last regular window closing ends it. The desktop default.
  lastWindow,

  /// `main` closing ends it, whatever else is open.
  mainWindow,

  /// Nothing on a window close ends it -- tray-resident applications.
  explicit,
}

/// How the request was actually presented.
///
/// `volume` and `immersive` are presentations in space, reached only where
/// the XR runtime presented the request there.
enum DVWindowPresentation { window, page, dialog, overlay, volume, immersive }

/// Why a request was presented as something other than a window.
enum DVWindowDegradation {
  none,
  capabilityUnsupported,
  kioskLocked,
  gestureRequired,
  platformRefused,
  bindingRefused,
  disabledByConfig,

  /// A kiosk window whose display is not connected: presented in place,
  /// fullscreen, with its policy still running (DV-WINDOW-010).
  displayUnavailable,

  /// A `display:` hint that matched no connected display. The window opened
  /// and the OS placed it, exactly as if no hint had been given -- never on
  /// another display of the framework's choosing (DV-WINDOW-013).
  displayHintUnmatched,

  restoredRouteUnresolvable,
  ownerClosed,
  modalityReduced,
}

extension DVWindowDegradationX on DVWindowDegradation {
  /// The stable diagnostic code, or null when nothing degraded.
  ///
  /// Codes never change meaning between releases; `dartvel explain` reads
  /// them.
  String? get code => switch (this) {
        DVWindowDegradation.none => null,
        DVWindowDegradation.capabilityUnsupported => 'DV-WINDOW-001',
        DVWindowDegradation.kioskLocked => 'DV-WINDOW-002',
        DVWindowDegradation.gestureRequired => 'DV-WINDOW-003',
        DVWindowDegradation.platformRefused => 'DV-WINDOW-004',
        DVWindowDegradation.bindingRefused => 'DV-WINDOW-006',
        DVWindowDegradation.disabledByConfig => 'DV-WINDOW-005',
        DVWindowDegradation.displayUnavailable => 'DV-WINDOW-010',
        DVWindowDegradation.displayHintUnmatched => 'DV-WINDOW-013',
        DVWindowDegradation.restoredRouteUnresolvable => 'DV-WINDOW-009',
        DVWindowDegradation.ownerClosed => 'DV-WINDOW-007',
        DVWindowDegradation.modalityReduced => 'DV-WINDOW-008',
      };

  /// The level the specification assigns this code.
  ///
  /// Read from the registry rather than restated here. It used to be a second
  /// hand-written switch, and a second copy of a published contract drifts:
  /// this one had DV-WINDOW-006 at `warning` while the specification had it at
  /// `error`, and nothing compared them.
  ///
  /// Calibrated to whether the developer can act on it. A phone has no windows
  /// and the fallback is intended, so warning on every call would train people
  /// to ignore the channel.
  String get level =>
      code == null ? 'debug' : DVDiagnostics.find(code!)?.level ?? 'warning';

  /// What happened, in the specification's own words.
  String get reason => code == null
      ? 'a window was created'
      : DVDiagnostics.find(code!)?.reason ?? 'the window request degraded';
}

/// The lifecycle of a window, as a read-only signal the runtime owns.
enum DVWindowLifecycle {
  requested,
  creating,
  created,
  ready,
  active,
  inactive,
  minimized,
  maximized,
  fullscreen,
  closing,
  closed,
  failed,
}

class DVWindowOptions {
  final Size? size;
  final BoxConstraints? constraints;
  final String? title;
  final DVWindowKind kind;

  /// Opening a route a window already shows focuses that window. Pass true
  /// for a deliberate second window on the same route.
  final bool duplicate;

  /// Which display to open on.
  ///
  /// Which display, never where on it: the OS places the window, and an
  /// application that positioned windows by coordinate would be wrong the
  /// moment a monitor was rearranged.
  final DVDisplayHint? display;

  /// The window this one belongs to.
  ///
  /// Required for the owned kinds. An owned window cannot outlive its owner,
  /// so it has to have one.
  final DVWindow? owner;

  /// What this window blocks while open. Null takes the kind's default.
  final DVWindowModality? modality;

  /// Whether this request came from the OS rather than from the application.
  ///
  /// Named `isExternal` on the instance so the const value below can be
  /// `DVWindowOptions.external`, which is what the specification writes at a
  /// call site and the only one of the two names anybody types.
  final bool isExternal;

  /// For [DVWindowKind.kiosk]: the declared policy the window obeys.
  final DVWindowKiosk? kiosk;

  /// For [DVWindowKind.volume] and [DVWindowKind.immersive]: what the
  /// registered [DVWindowSpaceBackend] understands (a volume's size, an
  /// immersion level, comfort options). The framework hands it over
  /// uninterpreted.
  final Object? space;

  /// Whether the window takes keyboard focus when it opens and when it is
  /// clicked. False for a secondary output -- a projector, a stage display, a
  /// confidence monitor -- that shows what the operator's window drives and
  /// must never take a keystroke meant for it.
  ///
  /// Honoured on Linux (the window never accepts input focus and is not
  /// focused when it is shown). Where the platform cannot promise it, the
  /// window still opens and `DV-WINDOW-016` is on its `codes`.
  final bool takesFocus;

  const DVWindowOptions({
    this.size,
    this.constraints,
    this.title,
    this.kind = DVWindowKind.regular,
    this.duplicate = false,
    this.display,
    this.owner,
    this.modality,
    this.isExternal = false,
    this.kiosk,
    this.space,
    this.takesFocus = true,
  });

  /// An OS-delivered open request.
  ///
  /// The contract routes a deep link, a file association and a second launch
  /// through the same idempotent open() as everything else, so a link to an
  /// order already on screen focuses that window rather than opening another.
  static const DVWindowOptions external = DVWindowOptions(isExternal: true);
}

/// A window, real or virtual.
///
/// The same handle either way: `close()` closes a window or pops a route, and
/// [DVWindowManager.all] lists both, so a tab strip or a close-all command is
/// written once and works on a phone.
class DVWindow {
  final DVRouteTarget route;
  final DVWindowKind kind;
  final DVWindowPresentation presentation;
  final DVWindowDegradation degradation;

  /// The native handle, when one exists.
  final String? nativeId;

  /// The window this one belongs to, for an owned kind that got a live owner.
  final DVWindow? owner;

  /// What this window blocks while it is open.
  final DVWindowModality modality;

  /// Whether the OS handed this route over rather than the application asking.
  ///
  /// A deep link, a file association, a `dartvel://` URL, a second launch of a
  /// single-instance application. A route the user navigated to and a route
  /// the OS delivered are not the same event, and a policy or an analytic that
  /// cannot tell them apart reports every deep link as navigation.
  final bool external;

  DVWindow({
    required this.route,
    required this.kind,
    required this.presentation,
    this.degradation = DVWindowDegradation.none,
    this.nativeId,
    this.owner,
    this.modality = DVWindowModality.none,
    this.external = false,
  });

  /// The DV-WINDOW codes this window has reported, in order: what was
  /// degraded, refused or placed elsewhere, readable after the fact.
  final List<String> codes = <String>[];

  /// The kiosk this window is, or null for an ordinary window.
  DVWindowKioskHandle? kiosk;

  /// The session presenting this window in space, for a volume or immersive
  /// space that got one. Ends when the window closes.
  DVWindowSpaceSession? spatial;

  void _code(String code, String detail) {
    codes.add(code);
    unawaited(_logCode(code, detail));
  }

  Future<void> _logCode(String code, String detail) async {
    try {
      DV.log('$code  $detail', level: .debug, tag: 'dartvel.windowing', context: <String, Object>{'route': route.path});
    } catch (_) {
      // Logging is not what the window is for.
    }
  }

  final ValueNotifier<DVWindowLifecycle> _lifecycle =
      ValueNotifier<DVWindowLifecycle>(DVWindowLifecycle.requested);

  /// Observed, never assigned: the runtime owns transitions.
  ValueListenable<DVWindowLifecycle> get lifecycle => _lifecycle;

  /// True when the route was navigated rather than windowed.
  bool get isVirtual => presentation != DVWindowPresentation.window;

  void setLifecycle(DVWindowLifecycle value) => _lifecycle.value = value;

  /// A no-op on a virtual window, logged rather than vanishing.
  Future<void> setSize(Size size) async {
    if (isVirtual) {
      await _logIgnored('setSize');
      return;
    }
    await DVNativeBridge.require<bool>('window.setSize', <String, Object?>{
      'id': nativeId,
      'width': size.width,
      'height': size.height,
    });
  }

  /// Puts this window fullscreen, or takes it out, and answers whether the
  /// platform did it.
  ///
  /// [on] names the display to fill; a projector output passes
  /// `DVDisplayHint.secondary` or the display it was opened on. A hint that
  /// matches no display is **refused**, never "fullscreen wherever the window
  /// is": that puts the output on the operator's own screen in front of the
  /// room, and looks as if it worked.
  ///
  /// A virtual window, or a target without the `window.setFullscreen`
  /// binding, answers false rather than throwing, as every window call does.
  Future<bool> setFullscreen(bool fullscreen, {DVDisplayHint? on}) async {
    if (isVirtual) {
      await _logIgnored('setFullscreen');
      return false;
    }
    if (!DVNativeBridge.isRegistered('window.setFullscreen')) return false;

    String? displayId;
    if (fullscreen && on != null) {
      final List<DVDisplay> displays =
          await DV.Platform.window.refreshDisplays();
      final DVDisplay? display = DVDisplays.resolve(displays, on).display;
      if (display == null) {
        _code('DV-WINDOW-013', 'setFullscreen refused: $on matched no display');
        return false;
      }
      displayId = display.id;
    }

    final bool done = await DVNativeBridge.invoke<bool>(
          'window.setFullscreen',
          <String, Object?>{
            'id': nativeId,
            'fullscreen': fullscreen,
            'displayId': ?displayId,
          },
        ) ??
        false;
    if (done) {
      _lifecycle.value =
          fullscreen ? DVWindowLifecycle.fullscreen : DVWindowLifecycle.active;
    }
    return done;
  }

  final List<DVDisplayPin> _pins = <DVDisplayPin>[];

  /// Moves this window onto the display [hint] names and leaves it as large as
  /// it was. False for a virtual window, a hint that matches no display, or a
  /// target that cannot place windows.
  Future<bool> moveTo(DVDisplayHint hint) async {
    if (isVirtual) {
      await _logIgnored('moveTo');
      return false;
    }
    if (!DVNativeBridge.isRegistered('window.moveTo')) return false;
    final List<DVDisplay> displays = await DV.Platform.window.refreshDisplays();
    final DVDisplay? display = DVDisplays.resolve(displays, hint).display;
    if (display == null) {
      _code('DV-WINDOW-013', 'moveTo refused: $hint matched no display');
      return false;
    }
    return await DVNativeBridge.invoke<bool>(
          'window.moveTo',
          <String, Object?>{'id': nativeId, 'displayId': display.id},
        ) ??
        false;
  }

  /// Where this window is on the virtual desktop, in physical pixels, and
  /// whether it is full screen, as the operating system reports it. Null for a
  /// virtual window or where the platform cannot say. What a test or a display
  /// settings page reads to see that a window really is where it was sent.
  Future<({Rect rect, bool fullscreen})?> nativeBounds() async {
    if (isVirtual || !DVNativeBridge.isRegistered('window.bounds')) return null;
    final Object? answer = await DVNativeBridge.invoke<Object?>(
      'window.bounds',
      <String, Object?>{'id': nativeId},
    );
    if (answer is! Map) return null;
    double number(String key) => (answer[key] as num?)?.toDouble() ?? 0;
    return (
      rect: Rect.fromLTWH(number('x'), number('y'), number('width'), number('height')),
      fullscreen: answer['fullscreen'] == true,
    );
  }

  /// Sends this window to the display [hint] names, full screen, and keeps it
  /// there: plugged in later, it goes there when the display appears; unplugged,
  /// the window leaves full screen and moves to the primary display (so the
  /// output is never stranded on a screen that is not there); plugged back in,
  /// it goes back. Checked every [watch].
  ///
  /// A hint that names no display now is not a failure: the pin waits. It never
  /// puts the window full screen on some other display instead.
  ///
  /// The pin is disposed with the window.
  DVDisplayPin pinToDisplay(
    DVDisplayHint hint, {
    Duration watch = const Duration(seconds: 2),
  }) {
    final DVDisplayPin pin = DVDisplayPin(
      _WindowPinTarget(this),
      hint,
      read: DV.Platform.window.refreshDisplays,
      watch: watch,
    );
    _pins.add(pin);
    return pin;
  }


  /// Maps to the page title on a virtual window, which is the closest true
  /// equivalent rather than a discard.
  Future<void> setTitle(String title) async {
    await DVNativeBridge.invoke<bool>('window.setTitle', <String, Object?>{
      'id': nativeId,
      'title': title,
    });
  }

  Future<void> close() async {
    // Pinned: a kiosk window closes only through kiosk.exit satisfying the
    // policy's exit method, or with the application. A user close is
    // refused and said so at debug, as the spec has it.
    final DVWindowKioskHandle? pinned = kiosk;
    if (pinned != null && !pinned.exited) {
      _code('DV-WINDOW-012', 'close refused on a pinned kiosk window');
      return;
    }
    _lifecycle.value = DVWindowLifecycle.closing;
    for (final DVDisplayPin pin in _pins) {
      pin.dispose();
    }
    _pins.clear();

    // Owned windows go first, and in reverse open order: the last opened is
    // closest to the user, so a palette disappearing before the dialog sitting
    // on top of it would flash the wrong thing. An owned window cannot outlive
    // its owner.
    final List<DVWindow> ownedWindows = DVWindowManager.ownedBy(this);
    if (ownedWindows.isNotEmpty) {
      final int started = DVWindowManager.performance.mark();
      for (final DVWindow owned in ownedWindows.reversed) {
        await owned.close();
      }
      DVWindowManager.performance.recordOwnedCloseFrom(
        started,
        owner: route.path,
        owned: ownedWindows.length,
      );
    }
    // A space ends with the window that owns it: the camera and tracking stop
    // before the window is gone, never after.
    await spatial?.close();
    // A browser window closes through the handle the page opened it with: a
    // browser lets a page close only a window that page opened, and the
    // `window.close` binding it would otherwise ask for does not exist there.
    // False when this is not one, so every other target is unaffected.
    if (!isVirtual && !dvCloseBrowserWindow(nativeId)) {
      await DVNativeBridge.invoke<bool>(
        'window.close',
        <String, Object?>{'id': nativeId},
      );
    }
    _lifecycle.value = DVWindowLifecycle.closed;
    DVWindowManager.forget(this);
  }

  Future<void> _logIgnored(String call) async {
    try {
      await _emitIgnored(call);
    } catch (_) {
      // A call that does nothing must not start failing because telemetry is
      // unconfigured; see DVWindowManager._report.
    }
  }

  Future<void> _emitIgnored(String call) async => DV.log(
        'DV-WINDOW-001  $call ignored on a virtual window.',
        level: .debug,
        tag: 'dartvel.windowing',
        context: <String, Object>{
          'route': route.path,
          'presentation': presentation.name,
          'call': call,
        },
      );
}

/// The window manager.
///
/// `DV.Platform.window` and its `DV.Window` alias resolve here. The
/// current-window members it already had — `setTitle`, `persistState`,
/// `restoreState` — remain, now as sugar over [current].
class DVWindowManager {
  final DVPlatform _platform;
  const DVWindowManager(this._platform);

  static final List<DVWindow> _windows = <DVWindow>[];
  static final ValueNotifier<List<DVWindow>> _all =
      ValueNotifier<List<DVWindow>>(<DVWindow>[]);

  /// When a window close ends the process.
  ///
  /// A no-op on targets with no process to exit in this sense -- web, Android
  /// tasks, iPadOS scenes -- where nothing reads [shouldExit].
  static DVWindowExitPolicy exitPolicy = DVWindowExitPolicy.lastWindow;

  /// Whether the user closing the main window hides it rather than closing
  /// it. The desktop bindings ask this from their close hook -- GTK's
  /// delete-event, WM_CLOSE, windowShouldClose: -- so a tray-resident
  /// application (`exitPolicy: explicit`) keeps running with its window
  /// hidden, and [DVWindowManager.show] brings it back.
  static bool get closeHidesWindow => exitPolicy == DVWindowExitPolicy.explicit;

  static final ValueNotifier<DVWindow?> _main =
      ValueNotifier<DVWindow?>(null);
  static final ValueNotifier<bool> _shouldExit = ValueNotifier<bool>(false);

  static final ValueNotifier<List<DVDisplay>> _displays =
      ValueNotifier<List<DVDisplay>>(const <DVDisplay>[]);

  /// A device profile's `displays:` map: a name against the position it names.
  ///
  /// The shape the specification fixes, `displays: { Customer: { index: 1 } }`.
  /// Kiosk deployments address displays by role -- `byName('Customer')` -- and
  /// the OS name is whatever the panel's EDID says.
  ///
  /// Nothing populates this from configuration yet; a device profile's
  /// displays are not carried into the generated client. Until they are, an
  /// application that wants profile names sets this itself.
  static Map<String, int> displayProfile = const <String, int>{};

  /// The routes this application actually has, for validating a restored
  /// workspace.
  ///
  /// Empty means "not known", and restore then keeps everything it stored:
  /// nothing has told the runtime which routes exist, so dropping tabs on a
  /// guess would lose a workspace. The generated router is what fills this.
  static Set<String> knownRoutes = const <String>{};

  /// Overridden capability, for tests and for configuration that disables
  /// windowing. Null means detect from the running target.
  static DVWindowingCapability? _capabilityOverride;

  static set capabilityOverride(DVWindowingCapability? value) {
    _capabilityOverride = value;
  }

  static DVWindowSpaceBackend? _spaceBackend;

  /// Registers what presents volumes and immersive spaces in space. A package
  /// that brings a spatial runtime calls this once at startup.
  static void registerSpaceBackend(DVWindowSpaceBackend backend) {
    _spaceBackend = backend;
  }

  /// Removes the registered space backend, if any.
  static void unregisterSpaceBackend() {
    _spaceBackend = null;
  }

  /// The registered space backend, or null.
  static DVWindowSpaceBackend? get spaceBackend => _spaceBackend;

  /// How a browser window is opened, on the web.
  ///
  /// A seam rather than a direct call, so the two answers a browser gives --
  /// it opened, it refused -- can both be exercised without a browser. Off
  /// the web the default reports [DVBrowserWindowOutcome.notWeb] and open()
  /// carries on down the native path.
  static DVBrowserWindowOpener browserWindowOpener = dvOpenBrowserWindow;

  /// Clears every window and any override. Tests use this so one test cannot
  /// see another's windows.
  static void reset() {
    performance = DVWindowPerformance();
    _windows.clear();
    _all.value = <DVWindow>[];
    _kioskOwners.clear();
    _displays.value = const <DVDisplay>[];
    displayProfile = const <String, int>{};
    knownRoutes = const <String>{};
    _main.value = null;
    _shouldExit.value = false;
    exitPolicy = DVWindowExitPolicy.lastWindow;
    _capabilityOverride = null;
    browserWindowOpener = dvOpenBrowserWindow;
    _shared = null;
    _spaceBackend?.reset();
  }

  /// What the windowing layer measures. See [DVWindowPerformance].
  static DVWindowPerformance get performance => DVWindowPerformance.current;
  static set performance(DVWindowPerformance value) {
    DVWindowPerformance.current = value;
  }

  /// The windows [owner] owns, in the order they were opened.
  static List<DVWindow> ownedBy(DVWindow owner) => <DVWindow>[
        for (final DVWindow window in _windows)
          if (identical(window.owner, owner)) window,
      ];

  static void forget(DVWindow window) {
    final bool wasMain = identical(_main.value, window);
    _windows.remove(window);
    _kioskOwners.removeWhere((String _, DVWindow w) => identical(w, window));
    window.kiosk?._runtime.stop();
    _all.value = List<DVWindow>.unmodifiable(_windows);

    // Promotion before the exit decision: under exit: mainWindow the answer
    // depends on whether the window that closed was main, and after promotion
    // it no longer is.
    if (wasMain) _promoteMain();

    final bool exits = switch (exitPolicy) {
      DVWindowExitPolicy.explicit => false,
      DVWindowExitPolicy.mainWindow => wasMain,
      DVWindowExitPolicy.lastWindow =>
        !_windows.any((DVWindow w) => w.kind.countsAsPrincipal),
    };
    // Latched, not recomputed. Under mainWindow, closing main decides the
    // process should end, and a stray window closing afterwards would compute
    // false and cancel an exit the embedder had not got round to acting on --
    // so nothing would ever exit. Only opening a window clears it, because
    // then there is something on screen again.
    if (exits) _shouldExit.value = true;
  }

  /// The oldest remaining principal window, or none.
  static void _promoteMain() {
    for (final DVWindow window in _windows) {
      if (window.kind.countsAsPrincipal) {
        _main.value = window;
        return;
      }
    }
    _main.value = null;
  }

  /// Every window, virtual ones included.
  ValueListenable<List<DVWindow>> get all => _all;

  /// Display id to the kiosk window that owns it, for the window's life.
  static final Map<String, DVWindow> _kioskOwners = <String, DVWindow>{};

  /// The kiosk window owning [displayId], if any.
  DVWindow? kioskOwnerOf(String displayId) => _kioskOwners[displayId];

  /// Writes what is open to [path] now and on every change, with [app] and
  /// the time, for `dartvel inspect windows` to read while it is fresh.
  /// Returns what stops it.
  void Function() publishLiveWindows(String path, {required String app}) {
    void write() {
      final List<DVWindow> windows = _all.value;
      final String json = const JsonEncoder.withIndent('  ').convert(<String, Object?>{
        'app': app,
        'at': DateTime.now().toUtc().toIso8601String(),
        'windows': <Map<String, Object?>>[
          for (final DVWindow w in windows)
            <String, Object?>{
              'route': w.route.path,
              'kind': w.kind.name,
              'presentation': w.presentation.name,
              if (w.nativeId != null) 'nativeId': w.nativeId,
              'external': w.external,
            },
        ],
        'performance': performance.toJson(),
        // What startup took, phase by phase. A kiosk that takes eleven
        // seconds to show its first screen is a fault somebody has to
        // answer for, and this is where the answer is.
        'startup': DVStartupProfile.current.toJson(),
      });
      try {
        final File file = File(path);
        file.parent.createSync(recursive: true);
        file.writeAsStringSync(json, flush: true);
      } on FileSystemException {
        // A runtime directory that vanished is not the app's problem.
      }
    }

    write();
    _all.addListener(write);
    // And on every startup phase. The first frame is marked after the
    // application is up, which is after this has already written what it
    // had; without this the published profile stops one phase short of the
    // only one whoever was waiting actually saw.
    DVStartupProfile.current.addListener(write);
    return () {
      _all.removeListener(write);
      DVStartupProfile.current.removeListener(write);
    };
  }

  /// The window this code is running in.
  DVWindow? get current => _windows.isEmpty ? null : _windows.first;

  /// The main window: the first principal window opened, and the anchor for
  /// restore and for deep links with no target.
  ///
  /// Signal-backed because it is promoted. Code that read it once would keep a
  /// handle to a closed window.
  ValueListenable<DVWindow?> get main => _main;

  /// Whether the last window close means the process should end.
  ///
  /// A signal rather than a call to exit: whether and how to end a process is
  /// the embedder's business, and on targets with no process to exit in this
  /// sense nothing reads it.
  ValueListenable<bool> get shouldExit => _shouldExit;

  /// Every display the application knows of.
  ///
  /// Empty until [refreshDisplays] has run: enumeration touches a native
  /// binding, so it is not done in a getter.
  ValueListenable<List<DVDisplay>> get displays => _displays;

  /// Re-reads the display list and publishes it to [displays].
  ///
  /// Prefers the `window.displays` native binding, which reports what the OS
  /// knows -- layout origins, panel names, which display is primary. Without
  /// it, Flutter's own `PlatformDispatcher.displays` still gives size, pixel
  /// ratio and refresh rate for every display, and unlike the desktop
  /// windowing API it is stable rather than behind an experimental flag. What
  /// it cannot give is where the displays sit relative to each other, which
  /// [DVDisplay.hasLayout] reports rather than invents.
  ///
  /// Never throws. Failing to enumerate displays should cost the display list,
  /// not the launch.
  Future<List<DVDisplay>> refreshDisplays() async {
    List<DVDisplay> found = const <DVDisplay>[];
    try {
      final Object? payload = DVNativeBridge.isRegistered('window.displays')
          ? await DVNativeBridge.invoke<Object?>('window.displays')
          : _flutterDisplays();
      found = DVDisplays.decode(payload, profile: displayProfile);
    } on Object {
      found = const <DVDisplay>[];
    }
    _displays.value = List<DVDisplay>.unmodifiable(found);
    return _displays.value;
  }

  /// Flutter's display list, as the same payload shape a binding returns.
  ///
  /// No `left`/`top`: Flutter reports no layout origin, and the decoder marks
  /// the difference rather than defaulting every display to the same corner.
  static List<Object?> _flutterDisplays() => <Object?>[
        for (final ui.Display display
            in WidgetsBinding.instance.platformDispatcher.displays)
          <String, Object?>{
            'id': '${display.id}',
            'width': display.size.width,
            'height': display.size.height,
            'devicePixelRatio': display.devicePixelRatio,
            'refreshRate': display.refreshRate,
          },
      ];

  DVWindowingCapability get capability {
    final DVWindowingCapability detected = _detectCapability();
    return (detected.spatial == null ? detected.withSpatial(_spaceBackend?.capability, panels: _spaceBackend?.panels ?? false) : detected)
        .withDisplayCount(_displays.value.length);
  }

  /// The best a move between two windows can do on this target.
  ///
  /// Read it to decide what to promise, never whether to offer the move: a
  /// workspace still moves a tab between two panes of one window on a target
  /// that has no second window at all.
  DVWindowHandover get handover => capability.sameEngine
      ? DVWindowHandover.sameEngine
      : DVWindowHandover.shared;

  DVWindowingCapability _detectCapability() =>
      _capabilityOverride ??
      DVWindowingCapability.detect(
        isDesktop: _platform.isLinux || _platform.isMacOS || _platform.isWindows,
        isWeb: _platform.isWeb,
        isAndroid: _platform.isAndroid,
        isTablet: _platform.type == 'tablet',
        isIOS: _platform.isIOS,
        isTerminal: _platform.surface == DVRenderSurface.terminal,
        hasNativeWindowBinding: DVNativeBridge.isRegistered('window.open'),
        // The two reasons a capability is empty while the target itself is
        // able: the project withdrew windows, or a device-scope kiosk holds
        // the surface. Passed here so the capability tells the truth, and
        // read again in open() so the degradation can name which it was.
        enabledByConfig: _declared.enabled ?? true,
        kioskLocked: dvKioskLocksWindows,
        webInPageViews: _declared.webInPageViews,
        webOpenInNewWindow: _declared.webOpenInNewWindow,
        androidFreeform: _declared.androidFreeform,
      );

  static DVWindowSharedStore? _shared;

  /// Cross-window view state. One API on every platform; what varies is
  /// whether the OS delivers the notification or a shared isolate does.
  static DVWindowSharedStore get shared =>
      _shared ??= DVWindowSharedStore();

  /// Replaces the store, for tests and for targets that register a
  /// preference-backed backend.
  static void useSharedStore(DVWindowSharedStore store) {
    _shared = store;
  }

  static DVWindowingDeclaration _declared = const DVWindowingDeclaration();

  /// What the project declared under `dartvel.windowing`, from the generated
  /// runtime.
  ///
  /// Set rather than read from a config file here: the runtime has no pubspec
  /// at hand, and the generator already reads that section for the shared
  /// store. Same hook shape as [useSharedStore] for the same reason.
  static void useWindowingDeclaration(DVWindowingDeclaration declaration) {
    _declared = declaration;
  }

  /// Test-only: forgets any declaration.
  static void resetWindowingDeclaration() {
    _declared = const DVWindowingDeclaration();
  }

  /// Opens whatever a second launch asked for, and clears the queue.
  ///
  /// The single-instance lock refuses the second process and queues the route
  /// it was launched with; this is the other half. Without it the queue filled
  /// and was never read, so a deep link, a file association or a second launch
  /// reached a process that then exited and the running application never
  /// heard about it.
  ///
  /// Goes through the same [open] as everything else, so it is idempotent by
  /// URL: a link to an order already on screen focuses that window rather than
  /// opening a second one.
  ///
  /// Returns how many routes were opened. Only the primary instance has a
  /// queue to drain -- a secondary that drained would swallow the route it
  /// just asked for -- so calling this on one is a no-op rather than an error.
  Future<int> drainExternalOpens(DVInstanceLock lock) async {
    var opened = 0;
    for (final String route in lock.takePending()) {
      // Written by another process, so it is not trusted input. Opening
      // whatever it says would let a second launch name any route at all.
      final String path = route.trim();
      if (path.isEmpty || !path.startsWith('/')) continue;

      await open(DVRouteTarget(path), options: DVWindowOptions.external);
      opened += 1;
    }
    return opened;
  }

  Rect get bounds =>
      Offset.zero & Size(_platform.screenWidth, _platform.screenHeight);

  /// Opens [route] in a window, or presents it the way this target can.
  ///
  /// Never fails. Where a window cannot be created the route is navigated
  /// instead, and the reason is reported — a degradation nobody can see is
  /// the silent-ignoring the specification forbids.
  ///
  /// Idempotent by route: opening a route a window already shows returns that
  /// window rather than duplicating it, unless `options.duplicate` is set.
  Future<DVWindow> open(
    DVRouteTarget route, {
    DVWindowOptions options = const DVWindowOptions(),
  }) async {
    if (!options.duplicate) {
      for (final existing in _windows) {
        if (existing.route.path == route.path) return existing;
      }
    }
    if (options.kind.isSpatial) return _openSpatial(route, options);
    final int started = performance.mark();

    final cap = capability;
    DVWindowDegradation degradation = DVWindowDegradation.none;
    String? nativeId;

    // Resolved before the platform call, because the display id goes with it.
    // Enumerate first when a hint was given and nothing has yet, or the first
    // window of the process would always land on the primary display.
    DVDisplayResolution? display;
    if (options.display != null && cap.spatial != null) {
      // Displays do not exist in space: the hint is ignored, and said so, as
      // on any target with no matching display. Enumerating anyway would
      // find the headset's own panel and "match" it.
      display = const DVDisplayResolution(
        display: null,
        exact: false,
        degradation: DVWindowDegradation.displayHintUnmatched,
      );
    } else if (options.display != null) {
      if (_displays.value.isEmpty) await refreshDisplays();
      display = DVDisplays.resolve(_displays.value, options.display);
    }
    final List<String> codes = <String>[];
    // A kiosk-owned display is spoken for: another window asking for it is
    // placed on a different one, and told (DV-WINDOW-011).
    if (options.kind != DVWindowKind.kiosk && display?.display != null &&
        _kioskOwners.containsKey(display!.display!.id)) {
      final DVDisplay? elsewhere = _displays.value
          .where((DVDisplay d) => !_kioskOwners.containsKey(d.id))
          .fold<DVDisplay?>(null, (DVDisplay? best, DVDisplay d) => best == null || d.isPrimary ? d : best);
      display = DVDisplayResolution(display: elsewhere, exact: false, degradation: DVWindowDegradation.none);
      codes.add('DV-WINDOW-011');
    }
    // A kiosk window needs real windows, the capability to pin one to a
    // display, and its display present; anything less and it presents in
    // place, fullscreen, with its policy still running (DV-WINDOW-010).
    final bool kioskInPlace = options.kind == DVWindowKind.kiosk &&
        (!cap.multiWindow || !cap.displayKiosk || display?.display == null);

    // An owned kind naming an owner that has already closed is refused rather
    // than reparented. Adopting main would put a dialog on a window the user
    // was not working in, and block input there.
    final DVWindow? requestedOwner =
        options.kind.isOwned ? options.owner : null;
    final bool ownerGone = requestedOwner != null &&
        !_windows.contains(requestedOwner);

    // Application modality is honoured only where the OS can enforce it. A
    // fake application-modal that leaks input is worse than an honest
    // window-modal: the user finds the gap, and the thing meant to be blocked
    // happens anyway.
    DVWindowModality modality =
        options.modality ?? options.kind.defaultModality;
    final bool modalityReduced =
        modality == DVWindowModality.application && !cap.applicationModal;
    if (modalityReduced) modality = DVWindowModality.window;

    if (kioskInPlace) {
      degradation = DVWindowDegradation.displayUnavailable;
      codes.add('DV-WINDOW-010');
    } else if (ownerGone) {
      degradation = DVWindowDegradation.ownerClosed;
    } else if (options.kind.isOwned && !cap.ownedWindows) {
      // Its own in-place fallback rather than a plain second window: a menu
      // opening as a browser popup is worse than one drawn in the page.
      degradation = DVWindowDegradation.capabilityUnsupported;
    } else if (!cap.multiWindow) {
      // Which of the three, because they are three different things to act
      // on. Configuration first: `windowing.enabled: false` withdraws windows
      // everywhere, kiosk or not, and it is the project's own line to change.
      // Then a device-scope kiosk, which holds the surface for as long as it
      // runs. Anything else is the target simply not having windows.
      degradation = _declared.enabled == false
          ? DVWindowDegradation.disabledByConfig
          : dvKioskLocksWindows
              ? DVWindowDegradation.kioskLocked
              : DVWindowDegradation.capabilityUnsupported;
    } else if (!DVNativeBridge.isRegistered('window.open')) {
      // No binding is the ordinary state of one target: a browser has no
      // `window.open` binding and cannot have one. What it has is a popup,
      // which it opens inside a user gesture and refuses outside one. Asked
      // here, so the browser's own refusal is reported as itself
      // (DV-WINDOW-003) instead of as the integration defect below.
      final DVBrowserWindowResult browser = browserWindowOpener(
        route.path,
        title: options.title,
        width: options.size?.width,
        height: options.size?.height,
      );
      switch (browser.outcome) {
        case DVBrowserWindowOutcome.opened:
          nativeId = browser.id;
        case DVBrowserWindowOutcome.blocked:
          degradation = DVWindowDegradation.gestureRequired;
        case DVBrowserWindowOutcome.notWeb:
          // The capability was claimed and nothing is there to honour it.
          // That is an integration defect (DV-WINDOW-006, error), not the
          // platform declining -- the bridge would answer null for a missing
          // binding, and that read as an OS refusal.
          degradation = DVWindowDegradation.bindingRefused;
      }
    } else {
      try {
        nativeId = await DVNativeBridge.invoke<String>(
          'window.open',
          <String, Object?>{
            'route': route.path,
            'kind': options.kind.name,
            'title': options.title,
            'width': options.size?.width,
            'height': options.size?.height,
            if (display?.display != null) 'displayId': display!.display!.id,
          },
        );
        // Null is the binding's designed way of saying the platform said no:
        // a window limit, a denied task. An exception is not designed; it is
        // the binding breaking, and is reported as the bug it is.
        if (nativeId == null) {
          degradation = DVWindowDegradation.platformRefused;
        }
      } catch (_) {
        degradation = DVWindowDegradation.bindingRefused;
      }
    }

    // Only when nothing worse happened: a window that could not be created at
    // all is the more useful report, and "it opened on the wrong screen" would
    // be untrue as well as less severe.
    if (degradation == DVWindowDegradation.none && display?.exact == false) {
      degradation = display!.degradation;
    }
    // Quieter still than the display one: nothing was blocked that the
    // platform could have blocked.
    if (degradation == DVWindowDegradation.none && modalityReduced) {
      degradation = DVWindowDegradation.modalityReduced;
    }

    final presentation = kioskInPlace
        ? DVWindowPresentation.page
        : degradation == DVWindowDegradation.none ||
                degradation == DVWindowDegradation.displayHintUnmatched ||
                degradation == DVWindowDegradation.modalityReduced
            ? DVWindowPresentation.window
            : _presentationFor(options.kind);

    // A window that must not take focus, asked of the platform before the
    // window is listed (and so before its surface exists). Anything short of
    // a yes -- no binding, a refusal, a browser popup, which always comes to
    // the front -- is said on codes (DV-WINDOW-016), never assumed.
    if (!options.takesFocus && nativeId != null &&
        presentation == DVWindowPresentation.window) {
      bool kept = false;
      if (DVNativeBridge.isRegistered('window.setTakesFocus')) {
        try {
          kept = await DVNativeBridge.invoke<bool>(
                'window.setTakesFocus',
                <String, Object?>{'id': nativeId, 'takesFocus': false},
              ) ??
              false;
        } catch (_) {
          kept = false;
        }
      }
      if (!kept) codes.add('DV-WINDOW-016');
    }

    final window = DVWindow(
      route: route,
      kind: options.kind,
      presentation: presentation,
      degradation: degradation,
      nativeId: nativeId,
      owner: ownerGone ? null : requestedOwner,
      modality: modality,
      external: options.isExternal,
    );
    window.codes.addAll(codes);
    for (final String code in codes) {
      unawaited(window._logCode(code, switch (code) {
        'DV-WINDOW-011' => 'display ${options.display} is kiosk-owned; placed elsewhere',
        'DV-WINDOW-016' => 'takesFocus: false is not honoured here; the window may take focus',
        _ => 'kiosk window presented in place, fullscreen',
      }));
    }
    if (options.kind == DVWindowKind.kiosk) {
      final DVWindowKiosk? spec = options.kiosk;
      if (spec == null) {
        throw ArgumentError('A kiosk window needs DVWindowOptions.kiosk with its declared policy.');
      }
      window.kiosk = DVWindowKioskHandle._(window, spec.policy, target: kioskTargetHere(), name: spec.name);
      await window.kiosk!._runtime.resume();
      if (!kioskInPlace && display?.display != null) {
        _kioskOwners[display!.display!.id] = window;
      }
    }
    _windows.add(window);
    _all.value = List<DVWindow>.unmodifiable(_windows);

    // The first principal window is main. An owned window opened first -- a
    // dialog before anything else -- leaves main unset rather than becoming
    // it, or a restored workspace would land inside a dialog.
    if (_main.value == null && window.kind.countsAsPrincipal) {
      _main.value = window;
    }
    // Opening a window undoes a previous "the last one closed".
    if (_shouldExit.value) _shouldExit.value = false;

    if (degradation != DVWindowDegradation.none) {
      await _report(window, degradation, options.kind);
      if (DV.Navigation.isAttached) DV.Navigation.navigate(route);
    }

    window.setLifecycle(DVWindowLifecycle.ready);
    performance.recordOpenFrom(
      started,
      route: route.path,
      virtual: window.isVirtual,
      code: degradation == DVWindowDegradation.none ? null : degradation.code,
    );
    return window;
  }

  /// A volume or immersive space: in space where the XR runtime presents it,
  /// otherwise a page, with the codes that say why.
  ///
  /// Not the path the other kinds take. `DV-WINDOW-014` and `DV-WINDOW-015`
  /// are reported on `codes`, not as degradation members, and the code a
  /// plain degradation would add -- `DV-WINDOW-001`, "no multi-window" --
  /// names the wrong thing for a phone asked for an immersive space. The
  /// degradation still says the request was not honoured, and why in the
  /// terms every other kind uses.
  Future<DVWindow> _openSpatial(DVRouteTarget route, DVWindowOptions options) async {
    final int started = performance.mark();
    final bool volume = options.kind == DVWindowKind.volume;
    final String windowCode = volume ? 'DV-WINDOW-014' : 'DV-WINDOW-015';
    final List<String> codes = <String>[];
    DVWindowSpaceSession? session;
    DVWindowDegradation degradation;
    final DVWindowSpaceBackend? backend = _spaceBackend;
    if (_declared.enabled == false) {
      degradation = DVWindowDegradation.disabledByConfig;
      codes.addAll(<String>['DV-WINDOW-005', windowCode]);
    } else if (backend == null) {
      // No package registered a way to present in space: a page, and the code
      // that says which kind of window was asked for.
      degradation = DVWindowDegradation.capabilityUnsupported;
      codes.add(windowCode);
    } else {
      final DVWindowSpacePresentation presented = await backend.present(DVWindowSpaceRequest(
        kind: options.kind,
        route: route.path,
        options: options.space,
      ));
      session = presented.session;
      codes.addAll(presented.codes);
      degradation = presented.degradation;
    }
    // An immersive space belongs to the window that opened it: the one named,
    // or main. A volume belongs to nobody.
    final DVWindow? requested = volume ? null : (options.owner ?? _main.value);
    final DVWindow window = DVWindow(
      route: route,
      kind: options.kind,
      presentation: session == null
          ? DVWindowPresentation.page
          : volume
              ? DVWindowPresentation.volume
              : DVWindowPresentation.immersive,
      degradation: degradation,
      owner: requested != null && _windows.contains(requested) ? requested : null,
      external: options.isExternal,
    );
    window.codes.addAll(codes);
    window.spatial = session;
    if (degradation == DVWindowDegradation.disabledByConfig) {
      // The backend was never asked, so nothing has reported these.
      for (final String code in codes) {
        unawaited(window._logCode(code, 'windowing is disabled in configuration; presented as a page'));
      }
    } else if (backend == null) {
      for (final String code in codes) {
        unawaited(window._logCode(code, 'no spatial runtime is registered; presented as a page'));
      }
    }
    _windows.add(window);
    _all.value = List<DVWindow>.unmodifiable(_windows);
    if (_shouldExit.value) _shouldExit.value = false;
    if (session != null) {
      // The system can end a space -- the home gesture, another application
      // taking the immersive space -- and the window goes with it.
      session.ended.listen((_) {
        if (_windows.contains(window)) unawaited(window.close());
      });
    } else if (DV.Navigation.isAttached) {
      DV.Navigation.navigate(route);
    }
    window.setLifecycle(DVWindowLifecycle.ready);
    performance.recordOpenFrom(
      started,
      route: route.path,
      virtual: session == null,
      code: codes.isEmpty ? null : codes.last,
    );
    return window;
  }

  /// A kind that cannot be a window becomes the nearest thing the platform
  /// can present, so the fallback is the same content rather than a
  /// consolation prize.
  static DVWindowPresentation _presentationFor(DVWindowKind kind) =>
      switch (kind) {
        DVWindowKind.regular => DVWindowPresentation.page,
        DVWindowKind.dialog => DVWindowPresentation.dialog,
        DVWindowKind.popup ||
        DVWindowKind.tooltip ||
        DVWindowKind.satellite =>
          DVWindowPresentation.overlay,
        DVWindowKind.kiosk => DVWindowPresentation.page,
        DVWindowKind.volume || DVWindowKind.immersive => DVWindowPresentation.page,
      };

  /// The kiosk target this process is: what the enforcement matrix is
  /// resolved against for a kiosk window.
  static DVKioskTarget kioskTargetHere() {
    if (kIsWeb) return DVKioskTarget.web;
    return switch (defaultTargetPlatform) {
      TargetPlatform.linux => DVKioskTarget.linuxDesktop,
      TargetPlatform.windows => DVKioskTarget.windows,
      TargetPlatform.macOS => DVKioskTarget.macos,
      TargetPlatform.android => DVKioskTarget.androidScreenPinning,
      TargetPlatform.iOS => DVKioskTarget.iPadOS,
      _ => DVKioskTarget.linuxDesktop,
    };
  }

  /// Reports a degradation without being able to cause one.
  ///
  /// `open()` never fails, and that has to survive an application with no
  /// observability configured — otherwise the contract holds only where
  /// telemetry happens to be wired, which is not a contract. A report that
  /// cannot be delivered is not a silent ignore either: the degradation stays
  /// readable on the returned window, which is the caller's own channel.
  static Future<void> _report(
    DVWindow window,
    DVWindowDegradation degradation,
    DVWindowKind requested,
  ) async {
    // Recorded before the emit, and whether or not the emit survives. `codes`
    // is documented as what this window degraded, refused or had placed
    // elsewhere, and it only ever held the placement codes: the degradation
    // that caused the whole report was readable in the log and nowhere on the
    // object, so a caller reading the list saw an empty one on the commonest
    // path there is.
    final String? code = degradation.code;
    if (code != null && !window.codes.contains(code)) window.codes.add(code);
    try {
      await _emit(window, degradation, requested);
    } catch (_) {
      // Deliberately swallowed; see above.
    }
  }

  static Future<void> _emit(
    DVWindow window,
    DVWindowDegradation degradation,
    DVWindowKind requested,
  ) async =>
      DV.log(
        '${degradation.code}  Window request presented as '
        '${window.presentation.name}.',
        level: DVLogLevel.parse(degradation.level),
        tag: 'dartvel.windowing',
        context: <String, Object>{
          'route': window.route.path,
          'requested': requested.name,
          'presented': window.presentation.name,
          'reason': degradation.reason,
        },
      );

  /// Saves the current window and tab layout under [name].
  ///
  /// Stored as view state through the shared store rather than a native
  /// window API, because the layout has to come back on a target that has no
  /// windows at all — a phone reopening its tabs is the same feature.
  Future<void> persistWorkspace(
    String name, {
    List<DVTabWorkspaceController> workspaces =
        const <DVTabWorkspaceController>[],
  }) async {
    final layout = <DVJsonValue>[
      for (final workspace in workspaces)
        DVJsonMap(<String, DVJsonValue>{
          'active': DVJsonNumber(workspace.activeIndex),
          'tabs': DVJsonList(<DVJsonValue>[
            for (final tab in workspace.tabs) DVJsonString(tab.route.path),
          ]),
        }),
    ];
    await shared.setReserved(_workspaceKey(name), DVJsonList(layout));
    await shared.flushReserved(_workspaceKey(name));
  }

  /// Restores what [persistWorkspace] saved, or an empty list when nothing is
  /// stored — a first launch is not a failure.
  Future<List<DVTabWorkspaceController>> restoreWorkspace(String name) async {
    final int started = performance.mark();
    final stored = await shared.getReserved(_workspaceKey(name));
    if (stored is! DVJsonList) return <DVTabWorkspaceController>[];

    final restored = <DVTabWorkspaceController>[];
    final dropped = <String>[];

    for (final entry in stored.value) {
      if (entry is! DVJsonMap) continue;
      final tabs = entry.value['tabs'];
      if (tabs is! DVJsonList) continue;

      // Kept paths and their old positions together, because the stored active
      // index counts the tabs that were saved. Dropping one before it and
      // keeping the number selects a different tab -- silently, since it is
      // still a valid index.
      final kept = <String>[];
      final oldIndexOf = <int>[];
      for (var i = 0; i < tabs.value.length; i++) {
        final path = tabs.value[i];
        if (path is! DVJsonString) continue;
        if (knownRoutes.isNotEmpty && !knownRoutes.contains(path.value)) {
          dropped.add(path.value);
          continue;
        }
        kept.add(path.value);
        oldIndexOf.add(i);
      }

      // Only when dropping emptied it. A workspace that was saved with no
      // tabs is a real empty workspace and comes back as one; a workspace
      // whose every route has since gone comes back not at all, because an
      // empty one there looks like the user closed everything themselves.
      if (kept.isEmpty && tabs.value.isNotEmpty) continue;

      final controller = DVTabWorkspaceController(
        tabs: <DVTab>[for (final String path in kept) DVTab(DVRouteTarget(path))],
      );

      final active = entry.value['active'];
      if (active is DVJsonNumber) {
        final int wanted = active.value.toInt();
        var index = oldIndexOf.indexOf(wanted);
        // The tab that was active is gone, so the nearest surviving one.
        if (index < 0) {
          index = oldIndexOf.where((int old) => old < wanted).length;
          if (index >= kept.length) index = kept.length - 1;
        }
        controller.activate(index);
      }
      restored.add(controller);
    }

    if (dropped.isNotEmpty) {
      // info, not a warning: a page removed between releases is normal, and
      // the workspace comes back without it rather than not coming back.
      await _reportRestoreDrop(name, dropped);
    }
    performance.recordRestoreFrom(
      started,
      name: name,
      tabs: restored.fold(0, (int n, DVTabWorkspaceController w) => n + w.tabs.length),
    );
    return restored;
  }

  Future<void> _reportRestoreDrop(String name, List<String> dropped) async {
    const DVWindowDegradation degradation =
        DVWindowDegradation.restoredRouteUnresolvable;
    try {
      DV.log(
        '${degradation.code}  ${dropped.length} restored route(s) no longer '
        'resolve; the workspace came back without them.',
        level: DVLogLevel.parse(degradation.level),
        tag: 'dartvel.windowing',
        context: <String, Object>{
          'workspace': name,
          'routes': dropped.join(', '),
          'reason': degradation.reason,
        },
      );
    } catch (_) {
      // Same reason open() swallows its own: a restore must not fail because
      // an application has no observability wired.
    }
  }

  /// Tenant- and user-scoped like any stored state; the store applies that
  /// scoping, so the key only distinguishes one workspace from another.
  /// Tenant- and user-scoped, as the spec says: one person's open tabs are
  /// not the next person's at the same desk, nor the same person's in
  /// another tenant. No user is its own scope, not everyone's.
  static String _workspaceKey(String name) {
    final String tenant = const DVTenants().currentTenant;
    final String user = const DVAuth().currentUser?.id ?? '-';
    return 'workspace.layout.$tenant.$user.$name';
  }

  Future<void> setTitle(String title) async {
    await DVNativeBridge.require<bool>('window.setTitle', {'title': title});
  }

  Future<void> maximize() async {
    await DVNativeBridge.require<bool>('window.maximize');
  }

  Future<void> minimize() async {
    await DVNativeBridge.require<bool>('window.minimize');
  }

  Future<void> restore() async {
    await DVNativeBridge.require<bool>('window.restore');
  }

  /// Takes the main window off screen without closing it: the process, its
  /// state and its tray icon stay. What "Show" in a tray menu undoes.
  Future<void> hide() async {
    await DVNativeBridge.require<bool>('window.hide');
  }

  /// Puts the main window back on screen and in front, from hidden,
  /// minimised or behind other windows, and brings the application forward.
  Future<void> show() async {
    await DVNativeBridge.require<bool>('window.show');
  }

  /// Remembers this window's size under [key].
  ///
  /// Composed rather than bound. `window.persistState` was on the list of names
  /// to implement natively on every platform, and it does not need to be:
  /// Flutter knows its own window size, and the shared store already keeps
  /// state between runs. Binding it would have meant writing the same logic
  /// five times against five different preference APIs.
  Future<void> persistState(String key) async {
    final view = WidgetsBinding.instance.platformDispatcher.views.first;
    final ratio = view.devicePixelRatio == 0 ? 1.0 : view.devicePixelRatio;
    final state = DVWindowState(
      width: (view.physicalSize.width / ratio).round(),
      height: (view.physicalSize.height / ratio).round(),
    );
    await shared.setReserved(
        dvWindowStateKey(key), DVJsonString(state.encode()));
    await shared.flushReserved(dvWindowStateKey(key));
  }

  /// Puts back what [persistState] recorded.
  ///
  /// Silent when there is nothing stored, when the stored value is unusable, or
  /// when this platform cannot resize its own window. None of those is an
  /// error: a first launch has nothing to restore, a stale preference should
  /// not break startup, and macOS deliberately leaves `window.setSize` unbound
  /// because it needs the main thread.
  ///
  /// `invoke` rather than `require`, so an unbound platform declines instead of
  /// throwing at an application that only asked to be tidy.
  Future<void> restoreState(String key) async {
    final stored = await shared.getReserved(dvWindowStateKey(key));
    if (stored is! DVJsonString) return;

    final state = DVWindowState.decode(stored.value);
    if (state == null) return;

    await DVNativeBridge.invoke<bool>('window.setSize', <String, Object?>{
      'width': state.width,
      'height': state.height,
    });
  }
}

/// A kiosk window's policy, as [DVWindowOptions.kiosk]. Names a declared
/// policy -- `DVKioskPolicies.<name>` -- so a kiosk window opened at runtime
/// obeys one the declaration knows.
class DVWindowKiosk {
  final DVKioskPolicy policy;

  /// The declared kiosk window's name, from `dartvel.kiosk.windows.<name>`.
  ///
  /// It is what scopes a session reset. A display-scope policy may clear the
  /// shared store only under `kiosk.<name>.*`, and the policy alone cannot
  /// say which prefix that is -- two customer displays running the same
  /// named policy own different keys. Without a name the reset leaves the
  /// store alone, because the only alternative is emptying all of it, and
  /// signing the cashier out of their own window is what display scope
  /// exists to prevent.
  final String? name;

  const DVWindowKiosk({required this.policy, this.name});
}

/// What a kiosk window can be asked: its state, what this platform honours
/// for one display, a session reset, and the one way out.
class DVWindowKioskHandle {
  final DVWindow _window;
  final DVKioskPolicy policy;
  final DVKioskRuntime _runtime;
  final DVKioskEnforcement enforcement;
  DVKioskReset? _lastReset;
  bool _exited = false;

  DVWindowKioskHandle._(this._window, this.policy,
      {required DVKioskTarget target, String? name})
      : _runtime = DVKioskRuntime(
          policy,
          tickEvery: const Duration(seconds: 1),
          // The window's own share of the store, and no more. Without this
          // the runtime called the default clear, whose body is empty, so
          // every entry in clearOnReset was parsed, validated and dropped.
          clear: (Set<DVKioskClearable> what) => dvClearKioskSession(
                what,
                scope: policy.scope,
                namespace: name == null ? null : 'kiosk.$name',
              ),
        ),
        enforcement = DVKioskEnforcement.resolve(policy: policy, target: target);

  /// The kiosk's state, as a signal.
  DVKioskSignal<DVKioskState> get state => _runtime.state;

  /// The runtime behind this window, for a host to drive activity into.
  DVKioskRuntime get runtime => _runtime;

  DVKioskReset? get lastReset => _lastReset;

  /// Whether the declared exit method has been satisfied: the window may
  /// close now.
  bool get exited => _exited;

  /// Resets this window's session: its own, not the staff window's.
  Future<DVKioskReset> resetSession() async => _lastReset = await _runtime.reset(DVKioskResetReason.explicit);

  /// Leaves kiosk mode through the declared exit method and closes the
  /// window, releasing its display. False, and nothing changes, when the
  /// request does not satisfy the policy.
  Future<bool> exit(DVKioskExitRequest request) async {
    final DVKioskExitResult result = await _runtime.exit(request);
    if (!result.granted) return false;
    _exited = true;
    await _window.close();
    return true;
  }
}

/// A window as a pin sees it.
final class _WindowPinTarget implements DVPinTarget, DVPinVerifiable {
  const _WindowPinTarget(this._window);

  final DVWindow _window;

  @override
  Future<bool> fullscreen(bool on, {String? displayId}) =>
      _window.setFullscreen(on, on: displayId == null ? null : DVDisplayHint.byId(displayId));

  @override
  Future<bool> moveTo(String displayId) => _window.moveTo(DVDisplayHint.byId(displayId));

  @override
  Future<Rect?> placedRect() async => (await _window.nativeBounds())?.rect;
}
