// Interface text changed in Studio reaches the running app.
//
// The server writes one language's changes into the page it renders and
// answers them at /_dartvel/i18n/<locale>.json. DV.I18n applies them over the
// catalogues the app loaded, so DV.I18n.t and DV.I18n.plural give what the
// server-rendered page already showed, and Flutter takes over with the same
// words.
import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:flutter_test/flutter_test.dart';

const DVTranslationKey _title = DVTranslationKey('home.title');
const DVTranslationKey _greeting = DVTranslationKey('home.greeting');
const DVTranslationKey _inbox = DVTranslationKey('inbox.count');

void main() {
  setUp(() {
    const DVI18n().reset();
    const DVI18n().load(const DVTranslationCatalog(
      locale: LocaleTag('fr'),
      messages: <DVTranslationKey, String>{
        _title: 'Bienvenue',
        _greeting: 'Bonjour {name}',
      },
      plurals: <DVTranslationKey, DVPluralForms>{
        _inbox: DVPluralForms(one: '{count} message', other: '{count} messages'),
      },
    ));
    const DVI18n().useLocale(const LocaleTag('fr'));
  });

  test('a change from the server wins over the loaded catalogue', () {
    const DVI18n i18n = DVI18n();
    expect(i18n.t(_title), 'Bienvenue');
    final bool changed = i18n.applyServerText(
        '{"locale":"fr","version":"abc","messages":{"home.title":"Salut",'
        '"home.greeting":"Coucou {name} !"}}');
    expect(changed, isTrue);
    expect(i18n.t(_title), 'Salut');
    expect(i18n.t(_greeting, args: <String, String>{'name': 'Ada'}),
        'Coucou Ada !');
    expect(i18n.serverTextVersion('fr'), 'abc');
    // The same version again changes nothing, so nothing is rebuilt.
    expect(
        i18n.applyServerText(
            '{"locale":"fr","version":"abc","messages":{"home.title":"Salut"}}'),
        isFalse);
  });

  test('a plural change is an ICU message, chosen by the language rules', () {
    const DVI18n i18n = DVI18n();
    i18n.applyServerText('{"locale":"fr","version":"v2","messages":'
        '{"inbox.count":"{count, plural, one{# courriel} other{# courriels}}"}}');
    // French: 0 and 1 are "one".
    expect(i18n.plural(_inbox, 0), '0 courriel');
    expect(i18n.plural(_inbox, 3), '3 courriels');
  });

  test('another language is not affected, and garbage is ignored', () {
    const DVI18n i18n = DVI18n();
    i18n.applyServerText(
        '{"locale":"de","version":"x","messages":{"home.title":"Willkommen"}}');
    expect(i18n.t(_title), 'Bienvenue');
    expect(i18n.applyServerText('not json'), isFalse);
    expect(i18n.applyServerText('{"messages":"no"}'), isFalse);
  });
  test(
    'a compiled message is formatted as a changed one is: one formatter, '
    'ICU select and plural included',
    () {
      const DVI18n i18n = DVI18n();
      const DVTranslationKey replied = DVTranslationKey('thread.replied');
      i18n.load(const DVTranslationCatalog(
        locale: LocaleTag('fr'),
        messages: <DVTranslationKey, String>{
          replied: '{who, select, her {Elle a} other {Ils ont}} répondu',
        },
      ));
      expect(i18n.t(replied, args: <String, String>{'who': 'her'}),
          'Elle a répondu');
      // A plural form with ICU in it is formatted too.
      i18n.load(const DVTranslationCatalog(
        locale: LocaleTag('fr'),
        plurals: <DVTranslationKey, DVPluralForms>{
          _inbox: DVPluralForms(
              other: '{count, plural, =0 {aucun message} other {# messages}}'),
        },
      ));
      expect(i18n.plural(_inbox, 0), 'aucun message');
      // A message ICU cannot read still has its plain placeholders filled.
      i18n.load(const DVTranslationCatalog(
        locale: LocaleTag('fr'),
        messages: <DVTranslationKey, String>{replied: 'Bonjour {name} }'},
      ));
      expect(i18n.t(replied, args: <String, String>{'name': 'Ada'}),
          'Bonjour Ada }');
    },
  );
}
