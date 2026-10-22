/// Web implementation: an iframe rendering the URL.
library;

import 'package:flutter/material.dart';
import 'package:web/web.dart' as web;

import 'webview.dart';

/// Creates a controller backed by a web `iframe` element.
DVWebViewController createController() => DVWebViewWebController();

/// Builds the iframe widget.
Widget buildWebView({
  required BuildContext context,
  required String url,
  required DVWebViewController controller,
  void Function(DVWebViewState state)? onStateChanged,
}) {
  final DVWebViewWebController webController =
      controller is DVWebViewWebController
          ? controller
          : DVWebViewWebController();
  webController.loadUrl(url);
  return HtmlElementView(
    viewType: webController.id,
  );
}

class DVWebViewWebController extends DVWebViewController {
  DVWebViewWebController() {
    final web.HTMLIFrameElement iframe = web.document.createElement('iframe')
        as web.HTMLIFrameElement;
    iframe.style.border = 'none';
    iframe.style.width = '100%';
    iframe.style.height = '100%';
    iframe.allowFullscreen = true;
    web.document.body!.appendChild(iframe);
    _iframe = iframe;
    _id = 'dv_webview_${_counter++}';
  }

  static int _counter = 0;
  late final String id = _id;
  late final String _id;
  late web.HTMLIFrameElement _iframe;

  @override
  void loadUrl(String url) {
    _iframe.src = url;
  }

  @override
  void back() {
    web.window.history.back();
  }

  @override
  void forward() {
    web.window.history.forward();
  }

  @override
  void reload() {
    _iframe.contentWindow?.location.reload();
  }

  @override
  void scrollBy(double offset) {
    final web.Window? win = _iframe.contentWindow;
    if (win != null) {
      win.scrollBy(web.ScrollToOptions(left: 0, top: offset));
    }
  }

  @override
  String get url => _iframe.src;

  @override
  bool get isLoading => false; // iframe reports loading via load events

  @override
  DVWebViewFailed? get failure => null;
}
