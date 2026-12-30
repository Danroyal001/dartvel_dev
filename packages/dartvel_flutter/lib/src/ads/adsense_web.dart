/// AdSense in the browser: the script, loaded once and only when asked
/// (after the visitor has chosen), and each unit as a platform view.
library;

import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:ui_web' as ui_web;

import 'package:dartvel_core/dartvel.dart'
    show dvAdSenseScriptUrl, dvAdSenseUnitAttributes;
import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

bool _loaded = false;
final Set<String> _registered = <String>{};

// Who hears that Google had no ad for a unit, by its view type.
final Map<String, VoidCallback?> _unfilled = <String, VoidCallback?>{};

/// AdSense marks a unit it could not fill with `data-ad-status="unfilled"`
/// (Google: "Hide unfilled ad units"). Watched, so the slot can draw its
/// fallback instead of an empty box.
void _watchUnfilled(web.HTMLElement unit, String viewType) {
  void changed(JSArray<web.MutationRecord> _, web.MutationObserver __) {
    if (unit.getAttribute('data-ad-status') == 'unfilled') _unfilled[viewType]?.call();
  }

  web.MutationObserver(changed.toJS).observe(
      unit, web.MutationObserverInit(attributes: true, attributeFilter: <JSString>['data-ad-status'.toJS].toJS));
}

/// The page's `adsbygoogle` queue, made if the script has not run yet.
JSObject _queue() {
  final JSAny? existing = globalContext.getProperty('adsbygoogle'.toJS);
  if (existing != null && existing.isA<JSObject>()) return existing as JSObject;
  final JSArray<JSAny?> queue = JSArray<JSAny?>();
  globalContext.setProperty('adsbygoogle'.toJS, queue);
  return queue;
}

/// Loads the AdSense script once, `async`. With [nonPersonalised] every
/// request on the page asks for non-personalised ads; that is set before
/// the script runs and before any unit is pushed, so no request goes out
/// without it.
void dvLoadAdSense(String publisherId, {required bool nonPersonalised}) {
  final JSObject queue = _queue();
  queue.setProperty(
      'requestNonPersonalizedAds'.toJS, (nonPersonalised ? 1 : 0).toJS);
  if (_loaded) return;
  _loaded = true;
  final web.HTMLScriptElement script =
      web.document.createElement('script') as web.HTMLScriptElement
        ..async = true
        ..src = dvAdSenseScriptUrl(publisherId).toString()
        ..crossOrigin = 'anonymous';
  web.document.head?.append(script);
}

/// One AdSense unit, filling the space its slot reserved.
Widget? dvAdSenseUnit({
  required String publisherId,
  required String slot,
  required bool nonPersonalised,
  required bool testMode,
  VoidCallback? onUnfilled,
}) {
  dvLoadAdSense(publisherId, nonPersonalised: nonPersonalised);
  final String viewType =
      'dv-adsense-$publisherId-$slot${testMode ? '-test' : ''}';
  _unfilled[viewType] = onUnfilled;
  if (_registered.add(viewType)) {
    ui_web.platformViewRegistry.registerViewFactory(viewType, (int _) {
      final web.HTMLElement unit =
          web.document.createElement('ins') as web.HTMLElement;
      dvAdSenseUnitAttributes(
              publisherId: publisherId, slot: slot, testMode: testMode)
          .forEach((String name, String value) => unit.setAttribute(name, value));
      unit.style
        ..display = 'block'
        ..width = '100%'
        ..height = '100%';
      _watchUnfilled(unit, viewType);
      void push(JSNumber _) {
        // A unit is filled once it is in the document; the platform view is
        // attached after the factory returns.
        if (!unit.isConnected) {
          web.window.requestAnimationFrame(push.toJS);
          return;
        }
        _queue().callMethod('push'.toJS, JSObject());
      }

      web.window.requestAnimationFrame(push.toJS);
      return unit;
    });
  }
  return HtmlElementView(viewType: viewType);
}
