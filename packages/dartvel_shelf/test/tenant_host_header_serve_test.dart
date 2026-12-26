// A tenant subdomain resolves on the real server, from the Host header.
//
// The server builds every request's URL from the address it is bound to
// (127.0.0.1 behind nginx), so `request.url.host` is never the name the
// visitor asked for. Tenant resolution read that host, saw an address, and
// ran every request of every subdomain as the default tenant: the docs'
// `source: subdomain` example could not work on a real deployment (hotel-dv,
// 3.50.10). These start the real server and send a real Host header, because
// a hand-made `Uri` with the right host passed all along.
import 'dart:io';

import 'package:dartvel_core/dartvel.dart'
    show DVClientAddress, DVTenants, dvWithRequestTenant;
import 'package:dartvel_shelf/dartvel_shelf.dart';
import 'package:test/test.dart';

void main() {
  tearDown(() {
    DVTenants.reset();
    DVClientAddress.reset();
  });

  Future<String> tenantFor(
    ServerHandle server, {
    required String host,
    Map<String, String> headers = const <String, String>{},
  }) async {
    final HttpClient client = HttpClient();
    try {
      final HttpClientRequest request = await client
          .getUrl(Uri.parse('http://127.0.0.1:${server.port}/tenant'));
      final int colon = host.lastIndexOf(':');
      request.headers.host = colon < 0 ? host : host.substring(0, colon);
      if (colon >= 0) request.headers.port = int.parse(host.substring(colon + 1));
      headers.forEach(request.headers.set);
      final HttpClientResponse response = await request.close();
      return (await response.transform(const SystemEncoding().decoder).join())
          .trim();
    } finally {
      client.close(force: true);
    }
  }

  Future<ServerHandle> start() async {
    final Router router = Router()
      ..get(
        '/tenant',
        (Request req) => dvWithRequestTenant(
          req,
          () async => Response.text(const DVTenants().currentTenant),
        ),
      );
    final ServerHandle server =
        await serve(router.call, host: '127.0.0.1', port: 0);
    addTearDown(server.stop);
    return server;
  }

  test('the subdomain in the Host header is the tenant', () async {
    final ServerHandle server = await start();

    expect(await tenantFor(server, host: 'acme.example.com'), 'acme');
    expect(await tenantFor(server, host: 'globex.example.com:8443'), 'globex');
  });

  test('a bare domain or an address names no tenant', () async {
    final ServerHandle server = await start();

    expect(await tenantFor(server, host: 'example.com'),
        DVTenants.defaultTenant);
    expect(await tenantFor(server, host: '127.0.0.1'), DVTenants.defaultTenant);
  });

  test('X-Forwarded-Host counts only from a trusted proxy', () async {
    final ServerHandle server = await start();

    // From anyone: a client could pick any tenant's name by sending it.
    expect(
        await tenantFor(server,
            host: 'acme.example.com',
            headers: <String, String>{'x-forwarded-host': 'globex.example.com'}),
        'acme');

    DVClientAddress.install(DVClientAddress.parse(<String>['127.0.0.1/32']));
    expect(
        await tenantFor(server,
            host: 'internal:8740',
            headers: <String, String>{'x-forwarded-host': 'globex.example.com'}),
        'globex');
  });
}
