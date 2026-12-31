import 'package:material_ui/material_ui.dart';

import '../../components/site.dart';
import '../../dartvel_client/dartvel_client.dart';

// SSR-first rendering. The behaviour is on by default for every web and
// web-server build; the facts here come from README.md, CHANGELOG.md and
// docs/web-performance.md, and every class named below exists in
// packages/dartvel_flutter or packages/dartvel_core.
@DVPage(
  title: 'SSR-first rendering',
  description: 'Every page is a real document from the first frame, and Flutter takes over in place.',
  showAppBar: false,
)
@pragma('vm:entry-point')
Widget _docsSsrFirstPage(BuildContext context) => const DocsArticle(
  page: DVRoutes.docsssrfirst,
  lead: <String>[
    'Every web page is a real document from the first paint, laid out the '
        'way your app draws it. Flutter takes over in place when its first '
        'frame is ready.',
    'It is on by default. This page says what a visitor gets, what to '
        'write so a page captures well, and what it costs at build time.',
  ],
  sections: <DocsSection>[
    DocsSection(
      id: 'visitor',
      title: 'What a visitor sees',
      children: <Widget>[
        Bullets(<String>[
          'The page itself, from the first round trip: your text, links, '
              'fields, colours, fonts, images and surfaces, in light or '
              'dark. There is no splash and no loading shell in front of '
              'it.',
          'It is a real document. Text can be selected and searched with '
              'Ctrl+F, Tab reaches the links and fields in order, and a '
              'screen reader reads it. A link is a normal link, and a '
              'link to another site opens in a new tab.',
          'When the app has drawn its first screen it takes over in '
              'place, with no flash and no jump. A reader who had scrolled '
              'the document keeps their place.',
        ]),
        DocsText(
          'With SSR-first off, a visitor sees the splash (your logo, '
          'a Loading line and a loading bar) until the app has drawn. '
          'See Static web hosting for the splash settings.',
        ),
        GhostLink('Static web hosting', '/docs/web-hosting'),
      ],
    ),
    DocsSection(
      id: 'how',
      title: 'How it works',
      children: <Widget>[
        Bullets(<String>[
          'The build opens each public route of your app in Chrome and '
              'records what the app painted at each width, in light and '
              'dark. Each width is also read on a screen a quarter '
              'taller, so a section as tall as the screen fits any screen '
              'height.',
          'The document keeps its own text, links and fields. They are '
              'placed at the boxes the app painted, in the app\'s fonts '
              'and colours, over a layer that draws surfaces, borders, '
              'shadows, images and icons. Between two captured widths '
              'each box moves in a straight line.',
          'Only what your app scrolls scrolls. A header, a bottom bar or a '
              'side rail that your layout keeps outside the page area stays '
              'fixed, and the page scrolls under it and ends above the bar, '
              'as in the app. The page is still the document, so search, '
              'selection, Tab and links to a section work as usual.',
          '`web` and `web-server` share one render path. A `web` build '
              'writes the pages at build time. A `web-server` build keeps '
              'the capture and renders each request through the same '
              'function, with the request\'s own data.',
        ]),
        DocsText(
          'It applies on a screen with scripting, before the '
          'handover, in a browser that reads nested CSS. Print, a '
          'browser with no script and an older browser get the plain '
          'reading column of the same document.',
        ),
      ],
    ),
    DocsSection(
      id: 'handover',
      title: 'What carries over at the handover',
      children: <Widget>[
        Bullets(<String>[
          'A field can be typed in before the app has loaded. What was '
              'typed, the caret or selection and the focus move into the '
              'app\'s field of the same name, and typing does not lose a '
              'letter.',
          'A form the app builds a few frames after its first frame, such '
              'as a sign-in form shown after the session check, is waited '
              'for, for at most 6 seconds. With nothing typed, nothing '
              'waits.',
          'A button pressed early shows it is busy. The press is made on '
              'the app\'s button of the same name once the app is there. A '
              'link pressed early is a normal navigation to that page. A key '
              'pressed early, such as an arrow key on a photo, is pressed in '
              'the app once it is there, in order. Typing in a field, Tab and a '
              'key that scrolled the page are left to the page.',
          'Nothing pressed during the 200 ms fade is dropped. A text '
              'selection in progress holds the handover until it ends, for '
              'at most 10 seconds.',
        ]),
      ],
    ),
    DocsSection(
      id: 'write',
      title: 'What to write so the page captures well',
      children: <Widget>[
        DocsText(
          'Most pages need nothing. The capture reads what Flutter '
          'painted, so ordinary Dartvel widgets are already in the '
          'first paint. These cases need one of the following.',
        ),
        DocsTable(
          columns: <String>['You have', 'Write'],
          rows: <List<String>>[
            <String>[
              'A sentence with several links in it',
              'DVWidgetSpan in place of WidgetSpan. The sentence is one '
                  'paragraph and each link is read in its place, so search '
                  'and selection run across the links.',
            ],
            <String>[
              'A glow or a radial gradient behind a section',
              'DVRadialGradient, or DVGradientPainter for gradients '
                  'stacked over a box. A custom painter or a shader is '
                  'code the build cannot read.',
            ],
            <String>[
              'Text filled with a gradient',
              'DVGradientSpan inside a DVGradientText. The document draws '
                  'it as the document\'s own text, still selectable and '
                  'findable.',
            ],
            <String>[
              'A painter that fills a shape, such as a logo drawn as a path',
              'DVDescribedShape.describeShape, which returns the outline '
                  'as a DVShape beside the gradients DVDescribedPainter '
                  'describes.',
            ],
            <String>[
              'Text that changes by request, such as a date or today\'s menu',
              'Mark the widget with `.pageSlot(\'name\')` and answer '
                  '`DVPageData.slots({\'name\': ...})` from '
                  'lib/backend/page_data/index.dart. The binary serves the '
                  'captured page with each request\'s own text in the slot.',
            ],
            <String>[
              'A page whose content comes from your data',
              'Export dartvelRoutePageData from '
                  'lib/backend/page_data/index.dart and return a DVPageData '
                  'with a document of headings, paragraphs and links.',
            ],
            <String>[
              'A page that draws from your data (names, rooms, prices)',
              'The build captures with no backend, so put sample answers '
                  'for the calls the page makes in capture/answers.json. '
                  'The page is captured with its rows. The web-server '
                  'binary reads the same GET calls again as each visitor '
                  '(their host and cookies) and serves the page with their '
                  'own values, one row per item. Answers are kept as their '
                  'Cache-Control says; a slow call, or a value it cannot '
                  'line up, leaves the sample out instead.',
            ],
            <String>[
              'A page behind sign-in',
              'The web-server build opens it signed in as a stand-in '
                  'person, Sample Person, and the binary puts each '
                  'visitor\'s own name, email and data in their place, so '
                  'a signed-in reader gets the real page with its links. '
                  'Nobody is ever shown the stand-in or another visitor, and '
                  'the page is sent private, no-store. Answer the page\'s '
                  'calls in capture/answers.json, and add GET '
                  '/api/auth/session there for your own fixture person. A '
                  'page the stand-in cannot open gets the app shell: your '
                  'signed-in pages as links, its title and its description.',
            ],
            <String>[
              'A list whose length changes by request',
              'Mark it with .pageRows(\'name\') (or .pageRow on each row) '
                  'and answer DVPageData.rows({\'name\': [...]}). A module '
                  'slot\'s cards are rows already.',
            ],
            <String>[
              'Work that changes what a page shows before its text changes',
              'DVCaptureHold.begin() before it and release() after. The '
                  'capture waits. The consent banner holds it until the '
                  'stored answer has been read.',
            ],
          ],
        ),
        Bullets(<String>[
          'A link or button whose name is not the words it paints (a '
              'link named "Browse every recipe" that paints "Recipes") '
              'carries the painted words as its own text, so Ctrl+F finds '
              'what is on screen and a screen reader still hears the '
              'name.',
          'A document that only repeats words the captured page already '
              'has is served as the captured page, under the data\'s title '
              'and description. A document with anything more is the '
              'request\'s own and is served as written.',
        ]),
      ],
    ),
    DocsSection(
      id: 'settings',
      title: 'Settings and the off switch',
      children: <Widget>[
        DocsShell(<String>[
          '# pubspec.yaml',
          'dartvel:',
          '  web:',
          '    ssrFirst: true      # the default',
          '    # ssrFirst: false   # the splash until the first frame',
          '    # ssrFirst:',
          '    #   widths: [360, 390, 768, 1024, 1366, 1920]',
        ]),
        Bullets(<String>[
          '`widths` takes whole widths from 200 to 4000. The default is 360, '
              '390, 768, 1024, 1366 and 1920. More widths follow your '
              'layout more closely and cost build time.',
          '`ssrFirst: {enabled: false}` also turns it off.',
          'To turn it off on a running server without a rebuild, set '
              '`DARTVEL_OFF=ssr-first` in the server\'s environment and '
              'restart the binary. Pages are then served as an '
              '`ssrFirst: false` build serves them.',
        ]),
      ],
    ),
    DocsSection(
      id: 'cost',
      title: 'What it costs at build time',
      children: <Widget>[
        Bullets(<String>[
          'The build records a layout capture for every route, which adds '
              'to the capture time. The changelog gives no single figure '
              'for it, because it depends on the number of routes and '
              'widths.',
          'Link-preview cards, drawn in the same capture, took about 2.5 '
              'seconds a route on dartvel.dev: 161 to 178 seconds of '
              '1,238 to 1,270 seconds of route time over 69 routes, '
              'about 30 seconds of a 230-second capture stage. A page '
              'whose capture is reused costs nothing.',
          'Waiting for the app to settle, and taking each picture from '
              'inside the page, made the capture about 45% faster with '
              'byte-identical output.',
        ]),
      ],
    ),
    DocsSection(
      id: 'measured',
      title: 'What it was measured to do',
      children: <Widget>[
        DocsText(
          'On sigmadev.digital, in headless Chrome as a 390 px '
          'phone with a 4x slower CPU on DevTools Fast 3G, the live '
          'site showed readable, clickable text on its home page after '
          '31.2 to 32.6 seconds and 2,911 KB, at the app\'s first '
          'frame. The same binary behind a proxy that rewrote each '
          'page into what SSR-first writes did it after 1.0 to 1.3 '
          'seconds and 8 KB. The app\'s own first frame came at about '
          'the same time in both.',
        ),
        DocsText(
          'The handover was measured by comparing the document '
          'with the app\'s first frame. On the home page at 390 px in '
          'light mode, the median distance between the same text in '
          'the two went from 34 px to 1 px after the document was laid '
          'out the way the app draws the page.',
        ),
        ExternalLink(
          'Read the measurements in web-performance.md',
          kWebPerformanceUrl,
        ),
      ],
    ),
    DocsSection(
      id: 'time-of-day',
      title: 'The time of day',
      children: <Widget>[
        DocsText(
          'The document is captured once, when the site is built. A page '
          'that reads the clock directly serves the hour of the build: a '
          'phone mock-up captured at 21:40 shows a night screen to a '
          'visitor at noon, then changes when the app takes over.',
        ),
        Bullets(<String>[
          'Read the time through DVClock. DVClock.now() is one fixed '
              'instant in the capture and in the frame the app takes over '
              'in, so the document and the app agree. After the handover '
              'it is the real time.',
          'DVClockBuilder(tick: const Duration(minutes: 1), builder: ...) '
              'rebuilds when the clock goes live and on every tick, on the '
              'minute.',
          'Use it for what changes in place, such as digits or a date. '
              'Take a look that depends on the hour, such as a night '
              'wallpaper, from the theme or the page\'s data. If it came '
              'from the clock, it would change in front of the visitor.',
          'Two builds of the same code capture the same page, so a build '
              'diffs cleanly against the live site.',
        ]),
      ],
    ),
    DocsSection(
      id: 'limits',
      title: 'Limits',
      children: <Widget>[
        Bullets(<String>[
          'A custom painter, a shader or a blur is code the build cannot '
              'read, so it appears only when the app takes over, unless '
              'it is one of the described forms above.',
          'A parameterised route such as /r/:slug has no capture of its '
              'own. The web-server build works out, from every page it '
              'did capture, the font, size, weight and colours the app '
              'gives each heading level, paragraph, list item and link, '
              'and lays the data document out in that.',
          'A click on the server-rendered page before the app has taken '
              'over is not counted by interaction analytics.',
          'For Studio, PARITY.md records that first-frame parity for '
              'every flow is unverified.',
        ]),
        GhostLink('Interaction analytics', '/docs/analytics'),
      ],
    ),
  ],
);
