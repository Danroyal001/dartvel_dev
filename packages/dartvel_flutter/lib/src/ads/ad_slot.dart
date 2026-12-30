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
class DVAdSlot extends StatefulWidget {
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
    this.fallback,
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

  /// What fills the reserved space where Google cannot: a target with no
  /// Google carrier (desktop, embedded, a web page with no AdSense slot), or
  /// a view Google has no ad for. Another source's slot goes here, such as
  /// the Adbirt module's `AdbirtSlot`, so a page chains Google then Adbirt.
  /// It is given all of the reserved space, [height] plus the caption line,
  /// and draws its own caption: `AdbirtSlot` with the same height fits it.
  /// Empty when null.
  final WidgetBuilder? fallback;

  @override
  State<DVAdSlot> createState() => _DVAdSlotState();
}

class _DVAdSlotState extends State<DVAdSlot> {
  bool _noFill = false;
  late bool _off = const DVAds().adsOff;

  void _offChanged(bool off) {
    if (mounted) setState(() => _off = off);
  }

  void _unfilled() {
    if (mounted && !_noFill) setState(() => _noFill = true);
  }

  @override
  void initState() {
    super.initState();
    DVAdsOff.addListener(_offChanged);
  }

  @override
  void dispose() {
    DVAdsOff.removeListener(_offChanged);
    super.dispose();
  }

  /// Whether Google can show an ad here: AdSense on the web with a valid
  /// publisher and slot, AdMob on Android and iOS with a valid unit and an
  /// installed banner carrier. Nowhere else.
  bool _googleCanShow() {
    if (kIsWeb) {
      final String? publisher =
          widget.publisherId ?? const DVAds().settings?.adsense?.publisherId;
      final String? slot = widget.adsenseSlot;
      return publisher != null &&
          slot != null &&
          dvAdSensePublisherIdValid(publisher) &&
          dvAdSenseSlotIdValid(slot);
    }
    final String? unit = _unit();
    return unit != null &&
        const DVAds().adMobBanner != null &&
        dvAdMobUnitIdValid(unit);
  }

  String? _unit() => switch (defaultTargetPlatform) {
        TargetPlatform.android => widget.androidUnitId,
        TargetPlatform.iOS => widget.iosUnitId,
        _ => null,
      };

  Widget? _ad(BuildContext context, DVAdsConsent consent) {
    if (consent == DVAdsConsent.undecided || _noFill) return null;
    final bool personalised = consent == DVAdsConsent.personalised;
    if (kIsWeb) {
      final DVAdSenseSettings? sense = const DVAds().settings?.adsense;
      return adsense.dvAdSenseUnit(
        publisherId: widget.publisherId ?? sense!.publisherId,
        slot: widget.adsenseSlot!,
        nonPersonalised: !personalised,
        testMode: widget.testMode ?? sense?.testMode ?? false,
        onUnfilled: _unfilled,
      );
    }
    return const DVAds().adMobBanner!(
      context,
      DVAdMobBannerRequest(
        unitId: _unit()!,
        personalised: personalised,
        height: widget.height,
        onNoFill: _unfilled,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_off) return const SizedBox.shrink();
    return ValueListenableBuilder<DVAdsConsent>(
      valueListenable: const DVAds().consent,
      builder: (BuildContext context, DVAdsConsent consent, Widget? _) {
        final bool google = _googleCanShow();
        final Widget? ad = google ? _ad(context, consent) : null;
        final WidgetBuilder? fallback = widget.fallback;
        final WidgetBuilder? beforeChoice = widget.beforeChoice;
        if (ad == null && fallback != null && (!google || _noFill)) {
          // Another source's whole slot, with its own caption saying whose
          // ad it is: all of the reserved space, and one caption, not two.
          return SizedBox(
            height: widget.height + DVAdSlot.captionHeight + 4,
            width: double.infinity,
            child: fallback(context),
          );
        }
        final Widget space = ad ??
            (consent == DVAdsConsent.undecided && beforeChoice != null
                ? beforeChoice(context)
                : const SizedBox.shrink());
        final Color quiet = Theme.of(context).colorScheme.onSurfaceVariant;
        return Semantics(
          container: true,
          child: DVBox.list(<Widget>[
            SizedBox(
              height: DVAdSlot.captionHeight,
              child: DVBox.row(<Widget>[
                DVText(widget.label).fontSize(12).color(quiet),
                if (ad != null) const DVText(' · ').fontSize(12).color(quiet),
                if (ad != null)
                  DVText(widget.choicesLabel)
                      .fontSize(12)
                      .color(quiet)
                      .minimumTapTarget(width: 44, height: 24)
                      .tooltip(widget.choicesLabel)
                      .semanticButton()
                      .onTap(() => const DVAds().openChoices(context)),
              ]),
            ),
            SizedBox(height: widget.height, width: double.infinity, child: space),
          ], spacing: 4),
        );
      },
    );
  }
}
