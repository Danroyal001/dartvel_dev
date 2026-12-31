import 'package:material_ui/material_ui.dart';

import '../components/studio_sections.dart';
import '../dartvel_client/dartvel_client.dart';

// What Studio is, split the way it ships: the free Studio in every app and in
// the web-server binary, then Studio Pro, which is built, is part of Cloud
// plans and is not delivered by Cloud yet (one sentence, the same on /cloud),
// with the frontend and backend function builders in their own free section.
// The page closes with where Studio stands against Figma, Webflow, Bubble and
// Power Apps, counted from docs/studio/PARITY.md by test/studio_sections_test.
//
// Every claim is checked against the code. The free cards take their badges
// from the spec index through SiteCard(section:), and the Pro cards are held
// to dartvel_studio_pro by test/studio_page_test.dart. The Dart the functions
// export is what DVWorkflowDocument.toDartSource() printed for them, and the
// screenshots are of the real Studio.
@DVPage(
  title: 'Dartvel Studio and Studio Pro',
  description:
      'Dartvel Studio is the visual builder for a Dartvel app: pages, '
      'models, backend functions, modules and deploys, in the browser '
      'and on a phone.',
  showAppBar: false,
  sitemap: DVPageSitemap(
    priority: 0.8,
    changeFrequency: DVSitemapChangeFrequency.monthly,
  ),
)
@pragma('vm:entry-point')
Widget _studioPage(BuildContext context) => const SiteScroll(<Widget>[
  Section(
    grain: true,
    children: <Widget>[
      Eyebrow('DARTVEL STUDIO'),
      Heading(
        'Run your app\'s pages and data from a browser, and keep the code.',
        level: 1,
      ),
      Body(
        'Studio is free. It runs inside your web-server binary at /__studio, '
        'with its code served only to granted sessions.',
      ),
      Body(
        'Build pages visually, design data models and edit their records '
        'without writing an admin panel.',
      ),
      Body(
        'Frontend and backend functions built from steps are free too. '
        'Studio Pro adds Figma import, revision history and team approval. '
        'Studio Pro is built and comes with Dartvel Cloud plans, but Cloud does not offer it yet.',
      ),
      StudioShot(
        'assets/studio_shots/page-builder.png',
        'Dartvel Studio page builder with the Layers tree, a selected '
            'heading on the canvas and the inspector',
        caption:
            'The page builder served by a web-server binary: Layers on '
            'the left, the selected heading on the canvas, its styles on the '
            'right.',
      ),
    ],
  ),
  Section(
    tint: true,
    children: <Widget>[
      Eyebrow('FREE STUDIO'),
      Heading('Open Studio on your live server with one code.'),
      CodeBlock(<String>[
        '# pubspec.yaml',
        'dartvel:',
        '  admin:',
        '    enabled: true',
        '',
        r'$ dartvel build web-server',
        r'$ ./server     # prints a one-time setup code on its first start',
        '# open https://your-host/__studio/setup, type the code,',
        '# and sign in or create the account that owns Studio',
      ]),
      Body(
        'The code works once; after that only people you grant can open '
        'it (`dartvel admin grant`). Studio has its own sign-in at '
        '/__studio/login, so it opens even with your app\'s account '
        'pages turned off.',
      ),
      Body(
        'Design a data model in the browser, with field types, rules, '
        'relations, indexes and who may read and write it, and edit its '
        'records in a form. An edit made against a row that changed after '
        'you opened it is refused.',
      ),
      Body(
        'Studio fits a phone: sections move to a bar along the bottom, and '
        'the editor shows Elements, Page or Style one at a time.',
      ),
      StudioShot(
        'assets/studio_shots/model-records.png',
        'Dartvel Studio Data section listing Product records with one '
            'open in an edit form',
        caption:
            'Data: each record of a model, and a form typed from its '
            'fields.',
      ),
    ],
  ),
  Section(
    children: <Widget>[
      Eyebrow('PAGE BUILDER'),
      Heading('Drag a page together, then keep it as an ordinary @DVPage.'),
      Body(
        'Insert text, images, buttons, spacers and dividers, and arrange '
        'them in columns, rows, wraps, grids and stacks.',
      ),
      Body(
        'Select a node on the canvas or in Layers, style it in the '
        'inspector, preview phone, tablet and desktop widths, and undo '
        'any step.',
      ),
      Body('Studio controls use your app’s light and dark colour schemes.'),
      Body(
        'Use Tab, Enter and Space to select layers, expand groups and insert '
        'elements without dragging.',
      ),
      Body(
        'Set padding and margin uniformly or on each edge; saved pages and '
        'exported Dart retain the spacing. Compact spacing fields '
        'announce their full names to screen readers.',
      ),
      Body(
        'Deploy sends the page to your website, phone and tablet apps, '
        'desktop apps, TVs, browser extensions and devices, or only the '
        'ones you tick.',
      ),
      StudioShot(
        'assets/studio_shots/deploy-menu.png',
        'The Deploy button open on its menu: Deploy now, and Restore '
            'original page',
        caption:
            'Deploy puts the page live. Its menu also restores the page '
            'from your last build.',
      ),
      Objection(
        'Does deploying a page need a rebuild?',
        'No. The website shows a deployed page at once, and apps get it '
            'from your server the next time they open. Restore original page '
            'brings the compiled one back. '
            'Studio stays on your server. Apps never carry it.',
      ),
    ],
  ),
  Section(
    children: <Widget>[
      Eyebrow('FORMULA BAR AND COMMAND PALETTE'),
      Heading(
        'Edit what is selected in one line, and reach anything with Ctrl+K.',
      ),
      Body(
        'The formula bar runs across the top of the editor, as in Excel or '
        'Power Apps. Select an element and its text is there; the box on '
        'the left picks any other field: its layout, its style, its '
        'action.',
      ),
      Body(
        'A formula is a value of that field\'s kind: "text", 12 * 2 + 4, '
        '#111827 or rgb(17, 24, 39), one of a choice\'s options, TRUE, '
        'or Navigate("/pricing"). It is highlighted as you type and '
        'offers completions: options, routes, data models and their '
        'fields, functions. Enter applies it, Esc puts back what was '
        'there, and a formula that is wrong says where and writes '
        'nothing. Each edit is one step in the canvas\'s undo history.',
      ),
      Body(
        'Ctrl+K (Cmd+K on a Mac) opens the command palette: every section, '
        'every page, every element on the page by name, and what can be '
        'done to it, found by typing a few letters. Ctrl+D duplicates '
        'the selected element, and Ctrl+/ lists every shortcut.',
      ),
      Body(
        'Studio inherits your app’s Material theme, light and dark. New '
        'projects start with Dartvel’s theme until you customise it.',
      ),
      StudioShot(
        'assets/studio_shots/formula-bar.png',
        'The Studio page editor with the formula bar across the top: the '
            'fontSize field picked in the name box and 12 * 3 + 12 being '
            'typed for the selected heading',
        caption:
            'The formula bar: fontSize picked in the name box, and a '
            'formula typed for the selected heading.',
      ),
      StudioShot(
        'assets/studio_shots/command-palette.png',
        'The Studio command palette open over the editor, filtered to '
            'insert commands',
        caption: 'Ctrl+K: three letters narrow it to what can be inserted.',
      ),
    ],
  ),
  Section(
    tint: true,
    children: <Widget>[
      Eyebrow('KEYBOARD AND SCREEN READER'),
      Heading('Controls support keyboard and screen reader input.'),
      Body(
        'On sign-in, the email and password fields have accessible labels. '
        'Tab from the password reaches Sign in; Enter submits it.',
      ),
      Body(
        'Tab reaches every button, every icon on the rail and the toolbar, '
        'and every toggle. Enter and Space both press one. The focus is '
        'drawn as a ring on the control itself, so you can see where you '
        'are.',
      ),
      Body(
        'A screen reader is told what each control is, what it is called and '
        'whether it works. A disabled control, such as Undo with no '
        'history or Sign in while signing in, announces its state '
        'and is skipped.',
      ),
      Body(
        'Ctrl+F works on a Studio screen, because Studio is a route of your '
        'app rendered by the same server as every other page. So does '
        'selecting text with the mouse, the arrow keys, a remote\'s '
        'D-pad and switch control.',
      ),
      Body(
        'Each screen has its own address: /__studio is Pages, /__studio/'
        'components is Components, /__studio/data/Product is one model '
        'and /__studio/data/Product/p-1 opens one record; '
        'so a screen can be linked, bookmarked and reloaded, and the '
        'server sends a document with it for anything reading without '
        'the app.',
      ),
      Body(
        'On a web-server build that document is in your app\'s theme, and '
        'Flutter takes over in place. Typing, button presses and links made '
        'before Flutter loads carry over. A browser check on 2 October 2026 '
        'covered sign-in, deep links, back and forward, Ctrl+F and Tab. '
        'Dialogs, setup steps and editor flows are not checked yet.',
      ),
    ],
  ),
  Section(
    children: <Widget>[
      Eyebrow('IN THE FREE STUDIO'),
      Heading('Records, routes and review in the same place as your pages.'),
      DVBox.grid(
        <Widget>[
          SiteCard(
            'Pages',
            'Every page, the ones in your code included. Insert, Layers, the '
                'inspector, undo and redo, deploy, restore and code export.',
            section: 'Dartvel Studio',
          ),
          SiteCard(
            'Components',
            'Make a card, a header or a price box once and put it on any '
                'page. Each use sets its own text, picture, colour and tap; '
                'change the component and every page changes. Ctrl+Alt+K '
                'turns a selection into one.',
            section: 'Dartvel Studio',
          ),
          SiteCard(
            'Data',
            'Design data models, and browse and edit each model\'s records: '
                'a page at a time, sorted by any column, searched and '
                'filtered in the database (is, is not, less, more, contains, '
                'one of), saved views, numbered pages, columns to hide, '
                'several deleted, put live or taken down, or downloaded at once. The list '
                'is in the address, so a filtered list is a link. Sensitive '
                'fields can be set there but never read back.',
            section: 'Admin, Devtools, and Scaffolding',
          ),
          SiteCard(
            'Frontend and Backend',
            'Build a function from steps on either side, and see the backend '
                'functions your code already declares.',
            section: 'Dartvel Studio',
          ),
          SiteCard(
            'Site map and Tasks',
            'Your pages and background tasks, read from your build, each with '
                'the file it was declared in.',
            section: 'Admin, Devtools, and Scaffolding',
          ),
          SiteCard(
            'Modules',
            'The modules your app mounts: where each is served, where it came '
                'from and whose tables it uses. One the build could not mount '
                'says so, with the reason.',
            section: 'Modules',
          ),
          SiteCard(
            'Team',
            'Lists who may open Studio. Grant and revoke run on the server '
                'with `dartvel admin`.',
            section: 'Admin, Devtools, and Scaffolding',
          ),
          SiteCard(
            'Content review',
            'Draft, review and schedule a page, with who approved which '
                'version and signed preview links. The editor is built '
                'and is not in the server Studio yet.',
            section: 'Content Workflow',
          ),
          SiteCard(
            'Shortcuts',
            'Keys that open a page of your app from anywhere in it, set '
                'without code; press ? in the app to see them.',
            section: 'Dartvel Studio',
          ),
          SiteCard(
            'GitHub',
            'See what Studio changed as a diff, then open a pull request or '
                'push, so the next release is built with it. During `dartvel '
                'dev` Studio writes straight to your project\'s files.',
            section: 'Dartvel Studio',
          ),
          SiteCard(
            'Queue and Cache',
            'See waiting and failed jobs per queue, and the cache tags your '
                'app has set.',
            section: 'Queues, Jobs, and Signals',
          ),
          SiteCard(
            'Analytics',
            'Which pages people read, where they came from, and which links '
                'and buttons they press, counted on your own server with the '
                'visitor\'s consent.',
            section: 'Product Analytics and Consent',
          ),
          SiteCard(
            'Platforms',
            'Add your own HTML to the head and to both ends of the body of '
                'every web page, checked as you type, and saved to your '
                'project.',
            section: 'Dartvel Studio',
          ),
          SiteCard(
            'Forms',
            'Spam protection on every form, changed without a rebuild: the '
                'least time a person takes, and Turnstile, hCaptcha or '
                'reCAPTCHA by its site key, the secret left in your server.',
            section: 'Dartvel Studio',
          ),
          SiteCard(
            'Media',
            'Upload the pictures and files your app keeps, describe them, '
                'put them on any page and delete them.',
            section: 'File Storage',
          ),
          SiteCard(
            'Redirects',
            'Send an old address of your site to its new one, changed '
                'without a rebuild.',
            section: 'Dartvel Studio',
          ),
          SiteCard(
            'Translations',
            'Every word of your app in each language it speaks, what each '
                'language is missing, and fixes made without a rebuild.',
            section: 'Internationalization and Localization',
          ),
          SiteCard(
            'Outbox',
            'The mail and notifications your app sent, and to whom.',
            section: 'Mail and Notifications',
          ),
          SiteCard(
            'Policies',
            'Who may do what: every permission rule your app registered, and '
                'the data models that sync.',
            section: 'Authorization',
          ),
          SiteCard(
            'Entitlements',
            'Who holds which paid feature, and the purchase events your app '
                'recorded.',
            section: 'Purchases and Entitlements',
          ),
          SiteCard(
            'Backups',
            'When copies of your data and files are taken, how many are '
                'kept, and putting one back after it is checked.',
            section: 'Backups and Restore',
          ),
          SiteCard(
            'API',
            'Make and take back the keys other sites and apps use to read '
                'the data models you open to them.',
            section: 'APIs',
          ),
          SiteCard(
            'Activity',
            'What was done to your app and by whom: edits, data changes, '
                'sign-ins, settings and access.',
            section: 'Dartvel Studio',
          ),
        ],
        columns: 3,
        spacing: 16,
      ),
    ],
  ),
  Section(
    children: <Widget>[
      Eyebrow('FROM THE SAME GRAPH'),
      Heading('Docs and public pages come from what Studio reads.'),
      DVBox.grid(
        <Widget>[
          SiteCard(
            '`dartvel inspect` and `dartvel mcp`',
            'Print the models, routes, functions and jobs Studio shows, or '
                'hand them to a coding agent.',
            section: 'Admin, Devtools, and Scaffolding',
          ),
          SiteCard(
            'Project docs',
            '`dartvel docs` builds a Flutter site of your models, functions, '
                'routes, jobs and policies. It is off unless dartvel.docs '
                'turns it on, and served behind Studio by default.',
            section: 'Documentation Generation',
          ),
          SiteCard(
            'Model pages',
            'Every data model gives each record a public page with head '
                'tags and structured data, unless it opts out. A row\'s featured '
                'image does not become its favicon yet.',
            section: 'Generated Model Pages',
          ),
        ],
        columns: 3,
        spacing: 16,
      ),
    ],
  ),
  Section(
    children: <Widget>[
      Eyebrow('FRONTEND AND BACKEND FUNCTIONS'),
      Heading(
        'Build what a button does and what the server does, from the '
        'same steps. Free.',
      ),
      Body(
        'Frontend functions run in the app and backend functions on your '
        'server, each in its own Studio section. A frontend function '
        'calls a backend one by name.',
      ),
      Body(
        'Inputs and results have types, Text, Whole number, Number or Yes '
        'or no, and a run refuses the wrong type before any step runs.',
      ),
      Body(
        'Both builders are free, so the buttons on a page you build can '
        'do real work. Deploy saves the function, and '
        'Export writes ordinary Dart, so you can drop the builder.',
      ),
      StudioShot(
        'assets/studio_shots/frontend-function.png',
        'The Frontend section of Studio with the orderAhead function open: '
            'Call, Condition and Return steps on the canvas, and the '
            'selected Condition step\'s argument on the right',
        caption:
            'A frontend function: what a button does, built from '
            'steps that branch on a value.',
      ),
      StudioShot(
        'assets/studio_shots/backend-function.png',
        'The Backend section with the placeOrder function open and a Call '
            'step selected, and the '
            'backend functions the project wrote in code listed underneath '
            'by the address each answers',
        caption:
            'The Backend section builds one and lists the ones your '
            'code already declares.',
      ),
      Body(
        'Export writes this backend function, and nothing in it refers '
        'to the builder:',
      ),
      CodeBlock(<String>[
        "import 'package:dartvel_core/dartvel.dart';",
        '',
        '// Exported from Dartvel Studio. Ordinary backend function:',
        '// edit freely, the builder is no longer involved.',
        '@DVBackendFunction()',
        "@pragma('vm:entry-point')",
        'Future<String> _welcomeCustomer(String email, bool wantsNews) => welcomeCustomerBody(email, wantsNews);',
        '',
        'Future<String> welcomeCustomerBody(String email, bool wantsNews) async {',
        "  final subject = 'Thanks for joining Oakline Coffee';",
        '  final receipt = await sendWelcome(to: email, subject: subject);',
        '  if (wantsNews == true) {',
        '    await addToNewsletter(email: email);',
        '  }',
        '  return receipt;',
        '}',
      ]),
      Body(
        'A frontend function built in the Frontend section calls it '
        'through the generated client:',
      ),
      CodeBlock(<String>[
        "import '../dartvel_client/dartvel_client.dart';",
        '',
        '// Exported from Dartvel Studio. Ordinary frontend function:',
        '// it runs in the app, and calls backend functions through',
        '// the generated client. Edit freely, the builder is no',
        '// longer involved.',
        'Future<String> joinOakline(String email, bool wantsNews) async {',
        '  final receipt = await welcomeCustomer(email: email, wantsNews: wantsNews);',
        '  return receipt;',
        '}',
      ]),
      Objection(
        'What if a step names an action that does not exist?',
        'The run stops and names the step. A missing variable does the same, '
            'so a typo never sends mail to nobody and reports success.',
      ),
    ],
  ),
  Section(
    dark: true,
    children: <Widget>[
      Eyebrow('STUDIO PRO', onDark: true),
      Heading(
        'Studio Pro adds Figma import, revision history and team approval.',
        onDark: true,
      ),
      Bullets(onDark: true, <String>[
        'Studio Pro is built and comes with Dartvel Cloud plans, but Cloud does not offer it yet.',
        'There is nothing separate to buy, and it is not in your web-server '
            'binary.',
        'Each Pro feature adds a section to Studio, so the free Studio '
            'never shows a tab it cannot open.',
      ]),
    ],
  ),
  Section(
    tint: true,
    children: <Widget>[
      Eyebrow('ALSO IN STUDIO PRO'),
      Heading('Bring in a design, reuse it and review it as a team.'),
      DVBox.grid(
        <Widget>[
          SiteCard(
            'Figma import',
            'Every top-level frame becomes a page. Auto-layout, type, '
                'shadows, gradients and icons come through, and images are '
                'downloaded before Figma\'s links expire.',
            built: true,
          ),
          SiteCard(
            'Revision history',
            'Every save is numbered and credited. Compare a revision with the '
                'page, then restore it.',
            built: true,
          ),
          SiteCard(
            'Multi-user editing and approval',
            'Editors see each other\'s changes over a transport you connect. '
                'An editor\'s Deploy waits for an approver, and both are in '
                'the audit trail.',
            built: true,
          ),
          SiteCard(
            'Enterprise SSO',
            'SAML, SCIM provisioning and directory sync for your team.',
            built: false,
          ),
        ],
        columns: 3,
        spacing: 16,
      ),
    ],
  ),
  Section(
    tint: true,
    children: <Widget>[
      Eyebrow('THE SCREENS'),
      Heading('Pictures of each Studio screen, taken from a running Studio.'),
      Body(
        'Studio has $kStudioScreenCount screens, each at its own address. '
        'The pictures below were taken on $kStudioShotsDate by `dartvel '
        'capture studio` against a web-server binary: it signs in, clicks '
        'each item on the rail and photographs what is on screen.',
      ),
      Body(
        'Activity, Analytics, API, Backups, Components, Entitlements, Forms, '
        'GitHub, Media, Outbox, Platforms, Policies, Redirects, Shortcuts and '
        'Translations have no picture yet. Nothing retakes the pictures automatically, so a screen '
        'changed since that date can look different.',
      ),
      StudioSectionGallery(),
    ],
  ),
  Section(
    children: <Widget>[
      Eyebrow('WHERE STUDIO STANDS'),
      Heading(
        'Studio is a page builder and a project console. It is not yet a '
        'design tool.',
      ),
      Bullets(<String>[
        'The parity file compares Studio with Figma, Webflow, Bubble and '
            'Power Apps in ${kStudioParityDone + kStudioParityPartial + kStudioParityMissing} '
            'rows: $kStudioParityDone done, $kStudioParityPartial partial and '
            '$kStudioParityMissing missing.',
        'Missing today: multiplayer cursors, comments on the canvas, '
            'component variants, prototype flows, design tokens, animations '
            'and vector editing.',
        'Every row names the file that carries it, and nothing is marked '
            'done because a demo of it exists.',
      ]),
      Objection(
        'Can I build a whole site with it?',
        'It builds pages, data models and functions today, and exports a '
            'page as ordinary Dart. Check the rows you depend on before you '
            'plan around it.',
      ),
      DVBox.wrapLine(<Widget>[
        ExternalLink('Read the parity file', kStudioParityUrl),
        GhostLink('Read the Studio guide', '/docs/studio'),
      ], spacing: 12),
    ],
  ),
  Section(
    children: <Widget>[
      Eyebrow('START'),
      Heading('Open the free Studio on your own app today.'),
      CodeBlock(<String>[
        'dartvel create shop',
        'cd shop && dartvel build web-server',
      ]),
      Objection(
        'Do I need Pro to build pages visually?',
        'No. The page builder, model records and code export are free with '
            'every Dartvel project.',
      ),
      DVBox.wrapLine(<Widget>[
        PrimaryLink('Create your first app', '/docs'),
        GhostLink('Deploy the web-server binary', '/docs/deploying'),
      ], spacing: 12),
    ],
  ),
], spacing: 0);
