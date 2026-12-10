import 'package:material_ui/material_ui.dart';

import '../../components/versus.dart' show kCloudHostingFrom;
import '../../dartvel_client/dartvel_client.dart';

// Every Firebase claim here was read against firebase.google.com and
// docs.flutter.dev on the date VersusChecked shows. Firebase is a set of
// hosted services and Dartvel is a framework, so the page compares what you
// write the backend in and where it runs. Whether Firebase can be self-hosted
// is not stated: its docs say the emulators are for local development, and
// the page repeats that and no more.
@DVPage(
  title: 'Dartvel vs Firebase',
  description:
      'Dartvel vs Firebase: Google\'s managed backend services for '
      'Flutter, set beside a Dart framework where the backend and the app are '
      'one project, and where Firebase is the stronger choice.',
  showAppBar: false,
  sitemap: DVPageSitemap(
    priority: 0.9,
    changeFrequency: DVSitemapChangeFrequency.monthly,
  ),
)
@pragma('vm:entry-point')
Widget _vsFirebasePage(BuildContext context) => const SiteScroll(<Widget>[
  Section(
    grain: true,
    children: <Widget>[
      Eyebrow('DARTVEL VS FIREBASE'),
      Heading(
        'Managed services you assemble, or a backend in the same '
        'project as the app.',
        level: 1,
      ),
      Body(
        'The Flutter docs introduce Firebase as "Google\'s app '
        'development platform that provides managed backend services '
        'for Flutter apps on mobile, web, and desktop". Sign-in, '
        'databases that sync, functions, hosting, crash reports and '
        'tester builds are separate services you turn on. Dartvel is '
        'a framework: the data models, auth, queues, backend '
        'functions and Flutter pages are one Dart project, and '
        '`dartvel build web-server` makes the backend one executable '
        'you run. So the comparison is about what you write the '
        'backend in and where it runs.',
      ),
      CodeBlock(<String>[
        '// Dartvel: a backend function in Dart, called from the app',
        '@DVBackendFunction()',
        "Future<String> _issue(String orderId) async => 'INV-\$orderId';",
        '',
        'final String number = await issue(orderId: order.id);',
      ]),
    ],
  ),
  Section(
    tint: true,
    children: <Widget>[
      Eyebrow('HONESTLY'),
      Heading('Where Firebase is ahead today.'),
      Bullets(<String>[
        'Cloud Firestore and the Realtime Database keep data in sync '
            'across clients through realtime listeners and work '
            'offline. Dartvel model changes stream inside one process, '
            'and delivery to devices is not built yet.',
        'It is a full set of managed services behind one console: '
            'authentication, hosting, crash reports in Crashlytics and '
            'tester builds in App Distribution, run by Google. The '
            'Spark plan costs nothing and asks for no payment method.',
        'The Flutter docs send you to Firebase for backend services '
            'and sign-in, and Dartvel has no adapter for Firebase '
            'Authentication today.',
      ]),
    ],
  ),
  Section(
    children: <Widget>[
      Eyebrow('SIDE BY SIDE'),
      Heading('What each one gives you.'),
      DocsTable(
        columns: <String>['', 'Firebase', 'Dartvel'],
        rows: <List<String>>[
          <String>[
            'What it is',
            'Managed backend services from Google, for Flutter and other clients',
            'A framework: the backend and the Flutter app are one Dart project',
          ],
          <String>[
            'Database',
            'Cloud Firestore and the Realtime Database, NoSQL, with realtime sync and offline support',
            'Data models on SQLite, Postgres or MySQL, with migrations',
          ],
          <String>[
            'Sign-in',
            'Passwords, phone numbers and federated providers such as Google. Multi-factor and SAML or OpenID Connect come with the optional Identity Platform upgrade',
            'Sessions, passkeys, OAuth sign-in, SAML, LDAP and second factors, built in',
          ],
          <String>[
            'Server code',
            'Cloud Functions in JavaScript, TypeScript or Python. Dart support is experimental',
            '`@DVBackendFunction`, in Dart, in the same repository as the app',
          ],
          <String>[
            'Hosting',
            'Firebase Hosting, which is optimized for static and single-page web apps, with Cloud Functions or Cloud Run for dynamic content. App Hosting has built-in support for Next.js and Angular',
            'One binary from `dartvel build web-server`, on a machine you run or on Dartvel Cloud',
          ],
          <String>[
            'Crash reports and testers',
            'Crashlytics and App Distribution',
            '`dartvel deploy --store firebase-app-distribution` hands the upload to Firebase App Distribution',
          ],
          <String>[
            'Plans',
            'Spark, no cost and no payment method. Blaze, pay as you go. Cloud Functions are not available on Spark',
            'The framework is free. Cloud hosting is paid, from $kCloudHostingFrom',
          ],
          <String>[
            'Where it runs',
            "Google's infrastructure. The Emulator Suite is for local development, and its docs say the emulators are not appropriate for production",
            'A binary you run anywhere, or Dartvel Cloud',
          ],
        ],
      ),
    ],
  ),
  Section(
    tint: true,
    children: <Widget>[
      Eyebrow('THE DIFFERENCE'),
      Heading('Services you wire up, or one project.'),
      Body(
        'With Firebase the backend is several products, each with '
        'its own console, rules and pricing, and the server code is '
        'JavaScript or Python unless you use the experimental Dart '
        'support. In Dartvel the function and the call to it are '
        'compiled together, the model generates its table, client '
        'and admin, and one binary serves the site, the API and '
        'Studio.',
      ),
      VersusFair(
        'Firebase is the stronger choice when you want '
        'Google to run the services, when you need offline sync in '
        'the client today, or when crash reports and tester '
        'distribution matter as much as the backend. Dartvel is for '
        'a team that wants the backend in Dart, in the repository '
        'with the app.',
      ),
      DVBox.wrapLine(<Widget>[
        PrimaryLink('Data models', '/docs/models'),
        GhostLink('Adopting Dartvel', '/docs/adopting'),
        GhostLink('Compared with Supabase', '/vs/supabase'),
      ], spacing: 12),
      VersusChecked(
        'Firebase pricing',
        'https://firebase.google.com/pricing',
        '2026-12-10',
      ),
      VersusChecked(
        'Firebase for Flutter',
        'https://docs.flutter.dev/data-and-backend/firebase',
        '2026-12-10',
      ),
      VersusChecked(
        'Firebase Authentication',
        'https://firebase.google.com/docs/auth',
        '2026-12-10',
      ),
      VersusChecked(
        'Cloud Firestore',
        'https://firebase.google.com/docs/firestore',
        '2026-12-10',
      ),
      VersusChecked(
        'Cloud Functions for Firebase',
        'https://firebase.google.com/docs/functions',
        '2026-12-10',
      ),
      VersusChecked(
        'Firebase Hosting',
        'https://firebase.google.com/docs/hosting',
        '2026-12-10',
      ),
      VersusChecked(
        'Firebase App Hosting',
        'https://firebase.google.com/docs/app-hosting',
        '2026-12-10',
      ),
      VersusChecked(
        'Firebase Crashlytics',
        'https://firebase.google.com/docs/crashlytics',
        '2026-12-10',
      ),
      VersusChecked(
        'Firebase App Distribution',
        'https://firebase.google.com/docs/app-distribution',
        '2026-12-10',
      ),
      VersusChecked(
        'Firebase Emulator Suite',
        'https://firebase.google.com/docs/emulator-suite',
        '2026-12-10',
      ),
    ],
  ),
  Section(children: <Widget>[VersusMore(current: '/vs/firebase')]),
], spacing: 0);
