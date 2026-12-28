import 'package:dartvel_contact/src/rules.dart';
import 'package:test/test.dart';

void main() {
  group('contactProblems', () {
    test('a complete message has no problems', () {
      expect(contactProblems(name: 'Ada', email: 'ada@example.com', subject: 'Hi', message: 'Hello there'), isEmpty);
    });

    test('says what to do next to each field that is wrong', () {
      final Map<String, String> problems = contactProblems(name: ' ', email: 'not-an-address', subject: '', message: '');
      expect(problems['name'], 'Enter your name.');
      expect(problems['email'], 'Enter an email address like name@example.com.');
      expect(problems['message'], 'Write your message.');
      expect(problems.containsKey('subject'), isFalse, reason: 'the subject is optional');
    });

    test('refuses what is too long, naming the limit', () {
      final Map<String, String> problems = contactProblems(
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

  group('contactLooksAutomated', () {
    final DateTime now = DateTime.utc(2026, 12, 28, 12);
    final int shownAt = now.subtract(const Duration(seconds: 20)).millisecondsSinceEpoch;

    test('a person who took their time and left the trap empty passes', () {
      expect(contactLooksAutomated(trap: '', shownAt: shownAt, now: now), isNull);
    });

    test('anything in the trap field is a bot', () {
      expect(contactLooksAutomated(trap: 'http://spam.example', shownAt: shownAt, now: now), 'trap filled');
    });

    test('a form sent sooner than three seconds after it was shown is a bot', () {
      final int justNow = now.subtract(const Duration(seconds: 1)).millisecondsSinceEpoch;
      expect(contactLooksAutomated(trap: '', shownAt: justNow, now: now), 'sent too fast');
    });

    test('a missing or future time is a bot: the page always sends one', () {
      expect(contactLooksAutomated(trap: '', shownAt: 0, now: now), 'no time shown');
      expect(contactLooksAutomated(trap: '', shownAt: now.add(const Duration(minutes: 5)).millisecondsSinceEpoch, now: now), 'no time shown');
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
}
