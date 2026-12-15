/// Application events: a class per event, typed listeners, and delivery that
/// respects transactions and queues.
///
/// There is no event annotation and no standalone `DV.Signals`. An event is an
/// ordinary Dart class, a listener is a function of that class, and a queued
/// listener is a job -- the durable layer is `DV.Jobs`, not a second queue.
library dartvel_core.events;

import 'dart:async';

import '../../dartvel.dart';

/// What a listener returns to stop later listeners hearing the same event:
/// `DV.Events.stop`.
final class DVStopPropagation {
  const DVStopPropagation._();

  @override
  String toString() => 'DV.Events.stop';
}

/// A listener of [E]: any function of the event.
///
/// It may be `async`. Return [DVEvents.stop] to keep every listener after it
/// from hearing the event; any other return value is ignored.
typedef DVEventListener<E> = FutureOr<void> Function(E event);

/// Marks an event that is only meant to be heard once the unit of work that
/// raised it has committed.
///
/// Dispatched inside `DV.transaction`, or with the request's `DVContext`, such
/// an event is held until commit and dropped on rollback, so a listener that
/// sends an email never announces an order that was rolled back. Dispatched
/// with no transaction open it is delivered at once.
abstract interface class DVAfterCommitEvent {}

/// A group of listeners registered together, so a feature can ship its
/// listeners as one thing.
///
/// ```dart
/// class const OrderListeners implements DVEventSubscriber {
///   @override
///   void subscribe(DVEvents events) {
///     events.listen<OrderPlaced>(_reserveStock);
///     events.listen<OrderPlaced>(_sendReceipt, queue: 'mail', name: 'order-receipt');
///   }
/// }
/// ```
abstract interface class DVEventSubscriber {
  /// Registers this subscriber's listeners on [events].
  void subscribe(DVEvents events);
}

/// One registered listener. Cancel it to stop hearing events.
class DVEventSubscription {
  DVEventSubscription._(this._entry);

  final _Entry _entry;

  /// False once [cancel] has been called.
  bool get isActive => DVEvents._entries.contains(_entry);

  /// Stops this listener. Safe to call twice.
  void cancel() {
    DVEvents._entries.remove(_entry);
    if (_entry.name != null) DVEvents._queued.remove(_entry.name);
  }
}

class _Entry {
  _Entry({
    required this.matches,
    required this.probe,
    required this.invoke,
    required this.priority,
    required this.order,
    this.queue,
    this.name,
    this.maxAttempts,
    this.encodeEvent,
    this.decodeEvent,
  });

  final bool Function(Object event) matches;
  final _Probe probe;
  final FutureOr<void> Function(Object event) invoke;
  final int priority;
  final int order;
  final String? queue;
  final String? name;
  final int? maxAttempts;
  final Map<String, Object?> Function(Object event)? encodeEvent;
  final Object? Function(Map<String, Object?> json)? decodeEvent;
}

/// Answers, for a type [T], whether a listener registered for [E] hears it.
class _Probe<E> {
  const _Probe();

  bool hears<T>() => <T>[] is List<E>;
}

/// The payload a queued listener rides on: which listener, and the event.
class _QueuedListenerCall {
  const _QueuedListenerCall(this.listener, this.event);

  final String listener;
  final Object event;
}

/// The events a test recorded instead of delivering. See
/// `DV.Test.fakeEvents()`.
class DVEventFake {
  DVEventFake._({required this.callListeners});

  /// Whether recorded events are still delivered to their listeners.
  final bool callListeners;

  final List<Object> _dispatched = <Object>[];

  /// Every event that would have been delivered, in order. An event held for
  /// a commit that never happened is not in it.
  List<Object> get dispatched => List<Object>.unmodifiable(_dispatched);

  /// The recorded events that are an [E].
  List<E> dispatchedOf<E extends Object>() =>
      _dispatched.whereType<E>().toList(growable: false);

  /// Throws unless an [E] (matching [where]) was dispatched, [times] times
  /// when given.
  void assertDispatched<E extends Object>({
    bool Function(E event)? where,
    int? times,
  }) {
    final int count =
        _dispatched.whereType<E>().where((E e) => where?.call(e) ?? true).length;
    if (times != null ? count != times : count == 0) {
      throw StateError(
        times == null
            ? 'Expected $E to be dispatched, but it was not. Dispatched: '
                '${_describe()}.'
            : 'Expected $E to be dispatched $times time(s), but it was '
                'dispatched $count time(s).',
      );
    }
  }

  /// Throws if an [E] (matching [where]) was dispatched.
  void assertNotDispatched<E extends Object>({bool Function(E event)? where}) {
    if (_dispatched.whereType<E>().any((E e) => where?.call(e) ?? true)) {
      throw StateError('Expected $E not to be dispatched, but it was.');
    }
  }

  /// Throws if anything was dispatched.
  void assertNothingDispatched() {
    if (_dispatched.isNotEmpty) {
      throw StateError('Expected no events, but dispatched: ${_describe()}.');
    }
  }

  String _describe() => _dispatched.isEmpty
      ? 'nothing'
      : _dispatched.map((Object e) => e.runtimeType).join(', ');

  /// Puts real delivery back. Called by `DV.Test.resetEvents()` too.
  void restore() {
    if (identical(DVEvents._fake, this)) DVEvents._fake = null;
  }
}

/// `DV.Events`: application events and their listeners.
///
/// ```dart
/// class const OrderPlaced(final String orderId);
///
/// DV.Events.listen<OrderPlaced>((OrderPlaced event) async {
///   await DV.Notifications.mail.send(...);
/// });
///
/// await DV.Events.dispatch(OrderPlaced(order.id));
/// ```
///
/// A listener hears every event that [is] its type, so one registered for a
/// base class or interface hears its subtypes and `listen<Object>` hears
/// everything. Listeners run in descending [priority], then in the order they
/// were registered, and a failing listener fails the dispatch.
///
/// Three things change when it is delivered:
///
/// * **Queued listeners** (`queue:`) are jobs: dispatch enqueues one job per
///   listener on `DV.Jobs`, and `DV.Jobs.work` runs it, with the retries and
///   dead letters every job has. The event must be a registered job payload
///   (a `@DVJob` class) for a durable queue to store it.
/// * **After commit.** Inside `DV.transaction`, or with a `DVContext`, an event
///   dispatched with `afterCommit: true` (or implementing
///   [DVAfterCommitEvent]) is held until the unit of work commits and dropped
///   if it rolls back.
/// * **Stopping.** A listener that returns [stop] ends delivery to the
///   listeners after it.
class DVEvents {
  const DVEvents();

  static final List<_Entry> _entries = <_Entry>[];
  static final Map<String, _Entry> _queued = <String, _Entry>{};
  static int _registrations = 0;
  static DVEventFake? _fake;

  /// Returned by a listener to stop later listeners hearing the event.
  static const DVStopPropagation stop = DVStopPropagation._();

  /// Calls [listener] for every dispatched event that is an [E].
  ///
  /// Higher [priority] runs first; equal priorities run in registration
  /// order.
  ///
  /// With [queue] the listener is a job: dispatch enqueues it on that queue
  /// instead of calling it, and a worker runs it later with [maxAttempts]
  /// tries. A queued listener needs a [name] that stays the same across
  /// releases, because a durable queue stores it by name, and it cannot stop
  /// propagation. Register queued listeners in every process that works the
  /// queue as well as in the one that dispatches.
  DVEventSubscription listen<E extends Object>(
    DVEventListener<E> listener, {
    int priority = 0,
    String? queue,
    String? name,
    int maxAttempts = 3,
  }) {
    if (queue != null && (name == null || name.trim().isEmpty)) {
      throw ArgumentError.value(
        name,
        'name',
        'a queued listener needs a stable name, because a durable queue '
            'stores which listener to run by that name',
      );
    }
    if (queue == null && name != null && name.trim().isEmpty) {
      throw ArgumentError.value(name, 'name', 'cannot be empty');
    }
    final _Entry entry = _Entry(
      matches: (Object event) => event is E,
      probe: _Probe<E>(),
      invoke: (Object event) => listener(event as E),
      priority: priority,
      order: _registrations++,
      queue: queue,
      name: name,
      maxAttempts: maxAttempts,
      encodeEvent: queue == null
          ? null
          : (Object event) {
              final String? eventCodec = const DVJobPayloadCodecs().nameFor<E>();
              if (eventCodec == null) {
                throw StateError(
                  'The queued listener "$name" listens for $E, which is not a '
                  'registered job payload, so a durable queue cannot store '
                  'it. Declare $E as a @DVJob class, or use the in-memory '
                  'queue.',
                );
              }
              return <String, Object?>{
                'codec': eventCodec,
                'data': const DVJobPayloadCodecs().encodeFor<E>(event as E),
              };
            },
      decodeEvent: queue == null
          ? null
          : (Map<String, Object?> json) => const DVJobPayloadCodecs()
              .decodeValueNamed<E>(
                  json['codec']! as String,
                  Map<String, Object?>.from(json['data']! as Map)),
    );
    if (queue != null) {
      if (_queued.containsKey(name)) {
        throw ArgumentError.value(
          name,
          'name',
          'another queued listener already uses this name',
        );
      }
      _queued[name!] = entry;
      _wireQueue();
    }
    _entries.add(entry);
    return DVEventSubscription._(entry);
  }

  /// Registers every listener [subscriber] declares.
  void subscribe(DVEventSubscriber subscriber) => subscriber.subscribe(this);

  /// Whether anything would hear an [E]: a listener registered for [E] or
  /// for a type [E] is a subtype of.
  bool hasListeners<E extends Object>() =>
      _entries.any((_Entry e) => e.probe.hears<E>());

  /// Removes every listener.
  void clear() {
    _entries.clear();
    _queued.clear();
  }

  /// Delivers [event] to its listeners.
  ///
  /// With [afterCommit] true, or for an event that implements
  /// [DVAfterCommitEvent], delivery waits for the open transaction -- the
  /// zone's `DV.transaction`, or [context] when a backend function gave one --
  /// to commit and does not happen if it rolls back. With no transaction open
  /// it is delivered now.
  ///
  /// Completes when the sync listeners have run and the queued ones are
  /// enqueued; with a held event, completes as soon as it is held.
  Future<void> dispatch<E extends Object>(
    E event, {
    DVContext? context,
    bool afterCommit = false,
  }) async {
    final bool held = afterCommit || event is DVAfterCommitEvent;
    if (held) {
      final DVContext? open = context ?? DVTransactionRunner.activeContext;
      if (open != null) {
        open.afterCommit(() => _deliver(event));
        return;
      }
    }
    await _deliver(event);
  }

  static Future<void> _deliver(Object event) async {
    final DVEventFake? fake = _fake;
    if (fake != null) {
      fake._dispatched.add(event);
      if (!fake.callListeners) return;
    }
    final List<_Entry> hearing = <_Entry>[
      for (final _Entry e in _entries)
        if (e.matches(event)) e,
    ]..sort((_Entry a, _Entry b) {
        final int byPriority = b.priority.compareTo(a.priority);
        return byPriority != 0 ? byPriority : a.order.compareTo(b.order);
      });
    for (final _Entry entry in hearing) {
      if (entry.queue != null) {
        _wireQueue();
        await const DVQueues().dispatch<_QueuedListenerCall>(
          _QueuedListenerCall(entry.name!, event),
          queue: entry.queue!,
          maxAttempts: entry.maxAttempts ?? 3,
        );
        continue;
      }
      final Object? result = await (entry.invoke(event) as FutureOr<Object?>);
      if (identical(result, stop)) break;
    }
  }

  /// Registers the one job type queued listeners ride on, with its handler
  /// and its durable codec. Idempotent, and called again on every dispatch
  /// because a test reset clears the handlers.
  static void _wireQueue() {
    const DVJobPayloadCodecs().register<_QueuedListenerCall>(
      DVJobPayloadCodec<_QueuedListenerCall>(
        name: 'dartvel.event-listener',
        encode: (_QueuedListenerCall call) {
          final _Entry? entry = _queued[call.listener];
          if (entry == null) {
            throw StateError(
              'No queued listener named "${call.listener}" is registered.',
            );
          }
          return <String, Object?>{
            'listener': call.listener,
            'event': entry.encodeEvent!(call.event),
          };
        },
        decode: (Map<String, Object?> json) {
          final String listener = json['listener']! as String;
          final _Entry? entry = _queued[listener];
          if (entry == null) {
            throw StateError(
              'No queued listener named "$listener" is registered in this '
              'process. Register it before working the queue.',
            );
          }
          final Object? event = entry.decodeEvent!(
              Map<String, Object?>.from(json['event']! as Map));
          if (event == null) {
            throw StateError(
              'The event stored for "$listener" can no longer be decoded.',
            );
          }
          return _QueuedListenerCall(listener, event);
        },
      ),
    );
    const DVQueues().register<_QueuedListenerCall>(
      (_QueuedListenerCall call) async {
        final _Entry? entry = _queued[call.listener];
        if (entry == null) {
          throw StateError(
            'No queued listener named "${call.listener}" is registered in '
            'this process.',
          );
        }
        await entry.invoke(call.event);
      },
    );
  }

  /// Installs a recorder in place of delivery. Used by `DV.Test.fakeEvents`.
  static DVEventFake installFake({bool callListeners = false}) {
    final DVEventFake fake = DVEventFake._(callListeners: callListeners);
    _fake = fake;
    return fake;
  }

  /// Removes an installed fake, putting real delivery back.
  static void removeFake() => _fake = null;
}
