import 'package:material_ui/material_ui.dart';

import '../../components/versus.dart' show kCloudToday;
import '../../dartvel_client/dartvel_client.dart';

@DVPage(
  title: 'Ruby on Rails for Flutter',
  description:
      'Ruby on Rails for Flutter: convention over configuration for '
      'a Flutter app. Pages are files, models generate their own client, '
      'forms and admin, and one command builds and deploys.',
  showAppBar: false,
  sitemap: DVPageSitemap(
    priority: 0.9,
    changeFrequency: DVSitemapChangeFrequency.monthly,
  ),
)
@pragma('vm:entry-point')
Widget _vsRailsPage(BuildContext context) => const SiteScroll(<Widget>[
  Section(
    grain: true,
    children: <Widget>[
      Eyebrow('RUBY ON RAILS FOR FLUTTER'),
      Heading(
        'Rails conventions, for an app that also runs on a phone.',
        level: 1,
      ),
      Body(
        "Rails' bet was that most of the decisions in a web "
        'application are not worth making twice, so the framework '
        'makes them and you write the part that is yours. Dartvel '
        'takes the same bet for Flutter: where the file lives is the '
        'route, the model is the schema and the client and the form '
        'and the admin screen, and one command runs the generators.',
      ),
      CodeBlock(<String>[
        'lib/pages/index.dart            ->  /',
        'lib/pages/articles/index.dart   ->  /articles',
        'lib/pages/articles/[slug].dart  ->  /articles/:slug',
        '',
        'dartvel dev     # generate, serve, hot reload, QR code',
        'dartvel build web-server   # one file to deploy',
      ]),
    ],
  ),
  Section(
    tint: true,
    children: <Widget>[
      Eyebrow('THE SAME IDEAS'),
      Heading('What you reach for in Rails, and what it is here.'),
      DocsTable(
        columns: <String>['', 'Rails', 'Dartvel'],
        rows: <List<String>>[
          <String>[
            'Routing',
            'config/routes.rb',
            'The file path. Moving a page breaks every link to it',
          ],
          <String>[
            'Data models',
            'Active Record',
            '@DVModel: schema, client, form and admin from one class',
          ],
          <String>[
            'Migrations',
            'Written by rails generate model, applied by rails db:migrate',
            'Generated from the model class',
          ],
          <String>[
            'Generators',
            'rails generate, including scaffold: model, migration, controller, views and forms',
            '`dartvel dev` regenerates on save',
          ],
          <String>[
            'Background jobs',
            'Active Job on Solid Queue, the default since Rails 8',
            'DV.Jobs, DV.Queues, @DVJob',
          ],
          <String>['Mail', 'Action Mailer', 'DV.Notifications.mail'],
          <String>[
            'Auth',
            '`bin/rails generate authentication`, a generator since Rails 8 that writes login and password reset and no sign-up',
            'Sessions, passkeys, OAuth sign-in, SAML, LDAP, second factors',
          ],
          <String>[
            'Admin',
            'None built in; ActiveAdmin or Avo',
            'Studio, in your own binary, free',
          ],
          <String>[
            'Views',
            'ERB and Hotwire',
            'Flutter pages: web, phone, desktop and TV',
          ],
          <String>[
            'Strong parameters',
            'params.expect and permit in the controller',
            'Typed function arguments, checked by the compiler',
          ],
          <String>[
            'Deployment',
            'Kamal 2, preconfigured in a new app, deploys over SSH to a Linux server and installs Docker there if it is missing',
            'One binary from `dartvel build web-server`, on a machine you run or on Dartvel Cloud',
          ],
        ],
      ),
    ],
  ),
  Section(
    children: <Widget>[
      Eyebrow('CONVENTION'),
      Heading('One class, and the boring files are already written.'),
      Body(
        'A model declares fields. From that come the table, the '
        'typed client, a form with an input per field, a table '
        'widget, an admin screen and, unless you opt out, '
        'public pages with their own sitemap entries. rails generate '
        'scaffold writes much of the same once, as files you then '
        'own and edit; here they are regenerated from the class '
        'whenever it changes.',
      ),
      CodeBlock(<String>[
        '@DVModel()',
        'class const _Article({',
        '  required final String slug,',
        '  @DVModel.pageTitle() required final String title,',
        '  @DVModel.mainContent() required final String body,',
        '});',
      ]),
      Bullets(<String>[
        'The generated page is Article.Page(...), with .async, .signal '
            'and .fromId variants.',
        'Models publish change streams to watchers in the same '
            'process. Carrying a change to another server or a phone '
            'is not built yet.',
        'Forms come from the fields: Article.Form() creates a record '
            'and article.Form() edits one, and saving is what the form '
            'does. @DVModel.validate and @DVModel.uniqueField set the '
            'rules a write has to meet.',
      ]),
    ],
  ),
  Section(
    tint: true,
    children: <Widget>[
      Eyebrow('HONESTLY'),
      Heading('Where Rails is ahead today.'),
      Bullets(<String>[
        'Rails has been around for over twenty years, and its guides '
            'document a large set of built-in frameworks.',
        'A new Rails 8 app comes with Solid Queue, Solid Cache, Solid '
            'Cable and Kamal, and Rails ships an authentication '
            'generator, so jobs, caching, WebSockets and deployment '
            'need no extra service.',
        'For a server-rendered website, ERB and Hotwire are far less '
            'machinery than compiling a Flutter application.',
        'Kamal deploys a Rails app to any Linux server you can reach '
            'over SSH. A Dartvel deployment is one binary, which is '
            'simple and newer.',
        'Rails reaches phones too, through Hotwire Native, which wraps '
            'the web app in native iOS and Android shells.',
        kCloudToday,
      ]),
      VersusFair(
        'Rails is not a Flutter framework and does not claim '
        'to be. The comparison is here because "Rails for Flutter" is '
        'what people type when they mean: I want the conventions, the '
        'generators and the batteries, for the app I am actually '
        'building.',
      ),
      DVBox.wrapLine(<Widget>[
        PrimaryLink('Start an app', '/docs'),
        GhostLink('Routing', '/docs/routing'),
        GhostLink('Forms', '/docs/forms'),
      ], spacing: 12),
      VersusChecked('Rails', 'https://guides.rubyonrails.org/', '2026-12-10'),
    ],
  ),
  Section(children: <Widget>[VersusMore(current: '/vs/rails')]),
], spacing: 0);
