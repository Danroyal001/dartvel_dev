// DVAdSlot's "ads off" switch and its fallback.
//
// A paying member turns ads off once (DV.Ads.adsOff = true) and the slot is
// gone: no caption, no reserved box, no request. Where this target has no
// Google carrier (desktop, embedded) or Google has no ad for this view, the
// slot draws its fallback -- another source's slot, such as Adbirt's -- in
// the same reserved space, so a page can chain Google then Adbirt.
import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const String _androidUnit = 'ca-app-pub-3940256099942544/6300978111';
const double _reserved = 90 + DVAdSlot.captionHeight + 4;

Widget _page(Widget slot) => MaterialApp(home: Scaffold(body: Column(children: <Widget>[slot])));

Widget _fallback(BuildContext context) => const SizedBox.expand(key: Key('fallback'));

void main() {
  late List<DVAdMobBannerRequest> asked;

  setUp(() {
    DVPreferenceStore.instance = DVMemoryPreferenceStore();
    DVAdsOff.resetForTest();
    DVAds.resetForTest();
    asked = <DVAdMobBannerRequest>[];
    const DVAds().useAdMobBanner((BuildContext context, DVAdMobBannerRequest request) {
      asked.add(request);
      return const SizedBox.expand(key: Key('banner'));
    });
  });

  testWidgets('ads off: the slot takes no space and asks for nothing', (WidgetTester tester) async {
    await const DVAds().choose(personalised: true);
    const DVAds().adsOff = true;
    await tester.pumpWidget(_page(const DVAdSlot(androidUnitId: _androidUnit, height: 90)));
    expect(tester.getSize(find.byType(DVAdSlot)).height, 0);
    expect(find.text('Advertisement'), findsNothing);
    expect(asked, isEmpty);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('turning ads off while the page is open takes the slot away', (WidgetTester tester) async {
    await const DVAds().choose(personalised: true);
    await tester.pumpWidget(_page(const DVAdSlot(androidUnitId: _androidUnit, height: 90)));
    expect(find.byKey(const Key('banner')), findsOneWidget);
    const DVAds().adsOff = true;
    await tester.pump();
    expect(find.byKey(const Key('banner')), findsNothing);
    expect(tester.getSize(find.byType(DVAdSlot)).height, 0);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  test('DV.Ads.adsOff is the framework switch, kept on the device', () {
    const DVAds().adsOff = true;
    expect(DVAdsOff.value, isTrue);
    DVAdsOff.resetForTest();
    DVAds.configure(null);
    expect(const DVAds().adsOff, isTrue);
  });

  test('settings a module gives survive the app start that has no dartvel.ads block', () {
    const DVAdsSettings fromModule = DVAdsSettings(
      consentCategory: DVConsentCategory('ads'),
      adsense: DVAdSenseSettings(publisherId: 'ca-pub-1234567890123456'),
    );
    DVAds.configureFromModule(fromModule);
    DVAds.configure(null);
    expect(const DVAds().settings?.adsense?.publisherId, 'ca-pub-1234567890123456');
    const DVAdsSettings own = DVAdsSettings(consentCategory: DVConsentCategory('ads'));
    DVAds.configure(own);
    expect(const DVAds().settings, same(own));
  });

  testWidgets('no Google carrier on this target: the fallback, another source\'s whole slot with its own caption, fills all the reserved space', (WidgetTester tester) async {
    await tester.pumpWidget(_page(const DVAdSlot(androidUnitId: _androidUnit, height: 90, fallback: _fallback)));
    expect(find.byKey(const Key('fallback')), findsOneWidget);
    expect(tester.getSize(find.byKey(const Key('fallback'))).height, _reserved);
    expect(find.text('Advertisement'), findsNothing, reason: 'one caption, the fallback\'s own, not two');
    expect(tester.getSize(find.byType(DVAdSlot)).height, _reserved);
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  testWidgets('Google has no ad for this view: the fallback takes its place, same height', (WidgetTester tester) async {
    await const DVAds().choose(personalised: true);
    await tester.pumpWidget(_page(const DVAdSlot(androidUnitId: _androidUnit, height: 90, fallback: _fallback)));
    expect(find.byKey(const Key('banner')), findsOneWidget);
    asked.last.onNoFill!();
    await tester.pump();
    expect(find.byKey(const Key('banner')), findsNothing);
    expect(find.byKey(const Key('fallback')), findsOneWidget);
    expect(tester.getSize(find.byKey(const Key('fallback'))).height, _reserved);
    expect(find.text('Advertisement'), findsNothing);
    expect(tester.getSize(find.byType(DVAdSlot)).height, _reserved);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('without a fallback a target with no carrier keeps its space empty, as before', (WidgetTester tester) async {
    await tester.pumpWidget(_page(const DVAdSlot(androidUnitId: _androidUnit, height: 90)));
    expect(find.byKey(const Key('fallback')), findsNothing);
    expect(tester.getSize(find.byType(DVAdSlot)).height, _reserved);
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));
}
