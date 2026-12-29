// Studio's Translations screen: every language with what is missing, each
// language and each key at its own URL, server-rendered like every Studio
// screen, and an API that stores a change, refuses one that breaks a
// placeholder, adds a language and moves a language in and out as ARB.
import 'dart:convert';

import 'package:dartvel_core/dartvel.dart';
import 'package:test/test.dart';

const DVCompiledCatalogues _compiled = DVCompiledCatalogues(
  defaultLocale: 'en',
  messages: <String, Map<String, String>>{
    'en': <String, String>{
      'home.title': 'Welcome',
      'home.greeting': 'Hello {name}',
      'nav.about': 'About us',
    },
    'fr': <String, String>{'home.title': 'Bienvenue'},
  },
);

Request _request(String method, String path, {Object? body}) => Request(
  method: method,
  url: Uri.parse('http://localhost/__studio/api/$path'),
  headers: Headers(<String, String>{
    'x-dartvel-csrf-token': 'test-token-test-token-test-token',
    if (body != null) 'content-type': 'application/json',
  }),
  bodyStream: body == null
      ? const Stream<List<int>>.empty()
      : Stream<List<int>>.value(utf8.encode(jsonEncode(body))),
);

void main() {
  late DVStudioApi api;
  late DVInterfaceText text;

  setUp(() {
    final MemoryDVDatabaseAdapter database = MemoryDVDatabaseAdapter();
    text = DVInterfaceText(database: () => database, compiled: () => _compiled);
    api = DVStudioApi(database: database, interfaceText: text);
  });

  Future<(int, Object?)> call(
    String method,
    String path, {
    Object? body,
  }) async {
    final Response response = await api.respond(
      _request(method, path, body: body),
      path,
    );
    final String raw = utf8.decode(await response.body!.bytes());
    return (response.status, raw.isEmpty ? null : jsonDecode(raw));
  }

  group('API', () {
    test('lists languages with what is missing and changed', () async {
      final (int status, Object? body) = await call('GET', 'translations');
      expect(status, 200);
      final List<Object?> locales = (body! as Map)['locales']! as List<Object?>;
      expect(locales.map((Object? l) => (l! as Map)['locale']), <String>[
        'en',
        'fr',
      ]);
      expect((locales[1]! as Map)['missing'], 2);
    });

    test('stores a change, refuses a broken placeholder, removes', () async {
      var (int status, Object? body) = await call(
        'PUT',
        'translations/fr/nav.about',
        body: <String, Object?>{'text': 'À propos'},
      );
      expect(status, 200);
      expect((body! as Map)['text'], 'À propos');
      expect(await text.resolve('fr', 'nav.about'), 'À propos');

      (status, body) = await call(
        'PUT',
        'translations/fr/home.greeting',
        body: <String, Object?>{'text': 'Bonjour'},
      );
      expect(status, 422);
      expect((body! as Map)['message'], contains('{name}'));

      (status, body) = await call('DELETE', 'translations/fr/nav.about');
      expect(status, 200);
      expect((body! as Map)['change'], isNull);
    });

    test('a write without the CSRF header is refused', () async {
      final Response response = await api.respond(
        Request(
          method: 'PUT',
          url: Uri.parse(
            'http://localhost/__studio/api/translations/fr/nav.about',
          ),
          headers: Headers(const <String, String>{}),
          bodyStream: Stream<List<int>>.value(utf8.encode('{"text":"x"}')),
        ),
        'translations/fr/nav.about',
      );
      expect(response.status, 403);
      expect(await text.overrides('fr'), isEmpty);
    });

    test('adds a language, exports and imports ARB', () async {
      var (int status, Object? body) = await call(
        'POST',
        'translations',
        body: <String, Object?>{'locale': 'yo'},
      );
      expect(status, 200);
      expect(
        ((body! as Map)['locales']! as List).map(
          (Object? l) => (l! as Map)['locale'],
        ),
        contains('yo'),
      );

      (status, body) = await call(
        'POST',
        'translations/yo/import',
        body: <String, Object?>{
          'arb': jsonEncode(<String, Object?>{
            '@@locale': 'yo',
            'home.title': 'Ẹ káàbọ̀',
          }),
        },
      );
      expect(status, 200);
      expect((body! as Map)['saved'], 1);

      final Response export = await api.respond(
        _request('GET', 'translations/yo/export'),
        'translations/yo/export',
      );
      expect(export.headers.get('content-disposition'), contains('app_yo.arb'));
      final Map<Object?, Object?> arb = jsonDecode(
        utf8.decode(await export.body!.bytes()),
      ) as Map<Object?, Object?>;
      expect(arb['home.title'], 'Ẹ káàbọ̀');
      expect(arb['nav.about'], '');
    });

    test('an unknown language is a 404', () async {
      final (int status, Object? _) = await call('GET', 'translations/xx');
      expect(status, 404);
    });
  });

  group('documents', () {
    final DVStudioScreenSpec screen = dvStudioScreenFor('translations')!;

    test('the screen is listed with its own URL', () {
      expect(
        dvStudioTargetFor(
          '/__studio/translations/fr/nav.about',
          mount: '/__studio',
        )!.object,
        <String>['fr', 'nav.about'],
      );
      expect(screen.label, 'Translations');
    });

    test('the screen lists each language, linked', () async {
      final DVStudioDocument document = dvStudioDocumentFor(
        DVStudioTarget(screen: screen),
        mount: '/__studio',
        data: DVStudioProjectData(
          translations: await dvStudioTranslationsSummary(text),
        ),
      );
      expect(document.html, contains('<caption>Languages</caption>'));
      expect(document.html, contains('href="/__studio/translations/fr"'));
      expect(document.text.join(' '), contains('2 missing'));
    });

    test('a language lists every key with the original and its text', () async {
      await text.save('fr', 'nav.about', 'À propos');
      final DVStudioDocument document = dvStudioDocumentFor(
        DVStudioTarget(screen: screen, object: const <String>['fr']),
        mount: '/__studio',
        data: DVStudioProjectData(
          translations: await dvStudioTranslationsSummary(text),
          translationEntries: <String, Object?>{
            'locale': 'fr',
            'entries': <Object?>[
              for (final DVInterfaceTextEntry e in await text.entries('fr'))
                e.toJson(),
            ],
          },
        ),
      );
      expect(document.heading, contains('fr'));
      expect(
        document.html,
        contains('href="/__studio/translations/fr/nav.about"'),
      );
      expect(document.html, contains('À propos'));
      expect(document.html, contains('About us'));
      expect(document.text, contains('Missing'));
      expect(document.html, contains('/__studio/api/translations/fr/export'));
    });

    test('a key has its own document', () async {
      final DVStudioDocument document = dvStudioDocumentFor(
        DVStudioTarget(
          screen: screen,
          object: const <String>['fr', 'home.greeting'],
        ),
        mount: '/__studio',
        data: DVStudioProjectData(
          translationEntries: <String, Object?>{
            'locale': 'fr',
            'entries': <Object?>[
              for (final DVInterfaceTextEntry e in await text.entries('fr'))
                e.toJson(),
            ],
          },
        ),
      );
      expect(document.heading, 'home.greeting');
      expect(document.html, contains('Hello {name}'));
      expect(document.html, contains('{name}'));
    });
  });
}
