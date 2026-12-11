/// The mail the account endpoints send: the code that proves a new address
/// receives mail.
library dartvel_core.auth.account_mail;

import '../../dartvel.dart' show DVMailAddress, DVMailMessage;

/// What a verification mail is built from.
class DVEmailVerification {
  const DVEmailVerification({
    required this.from,
    required this.to,
    required this.code,
    required this.validFor,
  });

  /// The configured sender, `DV.Notifications.useMailSender`.
  final DVMailAddress from;

  /// The address being verified -- the new one, never the account's current
  /// address.
  final String to;

  /// The one-time code. Goes in the mail and nowhere else.
  final String code;

  /// How long the code works.
  final Duration validFor;

  @override
  String toString() => 'DVEmailVerification(to: $to)';
}

/// Builds the verification mail.
typedef DVEmailVerificationMail = DVMailMessage Function(
    DVEmailVerification verification);

/// What the mail that confirms an address at sign-up is built from.
///
/// Where [DVEmailVerification] carries a code to type, this carries a link to
/// follow: a signed, single-use route (see `DVSignedRoutes`) that opens the
/// confirm page.
class DVAddressConfirmation {
  const DVAddressConfirmation({
    required this.from,
    required this.to,
    required this.link,
    required this.validFor,
  });

  /// The configured sender, `DV.Notifications.useMailSender`.
  final DVMailAddress from;

  /// The address being confirmed.
  final String to;

  /// The signed link. Goes in the body of the mail and nowhere else: not the
  /// subject, which mail clients show in notifications and lists.
  final String link;

  /// How long the link works.
  final Duration validFor;

  @override
  String toString() => 'DVAddressConfirmation(to: $to)';
}

/// Builds the mail that confirms an address at sign-up.
typedef DVAddressConfirmationMail = DVMailMessage Function(
    DVAddressConfirmation confirmation);

/// What the mail that carries a password-reset link is built from.
class DVPasswordReset {
  const DVPasswordReset({
    required this.from,
    required this.to,
    required this.link,
    required this.validFor,
  });

  /// The configured sender, `DV.Notifications.useMailSender`.
  final DVMailAddress from;

  /// The address that asked.
  final String to;

  /// The signed link. Goes in the body of the mail and nowhere else: not the
  /// subject, which mail clients show in notifications and lists.
  final String link;

  /// How long the link works.
  final Duration validFor;

  @override
  String toString() => 'DVPasswordReset(to: $to)';
}

/// Builds the mail that carries a password-reset link.
typedef DVPasswordResetMail = DVMailMessage Function(DVPasswordReset reset);
