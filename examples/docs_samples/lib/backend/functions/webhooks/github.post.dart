import 'dart:typed_data';

import 'package:dartvel_core/dartvel.dart';

// docs:start backend-verify-hmac
// A sender that is not a billing provider: GitHub signs with sha256=<hex>.
@DVBackendFunction(rawPath: '/webhooks/github')
Future<String> _githubWebhook(DVContext context) async {
  final bool signed = context.request.verifyHmac(
    'x-hub-signature-256',
    secret: const DVSecrets().get('GITHUB_WEBHOOK_SECRET'),
    prefix: 'sha256=',
  );
  if (!signed) throw const DVRefusal('Not signed by GitHub.', status: 401);
  final Uint8List body = context.request.rawBody; // the exact bytes
  final String? event = context.request.headers.get('X-GitHub-Event');
  await handleGitHubEvent(event, body);
  return 'ok';
}
// docs:end

Future<void> handleGitHubEvent(String? event, Uint8List body) async {}
