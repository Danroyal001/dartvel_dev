# SEO pages progress

## Step 1 — context read
- Read ~/AGENTS.md, repo AGENTS.md/CLAUDE.md, brief and latest lead conversation; reviewed server STATUS.
- Branch agent/dv-seo-pages; initial working tree clean.
- Latest user overrides brief: local commits only; no push/PR/merge/publish/deploy/messages. No sub-agents.
- Existing sitemap filtering covers guards, excludes, module mounts and host URLs; reuse it for public discovery outputs.
- Next: tests first for llms output, generated themed sitemap page and icon replacement; package tests and browser verification.
- Tests: not yet run. Blockers: none identified.

## Step 2 — llms discovery and shared filtering
- New llms test observed failing (missing dvLlmsTxt); implementation now passes that case.
- Both web output writers emit llms.txt using the sitemap's guarded/excluded/module filters, page titles/descriptions and canonical URLs.
- Extracted one public-discovery filter for XML and text; duplicate routes are deduplicated.
- Integration compile check caught static writer scope differences; corrected to its existing SEO settings.
- Next: validate generated sitemap page and icon replacement; broader CLI checks.

## Step 3 — themed sitemap (in progress)
- New generator test observed failing: no /sitemap route.
- Added default generated page entry, typed target, normal shell/layout/SEO and deferred Flutter body; custom /sitemap overrides it.
- Body uses app Theme, semantic headings, tooltips and DVNavLink; no handwritten HTML.
- Tests running. Remaining: resolved model paths, footer discovery, browser proof.

## Step 4 — app icons
- Icon tests observed failing (missing template_icons API).
- Added Flutter stock-image SHA-256 detection (favicon, regular and maskable icons), declared dartvel.icon / legacy pwa.icon / assets/icon.png source, manifest-size generation, custom-art preservation and DV-ICON diagnostics.
- Replaced older unconditional PWA-icon generation in build flow with the artwork-aware writer; favicon applies with PWA disabled too.
- Shared heavy-build slots are busy with other server work; focused tests queued through ~/heavy.sh. No external operations performed.

## Step 5 — focused verification and documentation
- All 30 focused CLI tests passed (human sitemap, llms, icon diagnostics/sizes, existing guard and sitemap tuning coverage).
- Build now refreshes the generated sitemap from resolved static data-model paths before Flutter compilation; web-server uses the same resolved list.
- llms.txt is emitted without requiring siteUrl (relative links), falls back to pubspec description, and module exclusions are shared across discovery outputs.
- README, spec and site routing docs updated; site footer links typed DVRoutes.sitemap; site declares its existing web/icon.png artwork.
- Next: analyzer, broader CLI suite, real web-server/browser fixture and live comparison. No blockers beyond shared build-slot queue.

## Step 6 — integration checks
- Broader tests exposed a new host-config integration type error (parser returns a record); fixed by taking .hosts. These were compile failures, not baseline failures.
- Added a privacy regression test for resolved records behind a parameterized guard; watched it fail (/orders/one was disclosed), then extended the shared filter to carry the guard through resolution.
- Isolated generic fixture created at /tmp/dv-seo-fixture (local path dependencies, stock Flutter web icons, real declared artwork); pub resolution queued/running for actual web-server/browser verification.
- Next: rerun checks, commit discovery and artwork atomically, build fixture. No live writes.

## Step 7 — broader results
- 74 broader checks passed; two description tests failed after adding a synthetic sitemap description. Existing reader can scan across class boundaries, misattributing that description to a preceding page with no description. Removed the unnecessary synthetic description; kept tests unchanged.
- New resolved-guard privacy regression now passes.
- Analyzer reported no errors/warnings (one existing informational lint).
- Fixture pub resolution passed; web-server build queued through heavy.sh. Maskable safe-zone regression test is queued before changing icon composition.

## Step 8 — icon regression coverage
- Maskable safe-zone test failed as intended (corner contained artwork instead of background).
- Added 80% safe-zone composition using app PWA background; custom files remain preserved.
- Added artwork preflight before Flutter compilation so missing/invalid artwork fails early with DV-ICON rather than after an expensive build.
- Full CLI suite running locally; fixture web-server build started, generation in progress.

## Step 9 — additional verification
- Added realistic stock-template replacement and custom-art preservation assertions using the preview app's committed Flutter template PNGs.
- No framework default footer exists; linked the site's existing footer instead using typed DVRoutes.sitemap.
- Existing sitemap XML/XSL rendering remains intact; only shared privacy selection is reused.
- Tests/build still running; next checkpoint is focused regression result and first atomic local commits.

## Step 10 — live comparison
- Read-only local HTTPS comparison against current dartvel.dev: /sitemap = 404, /llms.txt = 404, /favicon.png = 200.
- Live favicon SHA-256 528e582ccf092f2411de746bee44e70d250f9384c9ec12c34915df6f70b86f1c matches the site's custom source favicon; it must remain unchanged.
- Retained legacy web/icon.png source fallback after assets/icon.png to avoid breaking existing app artwork; explicit dartvel.icon and legacy pwa.icon still take precedence.
- Full CLI suite / fixture compilation continue through shared heavy slots. No live site changes.

## Step 11 — real build caught a page contract issue
- Focused regressions: 12/12 passed, including maskable safe zone, privacy and unchanged description tests.
- First actual web compile failed: generated class-page wrapper calls loadData, but sitemap body extended StatelessWidget. Changed body to extend DartvelPage, supplying its normal inherited loadData contract.
- Fixture pages also needed explicit Flutter type imports; corrected fixture only.
- Next: repeat web-server build, finish suite, browser evidence. The failed compile is retained in /tmp/dv-seo-fixture-build.log.

## Step 12 — saved artwork slice
- Local atomic icon commit: be5d22ffd (SigmaDev (Σ), noreply identity; no AI trailers). No push.
- Discovery changes remain uncommitted while real build verification continues.
- Added readable fallback labels for pages without explicit titles (Home, Sign up rather than raw paths).
- Focused rerun and second fixture build are waiting for a heavy slot while the full CLI suite and another server build run. Latest full-suite count: 366 passing, no failures yet.

## Step 13 — review cleanup
- Formatted new files and newly added helper sections without reformatting unrelated legacy source.
- Isolated browser probe prepared in Dart using a separate Chrome process; it will record server HTML find/selection/Tab/accessibility, hydrated light/dark screenshots and packed discovery responses.
- No additional changes to live services, shared browser tabs or other worktrees.

## Step 14 — stopped obsolete full-suite snapshot
- Full run reached 472 passes and one failure: crash_reporting_client compiled a sitemap body from the old StatelessWidget implementation (the same loadData issue already caught and fixed by the fixture build).
- Interrupted that run with SIGINT because its test process had loaded the old generator before the fix; continuing would only test obsolete code. No test expectations changed.
- Will rerun affected compile integration and the final CLI suite after the module privacy check/fix and fixture compile. Baseline comparison is reserved for failures that remain on final code.

## Step 15 — inherited module privacy fixed
- New module regression failed as intended: the router guarded inherited module pages but omitted /store from its guarded discovery list.
- Added inherited module routes to that same generated guarded list, so sitemap.xml, /sitemap and llms.txt all hide them.
- Focused current-code checkpoint passed 12/12. Spec-status validation passed (116 sections, 106 labelled, all evidence present); no-Python check passed (3848 tracked files).
- Second real web-server fixture build has begun; awaiting compilation/capture/browser evidence.

## Step 16 — final affected-package suite
- Selected all 59 CLI test files covering routing/generation, sitemap/SEO, PWA/favicon, static paths, modules, deferred pages and server asset/binary packing for the final-code suite.
- This targets the affected surfaces directly; the earlier entire-CLI run remains explicitly incomplete (472 passes, obsolete-code compile failure, interrupted).
- Current code frozen pending focused/affected suite and real web-server/browser results; remaining changes will respond to actual failures only.

## Step 17 — real compilation passes
- Corrected fixture successfully completed Flutter web compilation (184.6s); no sitemap type error remains.
- Pipeline is capturing semantics for 7 routes before discovery/icon output and server packing.
- Existing nonfatal Flutter warnings: JS interop wasm dry-run incompatibility and absent optional Cupertino font; this is a JavaScript web build, not wasm.
- Next: inspect /sitemap capture, run packed server and isolated browser probe; await current affected suites.

## Step 18 — fixture isolation
- Set the fixture's backendHost to 127.0.0.1 before server compilation (and updated its already-generated backend config). The verification server will listen only on loopback, on a dedicated DARTVEL_PORT.
- Semantics captures for the existing routes are being written normally; /sitemap is next in the capture list.
- No public service, deploy command or network-facing fixture has been started.

## Step 19 — accessibility and metadata checks
- Real capture completed 7/7, including /sitemap. Sitemap has headings and passes the accessibility gate.
- Fixture / and /about lacked semantic headings and correctly failed the gate; added heading semantics to those fixture-only pages before rebuilding (no bypass).
- Review found the title reader shares the description reader's class-boundary hazard for untitled pages. Added a minimal behaviour regression asserting the following sitemap's title/description cannot be borrowed by an earlier page. Running it red before fixing the reader.
- Next: fix proven metadata issue, final focused tests, rebuild and browser probe.

## Step 20 — affected-suite findings
- Suite exposed a placement issue: framework sitemap body was in the directory reserved for lowered application page bodies, breaking existing one-body/no-body behavior checks.
- Moved the framework file beside router.g.dart instead. Existing lowering tests stay unchanged; framework pages and lowered application body libraries now retain their existing responsibilities.
- web_server_binary fixture now supplies real generated artwork because the new no-missing-icon contract intentionally rejects its previously iconless app; missing-artwork behavior is covered separately by DV-ICON tests.
- Module harness corrected to actually pass discovered mounts (previous red result lacked a mounted route); added an assertion that /store exists, and replaying against pre-fix code.
