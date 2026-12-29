/// The languages an application declares, read from `dartvel.i18n` in one
/// place: the SEO head, the generated router and Studio's Translations screen
/// all take the same answer from [DVI18nLocales.parse].
library dartvel.i18n.locales;

/// The locales a site is built for, from `dartvel.i18n`.
///
/// `locales` lists them and `defaultLocale` names the unprefixed one. No
/// section means one implicit locale, which writes no hreflang at all: a
/// single-language site declaring itself as one alternate of itself reads as
/// a misconfiguration.
class DVI18nLocales {
  const DVI18nLocales({
    required this.locales,
    required this.defaultLocale,
    required this.problems,
    this.declared = false,
    this.param = 'lang',
  });

  final List<String> locales;
  final String defaultLocale;
  final List<String> problems;

  /// Whether `dartvel.i18n` named any locale. Without it [locales] is the
  /// implicit `en`, and a router has no list to hold a requested language to.
  final bool declared;

  /// The query parameter the query strategy reads the language from.
  final String param;

  /// Whether there is anything to write hreflang about.
  bool get multilingual => locales.length > 1;

  /// Reads `dartvel.i18n` from [dartvelSection], the `dartvel:` map of a
  /// pubspec.
  static DVI18nLocales parse(Object? dartvelSection) {
    final Object? section = dartvelSection is Map ? dartvelSection['i18n'] : null;
    final List<String> problems = <String>[];
    if (section == null) {
      return const DVI18nLocales(locales: <String>['en'], defaultLocale: 'en', problems: <String>[]);
    }
    if (section is! Map) {
      problems.add('dartvel.i18n must be a map.');
      return DVI18nLocales(locales: const <String>['en'], defaultLocale: 'en', problems: problems);
    }
    final Object? param = section['param'];
    final Object? raw = section['locales'];
    final List<String> locales = <String>[
      if (raw is List)
        for (final Object? l in raw)
          if (l is String && l.trim().isNotEmpty) l.trim(),
    ];
    if (raw != null && raw is! List) {
      problems.add('dartvel.i18n.locales must be a list of locale tags.');
    }
    final Object? configured = section['defaultLocale'];
    final String? named =
        configured is String && configured.trim().isNotEmpty ? configured.trim() : null;
    final bool declared = locales.isNotEmpty || named != null;
    // A default named without a list is the one language there is.
    if (locales.isEmpty) locales.add(named ?? 'en');
    String defaultLocale = locales.first;
    if (named != null) {
      if (locales.contains(named)) {
        defaultLocale = named;
      } else {
        // A default the site does not have sends x-default to a 404.
        problems.add('dartvel.i18n.defaultLocale is "$named", which is not '
            'one of the locales (${locales.join(', ')}).');
      }
    }
    return DVI18nLocales(
      locales: locales,
      defaultLocale: defaultLocale,
      problems: problems,
      declared: declared,
      param: param is String && param.trim().isNotEmpty ? param.trim() : 'lang',
    );
  }
}
