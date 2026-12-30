# dartvel_google_ads

Google ads in any Dartvel app: AdSense on the web (and on web-server builds),
AdMob on Android and iOS, after the visitor's choice. Built on the
framework's `DV.Ads` and `DVAdSlot`, so the rules are the same: the slot
keeps its height from the first frame, nothing loads before the visitor has
chosen, and a "no" means non-personalised ads.

```bash
dartvel add google-ads
```

## Settings

```yaml
dartvel:
  analytics:
    consent:
      version: "2026-12-30"
      categories:
        ads: { default: denied, tracking: true }
  modules:
    googleAds:
      package: dartvel_google_ads
      config:
        consent: ads
        adsense: { publisherId: ca-pub-1234567890123456, autoAds: false }
        admob:
          androidAppId: ca-app-pub-1234567890123456~1111111111
          iosAppId: ca-app-pub-1234567890123456~2222222222
        testMode: true
```

| Key | Default | What it does |
|---|---|---|
| `consent` | `ads` | The `dartvel.analytics.consent` category whose answer decides personalised or not. Nothing loads before it is answered. |
| `adsense.publisherId` | none | `ca-pub-` and digits, from AdSense. |
| `adsense.autoAds` | false | Lets Google place auto ads besides the slots. |
| `admob.androidAppId`, `admob.iosAppId` | none | `ca-app-pub-…~…`. The build writes them into the Android manifest and the iOS Info.plist (in a marked block; `android/` and `ios/` are never edited by hand). |
| `testMode` | false | Test ads only: AdSense asks with `data-adtest="on"`; AdMob uses Google's sample app IDs where none is given and Google's demo banner in every slot. Nothing is earned and no account is put at risk. |

`GoogleAdsConfig` holds the same settings in code
(`DV.Modules.googleAds.configure(...)`), and turns them into the
`DVAdsSettings` that a `dartvel.ads` block gives. Publisher ID and test mode
also show in Studio on the module's settings screen. Google's sample IDs
are `DVGoogleAdsTestIds` (from Google's AdMob quick-start and test-ads pages).

## A slot

```dart
import 'package:dartvel_google_ads/widgets.dart';

GoogleAdSlot(
  adsenseSlot: '1234567890',
  androidUnitId: 'ca-app-pub-1234567890123456/1111111111',
  iosUnitId: 'ca-app-pub-1234567890123456/2222222222',
  height: 90,
  fallback: (context) => const AdbirtSlot(slot: 'home-banner', size: '728x90'),
)
```

Where each ad comes from:

| Target | Carrier |
|---|---|
| Web, web-server | AdSense unit in the page, after the choice. Google marks an unfilled unit (`data-ad-status="unfilled"`) and the slot then draws `fallback`. |
| Android, iOS | The AdMob banner the app installs with `DV.Ads.useAdMobBanner(...)`. |
| macOS, Windows, Linux, embedded | None: Google serves no ads there. The slot draws `fallback`; without one it keeps its space empty and says why once in the log. |

The "Ad choices" control under a shown ad is named, has a tooltip, and lets
the visitor change their answer.

## AdMob banner carrier

Dartvel binds native SDKs through FFI and JNI, not platform channels, and
the Google Mobile Ads SDK is not bound yet. Until it is, an app installs the
banner with its own code, for example with the `google_mobile_ads` package:

```dart
DV.Ads.useAdMobBanner((context, request) => /* a BannerAd for request.unitId,
  non-personalised when !request.personalised, calling request.onNoFill()
  when it fails to load */);
```

## Ads off

```dart
DV.Modules.googleAds.adsOff = true;   // a paying member
```

The framework's one switch (`DVAdsOff`), the same value as `DV.Ads.adsOff`
and `DV.Modules.adbirt.adsOff`, kept on the device. While it is on a slot
takes no space and asks for nothing.

## Consent

Google requires a certified consent tool for personalised ads in the EEA,
the UK and Switzerland. The framework's banner asks the `consent` category;
a certified tool plugs in with `DV.Ads.useConsent(...)`.

`DARTVEL_OFF=module:googleAds` switches the module off until the server
restarts without it.
