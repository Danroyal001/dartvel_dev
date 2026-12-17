# Seasonal logo: the Christmas cap

From 16 December 2026 the dartvel.dev icon wears a small red and white Santa cap, the same cap as on
sigmadev.digital and the owner's other apps. The mark is not redrawn or recoloured: the cap is a
vector composited on top (`~/fleet-34725/santa/apply.mjs` on the server, sharp). The tile is scaled
to 74% and set lower to make room; the cap stays inside the circle a maskable icon keeps.

Files changed (favicon, manifest icons, apple touch icon and splash all come from `web/icon.png`):

- `sites/dartvel_site/web/icon.png`
- `sites/dartvel_site/web/favicon.png`
- `sites/dartvel_site/web/icons/Icon-192.png`, `Icon-512.png`, `Icon-maskable-192.png`, `Icon-maskable-512.png`

The header mark is drawn in code (`lib/components/mark.dart`) and is unchanged.

## Revert after the season

`git revert` the commit that added this file (or check the six files out from its parent), then
build, diff against live and deploy as usual.
