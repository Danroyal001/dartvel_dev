/// What the device can reach, as a signal.
///
/// Application code does not branch on connectivity -- a write is made the
/// same way in a tunnel as on Wi-Fi -- but it does *show* it: the offline
/// banner, the queued-writes count, the "last synced" line. That reading is
/// a signal like any other, so a banner is a widget that rebuilds and not a
/// listener somebody has to remember to dispose.
///
/// The specification has named `DV.Platform.network.status` and `.since`
/// since Offline-First Models was written and nothing existed, so there was
/// nothing for a banner to read and nothing for the offline store to learn
/// that it could replay.
library dartvel_flutter.platform.network;

import 'dart:async';

import 'package:dartvel_core/dartvel.dart' show DVQueuedCalls, DVRefusedCall;
import 'package:dartvel_core/framework.dart' show DVOfflineCalls;
import 'package:flutter/widgets.dart';

import 'network_source.dart';

/// What the device can reach.
///
/// [metered] is separate from [offline] because they call for different
/// behaviour: a sync may proceed on a metered connection and a video
/// prefetch should not. [unknown] is separate from [online] because assuming
/// online is how the first write on a train is attempted, fails, and is
/// reported as an error rather than queued.
enum DVNetworkStatus { unknown, online, metered, offline }

/// `DV.Platform.network`.
class DVNetwork {
  const DVNetwork();

  /// What the platform last reported, or [DVNetworkStatus.unknown] on a
  /// target whose binding is not registered.
  DVNetworkStatus get status => DVNetworkSource.status;

  /// When [status] last changed, or null if nothing has reported yet.
  ///
  /// What changed it, not what reported it: a platform that re-reports the
  /// same status every few seconds would otherwise make "offline since" read
  /// as a few seconds ago, for ever.
  DateTime? get since => DVNetworkSource.since;

  /// Each change. An unchanged report is not one.
  Stream<DVNetworkStatus> get changes => DVNetworkSource.changes;

  /// Whether a request is worth making.
  ///
  /// True for [DVNetworkStatus.metered], which is a connection. True for
  /// [DVNetworkStatus.unknown] as well: refusing to try because nothing has
  /// reported would strand every target that has no binding, and a write's
  /// own failure is what says the network is gone.
  bool get canReachTheServer => status != DVNetworkStatus.offline;

  /// Calls to `offline: true` backend functions kept on this device while
  /// the server could not be reached: how many wait, since when, and which
  /// the server refused. `queue.watch(context)` rebuilds a banner as they
  /// change -- "Offline, 3 waiting".
  DVNetworkQueue get queue => const DVNetworkQueue();

  /// The status, rebuilding the widget [context] belongs to when it changes.
  ///
  /// One subscription per element, however often it rebuilds. Nothing tells
  /// a signal an element went away, so the first change after it did is when
  /// the subscription goes.
  DVNetworkStatus watch(BuildContext context) {
    final Element element = context as Element;
    if (_watchers[element] == null) {
      late final StreamSubscription<DVNetworkStatus> subscription;
      subscription = changes.listen((DVNetworkStatus _) {
        if (element.mounted) {
          element.markNeedsBuild();
          return;
        }
        _watchers[element] = null;
        unawaited(subscription.cancel());
      });
      _watchers[element] = subscription;
    }
    return status;
  }

  static final Expando<StreamSubscription<DVNetworkStatus>> _watchers =
      Expando<StreamSubscription<DVNetworkStatus>>('DV.Platform.network');
}

/// `DV.Platform.network.queue`: the backend function calls this device is
/// keeping until the server can take them.
///
/// A call to a function declared `@DVBackendFunction(offline: true)` that
/// could not reach the server throws `DVCallQueued` and waits here. The
/// framework sends the queue, oldest first, as soon as the server can be
/// reached; the app shows it and decides about the refused ones.
///
/// ```dart
/// final queue = DV.Platform.network.queue.watch(context);
/// if (queue.waiting > 0) DVText('Offline, ${queue.waiting} waiting');
/// for (final refused in queue.refused) DVText(refused.reason);
/// ```
class DVNetworkQueue {
  const DVNetworkQueue();

  /// Calls waiting to be sent.
  int get waiting => DVOfflineCalls.current.waiting;

  /// When the oldest waiting call was made, or null.
  DateTime? get oldest => DVOfflineCalls.current.oldest;

  /// Calls the server refused when they were sent, oldest first, each with
  /// the server's reason.
  List<DVRefusedCall> get refused => DVOfflineCalls.current.refused;

  /// The queue as it stands.
  DVQueuedCalls get current => DVOfflineCalls.current;

  /// Each change.
  Stream<DVQueuedCalls> get changes => DVOfflineCalls.changes;

  /// Sends a refused call again, at the back of the queue.
  Future<void> retry(DVRefusedCall call) => DVOfflineCalls.retry(call);

  /// Forgets a refused call.
  Future<void> drop(DVRefusedCall call) => DVOfflineCalls.drop(call);

  /// The queue, rebuilding the widget [context] belongs to when it changes.
  DVQueuedCalls watch(BuildContext context) {
    final Element element = context as Element;
    if (_watchers[element] == null) {
      late final StreamSubscription<DVQueuedCalls> subscription;
      subscription = changes.listen((DVQueuedCalls _) {
        if (element.mounted) {
          element.markNeedsBuild();
          return;
        }
        _watchers[element] = null;
        unawaited(subscription.cancel());
      });
      _watchers[element] = subscription;
    }
    return current;
  }

  static final Expando<StreamSubscription<DVQueuedCalls>> _watchers =
      Expando<StreamSubscription<DVQueuedCalls>>('DV.Platform.network.queue');
}
