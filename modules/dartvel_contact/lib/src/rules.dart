/// What a contact message has to be, in the framework's rule vocabulary, and
/// the mail the owner gets. The same rules are on the ContactMessage data
/// model, so the form, the backend function and a save all hold a message to
/// one set.
library;

import 'package:dartvel_core/dartvel.dart' show DVMailAddress, DVMailMessage, DVRule, DVValidationResult, dvValidate;

/// The rules of each field the sender fills in. The subject is optional.
const List<DVRule> contactNameRules = <DVRule>[DVRule.required, DVRule.max(100)];
const List<DVRule> contactEmailRules = <DVRule>[DVRule.required, DVRule.max(254), DVRule.email];
const List<DVRule> contactSubjectRules = <DVRule>[DVRule.nullable, DVRule.max(150)];
const List<DVRule> contactMessageRules = <DVRule>[DVRule.required, DVRule.max(5000)];

/// The words for each refusal: what to do, not what went wrong.
const Map<String, String> contactNameMessages = <String, String>{
  'required': 'Enter your name.',
  'max': 'Keep your name under 100 characters.',
};
const Map<String, String> contactEmailMessages = <String, String>{
  'required': 'Enter an email address like name@example.com.',
  'email': 'Enter an email address like name@example.com.',
  'max': 'Keep the email address under 254 characters.',
};
const Map<String, String> contactSubjectMessages = <String, String>{
  'max': 'Keep the subject under 150 characters.',
};
const Map<String, String> contactMessageMessages = <String, String>{
  'required': 'Write your message.',
  'max': 'Keep the message under 5000 characters.',
};

/// What is wrong with a message, by field, one sentence each. Empty when it
/// can be sent.
Future<Map<String, String>> contactProblems({
  required String name,
  required String email,
  required String subject,
  required String message,
}) async {
  final DVValidationResult result = await dvValidate(
    <String, Object?>{
      'name': name.trim(),
      'email': email.trim(),
      'subject': subject.trim(),
      'message': message.trim(),
    },
    const <String, List<DVRule>>{
      'name': contactNameRules,
      'email': contactEmailRules,
      'subject': contactSubjectRules,
      'message': contactMessageRules,
    },
    messages: <String, String>{
      for (final (String field, Map<String, String> words) in <(String, Map<String, String>)>[
        ('name', contactNameMessages),
        ('email', contactEmailMessages),
        ('subject', contactSubjectMessages),
        ('message', contactMessageMessages),
      ])
        for (final MapEntry<String, String> entry in words.entries) '$field.${entry.key}': entry.value,
    },
  );
  return <String, String>{
    for (final String field in result.errors.fields) field: result.errors.first(field)!,
  };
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
