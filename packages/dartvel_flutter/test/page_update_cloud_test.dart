// Page patches from a hosted channel (Dartvel Cloud): what the app tells the
// server, and what it does when the server rolls a patch back.
//
// A hosted channel decides per device: whether the device is inside a
// patch's rollout, and whether it already has the newest one. It can only do
// that if the app says which device it is and what it last applied; without
// it every device is sent every bundle on every launch, and a rollout is the
// same coin flip on every request.
//
// A rollback is the silent failure: the installer refuses a version it has
// applied before, so re-sending the previous bundle changes nothing, and the
// device stays on the withdrawn patch while every log says it was offered the
// fix.
import 'dart:io';

import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:flutter_test/flutter_test.dart';

DVPageDocument documentFor(String route, String text) {
  final DVPageDocument document = DVPageDocument(route: route, title: text);
  DVPageDocumentEditor(document).insert(DVPageNode.text(text), parent: document.root.id);
  return document;
}

void main() {
  late SqliteDVDatabaseAdapter database;
  late HttpServer server;
  late Uri endpoint;
  final List<Uri> asked = <Uri>[];
  String body = '';
  Map<String, String> headers = <String, String>{};

  setUp(() async {
    database = SqliteDVDatabaseAdapter.memory();
    DV.Database.configure(database);
    DVPageStore.resetCache();
    DV.Updates.unlockVersion();
    DVUpdates.identifyDevice(null);
    asked.clear();
    headers = <String, String>{};
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    endpoint = Uri.parse('http://${server.address.host}:${server.port}/api/updates/acme/shop/pages/production');
    server.listen((HttpRequest request) async {
      asked.add(request.uri);
      headers.forEach(request.response.headers.set);
      request.response.write(body);
      await request.response.close();
    });
  });

  tearDown(() async {
    await server.close(force: true);
    database.close();
    DVPageStore.resetCache();
    DVUpdates.identifyDevice(null);
  });

  test('the app names its device and the bundle it last applied', () async {
    DVUpdates.identifyDevice('kiosk-7');
    body = DVPageBundle(version: 'v-1', pages: <DVPageDocument>[documentFor('/', 'One')]).encode();
    await DV.Updates.applyPages(from: endpoint);
    expect(asked.last.queryParameters['device'], 'kiosk-7');
    expect(asked.last.queryParameters.containsKey('applied'), isFalse, reason: 'nothing applied yet');

    body = DVPageBundle(version: 'v-2', pages: <DVPageDocument>[documentFor('/', 'Two')]).encode();
    await DV.Updates.applyPages(from: endpoint);
    expect(asked.last.queryParameters['applied'], 'v-1');
  });

  test('parameters the application put in the URL are kept as they are', () async {
    DVUpdates.identifyDevice('kiosk-7');
    body = DVPageBundle(version: 'v-1').encode();
    await DV.Updates.applyPages(from: endpoint.replace(queryParameters: <String, String>{'device': 'mine', 'x': '1'}));
    expect(asked.last.queryParameters['device'], 'mine');
    expect(asked.last.queryParameters['x'], '1');
  });

  test('a bundle sent as a rollback is applied again, and the withdrawn version is forgotten', () async {
    body = DVPageBundle(version: 'v-1', pages: <DVPageDocument>[documentFor('/', 'Good')]).encode();
    await DV.Updates.applyPages(from: endpoint);
    body = DVPageBundle(version: 'v-2', pages: <DVPageDocument>[documentFor('/', 'Broken')]).encode();
    await DV.Updates.applyPages(from: endpoint);

    headers = <String, String>{'x-dartvel-page-rollback': 'v-2'};
    body = DVPageBundle(version: 'v-1', pages: <DVPageDocument>[documentFor('/', 'Good')]).encode();
    final DVPageUpdateResult result = await DV.Updates.applyPages(from: endpoint);

    expect(result.outcome, DVPageUpdateOutcome.applied);
    expect((await const DVPageStore().load('/'))!.toJson().toString(), contains('Good'));
    expect(await DV.Updates.appliedPageVersions(), <String>['v-1']);
  });

  test('a rollback for a version this device never ran changes nothing', () async {
    body = DVPageBundle(version: 'v-1', pages: <DVPageDocument>[documentFor('/', 'Good')]).encode();
    await DV.Updates.applyPages(from: endpoint);
    headers = <String, String>{'x-dartvel-page-rollback': 'v-9'};
    final DVPageUpdateResult result = await DV.Updates.applyPages(from: endpoint);
    expect(result.outcome, DVPageUpdateOutcome.alreadyApplied);
  });
}
