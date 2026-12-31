// AdbirtSlot on a page, against a fake network.
//
// The slot keeps its height from the first frame (what the server-rendered
// document holds), so nothing moves when the ad arrives. The silent
// failures: a view counted for an ad nobody saw (the advertiser pays for
// nothing), a view never counted (the publisher is never paid), an ad
// drawn for a member who paid for none, and an ad with no name for a
// screen reader.
import 'dart:convert';

import 'package:dartvel_adbirt/dartvel_adbirt.dart';
import 'package:dartvel_adbirt/src/slot.dart' show adbirtVisibleFraction;
import 'package:dartvel_adbirt/widgets.dart';
import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:dartvel_flutter/testing.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

String _decision({bool adbirt = true}) => jsonEncode(<String, Object?>{
      'show': true,
      'reason': 'ok',
      'requestId': 'r_1',
      if (adbirt) 'adbirt': <String, Object?>{'serveUrl': 'https://dsp.adbirt.com/api/serve?slot=slot_0123456789abcdef01234567&w=320'},
      'house': <String, Object?>{
        'title': 'ChopDesk',
        'cta': 'See ChopDesk',
        'imageUrl': 'https://ssp.sigmadev.digital/house/chopdesk.png',
        'clickUrl': 'https://ssp.sigmadev.digital/v1/click?r=r_1&sig=h&src=house&to=house%3Achopdesk',
      },
      'events': <String, Object?>{
        'impression': 'https://ssp.sigmadev.digital/v1/event?k=imp&r=r_1&sig=i',
        'nofill': 'https://ssp.sigmadev.digital/v1/event?k=nofill&r=r_1&sig=n',
        'click': 'https://ssp.sigmadev.digital/v1/click?r=r_1&sig=c',
      },
    });

final String _filled = jsonEncode(<String, Object?>{
  'fill': true,
  'ad': <String, Object?>{
    'title': 'Fresh bread',
    'cta': 'Order now',
    'advertiserDomain': 'bakery.example',
    'imageUrl': 'https://storage.googleapis.com/a.png',
    'clickUrl': 'https://dsp.adbirt.com/api/serve/click?d=a&s=b',
    'impressionUrls': <String>['https://dsp.adbirt.com/api/serve/impression?d=1&s=2'],
  },
});

Widget _page(Widget child, {double above = 0}) => MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: <Widget>[SizedBox(height: above), child]),
        ),
      ),
    );

void main() {
  late List<Uri> asked;
  late Map<String, String> answers;

  setUp(() {
    DVPreferenceStore.instance = DVMemoryPreferenceStore();
    DVAdsOff.resetForTest();
    DVAds.resetForTest();
    asked = <Uri>[];
    answers = <String, String>{
      'ssp.sigmadev.digital/v1/ad': _decision(),
      'dsp.adbirt.com/api/serve': _filled,
    };
    AdbirtRuntime.instance = AdbirtRuntime()
      ..config = const AdbirtConfig(app: 'wahala')
      ..fetch = (Uri url) async {
        asked.add(url);
        return AdbirtAnswer(200, answers['${url.host}${url.path}'] ?? '');
      };
  });

  // A shown ad that was not yet counted keeps checking whether it is seen;
  // taking the page away stops it, as leaving a page does.
  Future<void> leave(WidgetTester tester) => tester.pumpWidget(const SizedBox());

  Future<void> settle(WidgetTester tester) async {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump();
  }

  testWidgets('the space is kept from the first frame, before any answer', (WidgetTester tester) async {
    await tester.pumpWidget(_page(const AdbirtSlot(slot: 'home-banner', size: '320x50')));
    expect(tester.getSize(find.byType(AdbirtSlot)).height, 50 + 24 + 4);
    expect(find.text('Advertisement'), findsOneWidget);
    await settle(tester);
    expect(tester.getSize(find.byType(AdbirtSlot)).height, 50 + 24 + 4);
    await leave(tester);
  });

  testWidgets('an Adbirt ad: named for a screen reader and a tooltip, its advertiser shown', (WidgetTester tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    await tester.pumpWidget(_page(const AdbirtSlot(slot: 'home-banner', size: '320x50')));
    await settle(tester);
    expect(find.text(' · Ad by bakery.example'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Fresh bread')), findsWidgets);
    expect(find.dvTooltip('Fresh bread. Order now'), findsOneWidget);
    semantics.dispose();
    await leave(tester);
  });

  testWidgets('an ad with no advertiser named never names the ad partner on the page', (WidgetTester tester) async {
    answers['dsp.adbirt.com/api/serve'] = _filled.replaceAll('"advertiserDomain":"bakery.example",', '');
    await tester.pumpWidget(_page(const AdbirtSlot(slot: 'home-banner', size: '320x50')));
    await settle(tester);
    expect(find.dvTooltip('Fresh bread. Order now'), findsOneWidget);
    expect(find.textContaining('Adbirt'), findsNothing);
    await leave(tester);
  });

  testWidgets('Adbirt has none: the house ad, said to be from this app', (WidgetTester tester) async {
    answers['dsp.adbirt.com/api/serve'] = '{"fill":false}';
    await tester.pumpWidget(_page(const AdbirtSlot(slot: 'home-banner', size: '320x50')));
    await settle(tester);
    expect(find.text(' · From this app'), findsOneWidget);
    expect(find.dvTooltip('ChopDesk. See ChopDesk'), findsOneWidget);
    await leave(tester);
  });

  testWidgets('a view counts after a second half visible, once', (WidgetTester tester) async {
    await tester.pumpWidget(_page(const AdbirtSlot(slot: 'home-banner', size: '320x50')));
    await settle(tester);
    asked.clear();
    await tester.pump(const Duration(milliseconds: 600));
    expect(asked, isEmpty);
    await tester.pump(const Duration(milliseconds: 600));
    await settle(tester);
    expect(asked.map((Uri u) => '${u.host}${u.path}'),
        unorderedEquals(<String>['dsp.adbirt.com/api/serve/impression', 'ssp.sigmadev.digital/v1/event']));
    asked.clear();
    await tester.pump(const Duration(seconds: 3));
    expect(asked, isEmpty);
  });

  testWidgets('an ad below the screen is not counted', (WidgetTester tester) async {
    await tester.pumpWidget(_page(const AdbirtSlot(slot: 'home-banner', size: '320x50'), above: 2000));
    await settle(tester);
    asked.clear();
    await tester.pump(const Duration(seconds: 3));
    expect(asked, isEmpty);
    await leave(tester);
  });

  testWidgets('ads off: no space, nothing asked for', (WidgetTester tester) async {
    const Adbirt().adsOff = true;
    await tester.pumpWidget(_page(const AdbirtSlot(slot: 'home-banner', size: '320x50')));
    await settle(tester);
    expect(tester.getSize(find.byType(AdbirtSlot)).height, 0);
    expect(asked, isEmpty);
  });

  testWidgets('turning ads off on the page takes the ad away', (WidgetTester tester) async {
    await tester.pumpWidget(_page(const AdbirtSlot(slot: 'home-banner', size: '320x50')));
    await settle(tester);
    expect(find.dvTooltip('Fresh bread. Order now'), findsOneWidget);
    const DVAds().adsOff = true;
    await tester.pump();
    expect(tester.getSize(find.byType(AdbirtSlot)).height, 0);
    await leave(tester);
  });

  test('visible fraction', () {
    expect(adbirtVisibleFraction(const Rect.fromLTWH(0, 0, 100, 100), const Size(400, 800)), 1);
    expect(adbirtVisibleFraction(const Rect.fromLTWH(0, 750, 100, 100), const Size(400, 800)), 0.5);
    expect(adbirtVisibleFraction(const Rect.fromLTWH(0, 900, 100, 100), const Size(400, 800)), 0);
  });
}
