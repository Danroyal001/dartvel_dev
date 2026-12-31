# dartvel_adbirt

Adbirt ads in any Dartvel app, through the SigmaDev SSP
(https://ssp.sigmadev.digital). One slot widget that works on every target:
web, web-server, Android, iOS, macOS, Windows, Linux and embedded Linux.
When Adbirt has no ad, the slot shows one of the app owner's own products
(a house ad). Paying members turn ads off with one switch.

```bash
dartvel add adbirt
```

## Settings

```yaml
dartvel:
  modules:
    adbirt:
      package: dartvel_adbirt
      grant:
        egress: [ssp.sigmadev.digital, dsp.adbirt.com]
      config:
        app: wahala   # the app's id on the SSP dashboard
```

| Key | Default | What it does |
|---|---|---|
| `app` | none | The app's id on the SSP dashboard. No ad is asked for without one. |

The same setting shows in Studio on the module's settings screen, and
`AdbirtConfig` holds them in code (`DV.Modules.adbirt.configure(...)`), with `fromModuleConfig` and `toModuleConfig` reading and writing the
pubspec shape. Nothing here is a secret. The SSP address is fixed
(`https://ssp.sigmadev.digital`), so the build can read every host the
module reaches and the `grant:` above names them all.

## A slot

```dart
import 'package:dartvel_adbirt/widgets.dart';

AdbirtSlot(slot: 'home-banner', size: '320x50')
```

| Parameter | Default | |
|---|---|---|
| `slot` | required | The slot key on the SSP dashboard. |
| `size` | `300x250` | `WxH`. The slot keeps that height (plus a 24 px caption line) from the first frame. |
| `height` | the size's height | To reserve another height. |
| `label` | `Advertisement` | The caption, and the start of the ad's accessible name. |

The ad is a link with a tooltip and a screen-reader name (`Advertisement:
<title>. <button words>`); the caption says who it is from (`Ad by
bakery.example`, or `From this app` for a house ad).

## Ads off

```dart
DV.Modules.adbirt.adsOff = true;   // a paying member
```

This is the framework's one switch (`DVAdsOff`): `DV.Ads.adsOff` and
`DV.Modules.googleAds.adsOff` are the same value. It is kept on the device.
While it is on, every slot takes no space and nothing is asked for.

## With Google ads

Mount `dartvel_google_ads` too and give its slot this one as the fallback:
Google first, Adbirt where Google cannot show an ad (desktop, embedded) or
has none.

```dart
GoogleAdSlot(
  adsenseSlot: '1234567890',
  height: 90,
  fallback: (context) => const AdbirtSlot(slot: 'home-banner', size: '728x90'),
)
```

## What is sent where

1. The device asks the SSP: `GET https://ssp.sigmadev.digital/v1/ad?app&slot&size&uid&page`.
   `uid` is a random id made on the device and kept there, never a name or an
   email; the SSP uses it for its frequency cap.
2. When the SSP's answer names an Adbirt serve address, the device asks
   Adbirt (`dsp.adbirt.com/api/serve`) itself, so Adbirt sees the visitor's
   own country. On a fill it shows Adbirt's ad; otherwise the house ad, and
   tells the SSP about the no fill.
3. Once the ad has been half visible for one second, the device calls
   Adbirt's view links (they credit the publisher) and the SSP's count, once.
4. A tap opens the SSP's click link, which counts it and sends the visitor
   to Adbirt's click link and on to the advertiser.

No cookies are set or read. Nothing is asked for on the server: a
server-rendered page holds the labelled, empty box. Ads are plain fields
(title, text, picture, button), never advertiser HTML or scripts.
`DARTVEL_OFF=module:adbirt` switches the module off until the server
restarts without it.
