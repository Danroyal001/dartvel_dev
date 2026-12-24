/// [DVAdSlot]: one place on a page where an ad may show.
library dartvel_flutter.ads.slot;

import 'package:dartvel_core/dartvel.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../dartvel_flutter.dart' show DVBox, DVText;
import 'ads.dart';
import 'adsense_stub.dart' if (dart.library.js_interop) 'adsense_web.dart'
    as adsense;

/// One place on a page where an ad may show: an AdSense unit on the web, an
/// AdMob banner on Android and iOS.
///
/// It is the same widget on every target and on the one render path. It
/// always takes [height] (plus its one-line caption), so the page does not
/// move when an ad arrives; before the visitor has chosen it is that box,
/// empty and labelled "Advertisement", which is all the server-rendered
/// document ever holds. The ad itself loads after the choice, in the
/// browser or on the device, never on the server.
///
/// ```dart
/// DVAdSlot(adsenseSlot: '1234567890', height: 90)
/// ```
class DVAdSlot extends StatelessWidget {
  const DVAdSlot({
    super.key,
    this.adsenseSlot,
    this.androidUnitId,
    this.iosUnitId,
    this.height = 280,
    this.publisherId,
    this.testMode,
    this.label = 'Advertisement',
    this.choicesLabel = 'Ad choices',
    this.beforeChoice,
  });

  /// The AdSense ad unit (slot) ID, digits. No ad on the web without one.
  final String? adsenseSlot;

  /// The AdMob banner unit ID for Android, `ca-app-pub-…/…`.
  final String? androidUnitId;

  /// The AdMob banner unit ID for iOS, `ca-app-pub-…/…`.
  final String? iosUnitId;

  /// The height the ad takes, reserved whether or not one shows.
  final double height;

  /// The AdSense publisher ID; `dartvel.ads.adsense.publisherId` when null.
  final String? publisherId;

  /// Whether to ask for test ads; `dartvel.ads.adsense.testMode` when null.
  final bool? testMode;

  /// The caption above the ad, and its accessible name.
  final String label;

  /// The words of the control that lets the visitor change their choice.
  final String choicesLabel;

  /// The height of the caption line above the ad, the same with or without
  /// an ad, so the slot is [height] plus this plus 4 every time.
  static const double captionHeight = 24;

  /// What fills the reserved space before the visitor has chosen, such as
  /// the application's own consent question. Empty when null.
  final WidgetBuilder? beforeChoice;

  Widget? _ad(BuildContext context, DVAdsConsent consent) {
    if (consent == DVAdsConsent.undecided) return null;
    final bool personalised = consent == DVAdsConsent.personalised;
    if (kIsWeb) {
      final DVAdSenseSettings? sense = const DVAds().settings?.adsense;
      final String? publisher = publisherId ?? sense?.publisherId;
      final String? slot = adsenseSlot;
      if (publisher == null ||
          slot == null ||
          !dvAdSensePublisherIdValid(publisher) ||
          !dvAdSenseSlotIdValid(slot)) {
        return null;
      }
      return adsense.dvAdSenseUnit(
        publisherId: publisher,
        slot: slot,
        nonPersonalised: !personalised,
        testMode: testMode ?? sense?.testMode ?? false,
      );
    }
    final String? unit = switch (defaultTargetPlatform) {
      TargetPlatform.android => androidUnitId,
      TargetPlatform.iOS => iosUnitId,
      _ => null,
    };
    final DVAdMobBannerBuilder? banner = const DVAds().adMobBanner;
    if (unit == null || banner == null || !dvAdMobUnitIdValid(unit)) {
      return null;
    }
    return banner(
      context,
      DVAdMobBannerRequest(
          unitId: unit, personalised: personalised, height: height),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<DVAdsConsent>(
      valueListenable: const DVAds().consent,
      builder: (BuildContext context, DVAdsConsent consent, Widget? _) {
        final Widget? ad = _ad(context, consent);
        final Color quiet = Theme.of(context).colorScheme.onSurfaceVariant;
        return Semantics(
          container: true,
          child: DVBox.list(<Widget>[
            SizedBox(
              height: captionHeight,
              child: DVBox.row(<Widget>[
              DVText(label).fontSize(12).color(quiet),
              if (ad != null) DVText(' · ').fontSize(12).color(quiet),
              if (ad != null)
                DVText(choicesLabel)
                    .fontSize(12)
                    .color(quiet)
                    .minimumTapTarget(width: 44, height: 24)
                    .tooltip(choicesLabel)
                    .semanticButton()
                    .onTap(() => const DVAds().openChoices(context)),
              ]),
            ),
            SizedBox(
                height: height,
                width: double.infinity,
                child: ad ??
                    (consent == DVAdsConsent.undecided && beforeChoice != null
                        ? beforeChoice!(context)
                        : const SizedBox.shrink())),
          ], spacing: 4),
        );
      },
    );
  }
}
