// Application events: typed events, typed listeners, and delivery that
// respects transactions, queues and the test harness.
import 'dart:async';

import 'package:dartvel_core/dartvel.dart';
import 'package:test/test.dart';

class OrderPlaced {
  const OrderPlaced(this.orderId);
  final String orderId;
}

class OrderPlacedAfterCommit extends OrderPlaced implements DVAfterCommitEvent {
  const OrderPlacedAfterCommit(super.orderId);
}

class Welcome {
  const Welcome(this.userId);
  final String userId;
}

class Receipt implements DVEventSubscriber {
  Receipt(this.log);
  final List<String> log;

  @override
  void subscribe(DVEvents events) {
    events.listen<OrderPlaced>((OrderPlaced e) => log.add('receipt ${e.orderId}'));
    events.listen<OrderPlaced>((OrderPlaced e) => log.add('stock ${e.orderId}'),
        priority: 5);
  }
}

void main() {
  const DVEvents events = DVEvents();
  late List<String> log;

  setUp(() {
    events.clear();
    const DVTestHarness().resetEvents();
    const DVTestHarness().fakeQueue();
    log = <String>[];
  });
  tearDown(() {
    events.clear();
    const DVTestHarness().resetEvents();
  });

  group('listening', () {
    test('a listener is called with the typed event', () async {
      events.listen<OrderPlaced>((OrderPlaced e) => log.add(e.orderId));
      await events.dispatch(const OrderPlaced('o1'));
      expect(log, <String>['o1']);
    });

    test('a listener for another type is not called', () async {
      events.listen<Welcome>((Welcome e) => log.add('welcome'));
      await events.dispatch(const OrderPlaced('o1'));
      expect(log, isEmpty);
    });

    test('a listener for a base type hears its subtypes; Object hears all', () async {
      events.listen<OrderPlaced>((OrderPlaced e) => log.add('base'));
      events.listen<Object>((Object e) => log.add('any ${e.runtimeType}'));
      await events.dispatch(const OrderPlacedAfterCommit('o1'));
      await events.dispatch(const Welcome('u'));
      expect(log, <String>['base', 'any OrderPlacedAfterCommit', 'any Welcome']);
    });

    test('higher priority runs first, then registration order', () async {
      events.listen<OrderPlaced>((_) => log.add('a'));
      events.listen<OrderPlaced>((_) => log.add('b'), priority: 10);
      events.listen<OrderPlaced>((_) => log.add('c'));
      await events.dispatch(const OrderPlaced('o'));
      expect(log, <String>['b', 'a', 'c']);
    });

    test('async listeners are awaited in order', () async {
      events.listen<OrderPlaced>((_) async {
        await Future<void>.delayed(const Duration(milliseconds: 10));
        log.add('slow');
      });
      events.listen<OrderPlaced>((_) => log.add('fast'));
      await events.dispatch(const OrderPlaced('o'));
      expect(log, <String>['slow', 'fast']);
    });

    test('returning DV stop keeps later listeners from hearing the event', () async {
      events.listen<OrderPlaced>((_) {
        log.add('first');
        return DVEvents.stop;
      }, priority: 1);
      events.listen<OrderPlaced>((_) => log.add('second'));
      await events.dispatch(const OrderPlaced('o'));
      expect(log, <String>['first']);
    });

    test('a subscription can be cancelled', () async {
      final DVEventSubscription sub =
          events.listen<OrderPlaced>((_) => log.add('heard'));
      expect(sub.isActive, isTrue);
      sub.cancel();
      sub.cancel();
      expect(sub.isActive, isFalse);
      await events.dispatch(const OrderPlaced('o'));
      expect(log, isEmpty);
    });

    test('hasListeners follows subtypes', () {
      expect(events.hasListeners<OrderPlacedAfterCommit>(), isFalse);
      events.listen<OrderPlaced>((_) {});
      expect(events.hasListeners<OrderPlaced>(), isTrue);
      expect(events.hasListeners<OrderPlacedAfterCommit>(), isTrue);
      expect(events.hasListeners<Welcome>(), isFalse);
    });

    test('a subscriber registers a group of listeners', () async {
      events.subscribe(Receipt(log));
      await events.dispatch(const OrderPlaced('o1'));
      expect(log, <String>['stock o1', 'receipt o1']);
    });

    test('a failing listener fails the dispatch', () async {
      events.listen<OrderPlaced>((_) => throw StateError('boom'));
      await expectLater(
          events.dispatch(const OrderPlaced('o')), throwsA(isA<StateError>()));
    });
  });

  group('after commit', () {
    test('inside DV.transaction a held event is delivered after commit', () async {
      events.listen<OrderPlaced>((_) => log.add('heard'));
      await DVTransactionRunner().call<void>((DVContext context) async {
        await events.dispatch(const OrderPlaced('o'), afterCommit: true);
        log.add('body');
      });
      expect(log, <String>['body', 'heard']);
    });

    test('a rolled back transaction drops the held event', () async {
      events.listen<OrderPlaced>((_) => log.add('heard'));
      await expectLater(
        DVTransactionRunner().call<void>((DVContext context) async {
          await events.dispatch(const OrderPlaced('o'), afterCommit: true);
          throw StateError('rollback');
        }),
        throwsA(isA<StateError>()),
      );
      expect(log, isEmpty);
    });

    test('an event implementing DVAfterCommitEvent is held by itself', () async {
      events.listen<OrderPlaced>((_) => log.add('heard'));
      await DVTransactionRunner().call<void>((DVContext context) async {
        await events.dispatch(const OrderPlacedAfterCommit('o'));
        log.add('body');
      });
      expect(log, <String>['body', 'heard']);
    });

    test('an ordinary event inside a transaction is delivered at once', () async {
      events.listen<OrderPlaced>((_) => log.add('heard'));
      await DVTransactionRunner().call<void>((DVContext context) async {
        await events.dispatch(const OrderPlaced('o'));
        log.add('body');
      });
      expect(log, <String>['heard', 'body']);
    });

    test('with no transaction open a held event is delivered at once', () async {
      events.listen<OrderPlaced>((_) => log.add('heard'));
      await events.dispatch(const OrderPlacedAfterCommit('o'));
      expect(log, <String>['heard']);
    });

    test('a backend function context holds it until dvCommitContext', () async {
      events.listen<OrderPlaced>((_) => log.add('heard'));
      final DVContext context = DVContext();
      await events.dispatch(const OrderPlaced('o'),
          context: context, afterCommit: true);
      expect(log, isEmpty);
      await dvCommitContext(context);
      expect(log, <String>['heard']);
    });

    test('a nested transaction defers to the outermost commit', () async {
      events.listen<OrderPlaced>((_) => log.add('heard'));
      final DVTransactionRunner runner = DVTransactionRunner();
      await runner.call<void>((DVContext outer) async {
        await runner.call<void>((DVContext inner) async {
          await events.dispatch(const OrderPlaced('o'), afterCommit: true);
        });
        log.add('outer body');
      });
      expect(log, <String>['outer body', 'heard']);
    });
  });

  group('queued listeners', () {
    test('dispatch enqueues a job instead of calling the listener', () async {
      final DVInMemoryQueueAdapter adapter = const DVTestHarness().fakeQueue();
      events.listen<Welcome>((Welcome e) => log.add('sent ${e.userId}'),
          queue: 'mail', name: 'send-welcome');
      await events.dispatch(const Welcome('u1'));
      expect(log, isEmpty);
      expect(await adapter.pending('mail'), hasLength(1));
    });

    test('working the queue runs the listener with the event', () async {
      const DVTestHarness().fakeQueue();
      events.listen<Welcome>((Welcome e) => log.add('sent ${e.userId}'),
          queue: 'mail', name: 'send-welcome');
      await events.dispatch(const Welcome('u1'));
      expect(await const DVQueues().work(queue: 'mail'), 1);
      expect(log, <String>['sent u1']);
    });

    test('a queued listener needs a stable name', () {
      expect(() => events.listen<Welcome>((_) {}, queue: 'mail'),
          throwsArgumentError);
    });

    test('two queued listeners cannot share a name', () {
      events.listen<Welcome>((_) {}, queue: 'mail', name: 'x');
      expect(() => events.listen<Welcome>((_) {}, queue: 'mail', name: 'x'),
          throwsArgumentError);
    });

    test('a queued listener runs on a durable queue through its codec', () async {
      final DVDatabaseQueueAdapter durable =
          DVDatabaseQueueAdapter(SqliteDVDatabaseAdapter.memory());
      const DVQueues().useAdapter(durable);
      const DVJobPayloadCodecs().register<Welcome>(DVJobPayloadCodec<Welcome>(
        name: 'welcome',
        encode: (Welcome w) => <String, Object?>{'userId': w.userId},
        decode: (Map<String, Object?> j) => Welcome(j['userId']! as String),
      ));
      addTearDown(const DVJobPayloadCodecs().clear);
      events.listen<Welcome>((Welcome e) => log.add('sent ${e.userId}'),
          queue: 'mail', name: 'send-welcome');
      await events.dispatch(const Welcome('u9'));
      expect(await const DVQueues().work(queue: 'mail'), 1);
      expect(log, <String>['sent u9']);
    });

    test('a durable queue refuses an event that is not a registered payload', () async {
      const DVQueues().useAdapter(
          DVDatabaseQueueAdapter(SqliteDVDatabaseAdapter.memory()));
      events.listen<Welcome>((_) {}, queue: 'mail', name: 'send-welcome');
      await expectLater(
        events.dispatch(const Welcome('u')),
        throwsA(isA<StateError>().having(
            (StateError e) => e.message, 'message', contains('registered job payload'))),
      );
    });
  });

  group('testing', () {
    test('fakeEvents records and does not call listeners', () async {
      final DVEventFake fake = const DVTestHarness().fakeEvents();
      events.listen<OrderPlaced>((_) => log.add('heard'));
      await events.dispatch(const OrderPlaced('o1'));
      expect(log, isEmpty);
      fake.assertDispatched<OrderPlaced>(times: 1);
      fake.assertDispatched<OrderPlaced>(where: (OrderPlaced e) => e.orderId == 'o1');
      fake.assertNotDispatched<Welcome>();
      expect(() => fake.assertNotDispatched<OrderPlaced>(), throwsStateError);
      expect(() => fake.assertDispatched<Welcome>(), throwsStateError);
      expect(() => fake.assertNothingDispatched(), throwsStateError);
      expect(fake.dispatchedOf<OrderPlaced>().single.orderId, 'o1');
    });

    test('fakeEvents(callListeners: true) records and delivers', () async {
      final DVEventFake fake =
          const DVTestHarness().fakeEvents(callListeners: true);
      events.listen<OrderPlaced>((_) => log.add('heard'));
      await events.dispatch(const OrderPlaced('o1'));
      expect(log, <String>['heard']);
      fake.assertDispatched<OrderPlaced>();
    });

    test('a held event of a rolled back transaction is not recorded', () async {
      final DVEventFake fake = const DVTestHarness().fakeEvents();
      await expectLater(
        DVTransactionRunner().call<void>((DVContext context) async {
          await events.dispatch(const OrderPlaced('o'), afterCommit: true);
          throw StateError('rollback');
        }),
        throwsA(isA<StateError>()),
      );
      fake.assertNothingDispatched();
    });

    test('resetEvents puts real delivery back', () async {
      const DVTestHarness().fakeEvents();
      const DVTestHarness().resetEvents();
      events.listen<OrderPlaced>((_) => log.add('heard'));
      await events.dispatch(const OrderPlaced('o1'));
      expect(log, <String>['heard']);
    });
  });
}
