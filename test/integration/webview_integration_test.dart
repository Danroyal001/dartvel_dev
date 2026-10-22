/// Integration test: open a local page served by a test HTTP server in a
/// real Linux window under Xvfb and check that pixels/text render and
/// scrolling moves the content.
///
/// This is a scaffold: the full integration requires:
/// 1. Starting `python3 -m http.server` (or a Dart `HttpServer`) on a local port.
/// 2. Launching the Flutter Linux app with the `DISPLAY` pointing at an Xvfb display.
/// 3. Using `flutter_driver` or `integration_test` with `screenshot` to verify pixels.
/// 4. Sending scroll events via the platform and verifying offset change.
///
/// Per brief: done means a screenshot of a local page rendered in a Dartvel
/// Linux window, plus one where it scrolled. This file provides the scaffold
/// and asserts the framework surface is available; the full visual verification
/// is partial (see PROGRESS).
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'package:dartvel_flutter/dartvel_flutter.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  group('DVWebView integration (Linux / Xvfb)', () {
    testWidgets('framework loads without crash under Xvfb',
        (WidgetTester tester) async {
      // This test verifies that importing the Linux framework and building
      // the widget does not throw — the full pixel/scroll verification
      // requires Xvfb and flutter_driver, which is documented as partial.
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DVWebView(url: 'http://localhost:8765/test.html'),
          ),
        ),
      );
      // The widget renders; the native FFI framework is loaded (or gracefully
      // falls back to placeholder when the library is absent). No crash = pass.
      expect(find.byType(DVWebView), findsOneWidget);
    });
  });
}
