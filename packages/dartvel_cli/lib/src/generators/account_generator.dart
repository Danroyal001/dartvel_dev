import 'dart:io';

import 'package:path/path.dart' as p;

/// The signed-in person's account, as the generated application serves it:
/// `account.g.dart`, which the generated server installs from.
///
/// It imports only dartvel_core, because the generated server imports it and
/// a Flutter import would compile Flutter into a process with no dart:ui.
class AccountGenerator {
  const AccountGenerator._();

  /// Every prebuilt account page, in the order navigation lists them, with
  /// the path it is served at unless `dartvel.auth.pages` says otherwise.
  static const List<AccountPageRoute> defaults = <AccountPageRoute>[
    AccountPageRoute('profile', 'ProfilePage', '/account/profile', requiresSession: true),
    AccountPageRoute('security', 'SecurityPage', '/account/security', requiresSession: true),
    AccountPageRoute('sessions', 'SessionsPage', '/account/sessions', requiresSession: true),
    AccountPageRoute('delete', 'DeletePage', '/account/delete', requiresSession: true),
    AccountPageRoute('signUp', 'SignUpPage', '/sign-up', requiresSession: false),
    AccountPageRoute('signIn', 'SignInWithEmailAndPasswordPage', '/login', requiresSession: false),
    // Where the link in the confirmation mail lands: opened signed out, from a
    // mail client, and not somewhere to navigate to.
    AccountPageRoute('verifyEmail', 'VerifyEmailPage', '/verify-email',
        requiresSession: false, listed: false),
    // Forgot a password: ask for a link, and the page the link lands on. Both
    // are opened signed out, by somebody who cannot sign in.
    AccountPageRoute('forgotPassword', 'ForgotPasswordPage', '/forgot-password',
        requiresSession: false, listed: false),
    AccountPageRoute('resetPassword', 'ResetPasswordPage', '/reset-password',
        requiresSession: false, listed: false),
  ];

  /// Paths the generated router already serves something else at: the
  /// second-factor challenge and the OAuth consent page.
  static const List<String> reserved = <String>[
    '/second-factor',
    '/oauth/consent',
  ];

  /// The erasure deadline a deletion window has to fit inside: Data
  /// Compliance's thirty days, measured from when the person asked.
  static const int erasureDeadlineDays = 30;

  /// How long `dartvel.auth.deletionGraceDays` in [dv] says a deleted account
  /// waits before it is erased. Nothing declared is no window.
  ///
  /// Throws [StateError] naming the key for anything but a whole number of
  /// days from 0 to 29. A window reaching the erasure's thirty-day deadline
  /// would put every account erasure past it (DV-PRIVACY-004) by
  /// construction.
  static Duration readDeletionGrace(Map<Object?, Object?> dv) {
    final Object? auth = dv['auth'];
    if (auth is! Map || !auth.containsKey('deletionGraceDays')) {
      return Duration.zero;
    }
    final Object? days = auth['deletionGraceDays'];
    if (days is! int || days < 0) {
      throw StateError('dartvel.auth.deletionGraceDays must be a whole number '
          'of days, 0 or more, not "$days".');
    }
    if (days >= erasureDeadlineDays) {
      throw StateError('dartvel.auth.deletionGraceDays is $days, and an '
          'account erasure has a $erasureDeadlineDays-day deadline from when '
          'the person asked (DV-PRIVACY-004): a window that long puts every '
          'erasure past it. Use ${erasureDeadlineDays - 1} or fewer.');
    }
    return Duration(days: days);
  }

  /// The values `dartvel.auth.emailVerification` takes.
  static const List<String> emailVerificationPolicies = <String>[
    'off',
    'optional',
    'required',
  ];

  /// What `dartvel.auth.emailVerification` in [dv] asks of an address at
  /// sign-up: `off`, `optional` (the default) or `required`. An application
  /// with no accounts has none. Throws [StateError] naming the key for
  /// anything else: a policy read as a more lenient one lets unconfirmed
  /// accounts in, and a more strict one locks people out.
  static String readEmailVerification(Map<Object?, Object?> dv) {
    final Object? auth = dv['auth'];
    if (auth == false) return 'off';
    if (auth is! Map || !auth.containsKey('emailVerification')) return 'optional';
    final Object? value = auth['emailVerification'];
    if (value is String && emailVerificationPolicies.contains(value)) return value;
    throw StateError('dartvel.auth.emailVerification must be one of '
        '${emailVerificationPolicies.join(", ")}, not "$value".');
  }

  /// Whether `dartvel.auth.passwordReset` in [dv] lets a person reset a
  /// forgotten password by an e-mailed link: on unless the project says
  /// `false`, and off for an application with no accounts. Throws
  /// [StateError] naming the key for anything but a boolean.
  static bool readPasswordReset(Map<Object?, Object?> dv) {
    final Object? auth = dv['auth'];
    if (auth == false) return false;
    if (auth is! Map || !auth.containsKey('passwordReset')) return true;
    final Object? value = auth['passwordReset'];
    if (value is bool) return value;
    throw StateError('dartvel.auth.passwordReset must be true or false, not "$value".');
  }

  /// What `dartvel.auth` in [dv] leaves the generated server serving.
  ///
  /// Nothing declared, `true` or a map is an application with accounts: every
  /// auth endpoint is served, whichever pages are. `auth: false` is an
  /// application with no accounts: no account page and no `/auth/*` route at
  /// all (Studio signs in on its own mount, and is unaffected).
  /// `auth.signUp: false` keeps the rest and serves no sign-up, for an
  /// application whose accounts are made some other way. `pages: false` only
  /// removes the pages: an application with its own sign-in pages calls the
  /// endpoints they called. Throws [StateError] naming the key for anything
  /// else, because a misspelt switch would leave sign-up open.
  static AuthApi readApi(Map<Object?, Object?> dv) {
    final Object? auth = dv['auth'];
    if (auth == null || auth == true) return const AuthApi();
    if (auth == false) return const AuthApi(accounts: false, signUp: false);
    if (auth is! Map) {
      throw StateError('dartvel.auth must be false (no accounts) or a map, '
          'not "$auth".');
    }
    final Object? signUp = auth['signUp'];
    if (signUp != null && signUp is! bool) {
      throw StateError('dartvel.auth.signUp must be true or false, not '
          '"$signUp".');
    }
    return AuthApi(signUp: signUp != false);
  }

  /// The account pages `dartvel.auth.pages` in [dv] asks to be served.
  ///
  /// Nothing declared serves every page at its default path. `pages: false`
  /// serves none; a page set to `false` is left out; a page set to a path is
  /// served there. Throws [StateError] naming the key for anything else --
  /// a misspelt page, a path that is not one, a parameter, two pages at one
  /// path, a path the router already uses -- because each would otherwise be
  /// skipped into a route the application believes it configured.
  static List<AccountPageRoute> readPages(Map<Object?, Object?> dv) {
    final AuthApi api = readApi(dv);
    if (!api.accounts) return const <AccountPageRoute>[];
    final Object? auth = dv['auth'];
    final Object? declared = auth is Map ? auth['pages'] : null;
    // With sign-up closed the sign-up page would post to a route that is not
    // there: it is left out, and one placed at a path is a contradiction.
    final bool verifies = readEmailVerification(dv) != 'off';
    final bool resets = readPasswordReset(dv);
    final List<AccountPageRoute> offered = <AccountPageRoute>[
      for (final AccountPageRoute page in defaults)
        if ((api.signUp || page.key != 'signUp') &&
            (verifies || page.key != 'verifyEmail') &&
            (resets || (page.key != 'forgotPassword' && page.key != 'resetPassword')))
          page,
    ];
    if (declared is Map && !api.signUp && declared['signUp'] is String) {
      throw StateError('dartvel.auth.pages.signUp is ${declared['signUp']}, '
          'and dartvel.auth.signUp is false: the page would post to a sign-up '
          'the server does not serve. Remove one of them.');
    }
    if (declared == null) return offered;
    if (declared == false) return const <AccountPageRoute>[];
    if (declared is! Map) {
      throw StateError('dartvel.auth.pages must be false or a map of account '
          'pages to paths (${defaults.map((AccountPageRoute r) => r.key).join(', ')}), '
          'not "$declared".');
    }
    final Set<String> known = <String>{
      for (final AccountPageRoute r in defaults) r.key,
    };
    for (final Object? key in declared.keys) {
      if (!known.contains(key)) {
        throw StateError('dartvel.auth.pages.$key is not an account page. '
            'The pages are ${known.join(', ')}.');
      }
    }
    final List<AccountPageRoute> out = <AccountPageRoute>[];
    final Map<String, String> claimed = <String, String>{};
    for (final AccountPageRoute page in offered) {
      if (!declared.containsKey(page.key)) {
        out.add(page);
        claimed[page.path] = page.key;
        continue;
      }
      final Object? value = declared[page.key];
      if (value == false) continue;
      final String key = 'dartvel.auth.pages.${page.key}';
      if (value is! String) {
        throw StateError('$key must be a path such as ${page.path}, or false '
            'to leave the page out, not "$value".');
      }
      final String path = value.trim();
      if (!RegExp(r'^/[A-Za-z0-9._~/-]*$').hasMatch(path) || path.contains('//')) {
        throw StateError('$key must be a path starting with / and made of '
            'letters, digits, ".", "_", "~", "-" and "/", not "$value". A '
            'route parameter or a query has no meaning for an account page.');
      }
      if (reserved.contains(path)) {
        throw StateError('$key is $path, which the generated application '
            'already serves something else at.');
      }
      final String? other = claimed[path];
      if (other != null) {
        throw StateError('dartvel.auth.pages.$other and $key are both $path; '
            'one route cannot serve two pages.');
      }
      claimed[path] = page.key;
      out.add(AccountPageRoute(page.key, page.widget, path,
          requiresSession: page.requiresSession, listed: page.listed));
    }
    // A default path another page was moved onto is two pages at one path
    // too, and is only visible once every page is placed.
    final Map<String, String> seen = <String, String>{};
    for (final AccountPageRoute page in out) {
      final String? other = seen[page.path];
      if (other != null) {
        throw StateError('dartvel.auth.pages.$other and '
            'dartvel.auth.pages.${page.key} are both ${page.path}; one route '
            'cannot serve two pages.');
      }
      seen[page.path] = page.key;
    }
    return out;
  }

  /// Writes `lib/dartvel_client/account.g.dart` for the application called
  /// [appName] -- the name a person sees in the subject of mail it sends --
  /// with the deletion window [deletionGrace].
  static void generate({
    required String root,
    required String appName,
    Duration deletionGrace = Duration.zero,
    String? siteUrl,
    String emailVerification = 'optional',
    String verifyEmailPage = '/verify-email',
    bool passwordReset = true,
    String resetPasswordPage = '/reset-password',
  }) {
    final Directory out = Directory(p.join(root, 'lib', 'dartvel_client'))
      ..createSync(recursive: true);
    File(p.join(out.path, 'account.g.dart')).writeAsStringSync(
        render(
          appName: appName,
          deletionGrace: deletionGrace,
          siteUrl: siteUrl,
          emailVerification: emailVerification,
          verifyEmailPage: verifyEmailPage,
          passwordReset: passwordReset,
          resetPasswordPage: resetPasswordPage,
        ));
  }

  /// The source of `account.g.dart`.
  static String render({
    required String appName,
    Duration deletionGrace = Duration.zero,
    String? siteUrl,
    String emailVerification = 'optional',
    String verifyEmailPage = '/verify-email',
    bool passwordReset = true,
    String resetPasswordPage = '/reset-password',
  }) {
    if (!emailVerificationPolicies.contains(emailVerification)) {
      throw ArgumentError.value(emailVerification, 'emailVerification',
          'must be one of ${emailVerificationPolicies.join(", ")}.');
    }
    if (!RegExp(r'^/[A-Za-z0-9._~/-]*$').hasMatch(verifyEmailPage)) {
      throw ArgumentError.value(
          verifyEmailPage, 'verifyEmailPage', 'must be a path such as /verify-email.');
    }
    if (!RegExp(r'^/[A-Za-z0-9._~/-]*$').hasMatch(resetPasswordPage)) {
      throw ArgumentError.value(
          resetPasswordPage, 'resetPasswordPage', 'must be a path such as /reset-password.');
    }
    final String page = _literal(verifyEmailPage);
    final String resetPage = _literal(resetPasswordPage);
    final String name = _literal(appName);
    final String site = siteUrl == null || siteUrl.trim().isEmpty ? 'null' : _literal(siteUrl.trim());
    return '''
// GENERATED CODE - DO NOT MODIFY BY HAND

import 'dart:async';
import 'dart:io';

import 'package:dartvel_core/dartvel.dart' hide Platform;

/// The name mail about a person's account is sent under.
const String dartvelAccountAppName = $name;

/// The public address of the site, `dartvel.seo.siteUrl`: what a link in a
/// mail is made under, since a mail is read away from the application. Null
/// makes a link a path and a query.
const String? dartvelAccountSiteUrl = $site;

/// What is asked of an address at sign-up, `dartvel.auth.emailVerification`.
const DVEmailVerificationPolicy dartvelEmailVerification = DVEmailVerificationPolicy.$emailVerification;

/// The page the link in the confirmation mail opens.
const String dartvelVerifyEmailPage = $page;

/// Whether a forgotten password can be reset by an e-mailed link,
/// `dartvel.auth.passwordReset`.
const bool dartvelPasswordReset = $passwordReset;

/// The page the link in the reset mail opens.
const String dartvelResetPasswordPage = $resetPage;

/// How long a deleted account waits before it is erased --
/// `dartvel.auth.deletionGraceDays`. Signing in within it cancels the
/// deletion. Zero erases at once.
const Duration dartvelAccountDeletionGrace = Duration(days: ${deletionGrace.inDays});

/// The mail that carries the code confirming a new e-mail address, as the
/// generated server sends it through `DV.Notifications.mail`.
///
/// Sent only to the address being confirmed. The code is in the body and
/// nowhere else -- not the subject, which mail clients show in notifications
/// and lists. Replace it with
/// `DVAuthEndpoints.install(emailVerificationMail: ...)`.
DVMailMessage dartvelEmailVerificationMail(DVEmailVerification verification) =>
    DVMailMessage(
      from: verification.from,
      to: <DVMailAddress>[DVMailAddress(verification.to)],
      subject: 'Confirm your new e-mail address for \$dartvelAccountAppName',
      text: 'Enter this code in \$dartvelAccountAppName to confirm this address '
          'for your account:\\n\\n'
          '\${verification.code}\\n\\n'
          'It works once, for \${verification.validFor.inMinutes} minutes. If '
          'you did not ask to change your address, ignore this message: '
          'nothing changes until the code is entered.',
    );

/// The mail that carries the link confirming an address at sign-up, as the
/// generated server sends it through `DV.Notifications.mail`.
///
/// The link is in the body and nowhere else -- not the subject, which mail
/// clients show in notifications and lists. Replace it with
/// `DVAuthEndpoints.install(addressConfirmationMail: ...)`.
DVMailMessage dartvelAddressConfirmationMail(DVAddressConfirmation confirmation) =>
    DVMailMessage(
      from: confirmation.from,
      to: <DVMailAddress>[DVMailAddress(confirmation.to)],
      subject: 'Confirm your e-mail address for \$dartvelAccountAppName',
      text: 'Open this link to confirm this address for your \$dartvelAccountAppName '
          'account:\\n\\n'
          '\${confirmation.link}\\n\\n'
          'It works once, for \${confirmation.validFor.inHours} hours. If you did '
          'not create an account, ignore this message: nothing happens until '
          'the link is opened.',
    );

/// The mail that carries a password-reset link, as the generated server sends it
/// through `DV.Notifications.mail`.
///
/// The link is in the body and nowhere else -- not the subject, which mail
/// clients show in notifications and lists. Replace it with
/// `DVAuthEndpoints.install(passwordResetMail: ...)`.
DVMailMessage dartvelPasswordResetMail(DVPasswordReset reset) => DVMailMessage(
      from: reset.from,
      to: <DVMailAddress>[DVMailAddress(reset.to)],
      subject: 'Reset your password for \$dartvelAccountAppName',
      text: 'Open this link to choose a new password for your \$dartvelAccountAppName '
          'account:\\n\\n'
          '\${reset.link}\\n\\n'
          'It works once, for \${reset.validFor.inMinutes} minutes. If you did not '
          'ask for this, ignore this message: your password has not changed.',
    );

/// Installs what the generated server gives the account endpoints: the
/// verification mail, the deletion window, and the job that erases an
/// account once its window closes.
void configureDartvelBackendAccounts() {
  DVAuthEndpoints.useGeneratedEmailVerificationMail(dartvelEmailVerificationMail);
  DVAuthEndpoints.useGeneratedAddressConfirmationMail(dartvelAddressConfirmationMail);
  DVAuthEndpoints.useEmailVerification(dartvelEmailVerification, page: dartvelVerifyEmailPage);
  DVAuthEndpoints.useGeneratedPasswordResetMail(dartvelPasswordResetMail);
  DVAuthEndpoints.usePasswordReset(enabled: dartvelPasswordReset, page: dartvelResetPasswordPage);
  DVAuthEndpoints.useDeletionGracePeriod(dartvelAccountDeletionGrace);
  // Only with a window: a worker with no job of the application's own to
  // run still refuses to start.
  if (dartvelAccountDeletionGrace > Duration.zero) {
    DVAuthEndpoints.registerAccountErasureJob();
  }
}

/// Installs the keys signed links -- verification, reset, one-time -- are made
/// and checked with, and where single-use links are recorded as spent.
///
/// `DARTVEL_SIGNING_KEYS` first (`id:secret`, more after commas are retired
/// keys that still verify); otherwise keys the server makes once and keeps in
/// [database], shared by every process. With neither, a development run makes
/// up throwaway keys and says so, and any other run installs nothing: the
/// features that sign a link then refuse, naming the variable, rather than
/// signing with a key somebody could guess. A key that is too weak stops the
/// start. An application that installed its own keys first keeps them.
///
/// A database that cannot be reached, or refuses the table, does not stop the
/// start: a server whose database is down starts and answers each route that
/// needs it with that failure, as it did before signed links. Signing is then
/// off, so a route that signs or checks a link refuses naming
/// `DARTVEL_SIGNING_KEYS`, and a restart once the database is back installs
/// the keys. The line says that signing is off and never the database's own
/// error, which can carry what it was writing.
Future<void> configureDartvelBackendSigning({
  DVDatabaseAdapter? database,
  required Map<String, String> environment,
}) async {
  if (DVSignedRoutes.isInstalled) return;
  DVSigningKeys? keys = DVSigningKeys.fromEnvironment(environment);
  if (keys == null && database != null) {
    try {
      keys = await DVDatabaseSigningKeys(database).load();
    } on Object catch (error) {
      stderr.writeln('dartvel: the database could not give the signing keys '
          '(\${error.runtimeType}), so signed links are off in this process: '
          'set DARTVEL_SIGNING_KEYS to use them without it, or restart once '
          'the database is back.');
      return;
    }
  }
  if (keys == null && environment['DARTVEL_ENVIRONMENT'] == 'development') {
    keys = DVSigningKeys(current: DVSigningKey.random('dev'));
    stderr.writeln('dartvel: no DARTVEL_SIGNING_KEYS and no database, so signed links '
        'use throwaway keys that end with this process.');
  }
  if (keys == null) return;
  final String? site = dartvelAccountSiteUrl;
  final Uri? origin = site == null ? null : Uri.tryParse(site);
  DVSignedRoutes.install(DVSignedRoutes(
    keys: keys,
    store: database == null
        ? DVMemorySignedRouteStore()
        : DVDatabaseSignedRouteStore(database),
    origin: origin != null && origin.hasScheme && origin.hasAuthority ? origin : null,
  ));
}

DVDatabaseVelocityStore? _dartvelRateHits;

/// Where failed sign-ins and `DV.RateLimiter` hits are counted: the
/// application's database when it has one, so a limit holds across every
/// process that serves it, and this process's memory otherwise. In memory a
/// second instance behind a load balancer doubles every budget and a restart
/// hands everybody a fresh one.
DVVelocityStore dartvelVelocityStore(DVDatabaseAdapter? database) {
  if (database == null) return DVMemoryVelocityStore();
  return _dartvelRateHits ??= DVDatabaseVelocityStore(database);
}

/// Gives `DV.RateLimiter` the store [dartvelVelocityStore] answers.
void configureDartvelBackendLimits(DVDatabaseAdapter? database) {
  if (database != null) DVRateLimiter.shared.useStore(dartvelVelocityStore(database));
}

/// Erases the accounts whose deletion window has closed, every [every], in a
/// process that ticks the schedules.
///
/// Started with no window as well. A deletion a person asked for under a
/// window the project has since removed is still scheduled, for the erasesAt
/// they were given, and a sweep that only ran while a window was declared
/// would keep their account for ever. With nothing scheduled a tick finds
/// nothing and does nothing.
Timer dartvelStartAccountDeletionSweep({required Duration every}) =>
    Timer.periodic(every, (Timer _) {
      unawaited(DVAuthEndpoints.eraseDueDeletions());
      // Hits that have left their window need no record any more.
      unawaited(_dartvelRateHits?.purge().then<void>((int _) {}, onError: (Object _) {}));
      // Single-use links whose expiry has passed need no record any more.
      if (DVSignedRoutes.isInstalled) {
        unawaited(DVSignedRoutes.current.store.purge().then<void>((int _) {}, onError: (Object _) {}));
        // And the mailed codes and magic links kept beside them.
        unawaited(DVAuthTokens.purgeExpired().then<void>((int _) {}, onError: (Object _) {}));
      }
    });
''';
  }

  static String _literal(String value) =>
      "'${value.replaceAll(r'\', r'\\').replaceAll("'", r"\'").replaceAll(r'$', r'\$').replaceAll('\n', r'\n')}'";
}

/// Which auth endpoints the generated server serves: [AccountGenerator.readApi].
class AuthApi {
  const AuthApi({this.accounts = true, this.signUp = true});

  /// The application has accounts: the `/auth/*` endpoints are served.
  final bool accounts;

  /// `POST /auth/sign-up` is served. Never true without [accounts].
  final bool signUp;
}

/// Where one prebuilt account page is served.
class AccountPageRoute {
  const AccountPageRoute(this.key, this.widget, this.path,
      {required this.requiresSession, this.listed = true});

  /// The page's name under `dartvel.auth.pages`, and its `DVAccountPage`.
  final String key;

  /// The `DV.Auth` member that builds it.
  final String widget;

  final String path;

  /// Whether the route is behind `DVAccountPages.requireSession`.
  final bool requiresSession;

  /// Whether navigation lists it. A page a link lands on is not somewhere to go.
  final bool listed;
}
