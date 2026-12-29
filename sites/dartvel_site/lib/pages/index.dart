import 'package:material_ui/material_ui.dart';

import '../components/site.dart';
import '../dartvel_client/dartvel_client.dart';

@DVPage(
  title: 'Dartvel: the AI-native, full-stack platform for Dart and Flutter',
  description: 'Dartvel is the AI-native, full-stack platform for Dart and Flutter: '
      'pages, data models and backend functions in one Dart project, with AI, '
      'sign-in, a database, jobs and an admin, built for phones, desktops, the '
      'web and TVs.',
  showAppBar: false,
)
@pragma('vm:entry-point')
Widget _indexPage(BuildContext context) => const SiteScroll(
      // A scroll, like every other page on the site. This was a deck: one
      // section per flick, snapped by PageScrollPhysics, with a wheel handler
      // holding a cooldown. On a phone that is a page that fights the finger --
      // a short drag springs back, a long one jumps a whole section, and the
      // bottom of one section and the top of the next can never be on screen
      // together, which on a narrow screen is most of reading.
      //
      // Every section below backs the headline: one Dart project for the app
      // and its backend. Anything that did not was cut.
      <Widget>[
        HeroSection(),
        Proof(),
        BackendProof(),
        OneFileBackend(),
        FirstFrame(),
        StudioProof(),
        PhoneLoop(),
        OtaUpdates(),
        RoutingProof(),
        Targets(),
        ExpoComparison(),
        CloudHosting(),
        Honest(),
        StartNow(),
      ], spacing: 0);

@DVFunctionalWidget()
Widget _heroSection(BuildContext context) {
  final bool narrow = context.screen.isMobile;
  const Widget copy = HeroCopy();
  return Section(
    grain: true,
    children: <Widget>[
      // Two columns where there is room. On a phone the terminal follows the
      // buttons, so the proof is still the next thing a thumb reaches.
      if (narrow) ...const <Widget>[copy, HeroTerminal()]
      else
        const Row(
          crossAxisAlignment: .start,
          children: <Widget>[
            Expanded(flex: 6, child: copy),
            SizedBox(width: 48),
            Expanded(flex: 5, child: HeroTerminal()),
          ],
        ),
    ],
  );
}

/// The banner, written for the reader who sees nothing else.
///
/// It used to sell one part: "Ship a Flutter app and its backend from one
/// Dart project." That is true and it is a backend pitch, and most visitors
/// read the banner and leave. So it names the whole platform, then what you
/// write and what Dartvel does with it, then the parts that are Shipped in
/// docs/spec-status.json as links, and only the targets docs/build-targets.md
/// records as building.
@DVFunctionalWidget()
Widget _heroCopy(BuildContext context) => DVBox.list(<Widget>[
  // The title block is tight and the gap after it is the largest in the
  // hero, which is the hierarchy a skimming reader is looking for.
  DVBox.list(<Widget>[
    const Eyebrow('ONE DART PROJECT'),
    const DVText('The AI-native, full-stack platform for Dart and Flutter.')
        .modifier(
      const DVModifier()
          .fontSize(context.screen.value<double>(mobile: 30, desktop: 50))
          .fontWeight(.w700)
          .color(Palette.of(context).ink)
          .lineHeight(1.08)
          // The site's one h1.
          .semanticHeading(1),
    ),
    const DVText(
      'You write pages, data models and backend functions. Dartvel generates '
      'the routes, forms, typed client and API server, serves every page as '
      'real HTML from the first frame, and builds the app for phones, '
      'desktops, the web and TVs.',
    ).modifier(
      const DVModifier()
          .fontSize(context.screen.value<double>(mobile: 17, desktop: 20))
          .fontWeight(.w500)
          .color(Palette.of(context).muted)
          .lineHeight(1.5)
          .maxWidth(580),
    ),
  ], spacing: 14),
  // Each one Shipped in docs/spec-status.json, and each a link to its docs.
  const DVBox.wrapLine(<Widget>[
    HeroCapability('AI built in', DVRoutes.docsai),
    HeroCapability('Sign-in and permissions', DVRoutes.docsauth),
    HeroCapability('Database and search', DVRoutes.docsdatabase),
    HeroCapability('Background jobs', DVRoutes.docsqueues),
    HeroCapability('Studio admin', DVRoutes.studio),
    HeroCapability('SEO and PWA', DVRoutes.docswebhosting),
    HeroCapability('One-file server', DVRoutes.docsdeploying),
  ], spacing: 8),
  const Objection(
    'Do I have to leave Flutter?',
    'No. Your pages are Flutter widgets. Dartvel $kDartvelVersion is built on '
        'Flutter $kFlutterFloor and Dart $kDartFloor. An app on an older '
        'Flutter moves up first, then `dartvel upgrade --project` moves its '
        'packages and imports.',
  ),
  const DVBox.wrapLine(<Widget>[
    PrimaryLink('Create your first app', '/docs'),
    GhostLink('See what works today', '/features'),
    GhostLink('Host it on Dartvel Cloud', '/cloud'),
  ], spacing: 12),
  const DVText('FSL-1.1-MIT licensed. dartvel_dev $kDartvelVersion is on pub.dev.').modifier(
    const DVModifier()
        .fontSize(14)
        .color(Palette.of(context).faint)
        .maxWidth(560),
  ),
], spacing: 26);

/// One part of the platform, as a chip that opens its docs.
@DVFunctionalWidget()
Widget _heroCapability(BuildContext context, String label, DVRouteTarget to) =>
    DVNavLink(to: to, padding: .zero, child: SiteChip(label));

/// A terminal beside the hero, so the promise sits next to what you type.
///
/// Every line after the commands is a line the CLI prints: the dev loop's
/// start, the generated backend announcing its port, and the loop reacting
/// to an edit. There is no timing on it, because nothing measured one.
@DVFunctionalWidget()
Widget _heroTerminal(BuildContext context) {
  final palette = Palette.of(context);
  return Container(
    decoration: BoxDecoration(
      color: Palette.deep,
      borderRadius: .circular(14),
      border: Border.all(color: palette.rule),
      boxShadow: <BoxShadow>[
        BoxShadow(
          color: Colors.black.withValues(alpha: palette.dark ? 0.5 : 0.14),
          blurRadius: 32,
          offset: const Offset(0, 14),
        ),
      ],
    ),
    child: Column(
      crossAxisAlignment: .start,
      children: <Widget>[
        Container(
          padding: const .symmetric(horizontal: 16, vertical: 11),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: Color(0xFF1B2338))),
          ),
          child: Row(
            children: <Widget>[
              for (final Color light in <Color>[
                const Color(0xFFFF5F57),
                const Color(0xFFFEBC2E),
                const Color(0xFF28C840),
              ])
                Padding(
                  padding: const .only(right: 7),
                  child: Container(
                    width: 11,
                    height: 11,
                    decoration: BoxDecoration(
                      color: light,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              const SizedBox(width: 8),
              const Text(
                'dartvel dev',
                style: TextStyle(
                  color: Color(0xFF8A95AD),
                  fontFamily: 'JetBrainsMono',
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
        const Padding(
          padding: .fromLTRB(16, 14, 16, 18),
          // Coloured the way the terminal actually is: the prompt, what you
          // type and what it answers are three different things.
          // Keep the terminal complete at takeover: replaying a typewriter
          // here turns the captured finished screen back into partial text.
          child: SelectableText.rich(TextSpan(
            style: TextStyle(
              fontFamily: 'JetBrainsMono',
              fontFamilyFallback: <String>['Menlo', 'Consolas', 'monospace'],
              fontSize: 13,
              height: 1.75,
              color: Color(0xFFD7E1F5),
            ),
            children: <TextSpan>[
              TextSpan(
                text: '\$ ',
                style: TextStyle(color: Color(0xFF9ECE6A)),
              ),
              TextSpan(text: 'dartvel create shop\n'),
              TextSpan(
                text: '\$ ',
                style: TextStyle(color: Color(0xFF9ECE6A)),
              ),
              TextSpan(text: 'cd shop && dartvel dev\n\n'),
              TextSpan(
                text: '[dartvel] dartvel dev: starting backend and Flutter app...\n',
                style: TextStyle(color: Color(0xFF7080A8)),
              ),
              TextSpan(text: 'dartvel backend listening on '),
              TextSpan(
                text: 'http://0.0.0.0:3000/api\n\n',
                style: TextStyle(color: Color(0xFF7DCFFF)),
              ),
              TextSpan(
                text: '# you save lib/backend/functions/hello.get.dart\n',
                style: TextStyle(color: Color(0xFF7080A8)),
              ),
              TextSpan(text: '[dartvel] [dev] regenerating...\n'),
              TextSpan(
                text: '[dartvel] [dev] restarting backend...',
                style: TextStyle(
                  color: Color(0xFF9ECE6A),
                  fontWeight: .w700,
                ),
              ),
            ],
          )),
        ),
      ],
    ),
  );
}

@DVFunctionalWidget()
Widget _proof(BuildContext context) => const Section(
  tint: true,
  children: <Widget>[
    Eyebrow('DATA MODELS'),
    Heading('Write one class. Get its form, table, admin and typed client.'),
    CodeBlock(<String>[
      "@DVModel(subject: DVSubject.field('authorId'))",
      'class const _Article({',
      '  required final String slug,',
      '  @DVModel.pageTitle() required final String title,',
      '  @DVModel.mainContent() required final String body,',
      '  required final String authorId,',
      '  @DVModel.sensitiveField() required final String authorEmail,',
      '});',
    ]),
    Bullets(<String>[
      '`dartvel dev` regenerates the form, table, admin and typed client '
          'each time you save the class.',
      'Article.Form() is a form that creates an article, and article.Form() '
          'one that edits it. Saving checks the rules each field declares.',
      'authorEmail stays out of logs, search, public JSON and the admin until '
          'a policy allows it, and erasing an author reaches it through authorId.',
    ]),
    DVBox.wrapLine(<Widget>[
      SiteChip('Article.Form()'),
      SiteChip('Article.Page.fromId(...)'),
      SiteChip('Article.Table(...)'),
      SiteChip('Article.query.Table()'),
    ], spacing: 8),
  ],
);

@DVFunctionalWidget()
Widget _backendProof(BuildContext context) => const Section(
  children: <Widget>[
    Eyebrow('BACKEND FUNCTIONS'),
    Heading('Call your server like a local Dart function.'),
    CodeBlock(<String>[
      '// Server: lib/backend/functions/hello.get.dart',
      '@DVBackendFunction()',
      'Future<Map<String, Object?>> _hello(String name) async =>',
      "    <String, Object?>{'greeting': 'Hello, \$name'};",
      '',
      '// Client',
      "final Map<String, Object?> greeting = await hello(name: 'Ada');",
    ]),
    Bullets(<String>[
      'The HTTP endpoint and its typed client are generated together.',
      'Return a Stream and the function is served as server-sent events.',
      'A Rust server built on Axum and Tokio calls your Dart through FFI.',
    ]),
    UpstreamCredits(
      ids: <String>['axum', 'tokio'],
      lead: 'Thanks to the Rust projects the server is built on:',
    ),
  ],
);

/// The web-server build as a PocketBase-style deploy: one file, SQLite made
/// on the first run in dartvel_data beside the executable, the way PocketBase
/// keeps pb_data beside its own. Every line in the terminal is what the binary
/// printed when it was copied alone into a directory and started, shown at
/// the /srv path a server would keep it under. No size is given: the file grows
/// with the backend it carries.
@DVFunctionalWidget()
Widget _oneFileBackend(BuildContext context) => const Section(
  tint: true,
  children: <Widget>[
    Eyebrow('ONE-FILE BACKEND'),
    Heading('Ship your app and its database as one file.'),
    CodeBlock(<String>[
      r'$ dartvel build web-server',
      'build/server: the backend, the web app and the native server, in one '
          'file.',
      '',
      r'$ cd /srv/shop && ./server',
      'dartvel: no DATABASE_URL, creating SQLite database /srv/shop/dartvel_data/data.db',
      'dartvel: created table notes',
      'dartvel backend listening on http://0.0.0.0:3000/api',
    ]),
    Bullets(<String>[
      'Copy one file to your server and run it. The first run creates your '
          'tables.',
      'The database lives in dartvel_data next to the binary, so you back up '
          'one folder.',
      'The web app, the API, the admin and the pages rendered on request all '
          'come from that file. This site runs that way.',
    ]),
    Objection(
      'Why not use PocketBase?',
      'PocketBase is also one file with its admin inside, and you extend it '
          'in Go or JavaScript. This binary carries its admin too: turn on '
          'dartvel.admin.enabled, grant yourself access with '
          '`dartvel admin grant`, and open it at /__studio. '
          'Your backend stays in Dart beside your Flutter app, with a typed '
          'client generated for it.',
    ),
    DVBox.wrapLine(<Widget>[
      PrimaryLink('Build your one-file backend', '/docs/deploying'),
      ExternalLink('Read the PocketBase docs', 'https://pocketbase.io/docs/'),
    ], spacing: 20, crossAlign: .center),
  ],
);

/// SSR-first, which is on for every web and web-server build. The claims are
/// the CHANGELOG's own and the Web Server Rendering record's: a document laid
/// out in the app's theme, a handover that keeps typed text, link previews and
/// a social card per public route. Nothing here says the handover is
/// invisible on every page, because that is checked page by page.
@DVFunctionalWidget()
Widget _firstFrame(BuildContext context) => const Section(
  children: <Widget>[
    Eyebrow('FIRST FRAME'),
    Heading('Every page is a real document before Flutter loads.'),
    Bullets(<String>[
      '`dartvel build web` and `web-server` write each page as HTML in your '
          'app\'s own theme, light and dark, so Ctrl+F, text selection, Tab and '
          'screen readers work from the first paint.',
      'Flutter takes over in place. Text typed into a field before it loaded '
          'carries over, and a button pressed early is pressed again on the '
          'app\'s own button.',
      'Every link shows a preview card of its destination, and every public '
          'page gets its own 1200 by 630 social card.',
    ]),
    Objection(
      'Is it on by default?',
      'Yes. `dartvel.web.ssrFirst: false` turns it off and keeps the splash '
          'until the app\'s first frame.',
    ),
    DVBox.wrapLine(<Widget>[
      GhostLink('Read how web builds render', '/docs/ssr-first'),
    ]),
  ],
);

/// Studio, which the one-file backend above already carries at /__studio.
/// The screenshot is that binary's own Studio, and /studio says what is
/// free and what is Pro.
@DVFunctionalWidget()
Widget _studioProof(BuildContext context) => const Section(
  tint: true,
  children: <Widget>[
    Eyebrow('STUDIO'),
    Heading('Edit pages and records from a browser, on the server you '
        'already run.'),
    Bullets(<String>[
      'Studio is free and runs inside your web-server binary. Apps never '
          'carry it.',
      'Build a page visually, and export it as an ordinary @DVPage file. '
          'Frontend and backend functions are built from steps.',
      'Studio is measured against Figma, Webflow, Bubble and Power Apps, and '
          'many rows are still partial or missing.',
    ]),
    Objection(
      'Is Studio Pro available?',
      'Not yet. Studio Pro adds Figma import and team review. Studio Pro is '
          'built and is part of Dartvel Cloud plans, but Cloud does not deliver '
          'it yet.',
    ),
    StudioShot(
      'assets/studio_shots/page-builder.png',
      'Dartvel Studio page builder with the Layers tree, a selected heading '
          'on the canvas and the inspector',
    ),
    DVBox.wrapLine(<Widget>[GhostLink('See what Studio does today', '/studio')]),
  ],
);

/// Expo Go's job, done by a build of your own app. The output lines are the
/// dev command's own (dev_command.dart), and the loop is what the Dev client
/// workflow runs on an Android emulator, an iOS simulator and a Linux desktop:
/// pair by the printed link, edit, and check the edit is on the device with
/// the process unchanged.
@DVFunctionalWidget()
Widget _phoneLoop(BuildContext context) => const Section(
  children: <Widget>[
    Eyebrow('HOT RELOAD ON A PHONE'),
    Heading('Scan a QR code and hot reload on your phone.'),
    CodeBlock(<String>[
      r'$ dartvel build android --profile development',
      r'$ dartvel dev',
      '[dartvel] Pairing: serving main on port 8787.',
      '[dartvel] Scan with the camera on a device running a development build:',
      '# the QR code and its dartvel-dev://pair link print here',
    ]),
    Bullets(<String>[
      'Install the development build once. It is your own app, so every '
          'plugin you added is in it.',
      'Scan the code, and each save hot reloads every paired phone over your '
          'local network.',
      'Or build Dartvel Preview once from source, and run any project in it '
          'without building the project for the device first.',
    ]),
    Objection(
      'Does it work on an iPhone?',
      'Yes, with one limit. CI pairs an iOS simulator, an Android emulator '
          'and Linux, macOS and Windows desktops, edits a file and checks the '
          'change runs. On a '
          'physical iPhone a debug build only starts from Xcode or '
          '`flutter run`, so launch it from there and it pairs. Dartvel '
          'Preview runs on Android and desktops and is not on an iPhone yet.',
    ),
    DVBox.wrapLine(<Widget>[
      GhostLink('See Dev Client and Preview', '/docs/dev-client'),
    ]),
  ],
);

/// DV.Updates on Shorebird's updater, with the web-server binary as the patch
/// source. The proof is the OTA updates workflow: dartvel updates release and
/// patch with --patch-source into a running binary, and the relaunched app
/// running the patch, with no Shorebird account. The section is Partial in
/// spec-status because iOS is not supported, and says so.
@DVFunctionalWidget()
Widget _otaUpdates(BuildContext context) => const Section(
  tint: true,
  children: <Widget>[
    Eyebrow('OVER-THE-AIR UPDATES'),
    Heading('Push a Dart fix to installed apps without waiting for store '
        'review.'),
    CodeBlock(<String>[
      '# shorebird.yaml: base_url: https://shop.example.com/updates',
      r'$ dartvel updates release --platform android --patch-source https://shop.example.com/updates',
      '# fix the bug, then',
      r'$ dartvel updates patch --platform android --patch-source https://shop.example.com/updates',
    ]),
    Bullets(<String>[
      'Your web-server binary serves the patches, so you need no Shorebird '
          'account. Dartvel Cloud can host them signed instead.',
      'DV.Updates.check(), apply() and rollback() let the app choose when a '
          'patch installs.',
      'Staged rollout, pinned versions and skipped versions are decided in '
          'one check.',
    ]),
    UpstreamCredit('shorebird', lead: 'DV.Updates runs on the'),
    Objection(
      'Is it finished?',
      'On Android, yes: CI releases an app, patches it into a running '
          'web-server binary and relaunches it into the patch. iOS is not '
          'supported yet.',
    ),
  ],
);

/// File routes and config routes in one router, and the parts real apps ask
/// for: a stack per tab, deep-link files, and a way in from GoRouter. Each
/// line is in spec-status's Routing record and the dartvel_example tests.
@DVFunctionalWidget()
Widget _routingProof(BuildContext context) => const Section(
  children: <Widget>[
    Eyebrow('ROUTING'),
    Heading('Get typed routes, tab stacks and deep links without rewriting '
        'your router.'),
    CodeBlock(<String>[
      '// lib/routes.dart, beside the pages in lib/pages',
      'final List<DVRouteNode> routes = <DVRouteNode>[',
      '  DVRoute(path: \'/settings\', builder: (context, state) =>',
      '      const SettingsScreen()),',
      '];',
      '',
      '// Or mount every Dartvel route into your own GoRouter',
      'GoRouter(routes: <RouteBase>[...yourRoutes, ...dartvelRoutes(at: \'/app\')]);',
    ]),
    Bullets(<String>[
      'A (tabs) folder keeps a stack per tab, and back pops inside the tab '
          'you are on.',
      'dartvel.deepLinks in pubspec.yaml writes assetlinks.json and '
          'apple-app-site-association for you.',
      'A redirect or a _guard.dart runs before the page shows, and an async '
          'check shows a pending view while it decides.',
    ]),
    Objection(
      'Do I have to move my screens into lib/pages?',
      'No. Declare them in lib/routes.dart, or mount your GoRoute list inside '
          'Dartvel\'s router with DVGoRoutes. Or keep your router: go_router, '
          'auto_route, Navigator 1.0 or 2.0, or a RouterConfig of your own.',
    ),
    DVBox.wrapLine(<Widget>[GhostLink('Read the routing docs', '/docs/routing')]),
  ],
);

@DVFunctionalWidget()
Widget _targets(BuildContext context) => Section(
  // The one band that stops the scroll.
  dark: true,
  children: <Widget>[
    const Eyebrow('BUILD TARGETS', onDark: true),
    const Heading('Eleven targets build today.', onDark: true),
    DVBox.wrapLine(<Widget>[
      // Named the way you type them after dartvel build, and checked against
      // docs/build-targets.md by platform_breadth_test.dart.
      for (final String target in const <String>[
        'web',
        'web-server',
        'android',
        'ios',
        'macos',
        'windows',
        'linux',
        'fireos',
        'tvos',
        'tizen',
        'sony-elinux',
      ])
        SiteChip(target, onDark: true),
    ], spacing: 8),
    const Eyebrow('WITH A DARTVEL CLOUD PLAN', onDark: true),
    DVBox.wrapLine(<Widget>[
      for (final String target in const <String>[
        'visionos',
        'horizon',
        'chrome-extension',
        'firefox-extension',
        'vscode',
        'telegram',
        'fuchsia',
        'mcu',
        // The terminal targets, together: each draws the app in a terminal.
        'linux-cli',
        'macos-cli',
        'windows-cli',
        'fuchsia-cli',
      ])
        SiteChip(target, onDark: true),
    ], spacing: 8),
    const Bullets(onDark: true, <String>[
      'Verified means the build ran and its output was inspected.',
      'webOS is in progress. The -cli targets draw your app in a terminal.',
      'The log dates each check, and most predate the move to Flutter '
          '$kFlutterFloor.',
    ]),
    const UpstreamCredits(
      onDark: true,
      ids: <String>[
        'tvos', 'tizen', 'elinux', 'webos',
      ],
    ),
    const Stats(onDark: true, <Figure>[
      Figure('11', 'targets that build'),
      Figure('1', 'target in progress'),
      Figure('$kPubPackages', 'packages on pub.dev'),
    ]),
    const ExternalLink('Check the build log for each target', kBuildTargetsUrl,
        onDark: true),
  ],
);

/// What an Expo developer looks for first, and where each one stands.
@DVFunctionalWidget()
Widget _expoComparison(BuildContext context) => const Section(
  tint: true,
  children: <Widget>[
    Eyebrow('COMING FROM EXPO'),
    Heading('Each of the three Expo services has an answer here, with limits.'),
    DVBox.grid(<Widget>[
      SiteCard(
        'Development builds',
        '`dartvel build <target> --profile development`, paired with '
            '`dartvel dev` by a QR code. CI pairs Android, the iOS simulator and '
            'the Linux, macOS and Windows desktops.',
      ),
      SiteCard(
        'Over-the-air updates',
        '`dartvel updates patch --patch-source` publishes into your own '
            'web-server binary, and Dartvel Cloud hosts signed patches. Proven '
            'on an Android emulator in CI; iOS is not supported yet, where Expo '
            'Update covers both.',
      ),
      SiteCard(
        'Cloud builds',
        'Dartvel Cloud builds web, web-server, Android and Linux apps on its '
            'own machines, and iOS, macOS and Apple TV simulator apps on Macs, '
            'on a paid plan. Signed iOS builds and store upload from Cloud are '
            'not open yet. Tizen, Sony eLinux and the extension targets are not '
            'built on Cloud yet.',
      ),
    ], columns: 3, spacing: 16),
    DVBox.wrapLine(<Widget>[
      ExternalLink('Expo Build', 'https://docs.expo.dev/build/introduction/'),
      ExternalLink('Expo Update', 'https://docs.expo.dev/eas-update/introduction/'),
      ExternalLink('What Expo renamed', 'https://docs.expo.dev/eas-to-expo/'),
    ], spacing: 20, crossAlign: .center),
  ],
);

/// Hosting is open on paid plans, from the price /cloud states. What Cloud
/// builds is said once, on the Expo cards above and on /cloud.
@DVFunctionalWidget()
Widget _cloudHosting(BuildContext context) => const Section(
  children: <Widget>[
    Eyebrow('DARTVEL CLOUD'),
    Heading('Host your web-server app without running a server.'),
    Bullets(<String>[
      'Upload a project or name a public GitHub repository. Cloud builds it '
          'and serves it at `<app>.cloud.dartvel.dev` over HTTPS, with no '
          'downtime on each deploy.',
      'Plans start at \$45 a month.',
    ]),
    Objection(
      'Do I have to use it?',
      'No. The same project builds with `dartvel build web-server` into one '
          'file you can run on your own server.',
    ),
    DVBox.wrapLine(<Widget>[GhostLink('See Dartvel Cloud', '/cloud')]),
  ],
);

@DVFunctionalWidget()
Widget _honest(BuildContext context) => const Section(
  tint: true,
  children: <Widget>[
    Eyebrow('STATUS'),
    Heading('$kSpecShipped spec sections ship today.'),
    DVBox.wrapLine(<Widget>[
      Stat('$kSpecShipped', 'sections shipped'),
      Stat('$kSpecPartial', 'sections partial'),
      Stat('$kSpecDesigned', 'sections designed'),
      Stat(kDartvelVersion, 'current version'),
    ], spacing: 14),
    Bullets(<String>[
      'Every partial section names what is missing.',
      'A CI check fails when a shipped section cites evidence that is gone.',
    ]),
    Objection(
      'Is it production-ready?',
      'Parts of it. Check the section you need before you depend on it.',
    ),
    DVBox.wrapLine(<Widget>[
      PrimaryLink('Check what works today', '/features'),
      ExternalLink('Read spec-status.json', kSpecStatusUrl),
    ], spacing: 20, crossAlign: .center),
  ],
);

@DVFunctionalWidget()
Widget _startNow(BuildContext context) => const Section(
  children: <Widget>[
    Eyebrow('START'),
    Heading('Install Dartvel, then create an app in two commands.'),
    CodeBlock(<String>[
      '# Linux',
      'brew install Danroyal001/dartvel_dev/dartvel_dev',
      '# macOS, Windows, or any machine with Dart $kDartFloor',
      'dart pub global activate dartvel_cli',
      '# then, anywhere',
      'dartvel create shop',
      'cd shop && dartvel dev',
    ]),
    Objection(
      'What do I need installed?',
      'The Linux CLI from brew is one binary and needs no Dart. The pub route '
          'needs Dart $kDartFloor, which comes with Flutter $kFlutterFloor. '
          'Building an app needs Flutter $kFlutterFloor or newer.',
    ),
    Objection(
      'Will I be locked in?',
      'Your pages are Flutter widgets, your backend is a file on your own '
          'server, and your patches can come from your own host. Dartvel is '
          'under the Functional Source License: you can fork it for anything '
          'except a competing product, and each release becomes MIT two '
          'years after it ships.',
    ),
    // In a row, as the other buttons are: directly in the section's column
    // it stretched to the full width of the page.
    DVBox.wrapLine(<Widget>[PrimaryLink('Create your first app', '/docs')]),
  ],
);
