import 'package:dartvel_contact/src/rules.dart';
import 'package:dartvel_core/dartvel.dart' show DVRule;
import 'dart:io';

import 'package:test/test.dart';

void main() {
  group('contactProblems', () {
    test('a complete message has no problems', () async {
      expect(await contactProblems(name: 'Ada', email: 'ada@example.com', subject: 'Hi', message: 'Hello there'), isEmpty);
    });

    test('says what to do next to each field that is wrong', () async {
      final Map<String, String> problems = await contactProblems(name: ' ', email: 'not-an-address', subject: '', message: '');
      expect(problems['name'], 'Enter your name.');
      expect(problems['email'], 'Enter an email address like name@example.com.');
      expect(problems['message'], 'Write your message.');
      expect(problems.containsKey('subject'), isFalse, reason: 'the subject is optional');
    });

    test('refuses what is too long, naming the limit', () async {
      final Map<String, String> problems = await contactProblems(
        name: 'x' * 101,
        email: '${'a' * 250}@example.com',
        subject: 's' * 151,
        message: 'm' * 5001,
      );
      expect(problems['name'], 'Keep your name under 100 characters.');
      expect(problems['email'], 'Keep the email address under 254 characters.');
      expect(problems['subject'], 'Keep the subject under 150 characters.');
      expect(problems['message'], 'Keep the message under 5000 characters.');
    });
  });

  group('contactNotice', () {
    test('goes to the owner, answers to the sender, and carries the whole message', () {
      final notice = contactNotice(
        to: 'owner@example.com',
        from: 'site@example.com',
        siteName: 'Example',
        name: 'Ada',
        email: 'ada@example.com',
        subject: 'Hi',
        message: 'Hello there',
      );
      expect(notice.to.single.email, 'owner@example.com');
      expect(notice.from.email, 'site@example.com');
      expect(notice.replyTo!.email, 'ada@example.com');
      expect(notice.replyTo!.name, 'Ada');
      expect(notice.subject, 'Example: Hi');
      expect(notice.text, contains('Hello there'));
      expect(notice.text, contains('Ada <ada@example.com>'));
    });

    test('with no subject, says who wrote', () {
      final notice = contactNotice(to: 'o@x.com', from: 's@x.com', siteName: 'Example', name: 'Ada', email: 'a@x.com', subject: '', message: 'm');
      expect(notice.subject, 'Example: message from Ada');
    });

    test('a line break in what was typed cannot add a mail header', () {
      final notice = contactNotice(to: 'o@x.com', from: 's@x.com', siteName: 'Example', name: 'Ada\r\nBcc: x@evil', email: 'a@x.com', subject: 'Hi\nBcc: y@evil', message: 'm');
      expect(notice.subject, isNot(contains('\n')));
      expect(notice.replyTo!.name, isNot(contains('\n')));
    });
  });

  test('the ContactMessage data model carries the same rules and words', () {
    final String model = File('lib/models/contact_message.dart').readAsStringSync();
    String rules(List<String> source) => 'rules: [${source.join(', ')}]';
    String words(Map<String, String> messages) =>
        'messages: {${messages.entries.map((MapEntry<String, String> entry) => "'${entry.key}': '${entry.value}'").join(', ')}}';
    expect(model, contains(rules(<String>['DVRule.required', 'DVRule.max(100)'])));
    expect(model, contains(rules(<String>['DVRule.required', 'DVRule.max(254)', 'DVRule.email'])));
    expect(model, contains(rules(<String>['DVRule.nullable', 'DVRule.max(150)'])));
    expect(model, contains(rules(<String>['DVRule.required', 'DVRule.max(5000)'])));
    expect(contactNameRules, const <DVRule>[DVRule.required, DVRule.max(100)]);
    expect(contactEmailRules, const <DVRule>[DVRule.required, DVRule.max(254), DVRule.email]);
    expect(contactSubjectRules, const <DVRule>[DVRule.nullable, DVRule.max(150)]);
    expect(contactMessageRules, const <DVRule>[DVRule.required, DVRule.max(5000)]);
    for (final Map<String, String> messages in <Map<String, String>>[
      contactNameMessages,
      contactEmailMessages,
      contactSubjectMessages,
      contactMessageMessages,
    ]) {
      expect(model, contains(words(messages)));
    }
  });
}
