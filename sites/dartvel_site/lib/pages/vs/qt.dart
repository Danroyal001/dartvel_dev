import 'package:material_ui/material_ui.dart';

import '../../dartvel_client/dartvel_client.dart';

@DVPage(
  title: 'Dartvel vs Qt',
  description:
      'Dartvel vs Qt: phones, desktops, TVs and embedded Linux from '
      'one Dart codebase, with a backend, an admin and no per-seat licence.',
  showAppBar: false,
  sitemap: DVPageSitemap(
    priority: 0.8,
    changeFrequency: DVSitemapChangeFrequency.monthly,
  ),
)
@pragma('vm:entry-point')
Widget _vsQtPage(BuildContext context) => const SiteScroll(<Widget>[
  Section(
    grain: true,
    children: <Widget>[
      Eyebrow('DARTVEL VS QT'),
      Heading(
        'Phones, desktops and embedded Linux, with the server included.',
        level: 1,
      ),
      Body(
        'Qt is the long-standing toolkit for software on desktops, '
        'embedded Linux and microcontrollers, public since 1995. Its '
        'docs cover Boot to Qt for embedded Linux, Qt for MCUs and Qt '
        'for WebAssembly. The costs are the ones you plan for: C++ (or '
        'Python, through Qt for Python), QML as a second language, a '
        'licence to read before a commercial product ships, and a '
        'backend written somewhere else. Qt HTTP Server embeds REST '
        'endpoints in an app, for local connections or a trusted '
        'network by its own docs.',
      ),
      Bullets(<String>[
        'One Dart codebase for Android, iOS, macOS, Windows, Linux, '
            'the web, Samsung TVs, Apple TV and Sony embedded Linux. An '
            'Android build lists itself on Android TV. LG webOS is in '
            'progress, and a Linux terminal build is partly built.',
        'Each embedded and TV target is driven by a dedicated Flutter '
            'embedder, the vendor\'s own for Samsung and Sony and a '
            'community one for Apple TV, pinned in a fork so it tracks '
            'the Flutter version Dartvel ships with.',
        'The backend comes with the framework instead of arriving as a '
            'separate product.',
      ]),
      CodeBlock(<String>[
        'dartvel build linux        # Linux desktop',
        'dartvel build tizen        # Samsung TVs',
        'dartvel build tvos         # Apple TV',
        'dartvel build sony-elinux  # embedded Linux',
      ]),
      UpstreamCredits(ids: <String>['tizen', 'elinux', 'tvos', 'flt']),
    ],
  ),
  Section(
    tint: true,
    children: <Widget>[
      Eyebrow('SIDE BY SIDE'),
      Heading('The trade, in plain terms.'),
      DocsTable(
        columns: <String>['', 'Qt', 'Dartvel'],
        rows: <List<String>>[
          <String>[
            'Language',
            'C++, and QML for the UI',
            'Dart, front and back',
          ],
          <String>[
            'Licence',
            'GPL or LGPLv3, or a commercial subscription; devices can also need distribution licences',
            'Functional Source License; each release becomes MIT two years after it ships',
          ],
          <String>[
            'Desktop',
            'Windows, macOS and Linux, through its own platform plugins',
            'Flutter on Windows, macOS and Linux',
          ],
          <String>['Mobile', 'Android and iOS', 'Android and iOS'],
          <String>[
            'Embedded and TV',
            'Boot to Qt for embedded Linux, and the eglfs and linuxfb platform plugins',
            'Dedicated embedders, forked and pinned. See the status table',
          ],
          <String>[
            'Microcontrollers',
            'Qt for MCUs',
            'A paid `mcu` target compiles pages built only from Dartvel primitives to C that draws with LVGL, and writes an ESP-IDF project',
          ],
          <String>[
            'Web',
            'Qt for WebAssembly',
            'A first-class target, with prerendered HTML and a sitemap',
          ],
          <String>[
            'Backend',
            'Qt HTTP Server (for local connections or a trusted network, by Qt\'s own docs) and Qt WebSockets embed endpoints in an app; Qt gRPC and Qt SQL as clients; no full-stack server framework',
            'Functions, models, auth, queues, mail, an admin',
          ],
          <String>[
            'Tooling',
            'Qt Creator, Qt Design Studio, CMake',
            'One dartvel command: dev, build, deploy, test',
          ],
          <String>[
            'Terminal',
            'No terminal plugin in the list of Qt platform plugins',
            'Partly built, and a paid target. `dartvel build linux-cli` still stops at the toolchain check, because the renderer is not built',
          ],
        ],
      ),
    ],
  ),
  Section(
    children: <Widget>[
      Eyebrow('STATUS'),
      Heading('Which targets are proven, and which are not.'),
      Body(
        'Qt has been public since 1995. Some of '
        'these targets are verified on a runner with the artifact '
        'inspected, and some are blocked on a vendor toolchain that '
        'is behind the Dart version Dartvel needs. Every one of them '
        'is written down with what was run and what came out, so you '
        'can check the claim before you make a decision on it.',
      ),
      DVBox.wrapLine(<Widget>[
        PrimaryLink('Build target status', '/docs/building'),
        GhostLink('What ships today', '/features'),
      ], spacing: 12),
    ],
  ),
  Section(
    tint: true,
    children: <Widget>[
      Eyebrow('HONESTLY'),
      Heading('Where Qt is ahead today.'),
      Bullets(<String>[
        'Qt has been public since 1995, and its own docs cover Boot to Qt, '
            'Qt for MCUs and Qt for WebAssembly. Dartvel has no such '
            'history.',
        'C++ where you need C++, and hardware with no Flutter embedder '
            'at all. Qt for MCUs targets microcontrollers with a '
            'lightweight graphics framework, and the `mcu` target here '
            'is paid and takes only pages built from Dartvel primitives.',
        'Qt Creator and Qt Design Studio, its own editor and design '
            'tool.',
        'Several of the embedded and TV targets here are honestly '
            'recorded as unproven or blocked.',
      ]),
      VersusFair(
        'If you are shipping a medical device or a car, Qt is '
        'probably still the answer. The case for Dartvel is a team '
        'that wants one codebase across phones, desktops, the web and '
        'a screen on a wall, in a language a web developer already '
        'reads, with the server in the same repository.',
      ),
      VersusChecked(
        'Qt modules',
        'https://doc.qt.io/qt-6/qtmodules.html',
        '2026-12-10',
      ),
      VersusChecked(
        'Qt platform plugins',
        'https://doc.qt.io/qt-6/qpa.html',
        '2026-12-10',
      ),
      VersusChecked(
        'Qt history',
        'https://wiki.qt.io/Qt_History',
        '2026-12-10',
      ),
      VersusChecked(
        'Qt licensing',
        'https://www.qt.io/faq/qt-commercial-licensing',
        '2026-12-10',
      ),
    ],
  ),
  Section(children: <Widget>[VersusMore(current: '/vs/qt')]),
], spacing: 0);
