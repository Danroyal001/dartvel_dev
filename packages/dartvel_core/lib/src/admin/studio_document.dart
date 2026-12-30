/// Every Studio screen, and everything in it, as a document of its own.
///
/// Studio used to be served as the application's shell with nothing in it:
/// an empty `<body>` that the Flutter app painted over once it booted. That
/// left three things broken at once. A printer got a blank sheet, because a
/// canvas prints as one bitmap. A reader whose browser will not run the app
/// got nothing at all. And Ctrl+F had no text to match, so find over Studio
/// -- the screen a person spends their day in -- found nothing at all.
///
/// So a Studio page is rendered like every other page of the application, by
/// the same `dvRenderRoutePage`, from the same data Studio's own API reads:
/// the project's graph and its models. This file is the document model, the
/// screens it knows, and the markup.
///
/// Two things it deliberately does not carry.
///
/// A sensitive value. A model's document carries the page of records its
/// address lists (and the record it opens), because the page is served only
/// to a session Studio admits and is what that person sees on screen anyway;
/// a field marked `@DVModel.sensitiveField()` is named and typed like any
/// other, a schema being nobody's secret, but its values never reach the
/// page source.
///
/// Anything about who may open Studio. The rail lists the Team screen, and
/// the document says what it is for; the grants behind it are the API's to
/// answer, to the caller the grant admits.
library;

import 'dart:convert';

import 'studio_activity.dart' show DVStudioActivityKind;
import 'studio_api.dart' show DVStudioFieldSpec, DVStudioModelSpec;
import 'studio_site.dart' show DVStudioPageKind, DVStudioSitePage;
import 'studio_platforms.dart' show dvStudioSlotHelp, dvStudioSlotLabel;
import 'studio_modules.dart' show dvStudioModuleStateLabel;
import 'studio_backups.dart'
    show dvBackupContents, dvBackupScheduleText, dvBackupSize;
import '../web/document_slots.dart' show DVDocumentSlot;
import '../web/asset_source.dart';
import '../web/document_fields.dart';

/// One of Studio's screens: the id it is addressed by, the name a person
/// reads, and what it is for.
///
/// Named `Spec` and not `DVStudioScreen` because the Studio screen itself is
/// a Flutter widget in `dartvel_flutter`, and an application that imports
/// both barrels has to be able to name both.
class DVStudioScreenSpec {
  const DVStudioScreenSpec({
    required this.id,
    required this.label,
    required this.summary,
    this.query = false,
  });

  /// Whether the address's query is part of what the screen shows: a
  /// filtered view (`<mount>/activity?kind=sign-in`) is a view of its own,
  /// with a URL that can be bookmarked and shared. False for a screen a
  /// query means nothing to.
  final bool query;

  /// The id Studio's own rail uses for this screen, and the last segment of
  /// the URL that opens it.
  final String id;

  /// What the rail calls it, and what the document's `<h1>` says.
  final String label;

  /// One sentence, for somebody reading the document and not the app: a
  /// printer, a crawler, a reader with scripting off. Written as what the
  /// screen is rather than as what it is called.
  final String summary;

  /// The URL of this screen under [mount].
  String path(String mount) => '$mount/$id';

  @override
  String toString() => 'DVStudioScreenSpec($id)';
}

/// Every screen free Studio has, in the order its rail puts them.
///
/// The ids are the ones `dartvel_flutter`'s `dvStudioServerSections` and
/// `DVStudioScreenSpec` use, and the two are held to each other by a test: a
/// screen this list names that the rail does not have would be a link to
/// nowhere, and a screen the rail has that this list does not is a screen a
/// crawler, a printer and a reader with scripting off never hear about.
///
/// Two screens are deliberately missing, because they exist only for a
/// project that declared something: `flags`, for an application with feature
/// flags, and `operations`, for one with alerting or incidents. A server
/// cannot know either -- they are wired at run time -- so printing a link to
/// them on a project that has none would be printing a dead link. Their URLs
/// still work on a project that has them, because the client is what knows.
///
/// `pages` is the mount itself: `<mount>` and `<mount>/pages` are the same
/// screen, so the first address a person is given is not a special case.
const List<DVStudioScreenSpec> dvStudioScreens = <DVStudioScreenSpec>[
  DVStudioScreenSpec(
    id: 'pages',
    label: 'Pages',
    summary:
        'Every page this application answers, and the canvas that draws '
        'one of them.',
  ),
  DVStudioScreenSpec(
    id: 'components',
    label: 'Components',
    summary:
        'Parts of a page designed once and put on any page of this '
        'application.',
  ),
  DVStudioScreenSpec(
    id: 'shortcuts',
    label: 'Shortcuts',
    summary: 'The keys this application answers, set without code.',
  ),
  DVStudioScreenSpec(
    id: 'models',
    label: 'Data',
    summary:
        'Every data model in this application, its fields, and its '
        'records.',
  ),
  DVStudioScreenSpec(
    id: 'routes',
    label: 'Site map',
    summary:
        'Every route this application answers, compiled from source and '
        'stored here.',
  ),
  DVStudioScreenSpec(
    id: 'media',
    label: 'Media',
    summary:
        'The pictures and files this application keeps, to upload, '
        'describe, reuse on its pages and delete.',
  ),
  DVStudioScreenSpec(
    id: 'redirects',
    label: 'Redirects',
    summary:
        'Old addresses of this site and where each one now sends a '
        'visitor, changed here without a rebuild.',
  ),
  DVStudioScreenSpec(
    id: 'frontend',
    label: 'Frontend',
    summary: 'The functions the pages of this application call.',
  ),
  DVStudioScreenSpec(
    id: 'functions',
    label: 'Backend',
    summary:
        'The functions this application answers for, and the steps each '
        'one runs.',
  ),
  DVStudioScreenSpec(
    id: 'analytics',
    label: 'Analytics',
    summary:
        'Which pages people read, where they came from, and which links '
        'and buttons they press, counted with their consent.',
  ),
  DVStudioScreenSpec(
    id: 'translations',
    label: 'Translations',
    summary:
        'The words of this application in every language it speaks, what '
        'each language is missing, and changes made without a rebuild.',
  ),
  DVStudioScreenSpec(
    id: 'modules',
    label: 'Modules',
    summary: 'The modules this application mounts, and what each one adds.',
  ),
  DVStudioScreenSpec(
    id: 'jobs',
    label: 'Tasks',
    summary:
        'The background tasks this application runs, and where each '
        'one is declared.',
  ),
  DVStudioScreenSpec(
    id: 'queues',
    label: 'Queue',
    summary: 'The queues those tasks run on.',
  ),
  DVStudioScreenSpec(
    id: 'cache',
    label: 'Cache',
    summary: 'What this application keeps in its cache, and for how long.',
  ),
  DVStudioScreenSpec(
    id: 'outbox',
    label: 'Outbox',
    summary:
        'The mail and notifications this application sent, and to whom.',
  ),
  DVStudioScreenSpec(
    id: 'policies',
    label: 'Policies',
    summary:
        'Who may do what: every permission rule this application '
        'registered, and the data models that sync.',
  ),
  DVStudioScreenSpec(
    id: 'entitlements',
    label: 'Entitlements',
    summary:
        'Who holds which paid feature, and the events this application '
        'recorded, from its local providers.',
  ),
  DVStudioScreenSpec(
    id: 'backups',
    label: 'Backups',
    summary:
        "Copies of this application's data and files: when they are "
        'taken, how many are kept, and putting one back.',
  ),
  DVStudioScreenSpec(
    id: 'platforms',
    label: 'Platforms',
    summary:
        'Settings that belong to one platform, such as the HTML every web '
        'page carries in its head and at the edges of its body.',
  ),
  DVStudioScreenSpec(
    id: 'repository',
    label: 'GitHub',
    summary:
        "This application's studio folder, as a diff, a pull request or a "
        'push.',
  ),
  DVStudioScreenSpec(
    id: 'forms',
    label: 'Forms',
    summary:
        'The spam protection every form of this application has: a hidden '
        'field, the least time a person takes, and a captcha when one is '
        'chosen, changed without a rebuild.',
  ),
  DVStudioScreenSpec(
    id: 'api-keys',
    label: 'API',
    summary:
        'Keys that let other sites and apps read the data models this '
        'application opens to them, made and taken back here.',
  ),
  DVStudioScreenSpec(
    id: 'access',
    label: 'Team',
    summary: 'Who may open Studio for this application.',
  ),
  DVStudioScreenSpec(
    id: 'activity',
    label: 'Activity',
    summary:
        'What was done to this application and by whom: edits, publishing, '
        'data changes, sign-ins, settings and access.',
    query: true,
  ),
];

/// The screen [id] names, or null when it names none.
const Map<String, String> dvStudioScreenAliases = <String, String>{
  'data': 'models',
  'sitemap': 'routes',
  'team': 'access',
};

DVStudioScreenSpec? dvStudioScreenFor(String id) {
  id = dvStudioScreenAliases[id] ?? id;
  for (final DVStudioScreenSpec screen in dvStudioScreens) {
    if (screen.id == id) return screen;
  }
  return null;
}

/// The two pages a caller who may not see the rest of Studio still gets.
///
/// Not screens: they are in [dvStudioScreens]'s sense the exceptions to it,
/// and are written by name where they are served rather than listed in a rail
/// neither of them draws. A signed-out visitor is told what Studio is and
/// nothing about what is behind it -- a document that listed the project's
/// screens and their names would describe the project to the one person who
/// is not allowed to see it.
const DVStudioScreenSpec dvStudioSignInScreen = DVStudioScreenSpec(
  id: 'login',
  label: 'Sign in to Studio',
  summary:
      "Studio is this application's own editor: its pages, its data, its "
      'backend and who may reach them.',
);

/// The first run: the owner has a printed password and no account yet.
const DVStudioScreenSpec dvStudioSetupScreen = DVStudioScreenSpec(
  id: 'setup',
  label: 'Set up Studio',
  summary:
      'Studio needs an owner before anybody can open it. This is where that '
      'account is made.',
);

/// A fresh deployment: no Studio owner, and a setup code in the server's log.
const DVStudioScreenSpec dvStudioClaimScreen = DVStudioScreenSpec(
  id: 'claim',
  label: 'Claim Studio',
  summary:
      'Studio has no owner yet. Enter the setup code this server printed in '
      'its log when it started, then sign in or create the account that will '
      'own Studio.',
);

/// The setup page once somebody holds a Studio grant.
const DVStudioScreenSpec dvStudioOwnedScreen = DVStudioScreenSpec(
  id: 'owned',
  label: 'Studio already has an owner',
  summary: 'Sign in to open Studio. The owner can let more people in.',
);

/// The setup page with no owner and no setup code waiting.
const DVStudioScreenSpec dvStudioUnclaimedScreen = DVStudioScreenSpec(
  id: 'unclaimed',
  label: 'Studio has no owner yet',
  summary:
      'Print a setup code on the server with dartvel admin setup-code, then '
      'come back to this page.',
);

/// A path under [mount], resolved: the screen it names and the object in it.
///
/// `<mount>` and `<mount>/pages` are the same screen with no object, so the
/// first address a person is given is not a special case. An object is every
/// segment after the screen's own, which is what lets a page be addressed by
/// the route it answers -- `/__studio/pages/products/:slug` -- without a
/// second scheme for paths.
class DVStudioTarget {
  const DVStudioTarget({required this.screen, this.object = const <String>[]});

  final DVStudioScreenSpec screen;

  /// The segments naming what is open inside [screen], empty for the screen
  /// itself.
  final List<String> object;

  /// The URL this target is at, under [mount].
  String path(String mount) => object.isEmpty
      ? screen.path(mount)
      : '$mount/${screen.id}/${object.join('/')}';

  /// What was asked for, as one name: a model, a route, a function.
  String get objectName => object.join('/');
}

/// The screen and object [route] under [mount] names, or null when it names
/// neither -- a path nobody has, a file, an API call. Null rather than a
/// guess, so a scanner walking the mount gets the application's own answer
/// instead of a Studio page for every path it tries.
DVStudioTarget? dvStudioTargetFor(String route, {required String mount}) {
  if (route == mount || route == '$mount/') {
    return DVStudioTarget(screen: dvStudioScreens.first);
  }
  final String prefix = '$mount/';
  if (!route.startsWith(prefix)) return null;
  final List<String> segments = <String>[
    for (final String raw in route.substring(prefix.length).split('/'))
      if (raw.isNotEmpty) Uri.decodeComponent(raw),
  ];
  if (segments.isEmpty) return null;
  final DVStudioScreenSpec? screen = dvStudioScreenFor(segments.first);
  if (screen == null) return null;
  return DVStudioTarget(screen: screen, object: segments.sublist(1));
}

/// One thing a document lists, and the URL that opens it.
class DVStudioRow {
  const DVStudioRow({
    required this.label,
    required this.href,
    this.detail,
    this.extra,
    this.more = const <String>[],
    this.head = false,
  });

  /// The columns after the third, for a screen with more to say per row.
  final List<String> more;

  /// What a person reads.
  final String label;

  /// Where it is, as a Studio URL.
  final String href;

  /// What else is known about it, in a second column.
  final String? detail;

  /// A third column, for a screen that has three things to say about a row.
  final String? extra;

  /// Whether this row is the screen's own heading rather than a list entry:
  /// what a model's field is, when the document is about one model.
  final bool head;
}

/// A column of a table in a Studio document.
class DVStudioColumn {
  const DVStudioColumn(this.label);
  final String label;
}

/// What a server knows about the project, for the documents it writes.
///
/// Read from the graph the build writes beside Studio and from the models the
/// backend compiled, which are the two places a server knows any of this from.
/// Everything is optional: a graph missing, unreadable or empty leaves the
/// document shorter rather than failing the request.
class DVStudioProjectData {
  const DVStudioProjectData({
    this.compiled = const <Map<String, Object?>>[],
    this.pages = const <DVStudioSitePage>[],
    this.models = const <DVStudioModelSpec>[],
    this.functions = const <String>[],
    this.jobs = const <String>[],
    this.queues = const <String>[],
    this.modules = const <String>[],
    this.moduleStates = const <Map<String, Object?>>[],
    this.platforms = const <String, Object?>{},
    this.media,
    this.records,
    this.analytics,
    this.policies = const <String>[],
    this.redirects,
    this.backups,
    this.activity,
    this.translations,
    this.translationEntries,
  });

  /// Every permission rule the running server registered, for the Policies
  /// screen (`DVAuthAuthorization.registeredPolicies`).
  final List<String> policies;

  /// The Redirects screen's list (see `dvStudioRedirectsList`): the
  /// stored redirects and the ones from the project's settings, or null
  /// where the server has none to show.
  final Map<String, Object?>? redirects;
  /// The Backups screen's data (see `dvStudioBackupsReport`), or null where
  /// the server has none to show.
  final Map<String, Object?>? backups;

  /// The Activity screen's first page of entries, or the one entry its
  /// address names (see `dvStudioActivityReport`), or null where the server
  /// has none to show.
  final Map<String, Object?>? activity;

  /// Every language with its counts (`dvStudioTranslationsSummary`), for
  /// the Translations screen; null where the server did not read them.
  final Map<String, Object?>? translations;

  /// One language's keys, `{locale, entries}` as the Translations API
  /// answers `translations/<locale>`, for that language's document.
  final Map<String, Object?>? translationEntries;
  /// The files the Media screen lists, as its API answers them
  /// (`DVStudioMediaFile.toJson`), or null where the server read none.
  final List<Map<String, Object?>>? media;

  /// A data model's page of records and the record the address opens, as
  /// `DVStudioApi.recordsForDocument` answers them, or null where the
  /// server read none.
  final Map<String, Object?>? records;

  /// The interaction counts for the Analytics screen (see
  /// `DVInteractionStore.report`), or null where the server has none to show.
  final Map<String, Object?>? analytics;

  /// The routes a build compiled, as the graph writes them.
  ///
  /// Kept in the graph's own shape rather than resolved here, because the
  /// pages stored beside them are in the database and the two are composed
  /// into [pages] by whoever holds both.
  final List<Map<String, Object?>> compiled;

  /// Every page the application answers, compiled and stored.
  final List<DVStudioSitePage> pages;

  /// Every data model, compiled or designed here.
  final List<DVStudioModelSpec> models;

  /// The names of the functions the application answers for.
  final List<String> functions;

  /// The names of its background tasks.
  final List<String> jobs;

  /// The queues its tasks run on.
  final List<String> queues;

  /// The modules it mounts.
  final List<String> modules;

  /// Every module the running server holds, with its state and settings, as
  /// the Modules screen's API answers them (`dvStudioModulesState`).
  final List<Map<String, Object?>> moduleStates;

  /// `dartvel.platforms` as the build wrote it into the graph: the settings
  /// per platform, where they are written (`source`), and the text of each
  /// snippet file (`files`).
  final Map<String, Object?> platforms;

  /// The project data the build's [root] graph describes, read fresh so a
  /// build that ran while the server was up is what the documents say.
  ///
  /// A graph that is missing, unreadable or not an object is no data rather
  /// than an exception: a Studio page that threw would answer an operator's
  /// screen with a 500 for a file the build writes. [pages] is left empty
  /// here, because composing it needs the stored documents too and that is
  /// the caller's to ask for.
  static DVStudioProjectData fromGraph(String root) {
    Object? decoded;
    try {
      final DVAssetFile? file = DVAssetSources.at(root).file('graph.json');
      if (file == null) return const DVStudioProjectData();
      decoded = jsonDecode(utf8.decode(file.bytes()));
    } on Object {
      return const DVStudioProjectData();
    }
    if (decoded is! Map) return const DVStudioProjectData();
    List<Map<String, Object?>> maps(String key) => <Map<String, Object?>>[
      for (final Object? entry
          in ((decoded as Map)[key] as List?) ?? const <Object?>[])
        if (entry is Map) entry.cast<String, Object?>(),
    ];
    List<String> named(String key, String field) => <String>[
      for (final Map<String, Object?> entry in maps(key))
        '${entry[field] ?? ''}',
    ].where((String name) => name.isNotEmpty).toList();
    return DVStudioProjectData(
      compiled: maps('routes'),
      functions: named('functions', 'name'),
      jobs: named('jobs', 'name'),
      queues: <String>{
        for (final Map<String, Object?> job in maps('jobs'))
          if (job['queue'] is String) '${job['queue']}',
      }.where((String queue) => queue.isNotEmpty).toList(),
      modules: <String>[
        for (final Map<String, Object?> module in maps('modules'))
          '${module['name'] ?? module['id'] ?? ''}',
      ].where((String name) => name.isNotEmpty).toList(),
      platforms: decoded['platforms'] is Map
          ? (decoded['platforms']! as Map).cast<String, Object?>()
          : const <String, Object?>{},
    );
  }
}

/// A Studio document: the markup a screen is served with, and the plain
/// lines it is made of.
///
/// [html] is what the page is rendered from. [text] is the same content with
/// the markup taken off, which is what the route's own metadata carries and
/// what a tool with neither reads.
class DVStudioDocument {
  const DVStudioDocument({
    required this.heading,
    required this.html,
    required this.text,
  });

  /// What the document's `<h1>` says: the screen's own name, or the object's
  /// when one is open. It is also the tab's title, so a person with eleven
  /// Studio tabs open can tell them apart.
  final String heading;

  final String html;
  final List<String> text;
}

const HtmlEscape _escape = HtmlEscape(HtmlEscapeMode.element);

/// The document for [target]: the object it names where the project has one,
/// and its screen otherwise.
///
/// An object nobody has is not an error. A link somebody wrote by hand, or a
/// list that has changed since it was printed, opens the screen rather than
/// answering "no such thing" -- the screen is a real page and a 404 for a
/// name Studio cannot resolve makes a stale bookmark look like a broken
/// Studio.
DVStudioDocument dvStudioDocumentFor(
  DVStudioTarget target, {
  required String mount,
  required DVStudioProjectData data,
  List<DVStudioModelSpec> models = const <DVStudioModelSpec>[],
  bool navigation = true,
}) {
  final DVStudioDocument? object = target.object.isEmpty
      ? null
      : _objectDocument(
          target,
          mount: mount,
          data: data,
          models: models,
          navigation: navigation,
        );
  return object ??
      _screenDocument(target, mount: mount, data: data, navigation: navigation);
}

/// The screen itself: what it is for, and everything the server knows is in
/// it, each with its own URL.
DVStudioDocument _screenDocument(
  DVStudioTarget target, {
  required String mount,
  required DVStudioProjectData data,
  required bool navigation,
}) {
  final DVStudioScreenSpec screen = target.screen;
  final StringBuffer html = StringBuffer()
    ..writeln(navigation ? _rail(target, mount) : '')
    ..writeln('<h1>${_escape.convert(screen.label)}</h1>')
    ..writeln('<p>${_escape.convert(screen.summary)}</p>');
  final List<String> text = <String>[screen.label, screen.summary];

  // The sign-in and the setup are forms, and their documents carry the
  // fields, under the labels the Studio app draws them with, so a person can
  // start typing before the app has painted and the app takes over what was
  // typed (see document_fields.dart). Signing in still needs the app: the
  // auth endpoints require the CSRF header its transport sends.
  // The setup page's state, for the app that draws it: read on its first
  // frame, so it never draws the wrong state or asks the server first.
  final String? setupState = _setupStates[screen.id];
  if (setupState != null) {
    html.writeln('<div hidden data-dv-studio-setup="$setupState"></div>');
  }
  final List<(String, String, String)>? fields = _formFields[screen.id];
  if (fields != null) {
    for (final (String label, String type, String complete) in fields) {
      html.writeln(dvDocumentField(
        type: type,
        label: label,
        id: 'dv-studio-${screen.id}-${fields.indexOf((label, type, complete))}',
        autocomplete: complete,
      ));
      text.add(label);
    }
    // The form's honeypot (dartvel.forms); not part of the page's text.
    html.writeln(dvDocumentTrap(id: 'dv-studio-${screen.id}-trap'));
  }

  // What the server knows is inside this screen, as a table with a header
  // row: the one shape a screen reader reads a set of named values
  // correctly, and the one that prints.
  void table(
    String caption,
    List<DVStudioColumn> columns,
    List<DVStudioRow> rows,
  ) {
    html..writeln('<h2>${_escape.convert(caption)}</h2>');
    if (rows.isEmpty) {
      html.writeln('<p>Nothing here yet.</p>');
      text
        ..add(caption)
        ..add('Nothing here yet.');
      return;
    }
    html.writeln('<table>');
    html.writeln('<caption>${_escape.convert(caption)}</caption>');
    html.writeln('<thead><tr>');
    for (final DVStudioColumn column in columns) {
      html.writeln('<th scope="col">${_escape.convert(column.label)}</th>');
    }
    html.writeln('</tr></thead>');
    html.writeln('<tbody>');
    for (final DVStudioRow row in rows) {
      html.writeln('<tr>');
      final String name = row.href.isEmpty
          ? _escape.convert(row.label)
          : '<a href="${_escape.convert(row.href)}">'
                '${_escape.convert(row.label)}</a>';
      // A row's own name is its row header, so a reader saying "Product"
      // reaches the row it is in rather than a list of words.
      html.write(row.head ? '<th scope="row">$name</th>' : '<td>$name</td>');
      for (int i = 0; i < columns.length - 1; i++) {
        html.writeln(
          '<td>${_escape.convert(switch (i) {
            0 => row.detail ?? '',
            1 => row.extra ?? '',
            _ => i - 2 < row.more.length ? row.more[i - 2] : '',
          })}</td>',
        );
      }
      html.writeln('</tr>');
      text
        ..add(row.label)
        ..add(row.detail ?? '')
        ..add(row.extra ?? '')
        ..addAll(row.more);
    }
    html
      ..writeln('</tbody>')
      ..writeln('</table>');
  }

  const DVStudioColumn name = DVStudioColumn('Name');
  switch (screen.id) {
    case 'pages':
    case 'routes':
      final String child = screen.id;
      table(
        screen.id == 'pages' ? 'Pages' : 'Routes',
        <DVStudioColumn>[
          const DVStudioColumn('Route'),
          const DVStudioColumn('Page'),
          const DVStudioColumn('Kind'),
        ],
        <DVStudioRow>[
          for (final DVStudioSitePage page in data.pages)
            DVStudioRow(
              // The URL a page is at is the URL that opens it in Studio:
              // the page's own route is an object's name, not an escape.
              label: page.path,
              href: page.path == '/'
                  ? '$mount/$child'
                  : '$mount/$child/${Uri.encodeComponent(page.path.substring(1))}',
              // The route is what names a row, so it is the row's header:
              // a reader saying "/products/:slug" lands in that row rather
              // than on a word in a line of words.
              head: true,
              // Whatever the source called the page, which is not always a
              // person-facing title and never markup.
              detail: page.title ?? page.page,
              extra: _kind(page.kind),
            ),
        ],
      );
    case 'models':
      table(
        'Models',
        <DVStudioColumn>[name, const DVStudioColumn('Fields')],
        <DVStudioRow>[
          for (final DVStudioModelSpec model in data.models)
            DVStudioRow(
              label: model.id,
              href: '$mount/models/${Uri.encodeComponent(model.id)}',
              detail: '${model.fields.length} fields',
            ),
        ],
      );
    case 'functions':
    case 'frontend':
      table(
        screen.label,
        <DVStudioColumn>[name],
        <DVStudioRow>[
          for (final String function in data.functions)
            if (screen.id == 'functions')
              DVStudioRow(
                label: function,
                href: '$mount/functions/${Uri.encodeComponent(function)}',
              )
            else
              DVStudioRow(label: function, href: ''),
        ],
      );
    case 'jobs':
      table(
        'Tasks',
        <DVStudioColumn>[name],
        <DVStudioRow>[
          for (final String job in data.jobs)
            DVStudioRow(
              label: job,
              href: '$mount/jobs/${Uri.encodeComponent(job)}',
            ),
        ],
      );
    case 'queues':
      table(
        'Queues',
        <DVStudioColumn>[name],
        <DVStudioRow>[
          for (final String queue in data.queues)
            DVStudioRow(
              label: queue,
              href: '$mount/queues/${Uri.encodeComponent(queue)}',
            ),
        ],
      );
    case 'modules':
      // The build's modules, then any the running server holds that the
      // graph does not name, each with the state the server says it is in.
      Map<String, Object?>? live(String id) => data.moduleStates
          .where((Map<String, Object?> m) => m['id'] == id)
          .firstOrNull;
      final List<String> ids = <String>[
        ...data.modules,
        for (final Map<String, Object?> m in data.moduleStates)
          if (!data.modules.contains('${m['id']}')) '${m['id']}',
      ];
      table(
        'Modules',
        <DVStudioColumn>[
          name,
          const DVStudioColumn('State'),
          const DVStudioColumn('Can be switched off'),
        ],
        <DVStudioRow>[
          for (final String module in ids)
            DVStudioRow(
              label: '${live(module)?['name'] ?? module}',
              href: '$mount/modules/${Uri.encodeComponent(module)}',
              head: true,
              detail: live(module) == null
                  ? null
                  : dvStudioModuleStateLabel(live(module)!),
              extra: live(module) == null
                  ? null
                  : live(module)!['required'] == true
                      ? 'No, required'
                      : 'Yes',
            ),
        ],
      );
    case 'policies':
      table(
        'Permission rules',
        <DVStudioColumn>[name],
        <DVStudioRow>[
          for (final String policy in data.policies)
            DVStudioRow(label: policy, href: '', head: true),
        ],
      );
    case 'backups':
      final Map<String, Object?>? report = data.backups;
      if (report == null || report['available'] != true) {
        final String why = '${report?['reason'] ?? _noBackups}';
        html.writeln('<p>${_escape.convert(why)}</p>');
        text.add(why);
        break;
      }
      final Map<Object?, Object?> settings =
          (report['settings'] as Map?) ?? const <Object?, Object?>{};
      final String schedule = settings['enabled'] == false
          ? 'Scheduled backups are off. A backup can still be taken here.'
          : '${dvBackupScheduleText('${settings['schedule']}')}, keeping the '
              'newest ${settings['keep']}'
              '${settings['maxAgeDays'] == null ? '' : ' for up to ${settings['maxAgeDays']} days'}.';
      final Object? verified = report['lastVerifiedRestore'];
      final String check = verified == null
          ? 'No backup has been checked by restoring it yet.'
          : 'A backup last restored cleanly on ${dvStudioMomentText(verified)}.';
      html
        ..writeln('<p>${_escape.convert(schedule)}</p>')
        ..writeln('<p>${_escape.convert(check)}</p>');
      text
        ..add(schedule)
        ..add(check);
      final Object? pending = report['pendingRestore'];
      if (pending != null) {
        final String waiting =
            'Backup $pending is ready to be put back. It switches in when '
            'the server next starts.';
        html.writeln('<p role="status">${_escape.convert(waiting)}</p>');
        text.add(waiting);
      }
      table('Backups', <DVStudioColumn>[
        const DVStudioColumn('Taken'),
        const DVStudioColumn('Holds'),
        const DVStudioColumn('Size'),
      ], <DVStudioRow>[
        for (final Object? entry in (report['backups'] as List?) ?? const <Object?>[])
          if (entry is Map)
            DVStudioRow(
              label: dvStudioMomentText(entry['createdAt']),
              href: '$mount/backups/${Uri.encodeComponent('${entry['id']}')}',
              head: true,
              detail: dvBackupContents(entry),
              extra: dvBackupSize((entry['size'] as num?)?.toInt() ?? 0),
            ),
      ]);
    case 'analytics':
      final Map<String, Object?>? report = data.analytics;
      if (report == null) {
        html.writeln('<p>${_escape.convert(_noAnalytics)}</p>');
        text.add(_noAnalytics);
        break;
      }
      List<Map<String, Object?>> list(String key) => <Map<String, Object?>>[
        for (final Object? e in (report[key] as List?) ?? const <Object?>[])
          if (e is Map) e.cast<String, Object?>(),
      ];
      String count(Object? value) => '${value ?? 0}';
      final Map<Object?, Object?> totals =
          (report['totals'] as Map?) ?? const <Object?, Object?>{};
      final String period = 'Last ${report['days'] ?? 30} days '
          '(${report['from']} to ${report['to']})';
      html.writeln('<p>${_escape.convert(period)}. '
          '<a href="$mount/api/analytics/export">Download the counts as '
          'JSON</a>.</p>');
      text.add(period);
      table('Totals', <DVStudioColumn>[
        const DVStudioColumn('Measure'),
        const DVStudioColumn('Count'),
      ], <DVStudioRow>[
        for (final (String label, String key) in const <(String, String)>[
          ('Visits', 'visits'),
          ('Page views', 'pageViews'),
          ('Clicks', 'clicks'),
          ('Named events', 'events'),
        ])
          DVStudioRow(
              label: label, href: '', head: true, detail: count(totals[key])),
      ]);
      table('Named events', <DVStudioColumn>[
        const DVStudioColumn('Event'),
        const DVStudioColumn('Count'),
        const DVStudioColumn('Per 100 visits'),
      ], <DVStudioRow>[
        for (final Map<String, Object?> e in list('events'))
          DVStudioRow(
            label: '${e['name']}',
            href: '',
            head: true,
            detail: count(e['count']),
            extra: _perHundred(e['count'], totals['visits']),
          ),
      ]);
      table('Top pages', <DVStudioColumn>[
        const DVStudioColumn('Page'),
        const DVStudioColumn('Views'),
      ], <DVStudioRow>[
        for (final Map<String, Object?> e in list('topPages'))
          DVStudioRow(
              label: '${e['route']}', href: '', head: true, detail: count(e['count'])),
      ]);
      table('Top clicks', <DVStudioColumn>[
        const DVStudioColumn('Link or button'),
        const DVStudioColumn('On page, goes to'),
        const DVStudioColumn('Count'),
      ], <DVStudioRow>[
        for (final Map<String, Object?> e in list('topClicks'))
          DVStudioRow(
            label: e['event'] == null ? '${e['name']}' : '${e['name']} (${e['event']})',
            href: '',
            head: true,
            detail: '${e['route']}'
                '${e['destination'] == null ? '' : ' to ${e['destination']}'}',
            extra: count(e['count']),
          ),
      ]);
      table('Where visitors came from', <DVStudioColumn>[
        const DVStudioColumn('Referrer'),
        const DVStudioColumn('Campaign'),
        const DVStudioColumn('Visits'),
      ], <DVStudioRow>[
        for (final Map<String, Object?> e in list('referrers'))
          DVStudioRow(
            label: '${e['referrer']}',
            href: '',
            head: true,
            detail: <Object?>[e['source'], e['medium'], e['campaign']]
                .whereType<String>()
                .join(' / '),
            extra: count(e['count']),
          ),
      ]);
      table('By day', <DVStudioColumn>[
        const DVStudioColumn('Day'),
        const DVStudioColumn('Visits / page views'),
        const DVStudioColumn('Clicks / named events'),
      ], <DVStudioRow>[
        for (final Map<String, Object?> d in list('byDay').reversed)
          DVStudioRow(
            label: '${d['day']}',
            href: '',
            head: true,
            detail: '${count(d['visits'])} / ${count(d['pageViews'])}',
            extra: '${count(d['clicks'])} / ${count(d['events'])}',
          ),
      ]);
    case 'redirects':
      final List<Map<String, Object?>> stored = _redirectList(data.redirects, 'redirects');
      final List<Map<String, Object?>> settings = _redirectList(data.redirects, 'fromSettings');
      html.writeln('<p><a href="${_escape.convert('$mount/api/redirects/export')}">'
          'Download the redirects as CSV</a>.</p>');
      text.add('Download the redirects as CSV');
      table(
        'Redirects',
        <DVStudioColumn>[
          const DVStudioColumn('Old address'),
          const DVStudioColumn('New address'),
          const DVStudioColumn('Kind'),
        ],
        <DVStudioRow>[
          for (final Map<String, Object?> r in stored)
            DVStudioRow(
              label: '${r['from']}',
              href: dvStudioRedirectHref(mount, '${r['from']}'),
              head: true,
              detail: _redirectTarget(r),
              extra: '${r['kind'] ?? r['status']}, '
                  '${r['hits'] ?? 0} ${r['hits'] == 1 ? 'visit' : 'visits'}',
            ),
        ],
      );
      table(
        "From the project's settings",
        <DVStudioColumn>[
          const DVStudioColumn('Old address'),
          const DVStudioColumn('New address'),
          const DVStudioColumn('Kind'),
        ],
        <DVStudioRow>[
          for (final Map<String, Object?> r in settings)
            DVStudioRow(
              label: '${r['from']}',
              href: '',
              head: true,
              detail: '${r['to']}',
              extra: '${r['kind'] ?? r['status']}'
                  '${r['replaced'] == true ? ', replaced by a redirect above' : ''}',
            ),
        ],
      );
      const String settingsNote =
          "The project's settings are dartvel.redirects in pubspec.yaml: change "
          'those in code. A redirect added here for the same address wins.';
      html.writeln('<p>${_escape.convert(settingsNote)}</p>');
      text.add(settingsNote);
    case 'activity':
      final Map<String, Object?>? report = data.activity;
      if (report == null) {
        html.writeln('<p>${_escape.convert(_noActivity)}</p>');
        text.add(_noActivity);
        break;
      }
      final Map<Object?, Object?> filters =
          (report['filters'] as Map?) ?? const <Object?, Object?>{};
      final String query = '${report['query'] ?? ''}';
      final String exportQuery = query.isEmpty ? '' : '&$query';
      // The filters, as a form that works with scripting off: submitting it
      // loads the filtered view at its own address.
      String field(String name, String label, {String type = 'text'}) =>
          '<p><label for="dv-activity-$name">${_escape.convert(label)}</label> '
          '<input id="dv-activity-$name" name="$name" type="$type" '
          'value="${_attribute.convert('${filters[name] ?? ''}')}"></p>';
      html
        ..writeln('<form method="get" action="${_attribute.convert('$mount/activity')}">')
        ..writeln(field('who', 'Who (address or account id)'))
        ..writeln('<p><label for="dv-activity-kind">What</label> '
            '<select id="dv-activity-kind" name="kind">'
            '<option value="">Everything</option>')
        ..writeln(<String>[
          for (final DVStudioActivityKind kind in DVStudioActivityKind.values)
            '<option value="${kind.id}"${filters['kind'] == kind.id ? ' selected' : ''}>'
                '${_escape.convert(kind.label)}</option>',
        ].join())
        ..writeln('</select></p>')
        ..writeln(field('object', 'About (screen or object, such as models/Order)'))
        ..writeln(field('q', 'Words in the summary', type: 'search'))
        ..writeln(field('from', 'From', type: 'date'))
        ..writeln(field('to', 'To', type: 'date'))
        ..writeln('<p><button type="submit">Show</button></p>')
        ..writeln('</form>');
      final String shown = 'Showing ${(report['entries'] as List?)?.length ?? 0} '
          'of ${report['total'] ?? 0} entries, newest first. Entries are kept '
          'for ${report['retentionDays'] ?? 90} days.';
      html.writeln('<p>${_escape.convert(shown)} '
          '<a href="${_attribute.convert('$mount/api/activity/export?format=csv$exportQuery')}">'
          'Download as CSV</a> · '
          '<a href="${_attribute.convert('$mount/api/activity/export?format=json$exportQuery')}">'
          'Download as JSON</a></p>');
      text.add(shown);
      table('Activity', <DVStudioColumn>[
        const DVStudioColumn('When'),
        const DVStudioColumn('Who'),
        const DVStudioColumn('What'),
        const DVStudioColumn('Summary'),
        const DVStudioColumn('From'),
      ], <DVStudioRow>[
        for (final Object? raw in (report['entries'] as List?) ?? const <Object?>[])
          if (raw is Map)
            DVStudioRow(
              label: _when('${raw['at']}'),
              href: '$mount/activity/${Uri.encodeComponent('${raw['id']}')}',
              head: true,
              detail: '${raw['email'] ?? raw['userId'] ?? 'Nobody signed in'}',
              extra: '${raw['kindLabel'] ?? raw['kind']}',
              more: <String>['${raw['summary'] ?? ''}', '${raw['source'] ?? ''}'],
            ),
      ]);
    case 'translations':
      final Map<String, Object?>? summary = data.translations;
      final List<Map<String, Object?>> locales = <Map<String, Object?>>[
        for (final Object? l in (summary?['locales'] as List?) ?? const <Object?>[])
          if (l is Map) l.cast<String, Object?>(),
      ];
      if (locales.isEmpty) {
        html.writeln('<p>${_escape.convert(_noTranslations)}</p>');
        text.add(_noTranslations);
        break;
      }
      table('Languages', <DVStudioColumn>[
        const DVStudioColumn('Language'),
        const DVStudioColumn('Written'),
        const DVStudioColumn('Where it comes from'),
      ], <DVStudioRow>[
        for (final Map<String, Object?> l in locales)
          DVStudioRow(
            label: '${l['locale']}',
            href: '$mount/translations/${Uri.encodeComponent('${l['locale']}')}',
            head: true,
            detail: '${(l['keys'] as num? ?? 0) - (l['missing'] as num? ?? 0)} of '
                '${l['keys'] ?? 0} (${l['missing'] ?? 0} missing, '
                '${l['changed'] ?? 0} changed here)',
            extra: <String>[
              if (l['default'] == true) 'Default language',
              if (l['compiled'] == true) 'Built in' else 'Added here',
            ].join(', '),
          ),
      ]);
    case 'media':
      final List<Map<String, Object?>>? files = data.media;
      if (files == null) {
        html.writeln('<p>${_escape.convert(_noMedia)}</p>');
        text.add(_noMedia);
        break;
      }
      table(
        'Files',
        <DVStudioColumn>[
          name,
          const DVStudioColumn('Type and size'),
          const DVStudioColumn('Alt text'),
        ],
        <DVStudioRow>[
          for (final Map<String, Object?> file in files)
            DVStudioRow(
              label: '${file['name'] ?? file['key']}',
              href: dvStudioMediaHref(mount, '${file['key']}'),
              head: true,
              detail: _mediaKind(file),
              extra: '${file['alt'] ?? ''}',
            ),
        ],
      );
    case 'platforms':
      table(
        'Platforms',
        <DVStudioColumn>[name, const DVStudioColumn('Settings')],
        <DVStudioRow>[
          DVStudioRow(
            label: 'Web',
            href: '$mount/platforms/web',
            head: true,
            detail: _snippetSummary(data.platforms),
          ),
          DVStudioRow(
            label: 'App icon',
            href: '$mount/platforms/icon',
            head: true,
            detail: _iconSummary(data.platforms),
          ),
        ],
      );
    default:
      // A screen holding what the running application decided rather than
      // what the build wrote: the components, the shortcut keys, the cache,
      // the repository and the team. The document says what the screen is for
      // and says plainly that what is in it is not here, rather than printing
      // an empty list it would have had to invent.
      html.writeln('<p>${_escape.convert(_decidedAtRuntime)}</p>');
      text.add(_decidedAtRuntime);
  }

  return DVStudioDocument(
    heading: screen.label,
    html: html.toString(),
    text: text,
  );
}

/// [model]'s records into [html]: the record the address opens, then the page
/// of the list the address names, with where it is in the whole and a link
/// to each other page, so the list can be read and paged with no app at all.
/// Answers the same words as plain text, for the page's find and its
/// no-script reader. Nothing when the server read no records.
List<String> _recordsHtml(
  StringBuffer html,
  DVStudioModelSpec model,
  Map<String, Object?>? records, {
  required String mount,
}) {
  if (records == null) return const <String>[];
  final List<DVStudioFieldSpec> fields = <DVStudioFieldSpec>[
    for (final DVStudioFieldSpec field in model.fields)
      if (!field.sensitive) field,
  ];
  String cell(Object? value) => value == null
      ? ''
      : value is String
          ? value
          : jsonEncode(value);
  Map<String, Object?> valuesOf(Object? record) =>
      record is Map && record['values'] is Map
          ? (record['values'] as Map).cast<String, Object?>()
          : const <String, Object?>{};
  final String base = '$mount/models/${Uri.encodeComponent(model.id)}';
  final List<String> text = <String>[];
  final Object? open = records['open'];
  if (open is Map) {
    final String key = '${open['key']}';
    final Map<String, Object?> values = valuesOf(open);
    html
      ..writeln('<h2>${_escape.convert(key)}</h2>')
      ..writeln('<dl>');
    text.add(key);
    for (final DVStudioFieldSpec field in fields) {
      final String value = cell(values[field.name]);
      html
        ..writeln('<dt>${_escape.convert(field.name)}</dt>')
        ..writeln('<dd>${_escape.convert(value)}</dd>');
      text.add('${field.name}: $value');
    }
    html.writeln('</dl>');
  }
  final List<Object?> rows = (records['records'] as List?) ?? const <Object?>[];
  final int total = (records['total'] as num?)?.toInt() ?? rows.length;
  final int offset = (records['offset'] as num?)?.toInt() ?? 0;
  final int limit = (records['limit'] as num?)?.toInt() ?? 50;
  final int page = (records['page'] as num?)?.toInt() ?? 1;
  final Map<String, Object?> address = <String, Object?>{
    for (final MapEntry<Object?, Object?> e
        in ((records['address'] as Map?) ?? const <Object?, Object?>{}).entries)
      '${e.key}': e.value is List ? <String>[for (final Object? v in e.value! as List) '$v'] : '${e.value}',
  };
  final String position = total == 0
      ? '0 of 0'
      : '${offset + 1}-${offset + rows.length} of $total';
  html
    ..writeln('<h2>Records</h2>')
    ..writeln('<table>')
    ..writeln('<caption>${_escape.convert(model.id)} records</caption>')
    ..writeln('<thead><tr>')
    ..writeAll(<String>[
      for (final DVStudioFieldSpec field in fields)
        '<th scope="col">${_escape.convert(field.name)}</th>',
    ])
    ..writeln('</tr></thead>')
    ..writeln('<tbody>');
  text
    ..add('Records')
    ..add(position);
  for (final Object? row in rows) {
    final String key = row is Map ? '${row['key']}' : '';
    final Map<String, Object?> values = valuesOf(row);
    final String href = '$base/${Uri.encodeComponent(key)}';
    html.write('<tr>');
    for (final DVStudioFieldSpec field in fields) {
      final String value = cell(values[field.name]);
      final String shown = _escape.convert(value);
      html.write(field.name == model.key
          ? '<th scope="row"><a href="${_escape.convert(href)}">$shown</a></th>'
          : '<td>$shown</td>');
    }
    html.writeln('</tr>');
    text.add(<String>[
      for (final DVStudioFieldSpec field in fields) cell(values[field.name]),
    ].join(' '));
  }
  html
    ..writeln('</tbody>')
    ..writeln('</table>')
    ..writeln('<p>${_escape.convert(position)}</p>');
  final int pages = total == 0 ? 1 : (total + limit - 1) ~/ limit;
  if (pages > 1) {
    html.writeln('<nav aria-label="Pages of ${_escape.convert(model.id)} records"><ul>');
    for (int n = 1; n <= pages; n++) {
      final String query = Uri(queryParameters: <String, Object?>{
        ...address,
        if (n > 1) 'page': '$n',
      }).query;
      final String href = query.isEmpty ? base : '$base?$query';
      html.writeln(n == page
          ? '<li><a href="${_escape.convert(href)}" aria-current="page">Page $n</a></li>'
          : '<li><a href="${_escape.convert(href)}">Page $n</a></li>');
    }
    html.writeln('</ul></nav>');
  }
  return text;
}

/// The document for the object [target] names, or null when the project has
/// no such object, so the caller can answer the screen instead.
DVStudioDocument? _objectDocument(
  DVStudioTarget target, {
  required String mount,
  required DVStudioProjectData data,
  required List<DVStudioModelSpec> models,
  required bool navigation,
}) {
  final DVStudioScreenSpec screen = target.screen;
  final String name = target.objectName;
  final String parent = '$mount/${screen.id}';
  final String crumb =
      '<p><a href="${_escape.convert(parent)}">${_escape.convert(screen.label)}</a></p>';
  final StringBuffer html = StringBuffer()
    ..writeln(navigation ? _rail(target, mount) : '')
    ..writeln(crumb);

  switch (screen.id) {
    case 'models':
      // `<Model>` or `<Model>/<key>`: a record's address is under its model.
      final String modelName = target.object.first;
      final DVStudioModelSpec? model = <DVStudioModelSpec>[
        ...models,
        ...data.models,
      ].where((DVStudioModelSpec m) => m.id == modelName).firstOrNull;
      if (model == null) return null;
      html
        ..writeln('<h1>${_escape.convert(model.id)}</h1>')
        ..writeln(
          '<p>A data model of this application, with '
          '${model.fields.length} fields and its records in '
          '${_escape.convert(model.table)}.</p>',
        )
        ..writeln(model.workflow ? '<p>$_dvWorkflowSentence</p>' : '')
        ..writeln('<h2>Fields</h2>')
        ..writeln('<table>')
        ..writeln('<caption>Fields of ${_escape.convert(model.id)}</caption>')
        ..writeln(
          '<thead><tr><th scope="col">Field</th><th scope="col">Type</th>'
          '<th scope="col">Notes</th></tr></thead>',
        )
        ..writeln('<tbody>');
      for (final DVStudioFieldSpec field in model.fields) {
        html..writeln(
          '<tr><th scope="row">${_escape.convert(field.name)}</th>'
          '<td>${_escape.convert(field.type)}</td>'
          '<td>${_escape.convert(_fieldNotes(field))}</td></tr>',
        );
      }
      html
        ..writeln('</tbody>')
        ..writeln('</table>');
      final List<String> recordText =
          _recordsHtml(html, model, data.records, mount: mount);
      return DVStudioDocument(
        heading: model.id,
        html: html.toString(),
        text: <String>[
          model.id,
          'A data model of this application, with ${model.fields.length} '
              'fields and its records in ${model.table}.',
          if (model.workflow) _dvWorkflowSentence,
          'Fields',
          for (final DVStudioFieldSpec field in model.fields)
            '${field.name} ${field.type}${_fieldNotes(field).isEmpty ? '' : ' (${_fieldNotes(field)})'}',
          ...recordText,
        ],
      );
    case 'pages':
    case 'routes':
      final DVStudioSitePage? page = data.pages
          .where((DVStudioSitePage p) => p.path == '/$name')
          .firstOrNull;
      if (page == null) return null;
      final String self = page.path == '/'
          ? parent
          : '$parent/${Uri.encodeComponent(name)}';
      html
        ..writeln('<h1>${_escape.convert(page.title ?? page.path)}</h1>')
        ..writeln(
          '<p>${_escape.convert('${_kind(page.kind)} page at $self.')}</p>',
        )
        ..writeln('<dl>')
        ..writeln(
          '<dt>Route</dt><dd><code>${_escape.convert(page.path)}</code></dd>',
        );
      if (page.page != null) {
        html.writeln(
          '<dt>Page</dt><dd><code>${_escape.convert(page.page!)}</code></dd>',
        );
      }
      if (page.source != null) {
        html.writeln(
          '<dt>Source</dt><dd><code>${_escape.convert(page.source!)}</code></dd>',
        );
      }
      if (page.params.isNotEmpty) {
        html.writeln(
          '<dt>Parameters</dt><dd>${_escape.convert(page.params.join(', '))}</dd>',
        );
      }
      html
        ..writeln('</dl>')
        ..writeln(
          '<p>Open it in the canvas at <a href="${_escape.convert(self)}">${_escape.convert(self)}</a>.</p>',
        );
      return DVStudioDocument(
        heading: page.title ?? page.path,
        html: html.toString(),
        text: <String>[
          page.title ?? page.path,
          '${_kind(page.kind)} page at $self.',
          'Route ${page.path}',
          if (page.page != null) 'Page ${page.page}',
          if (page.source != null) 'Source ${page.source}',
          if (page.params.isNotEmpty) 'Parameters ${page.params.join(', ')}',
        ],
      );
    case 'functions':
      if (!data.functions.contains(name)) return null;
      html
        ..writeln('<h1>${_escape.convert(name)}</h1>')
        ..writeln(
          '<p>A backend function of this application. Its steps, runs and '
          'variables are Studio\'s to show.</p>',
        );
      return DVStudioDocument(
        heading: name,
        html: html.toString(),
        text: <String>[name, 'A backend function of this application.'],
      );
    case 'jobs':
      if (!data.jobs.contains(name)) return null;
      html
        ..writeln('<h1>${_escape.convert(name)}</h1>')
        ..writeln('<p>A background task of this application.</p>');
      return DVStudioDocument(
        heading: name,
        html: html.toString(),
        text: <String>[name, 'A background task of this application.'],
      );
    case 'queues':
      if (!data.queues.contains(name)) return null;
      html
        ..writeln('<h1>${_escape.convert(name)}</h1>')
        ..writeln('<p>A queue this application\'s tasks run on.</p>');
      return DVStudioDocument(
        heading: name,
        html: html.toString(),
        text: <String>[name, 'A queue this application\'s tasks run on.'],
      );
    case 'media':
      final Map<String, Object?>? file = (data.media ?? const <Map<String, Object?>>[])
          .where((Map<String, Object?> f) => f['key'] == name)
          .firstOrNull;
      if (file == null) return null;
      final String title = '${file['name'] ?? name}';
      final List<String> text = <String>[title];
      html.writeln('<h1>${_escape.convert(title)}</h1>');
      final String? alt = file['alt'] is String && '${file['alt']}'.isNotEmpty
          ? '${file['alt']}'
          : null;
      if ('${file['contentType'] ?? ''}'.startsWith('image/')) {
        // Studio's own copy, behind the same grant as this page.
        html.writeln(
          '<p><img src="${_escape.convert('$mount/api/media/${Uri.encodeComponent(name)}/bytes')}" '
          'alt="${_escape.convert(alt ?? '')}" '
          '${file['width'] is int && file['height'] is int ? 'width="${file['width']}" height="${file['height']}" ' : ''}'
          'style="max-width:100%;height:auto"></p>',
        );
      }
      final String? link = file['link'] as String?;
      final List<(String, String)> facts = <(String, String)>[
        ('Storage key', name),
        ('Type', '${file['contentType'] ?? 'Unknown'}'),
        if (file['size'] is int) ('Size', dvBackupSize(file['size']! as int)),
        if (file['width'] is int && file['height'] is int)
          ('Picture size', '${file['width']} × ${file['height']} pixels'),
        ('Alt text', alt ?? 'None yet'),
        if (file['uploadedBy'] != null) ('Uploaded by', '${file['uploadedBy']}'),
        if (file['uploadedAt'] != null) ('Uploaded', '${file['uploadedAt']}'),
        (
          'Public address',
          link ??
              'Not served publicly: it was not uploaded through the Media '
                  'library.',
        ),
      ];
      html.writeln('<dl>');
      for (final (String label, String value) in facts) {
        html.writeln('<dt>${_escape.convert(label)}</dt><dd>'
            '${label == 'Public address' && link != null ? '<a href="${_escape.convert(link)}">${_escape.convert(link)}</a>' : _escape.convert(value)}'
            '</dd>');
        text.add('$label: $value');
        text.add(value);
      }
      html.writeln('</dl>');
      return DVStudioDocument(heading: title, html: html.toString(), text: text);
    case 'modules':
      final Map<String, Object?>? module = data.moduleStates
          .where((Map<String, Object?> m) => m['id'] == name)
          .firstOrNull;
      if (module == null) {
        if (!data.modules.contains(name)) return null;
        html
          ..writeln('<h1>${_escape.convert(name)}</h1>')
          ..writeln('<p>A module this application mounts.</p>');
        return DVStudioDocument(
          heading: name,
          html: html.toString(),
          text: <String>[name, 'A module this application mounts.'],
        );
      }
      final String title = '${module['name'] ?? name}';
      final List<String> text = <String>[title];
      void line(String words) {
        html.writeln('<p>${_escape.convert(words)}</p>');
        text.add(words);
      }
      html.writeln('<h1>${_escape.convert(title)}</h1>');
      if (module['description'] != null) line('${module['description']}');
      line('State: ${dvStudioModuleStateLabel(module)}'
          '${module['required'] == true ? ' (required, so it cannot be switched off)' : ''}');
      if (module['version'] != null) line('Version ${module['version']}');
      List<String> names(String key) => <String>[
            for (final Object? v in (module[key] as List?) ?? const <Object?>[])
              '$v',
          ];
      if (names('dependsOn').isNotEmpty) {
        line('Needs: ${names('dependsOn').join(', ')}');
      }
      if (names('dependents').isNotEmpty) {
        line('Needed by: ${names('dependents').join(', ')}');
      }
      line(names('ownedData').isEmpty
          ? 'It keeps no data of its own.'
          : 'Removing it deletes: ${names('ownedData').join(', ')}');
      if (module['failure'] != null) {
        line('It could not be switched on: ${module['failure']}');
      }
      final List<Map<String, Object?>> settings = <Map<String, Object?>>[
        for (final Object? s in (module['settings'] as List?) ?? const <Object?>[])
          if (s is Map) s.cast<String, Object?>(),
      ];
      html.writeln('<h2>Settings</h2>');
      text.add('Settings');
      if (settings.isEmpty) {
        line('It declares no settings.');
      } else {
        html.writeln('<dl>');
        for (final Map<String, Object?> s in settings) {
          final String label = '${s['label'] ?? s['key']}';
          final String value = '${s['value'] ?? ''}';
          html
            ..writeln('<dt>${_escape.convert(label)}</dt>')
            ..writeln('<dd>${_escape.convert(value)}</dd>');
          text
            ..add(label)
            ..add(value);
          if (s['help'] != null) {
            html.writeln('<dd>${_escape.convert('${s['help']}')}</dd>');
            text.add('${s['help']}');
          }
        }
        html.writeln('</dl>');
      }
      return DVStudioDocument(
        heading: title,
        html: html.toString(),
        text: text,
      );
    case 'redirects':
      final String from = name.startsWith('/') ? name : '/$name';
      final Map<String, Object?>? stored = _redirectList(data.redirects, 'redirects')
          .where((Map<String, Object?> r) => r['from'] == from)
          .firstOrNull;
      final Map<String, Object?>? settings = stored != null
          ? null
          : _redirectList(data.redirects, 'fromSettings')
              .where((Map<String, Object?> r) => r['from'] == from)
              .firstOrNull;
      final Map<String, Object?>? redirect = stored ?? settings;
      if (redirect == null) return null;
      final List<String> text = <String>[from];
      html.writeln('<h1>${_escape.convert(from)}</h1>');
      final String about = stored != null
          ? 'A redirect kept in Studio.'
          : "A redirect from the project's settings (dartvel.redirects in "
              'pubspec.yaml). Change it there, or add one here for the same '
              'address to replace it.';
      html.writeln('<p>${_escape.convert(about)}</p>');
      text.add(about);
      html.writeln('<dl>');
      void fact(String label, Object? value) {
        if (value == null || '$value'.isEmpty) return;
        html.writeln('<dt>${_escape.convert(label)}</dt><dd>${_escape.convert('$value')}</dd>');
        text.add('$label: $value');
      }
      fact('Old address', from);
      fact('New address', _redirectTarget(redirect));
      fact('Kind', redirect['kind'] ?? redirect['status']);
      fact('Note', redirect['note']);
      if (stored != null) {
        fact('Visits', '${stored['hits'] ?? 0}');
        fact('Last visit', stored['lastHitAt']);
        fact('Added by', stored['createdBy']);
        fact('Added on', stored['createdAt']);
      }
      html.writeln('</dl>');
      return DVStudioDocument(heading: from, html: html.toString(), text: text);
    case 'activity':
      final Object? found = data.activity?['entry'];
      if (found is! Map) return null;
      final Map<Object?, Object?> entry = found;
      final String summary = '${entry['summary'] ?? ''}';
      final List<String> text = <String>[summary];
      html
        ..writeln('<h1>${_escape.convert(summary)}</h1>')
        ..writeln('<dl>');
      void item(String label, String value, {String? href}) {
        if (value.isEmpty) return;
        html
          ..writeln('<dt>${_escape.convert(label)}</dt>')
          ..writeln(href == null
              ? '<dd>${_escape.convert(value)}</dd>'
              : '<dd><a href="${_attribute.convert(href)}">${_escape.convert(value)}</a></dd>');
        text
          ..add(label)
          ..add(value);
      }

      item('When', _when('${entry['at']}'));
      item('What', '${entry['kindLabel'] ?? entry['kind']}');
      item('Who', '${entry['email'] ?? ''}');
      item('Account id', '${entry['userId'] ?? ''}');
      item('From', '${entry['source'] ?? ''}');
      final Object? href = entry['href'];
      final String about = <Object?>[entry['screen'], entry['object']]
          .whereType<String>()
          .where((String s) => s.isNotEmpty)
          .join(' / ');
      item('About', about, href: href is String ? href : null);
      html.writeln('</dl>');
      final Map<Object?, Object?> changes =
          (entry['changes'] as Map?) ?? const <Object?, Object?>{};
      if (changes.isNotEmpty) {
        html
          ..writeln('<h2>What changed</h2>')
          ..writeln('<table>')
          ..writeln('<caption>What changed</caption>')
          ..writeln('<thead><tr><th scope="col">Field</th><th scope="col">Was</th>'
              '<th scope="col">Became</th></tr></thead>')
          ..writeln('<tbody>');
        text.add('What changed');
        for (final MapEntry<Object?, Object?> change in changes.entries) {
          final Map<Object?, Object?> value =
              change.value is Map ? change.value! as Map : const <Object?, Object?>{};
          final bool hidden = value['redacted'] == true;
          final String was = hidden ? 'Hidden (sensitive)' : '${value['from'] ?? ''}';
          final String became = hidden ? 'Hidden (sensitive)' : '${value['to'] ?? ''}';
          html.writeln('<tr><th scope="row">${_escape.convert('${change.key}')}</th>'
              '<td>${_escape.convert(was)}</td><td>${_escape.convert(became)}</td></tr>');
          text.addAll(<String>['${change.key}', was, became]);
        }
        html
          ..writeln('</tbody>')
          ..writeln('</table>');
      }
      return DVStudioDocument(heading: summary, html: html.toString(), text: text);
    case 'translations':
      return _translationDocument(target, mount: mount, data: data, html: html);
    case 'platforms':
      if (name == 'icon') return _iconDocument(mount: mount, data: data);
      if (name != 'web') return null;
      const String about =
          'HTML every page of this application carries, as it is written: '
          'in the head, right after the body opens, and right before it closes.';
      html
        ..writeln('<h1>Web</h1>')
        ..writeln('<p>${_escape.convert(about)}</p>');
      final List<String> text = <String>['Web', about];
      final Object? web = data.platforms['web'];
      final Object? document = web is Map ? web['document'] : null;
      for (final DVDocumentSlot slot in DVDocumentSlot.values) {
        final String label = dvStudioSlotLabel(slot);
        final String help = dvStudioSlotHelp(slot);
        html
          ..writeln('<h2>${_escape.convert(label)}</h2>')
          ..writeln('<p>${_escape.convert(help)}</p>');
        text
          ..add(label)
          ..add(help);
        final Object? entries = document is Map ? document[slot.key] : null;
        if (entries is! List || entries.isEmpty) {
          html.writeln('<p>Nothing here yet.</p>');
          text.add('Nothing here yet.');
          continue;
        }
        html.writeln('<ol>');
        for (final Object? entry in entries) {
          if (entry is! Map) continue;
          if (entry['file'] != null) {
            final String line = 'From the file ${entry['file']}';
            html.writeln('<li>${_escape.convert(line)}</li>');
            text.add(line);
          } else {
            // As text: a snippet is shown in Studio, never run inside it.
            final String code = '${entry['html'] ?? ''}';
            html.writeln('<li><pre><code>${_escape.convert(code)}</code></pre></li>');
            text.add(code);
          }
        }
        html.writeln('</ol>');
      }
      return DVStudioDocument(heading: 'Web', html: html.toString(), text: text);
    default:
      return null;
  }
}

/// The state each setup page is in, as the app drawing it reads it.
const Map<String, String> _setupStates = <String, String>{
  'setup': 'password',
  'claim': 'claim',
  'owned': 'owned',
  'unclaimed': 'none',
};

/// The fields of the two screens that are forms: label, input type and the
/// autocomplete token a password manager matches on. The labels are the ones
/// `studio_sign_in.dart` and `studio_first_run.dart` draw.
const Map<String, List<(String, String, String)>> _formFields =
    <String, List<(String, String, String)>>{
  'login': <(String, String, String)>[
    ('Email', 'email', 'username'),
    ('Password', 'password', 'current-password'),
  ],
  'setup': <(String, String, String)>[
    ('The address it printed', 'email', 'username'),
    ('The password it printed', 'password', 'current-password'),
    ('A new password of your own', 'password', 'new-password'),
  ],
  'claim': <(String, String, String)>[
    ('Setup code', 'text', 'one-time-code'),
    ('Email', 'email', 'username'),
    ('Password', 'password', 'current-password'),
  ],
};

/// The rail: every screen, at its own URL, with this one marked.
///
/// `aria-current="page"` on the screen being read, because a reader has to
/// be told where they are from the document alone, and a link that is only a
/// link is a link they have to follow to find out.
String _rail(DVStudioTarget target, String mount) {
  final StringBuffer out = StringBuffer()
    // The document's side rail, which the app theme sets beside the
    // screen on a wide window (dvSsrFirstTheme).
    ..writeln('<nav aria-label="Studio sections" data-dv-rail>')
    ..writeln('<ul>');
  for (final DVStudioScreenSpec screen in dvStudioScreens) {
    final bool here = screen.id == target.screen.id;
    out.writeln(
      '<li><a href="${_escape.convert(screen.path(mount))}"'
      '${here ? ' aria-current="page"' : ''}>'
      '${_escape.convert(screen.label)}</a></li>',
    );
  }
  out
    ..writeln('</ul>')
    ..writeln('</nav>');
  return out.toString();
}

/// What a screen holds that no document can know, said the same way for each
/// one: the running application decides it, and this document is what the
/// build wrote.
const String _decidedAtRuntime =
    'What is in this screen is the running application\'s own, decided at '
    'runtime. This document carries what the build wrote.';

/// What the Translations screen says for a project with no catalogues.
const String _noTranslations =
    'This application has no translations yet. Run dartvel i18n extract to '
    'write lib/l10n/app_<language>.arb, then build: every language in it is '
    'listed here.';

/// One language of the Translations screen, or one key in it.
DVStudioDocument? _translationDocument(
  DVStudioTarget target, {
  required String mount,
  required DVStudioProjectData data,
  required StringBuffer html,
}) {
  final Map<String, Object?>? language = data.translationEntries;
  final String locale = target.object.first;
  if (language == null || language['locale'] != locale) return null;
  final List<Map<String, Object?>> entries = <Map<String, Object?>>[
    for (final Object? e in (language['entries'] as List?) ?? const <Object?>[])
      if (e is Map) e.cast<String, Object?>(),
  ];
  final String self = '$mount/translations/${Uri.encodeComponent(locale)}';
  String status(Map<String, Object?> e) => e['missing'] == true
      ? 'Missing'
      : e['change'] != null
          ? 'Changed here'
          : 'Built in';
  if (target.object.length > 1) {
    final String key = target.object.sublist(1).join('/');
    final Map<String, Object?>? e =
        entries.where((Map<String, Object?> e) => e['key'] == key).firstOrNull;
    if (e == null) return null;
    final List<String> text = <String>[key];
    html
      ..writeln('<p><a href="${_escape.convert(self)}">${_escape.convert(locale)}</a></p>')
      ..writeln('<h1>${_escape.convert(key)}</h1>')
      ..writeln('<dl>');
    for (final (String label, Object? value) in <(String, Object?)>[
      ('Language', locale),
      ('Status', status(e)),
      ('Original (default language)', e['original']),
      ('Built in for this language', e['compiled']),
      ('Changed here', e['change']),
      ('What readers see', e['text']),
      ('Placeholders it has to keep', <String>[
        for (final Object? p in (e['placeholders'] as List?) ?? const <Object?>[])
          '{$p}',
      ].join(', ')),
    ]) {
      if (value == null || '$value'.isEmpty) continue;
      html.writeln('<dt>${_escape.convert(label)}</dt>'
          '<dd>${_escape.convert('$value')}</dd>');
      text
        ..add(label)
        ..add('$value');
    }
    html.writeln('</dl>');
    return DVStudioDocument(heading: key, html: html.toString(), text: text);
  }
  final int missing = entries.where((Map<String, Object?> e) => e['missing'] == true).length;
  final String about = '${entries.length} texts, $missing missing. '
      'A missing text shows the default language\'s.';
  final List<String> text = <String>['Translations: $locale', about];
  html
    ..writeln('<h1>${_escape.convert('Translations: $locale')}</h1>')
    ..writeln('<p>${_escape.convert(about)} <a href="${_escape.convert('$mount/api/translations/${Uri.encodeComponent(locale)}/export')}">'
        'Download this language as an ARB file</a>.</p>')
    ..writeln('<table>')
    ..writeln('<caption>${_escape.convert('Texts in $locale')}</caption>')
    ..writeln('<thead><tr><th scope="col">Text</th><th scope="col">Original</th>'
        '<th scope="col">In this language</th><th scope="col">Status</th></tr></thead>')
    ..writeln('<tbody>');
  for (final Map<String, Object?> e in entries) {
    final String key = '${e['key']}';
    final String shown = e['missing'] == true ? '' : '${e['text'] ?? ''}';
    html.writeln('<tr><th scope="row"><a href="${_escape.convert('$self/${Uri.encodeComponent(key)}')}">'
        '${_escape.convert(key)}</a></th>'
        '<td>${_escape.convert('${e['original'] ?? ''}')}</td>'
        '<td>${_escape.convert(shown)}</td>'
        '<td>${_escape.convert(status(e))}</td></tr>');
    text
      ..add(key)
      ..add('${e['original'] ?? ''}')
      ..add(shown)
      ..add(status(e));
  }
  html
    ..writeln('</tbody>')
    ..writeln('</table>');
  return DVStudioDocument(
      heading: 'Translations: $locale', html: html.toString(), text: text);
}

/// What the Analytics screen says where there is nothing to count from.
const String _noBackups =
    'This server keeps no backups yet.';

const String _noAnalytics =
    'Nothing has been counted yet. Turn on dartvel.analytics.interactions '
    'in pubspec.yaml; visits are counted once a visitor accepts measurement '
    'in the consent banner.';

/// [count] per hundred [visits], to one decimal place, or empty.
String _perHundred(Object? count, Object? visits) {
  final num? c = count is num ? count : num.tryParse('$count');
  final num? v = visits is num ? visits : num.tryParse('$visits');
  if (c == null || v == null || v == 0) return '';
  return (c * 100 / v).toStringAsFixed(1);
}

/// How a page's kind is named to a person, rather than the enum's word.
String _kind(DVStudioPageKind kind) => switch (kind) {
  DVStudioPageKind.code => 'Compiled',
  DVStudioPageKind.stored => 'Stored',
  DVStudioPageKind.override => 'Overrides a compiled page',
};

/// What is known about a field beyond its name and type, in words.
String _fieldNotes(DVStudioFieldSpec field) => <String>[
  if (field.sensitive) 'sensitive',
  if (field.unique) 'unique',
  if (field.relation != null) 'relates to ${field.relation}',
].join(', ');

/// How many snippets the web settings in [platforms] hold, in words.
String _snippetSummary(Map<String, Object?> platforms) {
  final Object? web = platforms['web'];
  final Object? document = web is Map ? web['document'] : null;
  int count = 0;
  if (document is Map) {
    for (final Object? slot in document.values) {
      if (slot is List) count += slot.length;
    }
  }
  return switch (count) {
    0 => 'No HTML added',
    1 => '1 piece of HTML on every page',
    _ => '$count pieces of HTML on every page',
  };
}

/// The previews the build drew of the app icon, from [platforms]' `icon`.
List<Map<Object?, Object?>> _iconPreviews(Map<String, Object?> platforms) {
  final Object? icon = platforms['icon'];
  final Object? previews = icon is Map ? icon['previews'] : null;
  return <Map<Object?, Object?>>[
    for (final Object? preview in previews is List ? previews : const <Object?>[])
      if (preview is Map && preview['id'] is String) preview,
  ];
}

/// The App icon row's detail, in words.
String _iconSummary(Map<String, Object?> platforms) {
  final int count = _iconPreviews(platforms).length;
  return count == 0 ? 'No app icon set' : 'How it looks on $count platforms and shapes';
}

const HtmlEscape _attribute = HtmlEscape(HtmlEscapeMode.attribute);

/// What each `dartvel.icon` setting is called, in the order a person sets them.
const Map<String, String> _iconSettingLabels = <String, String>{
  'image': 'The app icon',
  'background': 'Background',
  'foreground': 'Foreground',
  'monochrome': 'One-colour (themed) icon',
  'svg': 'Scalable icon (SVG)',
};

/// The App icon screen: the app icon as each platform shows it, each preview
/// a picture with its platform and shape as both its alt text and its
/// caption, and the settings it was drawn from as text a reader can find.
DVStudioDocument _iconDocument({required String mount, required DVStudioProjectData data}) {
  const String about =
      'How the app icon looks where each platform shows it, drawn by the build '
      'from dartvel.icon in pubspec.yaml. Change the icon there and the next '
      'build draws every one of these again.';
  final StringBuffer html = StringBuffer()
    ..writeln('<h1>App icon</h1>')
    ..writeln('<p>${_escape.convert(about)}</p>');
  final List<String> text = <String>['App icon', about];
  final List<Map<Object?, Object?>> previews = _iconPreviews(data.platforms);
  if (previews.isEmpty) {
    const String none =
        'This project has no app icon yet. Set dartvel.icon.image in '
        'pubspec.yaml, or put the icon at assets/icon.png, and the next build '
        'draws it for every platform.';
    html.writeln('<p>${_escape.convert(none)}</p>');
    text.add(none);
    return DVStudioDocument(heading: 'App icon', html: html.toString(), text: text);
  }
  final Object? icon = data.platforms['icon'];
  final Object? config = icon is Map ? icon['config'] : null;
  if (config is Map && config.isNotEmpty) {
    html.writeln('<h2>Drawn from</h2>');
    text.add('Drawn from');
    html.writeln('<dl>');
    for (final MapEntry<String, String> setting in _iconSettingLabels.entries) {
      final Object? value = config[setting.key];
      if (value is! String || value.isEmpty) continue;
      html.writeln('<dt>${_escape.convert(setting.value)}</dt><dd>${_escape.convert(value)}</dd>');
      text.add('${setting.value}: $value');
    }
    final Object? overrides = config['overrides'];
    if (overrides is List && overrides.isNotEmpty) {
      final String line = 'Changed for one platform: ${overrides.join(', ')}';
      html.writeln('<dt>Per platform</dt><dd>${_escape.convert(line)}</dd>');
      text.add(line);
    }
    html.writeln('</dl>');
  }
  html.writeln('<h2>On each platform</h2>');
  text.add('On each platform');
  for (final Map<Object?, Object?> preview in previews) {
    final String caption = '${preview['platform'] ?? ''}: ${preview['shape'] ?? ''}';
    final String src = '$mount/api/platforms/icon/${Uri.encodeComponent('${preview['id']}')}.png';
    html.writeln('<figure><img src="${_attribute.convert(src)}" '
        'alt="${_attribute.convert(caption)}" '
        'width="${preview['width'] ?? 128}" height="${preview['height'] ?? 128}">'
        '<figcaption>${_escape.convert(caption)}</figcaption></figure>');
    text.add(caption);
  }
  return DVStudioDocument(heading: 'App icon', html: html.toString(), text: text);
}

/// A registered policy as the application named it: `Order.view` for the
/// `view:Order` key `DVAuthAuthorization.registeredPolicies` lists.
String dvStudioPolicyName(String key) {
  final int colon = key.indexOf(':');
  if (colon <= 0 || colon == key.length - 1) return key;
  return '${key.substring(colon + 1)}.${key.substring(0, colon)}';
}

/// Every registered policy, named as the application named it, sorted.
List<String> dvStudioPolicyNames(Iterable<String> keys) =>
    <String>{for (final String key in keys) dvStudioPolicyName(key)}.toList()..sort();
const String _noMedia =
    'This server has no database, so it keeps no media library. Files '
    'appear here once the application has a database.';

/// The Studio URL of the file under [key]: its key's own segments under
/// `<mount>/media`, so a key reads in the address as it does in storage.
String dvStudioMediaHref(String mount, String key) =>
    '$mount/media/${key.split('/').map(Uri.encodeComponent).join('/')}';

/// A file's type and size, as one phrase.
String _mediaKind(Map<String, Object?> file) => <String>[
      '${file['contentType'] ?? 'Unknown type'}',
      if (file['size'] is int) dvBackupSize(file['size']! as int),
    ].join(', ');

/// The URL of the stored redirect from [from] in Studio: the address
/// without its first slash, encoded as one segment, as a page's is.
String dvStudioRedirectHref(String mount, String from) =>
    '$mount/redirects/${Uri.encodeComponent(from == '/' ? '/' : from.substring(1))}';

/// The entries under [key] of the Redirects screen's list.
List<Map<String, Object?>> _redirectList(Map<String, Object?>? list, String key) =>
    <Map<String, Object?>>[
      for (final Object? entry in (list?[key] as List?) ?? const <Object?>[])
        if (entry is Map) entry.cast<String, Object?>(),
    ];

/// Where a redirect sends a visitor, in words: its new address, or that the
/// old one is gone.
String _redirectTarget(Map<String, Object?> redirect) =>
    redirect['status'] == 410 ? 'Gone: nothing replaces it' : '${redirect['to']}';
/// A moment as Studio writes it, in its documents and on its screens alike:
/// `2026-12-29 01:38 UTC`.
String dvStudioMoment(DateTime moment) {
  final DateTime utc = moment.toUtc();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${utc.year.toString().padLeft(4, '0')}-${two(utc.month)}-'
      '${two(utc.day)} ${two(utc.hour)}:${two(utc.minute)} UTC';
}

/// [value] read as a moment and written as [dvStudioMoment], or as it is
/// when it is not one.
String dvStudioMomentText(Object? value) {
  final DateTime? at = DateTime.tryParse('${value ?? ''}');
  return at == null ? '${value ?? ''}' : dvStudioMoment(at);
}

/// What the Activity screen says where there is nothing to read.
const String _noActivity =
    'The Activity log could not be read: this server has no database, or '
    'the database did not answer.';

/// An ISO time as a person reads it: `2026-12-28 10:04 UTC`.
String _when(String iso) => dvStudioMomentText(iso);

/// What a `@DVModel(workflow: true)` model's page says about its records.
const String _dvWorkflowSentence =
    'Its records are published through the workflow: each one is saved as a '
    'draft, submitted for review, approved by somebody else, then scheduled '
    'or published. Only a published record is live.';
