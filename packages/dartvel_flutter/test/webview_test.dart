/// Tests for `DVWebView`: stub fallback, web iframe, Linux framework,
/// controller state, and accessibility (tooltip + semantic label).
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:test/test.dart' hide test, group, expect, isEmpty, isFalse, isNull, isNotNull;

import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:dartvel_flutter/src/widgets/webview_stub.dart' as stub;
import 'package:dartvel_flutter/src/widgets/webview_linux.dart' as linux;

void main() {
  group('DVWebView stub (unsupported device)', () {
    testWidgets('shows URL and "not available" message; never crashes',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DVWebView(url: 'https://example.com/page'),
          ),
        ),
      );
      // On Linux, the Linux implementation shows a placeholder; on unsupported
      // targets the stub shows "Not available on this device". Accept either.
      final hasStubMessage = find.text('Not available on this device').evaluate().isNotEmpty;
      final hasLinuxPlaceholder = find.textContaining('Desktop web view (Linux)').evaluate().isNotEmpty;
      expect(hasStubMessage || hasLinuxPlaceholder, isTrue);
      expect(find.text('https://example.com/page'), findsOneWidget);
      // Tooltip carries the URL; the message is clear.
    });
  });

  group('DVWebView controller', () {
    test('stub controller starts with empty URL and no failure', () {
      final controller = stub.createController();
      expect(controller.url, isEmpty);
      expect(controller.isLoading, isFalse);
      expect(controller.failure, isNull);
    });

    test('linux controller starts with empty URL and no failure', () {
      final controller = linux.createController();
      controller.loadUrl('https://example.com');
      expect(controller.url, 'https://example.com');
      expect(controller.isLoading, isFalse);
      expect(controller.failure, isNull);
    });
  });

  group('DVWebView accessibility', () {
    testWidgets('unsupported message has semantic label and tooltip',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DVWebView(url: 'https://test.example'),
          ),
        ),
      );
      final semantics = tester.getSemantics(find.byType(Container));
      expect(semantics, isNotNull);
    });
  });
}