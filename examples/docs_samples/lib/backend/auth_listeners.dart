import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_core/dv.dart';

// docs:start auth-events
void listenToSignIns() {
  // A failed sign-in carries the address that was typed and where it came
  // from -- never a password, and never whether an account has the address.
  DV.Events.listen<DVLoginFailed>((DVLoginFailed event) =>
      DV.log('failed sign-in for ${event.email} from ${event.source}'));
  DV.Events.listen<DVLockedOut>((DVLockedOut event) =>
      DV.log('locked out ${event.scope}, back in ${event.retryAfter.inMinutes} minutes'));
  // Every authentication event, for a counter.
  DV.Events.listen<DVAuthEvent>((DVAuthEvent event) => DV.log('${event.runtimeType}'));
}
// docs:end

// docs:start rate-limiter
Future<void> sendInvite(String userId, String email) async {
  final DVRateAttempt<void> sent = await DV.RateLimiter.attempt<void>(
    'invite:$userId',
    DVRateLimit.perHour(10),
    () => deliver(email),
  );
  if (!sent.allowed) {
    throw DVRefusal('Try again in ${sent.retryAfter!.inMinutes + 1} minutes.', status: 429);
  }
}
// docs:end

// docs:start rate-limiter-named
void defineLimits() {
  DV.RateLimiter.define('api', DVRateLimit.parse('60/minute'));
}

Future<bool> mayCall(String key) async =>
    !await DV.RateLimiter.tooManyAttempts('api:$key', DV.RateLimiter.named('api'));
// docs:end

Future<void> deliver(String email) async {}
