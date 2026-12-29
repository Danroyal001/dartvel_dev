/// Authentication events, announced through `DV.Events` so an application can
/// audit, notify or count them without the framework knowing how.
///
/// ```dart
/// DV.Events.listen<DVLoginFailed>((DVLoginFailed event) =>
///     audit.record('failed sign-in from ${event.source}'));
/// DV.Events.listen<DVAuthEvent>((DVAuthEvent event) => metrics.count(event.runtimeType));
/// ```
///
/// What an event never carries: a password, a session token, a reset or
/// confirmation link, a one-time code. Listeners forward events to logs,
/// queues and third parties, and those are not places a credential belongs.
/// [DVLoginFailed] carries the address that was typed and where it came from,
/// and does not say whether an account has it -- a listener told that would be
/// an enumeration oracle.
library dartvel_core.auth.auth_events;

/// Something that happened to an account's authentication.
sealed class DVAuthEvent {
  const DVAuthEvent({required this.at, this.tenant});

  /// When, in UTC.
  final DateTime at;

  /// The tenant it happened on.
  final String? tenant;
}

/// Somebody registered: an account was made.
final class DVRegistered extends DVAuthEvent {
  const DVRegistered({
    required super.at,
    super.tenant,
    required this.userId,
    required this.email,
  });

  final String userId;
  final String email;

  @override
  String toString() => 'DVRegistered($userId)';
}

/// Somebody signed in and holds a session that can act: after the password,
/// and after the second factor where the account has one.
final class DVLoggedIn extends DVAuthEvent {
  const DVLoggedIn({
    required super.at,
    super.tenant,
    required this.userId,
    required this.email,
    required this.source,
  });

  final String userId;
  final String email;

  /// The client address, as `DVClientAddress` resolves it.
  final String source;

  @override
  String toString() => 'DVLoggedIn($userId from $source)';
}

/// A sign-in was tried and refused for its credentials.
final class DVLoginFailed extends DVAuthEvent {
  const DVLoginFailed({
    required super.at,
    super.tenant,
    required this.email,
    required this.source,
  });

  /// The address as it was typed, normalised. Whether an account has it is not
  /// said.
  final String email;
  final String source;

  @override
  String toString() => 'DVLoginFailed($email from $source)';
}

/// A sign-in was refused before its password was tried, because a velocity
/// limit tripped (`DV-EDGE-005`).
final class DVLockedOut extends DVAuthEvent {
  const DVLockedOut({
    required super.at,
    super.tenant,
    required this.scope,
    required this.retryAfter,
    required this.source,
  });

  /// `account` or `source`.
  final String scope;

  /// When the oldest counted failure leaves the window.
  final Duration retryAfter;
  final String source;

  @override
  String toString() => 'DVLockedOut($scope from $source, retry in $retryAfter)';
}

/// A forgotten password was reset with a link from the account's mailbox.
final class DVPasswordWasReset extends DVAuthEvent {
  const DVPasswordWasReset({
    required super.at,
    super.tenant,
    required this.userId,
    required this.email,
  });

  final String userId;
  final String email;

  @override
  String toString() => 'DVPasswordWasReset($userId)';
}

/// An address was confirmed by following its link.
final class DVEmailVerified extends DVAuthEvent {
  const DVEmailVerified({
    required super.at,
    super.tenant,
    required this.userId,
    required this.email,
  });

  final String userId;
  final String email;

  @override
  String toString() => 'DVEmailVerified($userId)';
}

/// Somebody signed out: the session the request carried was revoked. Not
/// announced for a sign-out that carried no live session, which signs out
/// nobody.
final class DVLoggedOut extends DVAuthEvent {
  const DVLoggedOut({
    required super.at,
    super.tenant,
    required this.userId,
    required this.source,
  });

  final String userId;

  /// The client address, as `DVClientAddress` resolves it.
  final String source;

  @override
  String toString() => 'DVLoggedOut($userId from $source)';
}
