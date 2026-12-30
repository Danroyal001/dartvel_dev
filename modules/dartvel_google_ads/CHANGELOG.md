## 3.50.13 — unreleased

- First release: Google ads as a module. AdSense on the web and web-server builds, AdMob on Android and iOS, after the visitor's choice, on the framework's `DV.Ads` and `DVAdSlot`. `GoogleAdSlot(..., fallback:)` draws another source (such as `AdbirtSlot`) where Google cannot show an ad: desktop, embedded, or a view Google has no ad for. `testMode` uses Google's sample AdMob IDs and AdSense test ads. `DV.Modules.googleAds.adsOff` is the framework's one "ads off" switch.
