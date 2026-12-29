/// The application's own sign-in, as HTTP endpoints the generated backend
/// serves: sign-up, sign-in, a second factor, sign-out, and the signed-in
/// person's sessions.
///
/// The server authenticated a session on every route and nothing it generated
/// ever issued one. What goes wrong here still answers 200, so each guard says
/// where it is:
///
/// * credentials go through [DVCredentialGuard] -- one refusal and one floor
///   of time whether or not the account exists, velocity limits per account
///   and per source, and the breach check at sign-up;
/// * a browser gets the session in an `HttpOnly` cookie -- `__Host-`, or
///   `__Secure-` with the registrable domain when the application's hosts
///   share a session (`DVSessionScope`) -- and never
///   in the body, where a script could read it. Only a request carrying none
///   of the headers a browser sends and a script cannot suppress, and asking
///   for the token with [deliveryHeader], gets it in the body -- and then no
///   cookie;
/// * an account with a second factor gets a session that authenticates
///   nothing until the factor is presented, and the token it rotates to is the
///   first with the person's privilege;
/// * sign-in replaces a session the request already carried, and sign-out
///   revokes on the server, then clears the cookie;
/// * the sessions endpoints answer for the signed-in person's own sessions on
///   the request's tenant: another person's session is not found, and
///   revoking the others never revokes this one;
/// * nothing presented -- a password, a token, a code -- is logged or echoed,
///   and every answer is `no-store`.
library dartvel_core.auth.auth_endpoints;

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import '../../dartvel.dart'
    show
        DVJobPayloadCodec,
        DVJobPayloadCodecs,
        DVMailAddress,
        DVMailMessage,
        DVNotificationMail,
        DVNotificationsService,
        DVQueues;
import '../admin/studio_access.dart' show dvEraseStudioGrants;
import '../admin/studio_activity_table.dart' show dvEraseStudioActivityOf;
import '../analytics/analytics_runtime.dart' show DVPrivacyRuntime;
import '../database/adapter.dart' show DVDatabase;
import '../edge/bot_protection.dart';
import '../edge/credentials.dart';
import '../events/events.dart' show DVEvents;
import '../http/client_address.dart';
import '../http/refusal.dart' show DVRefusal;
import '../http/wintercg.dart';
import '../middleware/body_limit.dart';
import '../observability/observability.dart';
import '../privacy/privacy.dart' show DVErasureResult, DVPrivacy;
import '../tenancy/tenants.dart';
import 'account_deletions.dart';
import 'account_mail.dart';
import 'api_scopes.dart' show DVApiPrincipal;
import 'auth.dart';
import 'auth_events.dart';
import 'first_run_owner.dart';
import 'second_factor.dart';
import 'secret_hash.dart';
import 'session_authentication.dart';
import 'session_scope.dart';
import 'sessions.dart';
import 'signed_routes.dart';
import 'tokens.dart'
    show DVAuthTokenFailure, DVAuthTokenRecord, DVAuthTokenResult, DVAuthTokens;

/// What the application asks of an address at sign-up
/// (`dartvel.auth.emailVerification`).
enum DVEmailVerificationPolicy {
  /// Nothing is sent, nothing is tracked, and the verification endpoints are
  /// not served (404).
  off,

  /// A mail with a signed link goes to the new address when mail and signing
  /// keys are configured, and the account is tracked as unverified until it is
  /// followed. Nothing is blocked; a function that wants a verified account
  /// asks for one with `DVAuthEndpoints.requireVerifiedEmail`. The default.
  optional,

  /// As [optional], and an account that has not confirmed its address cannot
  /// sign in: sign-up answers 202 and issues no session, sign-in answers 403
  /// `email_not_verified` after the password was right. Sign-up refuses (503,
  /// before anything is created) where the mail could not be sent, because an
  /// account nobody can confirm is a lock-out.
  required,
}

/// Handlers for the generated auth routes.
///
/// Each runs inside the request's tenant scope. [session], [sessions],
/// [revoke] and [revokeOthers] also run behind the authentication stage and
/// read [DVSessionPrincipal.current]; the others judge the session they are
/// given themselves, because a session waiting for its second factor -- which
/// the stage refuses -- is the one those endpoints exist to finish or end.
/// CSRF is the generated route's to check, as on every other POST.
class DVAuthEndpoints {
  const DVAuthEndpoints._();

  static const String signUpPath = '/auth/sign-up';
  static const String signInPath = '/auth/sign-in';
  static const String secondFactorPath = '/auth/second-factor';
  static const String signOutPath = '/auth/sign-out';
  static const String sessionPath = '/auth/session';
  static const String sessionsPath = '/auth/sessions';
  static const String revokePath = '/auth/sessions/revoke';
  static const String revokeOthersPath = '/auth/sessions/revoke-others';
  static const String factorsPath = '/auth/factors';
  static const String totpPath = '/auth/factors/totp';
  static const String totpConfirmPath = '/auth/factors/totp/confirm';
  static const String recoveryCodesPath = '/auth/factors/recovery-codes';
  static const String removeFactorPath = '/auth/factors/remove';
  static const String accountPath = '/auth/account';
  static const String emailChangePath = '/auth/account/email';
  static const String emailVerifyPath = '/auth/account/email/verify';
  static const String deleteAccountPath = '/auth/account/delete';
  static const String passwordPath = '/auth/account/password';
  static const String verifyEmailPath = '/auth/verify-email';
  static const String resendVerificationPath = '/auth/verify-email/resend';
  static const String forgotPasswordPath = '/auth/password/forgot';
  static const String resetPasswordPath = '/auth/password/reset';

  /// Every path these endpoints are served under, below the API base path.
  static const List<String> paths = <String>[
    signUpPath,
    signInPath,
    secondFactorPath,
    signOutPath,
    sessionPath,
    sessionsPath,
    revokePath,
    revokeOthersPath,
    factorsPath,
    totpPath,
    totpConfirmPath,
    recoveryCodesPath,
    removeFactorPath,
    accountPath,
    emailChangePath,
    emailVerifyPath,
    deleteAccountPath,
    passwordPath,
    verifyEmailPath,
    resendVerificationPath,
    forgotPasswordPath,
    resetPasswordPath,
  ];

  /// Sent as `token` by a native client that keeps the session token itself.
  /// A browser never gets the token in a body, whatever this says.
  static const String deliveryHeader = 'x-dartvel-session-delivery';

  /// What the platform reports the device as, recorded on the session.
  static const String deviceHeader = 'x-dartvel-device';

  /// The most a body to these endpoints may be.
  static const int maxBodyBytes = 16 * 1024;

  /// Headers a browser attaches to a script's request and the script cannot
  /// remove: their presence means a page is asking.
  static const List<String> _browserHeaders = <String>[
    'origin',
    'sec-fetch-mode',
    'sec-fetch-site',
    'sec-fetch-dest',
  ];

  static DVCredentialGuard? _credentials;
  static DVSecondFactors? _secondFactors;
  static Duration _secondFactorWindow = const Duration(minutes: 10);
  static Duration _stepUpWindow = const Duration(minutes: 10);
  static Future<void> Function(String email, String code)? _sendEmailVerification;
  static DVEmailVerificationPolicy _verification = DVEmailVerificationPolicy.optional;
  static String _verificationPage = '/verify-email';
  static DVAddressConfirmationMail? _addressConfirmationMail;
  static DVAddressConfirmationMail? _generatedAddressConfirmationMail;
  static final Set<Future<void>> _mailInFlight = <Future<void>>{};

  /// How long a confirmation link works.
  static const Duration confirmationLinkLifetime = Duration(hours: 24);

  /// Sets what is asked of an address at sign-up, and the path of the page
  /// the link in the mail opens. Called by the generated server from
  /// `dartvel.auth.emailVerification`; survives [install], because the
  /// application installs its provider without knowing the server did this.
  static void useEmailVerification(
    DVEmailVerificationPolicy policy, {
    String page = '/verify-email',
  }) {
    if (!page.startsWith('/') || page.contains('?') || page.contains('#')) {
      throw ArgumentError.value(page, 'page', 'must be a path such as /verify-email.');
    }
    _verification = policy;
    _verificationPage = page;
  }

  /// The policy in force.
  static DVEmailVerificationPolicy get emailVerification => _verification;

  /// The confirmation mail the generated server builds from the project, with
  /// its name in the subject. An `addressConfirmationMail` passed to
  /// [install] wins over it.
  static void useGeneratedAddressConfirmationMail(DVAddressConfirmationMail template) {
    _generatedAddressConfirmationMail = template;
  }

  /// The mail a confirmation link goes out in when nothing more specific is
  /// installed.
  static DVMailMessage defaultAddressConfirmationMail(DVAddressConfirmation c) =>
      DVMailMessage(
        from: c.from,
        to: <DVMailAddress>[DVMailAddress(c.to)],
        subject: 'Confirm your e-mail address',
        text: 'Open this link to confirm this address for your account:\n\n'
            '${c.link}\n\n'
            'It works once, for ${c.validFor.inHours} hours. If you did not '
            'create an account, ignore this message: nothing happens until '
            'the link is opened.',
      );

  /// Completes when every confirmation mail these endpoints started has been
  /// handed to the mail provider, or failed. The endpoints do not wait for
  /// the provider before answering -- how long a mail server takes must not
  /// tell a caller whether an address has an account -- so a test, or a
  /// server shutting down, waits here instead.
  static Future<void> mailIdle() async {
    while (_mailInFlight.isNotEmpty) {
      await Future.wait(_mailInFlight.toList());
    }
  }

  static bool _passwordReset = true;
  static String _passwordResetPage = '/reset-password';
  static DVPasswordResetMail? _passwordResetMail;
  static DVPasswordResetMail? _generatedPasswordResetMail;

  /// How long a reset link works. Shorter than a confirmation link: a reset
  /// is a credential, and an hour is long enough to find a phone.
  static const Duration passwordResetLinkLifetime = Duration(hours: 1);

  /// Sets whether a password can be reset by an e-mailed link, and the path
  /// of the page the link opens. Called by the generated server from
  /// `dartvel.auth.passwordReset`; survives [install].
  static void usePasswordReset({bool enabled = true, String page = '/reset-password'}) {
    if (!page.startsWith('/') || page.contains('?') || page.contains('#')) {
      throw ArgumentError.value(page, 'page', 'must be a path such as /reset-password.');
    }
    _passwordReset = enabled;
    _passwordResetPage = page;
  }

  /// Whether a password can be reset by an e-mailed link.
  static bool get passwordResetEnabled => _passwordReset;

  /// The reset mail the generated server builds from the project, with its
  /// name in the subject. A `passwordResetMail` passed to [install] wins.
  static void useGeneratedPasswordResetMail(DVPasswordResetMail template) {
    _generatedPasswordResetMail = template;
  }

  /// The mail a reset link goes out in when nothing more specific is
  /// installed.
  static DVMailMessage defaultPasswordResetMail(DVPasswordReset r) => DVMailMessage(
        from: r.from,
        to: <DVMailAddress>[DVMailAddress(r.to)],
        subject: 'Reset your password',
        text: 'Open this link to choose a new password:\n\n'
            '${r.link}\n\n'
            'It works once, for ${r.validFor.inMinutes} minutes. If you did not '
            'ask for this, ignore this message: your password has not changed.',
      );

  static DVPrivacy? _privacy;
  static DVEmailVerificationMail? _emailVerificationMail;
  static DVEmailVerificationMail? _generatedEmailVerificationMail;
  static DVAuthTokens _verificationTokens =
      DVAuthTokens(lifetime: const Duration(minutes: 30));

  /// Makes these endpoints sign people in through [credentials], with
  /// [secondFactors] when accounts may have one.
  ///
  /// [secondFactorWindow] is how long a session issued by a password alone
  /// may wait for its second factor before it is revoked. [stepUpWindow] is
  /// how recently a second factor must have been presented for a session to
  /// generate recovery codes -- what a stolen session would do first, to
  /// keep the account after the session is revoked.
  ///
  /// [sendEmailVerification] delivers the code that proves a new address
  /// receives mail. Without it the code goes through `DV.Notifications.mail`
  /// from `DV.Notifications.useMailSender`, as [emailVerificationMail] builds
  /// it -- or the template the generated server installs -- and an address
  /// change is refused, naming what to configure, while mail has nowhere to
  /// go. [privacy] is the project's Data Compliance erasure, which deleting
  /// an account runs before the account is removed; without it the
  /// `DV.Privacy` the generated server configures from `DARTVEL_PRIVACY_KEY`
  /// runs, and deletion is refused while neither exists.
  /// [verificationTokens] keeps the codes, hashed.
  static void install({
    required DVCredentialGuard credentials,
    DVSecondFactors? secondFactors,
    Duration secondFactorWindow = const Duration(minutes: 10),
    Duration stepUpWindow = const Duration(minutes: 10),
    Future<void> Function(String email, String code)? sendEmailVerification,
    DVPrivacy? privacy,
    DVAuthTokens? verificationTokens,
    DVEmailVerificationMail? emailVerificationMail,
    DVAddressConfirmationMail? addressConfirmationMail,
    DVPasswordResetMail? passwordResetMail,
  }) {
    _addressConfirmationMail = addressConfirmationMail;
    _passwordResetMail = passwordResetMail;
    _credentials = credentials;
    _secondFactors = secondFactors;
    _secondFactorWindow = secondFactorWindow;
    _stepUpWindow = stepUpWindow;
    _sendEmailVerification = sendEmailVerification;
    _privacy = privacy;
    _emailVerificationMail = emailVerificationMail;
    _verificationTokens =
        verificationTokens ?? DVAuthTokens(lifetime: const Duration(minutes: 30));
  }

  /// Takes the installed provider away, for a test.
  static void uninstall() {
    _credentials = null;
    _secondFactors = null;
    _secondFactorWindow = const Duration(minutes: 10);
    _stepUpWindow = const Duration(minutes: 10);
    _sendEmailVerification = null;
    _privacy = null;
    _emailVerificationMail = null;
    _generatedEmailVerificationMail = null;
    _addressConfirmationMail = null;
    _generatedAddressConfirmationMail = null;
    _verification = DVEmailVerificationPolicy.optional;
    _verificationPage = '/verify-email';
    _passwordResetMail = null;
    _generatedPasswordResetMail = null;
    _passwordReset = true;
    _passwordResetPage = '/reset-password';
    _verificationTokens = DVAuthTokens(lifetime: const Duration(minutes: 30));
  }

  /// The verification mail the generated server builds from the project --
  /// its name in the subject. Called by the generated server; an
  /// `emailVerificationMail` passed to [install] wins over it, and it
  /// survives [install] because the application installs its provider
  /// without knowing the server did this.
  static void useGeneratedEmailVerificationMail(DVEmailVerificationMail template) {
    _generatedEmailVerificationMail = template;
  }

  /// The mail a verification code goes out in when nothing more specific is
  /// installed.
  static DVMailMessage defaultEmailVerificationMail(DVEmailVerification v) =>
      DVMailMessage(
        from: v.from,
        to: <DVMailAddress>[DVMailAddress(v.to)],
        subject: 'Confirm your new e-mail address',
        text: 'Enter this code to confirm this address for your account:\n\n'
            '${v.code}\n\n'
            'It works once, for ${v.validFor.inMinutes} minutes. If you did not '
            'ask to change your address, ignore this message: nothing changes '
            'until the code is entered.',
      );

  /// The time deletion windows are measured by. A test moves it; nothing
  /// else should.
  static DateTime Function() clock = DateTime.now;

  static Duration _deletionGrace = Duration.zero;
  static DVAccountDeletionStore? _deletions;

  /// How long a deleted account waits before it is erased, during which
  /// signing in cancels the deletion. Zero erases at once.
  static Duration get deletionGracePeriod => _deletionGrace;

  /// Sets [deletionGracePeriod]: `dartvel.auth.deletionGraceDays`, installed
  /// by the generated server. Survives [install].
  static void useDeletionGracePeriod(Duration grace) {
    if (grace.isNegative) {
      throw ArgumentError.value(grace, 'grace', 'must not be negative');
    }
    _deletionGrace = grace;
  }

  /// The queue [DVAccountErasureJob] runs on.
  static const String accountErasureQueue = 'dartvel-account-erasure';

  /// How long an erasure may hold a deletion before a sweep takes it again,
  /// for a process that stopped half way through one.
  static const Duration staleErasureClaim = Duration(minutes: 30);

  /// Registers [DVAccountErasureJob]'s codec and handler with `DVQueues`.
  static void registerAccountErasureJob() {
    const DVJobPayloadCodecs().register<DVAccountErasureJob>(
      const DVJobPayloadCodec<DVAccountErasureJob>(
        name: DVAccountErasureJob.codecName,
        encode: DVAccountErasureJob.encode,
        decode: DVAccountErasureJob.decode,
      ),
    );
    const DVQueues().register<DVAccountErasureJob>(eraseScheduledAccount);
  }

  /// Queues an erasure for every deletion whose window has closed, and works
  /// them here, answering how many completed.
  ///
  /// Worked by the process that queued them as well as by any worker on a
  /// shared queue: a deployment with no worker for this queue would
  /// otherwise hold every due erasure for ever. A failure is logged by type
  /// and left for the next sweep; nothing about the person is logged.
  static Future<int> eraseDueDeletions() async {
    try {
      final DVPrivacy? privacy = _configuredPrivacy();
      if (privacy == null) return 0;
      final DateTime now = clock().toUtc();
      final List<DVAccountDeletion> due = await _deletionStore(privacy)
          .due(now, staleBefore: now.subtract(staleErasureClaim));
      if (due.isEmpty) return 0;
      registerAccountErasureJob();
      for (final DVAccountDeletion deletion in due) {
        // One attempt per sweep: the sweep is the retry, and a job left to
        // retry beside a new one would claim the same deletion twice.
        await const DVQueues().dispatch<DVAccountErasureJob>(
          DVAccountErasureJob(deletion.userId),
          queue: accountErasureQueue,
          maxAttempts: 1,
        );
      }
      return await const DVQueues()
          .work(queue: accountErasureQueue, maxJobs: due.length);
    } on Object catch (error) {
      DVObservability.logger.error(
          'Due account deletions could not be erased (${error.runtimeType}); '
          'the next sweep tries again.');
      return 0;
    }
  }

  /// Runs [job]: erases the account and removes it, when its deletion is
  /// still scheduled and its window has closed.
  ///
  /// The deletion is claimed by compare-and-set first. A person who signed
  /// in to cancel moved it to cancelled, and the claim finds nothing to take
  /// -- however long the job waited in the queue. An erasure that cannot
  /// reach an adapter (DV-PRIVACY-009) puts the deletion back and throws, so
  /// the account stays until one completes.
  static Future<void> eraseScheduledAccount(DVAccountErasureJob job) async {
    final DVPrivacy? privacy = _configuredPrivacy();
    if (privacy == null) {
      throw StateError('An account erasure is due and DV.Privacy is not '
          'configured in this process. Set DARTVEL_PRIVACY_KEY.');
    }
    final DVAccountDeletionStore store = _deletionStore(privacy);
    final DVAccountDeletion? deletion = await store.find(job.userId);
    if (deletion == null) return;
    final DateTime now = clock().toUtc();
    final DateTime? claimed = deletion.claimedAt;
    final bool claimable = switch (deletion.state) {
      DVAccountDeletionState.scheduled => !now.isBefore(deletion.dueAt),
      DVAccountDeletionState.erasing =>
        claimed != null && now.difference(claimed) >= staleErasureClaim,
      _ => false,
    };
    if (!claimable) return;
    if (!await store.move(job.userId,
        from: deletion.state,
        to: DVAccountDeletionState.erasing,
        claimedAt: claimed,
        newClaimedAt: now)) {
      return;
    }
    try {
      final Object? provider = _credentials?.provider;
      if (provider is! DVAccountProvider) {
        throw StateError('An account erasure is due and no DVAccountProvider '
            'is installed with DVAuthEndpoints.install in this process.');
      }
      final DVErasureResult erasure = await privacy.erase(
        subject: job.userId,
        reason: 'The account holder deleted their account.',
        requestedAt: deletion.requestedAt,
        requestedBy: job.userId,
        runBy: 'DVAuthEndpoints.eraseScheduledAccount',
      );
      if (!erasure.complete) {
        throw StateError('The account erasure could not reach '
            '${erasure.unreached.join(', ')} (DV-PRIVACY-009).');
      }
      await _removeAccount(provider, job.userId, privacy);
      await store.move(job.userId,
          from: DVAccountDeletionState.erasing,
          to: DVAccountDeletionState.erased,
          claimedAt: now);
    } on Object {
      await store.move(job.userId,
          from: DVAccountDeletionState.erasing,
          to: DVAccountDeletionState.scheduled,
          claimedAt: now);
      rethrow;
    }
  }

  static DVPrivacy? _configuredPrivacy() =>
      _privacy ?? (DVPrivacyRuntime.isConfigured ? DVPrivacyRuntime.current : null);

  static DVAccountDeletionStore _deletionStore(DVPrivacy privacy) {
    final DVAccountDeletionStore? existing = _deletions;
    if (existing != null && identical(existing.database, privacy.database)) {
      return existing;
    }
    return _deletions = DVAccountDeletionStore(privacy.database);
  }

  /// What signing in does to a deletion request: null to carry on, with
  /// [cancelled] set when a scheduled deletion was cancelled, or the refusal
  /// for an account whose window has closed.
  ///
  /// Only a [complete] sign-in cancels -- one with its second factor, where
  /// the account has one. A password alone is what somebody else may hold.
  static Future<(Response?, bool)> _deletionAtSignIn(
    String userId, {
    required bool complete,
  }) async {
    final DVPrivacy? privacy = _configuredPrivacy();
    if (privacy == null) return (null, false);
    final DVAccountDeletionStore store = _deletionStore(privacy);
    final DVAccountDeletion? deletion = await store.find(userId);
    if (deletion == null) return (null, false);
    switch (deletion.state) {
      case DVAccountDeletionState.cancelled:
        return (null, false);
      case DVAccountDeletionState.erasing:
      case DVAccountDeletionState.erased:
        return (_accountDeleted(), false);
      case DVAccountDeletionState.scheduled:
        if (!clock().toUtc().isBefore(deletion.dueAt)) {
          return (_accountDeleted(), false);
        }
        if (!complete) return (null, false);
        final bool cancelled = await store.move(userId,
            from: DVAccountDeletionState.scheduled,
            to: DVAccountDeletionState.cancelled);
        // Lost to an erasure claiming it at this moment.
        if (!cancelled) return (_accountDeleted(), false);
        return (null, true);
    }
  }

  static Response _accountDeleted() => _error(
      403, 'account_deleted', 'This account has been deleted.');

  static Future<void> _removeAccount(
      DVAccountProvider provider, String userId, DVPrivacy privacy) async {
    final DVSecondFactors? factors = _secondFactors;
    if (factors != null) {
      await factors.removeTotp(userId);
      await factors.removeRecoveryCodes(userId);
    }
    await _verificationTokens.store.delete(_emailTargetKey(userId));
    // Studio grants are kept in the application's database, the one the
    // erasure walks. Left behind, the deleted id stayed on the list of the
    // application's operators, on every tenant it had been granted. Before
    // the account goes, so a failure here leaves a deletion to try again.
    // A function, not DVStudioGrants: a server built without Studio must
    // not carry Studio's class (server_binary_build_test).
    await dvEraseStudioGrants(privacy.database, userId);
    // The Activity log keeps what was done, not who did it: their id becomes
    // the pseudonym and their address goes.
    await dvEraseStudioActivityOf(privacy.database, userId,
        pseudonym: privacy.pseudonym(userId));
    // The first-run owner record lives where the first run wrote it, the
    // configured database; none is configured, none was written. When it is
    // this account's, it kept the person's id and e-mail address.
    if (const DVDatabase().configuredAdapter != null) {
      await DVFirstRunOwner.forget(userId, pseudonym: privacy.pseudonym(userId));
    }
    await provider.deleteAccount(userId);
    // Erased, not revoked: a revoked session keeps the device, the place and
    // the times it recorded under the person's id, and there is no account
    // left to show them to. Removing them also ends every one of them.
    await DVSessionAuthentication.sessions.erase(userId);
  }

  /// Whether a provider is installed in this process.
  static bool get installed => _credentials != null;

  /// The installed provider, for the framework's other sign-in routes
  /// (`DVExternalSignIn`) that open accounts without a password typed here.
  static AuthProvider? get accountProvider => _credentials?.provider;

  /// The installed provider, when it can describe an account by its id.
  static DVAccountDirectory? get accountDirectory {
    final Object? provider = _credentials?.provider;
    return provider is DVAccountDirectory ? provider : null;
  }

  /// Whether [request] came from a page in a browser.
  static bool isBrowser(Request request) =>
      _browserHeaders.any(request.headers.has);

  /// Whether the session issued to [request] goes in the response body
  /// rather than a cookie: a client that asked, and is not a browser.
  static bool deliversToken(Request request) =>
      !isBrowser(request) &&
      request.headers.get(deliveryHeader)?.trim().toLowerCase() == 'token';

  /// Who a velocity limit counts [request] against: its client address, as
  /// [DVClientAddress] resolves it -- the connection's peer, or the client a
  /// trusted proxy reports.
  ///
  /// This read the first `X-Forwarded-For` entry, which the client writes: a
  /// new one per attempt escaped the per-source limit, and every request
  /// sending none shared one source.
  static String sourceOf(Request request) => DVClientAddress.sourceOf(request);

  // --- credentials -----------------------------------------------------------

  /// `POST /auth/sign-up`: `email`, `password`, optionally `name` and a bot
  /// `challenge` token.
  static Future<Response> signUp(Request request) => _guard(() async {
        final DVCredentialGuard? guard = _credentials;
        if (guard == null) return _notConfigured();
        final _Body body = await _body(request);
        final Response? refused = body.refused;
        if (refused != null) return refused;
        final String? email = body.string('email');
        final String? password = body.string('password');
        if (email == null || password == null) return _missingCredentials();
        // Before the account is made: one nobody could confirm is a lock-out.
        final bool tracks = _verification != DVEmailVerificationPolicy.off &&
            guard.provider is DVEmailVerificationProvider;
        if (_verification == DVEmailVerificationPolicy.required) {
          if (!tracks) return _verificationNotTracked();
          final String? why = _confirmationUnavailable();
          if (why != null) return _confirmationNotConfigured(why);
        }
        final AuthUser? user;
        try {
          user = await guard.signUp(
            email,
            password,
            name: body.string('name'),
            source: sourceOf(request),
            challengeToken: body.string('challenge'),
          );
        } on Object catch (error) {
          return _credentialError(error);
        }
        if (user == null) return _credentialError(AuthException.invalidCredentials);
        if (tracks && _confirmationUnavailable() == null) _sendConfirmation(user);
        await _announce(DVRegistered(
          at: clock().toUtc(),
          tenant: const DVTenants().currentTenant,
          userId: user.id,
          email: user.email,
        ));
        if (_verification == DVEmailVerificationPolicy.required) {
          return _json(202, <String, Object?>{
            'user': _userFields(user),
            'verificationRequired': true,
          });
        }
        return _issue(request, user);
      });

  /// `POST /auth/sign-in`: `email` and `password`.
  static Future<Response> signIn(Request request) => _guard(() async {
        final DVCredentialGuard? guard = _credentials;
        if (guard == null) return _notConfigured();
        final _Body body = await _body(request);
        final Response? refused = body.refused;
        if (refused != null) return refused;
        final String? email = body.string('email');
        final String? password = body.string('password');
        if (email == null || password == null) return _missingCredentials();
        final AuthUser? user;
        try {
          user = await guard.signIn(email, password, source: sourceOf(request));
        } on Object catch (error) {
          await _announceSignInFailure(error, email, sourceOf(request));
          return _credentialError(error);
        }
        if (user == null) {
          await _announceSignInFailure(AuthException.invalidCredentials, email, sourceOf(request));
          return _credentialError(AuthException.invalidCredentials);
        }
        // After the password was right, so this says nothing to somebody who
        // only guessed an address.
        if (_verification == DVEmailVerificationPolicy.required &&
            user.emailVerified == false) {
          return _error(403, 'email_not_verified',
              'Confirm your e-mail address first: open the link we sent you.');
        }
        return _issue(request, user);
      });

  /// `POST /auth/second-factor`: `code` from the account's authenticator, or
  /// one `recoveryCode`, presented with the session the sign-in issued.
  ///
  /// Also step-up for a live session: presenting a factor again records it
  /// again. Either way the session rotates.
  static Future<Response> secondFactor(Request request) => _guard(() async {
        final DVCredentialGuard? guard = _credentials;
        if (guard == null) return _notConfigured();
        final DVSecondFactors? factors = _secondFactors;
        if (factors == null) return _text(404, 'Not Found');
        final DVSessionAuthentication stage = _stage();
        final _Presented? presented = _presented(request, stage);
        if (presented == null) return _unauthenticated();
        final DVSessions sessions = DVSessionAuthentication.sessions;
        final DVSessionCheck check = await sessions.check(
          presented.token,
          tenant: const DVTenants().currentTenant,
        );
        final DVSession? session = check.session;
        if (session == null) return _invalidSession(stage, presented, request: request);
        if (session.mfaPending &&
            DateTime.now().toUtc().difference(session.createdAt) >
                _secondFactorWindow) {
          await sessions.revoke(session.id);
          return _invalidSession(stage, presented, request: request);
        }
        final _Body body = await _body(request);
        final Response? refused = body.refused;
        if (refused != null) return refused;
        final String? code = body.string('code');
        final String? recoveryCode = body.string('recoveryCode');
        if (code == null && recoveryCode == null) {
          return _error(400, 'invalid_request',
              'A code or a recovery code is required.');
        }
        // Counted against the account the session belongs to, so guessing
        // codes is limited however many sign-ins it is spread across.
        final String account = 'second-factor:${session.userId}';
        final String source = sourceOf(request);
        final DVVelocityRefusal? locked =
            await guard.velocity.check(account: account, source: source);
        if (locked != null) return _velocity(locked);
        final bool verified = code != null
            ? await factors.verifyTotp(session.userId, code)
            : await factors.redeemRecoveryCode(session.userId, recoveryCode!);
        if (!verified) {
          await guard.velocity.recordFailure(account: account, source: source);
          return _error(400, 'invalid_code', 'That code is not valid.');
        }
        await guard.velocity.recordSuccess(account: account);
        final (Response? deleted, bool deletionCancelled) =
            await _deletionAtSignIn(session.userId, complete: true);
        if (deleted != null) {
          await sessions.revoke(session.id);
          return deleted;
        }
        final DVIssuedSession completed =
            await sessions.completeMfa(presented.token);
        final AuthUser? signedIn = await _userOf(session.userId);
        if (signedIn != null) await _announceLoggedIn(signedIn, request);
        return _deliver(request, stage, completed, <String, Object?>{
          'mfaRequired': false,
          if (deletionCancelled) 'deletionCancelled': true,
        });
      });

  /// `POST /auth/sign-out`: revokes the session the request carries, on the
  /// server, and clears the cookie. Answers 204 whether or not there was a
  /// live session, so a client can always finish signing out.
  static Future<Response> signOut(Request request) => _guard(() async {
        final DVSessionAuthentication? stage = DVSessionAuthentication.installed;
        final DVSessionCookie cookie = stage?.cookie ?? const DVSessionCookie();
        if (stage != null) {
          final _Presented? presented = _presented(request, stage);
          if (presented != null) {
            final DVSessions sessions = DVSessionAuthentication.sessions;
            final DVSession? session = (await sessions.check(
              presented.token,
              tenant: const DVTenants().currentTenant,
            ))
                .session;
            if (session != null) {
              await sessions.revoke(session.id);
              await _announce(DVLoggedOut(
                at: clock().toUtc(),
                tenant: session.tenant,
                userId: session.userId,
                source: sourceOf(request),
              ));
            }
          }
        }
        return Response(
          204,
          headers: Headers(<String, Object?>{
            ..._noStore,
            // Every name the session may be under on this host: the cookie
            // the application's hosts share and any old __Host- one, so
            // signing out here signs out on every sibling.
            'set-cookie': cookie.clearHeaders(
                development: _plainCookie(request, stage),
                host: DVSessionScope.requestHost(request)),
          }),
        );
      });

  // --- the signed-in person's sessions ---------------------------------------

  /// `GET /auth/session`: the session this request authenticated with.
  static Future<Response> session(Request request) => _guard(() async {
        final DVSessionPrincipal? principal = DVSessionPrincipal.current;
        if (principal == null) return _unauthenticated();
        return _json(200, <String, Object?>{
          'session': <String, Object?>{
            ...principal.session.toJson(),
            'isCurrent': true,
          },
          // Who the session belongs to, so a client restoring itself at
          // start learns the signed-in person in this one request.
          'user': await _userJson(principal),
        });
      });

  /// `GET /auth/sessions`: every live session of the signed-in person on
  /// this tenant, newest sign-in first, with this one marked current.
  static Future<Response> sessions(Request request) => _guard(() async {
        final DVSessionPrincipal? principal = DVSessionPrincipal.current;
        if (principal == null) return _unauthenticated();
        return _json(200, <String, Object?>{
          'sessions': <Object?>[
            for (final DVSession s in await _own(principal))
              <String, Object?>{
                ...s.toJson(),
                'isCurrent': s.id == principal.session.id,
              },
          ],
        });
      });

  /// `POST /auth/sessions/revoke`: `id`, one of the signed-in person's own
  /// sessions. Anything else is 404, so a guessed id says nothing about
  /// whether it belongs to somebody.
  static Future<Response> revoke(Request request) => _guard(() async {
        final DVSessionPrincipal? principal = DVSessionPrincipal.current;
        if (principal == null) return _unauthenticated();
        final _Body body = await _body(request);
        final Response? refused = body.refused;
        if (refused != null) return refused;
        final String? id = body.string('id');
        if (id == null) {
          return _error(400, 'invalid_request', 'A session id is required.');
        }
        DVSession? target;
        for (final DVSession s in await _own(principal)) {
          if (s.id == id) target = s;
        }
        if (target == null) return _text(404, 'Not Found');
        await DVSessionAuthentication.sessions.revoke(target.id);
        final DVSessionAuthentication stage = _stage();
        return Response(
          204,
          headers: Headers(<String, Object?>{
            ..._noStore,
            // Revoking this session is signing this device out.
            if (target.id == principal.session.id)
              'set-cookie': _clearCookies(request, stage),
          }),
        );
      });

  /// `POST /auth/sessions/revoke-others`: every other live session of the
  /// signed-in person on this tenant. Answers how many.
  static Future<Response> revokeOthers(Request request) => _guard(() async {
        final DVSessionPrincipal? principal = DVSessionPrincipal.current;
        if (principal == null) return _unauthenticated();
        int revoked = 0;
        for (final DVSession s in await _own(principal)) {
          if (s.id == principal.session.id) continue;
          await DVSessionAuthentication.sessions.revoke(s.id);
          revoked++;
        }
        return _json(200, <String, Object?>{'revoked': revoked});
      });

  // --- the signed-in person's second factors ---------------------------------

  /// `GET /auth/factors`: whether the signed-in person has an authenticator
  /// and how many unspent recovery codes. A count, never a code.
  static Future<Response> factors(Request request) => _guard(() async {
        final DVSessionPrincipal? principal = DVSessionPrincipal.current;
        if (principal == null) return _unauthenticated();
        final DVSecondFactors? factors = _secondFactors;
        if (factors == null) return _text(404, 'Not Found');
        return _json(200, await _factorStatus(factors, principal.userId));
      });

  /// `POST /auth/factors/totp`: starts enrolling an authenticator app and
  /// answers its secret and the `otpauth://` URI a QR code encodes.
  ///
  /// Nothing is active afterwards. Sign-in asks for no code until
  /// [confirmTotp] proves the app holds the secret, so an enrollment
  /// abandoned half way does not lock the account behind an app nobody set
  /// up. Refused while an authenticator is active: replacing one is removing
  /// it, which needs a second factor.
  static Future<Response> beginTotp(Request request) => _guard(() async {
        final DVSessionPrincipal? principal = DVSessionPrincipal.current;
        if (principal == null) return _unauthenticated();
        final DVSecondFactors? factors = _secondFactors;
        if (factors == null) return _text(404, 'Not Found');
        if (await factors.hasTotp(principal.userId)) return _factorExists();
        final DVTotpEnrollment enrollment = await factors.beginTotp(
          principal.userId,
          account: await _accountName(principal),
        );
        return _json(200, <String, Object?>{
          'secret': enrollment.secret,
          'uri': enrollment.uri.toString(),
        });
      });

  /// `POST /auth/factors/totp/confirm`: `code` from the app being enrolled.
  /// Activates the authenticator and rotates the session with the factor
  /// recorded, since the code just proved it.
  static Future<Response> confirmTotp(Request request) => _guard(() async {
        final DVSessionPrincipal? principal = DVSessionPrincipal.current;
        if (principal == null) return _unauthenticated();
        final DVCredentialGuard? guard = _credentials;
        if (guard == null) return _notConfigured();
        final DVSecondFactors? factors = _secondFactors;
        if (factors == null) return _text(404, 'Not Found');
        final _Body body = await _body(request);
        final Response? refused = body.refused;
        if (refused != null) return refused;
        final String? code = body.string('code');
        if (code == null) {
          return _error(400, 'invalid_request', 'A code is required.');
        }
        final Response? failed = await _presentFactor(
          guard,
          request,
          principal.userId,
          () => factors.confirmTotp(principal.userId, code),
        );
        if (failed != null) return failed;
        // The other half. A no-op for anybody who is not the first owner.
        await DVFirstRunOwner.recordSecondFactor(principal.userId);
        final _Rotated? rotated =
            await _rotate(request, factorPresented: true);
        if (rotated == null) return _unauthenticated();
        return _deliver(request, rotated.stage, rotated.issued, <String, Object?>{
          'factors': await _factorStatus(factors, principal.userId),
        }, bearer: rotated.bearer);
      });

  /// `POST /auth/factors/recovery-codes`: a new set of recovery codes,
  /// replacing every earlier one, answered this once. Stored only as salted
  /// HMACs, so no endpoint can show them again.
  ///
  /// Needs an active authenticator -- a recovery code recovers a second
  /// factor -- and one presented within the step-up window: a stolen session
  /// that could print itself recovery codes would keep the account after the
  /// session was revoked.
  static Future<Response> recoveryCodes(Request request) => _guard(() async {
        final DVSessionPrincipal? principal = DVSessionPrincipal.current;
        if (principal == null) return _unauthenticated();
        final DVSecondFactors? factors = _secondFactors;
        if (factors == null) return _text(404, 'Not Found');
        if (!await factors.hasTotp(principal.userId)) return _noSecondFactor();
        final DVMfa fresh = DVMfa.recent(_stepUpWindow);
        if (!fresh.isSatisfiedBy(principal.session, DateTime.now().toUtc())) {
          return stepUpRequired(fresh);
        }
        // Rotated first: a rotation that failed after the codes were replaced
        // would have spent the old set and delivered nothing.
        final _Rotated? rotated =
            await _rotate(request, factorPresented: false);
        if (rotated == null) return _unauthenticated();
        final DVRecoveryCodes codes =
            await factors.regenerateRecoveryCodes(principal.userId);
        return _deliver(request, rotated.stage, rotated.issued, <String, Object?>{
          'recoveryCodes': codes.codes,
          'generatedAt': codes.generatedAt.toUtc().toIso8601String(),
        }, bearer: rotated.bearer);
      });

  /// `POST /auth/factors/remove`: `code` from the authenticator, or one
  /// `recoveryCode`, presented in this request. Removes the authenticator
  /// and every recovery code, and rotates the session.
  ///
  /// A recent factor on the session is not enough: removing the second
  /// factor is the one change that makes a stolen password sufficient again,
  /// so it takes the factor itself.
  static Future<Response> removeFactor(Request request) => _guard(() async {
        final DVSessionPrincipal? principal = DVSessionPrincipal.current;
        if (principal == null) return _unauthenticated();
        final DVCredentialGuard? guard = _credentials;
        if (guard == null) return _notConfigured();
        final DVSecondFactors? factors = _secondFactors;
        if (factors == null) return _text(404, 'Not Found');
        if (!await factors.hasTotp(principal.userId)) return _noSecondFactor();
        final _Body body = await _body(request);
        final Response? refused = body.refused;
        if (refused != null) return refused;
        final String? code = body.string('code');
        final String? recoveryCode = body.string('recoveryCode');
        if (code == null && recoveryCode == null) {
          return _error(400, 'invalid_request',
              'A code from the authenticator or a recovery code is required.');
        }
        final Response? failed = await _presentFactor(
          guard,
          request,
          principal.userId,
          () => code != null
              ? factors.verifyTotp(principal.userId, code)
              : factors.redeemRecoveryCode(principal.userId, recoveryCode!),
        );
        if (failed != null) return failed;
        await factors.removeTotp(principal.userId);
        await factors.removeRecoveryCodes(principal.userId);
        final _Rotated? rotated =
            await _rotate(request, factorPresented: true);
        if (rotated == null) return _unauthenticated();
        return _deliver(request, rotated.stage, rotated.issued, <String, Object?>{
          'factors': await _factorStatus(factors, principal.userId),
        }, bearer: rotated.bearer);
      });

  /// The gate a generated route declaring `mfa:` runs: null when the request's
  /// session meets [policy], otherwise the refusal to answer with.
  ///
  /// Nobody signed in is a plain 401 -- signing in comes first. A caller
  /// authenticated with an API key or an OAuth token is 403: it has no second
  /// factor to present, and a step-up challenge would send it looking for
  /// one. A session without the factor, or with one older than the policy's
  /// window, is [stepUpRequired]. A session still waiting for its second
  /// factor never gets here: the authentication stage refused it.
  static Response? requireMfa(DVMfa policy) {
    final DVSessionPrincipal? principal = DVSessionPrincipal.current;
    if (principal == null) {
      if (DVApiPrincipal.current != null) {
        return _error(403, 'mfa_unavailable',
            'This needs a signed-in person\'s second factor.');
      }
      return _unauthenticated();
    }
    if (policy.isSatisfiedBy(principal.session, DateTime.now().toUtc())) {
      return null;
    }
    return stepUpRequired(policy);
  }

  /// The refusal for a session whose second factor is missing or older than
  /// [policy] allows (`DV-SESSION-001`): RFC 9470's
  /// `insufficient_user_authentication`, with `max_age` when the policy has a
  /// window, so a client asks for a code rather than for a sign-in.
  static Response stepUpRequired(DVMfa policy) {
    final Duration? within = policy.within;
    DVObservability.logger
        .info('DV-SESSION-001: a second factor is required and was not recent.');
    return _json(
      401,
      <String, Object?>{
        'error': 'mfa_required',
        'code': 'DV-SESSION-001',
        'message': 'A second factor is required.',
        if (within != null) 'maxAge': within.inSeconds,
      },
      headers: <String, String>{
        'www-authenticate': within == null
            ? DVSessionAuthentication.mfaChallenge
            : '${DVSessionAuthentication.mfaChallenge}, '
                'max_age=${within.inSeconds}',
      },
    );
  }

  static Future<Map<String, Object?>> _factorStatus(
    DVSecondFactors factors,
    String userId,
  ) async =>
      <String, Object?>{
        'totp': await factors.hasTotp(userId),
        'recoveryCodes': await factors.remainingRecoveryCodes(userId),
      };

  /// What an authenticator app lists the account under: the address, when
  /// the application's user or its provider can say what it is.
  static Future<String> _accountName(DVSessionPrincipal principal) async {
    final Object? user = principal.user;
    if (user is AuthUser) return user.email;
    final Object? provider = _credentials?.provider;
    if (provider is DVAccountDirectory) {
      final AuthUser? found = await provider.userById(principal.userId);
      if (found != null) return found.email;
    }
    return principal.userId;
  }

  /// Checks a presented factor against the account's velocity limit, the
  /// one guessing codes at sign-in counts against. Null when it verified.
  static Future<Response?> _presentFactor(
    DVCredentialGuard guard,
    Request request,
    String userId,
    Future<bool> Function() verify,
  ) async {
    final String account = 'second-factor:$userId';
    final String source = sourceOf(request);
    final DVVelocityRefusal? locked =
        await guard.velocity.check(account: account, source: source);
    if (locked != null) return _velocity(locked);
    if (!await verify()) {
      await guard.velocity.recordFailure(account: account, source: source);
      return _error(400, 'invalid_code', 'That code is not valid.');
    }
    await guard.velocity.recordSuccess(account: account);
    return null;
  }

  /// Rotates the session [request] presented, recording a second factor
  /// when [factorPresented]. Null when it no longer names a live session.
  static Future<_Rotated?> _rotate(
    Request request, {
    required bool factorPresented,
  }) async {
    final DVSessionAuthentication stage = _stage();
    final _Presented? presented = _presented(request, stage);
    if (presented == null) return null;
    final DVSessions sessions = DVSessionAuthentication.sessions;
    final DVIssuedSession issued = factorPresented
        ? await sessions.completeMfa(presented.token)
        : await sessions.rotate(presented.token);
    return _Rotated(stage, issued, bearer: !presented.fromCookie);
  }

  static Response _factorExists() => _error(409, 'factor_exists',
      'This account already has an authenticator. Remove it first.');

  static Response _noSecondFactor() => _error(
      409, 'no_second_factor', 'This account has no second factor.');

  // --- the signed-in person's account ----------------------------------------

  /// `GET /auth/account`: the signed-in person's account, with an address
  /// change still waiting for its code.
  static Future<Response> account(Request request) => _guard(() async {
        final DVSessionPrincipal? principal = DVSessionPrincipal.current;
        if (principal == null) return _unauthenticated();
        return _json(200, <String, Object?>{
          'account': await _accountJson(principal),
        });
      });

  /// `POST /auth/account/email`: `email`, the address the account should
  /// move to. Sends a code to that address and changes nothing.
  ///
  /// The answer is the same whether or not another account has the address:
  /// the session holder learns that only by proving they receive its mail.
  /// Requests count against the account's and the source's velocity limits,
  /// so this is not a way to mail codes to strangers.
  static Future<Response> requestEmailChange(Request request) => _guard(() async {
        final DVSessionPrincipal? principal = DVSessionPrincipal.current;
        if (principal == null) return _unauthenticated();
        final DVCredentialGuard? guard = _credentials;
        if (guard == null) return _notConfigured();
        final Object? provider = guard.provider;
        if (provider is! DVAccountProvider) return _accountChangesNotConfigured();
        // Before anything is minted or recorded: a change that answered 202
        // with no mail able to leave would show the person a pending address
        // and a code that never arrives.
        final Object sender = _verificationSender();
        if (sender is Response) return sender;
        final Future<void> Function(String, String) send =
            sender as Future<void> Function(String, String);
        final _Body body = await _body(request);
        final Response? refused = body.refused;
        if (refused != null) return refused;
        final String? email = body.string('email')?.trim().toLowerCase();
        if (email == null || !_address.hasMatch(email)) {
          return _error(400, 'invalid_email', 'That e-mail address is not valid.');
        }
        final String userId = principal.userId;
        final AuthUser? user = await provider.userById(userId);
        if (user == null) return _unauthenticated();
        if (user.email.toLowerCase() == email) {
          return _error(
              400, 'invalid_request', 'That is already the account\'s address.');
        }
        final String account = _emailChangeKey(userId);
        final String source = sourceOf(request);
        final DVVelocityRefusal? locked =
            await guard.velocity.check(account: account, source: source);
        if (locked != null) return _velocity(locked);
        await guard.velocity.recordFailure(account: account, source: source);
        final String code = await _verificationTokens.issueOtp(account);
        await _verificationTokens.store.put(
          _emailTargetKey(userId),
          DVAuthTokenRecord(
            identifier: email,
            hash: '',
            expiresAt: DateTime.now().add(_verificationTokens.lifetime),
          ),
        );
        try {
          await send(email, code);
        } on Object {
          // Nothing went out, so nothing is pending: the code is unusable
          // without its target, and the account does not show an address the
          // person was never sent anything at.
          await _verificationTokens.store.delete(_emailTargetKey(userId));
          rethrow;
        }
        return _json(202, <String, Object?>{'pendingEmail': email});
      });

  /// How a verification code is delivered: the installed
  /// `sendEmailVerification`, or `DV.Notifications.mail` from its configured
  /// sender. A [Response] refusing the change when neither can send.
  static Object _verificationSender() {
    final Future<void> Function(String, String)? installed = _sendEmailVerification;
    if (installed != null) return installed;
    if (!const DVNotificationMail().isConfigured) {
      return _mailNotConfigured(
          'no mail provider is registered. Register one with '
          'DV.Notifications.mail.useProvider(...)');
    }
    final DVMailAddress? from = const DVNotificationsService().mailSender;
    if (from == null) {
      return _mailNotConfigured(
          'no sender is configured. Call DV.Notifications.useMailSender(...) '
          'with an address the application is authorised to send from');
    }
    final DVEmailVerificationMail template = _emailVerificationMail ??
        _generatedEmailVerificationMail ??
        defaultEmailVerificationMail;
    return (String email, String code) => const DVNotificationMail().send(
          template(DVEmailVerification(
            from: from,
            to: email,
            code: code,
            validFor: _verificationTokens.lifetime,
          )),
        );
  }

  static Response _mailNotConfigured(String why) => _error(
        503,
        'mail_not_configured',
        'Changing an address sends a code to the new address through '
            'DV.Notifications.mail, and $why, or pass sendEmailVerification to '
            'DVAuthEndpoints.install. Nothing was changed.',
      );

  /// `POST /auth/account/email/verify`: `code`, as the new address received
  /// it. The address changes now, and the session rotates.
  static Future<Response> verifyEmailChange(Request request) => _guard(() async {
        final DVSessionPrincipal? principal = DVSessionPrincipal.current;
        if (principal == null) return _unauthenticated();
        final DVCredentialGuard? guard = _credentials;
        if (guard == null) return _notConfigured();
        final Object? provider = guard.provider;
        if (provider is! DVAccountProvider) return _accountChangesNotConfigured();
        final _Body body = await _body(request);
        final Response? refused = body.refused;
        if (refused != null) return refused;
        final String? code = body.string('code');
        if (code == null) {
          return _error(400, 'invalid_request', 'A code is required.');
        }
        final String userId = principal.userId;
        final String? target = await _pendingEmail(userId);
        if (target == null) return _invalidCode();
        final DVAuthTokenResult result =
            await _verificationTokens.redeemOtp(_emailChangeKey(userId), code.trim());
        if (!result.isSuccess) {
          return result.failure == DVAuthTokenFailure.throttled
              ? _error(429, 'too_many_attempts', 'Too many attempts. Request a new code.')
              : _invalidCode();
        }
        await _verificationTokens.store.delete(_emailTargetKey(userId));
        try {
          await provider.changeEmail(userId, target);
          // The code was typed from a mail at this address: that is the proof.
          final Object accounts = provider;
          if (accounts is DVEmailVerificationProvider) {
            await accounts.markEmailVerified(userId);
          }
        } on AuthException catch (error) {
          return switch (error.failure) {
            AuthFailure.accountExists => _error(409, 'account_exists',
                'An account already exists for that e-mail address.'),
            AuthFailure.invalidEmail =>
              _error(400, 'invalid_email', 'That e-mail address is not valid.'),
            _ => throw error,
          };
        }
        final _Rotated? rotated =
            await _rotate(request, factorPresented: false);
        if (rotated == null) return _unauthenticated();
        return _deliver(request, rotated.stage, rotated.issued, <String, Object?>{
          'account': await _accountJson(principal),
        }, bearer: rotated.bearer);
      });

  /// `POST /auth/account/delete`: `confirm: true`, the account's `password`,
  /// and a `code` or `recoveryCode` when it has a second factor.
  ///
  /// Not a row deletion: the project's Data Compliance erasure runs first
  /// where one is installed, and a failure there answers 503 with the account
  /// intact so it can be tried again. Then the second factors, the account and
  /// every session go, and the cookie is cleared.
  static Future<Response> deleteAccount(Request request) => _guard(() async {
        final DVSessionPrincipal? principal = DVSessionPrincipal.current;
        if (principal == null) return _unauthenticated();
        final DVCredentialGuard? guard = _credentials;
        if (guard == null) return _notConfigured();
        final Object? provider = guard.provider;
        if (provider is! DVAccountProvider) return _accountChangesNotConfigured();
        // Checked before the password or a code is spent. Deleting the
        // account without the erasure removes the row a person signs in with
        // and keeps everything else about them -- the deletion Data Compliance
        // says an account deletion must not be -- and answers as if it worked.
        final DVPrivacy? privacy = _configuredPrivacy();
        if (privacy == null) return _erasureNotConfigured();
        final _Body body = await _body(request);
        final Response? refused = body.refused;
        if (refused != null) return refused;
        final Object? confirm = body.fields['confirm'];
        if (confirm != true && confirm != 'true') {
          return _error(400, 'confirmation_required',
              'Deleting an account needs explicit confirmation.');
        }
        final String? password = body.string('password');
        if (password == null) {
          return _error(
              400, 'invalid_request', 'The account\'s password is required.');
        }
        final String userId = principal.userId;
        final AuthUser? user = await provider.userById(userId);
        if (user == null) return _unauthenticated();
        // Re-authentication through the guard, so a wrong password here counts
        // against the account exactly as one at sign-in does.
        try {
          final AuthUser? again = await guard.signIn(user.email, password,
              source: sourceOf(request));
          if (again == null || again.id != userId) {
            return _credentialError(AuthException.invalidCredentials);
          }
        } on Object catch (error) {
          return _credentialError(error);
        }
        final DVSecondFactors? factors = _secondFactors;
        if (factors != null && await factors.hasTotp(userId)) {
          final String? code = body.string('code');
          final String? recoveryCode = body.string('recoveryCode');
          if (code == null && recoveryCode == null) {
            return stepUpRequired(DVMfa.required);
          }
          final Response? failed = await _presentFactor(
            guard,
            request,
            userId,
            () => code != null
                ? factors.verifyTotp(userId, code)
                : factors.redeemRecoveryCode(userId, recoveryCode!),
          );
          if (failed != null) return failed;
        }
        final Duration grace = _deletionGrace;
        if (grace > Duration.zero) {
          // The window the project configured. The person's sessions end now
          // -- a deletion somebody asked for is not an account to keep using
          // -- and the account and its data stay until the window closes,
          // when a sweep erases them. Signing in before then cancels.
          final DateTime now = clock().toUtc();
          final DateTime dueAt = now.add(grace);
          await _deletionStore(privacy)
              .schedule(userId, requestedAt: now, dueAt: dueAt);
          await _verificationTokens.store.delete(_emailTargetKey(userId));
          final DVSessions sessions = DVSessionAuthentication.sessions;
          for (final DVSession session in await sessions.list(userId)) {
            await sessions.revoke(session.id);
          }
          final DVSessionAuthentication stage = _stage();
          return _json(
            202,
            <String, Object?>{
              'scheduled': true,
              'erasesAt': dueAt.toIso8601String(),
            },
            headers: <String, Object>{
              'set-cookie': _clearCookies(request, stage),
            },
          );
        }
        final DVErasureResult erasure = await privacy.erase(
          subject: userId,
          reason: 'The account holder deleted their account.',
          requestedBy: userId,
          runBy: 'DVAuthEndpoints.deleteAccount',
        );
        if (!erasure.complete) {
          // DV-PRIVACY-009: the person's data is still wherever the walk could
          // not reach. The account stays, so the deletion can be asked for
          // again and the walk -- which is repeatable -- finishes the job.
          return _json(503, <String, Object?>{
            'error': 'erasure_incomplete',
            'message': 'The account was not deleted: the erasure could not '
                'reach ${erasure.unreached.join(', ')}. Try again later.',
            'unreached': erasure.unreached,
          });
        }
        await _removeAccount(provider, userId, privacy);
        final DVSessionAuthentication stage = _stage();
        return _json(
          200,
          <String, Object?>{
            'deleted': true,
            'erasure': <String, Object?>{
              'complete': erasure.complete,
              'unreached': erasure.unreached,
              'codes': erasure.codes,
            },
          },
          headers: <String, Object>{
            'set-cookie': _clearCookies(request, stage),
          },
        );
      });

  /// `POST /auth/account/password`: `currentPassword`, `newPassword`, and on
  /// an account with a second factor a `code` or `recoveryCode` unless one
  /// was presented on this session within the step-up window.
  ///
  /// The session is not enough: a session somebody else holds is exactly
  /// what a password change is for ending, and a change it could make alone
  /// would lock the person out of their own account. The current password
  /// is checked through the credential guard, so a wrong one counts as one
  /// at sign-in does. The new one is breach-checked and the provider's rules
  /// apply. Then this session rotates and every other session of the person
  /// -- on every tenant, since a password is the account's -- is revoked.
  static Future<Response> changePassword(Request request) => _guard(() async {
        final DVSessionPrincipal? principal = DVSessionPrincipal.current;
        if (principal == null) return _unauthenticated();
        final DVCredentialGuard? guard = _credentials;
        if (guard == null) return _notConfigured();
        final Object? provider = guard.provider;
        if (provider is! DVPasswordProvider) {
          return _error(
            503,
            'account_changes_not_configured',
            'Changing a password needs a provider that is a '
                'DVPasswordProvider, passed to DVAuthEndpoints.install.',
          );
        }
        final _Body body = await _body(request);
        final Response? refused = body.refused;
        if (refused != null) return refused;
        final String? current = body.string('currentPassword');
        final String? next = body.string('newPassword');
        if (current == null || next == null) {
          return _error(400, 'invalid_request',
              'The current password and a new one are required.');
        }
        final String userId = principal.userId;
        final AuthUser? user = await provider.userById(userId);
        if (user == null) return _unauthenticated();
        try {
          final AuthUser? again =
              await guard.signIn(user.email, current, source: sourceOf(request));
          if (again == null || again.id != userId) {
            return _credentialError(AuthException.invalidCredentials);
          }
        } on Object catch (error) {
          return _credentialError(error);
        }
        bool factorPresented = false;
        final DVSecondFactors? factors = _secondFactors;
        if (factors != null && await factors.hasTotp(userId)) {
          final String? code = body.string('code');
          final String? recoveryCode = body.string('recoveryCode');
          if (code != null || recoveryCode != null) {
            final Response? failed = await _presentFactor(
              guard,
              request,
              userId,
              () => code != null
                  ? factors.verifyTotp(userId, code)
                  : factors.redeemRecoveryCode(userId, recoveryCode!),
            );
            if (failed != null) return failed;
            factorPresented = true;
          } else {
            final DVMfa fresh = DVMfa.recent(_stepUpWindow);
            if (!fresh.isSatisfiedBy(principal.session, DateTime.now().toUtc())) {
              return stepUpRequired(fresh);
            }
          }
        }
        if (next == current) {
          return _error(400, 'password_unchanged',
              'The new password is the current one.');
        }
        try {
          await guard.checkNewPassword(next);
          await provider.changePassword(userId, next);
        } on Object catch (error) {
          return _credentialError(error);
        }
        // Half of what opens Studio on an application's first run. No
        // endpoint of its own: a second password endpoint is a second place
        // for the rate limit, the CSRF check and the session rotation to be
        // got wrong. A no-op for anybody who is not the first owner.
        await DVFirstRunOwner.recordPasswordChanged(userId);
        final _Rotated? rotated =
            await _rotate(request, factorPresented: factorPresented);
        if (rotated == null) return _unauthenticated();
        final DVSessions sessions = DVSessionAuthentication.sessions;
        int revoked = 0;
        for (final DVSession session in await sessions.list(userId)) {
          if (session.id == rotated.issued.session.id) continue;
          await sessions.revoke(session.id);
          revoked++;
        }
        return _deliver(request, rotated.stage, rotated.issued, <String, Object?>{
          'revoked': revoked,
        }, bearer: rotated.bearer);
      });

  /// The signed-in person as `GET /auth/session` describes them: the
  /// account's id, address and name, and nothing waiting to change.
  static Future<Map<String, Object?>> _userJson(
      DVSessionPrincipal principal) async {
    final Map<String, Object?> account = await _accountJson(principal);
    return <String, Object?>{
      for (final MapEntry<String, Object?> entry in account.entries)
        if (entry.key != 'pendingEmail') entry.key: entry.value,
    };
  }

  /// The account as sign-up and sign-in answer it: who, and whether the
  /// address is confirmed, where that is tracked and asked for.
  static Map<String, Object?> _userFields(AuthUser user) => <String, Object?>{
        'id': user.id,
        'email': user.email,
        if (user.name != null) 'name': user.name,
        if (_verification != DVEmailVerificationPolicy.off && user.emailVerified != null)
          'emailVerified': user.emailVerified,
      };

  static Future<Map<String, Object?>> _accountJson(
      DVSessionPrincipal principal) async {
    AuthUser? user;
    final Object? provider = _credentials?.provider;
    if (provider is DVAccountDirectory) {
      user = await provider.userById(principal.userId);
    }
    final Object? resolved = principal.user;
    if (user == null && resolved is AuthUser) user = resolved;
    final String? pending = await _pendingEmail(principal.userId);
    return <String, Object?>{
      'id': principal.userId,
      if (user != null) 'email': user.email,
      if (user?.name != null) 'name': user!.name,
      if (_verification != DVEmailVerificationPolicy.off && user?.emailVerified != null)
        'emailVerified': user!.emailVerified,
      if (pending != null) 'pendingEmail': pending,
    };
  }

  /// The address an account is moving to, while its code is still good.
  static Future<String?> _pendingEmail(String userId) async {
    final DVAuthTokenRecord? record =
        await _verificationTokens.store.get(_emailTargetKey(userId));
    if (record == null) return null;
    if (DateTime.now().isAfter(record.expiresAt)) {
      await _verificationTokens.store.delete(_emailTargetKey(userId));
      return null;
    }
    return record.identifier;
  }

  static String _emailChangeKey(String userId) => 'email-change:$userId';

  static String _emailTargetKey(String userId) => 'email-change-target:$userId';

  static final RegExp _address = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  static Response _invalidCode() =>
      _error(400, 'invalid_code', 'That code is not valid.');

  static Response _accountChangesNotConfigured() => _error(
        503,
        'account_changes_not_configured',
        'Changing or deleting an account needs a provider that is a '
            'DVAccountProvider, passed to DVAuthEndpoints.install.',
      );

  static Response _erasureNotConfigured() => _error(
        503,
        'erasure_not_configured',
        'The account was not deleted. Deleting an account runs the Data '
            'Compliance erasure, and DV.Privacy is not configured in this '
            'process: set DARTVEL_PRIVACY_KEY in the server environment, or '
            'pass privacy to DVAuthEndpoints.install.',
      );

  // --- confirming an address -------------------------------------------------

  /// `POST /auth/verify-email`: `query`, the query string of the link in the
  /// mail, which the confirm page posts. Spends the link and marks the
  /// account verified; answers 200 `{verified: true}`.
  ///
  /// The page opens on GET and only this POST spends the link, so a mail
  /// scanner that fetches every URL in a message cannot use it up. Every way
  /// of being refused -- forged, edited, expired, spent, another route's
  /// link, an account since deleted, an address since changed -- is one 400
  /// `invalid_link`, and failures count against the source, so this is not a
  /// way to guess. When the request carries a session of the account that was
  /// confirmed, the session rotates: the account's standing changed.
  static Future<Response> verifyEmail(Request request) => _guard(() async {
        if (_verification == DVEmailVerificationPolicy.off) return _text(404, 'Not Found');
        final DVCredentialGuard? guard = _credentials;
        if (guard == null) return _notConfigured();
        final Object? provider = guard.provider;
        if (provider is! DVEmailVerificationProvider) return _verificationNotTracked();
        if (!DVSignedRoutes.isInstalled) return _signingNotConfigured();
        final _Body body = await _body(request);
        final Response? refused = body.refused;
        if (refused != null) return refused;
        final String source = sourceOf(request);
        final DVVelocityRefusal? locked = await guard.velocity.checkSource(source: source);
        if (locked != null) return _velocity(locked);
        final String query = (body.string('query') ?? '').trim().replaceFirst(RegExp(r'^\?'), '');
        final DVSignedRouteResult result = query.isEmpty
            ? await DVSignedRoutes.current.verify('/', consume: false)
            : await DVSignedRoutes.current.verify('$_verificationPage?$query');
        final String? userId = result.parameters['uid'];
        final String? binding = result.parameters['a'];
        final AuthUser? user = result.isValid && userId != null
            ? await provider.userById(userId)
            : null;
        if (user == null || binding == null || !DVSecretHash.equals(_binding(user.email), binding)) {
          await guard.velocity.recordSourceFailure(source: source);
          return _error(400, 'invalid_link',
              'This link is not valid, has expired or was already used.');
        }
        await provider.markEmailVerified(user.id);
        await _announce(DVEmailVerified(
          at: clock().toUtc(),
          tenant: const DVTenants().currentTenant,
          userId: user.id,
          email: user.email,
        ));
        final DVSessionAuthentication? stage = DVSessionAuthentication.installed;
        final _Presented? presented = stage == null ? null : _presented(request, stage);
        if (stage != null && presented != null) {
          final DVSession? carried = (await DVSessionAuthentication.sessions.check(
            presented.token,
            tenant: const DVTenants().currentTenant,
          ))
              .session;
          if (carried != null && carried.userId == user.id && !carried.mfaPending) {
            final _Rotated? rotated = await _rotate(request, factorPresented: false);
            if (rotated != null) {
              return _deliver(request, rotated.stage, rotated.issued,
                  <String, Object?>{'verified': true},
                  bearer: rotated.bearer);
            }
          }
        }
        return _json(200, <String, Object?>{'verified': true});
      });

  /// `POST /auth/verify-email/resend`: `email`. Sends a new link to an
  /// address that has an account which is not yet verified, and answers 202
  /// `{sent: true}` whatever happened, so it says nothing about whether the
  /// address has an account or whether it is already verified.
  ///
  /// The mail is sent after the answer, so how long a mail server takes
  /// cannot tell either. Counted per address and per source: a request
  /// counts whether or not it sends anything.
  static Future<Response> resendVerification(Request request) => _guard(() async {
        if (_verification == DVEmailVerificationPolicy.off) return _text(404, 'Not Found');
        final DVCredentialGuard? guard = _credentials;
        if (guard == null) return _notConfigured();
        final Object? provider = guard.provider;
        if (provider is! DVEmailVerificationProvider || provider is! DVAccountLookup) {
          return _verificationNotTracked();
        }
        final String? unavailable = _confirmationUnavailable();
        if (unavailable != null) return _confirmationNotConfigured(unavailable);
        final _Body body = await _body(request);
        final Response? refused = body.refused;
        if (refused != null) return refused;
        final String? email = body.string('email')?.trim().toLowerCase();
        if (email == null || !_address.hasMatch(email)) {
          return _error(400, 'invalid_email', 'That e-mail address is not valid.');
        }
        final String account = 'verify-resend:$email';
        final String source = sourceOf(request);
        final DVVelocityRefusal? locked = await guard.velocity.check(account: account, source: source);
        if (locked != null) return _velocity(locked);
        await guard.velocity.recordFailure(account: account, source: source);
        final AuthUser? user = await (provider as DVAccountLookup).userByEmail(email);
        if (user != null && user.emailVerified == false) _sendConfirmation(user);
        return _json(202, <String, Object?>{'sent': true});
      });

  /// Throws a [DVRefusal] unless the signed-in person's address is confirmed:
  /// 401 for nobody signed in, 403 for an account that has not confirmed.
  /// For a backend function that wants a verified account:
  ///
  /// ```dart
  /// await DV.Auth.requireVerifiedEmail();
  /// ```
  ///
  /// A provider that does not track verification (`emailVerified` is null)
  /// passes: an application whose provider cannot say must not be locked out.
  static Future<void> requireVerifiedEmail() async {
    final DVSessionPrincipal? principal = DVSessionPrincipal.current;
    if (principal == null) {
      throw const DVRefusal('Sign in first.', status: 401);
    }
    final Object? provider = _credentials?.provider;
    if (provider is! DVAccountDirectory) return;
    final AuthUser? user = await provider.userById(principal.userId);
    if (user == null) throw const DVRefusal('Sign in first.', status: 401);
    if (user.emailVerified == false) {
      throw const DVRefusal(
        'Confirm your e-mail address first: open the link we sent you.',
        status: 403,
      );
    }
  }

  /// Why a confirmation mail cannot be sent right now, or null when it can:
  /// what to configure, in a sentence.
  static String? _confirmationUnavailable() {
    if (!DVSignedRoutes.isInstalled) {
      return 'no signing key is configured: set ${DVSigningKeys.environmentVariable}';
    }
    if (!const DVNotificationMail().isConfigured ||
        const DVNotificationsService().mailSender == null) {
      return 'mail is not configured: register a provider with '
          'DV.Notifications.mail.useProvider(...) and a sender with '
          'DV.Notifications.useMailSender(...)';
    }
    return null;
  }

  /// Sends [user] a confirmation link, after the caller has answered. A
  /// failure is logged by type and goes nowhere else: the answer was already
  /// given, and what a mail server said can quote the address.
  static void _sendConfirmation(AuthUser user) {
    late final Future<void> sending;
    sending = Future<void>.sync(() async {
      try {
        final DVMailAddress? from = const DVNotificationsService().mailSender;
        if (from == null || !DVSignedRoutes.isInstalled) return;
        final String link = DVSignedRoutes.current.sign(
          '$_verificationPage?${Uri(queryParameters: <String, String>{
            'uid': user.id,
            'a': _binding(user.email),
          }).query}',
          expires: confirmationLinkLifetime,
          once: true,
        );
        final DVAddressConfirmationMail template = _addressConfirmationMail ??
            _generatedAddressConfirmationMail ??
            defaultAddressConfirmationMail;
        await const DVNotificationMail().send(template(DVAddressConfirmation(
          from: from,
          to: user.email,
          link: link,
          validFor: confirmationLinkLifetime,
        )));
      } on Object catch (error) {
        DVObservability.logger.warn(
            'A confirmation mail could not be sent (${error.runtimeType}).');
      }
    }).whenComplete(() => _mailInFlight.remove(sending));
    _mailInFlight.add(sending);
  }

  /// A short fingerprint of an address, so a link made for one address does
  /// not confirm another, without the address being in the link.
  static String _binding(String email) =>
      DVSecretHash.of(email.trim().toLowerCase()).substring(0, 16);

  static Response _verificationNotTracked() => _error(
        503,
        'email_verification_unavailable',
        'E-mail verification needs a provider that is a '
            'DVEmailVerificationProvider and a DVAccountLookup, passed to '
            'DVAuthEndpoints.install, or dartvel.auth.emailVerification: off.',
      );

  static Response _signingNotConfigured() => _error(
        503,
        'signing_not_configured',
        'No signing key is configured, so no link can be checked. Set '
            '${DVSigningKeys.environmentVariable}.',
      );

  static Response _confirmationNotConfigured(String why) => _error(
        503,
        'mail_not_configured',
        'A confirmation link could not be sent: $why. Nothing was created.',
      );

  // --- resetting a forgotten password ---------------------------------------

  /// `POST /auth/password/forgot`: `email`. Sends a reset link to an address
  /// that has an account, and answers 202 `{sent: true}` whatever happened, so
  /// it says nothing about whether the address has an account.
  ///
  /// The mail is sent after the answer, so how long a mail server takes cannot
  /// tell either. Counted per address and per source: a request counts whether
  /// or not it sends anything, and a made-up address is limited the same as a
  /// real one.
  static Future<Response> forgotPassword(Request request) => _guard(() async {
        if (!_passwordReset) return _text(404, 'Not Found');
        final DVCredentialGuard? guard = _credentials;
        if (guard == null) return _notConfigured();
        final Object? provider = guard.provider;
        if (provider is! DVPasswordProvider || provider is! DVAccountLookup) {
          return _passwordResetNotAvailable();
        }
        final String? unavailable = _confirmationUnavailable();
        if (unavailable != null) return _resetNotConfigured(unavailable);
        final _Body body = await _body(request);
        final Response? refused = body.refused;
        if (refused != null) return refused;
        final String? email = body.string('email')?.trim().toLowerCase();
        if (email == null || !_address.hasMatch(email)) {
          return _error(400, 'invalid_email', 'That e-mail address is not valid.');
        }
        final String account = 'password-forgot:$email';
        final String source = sourceOf(request);
        final DVVelocityRefusal? locked = await guard.velocity.check(account: account, source: source);
        if (locked != null) return _velocity(locked);
        await guard.velocity.recordFailure(account: account, source: source);
        final AuthUser? user = await (provider as DVAccountLookup).userByEmail(email);
        if (user != null) _sendPasswordReset(user);
        return _json(202, <String, Object?>{'sent': true});
      });

  /// `POST /auth/password/reset`: `query`, the query string of the link in the
  /// mail, and `password`, the new one. Sets it, ends every session of the
  /// person on every device, and signs nobody in.
  ///
  /// Nobody is signed in because a reset that signed somebody in would hand a
  /// mailbox a way round a second factor; signing in with the new password
  /// asks for it as always. The address is marked verified, since the link
  /// came from it.
  ///
  /// The order matters. A password the rules refuse (too short, in a breach
  /// corpus) is refused before the link is spent, so a typo is not a dead end;
  /// then the link is spent, atomically, so of any number of simultaneous
  /// posts one sets a password; then the password is set. A link older than
  /// the account's last password change is dead -- by whatever route it
  /// changed -- and every way of being refused is one 400 `invalid_link`.
  static Future<Response> resetPassword(Request request) => _guard(() async {
        if (!_passwordReset) return _text(404, 'Not Found');
        final DVCredentialGuard? guard = _credentials;
        if (guard == null) return _notConfigured();
        final Object? provider = guard.provider;
        if (provider is! DVPasswordProvider) return _passwordResetNotAvailable();
        if (!DVSignedRoutes.isInstalled) return _signingNotConfigured();
        final _Body body = await _body(request);
        final Response? refused = body.refused;
        if (refused != null) return refused;
        final String? next = body.string('password');
        if (next == null) {
          return _error(400, 'invalid_request', 'A new password is required.');
        }
        final String source = sourceOf(request);
        final DVVelocityRefusal? locked = await guard.velocity.checkSource(source: source);
        if (locked != null) return _velocity(locked);
        final String query = (body.string('query') ?? '').trim().replaceFirst(RegExp(r'^\?'), '');
        final DVSignedRoutes signer = DVSignedRoutes.current;
        final String link = '$_passwordResetPage?$query';
        final AuthUser? user = await _resetTarget(provider, signer, link, query);
        if (user == null) {
          await guard.velocity.recordSourceFailure(source: source);
          return _invalidLink();
        }
        try {
          final Object rules = provider;
          if (rules is DVPasswordRules) rules.checkPassword(next);
          await guard.checkNewPassword(next);
        } on Object catch (error) {
          return _credentialError(error);
        }
        // Spent here, atomically; whoever loses a race has the link refused.
        if (!(await signer.verify(link)).isValid) {
          await guard.velocity.recordSourceFailure(source: source);
          return _invalidLink();
        }
        try {
          await provider.changePassword(user.id, next);
        } on Object catch (error) {
          return _credentialError(error);
        }
        await DVFirstRunOwner.recordPasswordChanged(user.id);
        final Object accounts = provider;
        if (accounts is DVEmailVerificationProvider) {
          await accounts.markEmailVerified(user.id);
        }
        await _announce(DVPasswordWasReset(
          at: clock().toUtc(),
          tenant: const DVTenants().currentTenant,
          userId: user.id,
          email: user.email,
        ));
        // Every device, every tenant: a password is the account's.
        final DVSessions sessions = DVSessionAuthentication.sessions;
        for (final DVSession session in await sessions.list(user.id)) {
          await sessions.revoke(session.id);
        }
        await guard.velocity.recordSuccess(account: 'password-forgot:${user.email}');
        return _json(200, <String, Object?>{'reset': true});
      });

  /// The account a reset link is for, or null when the link is no good: not
  /// signed for the reset page, not signed at all, expired, already used, made
  /// for another address, for an account that is gone, or older than the
  /// account's last password change. Looks without spending.
  static Future<AuthUser?> _resetTarget(
    DVPasswordProvider provider,
    DVSignedRoutes signer,
    String link,
    String query,
  ) async {
    if (query.isEmpty) return null;
    final DVSignedRouteResult result = await signer.verify(link, consume: false);
    final String? userId = result.parameters['uid'];
    final String? binding = result.parameters['a'];
    final int? issuedAt = int.tryParse(result.parameters['t'] ?? '');
    if (!result.isValid || userId == null || binding == null || issuedAt == null) {
      return null;
    }
    final AuthUser? user = await provider.userById(userId);
    if (user == null || !DVSecretHash.equals(_binding(user.email), binding)) return null;
    final Object age = provider;
    if (age is DVPasswordAgeProvider) {
      final DateTime? changed = await age.passwordChangedAt(user.id);
      if (changed != null && changed.toUtc().millisecondsSinceEpoch > issuedAt) return null;
    }
    return user;
  }

  /// Sends [user] a reset link, after the caller has answered. A failure is
  /// logged by type and goes nowhere else.
  static void _sendPasswordReset(AuthUser user) {
    late final Future<void> sending;
    sending = Future<void>.sync(() async {
      try {
        final DVMailAddress? from = const DVNotificationsService().mailSender;
        if (from == null || !DVSignedRoutes.isInstalled) return;
        final String link = DVSignedRoutes.current.sign(
          '$_passwordResetPage?${Uri(queryParameters: <String, String>{
            'uid': user.id,
            'a': _binding(user.email),
            't': '${clock().toUtc().millisecondsSinceEpoch}',
          }).query}',
          expires: passwordResetLinkLifetime,
          once: true,
        );
        final DVPasswordResetMail template =
            _passwordResetMail ?? _generatedPasswordResetMail ?? defaultPasswordResetMail;
        await const DVNotificationMail().send(template(DVPasswordReset(
          from: from,
          to: user.email,
          link: link,
          validFor: passwordResetLinkLifetime,
        )));
      } on Object catch (error) {
        DVObservability.logger
            .warn('A password reset mail could not be sent (${error.runtimeType}).');
      }
    }).whenComplete(() => _mailInFlight.remove(sending));
    _mailInFlight.add(sending);
  }

  static Response _invalidLink() => _error(400, 'invalid_link',
      'This link is not valid, has expired or was already used.');

  static Response _passwordResetNotAvailable() => _error(
        503,
        'password_reset_unavailable',
        'Resetting a password needs a provider that is a DVPasswordProvider '
            'and a DVAccountLookup, passed to DVAuthEndpoints.install, or '
            'dartvel.auth.passwordReset: false.',
      );

  static Response _resetNotConfigured(String why) => _error(
        503,
        'mail_not_configured',
        'A reset link could not be sent: $why.',
      );

  // --- announcing ------------------------------------------------------------

  /// Hands [event] to `DV.Events`. A listener that throws -- an audit log that
  /// is down -- is logged by type and never reaches the person signing in: an
  /// event is a notification of what happened, not a step it depends on.
  static Future<void> _announce(DVAuthEvent event) async {
    try {
      await const DVEvents().dispatch(event);
    } on Object catch (error) {
      DVObservability.logger.warn(
          'A listener of ${event.runtimeType} failed (${error.runtimeType}); '
          'the request carried on.');
    }
  }

  /// What a refused sign-in is announced as: a failed login for a credential
  /// that did not match, a lock-out for a limit that tripped before the
  /// password was tried, and nothing for the rest (a breach refusal, a bot
  /// challenge). The same event for an address that has an account and one
  /// that has not.
  static Future<void> _announceSignInFailure(Object error, String email, String source) async {
    final DateTime at = clock().toUtc();
    final String? tenant = const DVTenants().currentTenant;
    if (error is DVVelocityRefusal) {
      await _announce(DVLockedOut(
        at: at,
        tenant: tenant,
        scope: error.scope,
        retryAfter: error.retryAfter,
        source: source,
      ));
    } else if (error is AuthException) {
      await _announce(DVLoginFailed(
        at: at,
        tenant: tenant,
        email: email.trim().toLowerCase(),
        source: source,
      ));
    }
  }

  /// The account with [id], when the installed provider can describe it.
  static Future<AuthUser?> _userOf(String id) async {
    final Object? provider = _credentials?.provider;
    return provider is DVAccountDirectory ? provider.userById(id) : null;
  }

  static Future<void> _announceLoggedIn(AuthUser user, Request request) =>
      _announce(DVLoggedIn(
        at: clock().toUtc(),
        tenant: const DVTenants().currentTenant,
        userId: user.id,
        email: user.email,
        source: sourceOf(request),
      ));

  // --- issuing ---------------------------------------------------------------

  static Future<Response> _issue(Request request, AuthUser user) async {
    final DVSessionAuthentication stage = _stage();
    final DVSessions sessions = DVSessionAuthentication.sessions;
    final DVSecondFactors? factors = _secondFactors;
    final bool mfaRequired = factors != null && await factors.hasTotp(user.id);
    // A deletion waiting out its window: signing in within it cancels, once
    // the sign-in is complete; after it the account is gone.
    final (Response? deleted, bool deletionCancelled) =
        await _deletionAtSignIn(user.id, complete: !mfaRequired);
    if (deleted != null) return deleted;

    // A session this device already carried is replaced, not left live
    // beside the new one.
    final _Presented? presented = _presented(request, stage);
    if (presented != null) {
      final DVSession? previous = (await sessions.check(
        presented.token,
        tenant: const DVTenants().currentTenant,
      ))
          .session;
      if (previous != null) await sessions.revoke(previous.id);
    }

    final DVIssuedSession issued = await sessions.create(
      user.id,
      device: _device(request),
      claims: mfaRequired
          ? const <String, Object?>{DVSession.mfaPendingClaim: true}
          : const <String, Object?>{},
    );
    // A session that cannot act yet -- a second factor still owed -- is not a
    // login; it is announced when the factor is presented.
    if (!mfaRequired) await _announceLoggedIn(user, request);
    return _deliver(request, stage, issued, <String, Object?>{
      'user': _userFields(user),
      'mfaRequired': mfaRequired,
      if (deletionCancelled) 'deletionCancelled': true,
    });
  }

  /// Issues [user] a browser session as [signIn] does, for a sign-in the
  /// framework finished another way (`DVExternalSignIn`'s callback), and
  /// answers with a 303: to [to] once signed in, to [secondFactorTo] when the
  /// account has a second factor (the session authenticates nothing until it
  /// is presented), or to [refusedTo] for a deleted account.
  ///
  /// Always a cookie, never a token in a body: the caller is a browser
  /// following a redirect. The cookie rules are [signIn]'s, a session the
  /// browser already carried is replaced, and the login is announced.
  /// Applications never call this; it signs in whoever it is given.
  static Future<Response> signInByRedirect(
    Request request,
    AuthUser user, {
    required String to,
    required String secondFactorTo,
    required String refusedTo,
    List<String> extraCookies = const <String>[],
  }) async {
    final DVSessionAuthentication stage = _stage();
    final DVSessions sessions = DVSessionAuthentication.sessions;
    final DVSecondFactors? factors = _secondFactors;
    final bool mfaRequired = factors != null && await factors.hasTotp(user.id);
    final (Response? deleted, bool _) =
        await _deletionAtSignIn(user.id, complete: !mfaRequired);
    Response redirect(String location, List<String> cookies) => Response(
          303,
          headers: Headers(<String, Object?>{
            'location': location,
            if (cookies.isNotEmpty) 'set-cookie': cookies,
            ..._noStore,
          }),
          body: Stream<List<int>>.value(const <int>[]),
        );
    if (deleted != null) return redirect(refusedTo, extraCookies);
    final _Presented? presented = _presented(request, stage);
    if (presented != null) {
      final DVSession? previous = (await sessions.check(
        presented.token,
        tenant: const DVTenants().currentTenant,
      ))
          .session;
      if (previous != null) await sessions.revoke(previous.id);
    }
    final DVIssuedSession issued = await sessions.create(
      user.id,
      device: _device(request),
      claims: mfaRequired
          ? const <String, Object?>{DVSession.mfaPendingClaim: true}
          : const <String, Object?>{},
    );
    if (!mfaRequired) await _announceLoggedIn(user, request);
    return redirect(mfaRequired ? secondFactorTo : to, <String>[
      ..._sessionCookies(request, stage, issued.token),
      ...extraCookies,
    ]);
  }

  /// [bearer] is whether the session being replaced was presented as a
  /// bearer token by something other than a browser: that client holds the
  /// token itself, and a rotated one in a cookie would sign it out.
  static Response _deliver(
    Request request,
    DVSessionAuthentication stage,
    DVIssuedSession issued,
    Map<String, Object?> fields, {
    bool bearer = false,
  }) {
    final bool inBody =
        deliversToken(request) || (bearer && !isBrowser(request));
    return _json(
      200,
      <String, Object?>{
        ...fields,
        'session': issued.session.toJson(),
        if (inBody) 'token': issued.token,
      },
      headers: <String, Object>{
        if (!inBody) 'set-cookie': _sessionCookies(request, stage, issued.token),
      },
    );
  }

  static Future<List<DVSession>> _own(DVSessionPrincipal principal) async => <DVSession>[
        for (final DVSession s
            in await DVSessionAuthentication.sessions.list(principal.userId))
          if (s.tenant == principal.tenant) s,
      ];

  /// Whether this request's cookie drops Secure and the `__Host-` prefix.
  ///
  /// The installed stage says so for a development build; the request says
  /// so when it arrived over plain http at a loopback host, where a browser
  /// refuses a Secure cookie and the sign-in that set it silently does
  /// nothing. That is every `dartvel build web-server` binary run on the
  /// machine that built it.
  static bool _plainCookie(Request request, DVSessionAuthentication? stage) =>
      (stage?.development ?? false) ||
      DVSessionCookie.plainLocal(
        request.url,
        forwardedProto: request.headers.get('x-forwarded-proto'),
        host: request.headers.get('host'),
      );

  /// The `Set-Cookie` values that end this request's browser session on
  /// its host: the shared cookie where the application's hosts share one,
  /// and the host-only `__Host-` cookie always.
  static List<String> _clearCookies(
          Request request, DVSessionAuthentication stage) =>
      stage.cookie.clearHeaders(
        development: _plainCookie(request, stage),
        host: DVSessionScope.requestHost(request),
      );

  /// The `Set-Cookie` values a new session is delivered in on this host:
  /// the cookie, and -- on a host whose session is shared -- the old
  /// `__Host-` cookie cleared, so it cannot outlive a later sign-out.
  static List<String> _sessionCookies(
      Request request, DVSessionAuthentication stage, String token) {
    final bool plain = _plainCookie(request, stage);
    final String? host = DVSessionScope.requestHost(request);
    return <String>[
      stage.cookie.header(token, development: plain, host: host),
      if (stage.cookie.spans(development: plain, host: host))
        stage.cookie.clearHeader(development: plain),
    ];
  }

  static DVSessionAuthentication _stage() =>
      DVSessionAuthentication.installed ??
      (throw StateError('No session authentication is installed.'));

  static _Presented? _presented(Request request, DVSessionAuthentication stage) {
    final String? bearer =
        DVSessionAuthentication.credentialOf(request.headers.get('authorization'));
    if (bearer != null) return _Presented(bearer, fromCookie: false);
    final String? carried = stage.cookie.read(request.headers.get('cookie'),
        development: _plainCookie(request, stage),
        host: DVSessionScope.requestHost(request));
    return carried == null ? null : _Presented(carried, fromCookie: true);
  }

  static final RegExp _printable = RegExp(r'^[\x20-\x7E]{1,120}$');

  static String? _device(Request request) {
    final String? device = request.headers.get(deviceHeader)?.trim();
    return device != null && _printable.hasMatch(device) ? device : null;
  }

  // --- answers ---------------------------------------------------------------

  static const Map<String, Object?> _noStore = <String, Object?>{
    'cache-control': 'no-store',
    'pragma': 'no-cache',
  };

  /// Runs [body], answering 503 with nothing of the failure in it when it
  /// throws: a provider's or a store's message can quote what it was given.
  static Future<Response> _guard(Future<Response> Function() body) async {
    try {
      return await body();
    } on Object catch (error) {
      DVObservability.logger.error(
        'An auth endpoint failed (${error.runtimeType}); the request was '
        'refused.',
      );
      return _text(503, 'Service Unavailable');
    }
  }

  /// Fixed text for each refusal. A provider's own message is not sent: it
  /// may quote the address it was given, or word a missing account
  /// differently from a wrong password.
  static Response _credentialError(Object error) {
    if (error is DVVelocityRefusal) return _velocity(error);
    if (error is DVBreachedPasswordRefusal) {
      return _json(400, <String, Object?>{
        'error': 'breached_password',
        'code': error.code,
        'message': error.message,
      });
    }
    if (error is DVBotRefusal) {
      return _error(403, 'challenge_failed', error.message);
    }
    if (error is AuthException) {
      return switch (error.failure) {
        AuthFailure.accountExists => _error(409, 'account_exists',
            'An account already exists for that e-mail address.'),
        AuthFailure.weakPassword =>
          _error(400, 'weak_password', 'That password is too weak.'),
        AuthFailure.invalidEmail =>
          _error(400, 'invalid_email', 'That e-mail address is not valid.'),
        _ => _error(400, 'invalid_credentials',
            DVCredentialGuard.credentialsRefused.message),
      };
    }
    // The breach corpus could not be asked and the guard fails closed, or
    // anything else the provider threw.
    throw error;
  }

  /// 429 `too_many_attempts`, with how long the lock lasts in `retryAfter`
  /// (seconds) and `Retry-After`, so a sign-in screen can say "Wait 15
  /// minutes" rather than "wrong password". The wait comes from the counts
  /// kept against the identifier that was submitted, whether or not an
  /// account has it, so it tells nothing the 429 did not.
  static Response _velocity(DVVelocityRefusal refusal) {
    final int seconds = refusal.retryAfter <= Duration.zero
        ? 0
        : (refusal.retryAfter.inMilliseconds / 1000).ceil();
    return _json(
      429,
      <String, Object?>{
        'error': 'too_many_attempts',
        'message': refusal.message,
        if (seconds > 0) 'retryAfter': seconds,
      },
      headers: <String, Object>{if (seconds > 0) 'retry-after': '$seconds'},
    );
  }

  static Response _missingCredentials() => _error(
      400, 'invalid_request', 'An e-mail address and a password are required.');

  static Response _notConfigured() => _error(
        503,
        'auth_not_configured',
        'No auth provider is installed in this process. Install one with '
            'DVAuthEndpoints.install(credentials: DVCredentialGuard(provider: '
            '...)) before startBackend.',
      );

  static Response _unauthenticated() => Response(
        401,
        headers: Headers(<String, Object?>{
          'content-type': 'text/plain; charset=utf-8',
          'www-authenticate': 'Bearer',
          ..._noStore,
        }),
        body: Stream<List<int>>.value(utf8.encode('Unauthorized')),
      );

  static Response _invalidSession(
    DVSessionAuthentication stage,
    _Presented presented, {
    Request? request,
  }) =>
      Response(
        401,
        headers: Headers(<String, Object?>{
          'content-type': 'text/plain; charset=utf-8',
          'www-authenticate': 'Bearer error="invalid_token"',
          ..._noStore,
          if (presented.fromCookie)
            'set-cookie': request == null
                ? stage.cookie.clearHeaders(development: stage.development)
                : _clearCookies(request, stage),
        }),
        body: Stream<List<int>>.value(utf8.encode('Unauthorized')),
      );

  static Response _error(int status, String error, String message) =>
      _json(status, <String, Object?>{'error': error, 'message': message});

  static Response _json(
    int status,
    Map<String, Object?> body, {
    Map<String, Object> headers = const <String, Object>{},
  }) =>
      Response(
        status,
        headers: Headers(<String, Object?>{
          'content-type': 'application/json; charset=utf-8',
          ..._noStore,
          ...headers,
        }),
        body: Stream<List<int>>.value(utf8.encode(jsonEncode(body))),
      );

  static Response _text(int status, String message) => Response(
        status,
        headers: Headers(<String, Object?>{
          'content-type': 'text/plain; charset=utf-8',
          ..._noStore,
        }),
        body: Stream<List<int>>.value(utf8.encode(message)),
      );

  /// A JSON object or a urlencoded form, capped at [maxBodyBytes].
  static Future<_Body> _body(Request request) async {
    if (dvDeclaredTooLarge(
      contentLength: request.headers.get('content-length'),
      limit: maxBodyBytes,
    )) {
      return _Body.refused(_text(413, dvTooLargeMessage(maxBodyBytes)));
    }
    final Uint8List? bytes = await dvReadCapped(request.body.stream, maxBodyBytes);
    if (bytes == null) {
      return _Body.refused(_text(413, dvTooLargeMessage(maxBodyBytes)));
    }
    final String raw = utf8.decode(bytes, allowMalformed: true);
    final String type = (request.headers.get('content-type') ?? '').toLowerCase();
    try {
      if (type.contains('application/x-www-form-urlencoded')) {
        return _Body(Uri.splitQueryString(raw));
      }
      if (raw.trim().isEmpty) return const _Body(<String, Object?>{});
      final Object? decoded = jsonDecode(raw);
      if (decoded is Map) return _Body(Map<String, Object?>.from(decoded));
    } on FormatException {
      // Refused below, without quoting it.
    }
    return _Body.refused(
        _error(400, 'invalid_request', 'The body is not a JSON object or a form.'));
  }
}

class _Presented {
  const _Presented(this.token, {required this.fromCookie});

  final String token;
  final bool fromCookie;

  @override
  String toString() => '_Presented(fromCookie: $fromCookie)';
}

class _Rotated {
  const _Rotated(this.stage, this.issued, {required this.bearer});

  final DVSessionAuthentication stage;
  final DVIssuedSession issued;
  final bool bearer;

  @override
  String toString() => '_Rotated(${issued.session.id})';
}

class _Body {
  const _Body(this.fields) : refused = null;

  const _Body.refused(Response this.refused) : fields = const <String, Object?>{};

  final Map<String, Object?> fields;
  final Response? refused;

  String? string(String name) {
    final Object? value = fields[name];
    return value is String && value.isNotEmpty ? value : null;
  }
}
