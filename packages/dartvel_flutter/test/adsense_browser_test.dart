@TestOn('browser')
library;

// AdSense in a browser, compiled for the web as an application's build
// compiles it. Run with `flutter test --platform chrome`.
//
// A web build of an application with a DVAdSlot failed to compile here
// before (a tear-off of the external `setAttribute`), which no VM test can
// see: the web half is only compiled for the web.
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:dartvel_flutter/src/ads/adsense_web.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:web/web.dart' as web;

void main() {
  test('the script loads once, async, with the publisher', () {
    dvLoadAdSense('ca-pub-0000000000000000', nonPersonalised: false);
    dvLoadAdSense('ca-pub-0000000000000000', nonPersonalised: true);
    final web.NodeList scripts =
        web.document.querySelectorAll('script[src*="adsbygoogle.js"]');
    expect(scripts.length, 1);
    final web.HTMLScriptElement script = scripts.item(0)! as web.HTMLScriptElement;
    expect(script.async, isTrue);
    expect(script.src, contains('client=ca-pub-0000000000000000'));
  });

  test('a unit is a platform view named by publisher, slot and test mode', () {
    final Widget? unit = dvAdSenseUnit(
      publisherId: 'ca-pub-0000000000000000',
      slot: '1234567890',
      nonPersonalised: true,
      testMode: true,
    );
    expect(unit, isA<HtmlElementView>());
    expect((unit! as HtmlElementView).viewType,
        'dv-adsense-ca-pub-0000000000000000-1234567890-test');
    // A no is set on the page queue before any unit is pushed.
    expect(web.window.getProperty<JSObject>('adsbygoogle'.toJS)
        .getProperty<JSNumber>('requestNonPersonalizedAds'.toJS).toDartInt, 1);
  });
}
