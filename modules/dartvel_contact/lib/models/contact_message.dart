import 'package:dartvel_core/dartvel.dart';

/// Where a message is in the owner's inbox. Changed in Studio.
enum ContactStatus { unread, read, answered, archived }

/// A message sent through the contact form: the inbox is Studio's Data
/// screen, ContactMessage. Only the team reads, edits or deletes one; the
/// public sends through `contactSend` and never reads any back.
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
  required final String name,
  required final String email,
  final String subject = '',
  required final String message,
  required final DateTime receivedAt,
  final ContactStatus status = ContactStatus.unread,
});
