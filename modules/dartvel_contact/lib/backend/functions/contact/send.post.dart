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
}) =>
    contactReceive(
      name: name,
      email: email,
      subject: subject,
      message: message,
      source: context.request.clientAddress?.toString(),
    );
