/// The picture a link to a page unfurls as (`og:image`, `twitter:image`): a
/// 1200 x 630 card the build draws for every public route, in the app's own
/// theme, with the page's title as its headline and the page itself beside it.
///
/// A card is an SEO setting like the title or the description, and is
/// resolved the same way: `dartvel.seo.card` in pubspec.yaml is the global
/// value, `@DVPage(card: ...)` (or a page's own `buildWebSeo`) the page's, and
/// they merge field by field -- what the page sets wins, what it leaves unset
/// falls back to the global value, then to the built-in default.
library;

import 'dart:convert';

/// How a card is laid out.
enum DVSeoCardLayout {
  /// The headline on the left, the page's screenshot on the right, bleeding
  /// off the edge like a product shot. The default.
  screenshot,

  /// The screenshot (or [DVSeoCard.image]) fills the card, under a scrim the
  /// headline sits on.
  fullBleed,

  /// Words only: logo, eyebrow, headline and subline, larger.
  text,
}

/// Which of the app's two themes a card is drawn in.
enum DVSeoCardScheme { light, dark }

/// A page's or the app's card settings. Every field is optional; null means
/// "not set here", so [merge] can fall back field by field.
class DVSeoCard {
  const DVSeoCard({
    this.enabled,
    this.layout,
    this.scheme,
    this.headline,
    this.subline,
    this.eyebrow,
    this.image,
    this.logo,
    this.background,
    this.foreground,
    this.accent,
    this.font,
    this.headlineSize,
    this.padding,
    this.builder,
  });

  /// False: no card. The page keeps the app's `seo.image`, or none.
  final bool? enabled;

  final DVSeoCardLayout? layout;

  /// The theme the card is drawn in; light unless set.
  final DVSeoCardScheme? scheme;

  /// The big line. By default the page's title, less the site name the card
  /// already shows beside the logo ([dvSeoCardHeadline]).
  final String? headline;

  /// The one line under it. By default the first sentence of the page's
  /// description ([dvSeoCardSubline]).
  final String? subline;

  /// A short label above the headline (`NEW`, `Docs`, a category). None by
  /// default.
  final String? eyebrow;

  /// A picture in place of the page's screenshot: a blog post's cover, a
  /// product photo. A path under the web root or an absolute URL.
  final String? image;

  /// The logo beside the site name; the app icon by default.
  final String? logo;

  /// Colours as ARGB (`0xFF0B1020`); the app theme's surface, onSurface and
  /// primary by default.
  final int? background;
  final int? foreground;
  final int? accent;

  /// A font family the app has; the theme's display font by default.
  final String? font;

  /// The largest the headline may be set, in pixels on the 1200 x 630 card
  /// (it shrinks to fit, never below 36). 68 by default.
  final double? headlineSize;

  /// The card's margin, in pixels. 64 by default.
  final double? padding;

  /// A widget that draws the whole card instead of the built-in template:
  /// `Widget Function(BuildContext context, DVSeoCardContent card)`, a
  /// top-level or static function. It is drawn by the app, in the app's theme,
  /// through the same capture as every page, so it is built like any page.
  final Function? builder;

  /// Whether a card is drawn at all: on unless something said false.
  bool get isEnabled => enabled ?? true;

  /// This card with what [page] sets laid over it, field by field.
  DVSeoCard merge(DVSeoCard? page) {
    if (page == null) return this;
    return DVSeoCard(
      enabled: page.enabled ?? enabled,
      layout: page.layout ?? layout,
      scheme: page.scheme ?? scheme,
      headline: page.headline ?? headline,
      subline: page.subline ?? subline,
      eyebrow: page.eyebrow ?? eyebrow,
      image: page.image ?? image,
      logo: page.logo ?? logo,
      background: page.background ?? background,
      foreground: page.foreground ?? foreground,
      accent: page.accent ?? accent,
      font: page.font ?? font,
      headlineSize: page.headlineSize ?? headlineSize,
      padding: page.padding ?? padding,
      builder: page.builder ?? builder,
    );
  }

  /// What the capture and the cache need to know; [builder] only as a flag,
  /// since a function is not data.
  Map<String, Object?> toJson() => <String, Object?>{
        if (enabled != null) 'enabled': enabled,
        if (layout != null) 'layout': layout!.name,
        if (scheme != null) 'scheme': scheme!.name,
        if (headline != null) 'headline': headline,
        if (subline != null) 'subline': subline,
        if (eyebrow != null) 'eyebrow': eyebrow,
        if (image != null) 'image': image,
        if (logo != null) 'logo': logo,
        if (background != null) 'background': background,
        if (foreground != null) 'foreground': foreground,
        if (accent != null) 'accent': accent,
        if (font != null) 'font': font,
        if (headlineSize != null) 'headlineSize': headlineSize,
        if (padding != null) 'padding': padding,
        if (builder != null) 'builder': true,
      };

  factory DVSeoCard.fromJson(Map<String, Object?> json) => DVSeoCard(
        enabled: json['enabled'] as bool?,
        layout: _enumOrNull(DVSeoCardLayout.values, json['layout']),
        scheme: _enumOrNull(DVSeoCardScheme.values, json['scheme']),
        headline: json['headline'] as String?,
        subline: json['subline'] as String?,
        eyebrow: json['eyebrow'] as String?,
        image: json['image'] as String?,
        logo: json['logo'] as String?,
        background: (json['background'] as num?)?.toInt(),
        foreground: (json['foreground'] as num?)?.toInt(),
        accent: (json['accent'] as num?)?.toInt(),
        font: json['font'] as String?,
        headlineSize: (json['headlineSize'] as num?)?.toDouble(),
        padding: (json['padding'] as num?)?.toDouble(),
      );

  /// The keys `dartvel.seo.card` accepts.
  static const Set<String> configKeys = <String>{
    'enabled', 'layout', 'scheme', 'headline', 'subline', 'eyebrow', 'image',
    'logo', 'background', 'foreground', 'accent', 'font', 'headlineSize',
    'padding',
  };

  /// `dartvel.seo.card` from pubspec.yaml: absent (null), `true`, `false`, or
  /// a map of [configKeys]. A misspelt key or a value that cannot be read is
  /// an [ArgumentError]: a card setting quietly ignored looks like a bug in
  /// the card.
  static DVSeoCard? fromConfig(Object? value) {
    if (value == null) return null;
    if (value is bool) return DVSeoCard(enabled: value);
    if (value is! Map) {
      throw ArgumentError.value(value, 'dartvel.seo.card',
          'is true, false or a map of card settings');
    }
    for (final Object? key in value.keys) {
      if (!configKeys.contains(key)) {
        throw ArgumentError.value(key, 'dartvel.seo.card',
            'is not a card setting (${configKeys.join(', ')})');
      }
    }
    String? text(String key) {
      final Object? raw = value[key];
      if (raw == null) return null;
      if (raw is! String) {
        throw ArgumentError.value(raw, 'dartvel.seo.card.$key', 'is text');
      }
      return raw;
    }

    double? number(String key) {
      final Object? raw = value[key];
      if (raw == null) return null;
      if (raw is! num || raw <= 0) {
        throw ArgumentError.value(
            raw, 'dartvel.seo.card.$key', 'is a positive number');
      }
      return raw.toDouble();
    }

    T? choice<T extends Enum>(String key, List<T> values) {
      final Object? raw = value[key];
      if (raw == null) return null;
      final T? found = _enumOrNull(values, raw);
      if (found == null) {
        throw ArgumentError.value(raw, 'dartvel.seo.card.$key',
            'is one of ${values.map((T v) => v.name).join(', ')}');
      }
      return found;
    }

    int? colour(String key) {
      final Object? raw = value[key];
      if (raw == null) return null;
      final int? parsed = raw is String ? dvParseHexColour(raw) : null;
      if (parsed == null) {
        throw ArgumentError.value(raw, 'dartvel.seo.card.$key',
            'is a hex colour: #RGB, #RRGGBB or #RRGGBBAA');
      }
      return parsed;
    }

    final Object? enabled = value['enabled'];
    if (enabled != null && enabled is! bool) {
      throw ArgumentError.value(
          enabled, 'dartvel.seo.card.enabled', 'is true or false');
    }
    return DVSeoCard(
      enabled: enabled as bool?,
      layout: choice('layout', DVSeoCardLayout.values),
      scheme: choice('scheme', DVSeoCardScheme.values),
      headline: text('headline'),
      subline: text('subline'),
      eyebrow: text('eyebrow'),
      image: text('image'),
      logo: text('logo'),
      background: colour('background'),
      foreground: colour('foreground'),
      accent: colour('accent'),
      font: text('font'),
      headlineSize: number('headlineSize'),
      padding: number('padding'),
    );
  }

  /// This card as a Dart constructor call (no `const`; the caller adds it),
  /// for the generator to write the global card into the app.
  String get dartSource {
    String quote(String text) =>
        "'${text.replaceAll(r'\', r'\\').replaceAll("'", r"\'").replaceAll(r'$', r'\$').replaceAll('\n', r'\n')}'";
    String hex(int value) => '0x${value.toRadixString(16).padLeft(8, '0')}';
    String number(double value) =>
        value == value.roundToDouble() ? '${value.toInt()}' : '$value';
    final List<String> fields = <String>[
      if (enabled != null) 'enabled: $enabled',
      if (layout != null) 'layout: DVSeoCardLayout.${layout!.name}',
      if (scheme != null) 'scheme: DVSeoCardScheme.${scheme!.name}',
      if (headline != null) 'headline: ${quote(headline!)}',
      if (subline != null) 'subline: ${quote(subline!)}',
      if (eyebrow != null) 'eyebrow: ${quote(eyebrow!)}',
      if (image != null) 'image: ${quote(image!)}',
      if (logo != null) 'logo: ${quote(logo!)}',
      if (background != null) 'background: ${hex(background!)}',
      if (foreground != null) 'foreground: ${hex(foreground!)}',
      if (accent != null) 'accent: ${hex(accent!)}',
      if (font != null) 'font: ${quote(font!)}',
      if (headlineSize != null) 'headlineSize: ${number(headlineSize!)}',
      if (padding != null) 'padding: ${number(padding!)}',
    ];
    return 'DVSeoCard(${fields.join(', ')})';
  }

  @override
  String toString() => 'DVSeoCard(${jsonEncode(toJson())})';
}

T? _enumOrNull<T extends Enum>(List<T> values, Object? name) {
  for (final T value in values) {
    if (value.name == name) return value;
  }
  return null;
}

/// `#RGB`, `#RRGGBB` or `#RRGGBBAA` as ARGB; null when it is none of them.
int? dvParseHexColour(String text) {
  final String hex = text.trim().replaceFirst('#', '');
  if (!RegExp(r'^[0-9a-fA-F]+$').hasMatch(hex)) return null;
  switch (hex.length) {
    case 3:
      final String full = hex.split('').map((String c) => '$c$c').join();
      return 0xFF000000 | int.parse(full, radix: 16);
    case 6:
      return 0xFF000000 | int.parse(hex, radix: 16);
    case 8:
      final int rgba = int.parse(hex, radix: 16);
      return ((rgba & 0xFF) << 24) | (rgba >> 8);
  }
  return null;
}

/// The card's headline from a page's [title]: the title without [siteName]
/// where the name is only a prefix (`Dartvel: ...`) or suffix (`... | Dartvel`)
/// -- the card shows the name beside the logo, and saying it twice wastes the
/// biggest words on the card. A title that is only the name, or has it in the
/// middle of a sentence, is kept.
String dvSeoCardHeadline(String title, String? siteName) {
  final String trimmed = title.trim();
  final String? name = siteName?.trim();
  if (name == null || name.isEmpty || trimmed == name) return trimmed;
  const String separators = r'\s*(?:[:|·•]|\s[-–—]\s?)\s*';
  final String escaped = RegExp.escape(name);
  final RegExp prefix =
      RegExp('^$escaped$separators', caseSensitive: false);
  final RegExp suffix =
      RegExp('$separators$escaped\$', caseSensitive: false);
  String out = trimmed;
  if (prefix.hasMatch(out)) {
    out = out.replaceFirst(prefix, '');
  } else if (suffix.hasMatch(out)) {
    out = out.replaceFirst(suffix, '');
  }
  out = out.trim();
  if (out.isEmpty) return trimmed;
  return out[0].toUpperCase() + out.substring(1);
}

/// The card's subline from a page's [description]: its first sentence. Null
/// when there is none.
///
/// With [headline], a sentence (or the part of one before a colon) that only
/// says the headline again is skipped: a home page's description often opens
/// with its own title, and a card that prints it twice says half as much.
String? dvSeoCardSubline(String? description, {String? headline}) {
  final String text = (description ?? '').trim().replaceAll(RegExp(r'\s+'), ' ');
  if (text.isEmpty) return null;
  // A full stop, question or exclamation mark followed by a space and a
  // capital: "3.47" and "e.g. this" are not ends.
  final List<String> sentences = <String>[];
  int from = 0;
  for (final RegExpMatch end in RegExp(r'[.!?](?=\s+[A-Z])').allMatches(text)) {
    sentences.add(text.substring(from, end.end).trim());
    from = end.end;
  }
  if (from < text.length) sentences.add(text.substring(from).trim());
  if (headline == null) return sentences.first;

  Set<String> words(String value) => RegExp(r'[a-z0-9]+')
      .allMatches(value.toLowerCase())
      .map((Match m) => m.group(0)!)
      .where((String w) => w.length > 2)
      .toSet();
  final Set<String> said = words(headline);
  bool repeats(String part) {
    final Set<String> own = words(part);
    if (own.isEmpty) return true;
    return own.where(said.contains).length / own.length >= 0.6;
  }

  for (final String sentence in sentences) {
    // The part after a colon is the sentence's point when the part before
    // it is the headline again.
    final int colon = sentence.indexOf(': ');
    final List<String> parts = colon < 0
        ? <String>[sentence]
        : <String>[sentence, sentence.substring(colon + 2)];
    if (colon >= 0 && !repeats(sentence.substring(0, colon))) {
      return sentence;
    }
    for (final String part in parts.skip(colon < 0 ? 0 : 1)) {
      if (!repeats(part)) return part[0].toUpperCase() + part.substring(1);
    }
  }
  return sentences.first;
}

/// The size every generated card is drawn at, the size Open Graph and X ask
/// for.
const int dvSeoCardWidth = 1200;
const int dvSeoCardHeight = 630;
