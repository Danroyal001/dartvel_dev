import 'package:material_ui/material_ui.dart';

import '../../components/versus.dart' show kCloudToday;
import '../../dartvel_client/dartvel_client.dart';

// Every Next.js claim here was read against nextjs.org's own docs on the date
// VersusChecked shows. Next.js says nothing in its docs about speed, bundle
// size or search ranking that this page could set against Dartvel, so the
// page makes no such claims in either direction.
@DVPage(
  title: 'Dartvel vs Next.js',
  description:
      'Dartvel vs Next.js: server-rendered pages, server functions '
      'and a self-hosted deployment, in Dart and Flutter instead of React, '
      'and where Next.js is the stronger choice.',
  showAppBar: false,
  sitemap: DVPageSitemap(
    priority: 0.9,
    changeFrequency: DVSitemapChangeFrequency.monthly,
  ),
)
@pragma('vm:entry-point')
Widget _vsNextjsPage(BuildContext context) => const SiteScroll(<Widget>[
  Section(
    grain: true,
    children: <Widget>[
      Eyebrow('DARTVEL VS NEXT.JS'),
      Heading(
        'The same shape as Next.js, in Dart, for apps that also run on '
        'a phone.',
        level: 1,
      ),
      Body(
        'Next.js renders React on the server by default, gives you '
        'server functions and route handlers beside the pages, and '
        'deploys as a Node.js server or a container you run. Dartvel '
        'has the same shape for Flutter: every page is real HTML '
        'from the first frame, the server code is Dart and is called '
        'through a typed client, and `dartvel build web-server` '
        'makes one executable you run. What differs is the language, '
        'and that the same pages also build for Android, iOS, '
        'desktops and TVs.',
      ),
      CodeBlock(<String>[
        '// Next.js: a Server Function',
        "'use server'",
        'export async function issue(orderId: string) { /* ... */ }',
        '',
        '// Dartvel: a backend function, with a generated typed client',
        '@DVBackendFunction()',
        "Future<String> _issue(String orderId) async => 'INV-\$orderId';",
      ]),
    ],
  ),
  Section(
    tint: true,
    children: <Widget>[
      Eyebrow('HONESTLY'),
      Heading('Where Next.js is ahead today.'),
      Bullets(<String>[
        'Next.js can be deployed as a Node.js server, a Docker '
            'container, a static export or through an adapter, and its '
            'docs say the Node.js and Docker routes support all '
            'features. Its Vercel and Bun adapters run its full '
            'compatibility test suite. Dartvel is one binary on a '
            'machine you run, or on Dartvel Cloud, and has no adapters.',
        'Next.js is MIT licensed. Dartvel uses the Functional Source '
            'License, and each release becomes MIT two years after it '
            'ships.',
        'Next.js documents incremental static regeneration, which '
            'updates static content "without rebuilding the entire '
            'site" on the Node.js runtime. Dartvel caches rendered '
            'pages with a time to live and a stale window, and across '
            'several server processes each one has to be told, or '
            'restarted, when content changes.',
      ]),
    ],
  ),
  Section(
    children: <Widget>[
      Eyebrow('SIDE BY SIDE'),
      Heading('What each one gives you.'),
      DocsTable(
        columns: <String>['', 'Next.js', 'Dartvel'],
        rows: <List<String>>[
          <String>[
            'Language',
            'TypeScript or JavaScript, with React',
            'Dart, front and back',
          ],
          <String>[
            'First render',
            'Layouts and pages are Server Components by default. The HTML shows a fast non-interactive preview, then JavaScript hydrates the Client Components',
            'Every page is real HTML text from the first frame, prerendered by `dartvel build web` or rendered on request by `dartvel build web-server`. Flutter takes over in place',
          ],
          <String>[
            'Static output',
            'A static export, which does not support the features that need a server',
            '`dartvel build web` prerenders every public route, and `web-server` renders on request. Both use one render path',
          ],
          <String>[
            'Server code',
            'Server Functions, reachable by direct POST requests, so the docs say to verify authentication and authorization inside every one. Route Handlers in `route.ts` files',
            '`@DVBackendFunction`, with a typed client generated from it. A policy nobody registered answers no',
          ],
          <String>[
            'Data',
            'Server Components fetch data from databases or APIs close to the source',
            'Data models on SQLite, Postgres or MySQL, with a typed client, forms and an admin generated from one class',
          ],
          <String>[
            'Sign-in',
            'A guide to implementing authentication, with a section on auth libraries and a recommended data access layer for authorization checks',
            'Sessions, passkeys, OAuth sign-in, SAML, LDAP and second factors, built in',
          ],
          <String>[
            'Hosting',
            'A Node.js server or a Docker container with all features, a static export with limited feature support, or an adapter',
            'One binary from `dartvel build web-server`, on a machine you run or on Dartvel Cloud',
          ],
        ],
      ),
    ],
  ),
  Section(
    tint: true,
    children: <Widget>[
      Eyebrow('THE DIFFERENCE'),
      Heading('One language from the page to the database.'),
      Body(
        'A Next.js app is TypeScript on the server and in the '
        'browser, and a phone app is a second project. In Dartvel a '
        'page, the function it calls and the model behind it are '
        'one Dart project, and the page that renders as HTML on the '
        'web is the same page that runs on a phone. The cost is the '
        'ecosystem: React has its own, and Flutter and Dart have '
        'theirs.',
      ),
      VersusFair(
        'Next.js is the safer choice for a website your team '
        'will build in React. Dartvel is for a team that wants a '
        'website and an app from one Dart codebase, with the '
        'backend in the same repository. $kCloudToday',
      ),
      DVBox.wrapLine(<Widget>[
        PrimaryLink('Start an app', '/docs'),
        GhostLink('SSR-first rendering', '/docs/ssr-first'),
        GhostLink('Backend functions', '/docs/backend-functions'),
      ], spacing: 12),
      VersusChecked(
        'Next.js deploying',
        'https://nextjs.org/docs/app/getting-started/deploying',
        '2026-12-10',
      ),
      VersusChecked(
        'Next.js Server and Client Components',
        'https://nextjs.org/docs/app/getting-started/server-and-client-components',
        '2026-12-10',
      ),
      VersusChecked(
        'Next.js mutating data',
        'https://nextjs.org/docs/app/getting-started/mutating-data',
        '2026-12-10',
      ),
      VersusChecked(
        'Next.js incremental static regeneration',
        'https://nextjs.org/docs/app/guides/incremental-static-regeneration',
        '2026-12-10',
      ),
      VersusChecked(
        'Next.js authentication',
        'https://nextjs.org/docs/app/guides/authentication',
        '2026-12-10',
      ),
      VersusChecked(
        'Next.js licence',
        'https://github.com/vercel/next.js',
        '2026-12-10',
      ),
    ],
  ),
  Section(children: <Widget>[VersusMore(current: '/vs/nextjs')]),
], spacing: 0);
