import 'package:material_ui/material_ui.dart';

import '../dartvel_client/dartvel_client.dart';

/// One comparison page, for the index and the cross-links at the foot of
/// each of them.
///
/// A record rather than six copies of the same three strings: a page that is
/// renamed or dropped is renamed or dropped once, and the index cannot get
/// out of step with the pages it lists.
class const VersusPage({
  /// Where the page is.
  required final String path,

  /// What it is being compared with, as that project writes its own name.
  required final String name,

  /// The thing people actually search for. It is the page's heading, and the
  /// reason the page exists: somebody typing "laravel for flutter" is asking
  /// a real question and every answer they find is a forum thread.
  required final String phrase,

  /// One sentence, for the card.
  required final String summary,
});

/// What the cheapest Dartvel Cloud hosting plan costs, as `/cloud` prices it.
/// One constant, so the comparison pages say the same thing and a test can
/// check it against the Cloud page the day that page changes.
const String kCloudHostingFrom = '\$45 a month';

/// What Dartvel Cloud does today, in the one sentence every comparison page
/// uses. Hosting is open and paid. Builds with `--cloud` are open for some
/// targets only, so the sentence names neither a list that will drift nor a
/// product that is not on sale.
const String kCloudToday =
    'Dartvel Cloud hosts web-server apps today, with '
    'plans from $kCloudHostingFrom. Cloud builds with `--cloud` are open for '
    'some targets only, and the Cloud page lists which.';

/// Every comparison page, in the order the index lists them.
const List<VersusPage> kVersusPages = <VersusPage>[
  VersusPage(
    path: '/vs/flutter',
    name: 'Flutter',
    phrase: 'Dartvel vs Flutter',
    summary:
        'Every Dartvel app is a Flutter app. What it adds on top of the '
        'toolkit: server-rendered pages, data models, auth, queues, an admin '
        'and one binary.',
  ),
  VersusPage(
    path: '/vs/nextjs',
    name: 'Next.js',
    phrase: 'Dartvel vs Next.js',
    summary:
        'Server-rendered pages, server functions and a self-hosted '
        'binary, in Dart instead of React, for apps that also run on a phone.',
  ),
  VersusPage(
    path: '/vs/flutterflow',
    name: 'FlutterFlow',
    phrase: 'Dartvel vs FlutterFlow',
    summary:
        'A visual builder for Flutter with Firebase or Supabase behind '
        'it, next to a Dart framework with its own backend and a builder on '
        'top.',
  ),
  VersusPage(
    path: '/vs/supabase',
    name: 'Supabase',
    phrase: 'Dartvel vs Supabase',
    summary:
        'A hosted Postgres backend next to a backend that is part of '
        'the Flutter app, in the same language and repository.',
  ),
  VersusPage(
    path: '/vs/firebase',
    name: 'Firebase',
    phrase: 'Dartvel vs Firebase',
    summary:
        "Google's managed services for Flutter next to a Dart framework "
        'where the backend and the app are one project.',
  ),
  VersusPage(
    path: '/vs/expo',
    name: 'Expo',
    phrase: 'Expo for Flutter',
    summary:
        'Development builds paired by a QR code, store uploads and '
        'Android patches, set beside Expo, EAS and Expo Router API routes.',
  ),
  VersusPage(
    path: '/vs/laravel',
    name: 'Laravel',
    phrase: 'Laravel for Dart and Flutter',
    summary:
        'Data models, migrations, queues, mail, auth, policies and an '
        'admin, with the app that uses them in the same language and the same '
        'repository.',
  ),
  VersusPage(
    path: '/vs/hasura',
    name: 'Hasura',
    phrase: 'Hasura for Flutter',
    summary:
        'A Dart client generated from your models, next to a GraphQL '
        'API generated over the data sources you already have.',
  ),
  VersusPage(
    path: '/vs/rails',
    name: 'Ruby on Rails',
    phrase: 'Ruby on Rails for Flutter',
    summary:
        'Convention over configuration for a Flutter app: pages are '
        'files, models generate their own client, forms and admin.',
  ),
  VersusPage(
    path: '/vs/bubble',
    name: 'Bubble',
    phrase: 'Dartvel vs Bubble',
    summary:
        'A visual builder with a backend built in, on more platforms, '
        'writing real Dart you own when the drag-and-drop runs out.',
  ),
  VersusPage(
    path: '/vs/pocketbase',
    name: 'PocketBase',
    phrase: 'Dartvel vs PocketBase',
    summary:
        'One binary with SQLite beside it, an admin built in, and '
        'your app inside it, plus the phone, desktop and TV builds.',
  ),
  VersusPage(
    path: '/vs/qt',
    name: 'Qt',
    phrase: 'Dartvel vs Qt',
    summary:
        'Phones, desktops, TVs and embedded Linux from one codebase, in '
        'Dart, with a backend and no per-seat licence.',
  ),
  VersusPage(
    path: '/vs/power-apps',
    name: 'Power Apps',
    phrase: 'Dartvel vs Power Apps',
    summary:
        'Pages, data models and functions built in a browser, in a '
        'project you host, with no per-user licence.',
  ),
];

/// The other comparison pages, linked at the foot of one of them.
@DVFunctionalWidget()
Widget _versusMore(BuildContext context, {required String current}) =>
    DVBox.list(
      <Widget>[
        const Eyebrow('ALSO'),
        const Heading('Dartvel next to the tools people ask about.'),
        DVBox.wrapLine(<Widget>[
          for (final VersusPage page in kVersusPages)
            if (page.path != current) GhostLink(page.phrase, page.path),
        ], spacing: 12),
      ],
      spacing: 22,
      crossAlign: .start,
    );

/// When the claims about the other project were last read against its own
/// documentation, and where. Another project moves as fast as this one does:
/// the Expo page once said Expo had no server, years after Expo Router shipped
/// API routes. A date on the page makes a stale comparison visible to the
/// reader and to whoever checks it next.
@DVFunctionalWidget()
Widget _versusChecked(
  BuildContext context,
  String docs,
  String url,
  String on,
) => ExternalLink('Claims about $docs checked against its docs on $on', url);

/// The line every comparison page opens with, so none of them reads as a
/// sales sheet: what the other project is good at, in its own terms.
@DVFunctionalWidget()
Widget _versusFair(BuildContext context, String text) =>
    Objection('Is this a fair comparison?', text);
