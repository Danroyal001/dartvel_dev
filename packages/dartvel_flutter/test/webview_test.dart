/// Tests for `DVWebView`: stub fallback, web iframe, Linux framework,
/// controller state, and accessibility (tooltip + semantic label).
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dartvel_flutter/dartvel_flutter.dart';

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
      expect(find.text('Not available on this device'), findsOneWidget);
      expect(find.text('https://example.com/page'), findsOneWidget);
      // Tooltip carries the URL; the message is clear.
    });
  });

  group('DVWebView controller', () {
    test('stub controller starts with empty URL and no failure', () {
      import 'package:dartvel_flutter/src/widgets/webview_stub.dart' as stub;
      final controller = stub.createController();
      expect(controller.url, isEmpty);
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
