import 'package:material_ui/material_ui.dart';

import '../dartvel_client/dartvel_client.dart';

@DVPage(
  title: 'Flutter without a Mac',
  description:
      'Flutter without a Mac: what you can build, run and ship from '
      'a Windows or Linux machine today, what still needs Xcode, and three '
      'routes to an iOS build when you do not own a Mac.',
  showAppBar: false,
  sitemap: DVPageSitemap(
    priority: 0.9,
    changeFrequency: DVSitemapChangeFrequency.monthly,
  ),
)
@pragma('vm:entry-point')
Widget _flutterWithoutAMacPage(
  BuildContext context,
) => const SiteScroll(<Widget>[
  Section(
    grain: true,
    children: <Widget>[
      Eyebrow('FLUTTER WITHOUT A MAC'),
      Heading(
        'Flutter without a Mac: what works, and what the Mac is '
        'actually for.',
        level: 1,
      ),
      Body(
        'Apple requires its own tools to compile and sign an iOS, '
        'macOS or tvOS application, and those tools run on macOS. That is the '
        'whole of the restriction, and it covers running on an iPhone '
        'as well as building for one. Everything else needs no Apple '
        'hardware: writing the app, the website, Android, the Windows '
        'or Linux desktop, Samsung TVs, the backend, the database and '
        'the admin.',
      ),
      Bullets(<String>[
        'On Windows or Linux: `dartvel dev`, and `dartvel build web`, '
            'web-server, android and tizen. Flutter does not '
            'cross-compile desktops, so windows builds on Windows, and '
            'linux and sony-elinux build on Linux.',
        'The Mac is needed for `dartvel build ios`, macos and tvos, and '
            'for running a development build on an iPhone or the iOS '
            'simulator. Dartvel Cloud can build an unsigned iOS, macOS or '
            'Apple TV simulator app for you on a paid plan.',
        'Testing on a phone without a Mac means an Android phone. See '
            'below.',
      ]),
      UpstreamCredits(ids: <String>['tizen', 'elinux']),
    ],
  ),
  Section(
    tint: true,
    children: <Widget>[
      Eyebrow('WHAT YOU CAN DO'),
      Heading('Everything except the Apple compile step.'),
      DocsTable(
        columns: <String>['Task', 'Needs a Mac?'],
        rows: <List<String>>[
          <String>['Write the app, hot reload, `dartvel dev`', 'No'],
          <String>['Pair an Android phone over the QR code', 'No'],
          <String>[
            'Pair an iPhone or the iOS simulator',
            'Yes, Xcode starts the development build',
          ],
          <String>['`dartvel build web` and web-server', 'No'],
          <String>['`dartvel build android`, and ship to Google Play', 'No'],
          <String>[
            '`dartvel build windows` or linux',
            'No Mac, and each on its own operating system',
          ],
          <String>['`dartvel build tizen` and sony-elinux', 'No'],
          <String>['Backend, database, auth, queues, Studio', 'No'],
          <String>[
            '`dartvel build ios`, macos, tvos',
            'Yes, Xcode. Cloud builds an unsigned one on a paid plan',
          ],
          <String>['Signing an IPA, and App Store submission', 'Yes, Xcode'],
        ],
      ),
    ],
  ),
  Section(
    children: <Widget>[
      Eyebrow('TEST ON A PHONE'),
      Heading(
        '`dartvel dev` pairs a phone. Without a Mac, that phone runs Android.',
      ),
      Body(
        '`dartvel dev` prints a QR code that pairs a development build '
        'of your app, and every save hot reloads it. On Android the '
        'development build installs like any APK and needs nothing '
        'from Apple. On an iPhone it is a debug build that has to be '
        'started from Xcode or `flutter run`, and in CI the iOS '
        'pairing is proven on the simulator, which also needs a Mac. '
        'Expo Go on an iPhone needs no Mac, but for the current Expo '
        'SDK it is built with `npx eas-cli@latest go` and installed '
        'through TestFlight, which needs an Apple Developer account. '
        'Dartvel Preview, its equivalent, runs on Android and desktops '
        'and does not run on an iPhone yet.',
      ),
      CodeBlock(<String>[
        'dartvel build android --profile development',
        'dartvel dev',
        '# scan the QR code from the phone',
      ]),
    ],
  ),
  Section(
    tint: true,
    children: <Widget>[
      Eyebrow('THREE ROUTES'),
      Heading('Getting an iOS build when you do not own a Mac.'),
      Bullets(<String>[
        'A hosted macOS runner from a CI service. The iOS and tvOS rows '
            'in the build status table were produced on a runner, with '
            'the artifact downloaded and inspected.',
        'A rented Mac. MacStadium, Scaleway and others rent one by the '
            'hour or the month, and Xcode runs on it exactly as it '
            'would on your desk.',
        '`dartvel build ios --cloud`. On a paid Dartvel Cloud plan the '
            'build runs on a Mac in Cloud, the log streams to your '
            'terminal, and the result downloads into build/cloud checked '
            'against its SHA-256. It is unsigned. A signed IPA for a '
            'device or the App Store is not available from Cloud.',
      ]),
      CodeBlock(<String>[
        '# on a macOS runner, or a Mac you rent',
        'dartvel build ios --format ipa',
        '',
        '# on a paid Cloud plan, unsigned',
        'dartvel build ios --cloud',
      ]),
    ],
  ),
  Section(
    children: <Widget>[
      Eyebrow('HONESTLY'),
      Heading('What this page is not claiming.'),
      Bullets(<String>[
        'Flutter builds and runs iOS apps through Xcode, and Xcode '
            'runs only on macOS, so Dartvel does not compile iOS on '
            'Linux or Windows.',
        'Dartvel Cloud builds iOS, macOS and Apple TV simulator apps on '
            'its Macs, unsigned. A signed iOS build still needs an Apple '
            'Developer account and Apple signing, and Cloud does neither '
            'the signing nor the store upload.',
        'An App Store submission needs an Apple Developer Program '
            'membership, whoever owns the hardware.',
      ]),
      Objection(
        'Is Expo ahead here?',
        'Yes. Expo Go runs a project on an iPhone with no Mac, though the '
            'current version needs an Apple Developer account and a '
            'TestFlight install. Expo Build makes iOS builds on Expo\'s '
            'own Macs, and its Submit command runs on Windows and Linux. '
            'Dartvel Cloud builds an unsigned iOS app and does not upload '
            'it, and Dartvel Preview does not run on an iPhone yet.',
      ),
      Objection(
        'What does Dartvel add over plain Flutter here?',
        'The Mac question is the same. Around it Dartvel adds a pairing '
            'QR code, a backend, an admin, a store submission command and '
            'over-the-air patches. Flutter\'s own build command has no '
            'target for Samsung TVs, Apple TV or Sony embedded Linux; '
            'Dartvel builds them through forks of the community tools.',
      ),
      DVBox.wrapLine(<Widget>[
        PrimaryLink('Start an app', '/docs'),
        GhostLink('Build target status', '/docs/building'),
        GhostLink('Expo for Flutter', '/vs/expo'),
        ExternalLink(
          'Expo: set up your environment',
          'https://docs.expo.dev/get-started/set-up-your-environment/',
        ),
        ExternalLink('Expo Build', 'https://docs.expo.dev/build/introduction/'),
      ], spacing: 12),
    ],
  ),
  Section(children: <Widget>[VersusMore(current: '/flutter-without-a-mac')]),
], spacing: 0);
