import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_contact/src/inbox.dart';
import 'package:dartvel_contact/src/result.dart';

/// Sends a message from the contact form. The answer says it was sent or,
/// field by field, what to fix; nothing a message holds is ever read back.
@DVBackendFunction()
Future<ContactResult> _contactSend(
  DVContext context, {
  String name = '',
  String email = '',
  String subject = '',
  String message = '',
  String website = '',
  int shownAt = 0,
  String challenge = '',
}) =>
    contactReceive(
      name: name,
      email: email,
      subject: subject,
      message: message,
      // The trap: a field a person never sees, named so a bot fills it.
      trap: website,
      shownAt: shownAt,
      challenge: challenge.isEmpty ? null : challenge,
      source: context.request.clientAddress?.toString(),
    );
