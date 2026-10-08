# CPU scene fallback progress

## Step 1 — context read
Read server handbook, repository AGENTS.md/CLAUDE.md, brief and latest lead conversation; current branch `agent/dv-scene-cpu`, clean initial checkout. Explicit user scope overrides automatic push/PR rules: local commits only, no messages, deployment or publishing.

Done: initial context and scene package discovery.
Next: inspect renderer/core mesh geometry and CLI generator; add failing behavioural tests, implement CPU projection/shading and automatic selection, verify browser/performance and update docs.
Tests: none yet.
Blockers: none known.

## Step 2 — renderer contract and test
Inspected canvas adapter, asset lifetime, right-handed scene camera and GPU root flip. Added first pixel assertion for a box; test queued behind shared heavy-build slots (not yet run). Next: confirm intended missing-renderer failure before implementation. Shared server build capacity currently occupied; duplicate queued attempts cancelled by PID.

## Step 3 — CPU raster path
First test failed for intended missing DVSoftwareSceneRenderer (compiler and analyzer). Implemented primitive geometry, adaptive spheres, world transforms, camera projection, back-face culling, near/far clipping, per-triangle depth sort, Lambert directional/point/spot lights, emissive/opacity and Canvas vertices. Verification next; automatic adapter still pending. No claim of completed/performance/browser verification yet.

## Step 4 — selection adapter
Added per-viewport automatic GPU/software selection, listener forwarding and renderer lifetime cleanup; install accepts auto/software/gpu. CPU pixel test still running; CLI regression tests now cover explicit software and invalid values before generator change. Shared builds/analysis slow. Next: results, generator option, broader raster tests, browser fixture/performance, docs. Automatic selection tests still needed (implementation preceded these; record this TDD gap honestly).

## Step 5 — generator red/green
CLI tests failed as intended: software config still emitted default install; invalid renderer generated successfully. Implemented validated auto/software/gpu generation. CPU compile exposed two errors (collection spread and observability import), now fixed; analyzer has no errors (style infos). Broader pixels test sphere/orbit/lights, plus injected GPU failure; full package tests queued. Next: run validation, commit coherent runtime/generator slice, browser fixture and docs.

## Step 6 — initial runtime green
Full dartvel_scene suite passed 15/15, including opaque box pixels, visible sphere, orbit pixel change, directional light brightness and injected throwing GPU initialization. Package analyzer no errors (six style infos). Added bounded 80-mesh CPU Canvas benchmark; full frame/browser FPS still pending. CLI green rerun and isolated web-server build running/queued via heavy.sh. Corrected initial fixture build working directory before it ran; fixture is temporary and excluded from commits.

## Step 7 — verification underway
Browser fixture web-server build reached Flutter release compilation. Added raster golden for lit box/sphere and 80 mixed primitive paint benchmark, update run queued. Avoided unrelated formatting changes in existing GPU adapter. Next: validate CLI/full tests, inspect golden, commit runtime, then complete docs/browser/performance evidence.

## Step 8 — docs
Updated scene README, unreleased changelog, site 3D docs and spec-status evidence; regenerated spec-gaps (105 sections). Kept Partial status; documented imported-model/texture/shadow/PBR omissions, painter artifacts, and Flutter Canvas requirement. Golden/benchmark run and browser release build in progress; CLI test rerun waiting on shared slots. No commits/pushes/deployment yet.

## Step 9 — renderer/generator evidence
CLI renderer-generation suite passed 5/5 after intended failures. Golden update tests passed 6/6; inspected lit box/sphere PNG. 80 mixed primitives averaged 21.335 ms/frame in Flutter-test CPU Canvas recording (raster/compositor excluded, not browser FPS). Added viewport test for unchanged semantics + orbit drag, full scene rerun queued. Spec checker running. Web-server fixture still release-compiling. Next: pass viewport/golden replay, local feature commit, browser evidence/performance.

## Step 10 — release artifact and browser harness
Fixture Flutter web release artifact built successfully (312.7s), web-server build now capturing semantics. Added Dart browser evidence tool in CLI package (uses existing puppeteer dependency): launches private Chrome with --disable-gpu --disable-webgl --disable-software-rasterizer, captures before/after orbit and verifies unavailable WebGL plus fallback log. Does not measure FPS yet; input-event rate is explicitly not rendered FPS. Golden inspected. Spec check passed 115 sections/105 labelled/all evidence present. Full scene/widget rerun still queued on shared heavy slots.

## Step 11 — fixture audit correction
First web-server build captured 5/5 routes but failed accessibility audit: fixture had no page heading. Added semantic heading and restarted fixture build. This is a temporary sample correction, not a framework issue. CLI renderer tests 5/5 green, initial scene package 15/15 green; golden/benchmark update 6/6 green. Awaiting final scene widget/golden replay and second web-server build. No browser screenshot or browser FPS proof yet.

## Step 12 — full runtime green / first atomic commit
Full dartvel_scene suite passed 20/20: golden replay, depth ordering, emissive pixels, orbit/light/sphere checks, injected GPU failure and widget orbit/semantics all green. 80-mesh benchmark rerun 14.633 ms/frame (CPU Canvas recording only). CLI 5/5 and spec check green. Committing verified runtime/generator/docs slice locally now; browser evidence tool remains for next evidence slice. Next: corrected web-server build and real no-WebGL Chrome/performance measurement. No pushes.
