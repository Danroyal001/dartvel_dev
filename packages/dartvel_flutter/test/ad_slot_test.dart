// DVAdSlot and DV.Ads.
//
// The slot is the same widget on every target and on the one render path:
// before the visitor has chosen it is a labelled, empty box of the height it
// reserves, which is what the server-rendered document captures, so nothing
// jumps when an ad arrives and no ad is ever baked into the document. The
// silent failures worth testing are an ad that loads before a choice, a
// "no" that still asks for personalised ads, and a box whose height changes
// when the ad arrives.
import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const String _androidUnit = 'ca-app-pub-1234567890123456/1111111111';

// The ad's own height plus the caption line, the same with or without an ad.
const double _reserved = 90 + DVAdSlot.captionHeight + 4;

Widget _page(Widget slot) => MaterialApp(
      home: Scaffold(body: Column(children: <Widget>[slot])),
    );

void main() {
  late List<DVAdMobBannerRequest> asked;
  DateTime now = DateTime.utc(2027, 3, 14);

  setUp(() {
    DVPreferenceStore.instance = DVMemoryPreferenceStore();
    DVAds.resetForTest(clock: () => now);
    asked = <DVAdMobBannerRequest>[];
    const DVAds().useAdMobBanner(
        (BuildContext context, DVAdMobBannerRequest request) {
      asked.add(request);
      return const SizedBox.expand(key: Key('banner'));
    });
  });
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  testWidgets('before a choice: the reserved height, labelled, and no ad',
      (WidgetTester tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final SemanticsHandle semantics = tester.ensureSemantics();
    await tester.pumpWidget(
        _page(const DVAdSlot(androidUnitId: _androidUnit, height: 90)));
    expect(tester.getSize(find.byType(DVAdSlot)).height, _reserved);
    expect(find.bySemanticsLabel(RegExp('Advertisement')), findsWidgets);
    expect(find.byKey(const Key('banner')), findsNothing);
    expect(asked, isEmpty);
    semantics.dispose();
  });

  testWidgets('"Only necessary" shows a non-personalised ad, same height',
      (WidgetTester tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    await tester.pumpWidget(
        _page(const DVAdSlot(androidUnitId: _androidUnit, height: 90)));
    await const DVAds().choose(personalised: false);
    await tester.pump();
    expect(find.byKey(const Key('banner')), findsOneWidget);
    expect(asked.last.unitId, _androidUnit);
    expect(asked.last.personalised, isFalse);
    expect(tester.getSize(find.byType(DVAdSlot)).height, _reserved);
  });

  testWidgets('"Allow" is personalised', (WidgetTester tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    await tester.pumpWidget(_page(const DVAdSlot(androidUnitId: _androidUnit)));
    await const DVAds().choose(personalised: true);
    await tester.pump();
    expect(asked.last.personalised, isTrue);
  });

  testWidgets('no unit for this platform: the space stays empty',
      (WidgetTester tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    await tester.pumpWidget(
        _page(const DVAdSlot(androidUnitId: _androidUnit, height: 90)));
    await const DVAds().choose(personalised: true);
    await tester.pump();
    expect(asked, isEmpty);
    expect(tester.getSize(find.byType(DVAdSlot)).height, _reserved);
  });

  testWidgets('"Ad choices" is a named control that asks again',
      (WidgetTester tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    await tester.pumpWidget(_page(const DVAdSlot(androidUnitId: _androidUnit)));
    await const DVAds().choose(personalised: true);
    await tester.pump();
    expect(find.byTooltip('Ad choices'), findsOneWidget);
    await tester.tap(find.text('Ad choices'));
    await tester.pump();
    expect(const DVAds().consent.value, DVAdsConsent.undecided);
    expect(find.byKey(const Key('banner')), findsNothing);
  });

  test('a kept choice lasts twelve months, then the visitor is asked again',
      () async {
    await const DVAds().choose(personalised: false);
    DVAds.configure(null);
    expect(const DVAds().consent.value, DVAdsConsent.nonPersonalised);
    now = now.add(const Duration(days: 366));
    DVAds.configure(null);
    expect(const DVAds().consent.value, DVAdsConsent.undecided);
    now = DateTime.utc(2027, 3, 14);
  });

  test('a kept choice counts even where nothing called configure', () {
    DVPreferenceStore.instance.write(DVAds.preferenceKey, 'necessary|${now.toIso8601String()}');
    DVAds.resetForTest(clock: () => now);
    expect(const DVAds().consent.value, DVAdsConsent.nonPersonalised);
  });

  test('an outside consent tool decides when installed', () {
    final ValueNotifier<DVAdsConsent> cmp =
        ValueNotifier<DVAdsConsent>(DVAdsConsent.personalised);
    const DVAds().useConsent(cmp);
    expect(const DVAds().consent.value, DVAdsConsent.personalised);
    const DVAds().useConsent(null);
    expect(const DVAds().consent.value, DVAdsConsent.undecided);
  });

  testWidgets('beforeChoice fills the reserved space until the visitor chooses',
      (WidgetTester tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    await tester.pumpWidget(_page(DVAdSlot(
      androidUnitId: _androidUnit,
      height: 90,
      beforeChoice: (BuildContext context) =>
          const SizedBox.expand(key: Key('ask')),
    )));
    expect(find.byKey(const Key('ask')), findsOneWidget);
    expect(tester.getSize(find.byKey(const Key('ask'))).height, 90);
    await const DVAds().choose(personalised: true);
    await tester.pump();
    expect(find.byKey(const Key('ask')), findsNothing);
    expect(find.byKey(const Key('banner')), findsOneWidget);
    expect(tester.getSize(find.byType(DVAdSlot)).height, _reserved);
  });

  test('DV.Ads is the same surface', () {
    expect(DV.Ads, isA<DVAds>());
  });
}
