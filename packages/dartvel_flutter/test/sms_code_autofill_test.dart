// A field for a code sent by text message fills itself from the message and
// goes on, as a person would after typing it.
//
// On the web that is WebOTP (`navigator.credentials.get({otp: ...})`), on
// Android the SMS User Consent API; both are a source the field asks when it
// appears and cancels when it goes. The source is faked here: the real
// browser and the real phone are checked outside the widget tests. What is
// checked is what goes wrong silently -- a code that arrives and is never
// submitted, a request left running after the field is gone, a second
// request that cancels the one the server-rendered page already started, an
// authenticator field that sits waiting for a text that will never come.
import 'dart:async';

import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:dartvel_flutter/src/auth/sms_code_reader.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _FakeRequest implements DVSmsCodeRequest {
  final Completer<String?> answer = Completer<String?>();
  bool cancelled = false;

  @override
  Future<String?> get code => answer.future;

  @override
  void cancel() {
    cancelled = true;
    if (!answer.isCompleted) answer.complete(null);
  }
}

class _FakeSource implements DVSmsCodeSource {
  _FakeSource({this.available = true});

  @override
  final bool available;

  final List<_FakeRequest> started = <_FakeRequest>[];

  @override
  DVSmsCodeRequest start() {
    final _FakeRequest request = _FakeRequest();
    started.add(request);
    return request;
  }
}

/// A browser's credentials API, as WebOTP is: one request at a time, the
/// page's own on `window.__dvWebOtp`.
class _FakeCredentials implements DVOtpCredentials {
  _FakeCredentials({this.supported = true});

  @override
  final bool supported;

  @override
  DVSharedOtp? shared;

  int requests = 0;
  final List<Completer<String?>> answers = <Completer<String?>>[];
  int aborts = 0;

  @override
  DVSharedOtp request() {
    requests++;
    final Completer<String?> answer = Completer<String?>();
    answers.add(answer);
    late final DVSharedOtp otp;
    otp = DVSharedOtp(
      code: answer.future.then((String? code) => otp.received = code),
      abort: () {
        aborts++;
        if (!answer.isCompleted) answer.complete(null);
      },
    );
    return otp;
  }
}

void main() {
  late _FakeSource source;
  setUp(() => DVSmsCodeSource.debugOverride = source = _FakeSource());
  tearDown(() => DVSmsCodeSource.debugOverride = null);

  group('DV.Auth.askForCode(sentBy: .sms)', () {
    Future<List<String>> pumpEntry(WidgetTester tester, DVNotificationChannel sentBy) async {
      final List<String> submitted = <String>[];
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: DVCodeEntry(
            sentBy: sentBy,
            onSubmit: (String code) async {
              submitted.add(code);
              return null;
            },
          ),
        ),
      ));
      return submitted;
    }

    testWidgets('fills the code from the message and submits it', (WidgetTester tester) async {
      final List<String> submitted = await pumpEntry(tester, DVNotificationChannel.sms);
      expect(source.started, hasLength(1));
      source.started.single.answer.complete('482913');
      await tester.pumpAndSettle();
      expect(find.text('482913'), findsOneWidget);
      expect(submitted, <String>['482913']);
    });

    testWidgets('a mailed code asks no text message for it', (WidgetTester tester) async {
      await pumpEntry(tester, DVNotificationChannel.email);
      expect(source.started, isEmpty);
    });

    testWidgets('the request goes with the field', (WidgetTester tester) async {
      await pumpEntry(tester, DVNotificationChannel.sms);
      await tester.pumpWidget(const MaterialApp(home: SizedBox()));
      expect(source.started.single.cancelled, isTrue);
    });

    testWidgets('nothing, and nothing submitted, when no code comes', (WidgetTester tester) async {
      final List<String> submitted = await pumpEntry(tester, DVNotificationChannel.sms);
      source.started.single.answer.complete(null);
      await tester.pumpAndSettle();
      expect(submitted, isEmpty);
    });

    testWidgets('where the platform cannot read texts, nothing is asked', (WidgetTester tester) async {
      DVSmsCodeSource.debugOverride = source = _FakeSource(available: false);
      await pumpEntry(tester, DVNotificationChannel.sms);
      expect(source.started, isEmpty);
    });

    testWidgets('the field is named, and marked for the server-rendered page', (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await pumpEntry(tester, DVNotificationChannel.sms);
      final SemanticsData data = tester.getSemantics(find.byType(EditableText)).getSemanticsData();
      expect(data.flagsCollection.isTextField, isTrue);
      expect(data.identifier, 'dartvel:sms-code');
      expect(data.label, contains('Code'));
      semantics.dispose();
    });
  });

  group('.input(kind: .smsCode)', () {
    testWidgets('fills as typing does, then goes on as Enter does', (WidgetTester tester) async {
      final List<String> changed = <String>[];
      int submitted = 0;
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: DVText('').modifier(DVModifier().input(
                label: 'Code',
                kind: DVInputKind.smsCode,
                onChanged: changed.add,
                onSubmitted: () => submitted++,
              )),
        ),
      ));
      final TextField field = tester.widget<TextField>(find.byType(TextField));
      expect(field.autofillHints, <String>[AutofillHints.oneTimeCode]);
      expect(field.keyboardType, TextInputType.number);
      source.started.single.answer.complete('0042');
      await tester.pumpAndSettle();
      expect(find.text('0042'), findsOneWidget);
      expect(changed, <String>['0042']);
      expect(submitted, 1);
    });

    testWidgets('an authenticator code waits for no text', (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: DVText('').modifier(DVModifier().input(label: 'Code', kind: DVInputKind.oneTimeCode)),
        ),
      ));
      expect(source.started, isEmpty);
      expect(tester.getSemantics(find.byType(EditableText)).getSemanticsData().identifier, isEmpty);
      semantics.dispose();
    });

    testWidgets('is marked for the server-rendered page', (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: DVText('').modifier(DVModifier().input(label: 'Code', kind: DVInputKind.smsCode)),
        ),
      ));
      final SemanticsData data = tester.getSemantics(find.byType(EditableText)).getSemanticsData();
      expect(data.identifier, 'dartvel:sms-code');
      expect(data.label, contains('Code'));
      semantics.dispose();
    });
  });

  group('WebOTP, shared with the server-rendered page', () {
    test('takes over the request the page started instead of asking again', () async {
      final _FakeCredentials browser = _FakeCredentials();
      browser.shared = browser.request(); // what the page's script started
      final DVSmsCodeRequest request = DVWebOtpSource(browser).start();
      expect(browser.requests, 1);
      browser.answers.single.complete('123456');
      expect(await request.code, '123456');
      // Spent: the next field asks afresh.
      expect(browser.shared, isNull);
    });

    test('a code that came before the handover is used at once', () async {
      final _FakeCredentials browser = _FakeCredentials();
      browser.shared = browser.request();
      browser.answers.single.complete('654321');
      await browser.shared!.code;
      expect(await DVWebOtpSource(browser).start().code, '654321');
      expect(browser.requests, 1);
    });

    test('asks once, and shares the request, when the page started none', () async {
      final _FakeCredentials browser = _FakeCredentials();
      final DVSmsCodeRequest request = DVWebOtpSource(browser).start();
      expect(browser.requests, 1);
      expect(browser.shared, isNotNull);
      browser.answers.single.complete('111222');
      expect(await request.code, '111222');
    });

    test('cancelling aborts the browser request and frees it', () async {
      final _FakeCredentials browser = _FakeCredentials();
      final DVSmsCodeRequest request = DVWebOtpSource(browser).start();
      request.cancel();
      expect(browser.aborts, 1);
      expect(browser.shared, isNull);
      expect(await request.code, isNull);
    });

    test('a browser without WebOTP is not a source', () {
      expect(DVWebOtpSource(_FakeCredentials(supported: false)).available, isFalse);
    });
  });

  group('the code in a text message', () {
    test('is the one the origin-bound line names', () {
      expect(dvCodeFromSms('Your code is 1234, not 5678.\n\n@example.com #998877'), '998877');
    });

    test('is the first run of digits otherwise', () {
      expect(dvCodeFromSms('Acme: 482913 is your code. Ref 22'), '482913');
      expect(dvCodeFromSms('Your code: 0042\n\nFA+9qCX9VSu'), '0042');
    });

    test('is nothing when the text has none', () {
      expect(dvCodeFromSms('Hello there'), isNull);
      expect(dvCodeFromSms('Call 12'), isNull);
    });
  });
}
