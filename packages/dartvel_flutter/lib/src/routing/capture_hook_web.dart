/// The hook the build's semantics read moves a running app between routes
/// with, so it boots the app once per browser tab instead of once per route.
library dartvel_flutter.routing.capture_hook.web;

import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter/painting.dart';
import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../modules/module_slots.dart' show dvCaptureModulesOff;
import '../seo/paint_snapshot.dart';
import '../seo/seo_card_view.dart';

/// The page global the build reads.
const String _global = '__dartvelCapture';

/// Installs `globalThis.__dartvelCapture` for [router] in a browser under
/// automation (`navigator.webdriver`, or [automated] when given):
///
/// * `go(path)` forgets the images the app has decoded and the slots
///   DVImageView recorded, then goes to [path] as a link does. Forgetting is
///   what makes the next route ask for its own images, so the capture records
///   the same requests a fresh load of it makes.
/// * `location()` is where the router is now: a route that redirected
///   elsewhere is read with a fresh load instead.
/// * `snapshot()` is what the app painted, as JSON (`dvPaintSnapshot`).
/// * `idle()` and `brightness()` say when it is worth reading (`dvPaintIdle`).
/// * `modulesOff(ids)` switches the modules in a JSON list off and every
///   other back as it was (`[]` puts them all back): the capture reads where
///   the app lays out a page with a module off (`dvCaptureModulesOff`).
///
/// A browser a person is using never has it.
void dvInstallCaptureHook(GoRouter router, {bool? automated}) {
  final bool underAutomation = automated ??
      (globalContext
              .getProperty<JSObject?>('navigator'.toJS)
              ?.getProperty<JSBoolean?>('webdriver'.toJS)
              ?.toDart ??
          false);
  if (!underAutomation) return;
  final JSObject hook = JSObject();
  hook.setProperty(
    'go'.toJS,
    ((JSString path) {
      // The next page says what its card is; a page that says nothing must
      // not wear the one before it.
      DVSeoCardPage.current = null;
      PaintingBinding.instance.imageCache
        ..clear()
        ..clearLiveImages();
      globalContext.delete('__dartvelImages'.toJS);
      router.go(path.toDart);
    }).toJS,
  );
  hook.setProperty(
    'location'.toJS,
    (() => router.routerDelegate.currentConfiguration.uri.path.toJS).toJS,
  );
  // What the app painted, for the SSR-first document to be laid out as the
  // first frame draws the page (see dvPaintSnapshot).
  hook.setProperty(
    'snapshot'.toJS,
    (() => jsonEncode(dvPaintSnapshot()).toJS).toJS,
  );
  // Whether it has nothing left to draw, and the scheme it has been told: the
  // capture reads each picture once both are so.
  hook.setProperty('idle'.toJS, (() => dvPaintIdle().toJS).toJS);
  // The capture reads the page again with each module on it switched off
  // (a JSON list of ids; an empty one puts them back), so the
  // server-rendered page can move what follows a switched-off module's card.
  hook.setProperty(
    'modulesOff'.toJS,
    ((JSString ids) => dvCaptureModulesOff(<String>[
          for (final Object? id in jsonDecode(ids.toDart) as List<Object?>)
            if (id is String) id,
        ]).toJS).toJS,
  );
  hook.setProperty('brightness'.toJS, (() => dvPaintBrightness().toJS).toJS);
  // The page's link-preview card (DVSeoCardView): what the page asks for,
  // then the card drawn over it at the size the build set, then gone.
  hook.setProperty('cardPlan'.toJS, (() => jsonEncode(dvSeoCardPlan()).toJS).toJS);
  hook.setProperty(
    'cardShow'.toJS,
    ((JSString input) => dvSeoCardShow(router, input.toDart)).toJS,
  );
  hook.setProperty('cardReady'.toJS, (() => dvSeoCardReady.toJS).toJS);
  hook.setProperty('cardHide'.toJS, (() => dvSeoCardHide()).toJS);
  globalContext.setProperty(_global.toJS, hook);
}
