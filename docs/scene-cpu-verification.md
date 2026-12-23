# Software scene verification

The CPU fallback uses the existing `DVBox.scene` viewport. It supports primitive
meshes and flat lights; imported models, textures and shadows require the GPU
renderer. Flutter still needs a Canvas backend.

## Workload and method

The local fixture copies Wahala's `lib/components/area_scene.dart` unchanged,
uses three kiosks, traffic and supplied electricity, and constrains the viewport
to 800×450. It draws 62 meshes. Its route has a semantic level-one heading and
the street's existing accessibility label. Build it with `dartvel build web-server`
and run the resulting embedded server locally; no deployment is involved.

The native benchmark forces GPU initialization failure, warms up five frames,
then measures 35 changing-camera frames through Canvas recording, image raster
and pixel readback. This measures more than recording, but includes readback
that a normal viewport does not need.

`packages/dartvel_cli/tool/scene_cpu_browser_check.dart` opens a private Chrome
with `--disable-gpu --disable-webgl --disable-software-rasterizer`, checks HTTP200
and server-rendered heading/label, saves before/after drag screenshots, and traces
120 continuous mouse updates. FPS is unique compositor `DrawFrame` timestamps,
not input-event rate or requestAnimationFrame callbacks. It also records two
seconds of idle frames and an accessibility snapshot. The tool fails below30fps.
Set `CHROME_EXECUTABLE` to use another installed Chrome binary.

## Baseline (2026-10-09)

The starting commit `be0a8f1d` used a synchronous400×225 backing image scaled to
800×450. A fresh run measured24.195ms/native frame including raster/readback and
12.484 compositor fps in Chrome (112frames,9.082seconds of input). It rendered
visibly and orbit changed the screenshot, but failed30fps. Earlier runs on this
shared server measured45.72ms native and5.919fps browser; host variation is large.
See [baseline result](evidence/scene-cpu/baseline-browser.json).

Final comparisons and verification will be recorded here after the experiments.
