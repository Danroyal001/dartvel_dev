import 'package:material_ui/material_ui.dart';

import '../../dartvel_client/dartvel_client.dart';

@DVPage(
  title: 'Dartvel routing: file pages, links and layouts',
  description: 'Add a page by adding a file, and its URL comes from where the '
      'file lives. Link through a typed DVRoutes target, so a moved '
      'page is a compile error.',
  showAppBar: false,
)
@pragma('vm:entry-point')
Widget _docsRoutingPage(BuildContext context) => const DocsArticle(
      page: DVRoutes.docsrouting,
      lead: <String>[
        'Add a page by adding a file. Its URL comes from where the file lives.',
        'Link to it through a typed DVRoutes target, so a moved page is a '
            'compile error.',
      ],
      sections: <DocsSection>[
        DocsSection(
          id: 'file-pages',
          title: 'Add a page with a file',
          children: <Widget>[
            DocsCode('routing-file-page'),
            DocsTable(columns: <String>[
              'File',
              'URL',
            ], rows: <List<String>>[
              <String>['lib/pages/index.dart', '/'],
              <String>['lib/pages/about.dart', '/about'],
              <String>['lib/pages/blog/index.dart', '/blog'],
              <String>['lib/pages/blog/[id].dart', '/blog/:id'],
              <String>['lib/pages/(marketing)/pricing.dart', '/pricing'],
            ]),
            Bullets(<String>[
              'A folder in parentheses groups files without adding to the URL.',
              'A file is a page when it has @DVPage or ends in .page.dart.',
              'Two files that resolve to one URL stop the build.',
            ]),
          ],
        ),
        DocsSection(
          id: 'config-routes',
          title: 'Or declare routes in a file, if you prefer',
          children: <Widget>[
            DocsText('A file under lib/pages is the short way. A route can '
                'also be declared in code, in lib/routes.dart, which suits a '
                'screen that is not a page of its own, a path built from '
                'something else, or a codebase that already keeps its routes '
                'in one place.'),
            DocsCode('routing-config'),
            Bullets(<String>[
              '`dartvel routes` reads the file, so each route gets a typed '
                  'DVRoutes target beside the pages\' own. One router, one '
                  'DVRoutes, whichever way a route was declared.',
              'DVRoute nests through routes:. A nested path joins its '
                  'parent\'s, so :person under /roasters is '
                  '/roasters/:person.',
              'DVShellRoute and DVStatefulShellRoute wrap children in shared '
                  'chrome, and take a redirect that may be async, so a '
                  'session check shows the pending view and never a blank '
                  'screen.',
              'DVRoute is a screen, DVShellRoute wraps its children in a '
                  'frame, and DVStatefulShellRoute keeps a stack per branch. '
                  'DVGoRoutes mounts a GoRoute list you already have.',
              'dartvel.routes in pubspec.yaml points at another file. A route '
                  'the reader cannot parse stops the build with DV-ROUTE-003. '
                  'It is not skipped: a skipped route still runs, with no '
                  'typed target and no page on the web.',
            ]),
          ],
        ),
        DocsSection(
          id: 'page-body',
          title: 'Write logic in a page body',
          children: <Widget>[
            DocsText('A page function can have a block body, with signals and '
                'local variables before it returns its widgets.'),
            DocsCode('pages-block-body'),
            Bullets(<String>[
              'The function stays private. Generation writes the public page '
                  'and its route.',
              'Helpers declared in the page\'s own file still resolve after '
                  'generation moves the body.',
            ]),
          ],
        ),
        DocsSection(
          id: 'params',
          title: 'Read route and query parameters',
          children: <Widget>[
            DocsText('Name a file or folder [id] and read the value from '
                'context.dvParams. Query strings are in context.dvQuery.'),
            DocsCode('routing-params'),
          ],
        ),
        DocsSection(
          id: 'typed-navigation',
          title: 'Navigate with typed DVRoutes targets',
          children: <Widget>[
            DocsText('Generation writes a DVRoutes class with one target per '
                'page. A page with parameters is a function.'),
            DocsShell(<String>[
              'DVRoutes.index               // /',
              'DVRoutes.about               // /about',
              "DVRoutes.blog(id: '42')      // /blog/42",
            ]),
            DocsCode('routing-navigate'),
            Bullets(<String>[
              'context.navigateToPage(target) goes there now.',
              'DV.Navigation.to(target) returns a callback for onTap.',
              'DV.Navigation.onBack(handler) lets Back close a drawer or sheet first; '
                  'it returns the call that removes the handler.',
              'target.withQuery(...) adds a query and stays a route. '
                  '/sign-in?from=/account is two generated targets in one '
                  'call, so either page moving is a compile error. Values '
                  'are encoded.',
              'DV.Navigation also has push, back, canGoBack and currentPath.',
            ]),
          ],
        ),
        DocsSection(
          id: 'links',
          title: 'Link with DVNavLink',
          children: <Widget>[
            DocsCode('routing-navlink'),
            Bullets(<String>[
              'Tab, Enter and middle-click behave like a web link, and the '
                  'pointer shows the hand over its text too.',
              'The target page starts loading after 300 ms on screen, once the '
                  'page has stopped scrolling, one link at a time.',
              'On the web nothing preloads before the page itself is showing, '
                  'so links never compete with the first screen.',
              'Every link previews by default, with nothing to set up: a '
                  'pointer resting on it for 900 ms, a keyboard focus, or a '
                  'long press on a phone shows a card of where it goes.',
              'A link to one of your pages shows a live preview of the page. '
                  'A link to another site shows that site\'s title, '
                  'description, icon and picture. A file, an email address '
                  'or a phone number shows what it is and where it goes.',
            ]),
            DocsSubheading('Choose when it preloads and previews'),
            DocsCode('routing-navlink-options'),
            Bullets(<String>[
              'DVLinkPreload: none, hover, visible (the default) or immediate.',
              'DVLinkPreview: auto (the default), none (the only way to turn '
                  'it off), or widget(child).',
              'Every link has a preview. A link to /orders/9 previews '
                  '/orders/:id with id = 9.',
              'A page behind a guard previews only its title and that it '
                  'needs signing in. The page itself is never built on a '
                  'hover, so nothing the guard protects is shown.',
              'Tap or scroll outside a preview to close it. Back closes the '
                  'preview before leaving the page.',
              'DVNavLink.external opens another site and never preloads. On a '
                  'phone it opens the browser (or the dialer for tel:, the mail '
                  'app for mailto:).',
              'Its card comes from your own server: a web-server build reads '
                  'the other page at /_dartvel/link-preview (http and https '
                  'only, never an address inside your network, 5 seconds, '
                  'at most 512 KB, cached for a day) and serves its picture '
                  'from your own address, so your page\'s security policy '
                  'stays as it is. A plain web build has no server, so the '
                  'card shows the address.',
              'target: DVLinkTarget.sameTab or DVLinkTarget.newTab says where a '
                  'link opens when followed normally; the default keeps routes '
                  'and hosts of dartvel.hosts in the same tab. Enter and screen '
                  'readers follow the same choice.',
              'The server-rendered page opens the same way before the app takes '
                  'over: a link to another site carries target="_blank" '
                  'rel="noopener", and links to your own pages, your seo.siteUrl '
                  'and your dartvel.hosts stay in the tab.',
            ]),
            DocsSubheading('Show your own preview'),
            DocsCode('routing-navlink-custom'),
            DocsText('A custom preview replaces the destination page with your '
                'widget, including its buttons and scrolling. It gets at most '
                '340 × 240 logical pixels, reduced to fit the safe screen area '
                'and keyboard. Use normal constrained layouts inside it. '
                'It does not need a registered destination preview.'),
            DocsNote('Keep GlobalKeys inside the page',
                'A preview builds a second live copy of the target page. Keys '
                'shared by the whole program cannot be in two places, so create '
                'them in the page\'s own State.'),
          ],
        ),
        DocsSection(
          id: 'layouts',
          title: 'Share chrome with _layout.dart',
          children: <Widget>[
            DocsText('A _layout.dart wraps every page in its folder and below. '
                'It extends DartvelLayout and places child.'),
            DocsCode('routing-layout'),
            DocsSubheading('Put your copyright line in the footer'),
            DocsText('DVCopyrightLink draws "© <year> <holder>" as a real link: an '
                'anchor in the server-rendered page that Tab reaches, with a '
                'tooltip and a name a screen reader reads. Its holder, address '
                'and name come from dartvel.copyright in pubspec.yaml, which the '
                'build turns into DartvelConfig.copyrightHolder, copyrightUrl '
                'and copyrightLabel. With no block it names the app and links '
                'to its home page. A web address opens in the same tab.'),
            DocsYaml('yaml-copyright'),
            DocsSubheading('Nest a layout in a folder'),
            DocsCode('routing-nested-layout'),
            DocsText('A page under /blog is wrapped by the root layout first, '
                'then by the blog layout.'),
            DocsSubheading('Keep a header fixed and scroll the rest'),
            DocsText('Override header and footer on the layout, and leave '
                'build out: the header stays at the top, and the page and '
                'then the footer scroll beneath it. On a page shorter than '
                'the screen the footer sits at the bottom. A page that '
                'scrolls itself, such as a ListView, is not scrolled twice. '
                'Write no scroll view: every page already scrolls.'),
            DocsText('Widget? get header => const Header(); and '
                'Widget? get footer => const Footer(); in the layout class '
                'are all it takes. build, when you do override it, wraps the '
                'page between them.'),
          ],
        ),
        DocsSection(
          id: 'guards',
          title: 'Guard a folder with _guard.dart',
          children: <Widget>[
            DocsCode('routing-guard'),
            Bullets(<String>[
              'A guard runs before every page in its folder and below.',
              'Return a path to redirect, or null to open the page.',
              'On a web-server build the server answers the same way. The '
                  'build opens each guarded page signed out and records '
                  'where your guard sends the visitor, so a signed-out '
                  'request goes straight to that page, rendered by the '
                  'server. If your guard keeps them on the page, for a '
                  'sign-in form in place, that signed-out screen is what '
                  'they are sent. Nobody signed out is sent the guarded '
                  'page itself.',
              'For roles and permissions, set policy on @DVPage. See '
                  'Authorization.',
            ]),
          ],
        ),
        DocsSection(
          id: 'page-data',
          title: 'Serve a page with its data on the first load',
          children: <Widget>[
            DocsText('A page whose content comes from your data, such as '
                "a day's report or a listing, can carry that content in the "
                'document the server sends, before the app loads. Export '
                'dartvelRoutePageData from lib/backend/page_data/index.dart: '
                'a map from a route pattern such as /days/:day to a function '
                'that takes the DVPageRequest and returns DVPageData.'),
            Bullets(<String>[
              'Give DVPageData a document: DVDocumentBlock.heading, '
                  '.paragraph and .link. Screen readers, printers, crawlers '
                  'and browsers without JavaScript read it.',
              'Every value is escaped, and a link is written only for a '
                  'relative, http, https or mailto address.',
              'A route you name belongs to your function, a null answer '
                  'included. Other routes keep model pages and the text '
                  'captured at build time.',
              'request.params holds the route\'s parameters and request.query '
                  'the query string, so /search?q=vpn reaches the function as '
                  "request.query['q']. Each query is kept separately.",
              'The file runs in the server, so it cannot import Flutter.',
              'To send the browser elsewhere, return DVPageData.redirect('
                  'DVRoutes.start): the server answers 302 with that Location '
                  '(status: .movedPermanently, .seeOther, .temporaryKeepMethod '
                  'or .permanent for 301, 303, 307 and 308). DVRoutes is in '
                  'dartvel_server.dart for this file. A function for the 404 '
                  'route is asked about every path no route serves, so a dead '
                  'link can redirect instead of being the not-found page.',
              'It is not authentication. Keep a guard, a policy or a '
                  'boundary in front of a private page.',
            ]),
            DocsText('Text that changes by day or by visit, such as a date or '
                "today's menu, is otherwise read when the app is built and "
                'served that way until the next build. Mark it with '
                "DVModifier().pageSlot('menu-date') and return "
                "DVPageData.slots({'menu-date': ...}) for the route: the "
                'server sends the page as built, with that text written fresh '
                'on every request. Text you do not name stays as built.'),
          ],
        ),
        DocsSection(
          id: 'loading-error',
          title: 'Show loading and error states',
          children: <Widget>[
            DocsText('Put about.loading.dart and about.error.dart beside '
                'about.dart. Name the classes after the page function: '
                '_aboutPage uses AboutPageLoading and AboutPageError.'),
            DocsCode('routing-loading'),
            DocsCode('routing-error'),
            DocsText('A page without them gets a default spinner and error '
                'message.'),
            DocsStatus('Error, Empty, and Loading States', missing: <String>[
              'No page-level error boundary for errors thrown while the page '
                  'builds.',
              'No per-status-code pages, offline banner or model skeletons.',
            ]),
          ],
        ),
        DocsSection(
          id: 'start-routes',
          title: 'Open an installed app on another page',
          children: <Widget>[
            DocsText('A project can be a website and a desktop app at once. '
                'The site opens on its home page; the app can open on the '
                'page people use it for:'),
            DocsShell(<String>[
              '# pubspec.yaml',
              'dartvel:',
              '  startRoutes:',
              '    linux: /editor',
              '    windows: /editor',
              '    macos: /editor',
            ]),
            Bullets(<String>[
              'Targets are linux, windows, macos, android, ios and fuchsia.',
              'A web page opens at the address in the browser, so the web is '
                  'never listed.',
              'The build stops when a route is not one of your pages.',
            ]),
          ],
        ),
        DocsSection(
          id: 'not-found',
          title: 'Handle unknown URLs',
          children: <Widget>[
            DocsText('A path no route serves renders a 404 page by default, in '
                'your app\'s theme, with a link to the home page. You write '
                'nothing for that.'),
            DocsText('To send unknown paths somewhere instead, name where:'),
            DocsShell(<String>[
              '# pubspec.yaml',
              'dartvel:',
              '  notFoundRedirect: /',
            ]),
            Bullets(<String>[
              'It lives at /404. Put a page of your own there and yours is '
                  'used instead.',
              'For a page of your own anywhere else, put one at the route you '
                  'redirect to.',
              'On a static host, `dartvel build web` also writes 404/index.html '
                  'for paths the app never loads.',
              'A web-server build answers a path nothing serves with status 404 '
                  'and the /404 page itself, server-rendered like any page, so '
                  'it reads at once and the app takes over in place.',
              'See Static web hosting for the Apache rules.',
            ]),
          ],
        ),
        DocsSection(
          id: 'seo',
          title: 'Set the title and sitemap entry',
          children: <Widget>[
            DocsCode('routing-sitemap'),
            Bullets(<String>[
              'title becomes the browser title and the page\'s SEO title.',
              'sitemap sets this page\'s priority and change frequency in '
                  'sitemap.xml.',
              'The sitemap is written when dartvel.seo.siteUrl is set.',
            ]),
          ],
        ),
        DocsSection(
          id: 'link-previews',
          title: 'Link previews',
          children: <Widget>[
            DocsText('A link to any page unfurls as a card the build draws for '
                'it: your logo and name, the page title as a large headline, '
                'its description under it, and the page itself beside them, '
                'in your app\'s theme and fonts. It is on with nothing to set.'),
            DocsText('A card is an SEO setting like the title. Set it for the '
                'whole app under dartvel.seo, and for one page in @DVPage. '
                'The page wins field by field; what it leaves unset is the '
                'app\'s, then the default.'),
            DocsCode('yaml-seo-card'),
            Bullets(<String>[
              'Every key is optional. Colours and the font come from your '
                  'theme, the logo from your app icon.',
              'layout is screenshot, fullBleed or text; scheme is light or '
                  'dark.',
              'card: false turns cards off for the whole app.',
            ]),
            DocsCode('seo-card-page'),
            Bullets(<String>[
              '@DVPage(image: ...) uses your own picture for that page '
                  'instead of a card.',
              'DVSeoCard(enabled: false) turns one page\'s card off; it then '
                  'uses dartvel.seo.image.',
              'DVSeoCard(image: ...) puts a picture, such as a cover, where '
                  'the screenshot goes.',
              'A data model page uses the record\'s featured image when it has '
                  'one.',
            ]),
            DocsSubheading('Links to other sites, files and contacts'),
            DocsText('Hovering, focusing or long-pressing any DVNavLink shows a '
                'preview card. A link to another site shows that page\'s title, '
                'description, site name, icon and picture. A link to a file, an '
                'email address or a phone number shows what it is and where it '
                'goes. Your server reads the other site for you, with the limits '
                'listed in Servers and deploying.'),
            DocsText('`preview: DVLinkPreview.none` turns the card off for one '
                'link.'),
            DocsSubheading('Your own card design'),
            DocsCode('seo-card-builder'),
            Bullets(<String>[
              'Cards are 1200 by 630 JPEGs in og/ with a hash in the name, '
                  'about 100 KB each, so a changed card gets a new address and '
                  'X, WhatsApp and Slack show the new one.',
              'An unchanged page keeps its card from the last build. Cards '
                  'add about 2.5 seconds per route to a build.',
              'Pages with parameters on a web-server build use the record\'s '
                  'image or dartvel.seo.image.',
            ]),
          ],
        ),
        DocsSection(
          id: 'layouts-and-mounting',
          title: 'Layouts, tabs and somebody else\'s router',
          children: <Widget>[
            DocsSubheading('Tabs from a folder'),
            DocsText('A _layout.dart that extends DartvelTabsLayout makes its '
                'folder a set of tabs. A detail page is pushed inside its tab, '
                'and back pops inside the tab on screen.'),
            DocsSubheading('Mount into the router you already have'),
            DocsText('dartvelRoutes(at: \'/app\') returns every Dartvel route '
                'under a prefix for your own GoRouter. DV.Navigation and '
                'DVNavLink place Dartvel targets under it and leave your paths '
                'alone.'),
            DocsText('Each kind of router takes your existing routes as '
                '`existing:`: dartvelGoRouter for go_router, dartvelAutoRoutes '
                'for auto_route, dartvelRouteFactory for Navigator 1.0, '
                'dartvelNavigator2_0Routes spread into a Navigator 2.0 route table, and '
                'dartvelRouterConfig for MaterialApp.router or '
                'CupertinoApp.router. Dartvel answers its own paths under the '
                'prefix, with its guards, and back goes through Dartvel\'s '
                'stack first. Every other path is handled by your router. '
                '`dartvel init` says which router an app uses.'),
            UpstreamCredit('go_router', lead: 'The generated router is built on'),
            DocsSubheading('Deep links'),
            DocsText('List your domains under dartvel.deepLinks in '
                'pubspec.yaml. `dartvel build web` writes assetlinks.json and '
                'apple-app-site-association, and '
                '`dartvel doctor --target android,ios` checks the deployed files.'),
          ],
        ),
        DocsSection(
          id: 'status',
          title: 'Status',
          children: <Widget>[
            DocsStatus('Pages'),
            DocsStatus('Routing', missing: <String>[
              'Typed DVRoutes targets for routes inside DVGoRoutes.',
              'Routing packages other than go_router and auto_route are '
                  'not tested; they can only join through dartvelRouterConfig.',
            ]),
          ],
        ),
      ],
    );
