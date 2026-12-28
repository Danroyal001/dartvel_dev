/// What a contact message has to be, what makes one look sent by a bot, and
/// the mail the owner gets. Pure, so the form, the server and the tests run
/// the same rules.
library;

import 'package:dartvel_core/dartvel.dart' show DVMailAddress, DVMailMessage;

const int contactNameLimit = 100;
const int contactEmailLimit = 254;
const int contactSubjectLimit = 150;
const int contactMessageLimit = 5000;

/// The least time a person takes to fill the form in. A script posts in
/// milliseconds; nobody types a message that fast.
const Duration contactMinimumFillTime = Duration(seconds: 3);

final RegExp _address = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');

/// What is wrong with a message, by field, in words that say what to do.
/// Empty when it can be sent. The subject is optional.
Map<String, String> contactProblems({
  required String name,
  required String email,
  required String subject,
  required String message,
}) {
  final Map<String, String> problems = <String, String>{};
  final String trimmedName = name.trim();
  final String trimmedEmail = email.trim();
  if (trimmedName.isEmpty) {
    problems['name'] = 'Enter your name.';
  } else if (trimmedName.length > contactNameLimit) {
    problems['name'] = 'Keep your name under $contactNameLimit characters.';
  }
  if (trimmedEmail.length > contactEmailLimit) {
    problems['email'] = 'Keep the email address under $contactEmailLimit characters.';
  } else if (!_address.hasMatch(trimmedEmail)) {
    problems['email'] = 'Enter an email address like name@example.com.';
  }
  if (subject.trim().length > contactSubjectLimit) {
    problems['subject'] = 'Keep the subject under $contactSubjectLimit characters.';
  }
  if (message.trim().isEmpty) {
    problems['message'] = 'Write your message.';
  } else if (message.trim().length > contactMessageLimit) {
    problems['message'] = 'Keep the message under $contactMessageLimit characters.';
  }
  return problems;
}

/// Why a submission looks automated, or null when it looks like a person's:
/// the hidden trap field filled in, or the form sent sooner than
/// [contactMinimumFillTime] after [shownAt] (milliseconds since the epoch,
/// which the page records when it draws the form).
String? contactLooksAutomated({required String trap, required int shownAt, required DateTime now}) {
  if (trap.trim().isNotEmpty) return 'trap filled';
  final int nowMs = now.millisecondsSinceEpoch;
  if (shownAt <= 0 || shownAt > nowMs) return 'no time shown';
  if (nowMs - shownAt < contactMinimumFillTime.inMilliseconds) return 'sent too fast';
  return null;
}

/// [text] on one line: a line break typed into a name or subject must never
/// reach a mail header.
String _oneLine(String text) => text.replaceAll(RegExp(r'[\r\n]+'), ' ').trim();

/// The mail the site owner gets for a new message: to [to], from the app's
/// sender [from], answering straight to the person who wrote.
DVMailMessage contactNotice({
  required String to,
  required String from,
  required String siteName,
  required String name,
  required String email,
  required String subject,
  required String message,
}) {
  final String who = _oneLine(name);
  final String about = _oneLine(subject);
  return DVMailMessage(
    from: DVMailAddress(from, name: siteName),
    to: <DVMailAddress>[DVMailAddress(to)],
    replyTo: DVMailAddress(_oneLine(email), name: who),
    subject: '$siteName: ${about.isEmpty ? 'message from $who' : about}',
    text: 'New message from the contact form on $siteName.\n\n'
        'From: $who <${_oneLine(email)}>\n'
        '${about.isEmpty ? '' : 'Subject: $about\n'}'
        '\n${message.trim()}\n\n'
        'Reply to this email to answer $who. Every message is also in Studio, under Data, ContactMessage.\n',
  );
}
