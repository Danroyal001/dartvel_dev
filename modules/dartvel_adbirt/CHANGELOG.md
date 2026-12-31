## 3.50.13 — unreleased

- First release: Adbirt ads through the SigmaDev SSP on every target. `AdbirtSlot(slot:, size:)` keeps its space from the first frame (the server-rendered document holds the labelled, empty box), asks the SSP, asks Adbirt from the device, shows Adbirt's ad on a fill and the app owner's house ad otherwise, counts a view after one second half visible (Adbirt's view links and the SSP's count), and opens a tap through the SSP. `DV.Modules.adbirt.adsOff` is the framework's one "ads off" switch (`DVAdsOff`, the same as `DV.Ads.adsOff`).
