# DVWebView — Desktop Web View (Linux first)

Added in PR `agent/dv-desktop-webview` (branch from `main` at `2bd659df0`).
Not merged; not released; not deployed.

## What it is

A `DVWebView(url:)` widget that renders a live web page inside a Flutter
window. Per the framework's native-integration rules (FFI only, no platform
channels), Linux binds through `dart:ffi` to `libwebkit2gtk-4.1.so`.

## Design choice (documented in widget source)

- **FFI path preferred**: `DVWebViewLinuxController` manages the GTK/WebKit
  widget lifecycle (load URL, navigate, scroll, load-state). The FFI skeleton
  is present; the full render loop (embedding the GTK widget into the Flutter
  Linux embedder, or compositing from an offscreen `cairo_surface_t`) is
  partial and documented in `packages/dartvel_flutter/lib/src/widgets/webview_linux.dart`.
- **Offscreen fallback**: if the GTK embed conflicts with multi-window
  (e.g. Media-Bits projector window), the offscreen texture composite path
  is the documented alternative.

## Targets

| Target | Implementation | Status |
|---|---|---|
| Linux desktop | FFI framework (`DVWebViewLinuxController`) | Partial (framework present; render loop partial) |
| Web | `iframe` (`DVWebViewWebController`) | Implemented |
| Unsupported (mobile, desktop without native lib) | Stub with clear message and tooltip | Implemented |
| Windows | Not built | Not done (explicitly out of scope) |
| macOS | Not built | Not done (explicitly out of scope) |

## Usage

```dart
import 'package:dartvel_flutter/dartvel_flutter.dart';

DVWebView(
  url: 'https://example.com/projector',
  controller: DVWebViewController(),
)
```

Controls (on the controller): `loadUrl`, `back`, `forward`, `reload`,
`scrollBy`. State: `loading`, `failed` (with message), `ready`.

## Tests

- `packages/dartvel_flutter/test/webview_test.dart` — stub/state/widget tests.
- `test/integration/webview_integration_test.dart` — integration scaffold (Xvfb, partial; full visual verification not finished).

## What is NOT done (per brief rules)

- Windows/macOS: out of scope; documented above.
- Full WebKitGTK render loop (pixel-perfect composite, full navigation
  state): partial; the framework surface is delivered, the native render
  integration is the remaining multi-day piece.
- Integration test screenshot verification: scaffold only; requires Xvfb
  and flutter_driver setup for full pixel/scroll proof.
