import 'dart:async';

import '../lifecycle/lifecycle.dart';
import 'wintercg.dart';

/// Runs a backend function's handler and moves [lifecycle] to its terminal
/// state when the response it answered with has really gone.
///
/// The response's body is watched rather than the handler: a body may be a
/// stream the handler returned and no longer owns, and a request is not
/// complete while it is still sending. So [lifecycle] becomes
///
///  * `completed` once the server has read the body's last byte -- at once
///    for a response with no body;
///  * `cancelled` when the server stops reading before the end, which is
///    what it does when the client goes away, and the producer is cancelled
///    with it;
///  * `failed` when the body throws.
///
/// A request already `failed` -- the function threw, and this is the 500 it
/// answered with -- stays failed. Nothing is written or logged: the only cost
/// is one stream wrapper, and only on a function that asked for a context.
Future<Response> dvRequestCompletes(
  DVMutableLifecycleSignal<DVRequestLifecycle> lifecycle,
  Future<Response> Function() run,
) async {
  final Response response = await run();
  bool settled = lifecycle.value == DVRequestLifecycle.failed;
  void settle(DVRequestLifecycle state) {
    if (settled) return;
    settled = true;
    lifecycle.set(state);
  }

  final Stream<List<int>>? source = response.body?.stream;
  if (source == null) {
    settle(DVRequestLifecycle.completed);
    return response;
  }
  StreamSubscription<List<int>>? reading;
  late final StreamController<List<int>> watched;
  watched = StreamController<List<int>>(
    sync: true,
    onListen: () {
      reading = source.listen(
        watched.add,
        onError: (Object error, StackTrace stack) {
          settle(DVRequestLifecycle.failed);
          watched.addError(error, stack);
        },
        onDone: () {
          settle(DVRequestLifecycle.completed);
          unawaited(watched.close());
        },
      );
    },
    onPause: () => reading?.pause(),
    onResume: () => reading?.resume(),
    // Also called after the done event reaches the listener, by which time
    // the request has settled and this changes nothing.
    onCancel: () {
      settle(DVRequestLifecycle.cancelled);
      return reading?.cancel();
    },
  );
  return Response(
    response.status,
    headers: response.headers,
    body: watched.stream,
    isStream: response.isStream,
  );
}
