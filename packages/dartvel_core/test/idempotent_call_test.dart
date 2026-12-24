// The server half of an offline backend call: an idempotency key answered
// once.
//
// A till sends an order, the server places it, and the answer is lost on the
// way back. The till keeps the call and sends it again with the same key. If
// the server ran it again, the restaurant would have two orders. These tests
// run a handler through the scope the generated route puts around an
// `offline: true` function and count how often it ran.
import 'dart:async';
import 'dart:convert';

import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_core/http.dart' as http;
import 'package:test/test.dart';

http.Request _request(String path, {String? key}) => http.Request(
      method: 'POST',
      url: Uri.parse('http://127.0.0.1:8080$path'),
      headers: http.Headers(<String, String>{
        if (key != null) 'x-dartvel-idempotency-key': key,
      }),
      bodyStream: const Stream<List<int>>.empty(),
    );

Future<String> _text(http.Response response) async =>
    utf8.decode(await response.body!.bytesU8());

void main() {
  late int runs;

  Future<http.Response> placeOrder({int status = 200}) async {
    runs++;
    return http.Response.json(<String, Object?>{'number': runs}, status: status);
  }

  setUp(() {
    runs = 0;
    const DVDatabase().configure(MemoryDVDatabaseAdapter());
    dvIdempotentCallsResetForTesting();
  });

  test('a key answered once is answered with the first answer, not run again',
      () async {
    final http.Response first = await dvIdempotentCall(
        _request('/api/take_order', key: 'k1'), placeOrder);
    final http.Response again = await dvIdempotentCall(
        _request('/api/take_order', key: 'k1'), placeOrder);
    expect(runs, 1);
    expect(again.status, first.status);
    expect(await _text(again), '{"number":1}');
    expect(again.headers.get('content-type'), contains('application/json'));
    expect(again.headers.get('x-dartvel-replayed'), '1');
  });

  test('two sends of one key at once run it once', () async {
    final Completer<void> slow = Completer<void>();
    Future<http.Response> slowOrder() async {
      runs++;
      await slow.future;
      return http.Response.json(<String, Object?>{'number': runs});
    }

    final Future<http.Response> a =
        dvIdempotentCall(_request('/api/take_order', key: 'k1'), slowOrder);
    final Future<http.Response> b =
        dvIdempotentCall(_request('/api/take_order', key: 'k1'), slowOrder);
    slow.complete();
    await Future.wait(<Future<http.Response>>[a, b]);
    expect(runs, 1);
  });

  test('another key, or no key, runs the function', () async {
    await dvIdempotentCall(_request('/api/take_order', key: 'k1'), placeOrder);
    await dvIdempotentCall(_request('/api/take_order', key: 'k2'), placeOrder);
    await dvIdempotentCall(_request('/api/take_order'), placeOrder);
    await dvIdempotentCall(_request('/api/take_order'), placeOrder);
    expect(runs, 4);
  });

  test('a key is the call\'s own: the same key on another function runs', () async {
    await dvIdempotentCall(_request('/api/take_order', key: 'k1'), placeOrder);
    await dvIdempotentCall(_request('/api/add_payment', key: 'k1'), placeOrder);
    expect(runs, 2);
  });

  test('a refusal is not kept: the call is judged again when it comes back',
      () async {
    await dvIdempotentCall(_request('/api/take_order', key: 'k1'),
        () => placeOrder(status: 422));
    await dvIdempotentCall(_request('/api/take_order', key: 'k1'), placeOrder);
    expect(runs, 2);
  });

  test('the answer is kept in the database, so a restart still knows it',
      () async {
    await dvIdempotentCall(_request('/api/take_order', key: 'k1'), placeOrder);
    dvIdempotentCallsResetForTesting(); // the process's memory, not the database
    await dvIdempotentCall(_request('/api/take_order', key: 'k1'), placeOrder);
    expect(runs, 1);
  });
}
