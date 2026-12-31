import '../dartvel_client/dartvel_client.dart';

Future<void> webhooks() async {
  // docs:start webhooks-emit
  DV.Webhooks.declare(const DVWebhookEvent(
    'order.paid',
    sensitiveFields: <String>{'cardLast4'},
  ));

  await DV.Webhooks.subscribe(
    url: 'https://partner.example.com/hooks',
    events: <String>{'order.paid'},
    signingSecret: 'PARTNER_WEBHOOK_SECRET', // a secret's name
  );

  await DV.Webhooks.emit('order.paid', <String, Object?>{'orderId': 'o-42'});
  // docs:end
}

// docs:start webhooks-verify
bool isGenuine(Map<String, String> headers, String body, String secret) =>
    DVWebhookSignature.verify(
      secret: secret,
      timestamp: headers['dartvel-webhook-timestamp']!,
      body: body,
      header: headers['dartvel-webhook-signature']!,
      tolerance: const Duration(minutes: 5),
    );
// docs:end

// docs:start webhooks-verify-standard
// With signature: standard, any official standardwebhooks library verifies a
// delivery. In Dart, so does this; the key is the whsec_ value.
bool isGenuineStandard(Map<String, String> headers, String body, String key) =>
    DVStandardWebhookSignature.verify(
      secret: key,
      headers: headers,
      body: body, // exactly as received, before any JSON parsing
    ); // refuses a timestamp more than five minutes off
// docs:end

// docs:start webhooks-read-cloudevent
// With format: cloudevents, read the event in either content mode.
String orderIdFrom(Map<String, String> headers, String body) {
  final DVCloudEvent event = DVCloudEvent.fromHttp(headers: headers, body: body);
  // event.id is the delivery id: deduplicate on it.
  final Map<String, Object?> data = event.data! as Map<String, Object?>;
  return '${event.type} ${data['orderId']}';
}
// docs:end

// docs:start graphql-field
void registerGraphQL() {
  DVGraphQL.registerQuery(DVGraphQLField(
    'serverTime',
    'String!',
    resolve: (Map<String, Object?> args, Object? parent) =>
        DateTime.now().toIso8601String(),
  ));
}
// docs:end

Future<void> tenancy() async {
  // docs:start tenancy-scope
  final String tenant = DV.currentTenant; // 'default' when nothing resolved one

  await DV.withTenant('acme', () async {
    // Tenant-scoped models, cache keys and dispatched jobs belong to acme here.
    final List<Invoice> invoices = await Invoice.all();
    DV.log('${invoices.length} invoices for acme');
  });
  // docs:end
  DV.log(tenant);
}

Future<void> closeTenant() async {
  // docs:start tenancy-remove
  // On the server, once the caller is known to be allowed to close it:
  final int removed = await DV.Tenants.remove('acme');
  // Its rows in every tenant-scoped data model (modules too), its sessions
  // and its Studio grants are gone; accounts stay, being the app's.
  // docs:end
  DV.log('$removed rows removed');
}

Future<void> privacy() async {
  // docs:start privacy-erase
  final DVExportArchive archive = await DV.Privacy.export(subject: 'user-1042');

  final DVErasureResult result = await DV.Privacy.erase(
    subject: 'user-1042',
    reason: 'Deletion request from the account page',
  );
  // docs:end
  DV.log('${archive.toJson()} ${result.complete}');
}

Future<void> jobs() async {
  // docs:start jobs-dispatch
  await SendWelcomeEmail(userId: 'user-1').dispatch();

  // Override the declared settings for one dispatch.
  await SendWelcomeEmail(userId: 'user-2').dispatch(
    queue: 'priority-mail',
    maxAttempts: 10,
  );
  // docs:end
}

Future<void> work() async {
  // docs:start jobs-work
  // A worker drains the queue. It is a process, not a line in a page:
  //
  //     dartvel queue work --queue mail --max-jobs 10
  //
  // What an application does is look at what failed.
  final List<DVJobEnvelope<DVJobPayload>> dead = await DV.Jobs.deadLetters('mail');
  for (final DVJobEnvelope<DVJobPayload> job in dead) {
    DV.log('${job.id} failed ${job.attempts} times: ${job.lastError}');
    await DV.Jobs.retry(job.id); // or DV.Jobs.discard(job.id)
  }
  // docs:end
  DV.log('$dead');
}

Future<void> apiKeys() async {
  // docs:start platform-api-keys
  final DVIssuedApiKey issued = await DV.Auth.apiKeys.issue(
    user: DV.Auth.currentUser,
    actor: DV.Auth.currentUser?.id,
    scopes: <String>['orders:read'],
    name: 'Warehouse sync',
    ratePlan: 'standard',
    expiresIn: const Duration(days: 90),
  );
  // Show issued.secret once. Clients send it as Authorization: Bearer <secret>.
  // docs:end
  DV.log(issued.key.toString());
}

// docs:start tenancy-databases
// Under isolation: database-per-tenant, each tenant opens its own database.
void configureTenantDatabases() {
  DV.Database.configureTenantDatabases(
    (String tenant) => SqliteDVDatabaseAdapter.file('tenants/$tenant.db'),
  );
}
// docs:end

Future<void> scheduling(({String id}) user, ({String id}) order) async {
  // docs:start jobs-scheduling
  // In ten minutes, once per user.
  await SendWelcomeEmail(userId: user.id).dispatch(
    delay: const Duration(minutes: 10),
    uniqueKey: 'welcome:${user.id}',
  );

  // Stop retrying after an hour.
  await SendInvoice(orderId: order.id).dispatch(
    retryUntil: DateTime.now().add(const Duration(hours: 1)),
  );

  await const DVQueues().pause(DVJobQueues.mail);
  await const DVQueues().resume(DVJobQueues.mail);
  // docs:end
}
