/// Zero-downtime handover: the pieces of a release switch that are plain Dart.
///
/// A Dartvel server is deployed behind a socket the supervisor holds (systemd
/// socket activation), not one the process binds. The socket outlives every
/// process that serves from it, so the kernel keeps one accept queue across a
/// release switch: the old and the new process accept from it side by side,
/// the old one stops accepting and drains what it took, and a connection that
/// arrives while nobody is accepting waits in the queue instead of being
/// refused. See NEW_SPEC.md, "Zero-downtime handover".
library;

import 'dart:async';
import 'dart:io';

/// The first descriptor systemd passes (`SD_LISTEN_FDS_START`).
const int dvListenFdsStart = 3;

/// The listening socket the supervisor passed this process, or null.
///
/// Reads `LISTEN_FDS` and `LISTEN_PID` as sd_listen_fds(3) does: the
/// variables count only when `LISTEN_PID` is this process, because a child
/// the server starts inherits the environment but not the descriptors. With
/// several sockets passed, the first one is served.
int? dvInheritedListenFd({Map<String, String>? environment, int? processId}) {
  final Map<String, String> env = environment ?? Platform.environment;
  final int? count = int.tryParse(env['LISTEN_FDS'] ?? '');
  final int? owner = int.tryParse(env['LISTEN_PID'] ?? '');
  if (count == null || count < 1 || owner == null) return null;
  if (owner != (processId ?? pid)) return null;
  return dvListenFdsStart;
}

/// Completes with the signal when the supervisor asks this process to stop:
/// SIGTERM (what systemd, Docker and Kubernetes send), or SIGINT (Ctrl-C).
///
/// Without a handler both end the process on the spot, and every request it
/// was answering is cut off mid-response; with one, the server drains first.
/// Windows has no SIGTERM to watch, so there it is SIGINT alone.
Future<ProcessSignal> dvTerminationRequested() {
  final Completer<ProcessSignal> requested = Completer<ProcessSignal>();
  final List<StreamSubscription<ProcessSignal>> watching = <StreamSubscription<ProcessSignal>>[];
  void stop(ProcessSignal signal) {
    if (requested.isCompleted) return;
    for (final StreamSubscription<ProcessSignal> subscription in watching) {
      subscription.cancel();
    }
    requested.complete(signal);
  }

  watching.add(ProcessSignal.sigint.watch().listen(stop));
  if (!Platform.isWindows) watching.add(ProcessSignal.sigterm.watch().listen(stop));
  return requested.future;
}
