import 'package:material_ui/material_ui.dart';

import '../../components/versus.dart' show kCloudHostingFrom;
import '../../dartvel_client/dartvel_client.dart';

// FlutterFlow now has two products, and this page keeps them apart:
// FlutterFlow Studio, the visual builder, and the newer prompt-based
// FlutterFlow. Every FlutterFlow claim was read against flutterflow.io and
// docs.flutterflow.io on the date VersusChecked shows. A fact the pages do
// not state (desktop deployment, self-hosting) is left out rather than
// denied, and the prices are the ones listed that day.
@DVPage(
  title: 'Dartvel vs FlutterFlow',
  description:
      'Dartvel vs FlutterFlow: a visual builder for Flutter apps '
      'with Firebase or Supabase behind it, set beside a Dart framework with '
      'its own backend and a builder on top, and where FlutterFlow is the '
      'stronger choice.',
  showAppBar: false,
  sitemap: DVPageSitemap(
    priority: 0.9,
    changeFrequency: DVSitemapChangeFrequency.monthly,
  ),
)
@pragma('vm:entry-point')
Widget _vsFlutterflowPage(BuildContext context) => const SiteScroll(<Widget>[
  Section(
    grain: true,
    children: <Widget>[
      Eyebrow('DARTVEL VS FLUTTERFLOW'),
      Heading(
        'A visual builder for Flutter, and a framework with one built '
        'on top of it.',
        level: 1,
      ),
      Body(
        'FlutterFlow Studio is a visual builder for Flutter apps: '
        'you assemble screens and logic in the editor, connect '
        'Firebase or Supabase for data and sign-in, and publish to '
        'the web or the app stores from there. On a paid plan you '
        'can download the Flutter project. FlutterFlow also has a '
        'newer prompt-based product, whose docs say its source code '
        'cannot be downloaded or exported. Dartvel starts from the '
        'other end: the project is a Dart repository you own, with '
        'its own backend, and Studio is a builder on top of it that '
        'covers part of the same ground.',
      ),
      Bullets(<String>[
        'The backend is part of the project: data models, auth, '
            'queues and backend functions in Dart, so there is no '
            'second service to configure.',
        'When the builder runs out you write Dart beside what it '
            'made, and Studio exports a page as an ordinary `@DVPage` '
            'file.',
        'The builders are free. Cloud hosting is paid, from '
            '$kCloudHostingFrom.',
      ]),
    ],
  ),
  Section(
    tint: true,
    children: <Widget>[
      Eyebrow('HONESTLY'),
      Heading('Where FlutterFlow is ahead today.'),
      Bullets(<String>[
        'You can build a working app in FlutterFlow Studio without '
            'writing Dart. Studio asks less of you than Dart does, and '
            'its parity list marks what is still partial or missing.',
        'FlutterFlow publishes to the web, and to the App Store and '
            'Google Play, straight from Studio. Dartvel hands the '
            "upload to each store's own tool with `dartvel deploy "
            '--store`, and no store has been published to from CI yet.',
        'FlutterFlow connects Firebase or Supabase for data, sign-in '
            'and storage, and any REST API, with an AI agent in the '
            'editor. Studio has no AI that builds an app for you.',
      ]),
    ],
  ),
  Section(
    children: <Widget>[
      Eyebrow('SIDE BY SIDE'),
      Heading('What each one gives you.'),
      DocsTable(
        columns: <String>['', 'FlutterFlow', 'Dartvel'],
        rows: <List<String>>[
          <String>[
            'What it is',
            'FlutterFlow Studio, a visual builder, and a newer prompt-based FlutterFlow',
            'A Dart framework, with Studio as a builder on top',
          ],
          <String>[
            'The code',
            'Studio: the Flutter project downloads on any paid plan, and pushes to GitHub on Pro and Max. The prompt-based product: no one can download or export its source code',
            'The project is your repository from the first command',
          ],
          <String>[
            'Custom code',
            'Your own Dart functions, actions and widgets',
            'Dart, beside what the builder made',
          ],
          <String>[
            'Backend',
            'Firebase or Supabase, or any REST API. Functions are Firebase Cloud Functions or Supabase Edge Functions',
            'Built in: data models, auth, queues and backend functions, in Dart',
          ],
          <String>[
            'Publishing',
            'Web on every plan, and the App Store and Google Play from Basic',
            "Web, Android, iOS, desktop and TVs from `dartvel build`. `dartvel deploy --store` hands the upload to each store's own tool",
          ],
          <String>[
            'Price',
            'Free, then Basic 39, Pro 80 and Max 150 US dollars a month, less when billed yearly',
            'The framework, the builders and local builds are free',
          ],
        ],
      ),
    ],
  ),
  Section(
    tint: true,
    children: <Widget>[
      Eyebrow('THE DIFFERENCE'),
      Heading('Where the app lives, and who runs the backend.'),
      Body(
        'With FlutterFlow Studio the editor is the home of the '
        'project and the backend is a service you connect. With '
        'Dartvel the repository is the home, the backend is code in '
        'it, and the builder is one way to write the pages. The '
        'prices are the ones the FlutterFlow pricing page listed on '
        'the checked date, and they change.',
      ),
      VersusFair(
        'FlutterFlow is the faster start for a team that '
        'wants to stay in a visual editor. Dartvel is for a team '
        'that wants the code and the backend in one repository from '
        'the start.',
      ),
      DVBox.wrapLine(<Widget>[
        PrimaryLink('See Studio', '/studio'),
        GhostLink('What ships today', '/features'),
        GhostLink('Compared with Bubble', '/vs/bubble'),
      ], spacing: 12),
      VersusChecked(
        'FlutterFlow pricing',
        'https://www.flutterflow.io/pricing',
        '2026-12-10',
      ),
      VersusChecked(
        'FlutterFlow Studio',
        'https://www.flutterflow.io/studio',
        '2026-12-10',
      ),
      VersusChecked(
        'FlutterFlow source code',
        'https://docs.flutterflow.io/ffx/for-developers',
        '2026-12-10',
      ),
      VersusChecked(
        'FlutterFlow plans',
        'https://docs.flutterflow.io/accounts-billing/plan-comparison',
        '2026-12-10',
      ),
      VersusChecked(
        'FlutterFlow cloud functions',
        'https://docs.flutterflow.io/concepts/custom-code/cloud-functions',
        '2026-12-10',
      ),
    ],
  ),
  Section(children: <Widget>[VersusMore(current: '/vs/flutterflow')]),
], spacing: 0);
