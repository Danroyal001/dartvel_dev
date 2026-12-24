import 'package:material_ui/material_ui.dart';

import '../../dartvel_client/dartvel_client.dart';

@DVPage(
  title: 'Dartvel queues and jobs: background work with retries',
  description: 'Send email, resize images and call slow APIs after the '
      'response, with retries. A job is a small class: dispatch it '
      'and a worker runs it.',
  showAppBar: false,
)
@pragma('vm:entry-point')
Widget _docsQueuesPage(BuildContext context) => const DocsArticle(
      page: DVRoutes.docsqueues,
      lead: <String>[
        'Send email, resize images and call slow APIs after the response, with '
            'retries.',
        'A job is a small class. Dispatch it and a worker runs it.',
      ],
      sections: <DocsSection>[
        DocsSection(
          id: 'declare',
          title: 'Declare a job and its handler',
          children: <Widget>[
            DocsCode('jobs-welcome'),
            Bullets(<String>[
              '@DVJob takes queue, priority, maxAttempts (3) and backoffSeconds '
                  '(30).',
              'Generation writes the public SendWelcomeEmail with dispatch().',
              'A handler that uses DV runs in the app only. Write it against '
                  'dartvel_core so a worker can run it.',
            ]),
          ],
        ),
        DocsSection(
          id: 'dispatch',
          title: 'Dispatch a job',
          children: <Widget>[
            DocsCode('jobs-dispatch'),
            DocsText('From a backend function, dispatch and return straight '
                'away.'),
            DocsCode('backend-background'),
          ],
        ),
        DocsSection(
          id: 'scheduling',
          title: 'Delay, deduplicate and pause',
          children: <Widget>[
            DocsCode('jobs-scheduling'),
            Bullets(<String>[
              'delay: or runAt: holds a job back until then.',
              'retryUntil: stops retrying after that moment, whatever attempts '
                  'are left.',
              'uniqueKey: returns the job already waiting or running with that '
                  'key instead of queueing a second. The key is free again when '
                  'the job completes or is dead-lettered.',
              'pause() holds a queue back in every process that shares it, and '
                  'jobs can still be dispatched to it.',
              'These need the database or in-memory queue. Another adapter '
                  'throws UnsupportedError and queues nothing.',
            ]),
          ],
        ),
        DocsSection(
          id: 'workers',
          title: 'Run workers',
          children: <Widget>[
            DocsText('Start the generated backend with these environment '
                'variables and it works jobs instead of serving HTTP.'),
            DocsShell(<String>[
              'DARTVEL_ROLE=worker',
              'DARTVEL_QUEUE=mail,default',
              'DATABASE_URL=postgres://app@db.internal/app',
            ]),
            Bullets(<String>[
              'A worker needs DATABASE_URL and at least one handler, or it '
                  'refuses to start.',
              'A failed job goes back on its queue until maxAttempts, then to '
                  'dead letters. It waits first: the job\'s backoff after the '
                  'first failure, double that after the second, never more than '
                  'an hour (the SQS and Pub/Sub adapters wait in the broker).',
              'DARTVEL_HEALTH_PORT serves /healthz for a worker.',
            ]),
            DocsSubheading('Work a queue by hand'),
            DocsShell(<String>[
              'dartvel queue work --queue mail --max-jobs 10',
            ]),
            DocsText('This runs your project\'s worker, so DATABASE_URL must be '
                'set in your shell. The failed, retry and flush subcommands '
                'still read the CLI\'s own empty queue, so use the calls below '
                'for those.'),
            DocsCode('jobs-work'),
          ],
        ),
        DocsSection(
          id: 'adapters',
          title: 'Where jobs are kept',
          children: <Widget>[
            Bullets(<String>[
              'With DATABASE_URL set, jobs are durable with no setup. The '
                  'generated backend keeps them in that database, and every '
                  'web, worker and cron process of the deployment shares them.',
              'Generation writes how each job is encoded from its @DVJob '
                  'class, so there is nothing to register.',
              'Without DATABASE_URL, jobs stay in the memory of the process '
                  'that dispatched them, except in a web-server binary, which '
                  'keeps them in the SQLite file beside it.',
            ]),
            DocsTable(columns: <String>[
              'Broker',
              'How it is chosen',
            ], rows: <List<String>>[
              <String>['Your database', 'DATABASE_URL, with no setup'],
              <String>['Memory', 'In tests'],
              <String>['Redis, Amazon SQS, RabbitMQ, Google Pub/Sub, Kafka',
                  'Not from configuration yet'],
            ]),
            DocsText('Adapters for the other brokers exist, but nothing in '
                'pubspec.yaml selects one yet. See the status below.'),
          ],
        ),
        DocsSection(
          id: 'tenants',
          title: 'Jobs keep their tenant',
          children: <Widget>[
            DocsText('dispatch() records the current tenant. The worker runs '
                'the handler inside that tenant, so tenant-scoped models and '
                'cache keys behave as they did for the request.'),
          ],
        ),
        DocsSection(
          id: 'schedules',
          title: 'Schedule work with cron',
          children: <Widget>[
            DocsCode('jobs-cron'),
            Bullets(<String>[
              'catchUp: true runs a missed occurrence after a restart.',
              'Schedules tick in a process with no role or DARTVEL_ROLE=cron.',
              'With DATABASE_URL set, each occurrence is claimed in the '
                  'database, so two cron processes do not both run it. Without '
                  'one, a cron process refuses to start unless '
                  'DARTVEL_SCHEDULE_LEASE=none says it is the only one.',
              '`dartvel inspect schedules` lists every schedule, whether it runs '
                  'on the server or in the app, and when it runs next on this '
                  'machine\'s clock; `--json` for a script.',
            ]),
            DocsStatus('Scheduling', missing: <String>[
              'No per-target capability report or doctor check for schedules.',
              'No time zone per schedule: a schedule runs on the clock of the '
                  'process that ticks it.',
            ]),
          ],
        ),
        DocsSection(
          id: 'status',
          title: 'Status',
          children: <Widget>[
            DocsStatus('Queues, Jobs, and Signals', missing: <String>[
              'Replay, concurrency limits, progress, cancellation, checkpoints '
                  'and debounced jobs are not built.',
              'Delays, retry deadlines, unique keys and pausing are on the '
                  'database and in-memory queues only; the other adapters '
                  'refuse them.',
              'The queue failed, retry and flush commands act on the CLI\'s own '
                  'process queue.',
              'Only the database is chosen from configuration. Redis, SQS, '
                  'AMQP, Pub/Sub and Kafka have adapters, but no pubspec.yaml '
                  'key selects one.',
            ]),
          ],
        ),
      ],
    );
