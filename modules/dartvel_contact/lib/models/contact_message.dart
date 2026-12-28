import 'package:dartvel_core/dartvel.dart';

/// Where a message is in the owner's inbox. Changed in Studio.
enum ContactStatus { unread, read, answered, archived }

/// A message sent through the contact form: the inbox is Studio's Data
/// screen, ContactMessage. Only the team reads, edits or deletes one; the
/// public sends through `contactSend` and never reads any back.
///
/// Its rules are the ones the form and contactSend check (lib/src/rules.dart;
/// test/rules_test.dart keeps the two the same), so a record written from
/// Studio or the data API is held to them too.
///
/// It holds what the person typed and when, nothing else -- no address, no
/// browser. The person is its privacy subject by their email, so an access
/// or erasure request finds their messages, and a message is erased two
/// years after it arrived.
@DVModel(
  generatePages: false,
  subject: DVSubject.field('email'),
  retain: DVRetention.days(730, from: 'receivedAt'),
)
@pragma('vm:entry-point')
class const _ContactMessage({
  required final String id,
  @DVModel.validate(rules: [DVRule.required, DVRule.max(100)], messages: {'required': 'Enter your name.', 'max': 'Keep your name under 100 characters.'})
  required final String name,
  @DVModel.validate(rules: [DVRule.required, DVRule.max(254), DVRule.email], messages: {'required': 'Enter an email address like name@example.com.', 'email': 'Enter an email address like name@example.com.', 'max': 'Keep the email address under 254 characters.'})
  required final String email,
  @DVModel.validate(rules: [DVRule.nullable, DVRule.max(150)], messages: {'max': 'Keep the subject under 150 characters.'})
  final String subject = '',
  @DVModel.validate(rules: [DVRule.required, DVRule.max(5000)], messages: {'required': 'Write your message.', 'max': 'Keep the message under 5000 characters.'})
  required final String message,
  required final DateTime receivedAt,
  final ContactStatus status = ContactStatus.unread,
});
