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
```

| Key | Default | What it does |
|---|---|---|
| `consent` | `ads` | The `dartvel.analytics.consent` category whose answer decides personalised or not. Nothing loads before it is answered. |
| `adsense.publisherId` | none | From AdSense: `pub-` and digits as AdSense shows it, or `ca-pub-` and digits. |
| `adsense.autoAds` | false | Lets Google place auto ads besides the slots. |
| `admob.androidAppId`, `admob.iosAppId` | Google's sample app IDs | `ca-app-pub-…~…`. The build writes them into the Android manifest and the iOS Info.plist (in a marked block; `android/` and `ios/` are never edited by hand). |
| `testMode` | false | Test ads in release builds too. Debug and profile builds always ask for test ads: AdSense with `data-adtest="on"`, AdMob with Google's demo banner in every slot. Release builds use the configured IDs. Nothing is earned from a test ad and no account is put at risk. |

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
| Android, iOS | An AdMob banner through the Google Mobile Ads SDK, which the module links. A banner Google has no ad for draws `fallback`. |
| macOS, Windows, Linux, embedded | None: Google serves no ads there. The slot draws `fallback`; without one it keeps its space empty and says why once in the log. |

The "Ad choices" control under a shown ad is named, has a tooltip, and lets
the visitor change their answer.

## AdMob

The module depends on `google_mobile_ads`, so Flutter links the Google
Mobile Ads SDK when it generates the native projects: an app adds the
module and writes no banner code and edits no native folder. The build
writes the AdMob app ID the SDK needs into the manifest and Info.plist,
Google's sample app ID when none is set (the SDK stops an app that has
none). Each slot loads one banner, the largest standard size that fits its
height (320x50, 320x100 or 300x250), non-personalised when the visitor said
no, and draws `fallback` when it fails to load. An app that wants its own
banner code can still install it with `DV.Ads.useAdMobBanner(...)`; the
module then leaves it in place.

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
