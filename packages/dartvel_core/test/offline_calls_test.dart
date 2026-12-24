// A backend function declared `offline: true` keeps working with no network.
//
// An order on a till is priced, stock-checked and numbered on the server, so
// it is a function call, not a row an offline data model could carry. With no
// way to queue one, every app that took orders offline built its own queue on
// local data models. These tests make the calls the generated client makes and
// check what the caller is told, what the device keeps, and what the server is
// sent and in what order -- through a cut network, a refused call, a reload
// and a lost answer.
import 'dart:async';
import 'dart:convert';

import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_core/framework.dart';
import 'package:test/test.dart';

/// What the server received, and what it answers.
class _Server {
  final List<({String method, Uri uri, Object? data, Map<String, String> headers})> received =
      <({String method, Uri uri, Object? data, Map<String, String> headers})>[];
  bool down = false;

  /// An answer by the `dish` the call names, else 200 with the order number.
  final Map<String, int> statusByDish = <String, int>{};

  Future<DVHttpResponse> send(String method, Uri uri,
      {Object? data, Map<String, String>? headers}) async {
    if (down) throw const _Unreachable();
    received.add((method: method, uri: uri, data: data, headers: headers ?? const <String, String>{}));
    final String dish = '${(data as Map<Object?, Object?>?)?['dish']}';
    final int status = statusByDish[dish] ?? 200;
    final String body = status == 200
        ? jsonEncode(<String, Object?>{'number': received.length, 'dish': dish})
        : jsonEncode(<String, Object?>{'error': '$dish is sold out'});
    return DVHttpResponse(
      statusCode: status,
      body: body,
      headers: const <String, String>{'content-type': 'application/json'},
    );
  }

  List<String> get dishes => <String>[
        for (final r in received) '${(r.data! as Map<Object?, Object?>)['dish']}',
      ];
}

class _Unreachable implements Exception {
  const _Unreachable();
}

final Uri _takeOrder = Uri.parse('https://till.example/api/take_order');

void main() {
  late _Server server;
  late MemoryDVDatabaseAdapter device;
  late StreamController<bool> network;
  late bool reachable;

  void install() {
    DVOfflineCalls.install(
      database: () async => device,
      send: server.send,
      reachability: network.stream,
      canReachTheServer: () => reachable,
      firstRetry: const Duration(hours: 1),
    );
  }

  Future<DVHttpResponse> order(String dish) => DVOfflineCalls.call(
        'takeOrder',
        'POST',
        _takeOrder,
        data: <String, Object?>{'dish': dish},
        send: server.send,
      );

  Future<void> backOnline() async {
    reachable = true;
    server.down = false;
    network.add(true);
    await Future<void>.delayed(Duration.zero);
    await DVOfflineCalls.idle;
  }

  setUp(() async {
    await DVOfflineCalls.resetForTesting();
    server = _Server();
    device = MemoryDVDatabaseAdapter();
    network = StreamController<bool>.broadcast();
    reachable = true;
    install();
  });

  tearDown(() async {
    await DVOfflineCalls.resetForTesting();
    await network.close();
  });

  test('online, the call is sent once and answered, and nothing waits',
      () async {
    final DVHttpResponse answer = await order('jollof');
    expect(answer.statusCode, 200);
    expect(server.dishes, <String>['jollof']);
    expect(DVOfflineCalls.current.waiting, 0);
  });

  test('every send carries an idempotency key', () async {
    await order('jollof');
    final String? key = server.received.single.headers[DVOfflineCalls.keyHeader];
    expect(key, isNotNull);
    expect(key!.length, greaterThanOrEqualTo(32));
  });

  test('offline, the caller is told the call is queued, not handed a value',
      () async {
    reachable = false;
    await expectLater(order('jollof'), throwsA(isA<DVCallQueued>()));
    expect(server.received, isEmpty);
    expect(DVOfflineCalls.current.waiting, 1);
    expect(DVOfflineCalls.current.oldest, isNotNull);
  });

  test('a call the network drops is queued, and replayed with the same key',
      () async {
    server.down = true;
    final DVCallQueued queued = await order('jollof').then<DVCallQueued>(
      (_) => fail('a dropped call is not answered'),
      onError: (Object error) => error as DVCallQueued,
    );
    expect(queued.function, 'takeOrder');
    expect(DVOfflineCalls.current.waiting, 1);

    await backOnline();
    expect(server.dishes, <String>['jollof']);
    expect(server.received.single.headers[DVOfflineCalls.keyHeader],
        queued.idempotencyKey);
    expect(DVOfflineCalls.current.waiting, 0);
  });

  test('queued calls are sent oldest first, and a new call waits behind them',
      () async {
    reachable = false;
    for (final String dish in <String>['rice', 'beans', 'plantain']) {
      await expectLater(order(dish), throwsA(isA<DVCallQueued>()));
    }
    // Back, but the replay has not run yet: a call now must not overtake.
    reachable = true;
    await expectLater(order('chicken'), throwsA(isA<DVCallQueued>()));
    expect(server.received, isEmpty);

    await backOnline();
    expect(server.dishes, <String>['rice', 'beans', 'plantain', 'chicken']);
  });

  test('a refused call is set aside with the reason, and the rest still go',
      () async {
    reachable = false;
    for (final String dish in <String>['rice', 'suya', 'beans']) {
      await expectLater(order(dish), throwsA(isA<DVCallQueued>()));
    }
    server.statusByDish['suya'] = 422;

    await backOnline();
    expect(server.dishes, <String>['rice', 'suya', 'beans']);
    final DVQueuedCalls state = DVOfflineCalls.current;
    expect(state.waiting, 0);
    expect(state.refused, hasLength(1));
    expect(state.refused.single.function, 'takeOrder');
    expect(state.refused.single.statusCode, 422);
    expect(state.refused.single.reason, 'suya is sold out');
  });

  test('a server that is down stops the replay where it is, in order',
      () async {
    reachable = false;
    for (final String dish in <String>['rice', 'beans']) {
      await expectLater(order(dish), throwsA(isA<DVCallQueued>()));
    }
    server.statusByDish['rice'] = 503;
    await backOnline();
    expect(server.dishes, <String>['rice']);
    expect(DVOfflineCalls.current.waiting, 2);
    expect(DVOfflineCalls.current.refused, isEmpty);
  });

  test('a refused call can be sent again, or dropped', () async {
    reachable = false;
    await expectLater(order('suya'), throwsA(isA<DVCallQueued>()));
    await expectLater(order('moimoi'), throwsA(isA<DVCallQueued>()));
    server.statusByDish['suya'] = 409;
    server.statusByDish['moimoi'] = 409;
    await backOnline();
    expect(DVOfflineCalls.current.refused, hasLength(2));

    server.statusByDish.clear();
    await DVOfflineCalls.retry(DVOfflineCalls.current.refused.first);
    await DVOfflineCalls.idle;
    expect(server.dishes.last, 'suya');
    expect(DVOfflineCalls.current.refused.single.reason, 'moimoi is sold out');

    await DVOfflineCalls.drop(DVOfflineCalls.current.refused.single);
    expect(DVOfflineCalls.current.refused, isEmpty);
    expect(DVOfflineCalls.current.waiting, 0);
  });

  test('the queue outlives the application, and goes when it starts again',
      () async {
    reachable = false;
    await expectLater(order('rice'), throwsA(isA<DVCallQueued>()));
    await expectLater(order('beans'), throwsA(isA<DVCallQueued>()));

    // A reload: everything in memory goes; the device database stays.
    await DVOfflineCalls.resetForTesting();
    expect(DVOfflineCalls.current.waiting, 0);
    install();
    await DVOfflineCalls.idle;
    // Still offline: nothing sent, and the count is read back from the device.
    expect(server.received, isEmpty);
    expect(DVOfflineCalls.current.waiting, 2);

    await backOnline();
    expect(server.dishes, <String>['rice', 'beans']);
  });

  test('changes are announced, so a banner can rebuild', () async {
    final List<int> seen = <int>[];
    final StreamSubscription<DVQueuedCalls> subscription =
        DVOfflineCalls.changes.listen((DVQueuedCalls state) => seen.add(state.waiting));
    reachable = false;
    await expectLater(order('rice'), throwsA(isA<DVCallQueued>()));
    await backOnline();
    await Future<void>.delayed(Duration.zero);
    await subscription.cancel();
    expect(seen, containsAllInOrder(<int>[1, 0]));
  });

  test('a call that answers too slowly is queued rather than left hanging',
      () async {
    DVOfflineCalls.install(
      database: () async => device,
      send: server.send,
      reachability: network.stream,
      canReachTheServer: () => reachable,
      timeout: const Duration(milliseconds: 50),
      firstRetry: const Duration(hours: 1),
    );
    final Completer<DVHttpResponse> never = Completer<DVHttpResponse>();
    await expectLater(
      DVOfflineCalls.call('takeOrder', 'POST', _takeOrder,
          data: <String, Object?>{'dish': 'rice'},
          send: (String method, Uri uri, {Object? data, Map<String, String>? headers}) =>
              never.future),
      throwsA(isA<DVCallQueued>()),
    );
    expect(DVOfflineCalls.current.waiting, 1);
  });
}
