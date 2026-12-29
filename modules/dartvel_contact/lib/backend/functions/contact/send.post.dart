import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_contact/src/inbox.dart';
import 'package:dartvel_contact/src/result.dart';

/// Sends a message from the contact form. The answer says it was sent or,
/// field by field, what to fix; nothing a message holds is ever read back.
///
/// Spam is the framework's: every call must carry the form's proof (its
/// signed stamp, the honeypot and the captcha where the project names one,
/// see `dartvel.forms`), so a script cannot post here directly. The app's
/// form sends it in headers; the server-rendered form posted with scripting
/// off sends it in its own fields.
@DVBackendFunction(formProof: DVFormCheck.required)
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
