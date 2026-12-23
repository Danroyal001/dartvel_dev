// context.lifecycle.request reaching completed, cancelled or failed.
//
// The generated handler stopped at preparingResponse, because the body may be
// a stream the handler no longer owns and calling a request complete while it
// is still sending would be a state that lies. dvRequestCompletes watches the
// body itself: completed when the server has taken the last byte, cancelled
// when the server stops reading (the client went away), failed when the body
// throws.
//
// The silent failures:
//  * completed reported while a stream is still sending;
//  * a request whose client went away reported completed;
//  * a failed request moved on to completed by the 500 it answered with.
import 'dart:async';
import 'dart:convert';

import 'package:dartvel_core/dartvel.dart';
import 'package:test/test.dart';

DVMutableLifecycleSignal<DVRequestLifecycle> _executing() =>
    DVMutableLifecycleSignal<DVRequestLifecycle>(DVRequestLifecycle.executing);

void main() {
  test('completed only once the server has read the whole body', () async {
    final lifecycle = _executing();
    final StreamController<List<int>> body = StreamController<List<int>>();
    final Response response = await dvRequestCompletes(
      lifecycle,
      () async => Response(200, body: body.stream, isStream: true),
    );
    final List<String> read = <String>[];
    final Future<void> done = response.body!.stream
        .map(utf8.decode)
        .forEach(read.add);
    body.add(utf8.encode('one'));
    await pumpEventQueue();
    expect(read, <String>['one']);
    expect(lifecycle.value, isNot(DVRequestLifecycle.completed));
    body.add(utf8.encode('two'));
    await body.close();
    await done;
    expect(read, <String>['one', 'two']);
    expect(lifecycle.value, DVRequestLifecycle.completed);
  });

  test('the response keeps its status, headers and stream flag', () async {
    final Response response = await dvRequestCompletes(
      _executing(),
      () async => Response(201,
          headers: Headers(<String, String>{'x-probe': 'yes'}),
          body: Stream<List<int>>.value(utf8.encode('made')),
          isStream: true),
    );
    expect(response.status, 201);
    expect(response.headers.get('x-probe'), 'yes');
    expect(response.isStream, isTrue);
    expect(await response.body!.text(), 'made');
  });

  test('cancelled when the server stops reading before the end', () async {
    final lifecycle = _executing();
    bool sourceCancelled = false;
    final StreamController<List<int>> body = StreamController<List<int>>(
      onCancel: () => sourceCancelled = true,
    );
    final Response response = await dvRequestCompletes(
      lifecycle,
      () async => Response(200, body: body.stream, isStream: true),
    );
    final StreamSubscription<List<int>> reading =
        response.body!.stream.listen((_) {});
    body.add(utf8.encode('first'));
    await pumpEventQueue();
    await reading.cancel();
    expect(lifecycle.value, DVRequestLifecycle.cancelled);
    // And the producer is told, so it stops producing.
    expect(sourceCancelled, isTrue);
  });

  test('a response with no body is completed at once', () async {
    final lifecycle = _executing();
    await dvRequestCompletes(lifecycle, () async => Response.redirect('/x'));
    expect(lifecycle.value, DVRequestLifecycle.completed);
  });

  test('a request that failed stays failed through the response it answered '
      'with', () async {
    final lifecycle = _executing();
    final Response response = await dvRequestCompletes(lifecycle, () async {
      lifecycle.set(DVRequestLifecycle.failed);
      return Response.text('Internal Server Error', status: 500);
    });
    await response.body!.text();
    expect(lifecycle.value, DVRequestLifecycle.failed);
  });

  test('a body that throws is failed, not completed', () async {
    final lifecycle = _executing();
    final Response response = await dvRequestCompletes(
      lifecycle,
      () async => Response(200,
          body: Stream<List<int>>.error(StateError('broken')), isStream: true),
    );
    await expectLater(response.body!.stream.toList(), throwsStateError);
    expect(lifecycle.value, DVRequestLifecycle.failed);
  });
}
