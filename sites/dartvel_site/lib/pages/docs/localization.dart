import 'package:material_ui/material_ui.dart';

import '../../dartvel_client/dartvel_client.dart';

@DVPage(
  title: 'Dartvel localization: typed keys, plurals and ARB catalogues',
  description: 'Declare each string once as a typed key and dartvel i18n tells '
      'you which languages are missing it. Plurals follow the CLDR '
      'rules of each language.',
  showAppBar: false,
)
@pragma('vm:entry-point')
Widget _docsLocalizationPage(BuildContext context) => const DocsArticle(
      page: DVRoutes.docslocalization,
      lead: <String>[
        'Declare each string once as a typed key, and `dartvel i18n` tells you '
            'which languages are missing it.',
        'Plurals follow the CLDR rules of each language.',
      ],
      sections: <DocsSection>[
        DocsSection(
          id: 'keys',
          title: 'Declare keys and load catalogues',
          children: <Widget>[
            DocsCode('i18n-keys'),
            Bullets(<String>[
              'A catalogue is const, with DVTranslationKey keys.',
              'DVPluralForms takes zero, one, two, few, many and other, and '
                  'the language decides which one a count uses.',
            ]),
          ],
        ),
        DocsSection(
          id: 'use',
          title: 'Translate text and counts',
          children: <Widget>[
            DocsCode('i18n-use'),
            Bullets(<String>[
              '{name} placeholders are filled from args, and {count} from the '
                  'count.',
              'A missing key shows the key itself. Pass strict: true to throw '
                  'instead.',
              'DV.I18n.textDirection is rtl for Arabic, Hebrew, Persian and '
                  'the other right-to-left languages.',
            ]),
          ],
        ),
        DocsSection(
          id: 'extract',
          title: 'Keep every language complete',
          children: <Widget>[
            DocsShell(<String>[
              'dartvel i18n extract --locale en --locale fr',
              'dartvel i18n check --strict',
            ]),
            Bullets(<String>[
              'extract finds every DVTranslationKey under lib/ and writes '
                  'lib/l10n/app_<locale>.arb, keeping translations you have.',
              'check lists untranslated and no-longer-used keys per language. '
                  '--strict fails, for CI.',
            ]),
          ],
        ),
        DocsSection(
          id: 'studio',
          title: 'Change the words in Studio',
          children: <Widget>[
            DocsText('The build carries every lib/l10n/app_<locale>.arb into '
                'the app. Studio\'s Translations screen lists each language '
                'with what it is missing, shows each text beside the default '
                'language\'s, and saves a change without a rebuild. Each save '
                'is a new version of that language\'s catalog, with who made '
                'it, kept by the same content workflow as pages and scenes.'),
            Bullets(<String>[
              'A text resolves as: the change for that language, its built-in '
                  'text, the default language\'s change, then the default '
                  'language\'s text.',
              'The server-rendered page already shows the change, and the app '
                  'applies it before its first frame. A language switch reads '
                  '/_dartvel/i18n/<locale>.json, one cached file per language.',
              'A change that drops or renames a placeholder such as {name} or '
                  '{count, plural, ...} is refused, with the reason.',
              'DV.I18n formats every message the same way, changed or built '
                  'in, so plural and select work in a compiled catalogue too.',
              'Add a language there, and export or import one as ARB for a '
                  'translator to work on offline.',
              'Translating a field of a data model per language is not built '
                  'yet.',
            ]),
          ],
        ),
        DocsSection(
          id: 'seo',
          title: 'Tell search engines about each language',
          children: <Widget>[
            DocsShell(<String>[
              '# pubspec.yaml',
              'dartvel:',
              '  seo:',
              '    siteUrl: https://example.com',
              '  i18n:',
              '    locales: [en, fr]',
              '    defaultLocale: en',
            ]),
            DocsText('With two or more locales, `dartvel build web` writes '
                'hreflang links on every page: /about for the default and '
                '/fr/about for French, plus x-default.'),
          ],
        ),
        DocsSection(
          id: 'negotiate',
          title: 'Pick a language for a request',
          children: <Widget>[
            DocsText('dvNegotiateLocale from dartvel_core chooses among your '
                'supported locales. A /fr/ path wins, then a stored '
                'preference, then Accept-Language, then the tenant\'s default, '
                'then your fallback.'),
          ],
        ),
        DocsSection(
          id: 'status',
          title: 'Status',
          children: <Widget>[
            DocsStatus('Internationalization and Localization'),
          ],
        ),
      ],
    );
