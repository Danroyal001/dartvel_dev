import 'package:material_ui/material_ui.dart';

import '../../dartvel_client/dartvel_client.dart';

@DVPage(
  title: 'Dartvel data models: storage, forms, tables, admin and pages',
  description: 'Declare a data model once and get storage, a form, a table, '
      'an admin screen and public pages. Every generated name is public, '
      'so your code never touches the private class.',
  showAppBar: false,
)
@pragma('vm:entry-point')
Widget _docsModelsPage(BuildContext context) => const DocsArticle(
      page: DVRoutes.docsmodels,
      lead: <String>[
        'Declare a data model once and get storage, a form, a table, an '
            'admin screen and public pages.',
        'These are the models your data lives in. Dartvel has 3D models '
            'too, under Media, 3D and XR.',
        'Every generated name is public, so your code never touches the '
            'private class.',
      ],
      sections: <DocsSection>[
        DocsSection(
          id: 'declare',
          title: 'Declare a data model',
          children: <Widget>[
            DocsCode('models-article'),
            Bullets(<String>[
              'Put it under lib/models, one model per file, as a private class '
                  'with final fields.',
              'The key, which find() takes, is the id field, else slug, else '
                  'the first String field. A data model with no String field '
                  'keys on its first field, which has to be a number, a bool '
                  'or a date.',
              'A data model with both an id and a slug is found by its id, and '
                  'its page is at its slug: /courses/intro-to-dart looks the '
                  'slug up, while Course.find(course.id) takes the id.',
              'When adding a field, declare a default such as '
                  "final String storyJson = ''. Older records read the "
                  'default when the stored field is missing or null. A '
                  'record missing a required field without a default is left '
                  'out of queries, find and all, and logged once with the data '
                  'model, field and record key named: its page answers 404, '
                  'never an error. Declare a default or backfill the record.',
              'A field with a default, or a nullable one, can be left out '
                  'when you create a record: Article(id: ..., title: ...) keeps '
                  'the rest as declared.',
              'Fields can be enums, lists and maps of them, and other data '
                  'models. Over the network an enum travels as its name.',
              'Where records are stored is the framework\'s job. You read and '
                  'write them through the model, on whichever database '
                  'DATABASE_URL names.',
            ]),
            DocsNote('Pick a name Dartvel does not use',
                'Dartvel exports Get, Post, Put, Patch and Delete. A model with '
                'one of those names clashes with them in your code, so call it '
                'Article or BlogPost.'),
          ],
        ),
        DocsSection(
          id: 'options',
          title: 'Data model options',
          children: <Widget>[
            DocsTable(columns: <String>[
              'Parameter',
              'What it does',
            ], rows: <List<String>>[
              <String>['generatePages: false', 'No public page per '
                  'record. Pages are on by default, at /articles/:slug'],
              <String>['publicPathsResolver: fn', 'Your function lists the '
                  'paths to render statically'],
              <String>['history: DVHistory(...)', 'Keeps each version, with '
                  'history() and revert()'],
              <String>['softDelete: true', 'destroy() hides the record and '
                  'restore() brings it back'],
              <String>['workflow: true', 'Records are drafted, reviewed, scheduled '
                  'and published in Studio before they go live. See below'],
              <String>['version: false', 'Turns off the stale-write check'],
              <String>['searchable: true', 'Gives the model Article.search'],
              <String>['tenantScoped: true', 'Records belong to the current '
                  'tenant'],
              <String>['subject:, retain:', 'Who the data is about and how long '
                  'to keep it'],
              <String>['offline: DVConflict.lastWriteWins', 'Reads and writes '
                  'a copy on the device and syncs it when the server can be '
                  'reached'],
              <String>['indexes: [DVIndex([...], unique: true)]', 'Asks the '
                  'database for more indexes than the key'],
              <String>['access: DVModelAccess(...)', 'Who may view, create, '
                  'update and delete over the data API, GraphQL and the '
                  'model\'s pages, where no @DVPolicy class says'],
              <String>['capture: true', 'Records every write for a warehouse. '
                  'See Change capture'],
              <String>['semantic: true', 'Gives the model '
                  'Article.semanticSearch. See Search'],
              <String>['storage: DVModelStorage.device', 'Keeps the model on '
                  'the reader\'s device instead of the database'],
              <String>['schemaType: \'Product\'', 'The schema.org type of the '
                  'record\'s page. Without it the page is a Thing'],
              <String>['pageDataMode:', 'How Article.Page loads its record: '
                  'auto, sync, async, reactive, cached or staleWhileRevalidate'],
              <String>['favicon:', 'The icon for the model\'s pages, as a file '
                  'the build can read'],
            ]),
          ],
        ),
        DocsSection(
          id: 'fields',
          title: 'Field annotations',
          children: <Widget>[
            DocsTable(columns: <String>[
              'Annotation',
              'Effect',
            ], rows: <List<String>>[
              <String>['@DVModel.pageTitle()', 'The title on its public page'],
              <String>['@DVModel.mainContent()', 'The body of its public page'],
              <String>['@DVModel.featuredImage()', 'The image for the page and '
                  'link previews on pages generated from models'],
              <String>['@DVModel.pageOrder(n)', 'Where the field sits on the '
                  'page'],
              <String>['@DVModel.hideFromPage()', 'Leaves the field off the '
                  'page'],
              <String>['@DVModel.searchableField()', 'Indexes the field for '
                  'search'],
              <String>['@DVModel.sensitiveField()', 'Kept out of logs, tables, '
                  'pages and public JSON'],
              <String>['@DVModel.model3dField()', 'A 3D asset with a poster'],
              <String>['@DVModel.retain(years:, because:)', 'Keeps one field '
                  'longer, with the reason'],
              <String>['@DVModel.validate(min:, max:, minLength:, maxLength:, '
                  'pattern:)', 'Checked by save() before anything is written, '
                  'and by Studio'],
              <String>['@DVModel.uniqueField()', 'A unique index, and a write '
                  'that repeats a value is refused'],
              <String>['@DVModel.statusField(waiting:, actions:)', 'Studio '
                  'counts the records waiting, lists them with one press and '
                  'puts each action (Approve, Reject) on a row as one click'],
            ]),
          ],
        ),
        DocsSection(
          id: 'validation',
          title: 'Check input with validation rules',
          children: <Widget>[
            DocsText(
              'A rule is a `DVRule`. Put a list of them on a model field '
              'with `@DVModel.validate(rules: [...])`, or a map of them on a '
              'backend function with `@DVBackendFunction(rules: {...})`.',
            ),
            Bullets(<String>[
              'The rules cover presence, type, size, text, sets of values, '
                  'the database (`unique` and `exists`), nested and list '
                  'fields, and your own rule as a class, a closure or a '
                  'registered name.',
              'A model\'s rules are checked by the generated `save()` before '
                  'anything is written.',
              'A backend function\'s rules are checked in the generated route '
                  'before the function runs. A refusal answers 422 and names '
                  'every refused field.',
              'The generated client throws a `DVValidationException` that '
                  'carries the messages by field, and `DVForm` shows each one '
                  'under its input.',
              'Messages, field names and a locale catalogue are yours to set '
                  'with `messages:`, `label:` and `attributes:`. The catalogue '
                  'follows Accept-Language.',
            ]),
            DocsStatus('Validation', missing: <String>[
              'Studio\'s and the data API\'s own write checks cover only the '
                  'older attributes, so a rule written with `rules:` is not '
                  'checked on a Studio write.',
              'Nothing checks while a person types, and a `DVForm.builder` '
                  'form shows one summary and no message per field.',
              'The form post that works without a script, the 422 in the '
                  'OpenAPI document and a build-time check that a rule fits '
                  'its field type are not built.',
            ]),
          ],
        ),
        DocsSection(
          id: 'crud',
          title: 'Save, find and delete records',
          children: <Widget>[
            DocsCode('models-crud'),
            Bullets(<String>[
              'Model.all() and Model.find(key) read, model.save() creates or '
                  'updates, and model.destroy() deletes.',
              'copyWith keeps the version you read, so save() can spot a newer '
                  'write.',
              'Run `dartvel db migrate` after adding or changing a model. See '
                  'Database.',
            ]),
          ],
        ),
        DocsSection(
          id: 'relations',
          title: 'Query through a relation',
          children: <Widget>[
            DocsText('A field named like another data model with Id, Key or '
                'Slug on the end, or a field typed as that model, is a '
                'relation. A query can reach through it as if the fields of '
                'the other model were its own: Order.where((o) => '
                'o.customer.region.equals(\'EU\')).all() reads the orders '
                'whose customer is in the EU, in one statement.'),
            Bullets(<String>[
              'Every field of the other model is there, typed as itself, and '
                  'combines with the order\'s own fields: (o.total > 100) & '
                  'o.customer.name.startsWith(\'A\').',
              'An order with no customer is never picked by a condition on '
                  'the customer, including "name is not Ada".',
              'A customer that was soft-deleted is not found through the '
                  'order.',
              'You cannot order by a field across a relation, or compare it '
                  'with another field of the order: both need a join, and '
                  'you are told so.',
              'customer.has((c) => ...) is the same thing written out, and '
                  'customer.orders.any((o) => ...) goes the other way.',
            ]),
          ],
        ),
        DocsSection(
          id: 'widgets',
          title: 'Use the generated form, table and page',
          children: <Widget>[
            DocsCode('models-widgets'),
            Bullets(<String>[
              'Article.Form() creates one and article.Form() edits that '
                  'one. Saving is what the form does, and it checks the '
                  'model\'s rules first. See Forms.',
              'Article.Table(rows) sorts by column and skips sensitive fields.',
              'Article.Page has .sync, .async, .signal and .fromId.',
            ]),
          ],
        ),
        DocsSection(
          id: 'admin',
          title: 'Add an admin screen',
          children: <Widget>[
            DocsCode('models-admin-page'),
            Bullets(<String>[
              'Article.query.Table() draws the records a page at a time, '
                  'sortable and keyboard-navigable.',
              'Studio\'s Data screen, /__studio/models, lists, creates, edits '
                  'and deletes them behind the Studio grant.',
              'Article.Admin() and `dartvel admin generate` are deprecated '
                  'and go after 3.53.',
            ]),
          ],
        ),
        DocsSection(
          id: 'model-pages',
          title: 'Serve a public page per record',
          children: <Widget>[
            DocsText('Dartvel generates a public page for every record by '
                'default. To turn it off for a data model, set '
                'generatePages: false on it.'),
            DocsText('The route comes from the model\'s name, in plural '
                'kebab-case, followed by the record\'s slug, or its id when '
                'the model has no slug: an Article is served at '
                '/articles/hello-world, and a BlogPost at /blog-posts/42.'),
            DocsText('`dartvel build web` renders the published records\' '
                'pages statically and lists them in the sitemap.'),
            Bullets(<String>[
              'Sensitive fields, and the field that names the record\'s '
                  'subject, stay hidden. Only a viewer your viewSensitive '
                  'policy allows sees them on the page.',
              'They never appear in page titles, descriptions, structured '
                  'data, the static build or the sitemap.',
              'A record your view policy refuses gets a 404, the same as '
                  'one that does not exist.',
              'Users, sessions, tokens, audit logs and tenant data get no '
                  'page unless you set generatePages: true.',
            ]),
            DocsSubheading('Decide who sees what'),
            DocsCode('models-page-policy'),
            DocsSubheading('Render a record in your own page'),
            DocsCode('models-page-from-id'),
            DocsSubheading('List the static paths yourself'),
            DocsCode('models-paths-resolver'),
            DocsStatus('Generated Model Pages', missing: <String>[
              'A favicon taken from a record\'s featured image is not built.',
            ]),
          ],
        ),
        DocsSection(
          id: 'versions',
          title: 'Catch stale writes',
          children: <Widget>[
            DocsText('Each save checks the version you read. A newer write in '
                'between throws DVConflictError.'),
            DocsCode('models-conflict'),
            DocsText('DVConflict also has serverWins, fieldMerge and '
                'DVConflict.resolver(...).'),
          ],
        ),
        DocsSection(
          id: 'history',
          title: 'Keep and revert record history',
          children: <Widget>[
            DocsCode('models-history'),
            DocsStatus('Record History and Optimistic Concurrency',
                missing: <String>[
                  'Forms do not reload and merge on a conflict yet.',
                  'No Studio history view, scheduled prune or database-level '
                      'atomic transactions.',
                ]),
          ],
        ),
        DocsSection(
          id: 'soft-delete',
          title: 'Soft delete and restore',
          children: <Widget>[
            DocsCode('models-soft-delete'),
          ],
        ),
        DocsSection(
          id: 'workflow',
          title: 'Review records before they go live',
          children: <Widget>[
            Bullets(<String>[
              'Write @DVModel(workflow: true) on a data model whose records '
                  'somebody signs off: articles, price lists, policies. Its '
                  'records then go through the same draft, review, schedule '
                  'and publish steps as Studio\'s pages, under the model\'s own '
                  'name.',
              'Only published records are in the model\'s table, so a draft is '
                  'on no page, in no list and in no data API answer. Publishing '
                  'writes the record; withdrawing deletes it, or hides it when '
                  'the model has softDelete: true.',
              'In Studio\'s Data screen each record shows its state, the steps '
                  'Save draft, Preview, Submit for review, Request changes, '
                  'Approve, Schedule, Cancel schedule, Publish and Withdraw, '
                  'and its version history. A step that is not allowed now '
                  'says why.',
              'A draft lists what it changes from the published record, field '
                  'by field, before and after.',
              'Preview opens the record\'s own page in a new tab with the '
                  'draft in it. The link lasts an hour, is never cached or '
                  'indexed, and everybody else still sees what is published. '
                  'For a page you wrote yourself, say which records it shows: '
                  '@DVPage(record: Article).',
              'Submit for review asks one person on your Studio team, who is '
                  'notified. They can send it back with Request changes and a '
                  'note, which the author reads on the record.',
              'Schedule is picked with a calendar and a clock, in your time '
                  'zone, which is shown beside it. Cancel schedule takes it '
                  'back.',
              'A draft needs every field that is neither nullable nor given a '
                  'default, and is checked against the rules the model '
                  'declares with @DVModel.validate, when it is saved and at '
                  'every step after: a blog post with no publish time or no '
                  'slug is refused with each problem under its field, named as '
                  'the form names it ("Publish at cannot be empty."), and '
                  'never kept. One scheduled without such a field is not '
                  'published at its time; it goes back to approved, saying why.',
              'Saving a record straight to the table, from Studio, the data '
                  'API or your own code (Article.save()), is refused with a '
                  'message saying to use the workflow.',
              'Nobody approves a version they edited. Anybody you granted '
                  'Studio may do the other steps, unless you register a policy '
                  'for Article.edit, Article.review, Article.reviewOwn, '
                  'Article.schedule or Article.publish with '
                  'DV.Auth.authorization.registerAction.',
              'A scheduled record is published by the server at its time, even '
                  'when nobody has Studio open.',
              'It works the same for a module\'s data model, such as the blog '
                  'module\'s posts.',
            ]),
            DocsStatus('Content Workflow', missing: <String>[
              'Changes are always shown against the published record. Two older '
                  'versions cannot be compared.',
            ]),
          ],
        ),
        DocsSection(
          id: 'search',
          title: 'Search records',
          children: <Widget>[
            DocsCode('models-search'),
            Bullets(<String>[
              'Set a provider before you query. With none, a query throws.',
              'DVPostgresSearchProvider searches with Postgres full text.',
            ]),
          ],
        ),
        DocsSection(
          id: 'device',
          title: 'Keep settings on the device',
          children: <Widget>[
            DocsCode('models-device'),
            DocsCode('models-device-use'),
            Bullets(<String>[
              'storage: DVModelStorage.device keeps the model on the reader\'s '
                  'device: localStorage in a browser, a small file on a phone '
                  'or desktop. It has no table, page, admin or sync.',
              'Declare it outside lib/models. One in lib/models stops the '
                  'build.',
              'Every field needs a default, so const ReadingSettings() is what '
                  'a new reader has. Fields are String, bool, int, double, num, '
                  'DateTime or an enum from the same file.',
              'ReadingSettings.kept is read before the first frame. '
                  'settings.keep() saves it, and widgets that read '
                  'context.global<ReadingSettings>() rebuild.',
              'storageKey: names where it is kept. Without it the key is '
                  '<package>.<Model>.',
              'A stored value that is old or broken reads back as the defaults '
                  'for the fields it cannot read.',
            ]),
          ],
        ),
        DocsSection(
          id: 'data-api',
          title: 'Serve data models to other sites and apps',
          children: <Widget>[
            DocsText('Every data model designed in Studio has a data API at '
                '/_dartvel/data/<Model>, for your own pages. The same API can '
                'be opened to other sites and apps: turn it on, open the data '
                'models you choose, and give each partner a key.'),
            DocsCode('yaml-data-api'),
            DocsTable(columns: <String>[
              'Request',
              'What it answers',
            ], rows: <List<String>>[
              <String>['GET /_dartvel/data/Article?limit=20', 'A page of '
                  'records, with meta.total and links.next'],
              <String>['?limit=20&offset=40', 'Paging: up to 100 a page'],
              <String>['?filter[status]=published', 'Records whose field has '
                  'that value'],
              <String>['?filter[title][contains]=rain', 'Also ne, startsWith, '
                  'in, and lt, lte, gt, gte on text and dates'],
              <String>['?sort=-publishedAt,title', 'Order, a minus for newest '
                  'first'],
              <String>['GET /_dartvel/data/Article/<key>', 'One record'],
              <String>['POST, PATCH, DELETE', 'With a key, only on a model '
                  'opened for writes, with a key that may write'],
              <String>['GET /_dartvel/data/openapi.json', 'An OpenAPI 3.1 '
                  'description of what the caller may read'],
              <String>['/api/v1/...', 'The same API at a stable address, once '
                  'outside access is on'],
            ]),
            Bullets(<String>[
              'Outside access is off until dataApi.enabled is true, and then '
                  'only the data models you open take keys. Open one in '
                  'pubspec.yaml or with the switches under Other sites and '
                  'apps on the model\'s settings in Studio, which win over the '
                  'file. A model written in code is served only once opened.',
              'Make keys on Studio\'s API screen, read only or read and write, '
                  'for every opened model or one. A key is shown once and kept '
                  'as a fingerprint. Send it as Authorization: Bearer dvk_...',
              'Without a key, a model written in code is read only when it is '
                  'marked public and its own access lets anyone read. '
                  'Sensitive fields are never sent. A record somebody may not '
                  'read answers 404.',
              'Each key is made on one of the rate plans declared under '
                  'platformApi: ratePlans, which limits it as it limits every '
                  'API key. A visitor without a key may make 60 requests a '
                  'minute; publicRateLimit changes it. path moves the stable '
                  'address from /api/v1.',
              'A list that asks for no page answers every record, as it '
                  'always did.',
            ]),
            DocsStatus('Admin, Devtools, and Scaffolding', missing: <String>[
              'Comparing or sorting by a number field: numbers are stored as '
                  'text, so only exact matches are offered.',
              'Cursor paging, per-record policies, and key expiry chosen in '
                  'Studio.',
            ]),
          ],
        ),
        DocsSection(
          id: 'sensitive',
          title: 'Protect sensitive fields',
          children: <Widget>[
            Bullets(<String>[
              'A sensitive field needs subject: on the model, or the build '
                  'stops with DV-PRIVACY-001.',
              'encrypted: true encrypts a String field with keys from '
                  'DARTVEL_FIELD_KEYS.',
              'onErase: DVErase.anonymize keeps the record and blanks the field '
                  'on erasure.',
            ]),
            DocsStatus('Sensitive Model Fields', missing: <String>[
              'Writes that skip the model, such as imports and backfills, store '
                  'encrypted fields as plain '
                  'text.',
              'No key rotation, and showInAdmin does not gate anything yet.',
            ]),
          ],
        ),
        DocsSection(
          id: 'status',
          title: 'Status',
          children: <Widget>[
            DocsStatus('Models'),
          ],
        ),
      ],
    );
