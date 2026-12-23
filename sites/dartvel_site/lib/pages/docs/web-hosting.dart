import 'package:flutter/material.dart';

import '../../components/docs_cli_reference.dart';
import '../../components/site.dart';
import '../../dartvel_client/dartvel_client.dart';

@DVPage(
  title: 'Host a Dartvel web build on Apache or LiteSpeed',
  description: 'dartvel build web writes static files you can upload to any '
      'shared host, and the .htaccess it writes makes deep links and '
      'caching work on Apache or LiteSpeed.',
  showAppBar: false,
)
@pragma('vm:entry-point')
Widget _docsWebHostingPage(BuildContext context) => const DocsArticle(
      page: DVRoutes.docswebhosting,
      lead: <String>[
        '`dartvel build web` writes static files you can upload to any shared '
            'host.',
        'On Apache or LiteSpeed, the .htaccess it writes makes deep links and '
            'caching work.',
      ],
      sections: <DocsSection>[
        DocsSection(
          id: 'build',
          title: 'Build the site',
          children: <Widget>[
            DocsShell(<String>['dartvel build web']),
            DocsText('Upload the contents of build/web to your web root.'),
          ],
        ),
        DocsSection(
          id: 'output',
          title: 'What the build writes',
          children: <Widget>[
            DocsTable(columns: <String>[
              'File',
              'For',
            ], rows: <List<String>>[
              <String>['index.html', 'The app shell, with the title, '
                  'description, Open Graph tags and splash'],
              <String>['<route>/index.html', 'One page per route, so a deep '
                  'link and a crawler get real HTML'],
              <String>['manifest.json, icons/', 'The installable PWA'],
              <String>['flutter_service_worker.js', 'Offline caching, '
                  'replaced by Dartvel\'s worker'],
              <String>['offline/index.html, 404/index.html', 'The not-found '
                  'and offline pages, which are routes of your app'],
              <String>['404.html', 'The not-found page again, for the hosts '
                  'that look for that name'],
              <String>['sitemap.xml, robots.txt', 'Search engines, when '
                  'seo.siteUrl is set'],
              <String>['.htaccess', 'Apache and LiteSpeed rules: routes, '
                  'caching and security headers'],
              <String>['_headers', 'The same security headers for Netlify '
                  'and Cloudflare Pages'],
            ]),
            DocsShell(<String>[
              '# pubspec.yaml',
              'dartvel:',
              '  seo:',
              '    siteUrl: https://example.com',
            ]),
            Bullets(<String>[
              'Routes with parameters get pages for the paths your models list.',
              'Set pwa.enabled: false to leave out the manifest and worker.',
            ]),
          ],
        ),
        DocsSection(
          id: 'htaccess',
          title: 'The .htaccess for Apache and LiteSpeed',
          children: <Widget>[
            DocsText('This is the file the build writes. LiteSpeed reads the '
                'same rules.'),
            CodeBlock(kApacheConfig),
            Bullets(<String>[
              'Existing files are served as they are. Every other path loads '
                  'the app, which routes it.',
              'index.html, main.dart.js and the service worker are checked '
                  'with the server on every visit, so a new upload reaches '
                  'returning visitors.',
              'Every response gets X-Content-Type-Options, X-Frame-Options '
                  '(SAMEORIGIN) and a Referrer-Policy, the same headers the '
                  'Dartvel server sends. A header your host already sets is '
                  'kept.',
              'Put your own web/.htaccess or web/_headers in the project and '
                  'the build copies yours instead.',
              'The build rewrites its own .htaccess every time, so fixes to '
                  'the rules reach you. Delete the first line of the copy in '
                  'build/web and later builds leave your edits alone.',
            ]),
          ],
        ),
        DocsSection(
          id: 'pwa',
          title: 'Install it as an app, and use it offline',
          children: <Widget>[
            Bullets(<String>[
              '`dartvel build web` writes the manifest, icons from web/icon.png, '
                  'and a service worker. A page the worker cannot reach opens '
                  '/offline, a page of your app that says where you were.',
              'A change sent while offline is queued in the browser and sent in '
                  'order when the network is back. CI checks this in Chrome on '
                  'every push.',
              'The install prompt reports what the visitor chose, and can be '
                  'offered again after a No.',
            ]),
            DocsStatus('PWA'),
          ],
        ),
        DocsSection(
          id: 'other-hosts',
          title: 'Other static hosts',
          children: <Widget>[
            Bullets(<String>[
              'Any host works if it serves index.html for paths with no file.',
              '`dartvel deploy --target web --provider netlify` runs the provider\'s '
                  'own CLI. firebase-hosting, vercel and cloudflare work the same way.',
            ]),
          ],
        ),
        DocsSection(
          id: 'first-frame',
          title: 'The page before the app loads',
          children: <Widget>[
            DocsText('Every page arrives as a real document. You can read it, '
                'select text, search it with Ctrl+F, Tab through its links, '
                'fields and buttons, and a screen reader reads it, while the '
                'app is still loading. With JavaScript off it is the page.'),
            Bullets(<String>[
              'It is drawn in your app\'s theme, light and dark. The build '
                  'runs your app in a browser and reads its colours, its '
                  'fonts and its type scale, so there is nothing to set.',
              'It is laid out the way your app lays the page out: the same '
                  'rows, the same side column beside the content, the same '
                  'spacing and text sizes. A side column your app hides on a '
                  'phone folds into a menu there.',
              'The splash does not cover it. A thin loading bar along the '
                  'top shows the app is still on its way.',
              'When the app has drawn the same page, it takes over in place. '
                  'The paragraph you were reading stays where it was, the '
                  'field you were in keeps its text and the cursor, and a '
                  'button you pressed while it loaded is pressed again.',
              'If you are selecting text, the app waits until you let go.',
            ]),
            DocsText('The web and web-server targets send the same document: '
                'one function renders it, at build time for web and on each '
                'request for web-server. There is nothing to add to a page.'),
            DocsNote('Limits',
                'The layout comes from what the build saw at 1280 and 390 '
                'pixels wide. At other widths, and on a page whose content '
                'changed after the build, the document can differ a little '
                'from the app, and some text moves when the app takes over. '
                'Text in a font the app downloads at run time, rather than '
                'one it bundles, shows in a system font until then.'),
          ],
        ),
        DocsSection(
          id: 'find-in-page',
          title: 'Find text with Ctrl+F',
          children: <Widget>[
            DocsText('Ctrl+F (Cmd+F on a Mac), and Find in page from a phone '
                'browser\'s menu, find text on a Dartvel web page. The page '
                'scrolls to the paragraph that matched and highlights it.'),
            DocsText('Flutter draws the page\'s words on a canvas, and the '
                'browser searches the document. So every page keeps a copy of '
                'its text in the document where the browser can search it:'),
            Bullets(<String>[
              'Until the app takes over, that text is the page on screen, '
                  'and the browser finds it as on any page. When the app '
                  'takes over, each paragraph is marked hidden="until-found", '
                  'which the browser searches and does not draw.',
              'When a match lands in a paragraph, the browser fires '
                  'beforematch. Dartvel scrolls the Flutter page to that '
                  'paragraph, highlights it, and hides the copy again.',
              'After you navigate, or when the page\'s content changes, the '
                  'copy is rewritten from what the page has drawn. Find and '
                  'printing follow the page on screen.',
              'There is nothing to add to a page. @DVPage(findable: false) '
                  'keeps a page\'s text out of the document.',
            ]),
            DocsText('A browser match names the paragraph and not the word, so '
                'the page scrolls to the paragraph. It works in Chrome, Edge '
                'and other Chromium browsers, and in Firefox 139 and later. '
                'Safari has not been checked yet. A browser without '
                'until-found finds nothing on the page, as before.'),
            DocsText('Esc closes the find bar from the page as well as from '
                'the bar. A page answers Esc only when it has something open '
                'to close, such as a dialog, a menu or the text selection '
                'menu. Otherwise the key goes to the browser.'),
            DocsText('A list builds only the rows near the screen, so text in '
                'a row that has not been built yet is not found.'),
            DocsNote('Planned',
                'An in-app find bar in the page shell, for native builds and '
                'for browsers without until-found. Generated record tables '
                'that register the rows they have not built, so a match in a '
                'row off screen is found too. Neither is built yet.'),
            ExternalLink('Read the find in page proposal',
                kFindInPageProposalUrl),
          ],
        ),
        DocsSection(
          id: 'heading-links',
          title: 'Link to a heading',
          children: <Widget>[
            DocsText('An address ending in #heading-id opens the page at that '
                'heading, on the web and in a native app, as it does on any '
                'other web page. Flutter ignores the part after #, so a '
                'Dartvel page does this itself.'),
            Bullets(<String>[
              'Every heading gets an id from its words: lower case, '
                  'punctuation dropped, spaces as hyphens. "Find text with '
                  'Ctrl+F" is #find-text-with-ctrlf.',
              'A heading that repeats an earlier one is numbered from 2: the '
                  'second "Setup" is #setup-2.',
              'Headings are the text a page marks with semanticHeading(n). '
                  'There is nothing to add to a page.',
              'A page that loads its content later still opens at the '
                  'heading: Dartvel looks for it again as the page draws.',
            ]),
            DocsText('Try it: this button goes to '
                '/docs/web-hosting#find-text-with-ctrlf.'),
            GhostLink('Go to "Find text with Ctrl+F"',
                '/docs/web-hosting#find-text-with-ctrlf'),
          ],
        ),
      ],
    );
