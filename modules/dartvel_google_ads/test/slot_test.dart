// GoogleAdSlot: the framework's DVAdSlot with the module's settings, test
// mode and a fallback.
//
// The silent failures: a test build asking for a real ad (an invalid
// traffic strike), a desktop or embedded build with an empty box and no
// word why, and a paying member still shown a box.
import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:dartvel_google_ads/dartvel_google_ads.dart';
import 'package:dartvel_google_ads/src/slot.dart' show googleAdsCarrierRefusal;
import 'package:dartvel_google_ads/ui.dart';
import 'package:dartvel_google_ads/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _page(Widget slot) => MaterialApp(home: Scaffold(body: Column(children: <Widget>[slot])));

void main() {
  late List<DVAdMobBannerRequest> asked;

  setUp(() {
    DVPreferenceStore.instance = DVMemoryPreferenceStore();
    DVAdsOff.resetForTest();
    DVAds.resetForTest();
    GoogleAdsRuntime.switchedOff = false;
    GoogleAdsRuntime.config = const GoogleAdsConfig();
    asked = <DVAdMobBannerRequest>[];
    const DVAds().useAdMobBanner((BuildContext context, DVAdMobBannerRequest request) {
      asked.add(request);
      return const SizedBox.expand(key: Key('banner'));
    });
  });

  testWidgets('test mode asks AdMob for Google\'s demo banner, never the slot\'s real unit', (WidgetTester tester) async {
    const GoogleAds().configure(const GoogleAdsConfig(testMode: true));
    await tester.pumpWidget(_page(const GoogleAdSlot(androidUnitId: 'ca-app-pub-1234567890123456/1111111111', height: 50)));
    await const DVAds().choose(personalised: false);
    await tester.pump();
    expect(asked.last.unitId, DVGoogleAdsTestIds.androidBanner);
    expect(asked.last.personalised, isFalse);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('desktop: the fallback fills the space', (WidgetTester tester) async {
    await tester.pumpWidget(_page(GoogleAdSlot(
      adsenseSlot: '1234567890',
      height: 90,
      fallback: (BuildContext context) => const SizedBox.expand(key: Key('adbirt')),
    )));
    expect(find.byKey(const Key('adbirt')), findsOneWidget);
    expect(tester.getSize(find.byKey(const Key('adbirt'))).height, 90 + DVAdSlot.captionHeight + 4, reason: 'the fallback is a whole slot with its own caption');
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('ads off: no space', (WidgetTester tester) async {
    const GoogleAds().adsOff = true;
    await tester.pumpWidget(_page(const GoogleAdSlot(androidUnitId: 'ca-app-pub-1234567890123456/1111111111', height: 50)));
    expect(tester.getSize(find.byType(GoogleAdSlot)).height, 0);
    expect(const DVAds().adsOff, isTrue);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  test('the module hands its settings to DV.Ads, and they outlast the app start', () {
    const GoogleAds().configure(const GoogleAdsConfig(publisherId: 'ca-pub-1234567890123456'));
    contributeGoogleAds(DVModule(id: 'googleAds', mountPath: '/'));
    DVAds.configure(null);
    expect(const DVAds().settings!.adsense!.publisherId, 'ca-pub-1234567890123456');
  });

  test('a target with no Google carrier says so, and what to do', () {
    expect(googleAdsCarrierRefusal(web: true, platform: TargetPlatform.linux, hasAdMobBanner: false), isNull);
    expect(googleAdsCarrierRefusal(web: false, platform: TargetPlatform.android, hasAdMobBanner: true), isNull);
    expect(googleAdsCarrierRefusal(web: false, platform: TargetPlatform.linux, hasAdMobBanner: false), contains('fallback'));
    expect(googleAdsCarrierRefusal(web: false, platform: TargetPlatform.iOS, hasAdMobBanner: false), contains('useAdMobBanner'));
  });
}
