// Every form's spam protection on the device (dartvel.forms): the form asks
// the server for a stamp when it is drawn, its submission carries the stamp
// and the document's honeypot to the server, and a filled honeypot is
// refused before anything is sent.
import 'dart:convert';

import 'package:dartvel_core/framework.dart' show dvFormProofHeaders;
import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dartvel_flutter/src/widgets/form_spam_guard.dart' show DVFormSpamGuard;
import 'package:dartvel_flutter/src/widgets/password_reveal.dart' show DVServerFieldState, dvServerField;
import 'package:material_ui/material_ui.dart';

class Note {
  const Note({required this.id, required this.text});

  final String id;
  final String text;

  Map<String, Object?> toJson() => <String, Object?>{'id': id, 'text': text};

  static Note fromJson(Map<String, Object?> json) =>
      Note(id: json['id']! as String, text: json['text']! as String);
}

/// A server that hands out numbered stamps and records every request.
class StampServer {
  int issued = 0;
  final List<DVHttpRequest> requests = <DVHttpRequest>[];

  Future<DVHttpResponse> send(DVHttpRequest request) async {
    requests.add(request);
    if (request.url.path.endsWith('/forms/stamp')) {
      issued++;
      return DVHttpResponse(
        statusCode: 200,
        body: jsonEncode(<String, Object?>{
          'enabled': true,
          'stamp': 'stamp-$issued',
          'minimumMs': 2000,
          'challenge': null,
        }),
      );
    }
    if (request.url.path.endsWith('/auth/sign-up')) {
      return DVHttpResponse(
        statusCode: 422,
        body: jsonEncode(<String, Object?>{'error': 'form_refused', 'message': 'x'}),
      );
    }
    return const DVHttpResponse(statusCode: 404, body: '');
  }
}

void main() {
  late StampServer server;

  setUp(() {
    dvModelFactories.clear();
    dvModelSerializers.clear();
    dvModelDeserializers.clear();
    registerDVModelFactory<Note>(() => const Note(id: '', text: ''));
    registerDVModelSerializer<Note>((Note note) => note.toJson());
    registerDVModelDeserializer<Note>(Note.fromJson);
    server = StampServer();
    DVSessionClient.install(DVSessionClient(
      api: (String path) => Uri.parse('https://app.example/api$path'),
      web: true,
      send: server.send,
    ));
    dvServerField = (String _) => null;
  });

  tearDown(() {
    DVSessionClient.uninstall();
    dvServerField = (String _) => null;
  });

  Future<void> pumpForm(WidgetTester tester, void Function(Map<String, String>) onSave,
      {bool enabled = true}) async {
    await tester.pumpWidget(MaterialApp(
      home: Material(
        child: DVFormSpamProtection(
          enabled: enabled,
          child: DVForm<Note>(const Note(id: 'n1', text: 'hi'), (Note _) {
            // What a request sent from the save would carry.
            onSave(dvFormProofHeaders());
          }),
        ),
      ),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('a submission carries the stamp the form was drawn with, and the next one a new stamp',
      (WidgetTester tester) async {
    final List<Map<String, String>> saves = <Map<String, String>>[];
    await pumpForm(tester, saves.add);
    expect(server.requests.single.url.path, '/api/forms/stamp');

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(saves, hasLength(2));
    expect(saves[0]['x-dartvel-form-stamp'], 'stamp-1');
    expect(saves[0]['x-dartvel-form-trap'], '');
    expect(saves[1]['x-dartvel-form-stamp'], 'stamp-2');
  });

  testWidgets('a honeypot a bot filled in the server-rendered document stops the save, with plain words',
      (WidgetTester tester) async {
    dvServerField = (String label) => label == 'Leave this field empty'
        ? const DVServerFieldState(value: 'http://spam.example', revealed: false)
        : null;
    final List<Map<String, String>> saves = <Map<String, String>>[];
    await pumpForm(tester, saves.add);

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(saves, isEmpty);
    expect(find.text('That did not go through. Wait a moment, then try again.'), findsWidgets);
  });

  testWidgets('a form opted out asks for no stamp and sends no proof', (WidgetTester tester) async {
    final List<Map<String, String>> saves = <Map<String, String>>[];
    await pumpForm(tester, saves.add, enabled: false);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(server.requests, isEmpty);
    expect(saves.single, isEmpty);
  });

  test('the session client sends the proof of the form submitting, and reads form_refused', () async {
    final DVSessionClient client = DVSessionClient.installed!;
    final DVFormSpamGuard guard = DVFormSpamGuard(action: 'sign-up');
    guard.ticket.value = const DVFormTicket(stamp: 'stamp-x');
    await expectLater(
      guard.submit(() => client.signUp(email: 'a@example.com', password: 'correct horse battery')),
      throwsA(isA<DVFormRefused>()),
    );
    final DVHttpRequest signUp =
        server.requests.firstWhere((DVHttpRequest r) => r.url.path.endsWith('/auth/sign-up'));
    expect(signUp.headers['x-dartvel-form-stamp'], 'stamp-x');
  });
}
