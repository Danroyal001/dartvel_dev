import 'package:material_ui/material_ui.dart';

import '../../components/site.dart' show kDartFloor, kFlutterFloor;
import '../../dartvel_client/dartvel_client.dart';

// Every Flutter claim here was read against flutter.dev and docs.flutter.dev
// on the date VersusChecked shows. A Flutter fact that its own docs do not
// state is not stated here: where the docs are silent, the page says the docs
// do not describe it.
@DVPage(
  title: 'Dartvel vs Flutter',
  description:
      'Dartvel vs Flutter: every Dartvel app is a Flutter app. What '
      'Dartvel adds on top of the toolkit (server-rendered pages, data '
      'models, auth, queues, an admin and one binary) and where Flutter on '
      'its own is the better choice.',
  showAppBar: false,
  sitemap: DVPageSitemap(
    priority: 0.9,
    changeFrequency: DVSitemapChangeFrequency.monthly,
  ),
)
@pragma('vm:entry-point')
Widget _vsFlutterPage(BuildContext context) => const SiteScroll(<Widget>[
  Section(
    grain: true,
    children: <Widget>[
      Eyebrow('DARTVEL VS FLUTTER'),
      Heading(
        'Flutter is the toolkit. Dartvel is what you build around it.',
        level: 1,
      ),
      Body(
        'Every Dartvel app is a Flutter app. Dartvel needs Flutter '
        '$kFlutterFloor or newer and Dart $kDartFloor or newer, and '
        "its version follows Flutter's: the major and minor numbers "
        'are the same. Flutter gives you widgets, rendering and the '
        'platform embedders. Its docs leave routing, state '
        'management, a database, sign-in and a server to community '
        'packages and to Firebase. Dartvel supplies those pieces in '
        'one project, in Dart.',
      ),
      Bullets(<String>[
        'A page is a file, and its path is the route. A data model is '
            'one class that generates its table, typed client, form '
            'and admin screen.',
        'Every page is real HTML text from the first frame, and '
            'Flutter takes over in place.',
        '`dartvel build web-server` makes one executable with the '
            'site, the API and Studio in it.',
      ]),
      CodeBlock(<String>[
        'dartvel create my_app',
        'cd my_app',
        'dartvel dev                # generate, serve, hot reload, QR code',
        'dartvel build web-server   # one file to deploy',
      ]),
    ],
  ),
  Section(
    tint: true,
    children: <Widget>[
      Eyebrow('HONESTLY'),
      Heading('Where Flutter on its own is the better choice.'),
      Bullets(<String>[
        'Flutter is the platform. Its supported-platforms page lists '
            'the versions the Flutter team supports and tests, and '
            'Dartvel inherits whatever Flutter does on each of them. '
            'A Flutter app with no Dartvel in it has one dependency '
            'fewer to track.',
        'Flutter makes no choices for you. Its docs list community '
            'packages for state management and say Flutter has no '
            'built-in database, so you pick each piece. If your team '
            "already has those answers, Dartvel's conventions are a "
            'cost.',
        'For a site that is only text, such as a blog, the Flutter '
            'web FAQ says Flutter is "not suitable for static websites '
            'with text-rich flow-based content" and recommends Jaspr '
            'or plain HTML. Dartvel puts the text in HTML first, but '
            'the page still ships the Flutter app behind it, a few '
            'megabytes on dartvel.dev.',
      ]),
    ],
  ),
  Section(
    children: <Widget>[
      Eyebrow('SIDE BY SIDE'),
      Heading('What each one gives you.'),
      DocsTable(
        columns: <String>['', 'Flutter', 'Dartvel'],
        rows: <List<String>>[
          <String>[
            'What it is',
            'A UI toolkit and SDK: the `flutter` and `dart` command-line tools, DevTools and hot reload',
            'A framework on top of Flutter: the `dartvel` command, generators, a backend and Studio, running on the Flutter SDK',
          ],
          <String>[
            'Platforms',
            'Supported: Android, iOS, Windows, macOS, Debian and Ubuntu Linux, and Chrome, Edge, Firefox and Safari. Embedding Flutter in a device is documented as stable, and "not for beginners"',
            'The same, plus Samsung Tizen, Sony embedded Linux and Apple TV through pinned forks of their embedders. LG webOS is in progress. Evidence per target is in the build status table',
          ],
          <String>[
            'Web pages and search',
            'The web FAQ says Flutter output "doesn\'t align with what search engines need to properly index". It does not describe server-side rendering',
            'Every page is real HTML text from the first frame, prerendered by `dartvel build web` or rendered on request by `dartvel build web-server`. Flutter takes over in place',
          ],
          <String>[
            'Routing',
            'Navigator and Router are built in. The docs point to a routing package such as go_router for web deep links',
            'Pages are files. The path is the route, and a link to a moved page is a compile error',
          ],
          <String>[
            'State',
            '`setState`, `ValueNotifier` and `InheritedWidget` are built in, with many community packages',
            'Signals: `context.signal(...)`, reactive models and `DV.global`',
          ],
          <String>[
            'UI code',
            'Flutter widgets',
            'DVBox, DVText and a DVModifier chain, which render as Flutter widgets',
          ],
          <String>[
            'Data',
            'No built-in database. The docs help you choose one',
            'Data models on SQLite, Postgres or MySQL, with migrations, a typed client, forms and an admin generated from one class',
          ],
          <String>[
            'Server and sign-in',
            'The docs point to Firebase for managed backend services, and list Dart Frog, Shelf and Serverpod for server code',
            'Backend functions, auth, queues and mail in the same project and the same language',
          ],
          <String>[
            'Shipping',
            "Each platform's own release tooling",
            '`dartvel build` for every target, `dartvel deploy --store` for the stores, and a web-server binary for the backend',
          ],
        ],
      ),
      UpstreamCredits(ids: <String>['tizen', 'elinux', 'tvos']),
    ],
  ),
  Section(
    tint: true,
    children: <Widget>[
      Eyebrow('THE LAYER'),
      Heading('One class, and the boring files are already written.'),
      Body(
        'Flutter lets you write the table, the migration, the '
        'client, the form and the admin screen yourself, with the '
        'packages you choose. Dartvel writes them from the model, '
        'and rewrites them when the model changes. A backend '
        'function and the call to it are compiled together, so '
        'renaming an argument breaks the build.',
      ),
      CodeBlock(<String>[
        '@DVModel()',
        'class const _Article({',
        '  required final String slug,',
        '  required final String title,',
        '  required final String body,',
        '});',
        '',
        '// generated: the table, the migration, the typed client,',
        '// Article.Form(), an admin screen and a page per record',
      ]),
      VersusFair(
        'Flutter is the foundation under Dartvel and this is '
        'not a contest. The question is whether you want the pieces '
        'Flutter leaves open already chosen. If you do not, use '
        'Flutter and pick your own. If you do, Dartvel is those '
        'choices made once, with Flutter still doing the drawing.',
      ),
      DVBox.wrapLine(<Widget>[
        PrimaryLink('Start an app', '/docs'),
        GhostLink('Data models', '/docs/models'),
        GhostLink('SSR-first rendering', '/docs/ssr-first'),
      ], spacing: 12),
      VersusChecked(
        'Flutter platforms',
        'https://docs.flutter.dev/reference/supported-platforms',
        '2026-12-10',
      ),
      VersusChecked(
        'Flutter on the web',
        'https://docs.flutter.dev/platform-integration/web/faq',
        '2026-12-10',
      ),
      VersusChecked(
        'Flutter databases',
        'https://docs.flutter.dev/data-and-backend/persistence/choose-a-database',
        '2026-12-10',
      ),
      VersusChecked(
        'Flutter embedded',
        'https://docs.flutter.dev/embedded',
        '2026-12-10',
      ),
      VersusChecked(
        'Flutter and Firebase',
        'https://docs.flutter.dev/data-and-backend/firebase',
        '2026-12-10',
      ),
      VersusChecked(
        'Flutter state management',
        'https://docs.flutter.dev/data-and-backend/state-mgmt/options',
        '2026-12-10',
      ),
      VersusChecked(
        'Flutter navigation',
        'https://docs.flutter.dev/ui/navigation',
        '2026-12-10',
      ),
      VersusChecked(
        'Flutter SDK tools',
        'https://docs.flutter.dev/tools/sdk',
        '2026-12-10',
      ),
      VersusChecked(
        'Dart on the server',
        'https://dart.dev/server',
        '2026-12-10',
      ),
    ],
  ),
  Section(children: <Widget>[VersusMore(current: '/vs/flutter')]),
], spacing: 0);
