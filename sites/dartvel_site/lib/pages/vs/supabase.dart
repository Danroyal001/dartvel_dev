import 'package:material_ui/material_ui.dart';

import '../../components/versus.dart' show kCloudHostingFrom;
import '../../dartvel_client/dartvel_client.dart';

// Every Supabase claim here was read against supabase.com's own docs and
// pricing page on the date VersusChecked shows. Supabase is a hosted service
// and Dartvel is a framework, so the table compares what you write the backend
// in and where it runs, and does not stage a feature race. Prices are the ones
// listed that day. The Flutter client is described as the docs and pub.dev
// describe it, with no word the docs do not use.
@DVPage(
  title: 'Dartvel vs Supabase',
  description:
      'Dartvel vs Supabase: a hosted Postgres backend with auth, '
      'realtime and storage, set beside a Dart framework where the backend '
      'and the Flutter app are one project, and where Supabase is the '
      'stronger choice.',
  showAppBar: false,
  sitemap: DVPageSitemap(
    priority: 0.9,
    changeFrequency: DVSitemapChangeFrequency.monthly,
  ),
)
@pragma('vm:entry-point')
Widget _vsSupabasePage(BuildContext context) => const SiteScroll(<Widget>[
  Section(
    grain: true,
    children: <Widget>[
      Eyebrow('DARTVEL VS SUPABASE'),
      Heading(
        'A Postgres backend you connect to, or a backend that is part '
        'of the app.',
        level: 1,
      ),
      Body(
        'Supabase gives every project a full Postgres database, '
        'with auth, realtime, storage and edge functions on top, and '
        'a Flutter client to reach them. Your server logic is '
        'TypeScript on Deno, and the app is a separate project. '
        'Dartvel is a framework and not a hosted database: the data '
        'models, the functions, the auth and the Flutter pages are '
        'one Dart project, and `dartvel build web-server` turns the '
        'backend into one executable. So the comparison is about '
        'what you write the backend in and where it runs.',
      ),
      CodeBlock(<String>[
        '// Dartvel: the model is the table, the client and the form',
        '@DVModel()',
        'class const _Order({',
        '  required final String id,',
        '  required final int total,',
        '});',
        '',
        'final List<Order> orders = await Order.all();',
      ]),
    ],
  ),
  Section(
    tint: true,
    children: <Widget>[
      Eyebrow('HONESTLY'),
      Heading('Where Supabase is ahead today.'),
      Bullets(<String>[
        'It is a managed, full Postgres: "not a Postgres '
            'abstraction", with extensions such as pgvector, PostGIS '
            'and pg_cron added from the dashboard. Dartvel runs data '
            'models on SQLite, Postgres or MySQL.',
        'Access rules run inside the database as row level security, '
            'and Realtime has Broadcast and Presence next to Postgres '
            'Changes. Dartvel model changes stream inside one '
            'process, and delivery to devices is not built yet.',
        'You can start without running a server: the Free plan costs '
            'nothing, with a limit of 2 active projects and projects '
            'paused after a week of inactivity. Dartvel needs a '
            'machine you run, or Dartvel Cloud from '
            '$kCloudHostingFrom.',
      ]),
    ],
  ),
  Section(
    children: <Widget>[
      Eyebrow('SIDE BY SIDE'),
      Heading('What each one gives you.'),
      DocsTable(
        columns: <String>['', 'Supabase', 'Dartvel'],
        rows: <List<String>>[
          <String>[
            'What it is',
            'A hosted backend on a full Postgres database, with a Docker route for self-hosting',
            'A framework: the backend and the Flutter app are one Dart project',
          ],
          <String>[
            'Database',
            'Postgres, with extensions added from the dashboard',
            'Data models on SQLite, Postgres or MySQL, with migrations',
          ],
          <String>[
            'Access rules',
            'Row level security policies, which run inside the database',
            '`DV.Auth.authorization`, in Dart, default deny',
          ],
          <String>[
            'Sign-in',
            'Social and phone sign-in, magic link or email OTP, TOTP or phone as a second factor, and SAML 2.0 on Pro and above',
            'Sessions, passkeys, OAuth sign-in, SAML, LDAP and second factors, built in',
          ],
          <String>[
            'Realtime',
            'Broadcast, Presence and Postgres Changes',
            'Model change streams, shared between server instances through Redis. Models do not sync to devices on their own yet',
          ],
          <String>[
            'Files',
            'S3-compatible object storage, with permissions through row level security',
            '`DV.FileStorage`, over the local disk or a bucket on S3, Google Cloud Storage or Azure',
          ],
          <String>[
            'Server code',
            'Edge Functions: TypeScript on a Deno compatible runtime',
            '`@DVBackendFunction`, in Dart, in the same repository as the app',
          ],
          <String>[
            'Flutter client',
            '`supabase_flutter`, published by the verified publisher supabase.io, under the MIT licence',
            'Generated from the model and typed, and it is the same project',
          ],
          <String>[
            'Cost',
            'Free, then Pro from 25 US dollars a month and Team from 599, as listed on the checked date',
            'The framework is free. Cloud hosting is paid, from $kCloudHostingFrom',
          ],
        ],
      ),
    ],
  ),
  Section(
    tint: true,
    children: <Widget>[
      Eyebrow('THE DIFFERENCE'),
      Heading('Two languages and two projects, or one.'),
      Body(
        'With Supabase the database, the auth and the functions are '
        'services your app calls, and the app is Flutter, so the '
        'server code and the Dart code meet at an API. Dartvel '
        'compiles the function and the call to it together, so '
        'renaming an argument breaks the build. Dartvel has no '
        'adapter for Supabase Auth today, so an app that keeps '
        'Supabase sign-in cannot move its users over without work.',
      ),
      VersusFair(
        'Supabase is a better fit when the database is the '
        'product, when you already think in SQL and row level '
        'security, or when you want a managed service from the '
        'first day. Dartvel is a better fit when you want the '
        'backend in Dart, in the repository with the app.',
      ),
      DVBox.wrapLine(<Widget>[
        PrimaryLink('Data models', '/docs/models'),
        GhostLink('Authorization', '/docs/authorization'),
        GhostLink('Adopting Dartvel', '/docs/adopting'),
      ], spacing: 12),
      VersusChecked(
        'Supabase pricing',
        'https://supabase.com/pricing',
        '2026-12-10',
      ),
      VersusChecked(
        'Supabase database',
        'https://supabase.com/docs/guides/database/overview',
        '2026-12-10',
      ),
      VersusChecked(
        'Supabase auth',
        'https://supabase.com/docs/guides/auth',
        '2026-12-10',
      ),
      VersusChecked(
        'Supabase row level security',
        'https://supabase.com/docs/guides/database/postgres/row-level-security',
        '2026-12-10',
      ),
      VersusChecked(
        'Supabase Realtime',
        'https://supabase.com/docs/guides/realtime',
        '2026-12-10',
      ),
      VersusChecked(
        'Supabase Storage',
        'https://supabase.com/docs/guides/storage',
        '2026-12-10',
      ),
      VersusChecked(
        'Supabase Edge Functions',
        'https://supabase.com/docs/guides/functions',
        '2026-12-10',
      ),
      VersusChecked(
        'supabase_flutter on pub.dev',
        'https://pub.dev/packages/supabase_flutter',
        '2026-12-10',
      ),
      VersusChecked(
        'Supabase self-hosting',
        'https://supabase.com/docs/guides/self-hosting/docker',
        '2026-12-10',
      ),
    ],
  ),
  Section(children: <Widget>[VersusMore(current: '/vs/supabase')]),
], spacing: 0);
