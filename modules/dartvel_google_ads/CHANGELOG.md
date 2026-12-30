## 3.50.13 — unreleased

- First release: Google ads as a module. AdSense on the web and web-server builds, AdMob on Android and iOS, after the visitor's choice, on the framework's `DV.Ads` and `DVAdSlot`. `GoogleAdSlot(..., fallback:)` draws another source (such as `AdbirtSlot`) where Google cannot show an ad: desktop, embedded, or a view Google has no ad for. `testMode` uses Google's sample AdMob IDs and AdSense test ads. `DV.Modules.googleAds.adsOff` is the framework's one "ads off" switch.
- The module links the Google Mobile Ads SDK (`google_mobile_ads`) and installs the AdMob banner itself on Android and iOS: an app writes no banner code and edits no native folder. The build writes Google's sample app ID when none is set, since the SDK stops an app without one.
- Debug and profile builds always ask for test ads; release builds use the configured IDs (`testMode` keeps test ads in release too). A publisher ID can be given as AdSense shows it (`pub-…`).
