// The server-rendered document wears the application's own theme: the same
// colours, type and shapes Flutter draws with, read from the running app by
// the build's capture, in light and in dark.
import 'package:dartvel_core/framework.dart';
import 'package:test/test.dart';

const Map<String, Object?> _light = <String, Object?>{
  'brightness': 'light',
  'background': '#fdf8f6',
  'surface': '#fdf8f6',
  'text': '#1d1b1a',
  'muted': '#49454f',
  'primary': '#00897b',
  'onPrimary': '#ffffff',
  'outline': '#79747e',
  'container': '#ece6e3',
  'fontFamily': 'Manrope',
  'monoFamily': 'JetBrainsMono',
  'body': <String, Object?>{'size': 16, 'height': 1.5, 'weight': 400},
  'headings': <Object?>[
    <String, Object?>{'size': 32, 'height': 1.25, 'weight': 700},
    <String, Object?>{'size': 24, 'height': 1.3, 'weight': 600},
  ],
  'button': <String, Object?>{'size': 14, 'weight': 500, 'radius': 20},
  'fieldRadius': 4,
  'fonts': <String, Object?>{
    'Manrope': <String>['fonts/Manrope.ttf'],
    'MaterialIcons': <String>['fonts/MaterialIcons-Regular.otf'],
  },
};

const Map<String, Object?> _dark = <String, Object?>{
  'brightness': 'dark',
  'background': '#141218',
  'surface': '#141218',
  'text': '#e6e1e5',
  'muted': '#cac4d0',
  'primary': '#4fd8c4',
  'onPrimary': '#003731',
  'outline': '#938f99',
  'container': '#36343b',
};

void main() {
  group('DVDocumentTheme', () {
    test('reads what the capture wrote and writes it back', () {
      final DVDocumentTheme theme = DVDocumentTheme.fromJson(_light);
      expect(theme.background, '#fdf8f6');
      expect(theme.primary, '#00897b');
      expect(theme.fontFamily, 'Manrope');
      expect(theme.body.size, 16);
      expect(theme.headings.first.weight, 700);
      expect(DVDocumentTheme.fromJson(theme.toJson()).toJson(), theme.toJson());
    });

    test('refuses a colour that is not a colour', () {
      // It goes into a stylesheet; a value that closes the rule is markup.
      final DVDocumentTheme theme = DVDocumentTheme.fromJson(<String, Object?>{
        ..._light,
        'primary': 'red;}body{display:none',
      });
      expect(theme.primary, isNull);
    });

    test('a font name cannot close the declaration it is written into', () {
      final DVDocumentTheme theme = DVDocumentTheme.fromJson(<String, Object?>{
        ..._light,
        'fontFamily': 'Evil"}body{display:none',
      });
      expect(dvDocumentThemeCss(light: theme), isNot(contains('display:none')));
    });
  });

  group('dvDocumentThemeCss', () {
    final DVDocumentTheme light = DVDocumentTheme.fromJson(_light);
    final DVDocumentTheme dark = DVDocumentTheme.fromJson(_dark);
    final String css = dvDocumentThemeCss(light: light, dark: dark);

    test('sets the document variables from the light theme', () {
      expect(css, contains('--dv-bg:#fdf8f6'));
      expect(css, contains('--dv-text:#1d1b1a'));
      expect(css, contains('--dv-primary:#00897b'));
      expect(css, contains('--dv-on-primary:#ffffff'));
    });

    test('and from the dark theme under the reader preference', () {
      final int at = css.indexOf('prefers-color-scheme:dark');
      expect(at, greaterThan(0));
      expect(css.substring(at), contains('--dv-bg:#141218'));
      expect(css.substring(at), contains('--dv-primary:#4fd8c4'));
    });

    test('no dark theme means the light one in the dark too', () {
      // An application with no darkTheme draws light in a dark browser, and
      // its document has to match it or the handover is a flash.
      final String only = dvDocumentThemeCss(light: light);
      expect(only, isNot(contains('prefers-color-scheme')));
    });

    test('every rule is scoped to the document', () {
      // Nothing here may reach the running application.
      for (final String rule in css.split('}')) {
        final int brace = rule.indexOf('{');
        if (brace < 0) continue;
        final String selectors = rule.substring(0, brace).trim();
        if (selectors.startsWith('@') || selectors.isEmpty) continue;
        for (final String selector in selectors.split(',')) {
          expect(selector.trim(), startsWith('.dv-fallback'),
              reason: '"$selector" reaches the application');
        }
      }
    });

    test('a field is drawn the way the theme draws one', () {
      final String underline = dvDocumentThemeCss(
          light: DVDocumentTheme.fromJson(<String, Object?>{..._light, 'field': 'underline'}));
      expect(underline, contains('--dv-field-border:0 0 1px'));
      expect(underline, contains('--dv-field-radius:0'));
      final String outline = dvDocumentThemeCss(
          light: DVDocumentTheme.fromJson(<String, Object?>{..._light, 'field': 'outline'}));
      expect(outline, isNot(contains('--dv-field-border')));
      expect(outline, contains('--dv-field-radius:4px'));
    });

    test('the type is the theme type', () {
      expect(css, contains('--dv-font:"Manrope"'));
      expect(css, contains('--dv-body-size:16px'));
      expect(css, contains('--dv-h1-size:32px'));
      expect(css, contains('--dv-h1-weight:700'));
      expect(css, contains('--dv-h2-size:24px'));
      expect(css, contains('--dv-button-radius:20px'));
    });

    test('the app fonts load from the files Flutter loads them from', () {
      // The same URL, so the browser fetches the font once for both.
      expect(css, contains('@font-face{font-family:"Manrope"'));
      expect(css, contains('url("assets/fonts/Manrope.ttf")'));
      expect(css, contains('font-display:swap'));
      // An icon font is glyphs, not text, and nothing in the document uses it.
      expect(css, isNot(contains('MaterialIcons')));
    });

    test('the focus ring is visible against the page: 3 to 1 at least', () {
      for (final DVDocumentTheme theme in <DVDocumentTheme>[light, dark]) {
        final String ring = dvDocumentFocusColor(theme);
        expect(dvContrastRatio(ring, theme.background!),
            greaterThanOrEqualTo(3));
      }
      // A primary too pale for a ring on its own page is replaced by text.
      final DVDocumentTheme pale = DVDocumentTheme.fromJson(<String, Object?>{
        ..._light,
        'primary': '#f5f0ee',
      });
      expect(dvDocumentFocusColor(pale), '#1d1b1a');
    });

    test('button text is the theme button text, as Flutter draws it', () {
      // Not corrected for contrast: a button that changes colour on the
      // handover is a flash. The theme is where contrast is fixed.
      final DVDocumentTheme weak = DVDocumentTheme.fromJson(<String, Object?>{
        ..._dark,
        'primary': '#7ba2ff',
        'onPrimary': '#ffffff',
      });
      expect(dvDocumentThemeCss(light: weak), contains('--dv-on-primary:#ffffff'));
    });
  });

  group('dvApplyDocumentTheme', () {
    const String shell =
        '<!DOCTYPE html><html><head><title>t</title></head><body></body></html>';

    test('puts the stylesheet in the head, once', () {
      final String once = dvApplyDocumentTheme(shell, '.dv-fallback{--dv-bg:#fff}');
      expect(once, contains('<style id="dartvel-document-theme">'));
      expect(once.indexOf('dartvel-document-theme'),
          lessThan(once.indexOf('</head>')));
      expect(dvApplyDocumentTheme(once, '.dv-fallback{--dv-bg:#fff}'), once);
    });

    test('a new theme replaces the old one', () {
      final String first = dvApplyDocumentTheme(shell, '.dv-fallback{--dv-bg:#fff}');
      final String second =
          dvApplyDocumentTheme(first, '.dv-fallback{--dv-bg:#000}');
      expect(second, contains('#000'));
      expect(second, isNot(contains('#fff}')));
    });

    test('no theme takes the old one out', () {
      final String first = dvApplyDocumentTheme(shell, '.dv-fallback{--dv-bg:#fff}');
      expect(dvApplyDocumentTheme(first, ''), shell);
    });
  });

  test('contrast ratio is the WCAG one', () {
    expect(dvContrastRatio('#000000', '#ffffff'), closeTo(21, 0.01));
    expect(dvContrastRatio('#ffffff', '#7ba2ff'), closeTo(2.48, 0.02));
  });
}
