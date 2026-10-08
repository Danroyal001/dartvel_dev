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

## Step 13 — local checkpoint
Committed feature/runtime/tests/docs as 78c305c4 (SigmaDev, no trailers), no push. Browser harness now captures compositor DrawFrame trace during orbit; distinguishes this from input-event pacing and CPU recording benchmark. Preliminary private Chrome check against temporary static server at 8770 underway while corrected web-server build recompiles. Final evidence must still be from real web-server binary. Temp static server process is owned by tool session 81422 and must be stopped at cleanup.

## Step 14 — browser performance failure / corrective work
Preliminary GPU/WebGL-disabled private Chrome screenshot visibly renders street and orbit. WebGL false confirmed. Traced compositor only 6.53fps (119 frames/18.35s drag), fails 30fps target; CPU CanvasKit frame work dominates, so task not complete. Harness's console-log assertion was wrong: framework intentionally buffers logs rather than printing libraries' messages. Correcting assertion to visible/changed output and log unit checks. Optimizing Canvas vertices into consecutive uniform-colour batches to avoid expensive per-pixel vertex colour interpolation on Skia CPU while preserving triangle painter order. Must replay goldens/benchmark and rerun browser before claiming improvement.

## Step 15 — flat batching green / geometry reuse
Uniform-colour batching replayed full scene suite 20/20 including unchanged golden; recording benchmark 32.54ms/frame under shared load (still within 33.3ms but marginal). Added bounded primitive geometry cache and shared-vertex transform reuse to reduce per-frame allocations/work; validation pending. Fixture second build failed because Semantics is not const (fixed); third build now uses temporary Dart Flutter launcher adding --no-wasm-dry-run to avoid minutes spent on unrelated known Wasm incompatibility. No repository build-tool behavior changed. Real web-server browser proof still pending.

## Step 16 — cached mesh validation
Geometry cache/shared-vertex path full suite passed 20/20, recording benchmark 18.31ms/frame; injected GPU failure now also paints sphere pixels and asserts one structured fallback log. Hoisted light transforms/material channels per frame/draw and avoids copying fully inside clip polygons; exact final tests/analyzer rerun queued. Browser harness now requires screenshot change and >=30 compositor fps, correctly no longer requires library logs on console. No claim that optimized browser FPS passes yet. Corrected fixture third build underway with no Wasm dry run.

## Step 17 — optimized runtime checkpoint
Final optimized runtime suite passed 20/20 (unchanged golden), 80-mesh recording average 14.594ms/frame. Analyzer has no errors (one existing style info in shade range branch). Includes consecutive solid-colour vertex batches, bounded cached/interned geometry, shared vertex transforms, prepared lights and clip fast path. Committing optimization separately; browser 30fps remains unresolved pending optimized fixture compilation.

## Step 18 — cache key correction
Optimization committed locally as a5518087. Inspection found primitive values lack equality, so changed geometry cache keys to (shape,size,segments) to retain geometry when a reactive scene rebuild creates fresh primitive objects. Final verification needed for this small follow-up. Browser evidence still pending; no pushes.

## Step 19 — optimized web artifact
Third fixture Flutter web artifact built (294.7s), capturing 5 routes. Temporary Flutter launcher did NOT suppress Wasm dry run (output proves it ran), correcting prior assumption; investigate Snap PATH reset before final rebuild. Optimized no-WebGL browser run against temporary static artifact underway; actual server binary still pending. Latest runtime full tests 20/20 and 14.59ms CPU recording passed before value-cache-key two-line correction.

## Step 20 — optimized browser result, not yet 30fps
Optimized static-artifact no-WebGL browser run rendered street and changed pixels on orbit; traced 117 compositor frames at 16.11fps (7.385s), better than baseline6.53 but below target. Harness pacing added 16ms after synchronous CDP mouse dispatch, which can under-drive rendering; changed to continuous mouse dispatch and rerun underway. This is a methodology correction, not a claimed performance fix. Actual server build still capturing semantics. Latest CPU recording 14.59ms/frame; final mesh value-key correction remains unverified.

## Step 21 — continuous browser failure / bounded raster
Continuous-input no-WebGL run still failed 30fps (11.06fps, 120 compositor frames). Shared load varies; cannot claim success. Added bounded CPU backing raster at max90,000 pixels for large viewports (800x450 ->400x225) with Canvas image scaling; uses same geometry/camera/picking and still Canvas.drawVertices. README documents quality tradeoff. Must verify image path/golden/widget tests and final browser benchmark. Fourth fixture build running; uses real SDK Dart to preserve PATH and actually suppress unrelated Wasm dry run. Added level1 heading after prior generic heading audit failure; all fixture corrections local/temp.

## Step 22 — bounded backing image green
Targeted final raster suite passed 9/9, including scaled backing image alpha at800x450 and unchanged small golden. Recording benchmark24.01ms/frame; analyzer no errors (one style info). Current fixture web artifact lacks90000 literal, so it definitely predates backing-image change; a final rebuild is required after code settles. Fourth build still capturing semantics with corrected level1 heading. Added quality tradeoff to README; no browser FPS success claim.
