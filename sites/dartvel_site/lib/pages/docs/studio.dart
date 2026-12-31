import 'package:material_ui/material_ui.dart';

import '../../components/site.dart';
import '../../dartvel_client/dartvel_client.dart';

// The Studio guide. Every verdict on this page is the one in
// docs/studio/PARITY.md, and the screen table and the counts are held to the
// repository by test/docs_studio_page_test.dart: the screens to
// dvStudioScreens, the counts to the rows of PARITY.md.
@DVPage(
  title: 'Dartvel Studio guide',
  description: 'Open Studio, grant access, and see what each screen does and does not do.',
  showAppBar: false,
)
@pragma('vm:entry-point')
Widget _docsStudioPage(BuildContext context) => const DocsArticle(
  page: DVRoutes.docsstudio,
  lead: <String>[
    'Studio is the editor and project console that your own app serves at '
        '/__studio. It builds pages, edits data, runs the backend function '
        'builder and sends what you made to GitHub.',
    'This page says how to open it, what each screen does, and how far '
        'it is from Figma, Webflow, Bubble and Power Apps.',
  ],
  sections: <DocsSection>[
    DocsSection(
      id: 'what',
      title: 'What Studio is',
      children: <Widget>[
        Bullets(<String>[
          'Studio is part of your app. Its screens are guarded routes of '
              'your own web-server binary, rendered the way every public '
              'page is rendered. It is not a second application, and it is '
              'free.',
          'Each screen has its own address, and so does each object in '
              'it: /__studio is Pages, /__studio/<screen> is a screen and '
              '/__studio/<screen>/<object> opens one model, route, '
              'function, task, queue or module. A screen can be linked, '
              'bookmarked and reloaded, and Back goes back through it.',
          'It uses your app\'s theme, light and dark, and the app\'s one '
              'splash. A page you build in it is an ordinary Dartvel page '
              'that exports as a @DVPage Dart file you can edit.',
        ]),
        GhostLink('See Studio with pictures', '/studio'),
      ],
    ),
    DocsSection(
      id: 'open',
      title: 'Open Studio and give people access',
      children: <Widget>[
        DocsText(
          'A development build serves Studio with no setup. '
          '`dartvel dev` prints a link that carries a grant for that '
          'run. Opening the link sets a cookie, and Studio serves only '
          'a browser that holds it. Serving a production build through '
          '`dartvel dev` works the same way.',
        ),
        DocsText(
          'A release build includes Studio only when your pubspec '
          'asks, so an app nobody configured never gains an admin '
          'endpoint. A project made with `dartvel create` asks: its '
          'pubspec turns Studio on. A static `dartvel build web` never '
          'carries it, since it has no server to guard it.',
        ),
        DocsShell(<String>[
          '# pubspec.yaml',
          'dartvel:',
          '  admin:',
          '    enabled: true    # false leaves Studio out of the app',
          '    # path: /__studio  moves the mount',
        ]),
        DocsText(
          'Signing in is not enough. Studio opens only for a person '
          'allowed the `Studio.access` action, and by default nobody '
          'is. Grants live in your app\'s own database.',
        ),
        DocsText(
          'The first owner claims Studio in the browser. A deployed app with '
          'no owner prints a one-time setup code to its log when it starts. '
          'Open /__studio/setup, type the code, and sign in or create the '
          'account that will own Studio. The code works once; then the page '
          'says Studio already has an owner. More people are granted on the '
          'server:',
        ),
        DocsShell(<String>[
          'dartvel admin grant user_123 --database dartvel_data/data.db',
          'dartvel admin list --database dartvel_data/data.db',
          'dartvel admin revoke user_123 --database dartvel_data/data.db',
        ]),
        Bullets(<String>[
          'Studio signs people in itself at /__studio/login, against your '
              'app\'s own accounts, and asks for the second factor when '
              'the account has one. A signed-out visit to a Studio page is '
              'sent there and comes back once signed in.',
          'Studio\'s code and its API answer a stranger as a path nobody '
              'serves. A public page loads none of Studio.',
          'Lost the setup code? `dartvel admin setup-code --database '
              'dartvel_data/data.db` prints a new one, until Studio has an '
              'owner.',
        ]),
      ],
    ),
    DocsSection(
      id: 'screens',
      title: 'The 25 screens on the rail',
      children: <Widget>[
        DocsText(
          'The names are the ones on Studio\'s own rail. The last '
          'column is the verdict in PARITY.md, which compares each one '
          'with Figma, Webflow, Bubble and Power Apps.',
        ),
        DocsTable(
          columns: <String>[
            'Screen',
            'Address',
            'What it does',
            'Against the four tools',
          ],
          rows: <List<String>>[
            <String>[
              'Pages',
              '/__studio',
              'Every route your app answers, with thumbnails, and the canvas '
                  'editor: layers, an insert panel, an inspector, a formula '
                  'bar, undo and redo, deploy, review and code export.',
              'Partial. The closest to Figma\'s canvas and Webflow\'s '
                  'builder.',
            ],
            <String>[
              'Components',
              '/__studio/components',
              'Reusable parts with props, placed from the insert panel. '
                  'Ctrl+Alt+K makes one from a selection.',
              'Done for reusable parts. Variants are missing.',
            ],
            <String>[
              'Shortcuts',
              '/__studio/shortcuts',
              'Set the keys your app answers without writing code. The '
                  'Ctrl+/ sheet also lists Figma, Bubble and Power Apps '
                  'shortcuts.',
              'Done.',
            ],
            <String>[
              'Data',
              '/__studio/data',
              'Models with their fields, types, rules, relations and '
                  'indexes, a designer for them, and the records, which you '
                  'create, edit and delete. A record has an address, such '
                  'as /__studio/data/Product/p-1. A model with a field marked '
                  '@DVModel.sortOrder() is listed in that order, and its rows '
                  'are dragged into place, or moved with the arrow keys. A field '
                  'that refers to another data model is picked from that '
                  'model\'s records by their title, searched by title or id, '
                  'and the records table shows it by that title too.',
              'Done for data types and records. There is no privacy-rule '
                  'editor.',
            ],
            <String>[
              'Site map',
              '/__studio/sitemap',
              'Every compiled and stored route, marked Code, Studio or '
                  'Override. A compiled page opens read-only, and Edit this '
                  'page stores an override.',
              'Done as a route list. There is no page settings panel for a '
                  'description, a social image or unpublishing.',
            ],
            <String>[
              'Media',
              '/__studio/media',
              'The pictures and files your app keeps: upload, search by name '
                  'or alt text, alt text, copy link and delete (it names the '
                  'pages that use a file first). Each file has an address, '
                  'such as /__studio/media/uploads/team-photo-k3x9qa.png. '
                  'The page builder\'s picture and any picture or file field '
                  'of a data model choose from it, and choosing one fills the '
                  'record\'s width and height. Uploaded pictures are resized '
                  'by the server for each screen.',
              'Done for file storage (Bubble). Partial against Figma\'s '
                  'assets panel: there is no stock photo library.',
            ],
            <String>[
              'Redirects',
              '/__studio/redirects',
              'Old addresses and where each now sends a visitor: moved for '
                  'good (301), moved for now (302) or gone (410), with a '
                  'note and a visit count. Saved in your database and '
                  'answered at once, with no rebuild; a redirect that would '
                  'loop is refused. The ones in dartvel.redirects are shown '
                  'read-only, and one saved here for the same address wins. '
                  'Each has an address, such as /__studio/redirects/old-page; '
                  'CSV import and export.',
              'Partial against Webflow\'s 301 redirects: exact addresses '
                  'only, no wildcard or pattern.',
            ],
            <String>[
              'Frontend',
              '/__studio/frontend',
              'A step builder for the functions your pages call, with '
                  'conditions and variables. It exports as ordinary Dart.',
              'Done for server-side workflows. Page-level workflows are '
                  'missing.',
            ],
            <String>[
              'Backend',
              '/__studio/functions',
              'The same builder for the functions your server answers for. '
                  'It also lists the ones you wrote in code.',
              'Done for server-side workflows. Page-level workflows are '
                  'missing.',
            ],
            <String>[
              'Analytics',
              '/__studio/analytics',
              'Visits, page views, clicks, named events per 100 visits, top '
                  'pages, top clicks, referrers and each day, for the last '
                  '7, 30 or 90 days, with a JSON download.',
              'Not rated in PARITY.md. It has no chart and no date picker '
                  'yet.',
            ],
            <String>[
              'Translations',
              '/__studio/translations',
              'Every language your app speaks with what it is missing, each '
                  'text beside the default language\'s at '
                  '/__studio/translations/<language>, and changes saved '
                  'without a rebuild. A change that breaks a placeholder is '
                  'refused. Add a language, and export or import it as ARB.',
              'Partial. The app\'s own words are done; translating a field '
                  'of a data model per language is missing.',
            ],
            <String>[
              'Modules',
              '/__studio/modules',
              'The modules your app mounts, each with an On/Off switch, '
                  'Remove (it names the data it deletes first) and its '
                  'settings at /__studio/modules/<id>. Adding one is still '
                  'text to paste into pubspec.yaml.',
              'Partial. Managing installed modules is done; there is no '
                  'store to install from yet.',
            ],
            <String>[
              'Tasks',
              '/__studio/jobs',
              'The background tasks your app runs, the queue and the file '
                  'each is declared in.',
              'Done as a list only.',
            ],
            <String>[
              'Queue',
              '/__studio/queues',
              'The queues those tasks run on.',
              'Partial.',
            ],
            <String>[
              'Cache',
              '/__studio/cache',
              'What your app keeps in its cache, and for how long.',
              'Partial.',
            ],
            <String>[
              'Outbox',
              '/__studio/outbox',
              'The mail and notifications your app sent, and to whom. A '
                  'hosted mail service keeps its own record, and the screen '
                  'says so.',
              'Partial. It lists; it does not resend or show a message body.',
            ],
            <String>[
              'Policies',
              '/__studio/policies',
              'Every permission rule your app registered, and the data '
                  'models that sync.',
              'Partial. Read-only.',
            ],
            <String>[
              'Entitlements',
              '/__studio/entitlements',
              'Who holds which paid feature, and the events your app '
                  'recorded, from its local providers. Stripe or Paddle keep '
                  'their own record, and the screen says so.',
              'Partial. Read-only: no grant or revoke.',
            ],
            <String>[
              'Backups',
              '/__studio/backups',
              'Copies of the database and every stored file: back up now, '
                  'check that a backup restores, put one back after a '
                  'confirmation, and choose when they are taken and how '
                  'many are kept.',
              'In none of the four tools.',
            ],
            <String>[
              'Platforms',
              '/__studio/platforms/web',
              'The HTML every web page carries in its head and at both ends '
                  'of its body, checked as you type. It saves into '
                  'pubspec.yaml on `dartvel dev` and goes through the '
                  'GitHub screen on a deployed app. Only the owner may edit '
                  'it by default (`Studio.editPlatforms`).',
              'Partial against Webflow\'s custom code. It is site-wide, '
                  'with no per-page code and no embed block.',
            ],
            <String>[
              'App icon',
              '/__studio/platforms/icon',
              'Your app icon as each platform shows it: Android round, '
                  'squircle, themed and TV, iPhone and iPad, macOS, Windows, '
                  'Linux, the installed web app, Apple TV, webOS and Tizen, '
                  'drawn by the build from dartvel.icon.',
              'Read-only: change the icon in dartvel.icon.',
            ],
            <String>[
              'GitHub',
              '/__studio/repository',
              'A diff of what Studio would change in your repository, then '
                  'a pull request or a push.',
              'In none of the four tools.',
            ],
            <String>[
              'Forms',
              '/__studio/forms',
              'The spam protection every form of your app has, changed '
                  'without a rebuild: on or off, the least time a person '
                  'takes, and Turnstile, hCaptcha or reCAPTCHA by its site '
                  'key and the environment variable that holds the secret.',
              'Partial against Webflow\'s reCAPTCHA setting: the captcha is '
                  'web only, so a native app shows none.',
            ],
            <String>[
              'API',
              '/__studio/api-keys',
              'Keys for other sites and apps to read the data models you '
                  'open to them: read, or read and write, for every opened '
                  'model or one, with an expiry. A key is stored hashed and '
                  'shown once, and taken back here.',
              'Partial against Bubble\'s Data API: no key usage in Studio '
                  'and no per-record privacy rules.',
            ],
            <String>[
              'Team',
              '/__studio/team',
              'Who may open Studio. Grant and revoke access.',
              'Partial. There is no role editor.',
            ],
            <String>[
              'Activity',
              '/__studio/activity',
              'What was done to your app and by whom: edits, publishing, '
                  'data changes, sign-ins, settings and access, filtered in '
                  'the address (/__studio/activity?kind=sign-in), each entry '
                  'at its own address, with CSV and JSON downloads. Kept 90 '
                  'days unless the owner changes it.',
              'Partial against Webflow\'s site activity log and Power Apps '
                  'auditing: the review steps (draft, approve, schedule) and '
                  'changes your app\'s own code saves are not recorded yet.',
            ],
          ],
        ),
        DocsText(
          'Two more screens exist only for a project that has what '
          'they show. Flags is for apps with feature flags and '
          'Operations is for apps with alerting or incidents. The server '
          'cannot know either, so the rail does not print a link to '
          'them. A project that has them opens /__studio/flags and '
          '/__studio/operations from the address bar. They are not in '
          'the count above, and they are not in the four tools.',
        ),
      ],
    ),
    DocsSection(
      id: 'readers',
      title: 'Keyboard, Ctrl+F and screen readers',
      children: <Widget>[
        Bullets(<String>[
          'Every screen is also served as a document: names, counts, '
              'kinds and field schemas, never a record\'s values or a '
              'grant. A printer, a crawler, a reader with scripting off '
              'and the browser\'s own Ctrl+F read that document. Until '
              'the app takes over it is on screen in your app\'s fonts '
              'and colours, light and dark, like any page of the app.',
          'Studio\'s shared controls take focus, answer Enter and Space, '
              'draw a focus ring, and tell a screen reader their role and '
              'name. Layers take Tab, Enter and Space, and palette tiles '
              'insert from the keyboard.',
          'A browser check of a web-server build on 2 October 2026 '
              'passed 25 of 25 checks: keyboard sign-in, every screen '
              'server-rendered, Back and Forward, deep links, Ctrl+F, '
              'Tab, screen-reader buttons, and selecting and copying '
              'text in the workspace.',
        ]),
        DocsNote(
          'Not verified yet',
          'Setup, dialogs, component editing and full assistive '
              'technology flows have no browser check, so accessibility '
              'stays Partial in PARITY.md. Full first-frame parity for '
              'every Studio flow is unverified too.',
        ),
      ],
    ),
    DocsSection(
      id: 'github',
      title: 'Send what you made to GitHub',
      children: <Widget>[
        Bullets(<String>[
          'What you make in Studio is saved as files in your project: its '
              'pages, components and shortcuts under studio/, and its data '
              'models under lib/models. The GitHub screen lists what '
              'would change, file by file, with a diff.',
          'Then it opens a pull request on a branch of its own, or pushes '
              'to the base branch, so the next release is built with '
              'what you made.',
          'The token is the server\'s, read from DARTVEL_GITHUB_TOKEN. '
              'Studio never stores one, and no answer carries it. Studio '
              'stores only the repository name and the base branch.',
        ]),
      ],
    ),
    DocsSection(
      id: 'pro',
      title: 'Studio Pro',
      children: <Widget>[
        DocsText(
          'Studio Pro is built in the private dartvel_studio_pro '
          'package and comes with Dartvel Cloud plans, but Cloud does not offer it yet. Everything on this page is '
          'free Studio.',
        ),
      ],
    ),
    DocsSection(
      id: 'parity',
      title:
          'Where Studio stands against Figma, Webflow, Bubble and Power Apps',
      children: <Widget>[
        DocsText(
          'PARITY.md lists 81 features of those four tools. Each '
          'row names the file that carries it, and a row without a '
          'file is not built. Done means a person can do the thing in '
          'free Studio today. It does not mean the thing works the way '
          'the other tool does it.',
        ),
        DocsTable(
          columns: <String>['Compared with', 'Done', 'Partial', 'Missing'],
          rows: <List<String>>[
            <String>['Figma', '7', '6', '9'],
            <String>['Webflow', '4', '16', '2'],
            <String>['Bubble', '6', '15', '0'],
            <String>['Power Apps', '3', '11', '2'],
          ],
        ),
        DocsText(
          'Studio today is a page builder that draws the real page, '
          'a data and backend surface for the project, and access '
          'control for the people who may use it. It is not a design '
          'tool, a Webflow-style site builder or a Bubble-style '
          'application platform. The four biggest gaps:',
        ),
        Bullets(<String>[
          'No design primitives like Figma\'s: no hug and fill rules, no '
              'constraints, no component variants, no styles or design '
              'tokens, no prototyping links and no Figma import in free '
              'Studio.',
          'No responsive design surface: breakpoints exist in the '
              'document and a device switcher changes the artboard width, '
              'but there are no breakpoint rails and no two widths side by '
              'side.',
          'No collaboration: no presence, no cursors and no comments on a '
              'canvas. The review workflow (draft, review, approved, '
              'scheduled, published) is a state machine and not a '
              'conversation.',
        ]),
        DocsText(
          'The fourth gap is logic. Backend workflows are real, '
          'but there is no visual condition builder over page data, no '
          'form or gallery in the palette, no page-load workflow and no '
          'scheduled trigger editor beyond a publish slot.',
        ),
        DocsText(
          'Counted from the rows of PARITY.md. Studio Pro (Figma '
          'import, team review transport, enterprise SSO) is not '
          'counted.',
        ),
        ExternalLink('Read PARITY.md', kStudioParityDocUrl),
      ],
    ),
    DocsSection(
      id: 'status',
      title: 'Status',
      children: <Widget>[
        DocsStatus(
          'Dartvel Studio',
          missing: <String>[
            'Built means each screen above works in free Studio. It does '
                'not mean parity: see the counts above, where 48 rows of 81 '
                'are Partial and 13 are Missing.',
            'Drag from the palette is Partial: you insert by tapping an '
                'entry or with the command palette, and there is no '
                'drag-and-drop gesture.',
            'A page has a route and a title, and nothing else for SEO: no '
                'description, social image or preview panel is set from '
                'Studio.',
            'Plugins and a marketplace, privacy rules, role editing, a '
                'storage browser and a request log viewer are not built.',
          ],
        ),
      ],
    ),
  ],
);
