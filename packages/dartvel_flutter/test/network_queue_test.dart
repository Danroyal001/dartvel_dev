// "Offline - 3 waiting" is a widget that rebuilds.
//
// The network's doc comment promised the queued-writes count and nothing
// gave one, so an app that kept calls offline counted them itself. The count,
// the oldest call and the calls the server refused are on
// DV.Platform.network.queue, read like the status: watch(context) rebuilds
// the widget when they change.
import 'package:dartvel_core/dartvel.dart'
    show DVCallQueued, DVHttpResponse, MemoryDVDatabaseAdapter;
import 'package:dartvel_core/framework.dart' show DVOfflineCalls;
import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  late MemoryDVDatabaseAdapter device;
  late bool reachable;

  Future<DVHttpResponse> refuse(String method, Uri uri,
          {Object? data, Map<String, String>? headers}) async =>
      const DVHttpResponse(
          statusCode: 422, body: '{"error":"Sold out"}');

  setUp(() async {
    await DVOfflineCalls.resetForTesting();
    device = MemoryDVDatabaseAdapter();
    reachable = false;
    DVOfflineCalls.install(
      database: () async => device,
      send: refuse,
      canReachTheServer: () => reachable,
      firstRetry: const Duration(hours: 1),
    );
    await DVOfflineCalls.idle;
  });

  tearDown(DVOfflineCalls.resetForTesting);

  Future<void> keep(String dish) async {
    try {
      await DVOfflineCalls.call('takeOrder', 'POST',
          Uri.parse('https://till.example/api/take_order'),
          data: <String, Object?>{'dish': dish});
    } on DVCallQueued {
      return;
    }
    fail('the call was not kept');
  }

  testWidgets('a widget that watches the queue rebuilds as calls are kept',
      (WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (BuildContext context) => Text(
            '${DV.Platform.network.queue.watch(context).waiting} waiting'),
      ),
    ));
    expect(find.text('0 waiting'), findsOneWidget);

    await tester.runAsync(() async {
      await keep('rice');
      await keep('beans');
    });
    await tester.pump();
    expect(find.text('2 waiting'), findsOneWidget);
    expect(DV.Platform.network.queue.oldest, isNotNull);
  });

  test('refused calls are listed with the reason, and can be dropped',
      () async {
    await keep('suya');
    reachable = true;
    DVOfflineCalls.replay();
    await DVOfflineCalls.idle;

    final DVNetworkQueue queue = DV.Platform.network.queue;
    expect(queue.waiting, 0);
    expect(queue.refused.single.reason, 'Sold out');
    await queue.drop(queue.refused.single);
    expect(queue.refused, isEmpty);
  });
}
