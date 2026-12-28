// Interface text changed in Studio, served without a rebuild.
//
// The build compiles each language's catalogue (lib/l10n/app_<locale>.arb)
// into the project graph. Studio publishes a change to one string as a version
// of that language's catalog in the content workflow, and everything that
// shows the string -- the server render, the client after takeover --
// resolves it as: the change for that language, the compiled text for that
// language, then the default language's change, then its compiled text. A change that drops or renames a
// placeholder the compiled string has is refused, because the page that
// fills it in would print the raw braces or lose the value.
import 'dart:convert';

import 'package:dartvel_core/dartvel.dart';
import 'package:test/test.dart';

const DVCompiledCatalogues _compiled = DVCompiledCatalogues(
  defaultLocale: 'en',
  messages: <String, Map<String, String>>{
    'en': <String, String>{
      'home.title': 'Welcome',
      'home.greeting': 'Hello {name}',
      'inbox.count':
          '{count, plural, one{{count} message} other{{count} messages}}',
      'nav.about': 'About us',
    },
    'fr': <String, String>{
      'home.title': 'Bienvenue',
      'home.greeting': 'Bonjour {name}',
    },
  },
);

void main() {
  late MemoryDVDatabaseAdapter database;
  late DVInterfaceText text;

  setUp(() {
    database = MemoryDVDatabaseAdapter();
    text = DVInterfaceText(database: () => database, compiled: () => _compiled);
  });

  group('placeholders', () {
    test('reads simple, plural and nested arguments', () {
      expect(dvMessageArguments('Hello {name}'), <String, String>{'name': ''});
      expect(
        dvMessageArguments(
          '{count, plural, one{{count} message from {sender}} other{{count} messages}}',
        ),
        <String, String>{'count': 'plural', 'sender': ''},
      );
      expect(dvMessageArguments("It''s '{literal}' {x}"), <String, String>{
        'x': '',
      });
    });

    test('an unbalanced brace is a problem, not a crash', () {
      expect(
        dvMessageProblem(compiled: 'Hello {name}', text: 'Salut {name'),
        isNotNull,
      );
    });

    test(
      'dropping or renaming a placeholder is refused, reordering is fine',
      () {
        expect(
          dvMessageProblem(compiled: 'Hello {name}', text: 'Salut'),
          contains('{name}'),
        );
        expect(
          dvMessageProblem(compiled: 'Hello {name}', text: 'Salut {nom}'),
          contains('{nom}'),
        );
        expect(
          dvMessageProblem(compiled: '{a} and {b}', text: '{b} puis {a}'),
          isNull,
        );
        expect(
          dvMessageProblem(
            compiled: '{count, plural, one{# item} other{# items}}',
            text: '{count} articles',
          ),
          contains('plural'),
        );
      },
    );
  });

  group('resolving', () {
    test(
      'falls back from the change to compiled to the default language',
      () async {
        expect(await text.resolve('fr', 'home.title'), 'Bienvenue');
        // Missing in French: the default language's compiled text.
        expect(await text.resolve('fr', 'nav.about'), 'About us');
        await text.save('en', 'nav.about', 'About');
        // The default language's change reaches the language missing it.
        expect(await text.resolve('fr', 'nav.about'), 'About');
        await text.save('fr', 'nav.about', 'À propos');
        expect(await text.resolve('fr', 'nav.about'), 'À propos');
        expect(await text.resolve('en', 'nav.about'), 'About');
        expect(await text.remove('fr', 'nav.about'), isTrue);
        expect(await text.resolve('fr', 'nav.about'), 'About');
      },
    );

    test(
      'a change that breaks a placeholder is refused and not stored',
      () async {
        await expectLater(
          text.save('fr', 'home.greeting', 'Bonjour'),
          throwsA(
            isA<DVInterfaceTextRefusal>().having(
              (DVInterfaceTextRefusal r) => r.message,
              'message',
              contains('{name}'),
            ),
          ),
        );
        expect(await text.resolve('fr', 'home.greeting'), 'Bonjour {name}');
      },
    );

    test('a key no catalogue has is refused', () async {
      await expectLater(
        text.save('fr', 'nope', 'x'),
        throwsA(isA<DVInterfaceTextRefusal>()),
      );
    });

    test(
      'the entries of a language say what is missing and what is changed',
      () async {
        await text.save('fr', 'nav.about', 'À propos');
        final List<DVInterfaceTextEntry> entries = await text.entries('fr');
        final DVInterfaceTextEntry about = entries.firstWhere(
          (DVInterfaceTextEntry e) => e.key == 'nav.about',
        );
        expect(about.original, 'About us');
        expect(about.compiled, isNull);
        expect(about.change, 'À propos');
        expect(about.missing, isFalse);
        final DVInterfaceTextEntry count = entries.firstWhere(
          (DVInterfaceTextEntry e) => e.key == 'inbox.count',
        );
        expect(count.missing, isTrue);
        expect(count.placeholders, <String>['count']);
      },
    );
  });

  group('languages', () {
    test('compiled first, then added; a bad tag is refused', () async {
      expect(await text.locales(), <String>['en', 'fr']);
      await text.addLocale('pt-BR');
      expect(await text.locales(), <String>['en', 'fr', 'pt-BR']);
      await expectLater(
        text.addLocale('../etc'),
        throwsA(isA<DVInterfaceTextRefusal>()),
      );
      // Every key is missing in a new language until somebody writes it.
      final List<DVInterfaceTextEntry> entries = await text.entries('pt-BR');
      expect(entries.every((DVInterfaceTextEntry e) => e.missing), isTrue);
    });
  });

  group('where it is kept', () {
    test(
      'each save is a published version of the language\'s catalog in the '
      'content workflow, with its history',
      () async {
        await text.save('fr', 'home.title', 'Salut');
        await text.save('fr', 'home.title', 'Bonjour à tous');
        await text.remove('fr', 'home.title');
        final DVContentWorkflow<DVInterfaceTextChanges> versions =
            DVContentWorkflow<DVInterfaceTextChanges>(
          kind: dvInterfaceTextKind,
          encode: (DVInterfaceTextChanges c) => c.toJson(),
          decode: DVInterfaceTextChanges.fromJson,
          documentId: (DVInterfaceTextChanges c) => c.locale,
          actorId: (Object? user) => 'test',
          database: database,
        );
        final List<DVContentVersion<DVInterfaceTextChanges>> all =
            await versions.versions('fr');
        expect(all, hasLength(3));
        expect(all[1].document.texts, <String, String>{
          'home.title': 'Bonjour à tous',
        });
        final DVContentVersion<DVInterfaceTextChanges>? live =
            await versions.current('fr');
        expect(live!.document.texts, isEmpty);
        expect(live.author, 'studio');
      },
    );

    test('an import is one version, so it rolls back as one', () async {
      await text.importArb(
        'fr',
        jsonEncode(<String, Object?>{'home.title': 'A', 'nav.about': 'B'}),
      );
      final List<Map<String, Object?>> rows = await database.query(
        'SELECT id FROM dartvel_content_versions WHERE kind = ?',
        <Object?>[dvInterfaceTextKind],
      );
      expect(rows, hasLength(1));
    });

    test('an added language is a Studio setting, not a table', () async {
      await text.addLocale('de');
      expect(await dvStudioSetting(database, dvInterfaceLocalesSetting),
          <Object?>['de']);
      final DVInterfaceText again =
          DVInterfaceText(database: () => database, compiled: () => _compiled);
      expect(await again.locales(), <String>['en', 'fr', 'de']);
    });
  });

  group('ARB', () {
    test('export carries the resolved text with the locale', () async {
      await text.save('fr', 'nav.about', 'À propos');
      final Map<String, Object?> arb = (jsonDecode(
        await text.exportArb('fr'),
      ) as Map).cast<String, Object?>();
      expect(arb['@@locale'], 'fr');
      expect(arb['nav.about'], 'À propos');
      expect(arb['home.title'], 'Bienvenue');
      // Untranslated keys are exported empty, for a translator to fill.
      expect(arb['inbox.count'], '');
    });

    test('import saves what is good and names what it refused', () async {
      final DVInterfaceTextImport result = await text.importArb(
        'fr',
        jsonEncode(<String, Object?>{
          '@@locale': 'fr',
          'nav.about': 'À propos',
          '@nav.about': <String, Object?>{'description': 'menu'},
          'home.greeting': 'Bonjour',
          'unknown.key': 'x',
          // Same as compiled: not a change, nothing stored.
          'home.title': 'Bienvenue',
          'inbox.count': '',
        }),
      );
      expect(result.saved, 1);
      expect(
        result.refused.keys,
        containsAll(<String>['home.greeting', 'unknown.key']),
      );
      expect(await text.resolve('fr', 'nav.about'), 'À propos');
      expect((await text.overrides('fr')).keys, <String>['nav.about']);
    });

    test('import of something that is not ARB is refused', () async {
      await expectLater(
        text.importArb('fr', 'not json'),
        throwsA(isA<DVInterfaceTextRefusal>()),
      );
    });
  });

  group('the client catalogue', () {
    test('one JSON per language with a version that changes on save', () async {
      final DVInterfaceTextCatalogue before = await text.clientCatalogue('fr');
      expect(jsonDecode(before.body)['messages'], isEmpty);
      await text.save('fr', 'nav.about', 'À propos');
      final DVInterfaceTextCatalogue after = await text.clientCatalogue('fr');
      expect(after.etag, isNot(before.etag));
      expect(jsonDecode(after.body)['messages'], <String, Object?>{
        'nav.about': 'À propos',
      });
    });

    test(
      'served at /_dartvel/i18n/<locale>.json with an ETag and 304',
      () async {
        await text.save('en', 'home.title', 'Hi there');
        final Response? response = await text.respond(
          Request(
            method: 'GET',
            url: Uri.parse('http://localhost$dvInterfaceTextPath/en.json'),
            headers: Headers(const <String, String>{}),
            bodyStream: const Stream<List<int>>.empty(),
          ),
        );
        expect(response!.status, 200);
        final String etag = response.headers.get('etag')!;
        expect(response.headers.get('cache-control'), contains('no-cache'));
        final Map<String, Object?> body = (jsonDecode(
          utf8.decode(await response.body!.bytes()),
        ) as Map).cast<String, Object?>();
        expect((body['messages']! as Map)['home.title'], 'Hi there');

        final Response? again = await text.respond(
          Request(
            method: 'GET',
            url: Uri.parse('http://localhost$dvInterfaceTextPath/en.json'),
            headers: Headers(<String, String>{'if-none-match': etag}),
            bodyStream: const Stream<List<int>>.empty(),
          ),
        );
        expect(again!.status, 304);

        expect(
          await text.respond(
            Request(
              method: 'GET',
              url: Uri.parse('http://localhost/other'),
              headers: Headers(const <String, String>{}),
              bodyStream: const Stream<List<int>>.empty(),
            ),
          ),
          isNull,
        );
        final Response? unknown = await text.respond(
          Request(
            method: 'GET',
            url: Uri.parse('http://localhost$dvInterfaceTextPath/xx.json'),
            headers: Headers(const <String, String>{}),
            bodyStream: const Stream<List<int>>.empty(),
          ),
        );
        expect(unknown!.status, 404);
      },
    );
  });

  group('the server render', () {
    const String page =
        '<!DOCTYPE html><html lang="fr"><head>'
        '<title>Bienvenue</title></head><body>'
        '<nav><a href="/about" aria-label="About us">About us</a></nav>'
        '<h1> Bienvenue </h1><p>Bonjour Ada</p>'
        '<script>var t = "Bienvenue";</script>'
        '<p>Bienvenue chez nous</p></body></html>';

    test('a page with no changes is returned as it was', () async {
      expect(await text.translatePage(page), page);
    });

    test(
      'whole text and labels are replaced, scripts and partial matches are not',
      () async {
        await text.save('fr', 'home.title', 'Salut');
        await text.save('fr', 'nav.about', 'À propos');
        await text.save('fr', 'home.greeting', 'Coucou {name} !');
        final String out = await text.translatePage(page);
        expect(out, contains('<title>Salut</title>'));
        expect(out, contains('<h1> Salut </h1>'));
        expect(out, contains('aria-label="À propos">À propos</a>'));
        expect(out, contains('<p>Coucou Ada !</p>'));
        // Not the interface string on its own: left alone.
        expect(out, contains('<p>Bienvenue chez nous</p>'));
        expect(out, contains('var t = "Bienvenue";'));
        // The client reads the same changes from the page, before any request.
        expect(out, contains('id="dartvel-interface-text"'));
      },
    );

    test('a page in a language nobody changed is untouched', () async {
      await text.save('fr', 'home.title', 'Salut');
      const String english =
          '<html lang="en"><body><h1>Welcome</h1></body></html>';
      expect(await text.translatePage(english), english);
    });
  });
  group('formatting a changed message', () {
    test('fills placeholders, picks the plural branch, keeps the unknown', () {
      expect(dvFormatMessage('Hello {name}', args: <String, String>{'name': 'Ada'}),
          'Hello Ada');
      const String inbox =
          '{count, plural, =0{No messages} one{# message} other{# messages from {sender}}}';
      expect(dvFormatMessage(inbox, count: 0), 'No messages');
      expect(dvFormatMessage(inbox, count: 1), '1 message');
      expect(
          dvFormatMessage(inbox,
              count: 5, args: <String, String>{'sender': 'Bo'}),
          '5 messages from Bo');
      // Russian: 3 is "few", 5 is "many".
      const String files = '{count, plural, one{# файл} few{# файла} many{# файлов} other{# файла}}';
      expect(dvFormatMessage(files, count: 3, locale: 'ru'), '3 файла');
      expect(dvFormatMessage(files, count: 5, locale: 'ru'), '5 файлов');
      expect(
          dvFormatMessage('{who, select, she{She} other{They}} left',
              args: <String, String>{'who': 'she'}),
          'She left');
      expect(dvFormatMessage('Hi {name}'), 'Hi {name}');
      // A broken message is shown as written rather than throwing mid-render.
      expect(dvFormatMessage('Hi {name'), 'Hi {name');
    });
  });
}
