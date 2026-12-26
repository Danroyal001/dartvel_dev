import 'package:material_ui/material_ui.dart';

import '../../dartvel_client/dartvel_client.dart';

@DVPage(
  title: 'Dartvel sync, presence and offline models',
  description: 'React to every change to a model, see who else is on a page, '
      'and keep taking writes when the network drops. It runs on your '
      'models, signals and queues.',
  showAppBar: false,
)
@pragma('vm:entry-point')
Widget _docsSyncPage(BuildContext context) => const DocsArticle(
      page: DVRoutes.docssync,
      lead: <String>[
        'React to every change to a model, see who else is on a page, and keep '
            'taking writes when the network drops.',
        'All of it runs on your models, signals and queues. There is no '
            'separate realtime API to learn.',
      ],
      sections: <DocsSection>[
        DocsSection(
          id: 'changes',
          title: 'Watch model changes',
          children: <Widget>[
            DocsCode('sync-changes'),
            Bullets(<String>[
              'Generated models publish created, updated, deleted, restored and '
                  'synced changes.',
              'A watcher only gets changes for the current tenant. '
                  'Article.allChanges is every tenant\'s, for a process '
                  'that serves all of them.',
              'The generated backend also serves GraphQL subscriptions over '
                  'server-sent events.',
            ]),
            DocsCode('sync-policy'),
          ],
        ),
        DocsSection(
          id: 'presence',
          title: 'Show who is here',
          children: <Widget>[
            DocsCode('sync-presence'),
            Bullets(<String>[
              'A member is an identity, so one person on two devices counts '
                  'once.',
              'Members are scoped to the current tenant.',
              'A member who stops sending heartbeats for 45 seconds is gone. A '
                  'crashed app never says goodbye.',
            ]),
          ],
        ),
        DocsSection(
          id: 'across-processes',
          title: 'Reaching another server or another device',
          children: <Widget>[
            DocsText('A model you have opted into syncing is read and written '
                'the way any other model is. There is nothing to wire up and '
                'no object to implement: saving a record is what publishes the '
                'change, and watching one is what receives it.'),
            DocsText('Run more than one instance of your server and point them '
                'at one Redis (or Valkey), and a save on any instance reaches '
                'the watchers of all of them.'),
            DocsShell(<String>[
              'sync:',
              r'  driver: redis       # memory (the default) | redis',
              r'  url: ${REDIS_URL}   # read from the environment',
              '  prefix: "shop:"     # default dartvel:',
            ]),
            Bullets(<String>[
              'A watcher sees a change in the tenant it was made in, and '
                  'nobody else\'s.',
              'An instance does not hear itself, so nothing is delivered '
                  'twice. Presence is carried the same way.',
              'A dropped connection is made again with backoff. What was sent '
                  'while an instance was away is not replayed, because Redis '
                  'does not keep it: read the data model again when it matters.',
              'A save never fails because Redis was down. The loss is logged '
                  '(DV-SYNC-001).',
              'The build refuses a driver it does not have and a password '
                  'written into pubspec.yaml. A server that cannot reach its '
                  'Redis does not start, since it would share nothing.',
            ]),
            DocsStatus('Model Sync and Presence', missing: <String>[
              'A change on one phone or browser does not reach another device '
                  'yet. Redis connects servers; devices need a carrier of '
                  'their own.',
              'No NATS or Kafka, no backpressure, and no collaborative '
                  'editing.',
            ]),
          ],
        ),
        DocsSection(
          id: 'offline',
          title: 'Keep writing while offline',
          children: <Widget>[
            DocsText('A data model that has to work with no network says so, '
                'and says how a write made offline is resolved when it '
                'reaches the server.'),
            DocsCode('offline-model'),
            DocsText('That is all you declare. The data model is then saved, '
                'deleted and read like any other, with a network or without '
                'one.'),
            DocsCode('offline-store'),
            DocsText('A save returns as soon as the record is on the device. '
                'The device keeps its own copy and a queue of every change, '
                'in the order they were made: SQLite on phones, desktops '
                'and TVs, IndexedDB in a browser. Reads come from that copy, '
                'so they answer in a tunnel as they do on Wi-Fi.'),
            DocsText('You never send the queue. It goes when the app starts, '
                'after each save while the server can be reached, and again '
                'as soon as the device can reach the server after losing '
                'it. A send that fails is tried again later, on its own.'),
            Bullets(<String>[
              'The queue goes in order, and stops at a dropped connection, so '
                  'a later change never reaches the server before an earlier '
                  'one.',
              'A change the server keeps differently comes back to the '
                  'device, and watchers of the data model see it.',
              'syncState on a record says where it stands: pending, syncing, '
                  'synced, conflicted or rejected.',
              'A change the server refuses for good is not sent again, and '
                  'its record reads rejected, so nothing is lost silently.',
              'A full queue refuses the next save. It never drops an old one.',
              'Signing out sends what it can, then removes the device\'s '
                  'copy and queue, so the next person to sign in on that '
                  'device sees none of it.',
            ]),
            DocsSubheading('Show what the device can reach'),
            DocsText('Application code does not branch on connectivity: a '
                'write is made the same way in a tunnel as on Wi-Fi. It does '
                'show it, though, and that reading is a signal.'),
            DocsCode('offline-connectivity'),
            Bullets(<String>[
              'status is online, metered, offline, or unknown where no '
                  'binding on this target has reported.',
              'canReachTheServer is what most call sites are asking. It is '
                  'true on a metered connection, and true when nothing has '
                  'reported: a write\'s own failure is what proves the '
                  'server is gone.',
              'since is when it last changed, so an offline banner can say '
                  'how long. A platform that re-reports the same status does '
                  'not move it.',
              'The browser reports it, and iOS through its Swift shim, which '
                  'has not been run on a device yet. Other targets report '
                  'unknown until theirs does.',
            ]),
            DocsText('A write that is a backend function call rather than a '
                'row is kept offline too: mark the function `offline: true` '
                '(see Backend functions). DV.Platform.network.queue counts '
                'the calls waiting and lists the ones the server refused.'),
            DocsText('A browser opened with no network starts signed in as the '
                'last session the server confirmed, and checks it with the '
                'server as soon as it can.'),
          ],
        ),
        DocsSection(
          id: 'offline-server',
          title: 'What the server does with a change made offline',
          children: <Widget>[
            DocsText('The generated backend takes each change a device sends '
                'and applies it itself. There is no server code to write for '
                'it: what decides is the data model\'s own declaration and '
                'its policy.'),
            Bullets(<String>[
              'Only a signed-in person\'s changes are taken, and only for '
                  'data models that declared offline:.',
              'Every change is put to the data model\'s policy first, as '
                  'create, update or delete, the same question an online '
                  'change asks. The policy is asked about the record, as the '
                  'class your policy is written for. A policy that refuses, '
                  'or cannot answer, refuses the change.',
              'A change sent twice, because an answer was lost on the way '
                  'back, is applied once.',
              'A refusal is remembered, so a device sending a refused change '
                  'again gets the same answer, even if the policy has changed '
                  'since.',
              'With lastWriteWins, the later change wins by the time it was '
                  'made on its device, corrected for that device\'s clock '
                  'drift. The order changes arrive in does not decide.',
              'DVConflict.ask is refused offline, because nobody is there to '
                  'answer. A data model that declares it stops the build, so '
                  'it cannot fail on somebody\'s phone instead.',
            ]),
            DocsStatus('Offline-First Models', missing: <String>[
              'encrypt: true is not applied, and sensitive fields are not '
                  'encrypted in the device\'s copy.',
              'The device copy\'s shape does not come from the migration '
                  'schema, and a changed data model does not rebuild it.',
              'Replay is not carried by the job queue, and the queue bounds '
                  'and clock tolerance are not read from pubspec.yaml.',
              'Only the browser reports connectivity. Elsewhere a failed send '
                  'is what says the server is gone, and the retry is what '
                  'finds it again.',
            ]),
          ],
        ),
        DocsSection(
          id: 'local-models',
          title: 'Keep data on the device only',
          children: <Widget>[
            DocsText('An app with no backend, such as a song library or an '
                'imported Bible, has data no server will ever hold. Say so on '
                'the data model, and nothing is queued for a server.'),
            DocsCode('local-model'),
            DocsText('It is saved, found and queried like any other data '
                'model.'),
            DocsCode('local-store'),
            Bullets(<String>[
              'The records are in the device\'s own database, in a file apart '
                  'from the offline copies: SQLite on desktops and phones, '
                  'IndexedDB in a browser.',
              'A save returns once the record is stored. There is no queue, so '
                  'there is no limit of 10,000 writes or seven days, and '
                  'signing out leaves the records alone.',
              'The generated backend does not know the data model: no table, '
                  'API, admin or public page.',
              'local: true with offline:, tenantScoped, capture or '
                  'generatePages: true stops the build.',
            ]),
            DocsText('Not built yet: text search over a local data model, '
                'relations between local data models, encrypt: true, and a '
                'fast bulk import on the web, where every save rewrites the '
                'data model\'s whole snapshot in IndexedDB.'),
          ],
        ),
      ],
    );
