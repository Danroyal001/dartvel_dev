## Unreleased

- Add Canvas software rendering for primitive meshes with adaptive spheres, clipped perspective projection, depth sorting and flat scene lighting.
- Automatically fall back when GPU initialization fails; select auto/software/gpu through scene3d.renderer or manual installation.
- Bound large software backing rasters to reduce CPU pixel work; cache primitive geometry and batch solid face colours.
- Preserve the existing viewport controls and accessibility label. Software omits imported models, shadows and PBR textures.

## 0.11.4 — 2026-10-08

- First release: DVBox.scene renders through Flutter Scene (Flutter GPU natively, WebGL2 in browsers).
