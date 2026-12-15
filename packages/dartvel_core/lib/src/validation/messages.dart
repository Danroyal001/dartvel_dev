/// The words validation says, by locale.
library;

/// The messages a refused rule is told in.
///
/// English is built in. An application adds a language with [add], or by
/// loading its catalogue with the keys `validation.<rule>` (the Flutter side's
/// `I18n.load` forwards those here), and a server picks the language of the
/// request with [negotiate]. A message is a template: `{attribute}` is the
/// field's name as the reader knows it, and each rule adds its own
/// (`{min}`, `{max}`, `{other}`, `{values}`).
abstract final class DVValidationMessages {
  static final Map<String, Map<String, String>> _catalogues =
      <String, Map<String, String>>{};

  /// The language used when none is asked for. Null is English.
  static String? defaultLocale;

  /// Adds [templates] to [locale] (`fr`, `pt-BR`), keyed by rule (`required`,
  /// `min.string`). Keys already there are replaced.
  static void add(String locale, Map<String, String> templates) {
    _catalogues
        .putIfAbsent(_normal(locale), () => <String, String>{})
        .addAll(templates);
  }

  /// Forgets every language but English and clears [defaultLocale].
  static void reset() {
    _catalogues.clear();
    defaultLocale = null;
  }

  /// The locales with a catalogue.
  static List<String> get locales => _catalogues.keys.toList(growable: false);

  /// The catalogue language best matching an `Accept-Language` value, or null
  /// when none of the languages asked for has one (English then applies).
  /// Quality values order the choice; `de-AT` falls back to `de`.
  static String? negotiate(String? acceptLanguage) {
    if (acceptLanguage == null || acceptLanguage.trim().isEmpty) return null;
    final List<({String tag, double quality})> asked = <({String tag, double quality})>[];
    for (final String part in acceptLanguage.split(',')) {
      final List<String> pieces = part.trim().split(';');
      final String tag = pieces.first.trim();
      if (tag.isEmpty || tag == '*') continue;
      double quality = 1;
      for (final String parameter in pieces.skip(1)) {
        final String text = parameter.trim();
        if (text.startsWith('q=')) quality = double.tryParse(text.substring(2)) ?? 0;
      }
      if (quality > 0) asked.add((tag: tag, quality: quality));
    }
    asked.sort((a, b) => b.quality.compareTo(a.quality));
    for (final ({String tag, double quality}) choice in asked) {
      for (final String candidate in _fallbacks(choice.tag)) {
        if (_catalogues.containsKey(candidate)) return candidate;
      }
    }
    return null;
  }

  /// The template for [key] in [locale], falling back through the language
  /// (`fr-CA` to `fr`) and then English; null when nothing says it.
  static String? template(String key, {String? locale}) {
    for (final String candidate in _fallbacks(locale ?? defaultLocale ?? 'en')) {
      final String? found = _catalogues[candidate]?[key];
      if (found != null) return found;
    }
    return _english[key];
  }

  static String _normal(String locale) => locale.replaceAll('_', '-').toLowerCase();

  static List<String> _fallbacks(String locale) {
    final String tag = _normal(locale);
    final List<String> out = <String>[tag];
    final int dash = tag.indexOf('-');
    if (dash > 0) out.add(tag.substring(0, dash));
    return out;
  }

  /// Fills [template]'s `{name}` slots from [values].
  static String fill(String template, Map<String, Object?> values) =>
      template.replaceAllMapped(RegExp(r'\{(\w+)\}'), (Match m) {
        final String name = m.group(1)!;
        return values.containsKey(name) ? '${values[name]}' : m.group(0)!;
      });

  static const Map<String, String> _english = <String, String>{
    'invalid': '{attribute} is invalid.',
    'required': '{attribute} is required.',
    'present': '{attribute} has to be present.',
    'filled': '{attribute} must not be empty.',
    'prohibited': '{attribute} is not allowed.',
    'accepted': '{attribute} has to be accepted.',
    'declined': '{attribute} has to be declined.',
    'string': '{attribute} has to be text.',
    'integer': '{attribute} has to be a whole number.',
    'numeric': '{attribute} has to be a number.',
    'boolean': '{attribute} has to be true or false.',
    'list': '{attribute} has to be a list.',
    'date': '{attribute} has to be a date.',
    'before': '{attribute} has to be a date before {other}.',
    'beforeOrEqual': '{attribute} has to be a date on or before {other}.',
    'after': '{attribute} has to be a date after {other}.',
    'afterOrEqual': '{attribute} has to be a date on or after {other}.',
    'min.numeric': '{attribute} has to be at least {min}.',
    'min.string': '{attribute} has to be at least {min} characters.',
    'min.list': '{attribute} has to be at least {min} items.',
    'max.numeric': '{attribute} has to be at most {max}.',
    'max.string': '{attribute} has to be at most {max} characters.',
    'max.list': '{attribute} has to be at most {max} items.',
    'between.numeric': '{attribute} has to be between {min} and {max}.',
    'between.string': '{attribute} has to be between {min} and {max} characters.',
    'between.list': '{attribute} has to have between {min} and {max} items.',
    'size.numeric': '{attribute} has to be {size}.',
    'size.string': '{attribute} has to be {size} characters.',
    'size.list': '{attribute} has to have {size} items.',
    'digits': '{attribute} has to be {digits} digits.',
    'digitsBetween': '{attribute} has to be between {min} and {max} digits.',
    'multipleOf': '{attribute} has to be a multiple of {value}.',
    'email': '{attribute} has to be a valid email address.',
    'url': '{attribute} has to be a valid URL.',
    'uuid': '{attribute} has to be a valid UUID.',
    'ip': '{attribute} has to be a valid IP address.',
    'ipv4': '{attribute} has to be a valid IPv4 address.',
    'ipv6': '{attribute} has to be a valid IPv6 address.',
    'json': '{attribute} has to be valid JSON.',
    'regex': '{attribute} does not match the pattern {pattern}.',
    'notRegex': '{attribute} is in a format that is not allowed.',
    'alpha': '{attribute} may only contain letters.',
    'alphaNum': '{attribute} may only contain letters and numbers.',
    'alphaDash': '{attribute} may only contain letters, numbers, dashes and underscores.',
    'lowercase': '{attribute} has to be lowercase.',
    'uppercase': '{attribute} has to be uppercase.',
    'startsWith': '{attribute} has to start with one of {values}.',
    'endsWith': '{attribute} has to end with one of {values}.',
    'oneOf': '{attribute} has to be one of {values}.',
    'noneOf': '{attribute} cannot be one of {values}.',
    'distinct': '{attribute} has a duplicate value.',
    'confirmed': '{attribute} confirmation does not match.',
    'same': '{attribute} has to match {other}.',
    'different': '{attribute} has to be different from {other}.',
    'unique': '{attribute} has already been taken.',
    'exists': 'the selected {attribute} does not exist.',
  };
}
