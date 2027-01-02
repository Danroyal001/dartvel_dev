import 'package:material_ui/material_ui.dart';

import '../../components/versus.dart' show kCloudHostingFrom, kCloudToday;
import '../../dartvel_client/dartvel_client.dart';

@DVPage(
  title: 'Expo for Flutter',
  description:
      'Expo for Flutter: development builds paired by QR code, '
      'store uploads with dartvel deploy --store, and over-the-air patches '
      'for Android. How that compares with Expo, Expo Build and Expo Router '
      'API routes.',
  showAppBar: false,
  sitemap: DVPageSitemap(
    priority: 0.9,
    changeFrequency: DVSitemapChangeFrequency.monthly,
  ),
)
@pragma('vm:entry-point')
Widget _vsExpoPage(BuildContext context) => const SiteScroll(<Widget>[
  Section(
    grain: true,
    children: <Widget>[
      Eyebrow('EXPO FOR FLUTTER'),
      Heading('Expo for Flutter, and a backend framework beside it.', level: 1),
      Body(
        'Expo gives React Native one command to start, builds on '
        "Expo's machines, store submission, updates that need no new "
        'store release, and, through Expo Router, API routes and '
        'server functions that deploy to Expo Hosting. Expo renamed '
        'its EAS services in November 2026; the `eas` command keeps '
        'its name. Flutter gives you `flutter run` and '
        "each platform's own release tooling, and stops there. "
        'Dartvel is that missing layer for Flutter, with a backend '
        'framework in the same language: data models, auth, queues, '
        'mail and an admin.',
      ),
      Bullets(<String>[
        'Install a development build of your app once. After that, '
            '`dartvel dev` prints a QR code; scan it and the app pairs and '
            'hot reloads over your network.',
        '`dartvel build android`, ios, macos, windows, linux, tvos, '
            'tizen, sony-elinux and more, on your own machine. '
            '`--cloud` sends the build to Dartvel Cloud, which builds '
            'some targets only.',
        '`dartvel deploy --store play` publishes to Google Play through '
            "Google's own API, with nothing to install, and sends the "
            'store text and release notes kept in store/ in your '
            'repository. appstore, testflight and '
            "firebase-app-distribution hand the upload to that store's "
            'own tool.',
        '`dartvel updates patch` sends a Dart fix over the air through '
            'Shorebird, or to Android apps from your own web-server '
            'binary. A patch has been applied on Android and not yet on '
            'an iPhone.',
      ]),
      CodeBlock(<String>[
        'dartvel build android --profile development',
        'dartvel dev            # QR code, pair, hot reload',
        'dartvel deploy --store play',
        'dartvel updates patch --platform android',
      ]),
    ],
  ),
  Section(
    tint: true,
    children: <Widget>[
      Eyebrow('SIDE BY SIDE'),
      Heading('What each one gives you.'),
      DocsTable(
        columns: <String>['', 'Expo', 'Dartvel'],
        rows: <List<String>>[
          <String>[
            'Language',
            'TypeScript or JavaScript, with React',
            'Dart, front and back',
          ],
          <String>[
            'Run on a device',
            '`npx expo start`, with Expo Go or a development build',
            'A development build, or Dartvel Preview, paired by `dartvel dev` over a QR code',
          ],
          <String>[
            'Cloud builds',
            'Expo Build (the `eas` command), with a free tier and paid plans',
            '`dartvel build --cloud`, for some targets only. Cloud hosting is open and paid',
          ],
          <String>[
            'Local builds',
            '`npx expo run:android` or `npx expo run:ios`, or `eas build --local`',
            '`dartvel build android`, ios, linux and the rest',
          ],
          <String>[
            'Store submission',
            'Expo Submit, from any machine',
            '`dartvel deploy --store`. Google Play through its API from any machine; the App Store through Xcode, so on a Mac or with `--cloud`',
          ],
          <String>[
            'Store text',
            'Expo Metadata, for the App Store only, in beta',
            'store/<language>.arb in your repository: title, descriptions and release notes, sent to Google Play with every upload. None for the App Store yet',
          ],
          <String>[
            'Over the air',
            'Expo Update, on Android and iOS',
            '`dartvel updates`, through Shorebird or your own binary. Proven on Android; your own binary serves Android only',
          ],
          <String>[
            'Server code',
            'Expo Router API routes (+api.ts), server middleware, and React Server Functions in beta',
            '@DVBackendFunction, with a typed client generated from it',
          ],
          <String>[
            'Hosting the server',
            'Expo Hosting, or a host the docs name, such as Netlify, Vercel, Bun or Express',
            'One binary from `dartvel build web-server`, on a machine you run or on Dartvel Cloud',
          ],
          <String>[
            'Database',
            'expo-sqlite on the device. For a server database the docs point to Convex, Supabase or Firebase',
            'Data models on SQLite, Postgres or MySQL, with migrations',
          ],
          <String>[
            'Auth',
            'Guides for OAuth providers and auth SDKs, and redirects in Expo Router',
            'Sessions, passkeys, OAuth sign-in, SAML, LDAP and second factors, built in',
          ],
          <String>[
            'Admin',
            'No admin in the docs',
            'Studio, served by your own binary',
          ],
          <String>[
            'TVs',
            'Android TV and Apple TV, through react-native-tvos',
            'Apple TV and Samsung Tizen builds. An Android build lists itself on Android TV, and no run on a TV is recorded',
          ],
          <String>[
            'Phone device APIs',
            'About 80 SDK modules, proven on devices, background tasks included',
            'Keep awake, orientation, battery, brightness, review, calendar, mail and text, secure storage. Built and not yet run on a phone; no background tasks with the app closed',
          ],
          <String>[
            'Desktop and embedded',
            'macOS only, as an out-of-tree platform for module authors. No Windows, Linux or embedded targets in the docs',
            'macOS, Windows, Linux, Sony embedded Linux',
          ],
        ],
      ),
      UpstreamCredits(ids: <String>['tizen', 'tvos', 'elinux']),
    ],
  ),
  Section(
    children: <Widget>[
      Eyebrow('THE BACKEND'),
      Heading('Both reach a server. They stop in different places.'),
      Body(
        'An Expo Router API route is a file such as app/hello+api.ts '
        'that exports GET or POST handlers, and a React Server '
        'Function is called from a component like a typed function. '
        'Both deploy to Expo Hosting or a host the docs name, and a '
        'native build finds them through the origin set in the Expo Router '
        'config plugin, which Expo marks as alpha. What Expo leaves to '
        'you is what sits behind the handler: its database guide sends '
        'you to Convex, Supabase or Firebase, and sign-in comes from an '
        "auth SDK. Dartvel's backend is a framework of its own. A "
        'backend function is Dart, the client that calls it is '
        'generated from it, so renaming an argument breaks the build, '
        'and auth, policies and queues come with it. It cannot use '
        'the generated data models yet, because they import Flutter '
        'and the server is pure Dart.',
      ),
      CodeBlock(<String>[
        '@DVBackendFunction()',
        "Future<String> _issue(String orderId) async => 'INV-\$orderId';",
        '',
        '// in the app, typed, generated, no fetch and no string URL',
        'final String number = await issue(orderId: order.id);',
      ]),
      Bullets(<String>[
        'A data model generates its table, its migration, a typed '
            'client, a form and an admin screen.',
        'Model change streams and an offline store are built. Carrying '
            'a change from the server to a phone is not built yet, so a '
            'list on one device does not update when another device '
            'writes.',
        'One binary from `dartvel build web-server` runs the site, the '
            'API and Studio, with SQLite created beside it.',
      ]),
    ],
  ),
  Section(
    tint: true,
    children: <Widget>[
      Eyebrow('LIMITS'),
      Heading('Where Expo is ahead today.'),
      Bullets(<String>[
        'Expo Build, Submit, Update, Hosting and Workflows are running '
            'today, and Expo has a free plan and paid plans. $kCloudToday Local '
            'builds, store uploads and Android patches from your own '
            'binary are free and work now.',
        'Expo Submit uploads to the App Store from any machine. '
            "Dartvel's App Store upload runs Xcode's tool, so it needs a "
            'Mac or a Dartvel Cloud Mac.',
        'Expo sends push notifications to iPhones and Android phones '
            'through its push service. Dartvel sends Web Push and '
            'Android push from your own server, has no iPhone push yet, '
            'and Android push has not reached a real phone.',
        "Expo Update reaches iOS and Android. Dartvel's over-the-air "
            'patches are proven on Android only, and its own patch '
            'source serves Android only.',
        'Expo Go runs a project with no build of your own. On Android '
            'it comes from Google Play. On an iPhone, Expo has you run '
            '`npx eas-cli@latest go` and install the result through '
            'TestFlight, which needs an Apple Developer Program '
            'subscription. A release build of Dartvel Preview runs a '
            "project's pages with no build of your own on Android and "
            'desktops, through an interpreter: about six times slower than '
            'compiled code, and without navigation, DV services, backend '
            'calls or data models yet. It is built from source and in no '
            'store yet, and it does not run on an iPhone, where a '
            'development build pairs when it is started from Xcode or '
            '`flutter run`.',
        '`eas deploy` puts API routes on Expo Hosting after `npx expo '
            'export --platform web`, and Hosting has a free plan. '
            "Dartvel's web-server binary runs on a machine you "
            'provide, or on Dartvel Cloud from $kCloudHostingFrom.',
      ]),
      VersusFair(
        'Expo is very good at what it does, and Dartvel copies '
        'the shape of it on purpose. Both reach the server now: Expo '
        'through API routes and server functions, Dartvel through a '
        'backend framework in the language the app is written in. If '
        'you want React and a hosted pipeline that works today, choose '
        'Expo. If you want Flutter, targets past the phone, and data '
        'models, auth and an admin in the same repository, that is '
        'what Dartvel is for.',
      ),
      DVBox.wrapLine(<Widget>[
        PrimaryLink('Start an app', '/docs'),
        GhostLink('What ships today', '/features'),
        GhostLink('Build without a Mac', '/flutter-without-a-mac'),
      ], spacing: 12),
      VersusChecked('Expo', 'https://docs.expo.dev/llms.txt', '2026-12-24'),
      VersusChecked(
        'Expo Metadata',
        'https://docs.expo.dev/eas/metadata/',
        '2026-12-24',
      ),
      VersusChecked(
        'Expo names',
        'https://docs.expo.dev/eas-to-expo.md',
        '2026-12-10',
      ),
    ],
  ),
  Section(children: <Widget>[VersusMore(current: '/vs/expo')]),
], spacing: 0);
