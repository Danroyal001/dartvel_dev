import 'package:dartvel_contact/dartvel_client/dartvel_client.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart' show MaterialApp;

void main() {
  testWidgets('the thank-you page says the message was sent and links back to the form', (WidgetTester tester) async {
    final GoRouter router = createDartvelRouter();
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    router.go('/sent');
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Thank you. Your message has been sent.'), findsOneWidget);
    expect(find.text('Send another message'), findsOneWidget);

    await tester.tap(find.text('Send another message'));
    await tester.pumpAndSettle();
    expect(find.text('Get in touch'), findsOneWidget);
  });
}
