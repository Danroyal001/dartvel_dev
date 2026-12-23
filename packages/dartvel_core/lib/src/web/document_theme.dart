/// The application's theme, as the server-rendered document wears it.
///
/// Every page is a real document from the first frame: the server sends it,
/// the browser shows it, and Flutter takes over in place. That only works if
/// the document looks like the page Flutter is about to draw -- the same
/// background, the same text colour, the same typeface and type scale -- or
/// the handover is a flash from one design to another.
///
/// Nothing here guesses at the theme. The build's capture runs the
/// application in a browser and reads its `Theme` from the page shell, once
/// with the reader's colour scheme light and once dark (see
/// `semantics_capture.dart` in dartvel_cli and `document_capture_web.dart` in
/// dartvel_flutter). What it read is a [DVDocumentTheme]; [dvDocumentThemeCss]
/// turns the two into the variables the document's stylesheet
/// (`page_text.dart`) is written against, and [dvApplyDocumentTheme] puts them
/// in the shell every page is rendered from -- by the static build and by the
/// web server alike, so both targets send the same document.
library;

import 'dart:math' as math;

/// One step of the type scale: size in logical pixels (CSS pixels), line
/// height as a multiple of the size, weight from 100 to 900, and tracking in
/// pixels.
class DVDocumentTextStyle {
  const DVDocumentTextStyle({
    this.size,
    this.height,
    this.weight,
    this.letterSpacing,
    this.radius,
  });

  factory DVDocumentTextStyle.fromJson(Object? json) {
    if (json is! Map) return const DVDocumentTextStyle();
    return DVDocumentTextStyle(
      size: _number(json['size'], 4, 400),
      height: _number(json['height'], 0.5, 4),
      weight: _weight(json['weight']),
      letterSpacing: _number(json['letterSpacing'], -20, 20),
      radius: _number(json['radius'], 0, 999),
    );
  }

  final double? size;
  final double? height;
  final int? weight;
  final double? letterSpacing;

  /// The corner radius of the shape this text sits in: a button's.
  final double? radius;

  Map<String, Object?> toJson() => <String, Object?>{
        if (size != null) 'size': size,
        if (height != null) 'height': height,
        if (weight != null) 'weight': weight,
        if (letterSpacing != null) 'letterSpacing': letterSpacing,
        if (radius != null) 'radius': radius,
      };
}

/// What the document needs of one brightness of the application's theme.
class DVDocumentTheme {
  const DVDocumentTheme({
    this.brightness,
    this.background,
    this.surface,
    this.text,
    this.muted,
    this.primary,
    this.onPrimary,
    this.outline,
    this.container,
    this.fontFamily,
    this.monoFamily,
    this.body = const DVDocumentTextStyle(),
    this.headings = const <DVDocumentTextStyle>[],
    this.button = const DVDocumentTextStyle(),
    this.fieldRadius,
    this.field,
    this.fonts = const <String, List<String>>{},
  });

  factory DVDocumentTheme.fromJson(Map<String, Object?> json) {
    final Object? fonts = json['fonts'];
    return DVDocumentTheme(
      brightness: json['brightness'] == 'dark' ? 'dark' : 'light',
      background: dvCssColor(json['background']),
      surface: dvCssColor(json['surface']),
      text: dvCssColor(json['text']),
      muted: dvCssColor(json['muted']),
      primary: dvCssColor(json['primary']),
      onPrimary: dvCssColor(json['onPrimary']),
      outline: dvCssColor(json['outline']),
      container: dvCssColor(json['container']),
      fontFamily: _family(json['fontFamily']),
      monoFamily: _family(json['monoFamily']),
      body: DVDocumentTextStyle.fromJson(json['body']),
      headings: <DVDocumentTextStyle>[
        for (final Object? heading
            in (json['headings'] as List<Object?>?) ?? const <Object?>[])
          DVDocumentTextStyle.fromJson(heading),
      ],
      button: DVDocumentTextStyle.fromJson(json['button']),
      fieldRadius: _number(json['fieldRadius'], 0, 999),
      field: const <String>{'outline', 'underline', 'filled'}
              .contains(json['field'])
          ? json['field']! as String
          : null,
      fonts: <String, List<String>>{
        if (fonts is Map)
          for (final MapEntry<Object?, Object?> entry in fonts.entries)
            if (_family(entry.key) != null && entry.value is List)
              _family(entry.key)!: <String>[
                for (final Object? asset in entry.value! as List<Object?>)
                  if (asset is String && _isAssetPath(asset)) asset,
              ],
      },
    );
  }

  /// `light` or `dark`.
  final String? brightness;

  /// The page behind everything: the scaffold's background.
  final String? background;
  final String? surface;

  /// Body text: the colour scheme's onSurface.
  final String? text;

  /// Secondary text: onSurfaceVariant.
  final String? muted;
  final String? primary;
  final String? onPrimary;

  /// Borders: a field's outline, a rule.
  final String? outline;

  /// A tinted surface: a code block, a filled field.
  final String? container;

  /// The family body text is set in, as Flutter names it.
  final String? fontFamily;

  /// The family code is set in, when the application uses one.
  final String? monoFamily;

  final DVDocumentTextStyle body;

  /// h1 to h6, as far as the application's text theme says.
  final List<DVDocumentTextStyle> headings;
  final DVDocumentTextStyle button;
  final double? fieldRadius;

  /// How a text field is drawn: `outline`, `underline` (Material's default)
  /// or `filled`.
  final String? field;

  /// Each font family the application bundles, and the asset files it is
  /// loaded from, as the build's `FontManifest.json` lists them.
  final Map<String, List<String>> fonts;

  Map<String, Object?> toJson() => <String, Object?>{
        if (brightness != null) 'brightness': brightness,
        if (background != null) 'background': background,
        if (surface != null) 'surface': surface,
        if (text != null) 'text': text,
        if (muted != null) 'muted': muted,
        if (primary != null) 'primary': primary,
        if (onPrimary != null) 'onPrimary': onPrimary,
        if (outline != null) 'outline': outline,
        if (container != null) 'container': container,
        if (fontFamily != null) 'fontFamily': fontFamily,
        if (monoFamily != null) 'monoFamily': monoFamily,
        'body': body.toJson(),
        'headings': <Object?>[
          for (final DVDocumentTextStyle heading in headings) heading.toJson(),
        ],
        'button': button.toJson(),
        if (fieldRadius != null) 'fieldRadius': fieldRadius,
        if (field != null) 'field': field,
        if (fonts.isNotEmpty) 'fonts': fonts,
      };
}

/// [value] as a CSS colour this file is willing to write, or null.
///
/// Only `#rgb`, `#rrggbb` and `#rrggbbaa`, lower-cased: the value goes into a
/// stylesheet, and anything wider than a hex colour is a way to close the
/// declaration and write a rule of one's own.
String? dvCssColor(Object? value) {
  if (value is! String) return null;
  final String trimmed = value.trim().toLowerCase();
  if (!RegExp(r'^#(?:[0-9a-f]{3}|[0-9a-f]{6}|[0-9a-f]{8})$')
      .hasMatch(trimmed)) {
    return null;
  }
  return trimmed;
}

double? _number(Object? value, double min, double max) {
  if (value is! num || value.isNaN || value.isInfinite) return null;
  return value.toDouble().clamp(min, max);
}

int? _weight(Object? value) {
  if (value is! num) return null;
  return ((value / 100).round() * 100).clamp(100, 900);
}

/// A font family name that can be written inside a quoted CSS string.
///
/// Flutter names a package's font `packages/<package>/<family>`, which is a
/// legal family name in CSS as well, so the slash stays. Quotes, braces,
/// semicolons and backslashes do not.
String? _family(Object? value) {
  if (value is! String) return null;
  final String trimmed = value.trim();
  if (trimmed.isEmpty || trimmed.length > 120) return null;
  if (!RegExp(r'^[A-Za-z0-9 _./-]+$').hasMatch(trimmed)) return null;
  return trimmed;
}

bool _isAssetPath(String path) =>
    path.isNotEmpty &&
    path.length < 300 &&
    !path.startsWith('/') &&
    !path.contains('..') &&
    RegExp(r'^[A-Za-z0-9 _./-]+\.(?:ttf|otf|woff2?)$').hasMatch(path);

/// Icon fonts: glyphs for code points, not text anyone reads.
bool _isIconFont(String family) {
  final String name = family.split('/').last.toLowerCase();
  return name.contains('icon') || name == 'cupertinoicons';
}

// ---------------------------------------------------------------------------
// Contrast

double _channel(int value) {
  final double c = value / 255;
  return c <= 0.03928 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();
}

/// [hex] as red, green and blue, 0 to 255. Alpha is ignored: the colours
/// compared here are the theme's opaque ones.
(int, int, int) _rgb(String hex) {
  String digits = hex.substring(1);
  if (digits.length == 3) {
    digits = digits.split('').map((String c) => '$c$c').join();
  }
  return (
    int.parse(digits.substring(0, 2), radix: 16),
    int.parse(digits.substring(2, 4), radix: 16),
    int.parse(digits.substring(4, 6), radix: 16),
  );
}

double _luminance(String hex) {
  final (int r, int g, int b) = _rgb(hex);
  return 0.2126 * _channel(r) + 0.7152 * _channel(g) + 0.0722 * _channel(b);
}

/// The WCAG 2 contrast ratio between two `#rrggbb` colours, 1 to 21.
double dvContrastRatio(String a, String b) {
  final double la = _luminance(a);
  final double lb = _luminance(b);
  final double light = math.max(la, lb);
  final double dark = math.min(la, lb);
  return (light + 0.05) / (dark + 0.05);
}

/// The colour of the keyboard focus ring on [theme]'s page: its primary,
/// when that stands out from the page at 3 to 1 (WCAG 2.4.11's figure for a
/// focus indicator), its text colour otherwise.
String dvDocumentFocusColor(DVDocumentTheme theme) {
  final String background = theme.background ?? '#ffffff';
  final String? primary = theme.primary;
  if (primary != null && dvContrastRatio(primary, background) >= 3) {
    return primary;
  }
  return theme.text ??
      (_luminance(background) > 0.5 ? '#000000' : '#ffffff');
}

// ---------------------------------------------------------------------------
// The stylesheet

String _px(double value) {
  final String fixed = value.toStringAsFixed(2);
  final String trimmed =
      fixed.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
  return '${trimmed == '-0' ? '0' : trimmed}px';
}

String _plain(double value) {
  final String fixed = value.toStringAsFixed(3);
  return fixed.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
}

/// The custom properties for one brightness.
String _variables(DVDocumentTheme theme) {
  final StringBuffer out = StringBuffer();
  void put(String name, String? value) {
    if (value != null) out.write('--dv-$name:$value;');
  }

  put('bg', theme.background);
  put('surface', theme.surface ?? theme.background);
  put('text', theme.text);
  put('muted', theme.muted);
  put('primary', theme.primary);
  // The theme's own, even where it reads poorly: the document is the page
  // Flutter is about to draw, and a button that changes colour on the
  // handover is the flash this exists to remove. Contrast is the theme's to
  // fix, once, for both.
  put('on-primary', theme.onPrimary);
  put('outline', theme.outline);
  put('container', theme.container);
  if (theme.background != null || theme.primary != null) {
    put('focus', dvDocumentFocusColor(theme));
  }
  return out.toString();
}

/// The type scale and shapes, which do not change with brightness.
String _type(DVDocumentTheme theme) {
  final StringBuffer out = StringBuffer();
  void put(String name, String? value) {
    if (value != null) out.write('--dv-$name:$value;');
  }

  final String? family = theme.fontFamily;
  if (family != null) put('font', '"$family"');
  final String? mono = theme.monoFamily;
  if (mono != null) put('mono', '"$mono"');

  void style(String name, DVDocumentTextStyle style) {
    if (style.size != null) put('$name-size', _px(style.size!));
    if (style.height != null) put('$name-height', _plain(style.height!));
    if (style.weight != null) put('$name-weight', '${style.weight}');
    if (style.letterSpacing != null && style.letterSpacing != 0) {
      put('$name-tracking', _px(style.letterSpacing!));
    }
  }

  style('body', theme.body);
  for (int level = 0; level < theme.headings.length && level < 6; level++) {
    style('h${level + 1}', theme.headings[level]);
  }
  style('button', theme.button);
  if (theme.button.radius != null) {
    put('button-radius', _px(theme.button.radius!));
  }
  switch (theme.field) {
    case 'underline':
      put('field-border', '0 0 1px');
      put('field-radius', '0');
      put('field-pad', '12px 0');
    case 'filled':
      put('field-border', '0 0 1px');
      put('field-radius', '4px 4px 0 0');
      put('field-bg', 'var(--dv-container)');
    default:
      if (theme.fieldRadius != null) {
        put('field-radius', _px(theme.fieldRadius!));
      }
  }
  return out.toString();
}

/// `@font-face` rules for the families the document is set in, pointed at
/// the files Flutter loads them from.
///
/// The same URL, so the browser fetches each font once for the document and
/// the application both. `swap`: the words are on the screen in a system
/// face at once, and change face when the file arrives -- before Flutter has
/// painted, on any connection where Flutter's own 3 MB is the long pole.
String _fontFaces(Iterable<DVDocumentTheme> themes) {
  final Set<String> used = <String>{
    for (final DVDocumentTheme theme in themes) ...<String>[
      if (theme.fontFamily != null) theme.fontFamily!,
      if (theme.monoFamily != null) theme.monoFamily!,
    ],
  };
  final StringBuffer out = StringBuffer();
  final Set<String> written = <String>{};
  for (final DVDocumentTheme theme in themes) {
    for (final MapEntry<String, List<String>> font in theme.fonts.entries) {
      if (!used.contains(font.key) || _isIconFont(font.key)) continue;
      if (!written.add(font.key) || font.value.isEmpty) continue;
      // One file per family is what a variable font or a single weight
      // ships; several are the weights of a static family, which the
      // browser tells apart by trying them, so each declares the full range.
      for (final String asset in font.value) {
        out.write('@font-face{font-family:"${font.key}";'
            'src:url("assets/$asset");font-weight:100 900;'
            'font-display:swap}');
      }
    }
  }
  return out.toString();
}

/// The document's theme stylesheet: [light]'s colours, [dark]'s under the
/// reader's dark preference when the application has a dark theme, the type
/// scale, and the fonts.
///
/// Every rule is on `.dv-fallback` -- custom properties inherit, so the
/// document's own stylesheet reads them, and nothing reaches the running
/// application. An application with no dark theme draws light in a dark
/// browser, so its document does too: no dark block at all.
String dvDocumentThemeCss({
  required DVDocumentTheme light,
  DVDocumentTheme? dark,
}) {
  final StringBuffer out = StringBuffer()
    ..write(_fontFaces(<DVDocumentTheme>[light, if (dark != null) dark]))
    ..write('.dv-fallback{')
    ..write(_variables(light))
    ..write(_type(light))
    ..write('color-scheme:${light.brightness ?? 'light'}}');
  if (dark != null &&
      (_variables(dark) != _variables(light) ||
          dark.brightness != light.brightness)) {
    out
      ..write('@media (prefers-color-scheme:dark){.dv-fallback{')
      ..write(_variables(dark))
      ..write('color-scheme:${dark.brightness ?? 'dark'}}}');
  }
  return out.toString();
}

const String _themeOpen = '<!-- dartvel:document-theme -->';
const String _themeClose = '<!-- /dartvel:document-theme -->';

/// [shell] with [css] as its document theme, in the head.
///
/// In the shell rather than in each page's block: it is the application's,
/// not the route's, and the shell is the one input both the static build and
/// the web server render every page from. Marked, so a rebuild replaces it;
/// empty [css] takes it out.
String dvApplyDocumentTheme(String shell, String css) {
  final String cleaned = shell.replaceAll(
      RegExp('$_themeOpen.*?$_themeClose\n?', dotAll: true), '');
  if (css.trim().isEmpty) return cleaned;
  final int head = cleaned.indexOf('</head>');
  if (head < 0) return cleaned;
  return '${cleaned.substring(0, head)}$_themeOpen\n'
      '<style id="dartvel-document-theme">$css</style>\n'
      '$_themeClose\n${cleaned.substring(head)}';
}
