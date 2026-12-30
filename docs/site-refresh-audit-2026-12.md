# dartvel.dev refresh audit, 10 December 2026

The owner said the site is "really old compared to where things currently are".
This is what was stale, wrong or missing on 10 December 2026, measured against the
repository at Dartvel 3.50.4 (code, tests, `CHANGELOG.md`, `docs/spec-status.json`,
`docs/build-targets.md`, `docs/studio/PARITY.md`) and, for competitors, against each
competitor's own current documentation. The live site ran release
`20261205205748-23b3618e`, built at Dartvel 3.50.0.

## What the audit found, in short

- The mechanics were already current. The version is one constant (`kDartvelVersion`,
  already 3.50.4 on main), spec counts come from constants, and most docs pages were edited
  through 3.50.x. The site was old in its story, not in its version string.
- Home, Features, Studio and Cloud told the September story. None of them mentioned
  SSR-first rendering (on by default since 3.47.11), the Flutter 3.50 floor and the move to
  `material_ui`, link previews and social cards, first-party consented analytics, the Studio
  Analytics and Platforms screens, hosted Cloud builds, or Cloud OTA.
- Several statements were false today: Cloud "not open yet", "no hosted build service",
  `dartvel deploy --store play --cloud`, "6 packages on pub.dev" (10), the brew install as the
  first command for every visitor (the formula is Linux only), the Features platform counts,
  Privacy and Terms saying Cloud is not open.
- Several docs areas had no page: over-the-air updates, a Studio guide (the Studio sidebar
  group existed and was empty), Cloud builds, upgrading and the version rule, SSR-first,
  analytics and consent, and a changelog.
- Comparison pages were stamped 25 September. Facts moved since (Expo renamed its services,
  Bubble native mobile left beta, Laravel Vapor closed to new sign-ups, PocketBase is v0.43),
  and several Dartvel-side lines overclaimed.
- The TUI and the CLI built in Dartvel are on an unmerged branch (PR #367) and are not in
  3.50.4, so the site does not mention them.

## Marketing pages

| Page | Stale or wrong | Missing |
|---|---|---|
| `/` | 6 packages (10 on pub.dev); brew first for every OS; "Cloud builds: no hosted build service"; 7 paid targets (12); "Flutter SDK you already have" ignores the 3.50 floor; unsourced PocketBase and EAS claims; mixed tagline | SSR-first first frame, link previews and social cards, Flutter 3.50 and `material_ui`, Cloud hosting, working install on macOS and Windows |
| `/features` | Platform card counts (Linux 69, Windows 47, web 50, macOS 42, iOS 41, Android 63 of 120); spec counts typed as words; Studio card history/drag wording; Web Server Rendering record behind the code | records for SSR-first, interaction analytics, social cards, link previews |
| `/studio` | "All ten sections" (15 screens); screenshot claim "a job retakes them" (job cannot run, shots dated 28 Sep); "Planned: interactive before Flutter loads" (mostly delivered by SSR-first); Pro said built while `/cloud` said planned | Analytics and Platforms screens, where Studio stands against Figma, Webflow, Bubble and Power Apps (PARITY.md) |
| `/cloud` | "builds not open yet"; Tizen and `vscode` as examples (refused by the service); store upload and "publishes when it succeeds" (refused); OTA on Cloud badged planned (live since 4 Dec) | which targets build today and which do not |
| `/flutter-without-a-mac` | Expo service names; Expo Go needs an Apple Developer account and TestFlight for the current SDK | Cloud iOS and macOS builds on paid plans, with limits |
| `/privacy`, `/terms` | "Cloud and Studio Pro are not open yet", "terms will be published before anyone can buy", dated 1 Oct | refund and cancellation terms (owner approved 30 Dec, on `/terms`) |

## Docs pages (existing)

Nine statements were wrong and about twenty topics were missing. Examples: desktop is on by
default in `dartvel create`; `native-access` taught deprecated capitalised names; `routing` said
social cards are PNG (JPEG); `web-hosting` described the splash as the first thing a visitor
sees; `building` omitted the `mcu` target and misdescribed the `sony-elinux` image formats;
`cache` still said "Since 0.11.5"; `tenancy` pointed at an Organizations page that does not
exist; `graphql` claimed server-side model fields the spec records as client-only;
`monitoring` contradicted itself on analytics events; `adopting` lacked the `material_ui`
migration; `kSpecDesigned` was 1 (2 in the spec); the `yaml-theme` sample existed only in the
generated file. Added: requestTimeoutSeconds, link-preview and analytics endpoints, Android
home apps and `closeApp`, the image context menu, store package formats, build flags.

## New docs pages

`/docs/updates`, `/docs/studio`, `/docs/cloud-builds`, `/docs/upgrading`, `/docs/ssr-first`,
`/docs/analytics`, `/docs/changelog` (generated from `CHANGELOG.md`, with a test that fails
when it is stale). The sidebar item "Releases" is renamed "Rollouts and flags", because it is
about flags, not release notes; the route stays.

## Comparison pages

Every competitor claim was opened in the competitor's own docs. Verdicts and sources are in
the working audit; the changes: Expo naming and Expo Go, Laravel Vapor, Rails authentication
and Kamal, Bubble native mobile, PocketBase version, Power Apps per-app pricing, Qt licence
wording; unsourced lines removed ("hiring pool", "every host on earth", "workflow branching",
"agency network", offline cells). Dartvel-side corrections: Cloud hosting is open and paid,
extensions and `mcu` are paid targets, Android TV has no build row, `linux-cli` terminal
rendering is partial. New comparisons were added only where every competitor fact is sourced.

## Left for later

- Documenting the TUI and the CLI built in Dartvel, after PR #367 merges.
- Fresh Studio screenshots for the five screens without one (needs a web-server build, a
  signed-in Studio and a heavy slot) and a recapture of the other ten, which date from 28 Sep.
- Privacy and Terms: the refund and cancellation terms the owner approved on 30 Dec are on
  `/terms` (cancel any time, no part-month refunds, mistaken charges refunded in full within
  14 days, Flutterwave's published refund times), pinned by `cloud_claims_test`. The legal
  name and registration numbers are not repeated on the site: both pages say "made by
  SigmaDev Digital" and link to the registration page.
- Re-verifying `docs/build-targets.md` rows on Flutter 3.50 for ios, macos, windows, tvos,
  tizen and sony-elinux (only web, web-server, linux and android were re-run after 3.50).
- `docs/build-targets.md` header still names Flutter 3.44.5 and Dart 3.12.2.
