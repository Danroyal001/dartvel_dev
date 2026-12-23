// A release of a Dartvel web server, as the handover end-to-end test deploys
// it: dartvel_shelf's serve() with the generated server's handover settings,
// started late on purpose (STARTUP_DELAY_MS) the way a real binary spends
// time opening its database and pack before it can answer.
//
// Every response names the release that answered it (RELEASE), so the test
// can tell the old process from the new one.
import 'dart:io';

import 'package:dartvel_shelf/dartvel_shelf.dart';

Future<void> main() async {
  final Map<String, String> env = Platform.environment;
  final String release = env['RELEASE'] ?? 'unknown';
  await Future<void>.delayed(Duration(milliseconds: int.parse(env['STARTUP_DELAY_MS'] ?? '0')));
  final ServerHandle server = await serve(
    (Request request) async {
      // A little work per request, so some are always in flight.
      await Future<void>.delayed(const Duration(milliseconds: 30));
      return Response.text(release);
    },
    host: '127.0.0.1',
    // Bound only when no socket is inherited: the legacy unit binds it.
    port: int.parse(env['PORT'] ?? '0'),
    readinessPath: '/',
    drainTimeout: const Duration(seconds: 10),
  );
  stdout.writeln('release $release serving on ${server.port}');
  await dvTerminationRequested();
  await server.stop();
  exit(0);
}
