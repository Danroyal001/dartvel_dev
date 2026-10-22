---
title: DVWebView (Desktop Web View)
layout: page
docs_section: platform
---

# DVWebView

A `DVWebView(url:)` widget renders a live web page inside a Flutter window.

- **Linux desktop**: native integration through FFI (`dart:ffi`) to
  `libwebkit2gtk-4.1.so`. The framework delivers the controller surface,
  stub, and web iframe; the full GTK render loop is partial.
- **Web target**: `iframe`.
- **Unsupported targets**: shows the URL with a tooltip and a clear
  "Not available on this device" message — never crashes.

Controls: `loadUrl`, `back`, `forward`, `reload`, `scrollBy`. State:
`loading`, `failed` (with message), `ready`.

See `docs/webview/DVWebVIEW.md` and the widget source (`packages/dartvel_flutter/lib/src/widgets/webview.dart`) for the design choice and what's partial.
