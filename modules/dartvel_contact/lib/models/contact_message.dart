import 'package:dartvel_core/dartvel.dart';

import '../src/rules.dart';

/// Where a message is in the owner's inbox. Changed in Studio.
enum ContactStatus { unread, read, answered, archived }

/// A message sent through the contact form: the inbox is Studio's Data
/// screen, ContactMessage. Only the team reads, edits or deletes one; the
/// public sends through `contactSend` and never reads any back.
///
/// Its rules are the constants the form and contactSend check
/// (lib/src/rules.dart), so a record written from Studio or the data API is
/// held to the same ones.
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
  @DVModel.validate(rules: contactNameRules, messages: contactNameMessages)
  required final String name,
  @DVModel.validate(rules: contactEmailRules, messages: contactEmailMessages)
  required final String email,
  @DVModel.validate(rules: contactSubjectRules, messages: contactSubjectMessages)
  final String subject = '',
  @DVModel.validate(rules: contactMessageRules, messages: contactMessageMessages)
  required final String message,
  required final DateTime receivedAt,
  final ContactStatus status = ContactStatus.unread,
});
