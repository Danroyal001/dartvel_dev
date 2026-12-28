/// Receiving a message on the server: checked, saved, then mailed. Imports
/// no Flutter; the backend function compiles into the server.
library;

import 'dart:math';

import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_core/dv.dart' show DV;

import '../dartvel_client/models_server.g.dart';
import 'result.dart';
import 'rules.dart';

DVModule? _module() => dvModuleRegistry.maybeGet('contact');

String contactSetting(String key, String fallback) {
  final String? value = _module()?.settings.get<String>(key);
  return value == null || value.trim().isEmpty ? fallback : value.trim();
}

/// How many messages one address may send: five an hour is far more than a
/// person writes and far less than a script needs.
const DVRateLimit contactRateLimit = DVRateLimit(5, Duration(hours: 1));

/// A challenge the application puts in front of the form (Turnstile,
/// hCaptcha, its own scorer). With none, the trap field and the fill time
/// are the spam check.
// TODO(#589): when the framework's form spam protection lands
// (https://github.com/Danroyal001/dartvel_dev/pull/589), the provider it
// builds from dartvel.forms.challenge is checked on every backend function;
// read it from there instead of asking the application to hand one in here.
DVBotProtection? contactBotProtection;

/// What the person is told when they are taken for a bot: nothing that helps
/// a script learn which check it failed.
const String contactRefusedMessage = 'That did not go through. Wait a moment, then try again.';

String _newId() {
  final Random random = Random.secure();
  final String tail = List<String>.generate(8, (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
  return '${DateTime.now().toUtc().millisecondsSinceEpoch.toRadixString(36)}$tail';
}

/// Checks, saves and announces one message.
///
/// The message is saved before any mail is attempted, so a mail provider
/// that is down, missing or refusing never loses it: it is in Studio either
/// way, and the failure is logged.
Future<ContactResult> contactReceive({
  required String name,
  required String email,
  required String subject,
  required String message,
  required String trap,
  required int shownAt,
  String? challenge,
  String? source,
  DateTime? now,
}) async {
  final DateTime at = now ?? DateTime.now();
  final String? automated = contactLooksAutomated(trap: trap, shownAt: shownAt, now: at);
  if (automated != null) {
    DV.ObservabilityAndLogging.log('contact: refused a submission ($automated)', level: DVLogLevel.info);
    return const ContactResult(message: contactRefusedMessage);
  }
  final DVBotProtection? protection = contactBotProtection;
  if (protection != null) {
    final DVBotVerdict verdict = await DVBotChallenge(protection, action: 'contact').check(challenge, source: source);
    if (!verdict.human) {
      DV.ObservabilityAndLogging.log('contact: refused by ${protection.provider} (${verdict.reason})', level: DVLogLevel.info);
      return const ContactResult(message: contactRefusedMessage);
    }
  }
  final Map<String, String> problems = contactProblems(name: name, email: email, subject: subject, message: message);
  if (problems.isNotEmpty) return ContactResult(problems: problems, message: 'Check the fields marked below.');

  final String key = 'contact:${source ?? email.trim().toLowerCase()}';
  final DVRateAttempt<void> attempt = await DVRateLimiter.shared.attempt<void>(key, contactRateLimit, () {});
  if (!attempt.allowed) {
    return const ContactResult(message: 'You have sent several messages already. Try again in an hour.');
  }

  await ContactMessage(
    id: _newId(),
    name: name.trim(),
    email: email.trim(),
    subject: subject.trim(),
    message: message.trim(),
    receivedAt: at.toUtc(),
  ).save();

  await _announce(name: name, email: email, subject: subject, message: message);
  return ContactResult(sent: true, message: contactSetting('successMessage', 'Thank you. Your message has been sent.'));
}

Future<void> _announce({required String name, required String email, required String subject, required String message}) async {
  final String to = contactSetting('notifyEmail', '');
  if (to.isEmpty) return;
  const DVNotificationMail mail = DVNotificationMail();
  final DVMailAddress? sender = const DVNotificationsService().mailSender;
  if (!mail.isConfigured || sender == null) {
    DV.ObservabilityAndLogging.log(
      'contact: a message is in Studio, and was not mailed to $to: no mail provider or sender is set up '
      '(DV.Notifications.mail.useProvider and DV.Notifications.useMailSender).',
      level: DVLogLevel.warn,
    );
    return;
  }
  try {
    await mail.send(contactNotice(
      to: to,
      from: sender.email,
      siteName: sender.name ?? 'Your site',
      name: name,
      email: email,
      subject: subject,
      message: message,
    ));
  } catch (error) {
    DV.ObservabilityAndLogging.log('contact: a message is in Studio; mailing it failed.', level: DVLogLevel.warn, error: error);
  }
}
