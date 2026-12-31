/// The AdMob banner, through the Google Mobile Ads SDK.
library;

import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:flutter/widgets.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import 'carrier.dart' show googleAdsBannerSize;

Future<InitializationStatus>? _started;

/// One banner for one slot: loaded once the slot is drawn (after the
/// visitor's choice, which DVAdSlot waits for), non-personalised on a no,
/// disposed with the slot. A failed load is a no fill, so the slot draws
/// its fallback.
Widget googleAdsAdMobBanner(BuildContext context, DVAdMobBannerRequest request) =>
    _AdMobBanner(request, key: ValueKey<String>('${request.unitId}:${request.personalised}'));

class _AdMobBanner extends StatefulWidget {
  const _AdMobBanner(this.request, {super.key});

  final DVAdMobBannerRequest request;

  @override
  State<_AdMobBanner> createState() => _AdMobBannerState();
}

class _AdMobBannerState extends State<_AdMobBanner> {
  BannerAd? _banner;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    final ({int width, int height})? size = googleAdsBannerSize(widget.request.height);
    if (size == null) {
      widget.request.onNoFill?.call();
      return;
    }
    _load(AdSize(width: size.width, height: size.height));
  }

  Future<void> _load(AdSize size) async {
    try {
      await (_started ??= MobileAds.instance.initialize());
    } on Object {
      widget.request.onNoFill?.call();
      return;
    }
    if (!mounted) return;
    final BannerAd banner = BannerAd(
      adUnitId: widget.request.unitId,
      size: size,
      request: AdRequest(nonPersonalizedAds: !widget.request.personalised),
      listener: BannerAdListener(
        onAdLoaded: (Ad ad) {
          if (mounted) setState(() => _loaded = true);
        },
        onAdFailedToLoad: (Ad ad, LoadAdError error) {
          ad.dispose();
          if (identical(ad, _banner)) _banner = null;
          widget.request.onNoFill?.call();
        },
      ),
    );
    _banner = banner;
    await banner.load();
  }

  @override
  void dispose() {
    _banner?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final BannerAd? banner = _banner;
    if (!_loaded || banner == null) return const SizedBox.shrink();
    return Center(
      child: SizedBox(
        width: banner.size.width.toDouble(),
        height: banner.size.height.toDouble(),
        child: AdWidget(ad: banner),
      ),
    );
  }
}
