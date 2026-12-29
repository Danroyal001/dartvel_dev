// A message sent with the app lands on the thank-you page at its own
// address, the page a plain post lands on with scripting off: both ways of
// sending end in the same state, at the same URL.
import 'dart:convert';

import 'package:dartvel_contact/dartvel_client/dartvel_client.dart';
import 'package:dartvel_core/dartvel.dart' show DVHttpProtocol, DVHttpRequest, DVHttpResponse, DVHttpStreamedResponse, DVHttpTransport, dvUseHttpTransport;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart' show MaterialApp;

/// Stands in for the server: contactSend accepts the message.
class _Server implements DVHttpTransport {
  final List<String> asked = <String>[];

  @override
  Set<DVHttpProtocol> get supportedProtocols => DVHttpProtocol.values.toSet();

  @override
  String get name => 'contact-test';

  @override
  Future<DVHttpResponse> send(DVHttpRequest request) async {
    asked.add('${request.method} ${request.url.path}');
    final bool sending = request.url.path.endsWith('/contact/send');
    return DVHttpResponse(
      statusCode: 200,
      body: sending ? jsonEncode(<String, Object?>{'sent': true, 'message': 'Thank you. Your message has been sent.'}) : '{}',
      headers: const <String, String>{'content-type': 'application/json'},
      protocol: request.protocols.protocols.first,
    );
  }

  @override
  Future<DVHttpStreamedResponse> stream(DVHttpRequest request) async => DVHttpStreamedResponse(
        statusCode: 200,
        headers: const <String, String>{},
        body: const Stream<List<int>>.empty(),
        protocol: request.protocols.protocols.first,
      );
}

void main() {
  testWidgets('a message sent with the app goes on to the thank-you page at its own address', (WidgetTester tester) async {
    final _Server server = _Server();
    dvUseHttpTransport(server);
    addTearDown(() => dvUseHttpTransport(null));
    final GoRouter router = createDartvelRouter();
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(EditableText).at(0), 'Ada Lovelace');
    await tester.enterText(find.byType(EditableText).at(1), 'ada@example.com');
    await tester.enterText(find.byType(EditableText).at(3), 'Hello from the app.');
    await tester.pump();
    await tester.tap(find.text('Send message'));
    await tester.pumpAndSettle();

    expect(server.asked, contains('POST /api/contact/send'));
    expect(router.routeInformationProvider.value.uri.path, '/sent');
    expect(find.text('Thank you. Your message has been sent.'), findsOneWidget);
    expect(find.text('Send another message'), findsOneWidget);
  });
}
