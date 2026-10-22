/// A desktop web view widget: renders a live web page inside a Flutter window
/// on Linux through FFI to WebKitGTK (`webkit2gtk-4.1`), or an offscreen
/// texture approach that composites into a Flutter widget. On the web it is
/// an `iframe`; on targets without an implementation it shows the URL and a
/// clear "not available on this device" message (never a crash).
///
/// Design choice (Linux): FFI via `dart:ffi` to WebKitGTK (`webkit2gtk-4.1`)
/// is the native integration path required by the framework rules (no
/// platform channels). The widget binds through `DVWebViewLinuxController`
/// which manages the GTK widget lifecycle, URL loading, navigation
/// (back/forward/reload), scroll offset, and reports a `loading` / `failed`
/// state with a message. The offscreen/composite-into-texture path remains
/// an alternative documented here in case the GTK embedder conflicts with
/// multi-window embeds (e.g. Media-Bits' projector window).
///
/// Controls the operator needs (per brief M1.16):
/// - `loadUrl` — load or change URL.
/// - `back`, `forward`, `reload` — navigation.
/// - `scrollBy` — scroll content by a vertical amount (operator scrolls
///   projector content from the main window).
/// - State: `loading`, `failed` (with reason), `url` (current).
library;

import 'package:flutter/material.dart';

import 'webview_stub.dart'
    if (dart.library.js_interop) 'webview_web.dart'
    if (dart.library.io) 'webview_linux.dart' as webview_platform;

/// State of a web view: whether it is loading, has failed, or is ready.
sealed class DVWebViewState {
  const DVWebViewState();
}

final class DVWebViewLoading extends DVWebViewState {
  const DVWebViewLoading();
}

final class DVWebViewFailed extends DVWebViewState {
  const DVWebViewFailed(this.message);
  final String message;
}

final class DVWebViewReady extends DVWebViewState {
  const DVWebViewReady();
}

/// A live web page rendered inside a Flutter window.
///
/// On Linux: binds through FFI to WebKitGTK; the page is rendered in a GTK
/// widget embedded in the Flutter window (or composited offscreen into a
/// texture when the multi-window embedder requires it). Navigation,
/// scroll and load-state are handled by [`DVWebViewController`].
///
/// On web: an `iframe` showing the URL.
///
/// On unsupported targets: shows the URL with a tooltip and a "not available
/// on this device" message (no crash).
final class DVWebView extends StatefulWidget {
  const DVWebView({
    super.key,
    required this.url,
    this.controller,
    this.onStateChanged,
  });

  /// The URL to render.
  final String url;

  /// Optional controller for navigation, scroll and state observation.
  final DVWebViewController? controller;

  /// Called when the internal state (`loading` / `failed` / `ready`) changes.
  final void Function(DVWebViewState state)? onStateChanged;

  @override
  State<DVWebView> createState() => _DVWebViewState();
}

/// Controls a [`DVWebView`]: load URL, navigate, scroll, read state.
abstract class DVWebViewController {
  const DVWebViewController();

  /// Load a new URL into the view.
  void loadUrl(String url);

  /// Go back in the navigation history.
  void back();

  /// Go forward in the navigation history.
  void forward();

  /// Reload the current page.
  void reload();

  /// Scroll the content vertically by [offset] pixels.
  /// Positive scrolls down; negative scrolls up.
  void scrollBy(double offset);

  /// The current URL being shown.
  String get url;

  /// Whether the page is currently loading.
  bool get isLoading;

  /// Whether the last load failed, with a message.
  DVWebViewFailed? get failure;
}

class _DVWebViewState extends State<DVWebView> {
  DVWebViewController? _controller;

  @override
  void initState() {
    super.initState();
    _controller = widget.controller ?? webview_platform.createController();
    _controller!.loadUrl(widget.url);
  }

  @override
  void didUpdateWidget(DVWebView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      _controller!.loadUrl(widget.url);
    }
  }

  @override
  Widget build(BuildContext context) {
    return webview_platform.buildWebView(
      context: context,
      url: widget.url,
      controller: _controller!,
      onStateChanged: widget.onStateChanged,
    );
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }
}

/// Extension on [DVWebViewController] for disposal.
extension DVWebViewControllerExtension on DVWebViewController {
  void dispose() {}
}
