/// Stub implementation for targets with no desktop web view support.
library;

import 'package:flutter/material.dart';

import 'webview.dart';

/// Creates a controller that does nothing.
DVWebViewController createController() => const _StubController();

/// Builds the unsupported-device message.
Widget buildWebView({
  required BuildContext context,
  required String url,
  required DVWebViewController controller,
  void Function(DVWebViewState state)? onStateChanged,
}) {
  return Tooltip(
    message: url,
    preferBelow: false,
    child: Semantics(
      label: 'Web page not available on this device',
      value: url,
      child: Container(
        color: const Color(0xFFF5F5F5),
        alignment: Alignment.center,
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            const Icon(Icons.public_off, size: 40, color: Colors.grey),
            const SizedBox(height: 16),
            const Text(
              'Not available on this device',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w500,
                color: Colors.black54,
              ),
            ),
            const SizedBox(height: 8),
            SelectableText(
              url,
              style: const TextStyle(fontSize: 12, color: Colors.black45),
            ),
          ],
        ),
      ),
    ),
  );
}

class _StubController extends DVWebViewController {
  const _StubController();

  @override
  void loadUrl(String url) {}

  @override
  void back() {}

  @override
  void forward() {}

  @override
  void reload() {}

  @override
  void scrollBy(double offset) {}

  @override
  String get url => '';

  @override
  bool get isLoading => false;

  @override
  DVWebViewFailed? get failure => null;
}
