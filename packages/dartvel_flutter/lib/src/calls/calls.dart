/// `DV.Calls`: one-to-one audio calls, and `call.watch(context)`.
///
/// The core half (`DVCall`) knows nothing about Flutter or the device; this
/// installs the running target's backend and gives a page a state it can
/// rebuild on.
library dartvel_flutter.calls;

import 'dart:async';

import 'package:dartvel_core/dartvel.dart';
import 'package:flutter/widgets.dart';

import 'calls_platform.dart';

/// `DV.Calls`.
final class DVCalls {
  const DVCalls();

  /// Whether this device can make and take calls: a browser on a secure page
  /// with microphone access, or an Android build that declares
  /// `dartvel.calls` on a device with a microphone. False elsewhere for now.
  Future<bool> available() async => (await dvPlatformCallsAvailable()).$1;

  /// A new audio call, using [iceServers] to find a route to the other side.
  DVCall audio({List<DVIceServer> iceServers = DVCall.publicStun}) {
    DVCall.backendResolver ??= dvPlatformCallBackend;
    return DVCall(iceServers: iceServers);
  }
}

/// `call.watch(context)`: the call's state, rebuilding the widget whenever it
/// changes.
extension DVCallWatch on DVCall {
  DVCallState watch(BuildContext context) {
    final Element element = context as Element;
    final Map<DVCall, StreamSubscription<DVCallState>> watching =
        _watchers[element] ??= <DVCall, StreamSubscription<DVCallState>>{};
    if (!watching.containsKey(this)) {
      late final StreamSubscription<DVCallState> subscription;
      subscription = changes.listen((_) {
        if (element.mounted) {
          element.markNeedsBuild();
          return;
        }
        watching.remove(this);
        unawaited(subscription.cancel());
      });
      watching[this] = subscription;
    }
    return state;
  }
}

final Expando<Map<DVCall, StreamSubscription<DVCallState>>> _watchers =
    Expando<Map<DVCall, StreamSubscription<DVCallState>>>('DVCall.watch');
